# Issue #127 — todas as ordens válidas contra a verdade PBH (plano 2026-11-30_espaco-de-ordens-bh.md).
# 1) cada candidata (linha, etapa) da matriz passa pelo teste de existência de 15c_eval.R: rua CNEFE -> rua PBH (moda
#    dos pontos da mesma rua CNEFE a <= 500 m) e casa PBH achada; a linha ganha UMA casa-verdade (ver seção 1)
#    e toda candidata é medida contra ela. acerto = ponto a <= 100 m da casa-verdade; custo = erro com teto de 1.000 m.
# 2) placar das ordens nomeadas; 3) preferências par a par; 4) ordem ótima por programação dinâmica sobre os 2^14
#    subconjuntos (32,4 M ordens válidas), em dois objetivos: nº de acertos e erro médio com teto de 1.000 m;
#    5) estabilidade: bootstrap por rua do input.
# Saídas: OUT2/pbh_cand_score2.parquet; saidas/pbh_ordens_*.csv; saidas/pbh_ordens_resultados.txt
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
RAIO <- 500; TETO <- 1000; NBOOT <- as.integer(Sys.getenv("NBOOT", "200")); set.seed(20261130L)
con <- DBI::dbConnect(duckdb::duckdb()); q <- function(s) DBI::dbGetQuery(con, s); x <- function(s) invisible(DBI::dbExecute(con, s))
pq <- function(n) file.path(OUT2, n)
S <- c("dn01", "dn02", "dn03", "dn04", "da01", "da02", "da03", "da04", "pn01", "pn02", "pn03", "pa01", "pa02", "pa03")

# ---------------------------------------------------------------- 1) casa-verdade por linha e erro de cada candidata
# Para cada candidata: a casa PBH achada (registro válido com o número do input na rua PBH da candidata, a <= 500 m).
# Verdade da linha: (T1) só uma casa distinta achada entre todas as candidatas; ou (T2) várias casas (homônimos) e
# exatamente uma bate o CEP ou o bairro do input. Linhas sem casa, ou com homônimos não resolvidos, ficam fora.
# Erro de cada candidata = distância do ponto dela à casa-verdade (mesmo que ela tenha escolhido outra rua).
# (Versão 1, descartada: "acerto = o número existe na rua escolhida" dava acerto a todo salto para homônimo.)
if (!file.exists(pq("pbh_cand_score2.parquet"))) {
  m <- q(sprintf("SELECT id, etapa, lat, lon, logradouro_encontrado rua FROM read_parquet('%s')", pq("pbh_matriz_alcancavel.parquet")))
  xy <- sf::st_coordinates(sf::st_transform(sf::st_as_sf(m[, c("lon", "lat")], coords = c("lon", "lat"), crs = 4674), 31983))
  m$x <- xy[, 1]; m$y <- xy[, 2]; duckdb::duckdb_register(con, "m", m)
  x(sprintf("CREATE TABLE inp AS SELECT id, TRY_CAST(numero AS INTEGER) num, logradouro in_log,
               lpad(regexp_replace(CAST(cep AS VARCHAR), '[^0-9]', '', 'g'), 8, '0') in_cep,
               upper(strip_accents(trim(bairro))) in_bai FROM read_parquet('%s')", pq("pbh_cad_B.parquet")))
  x(sprintf("CREATE TABLE p AS SELECT row_number() OVER () casa, pbh_rua, numero, x, y, cep8,
               upper(strip_accents(trim(bairro_pop))) bpop, upper(strip_accents(trim(bairro_ofi))) bofi
             FROM read_parquet('%s') WHERE valido", pq("pbh_pontos.parquet")))
  x(sprintf("CREATE TABLE cx AS SELECT logradouro, x, y, pbh_rua FROM read_parquet('%s') WHERE pbh_rua IS NOT NULL", pq("pbh_cx_cnefe.parquet")))
  x(sprintf("CREATE TABLE lado AS
    WITH mm AS (SELECT m.id, m.etapa, cx.pbh_rua, count(*) n, avg(sqrt(pow(cx.x - m.x, 2) + pow(cx.y - m.y, 2))) dm
                FROM m JOIN cx ON cx.logradouro = m.rua WHERE sqrt(pow(cx.x - m.x, 2) + pow(cx.y - m.y, 2)) <= %d GROUP BY ALL)
    SELECT m.id, m.etapa, m.x, m.y, mm.pbh_rua FROM m LEFT JOIN
      (SELECT * FROM mm QUALIFY row_number() OVER (PARTITION BY id, etapa ORDER BY n DESC, dm, pbh_rua) = 1) mm USING (id, etapa)", RAIO))
  x(sprintf("CREATE TABLE achada AS SELECT l.id, l.etapa, arg_min(p.casa, sqrt(pow(p.x - l.x, 2) + pow(p.y - l.y, 2))) casa
     FROM lado l JOIN inp i USING (id) JOIN p ON p.pbh_rua = l.pbh_rua AND p.numero = i.num
     WHERE sqrt(pow(p.x - l.x, 2) + pow(p.y - l.y, 2)) <= %d GROUP BY ALL", RAIO))
  x("CREATE TABLE verdade AS
     WITH c AS (SELECT DISTINCT a.id, a.casa, coalesce(p.cep8 = i.in_cep OR p.bpop = i.in_bai OR p.bofi = i.in_bai, FALSE) bate
                FROM achada a JOIN p USING (casa) JOIN inp i USING (id)),
          r AS (SELECT id, count(*) n_casas, count(*) FILTER (bate) n_bate, arg_max(casa, bate::INT) casa_bate, any_value(casa) casa1 FROM c GROUP BY id)
     SELECT id, n_casas, CASE WHEN n_casas = 1 THEN 'T1' WHEN n_bate = 1 THEN 'T2' ELSE 'ambigua' END nivel,
            CASE WHEN n_casas = 1 THEN casa1 WHEN n_bate = 1 THEN casa_bate END casa,
            (n_bate = 1) chave_ok FROM r")  # chave_ok: a casa-verdade bate o CEP ou o bairro do input
  x(sprintf("COPY (SELECT l.id, l.etapa, i.in_log, l.pbh_rua IS NOT NULL mapeado, coalesce(v.nivel, 'sem_casa') nivel, v.chave_ok,
       a.casa = v.casa achou_verdade, sqrt(pow(p.x - l.x, 2) + pow(p.y - l.y, 2)) erro
     FROM lado l JOIN inp i USING (id) LEFT JOIN verdade v USING (id) LEFT JOIN p ON p.casa = v.casa
     LEFT JOIN achada a USING (id, etapa)) TO '%s'", pq("pbh_cand_score2.parquet")))
}
sc0 <- q(sprintf("SELECT * FROM read_parquet('%s')", pq("pbh_cand_score2.parquet")))
# VERDADE=todas (T1+T2) ou chave (só linhas cuja casa-verdade bate CEP/bairro do input: tira o caso "só o homônimo
# existe no PBH", que dá a verdade ao salto por falta de alternativa). As duas são limites opostos do viés.
VER <- Sys.getenv("VERDADE", "todas"); SX <- if (VER == "todas") "" else paste0("_", VER)
sink(file.path(SAI, paste0("pbh_ordens_resultados", SX, ".txt"))); options(width = 200)
niv <- unique(sc0[, c("id", "nivel", "chave_ok")]); cat("Verdade:", VER, "| linhas resolvidas no bloco numerado:", nrow(niv), "\n")
print(table(niv$nivel, chave_ok = niv$chave_ok, useNA = "ifany"))
cat("Rua mapeada:", round(100 * mean(sc0$mapeado), 2), "% das candidatas\n")
sc <- sc0[sc0$nivel %in% c("T1", "T2") & (VER == "todas" | sc0$chave_ok %in% TRUE), ]
sc$custo <- pmin(sc$erro, TETO); sc$acerto <- sc$erro <= 100; sc$bit <- 2^(match(sc$etapa, S) - 1)
mask <- tapply(sc$bit, sc$id, sum); sc$mask <- mask[as.character(sc$id)]
cat("Linhas com verdade (T1+T2):", length(mask), "| com >= 2 candidatas:", sum(bitwAnd(mask, mask - 1) > 0), "\n\n")

# ---------------------------------------------------------------- 2) placar de uma ordem
primeira <- function(o, d = sc) { d$rk <- match(d$etapa, o); d <- d[order(d$id, d$rk), ]; d[!duplicated(d$id), ] }
placar <- function(o, nome, ref = NULL) {
  r <- primeira(o); out <- data.frame(ordem = nome, acertos = sum(r$acerto), p_acerto = round(100 * mean(r$acerto), 3),
    custo_medio = round(mean(r$custo), 2), erro_mediano = round(median(r$erro), 1), p_500m = round(100 * mean(r$erro > 500), 2))
  if (!is.null(ref)) { mm <- merge(ref[, c("id", "etapa", "acerto", "custo")], r[, c("id", "etapa", "acerto", "custo")], by = "id")
    mm <- mm[mm$etapa.x != mm$etapa.y, ]
    out <- cbind(out, muda_vs_B = nrow(mm), acerto_B = sum(mm$acerto.x), acerto_X = sum(mm$acerto.y),
                 custo_B = round(mean(mm$custo.x)), custo_X = round(mean(mm$custo.y))) }
  out
}
ORD <- list(
  A = c("dn01", "da01", "pn01", "pa01", "dn02", "da02", "pn02", "pa02", "dn03", "da03", "pn03", "pa03", "dn04", "da04"),
  B = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "dn04", "da04"),
  C = c("dn01", "dn02", "dn03", "dn04", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "da04"),
  D = c("dn01", "dn02", "dn03", "dn04", "pn01", "pn02", "pn03", "da01", "da02", "da03", "da04", "pa01", "pa02", "pa03"),
  G = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "pn01", "pn02", "pn03", "pa01", "pa02", "pa03", "dn04", "da04"),
  K = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "da03", "pn02", "pa02", "pn03", "pa03", "dn04", "da04"),
  P = c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03", "da02", "da03", "pa01", "pa02", "pa03", "dn04", "da04"),
  U = c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03", "pa01", "da02", "pa02", "da03", "pa03", "dn04", "da04"),
  V = c("dn01", "dn02", "dn03", "da01", "pn01", "da02", "pa01", "pn02", "da03", "pa02", "pn03", "pa03", "dn04", "da04"),
  # 30/11, lidas da tabela par a par: todo número exato (d e p, chave 1-3, depois dn04) antes de toda interpolação
  W1 = c("dn01", "dn02", "dn03", "pn01", "pn02", "pn03", "dn04", "da01", "pa01", "da02", "pa02", "da03", "pa03", "da04"),
  # W1 com a interpolação por bairro antes da por CEP (da03/pa03 > da02/pa02 na tabela)
  W2 = c("dn01", "dn02", "dn03", "pn01", "pn02", "pn03", "dn04", "da01", "pa01", "da03", "pa03", "da02", "pa02", "da04"),
  # W1 sem dn04 adiantado (dn04 no fim, como hoje): isola o efeito de "pn antes de interpolar"
  W3 = c("dn01", "dn02", "dn03", "pn01", "pn02", "pn03", "da01", "pa01", "da02", "pa02", "da03", "pa03", "dn04", "da04"))
rB <- primeira(ORD$B)

# ---------------------------------------------------------------- 3) preferências par a par
# para cada par (s, t), linhas (com verdade) em que as duas são candidatas: qual fica mais perto da casa-verdade
pares <- merge(sc[, c("id", "etapa", "erro", "custo", "in_log")], sc[, c("id", "etapa", "erro", "custo")], by = "id")
pares <- pares[match(pares$etapa.x, S) < match(pares$etapa.y, S), ]
pp <- do.call(rbind, lapply(split(pares, paste(pares$etapa.x, pares$etapa.y)), function(d) {
  dif <- abs(d$erro.x - d$erro.y) > 1
  data.frame(s = d$etapa.x[1], t = d$etapa.y[1], linhas = nrow(d), ruas = length(unique(d$in_log)), diferem = sum(dif),
             s_mais_perto = sum(dif & d$erro.x < d$erro.y), t_mais_perto = sum(dif & d$erro.y < d$erro.x),
             custo_s = round(mean(d$custo.x)), custo_t = round(mean(d$custo.y)),
             s_100m = round(100 * mean(d$erro.x <= 100), 1), t_100m = round(100 * mean(d$erro.y <= 100), 1))
}))
pp$prefere <- ifelse(pp$custo_s < pp$custo_t, pp$s, ifelse(pp$custo_t < pp$custo_s, pp$t, "="))
pp <- pp[order(-pp$linhas), ]; write.csv(pp, file.path(SAI, paste0("pbh_ordens_pares", SX, ".csv")), row.names = FALSE)

# ---------------------------------------------------------------- 4) programação dinâmica
PRE <- list(da01 = "dn01", da02 = "dn02", da03 = "dn03", da04 = "dn04", pa01 = "pn01", pa02 = "pn02", pa03 = "pn03",
            pn02 = "pn01", pn03 = "pn01")
pre_mask <- vapply(S, function(s) sum(2^(match(PRE[[s]], S) - 1)), 0); pre_mask[is.na(pre_mask)] <- 0
dp <- function(d, col) {  # maximiza sum(col) (use -custo para minimizar custo)
  ag <- aggregate(d[[col]], list(mask = d$mask, etapa = d$etapa), sum)
  por_s <- lapply(S, function(s) ag[ag$etapa == s, c("mask", "x")])
  N <- 2^14; val <- rep(-Inf, N); val[1] <- 0; arg <- integer(N)
  pop <- vapply(0:(N - 1), function(m) sum(bitwAnd(m, 2^(0:13)) > 0), 0)
  for (k in 0:13) for (m in which(pop == k) - 1) { if (val[m + 1] == -Inf) next
    for (i in seq_along(S)) { b <- 2^(i - 1); if (bitwAnd(m, b) > 0) next
      if (m == 0 && S[i] != "dn01") next
      if (bitwAnd(m, pre_mask[i]) != pre_mask[i]) next
      ps <- por_s[[i]]; g <- sum(ps$x[bitwAnd(ps$mask, m) == 0])
      if (val[m + 1] + g > val[m + b + 1]) { val[m + b + 1] <- val[m + 1] + g; arg[m + b + 1] <- i } } }
  o <- character(0); m <- N - 1; while (m > 0) { i <- arg[m + 1]; o <- c(S[i], o); m <- m - 2^(i - 1) }
  list(ordem = o, valor = val[N])
}
sc$neg_custo <- -sc$custo; sc$acerto_n <- as.numeric(sc$acerto)
otA <- dp(sc, "acerto_n"); otC <- dp(sc, "neg_custo")
ORD$`OT_acerto` <- otA$ordem; ORD$`OT_custo` <- otC$ordem
cat("Ordem ótima, nº de acertos:", paste(otA$ordem, collapse = " "), "\n")
cat("Ordem ótima, erro com teto: ", paste(otC$ordem, collapse = " "), "\n\n")

pl <- do.call(rbind, lapply(names(ORD), function(o) placar(ORD[[o]], o, ref = rB)))
cat("== Placar (todas as linhas de BH resolvidas no bloco numerado; acerto = ponto a <= 100 m da casa-verdade; custo = erro com teto 1.000 m)\n")
print(pl, row.names = FALSE); write.csv(pl, file.path(SAI, paste0("pbh_ordens_placar", SX, ".csv")), row.names = FALSE)
cat("\n== Preferências par a par (pares em que as duas diferem em >= 30 linhas)\n"); print(pp[pp$diferem >= 30, ], row.names = FALSE)

# ---------------------------------------------------------------- 5) bootstrap por rua do input
if (NBOOT > 0) {
  ruas <- split(seq_len(nrow(sc)), sc$in_log)
  bo <- replicate(NBOOT, { i <- unlist(ruas[sample(length(ruas), replace = TRUE)], use.names = FALSE)
    paste(dp(sc[i, ], "neg_custo")$ordem, collapse = " ") })
  tb <- sort(table(bo), decreasing = TRUE)
  cat("\n== Bootstrap por rua (", NBOOT, "réplicas), ordem ótima de erro com teto: frequência\n")
  print(head(as.data.frame(tb, stringsAsFactors = FALSE), 10), row.names = FALSE)
  # precedências estáveis: em que fração das réplicas s vem antes de t
  ordens_b <- strsplit(bo, " ")
  prec <- expand.grid(s = S, t = S, stringsAsFactors = FALSE); prec <- prec[prec$s < prec$t, ]
  prec$p_s_antes <- vapply(seq_len(nrow(prec)), function(k) mean(vapply(ordens_b, function(o) match(prec$s[k], o) < match(prec$t[k], o), TRUE)), 0)
  write.csv(prec, file.path(SAI, paste0("pbh_ordens_bootstrap_prec", SX, ".csv")), row.names = FALSE)
  cat("\nprecedências instáveis (entre 10% e 90% das réplicas):\n"); print(prec[prec$p_s_antes > 0.1 & prec$p_s_antes < 0.9, ], row.names = FALSE)
}
sink(); cat(readLines(file.path(SAI, paste0("pbh_ordens_resultados", SX, ".txt"))), sep = "\n")
