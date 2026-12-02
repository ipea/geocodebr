# Issue #127 — verdade simulada H1 + H3: portões, erro nos dois mundos e curva Δ(π) (plano 2026-11-28_verdade-ordem-match-types.md).
# Mesma saída pontuada duas vezes: mundo H3 (verdade = X, casa que falta no CNEFE) e mundo H1 (verdade = H, input com chave errada).
# Δ(π) = (1 − π)·Δ_H1 + π·Δ_H3, Δ = ordem − A, π = fração de lacunas do CNEFE entre as linhas da classe.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
library(data.table); set.seed(20261128); NB <- 1000L; PI <- seq(0, 1, 0.05)
rd <- function(f) as.data.table(arrow::read_parquet(file.path(OUT2, f)))
hav <- function(la1, lo1, la2, lo2) { r <- pi / 180
  2 * 6371008.8 * asin(sqrt(sin((la2 - la1) * r / 2)^2 + cos(la1 * r) * cos(la2 * r) * sin((lo2 - lo1) * r / 2)^2)) }
ve <- rd("o14_verdade.parquet")
out <- list(); for (v in c("exato", "typo")) for (o in c("A", "J", "B", "G", "U")) {
  f <- sprintf("o14_%s_%s.parquet", v, o); if (file.exists(file.path(OUT2, f))) out[[paste(v, o)]] <- cbind(variante = v, ordem = o, rd(f)) }
d <- rbindlist(out, fill = TRUE)
po <- c(); P <- function(...) { s <- sprintf(...); po <<- c(po, s); cat(s, "\n") }

# ---------------------------------------------------------------- portões
P("== PORTÕES (plano 2026-11-28, seção Gates)")
P("1. sequência registrada = pretendida: verificada por stopifnot em cada rodada de 14b_run.R (10 rodadas, 0 falhas)")
pk <- rd("o14_controle_pkg.parquet")[order(id)]; ac <- d[variante == "exato" & ordem == "A" & id >= 900000][order(id)]
dd <- hav(pk$lat, pk$lon, ac$lat, ac$lon)
P("1. pacote sem override (cache normal) == ordem A (cache de rascunho) nas %d linhas de controle: ids %s, tipo igual %d/%d, dist. máx %.4f m -> %s",
  nrow(pk), identical(pk$id, ac$id), sum(pk$tipo_resultado == ac$tipo_resultado), nrow(pk), max(dd),
  if (identical(pk$id, ac$id) && all(pk$tipo_resultado == ac$tipo_resultado) && max(dd) < 0.01) "OK" else "FALHOU")
ct <- merge(d[variante == "exato" & id >= 900000], ve[, .(id, lat_x, lon_x)], by = "id")
ct[, e := hav(lat, lon, lat_x, lon_x)]
P("2. controle: todas as ordens devolvem dn01 a < 1 m da verdade: %d/%d -> %s", ct[tipo_resultado == "dn01" & e < 1, .N], nrow(ct),
  if (ct[!(tipo_resultado == "dn01" & e < 1), .N] == 0) "OK" else "FALHOU")
con <- con_interp(threads = 8L, file = ":memory:")
DBI::dbWriteTable(con, "ve", as.data.frame(ve[tipo_linha == "alvo"]))
C14 <- file.path(OUT2, "cache_o14", "geocodebr_data_release_v0.5.0")
k1o <- file.path(CACHE, "municipio_logradouro_numero_cep_localidade.parquet"); k1n <- file.path(C14, basename(k1o))
k3o <- file.path(CACHE, "municipio_logradouro_numero_localidade.parquet");   k3n <- file.path(C14, basename(k3o))
g3 <- DBI::dbGetQuery(con, sprintf("SELECT
  (SELECT count(*) FROM read_parquet('%1$s')) - (SELECT count(*) FROM read_parquet('%2$s')) AS delta_k1,
  (SELECT count(*) FROM read_parquet('%3$s')) - (SELECT count(*) FROM read_parquet('%4$s')) AS delta_k3,
  (SELECT count(*) FROM ve v JOIN read_parquet('%2$s') c ON c.estado = v.estado AND c.municipio = v.municipio AND c.logradouro = v.logradouro
     AND c.numero = v.numero AND c.cep = v.cep_x AND c.localidade = v.loc_x) AS x_em_k1,
  (SELECT count(*) FROM ve v JOIN read_parquet('%2$s') c ON c.estado = v.estado AND c.municipio = v.municipio AND c.logradouro = v.logradouro
     AND c.numero = v.numero AND c.cep = v.cep_h AND c.localidade = v.loc_h) AS h_em_k1,
  (SELECT count(*) FROM ve v JOIN read_parquet('%4$s') c ON v.classe = 2 AND c.estado = v.estado AND c.municipio = v.municipio
     AND c.logradouro = v.logradouro AND c.numero = v.numero AND c.localidade = v.loc_x) AS x_classe2_em_k3,
  (SELECT count(*) FROM ve v JOIN read_parquet('%4$s') c ON v.classe = 3 AND c.estado = v.estado AND c.municipio = v.municipio
     AND c.logradouro = v.logradouro AND c.numero = v.numero AND c.localidade = v.loc_x
     AND abs(c.lat - v.lat_h) < 1e-5 AND abs(c.lon - v.lon_h) < 1e-5) AS x_classe3_k3_vira_h", k1o, k1n, k3o, k3n))
nal <- nrow(ve[tipo_linha == "alvo"]); n2 <- ve[classe == 2, .N]; n3 <- ve[classe == 3, .N]
P("3. cache de rascunho: Δ linhas chave-1 = %d (esperado %d), Δ chave-3 = %d (esperado %d), X ainda na chave-1 = %d, H presente = %d/%d, X classe 2 na chave-3 = %d, grupos classe 3 com o ponto de H = %d/%d -> %s",
  g3$delta_k1, nal, g3$delta_k3, n2, g3$x_em_k1, g3$h_em_k1, nal, g3$x_classe2_em_k3, g3$x_classe3_k3_vira_h, n3,
  if (g3$delta_k1 == nal && g3$delta_k3 == n2 && g3$x_em_k1 == 0 && g3$h_em_k1 == nal && g3$x_classe2_em_k3 == 0 && g3$x_classe3_k3_vira_h == n3) "OK" else "FALHOU")
DBI::dbDisconnect(con, shutdown = TRUE)
d <- merge(d, ve, by = "id", suffixes = c("", ".v"))
d[, e_x := hav(lat, lon, lat_x, lon_x)][, e_h := hav(lat, lon, lat_h, lon_h)]
vaz <- d[tipo_linha == "alvo" & grepl("^dn", tipo_resultado) & cep_encontrado == cep_x &
           (localidade_encontrada == loc_x | is.na(localidade_encontrada)) & e_x < 0.01 & (is.na(e_h) | e_h > 0.01)]
P("4. nenhuma linha devolve o registro removido X (dn* com CEP de X, bairro de X ou NULL, ponto de X): %d -> %s", nrow(vaz), if (nrow(vaz) == 0) "OK" else "FALHOU")
g5 <- d[, .(n = .N, ids = uniqueN(id), nan = sum(!is.na(lat) & (is.nan(lat) | is.nan(lon)))), by = .(variante, ordem)]
ni <- c(exato = nrow(rd("o14_input_exato.parquet")), typo = nrow(rd("o14_input_typo.parquet")))
P("5. linhas = input, ids únicos, sem NaN: %s", if (all(g5$n == ni[g5$variante] & g5$ids == g5$n & g5$nan == 0)) "OK" else "FALHOU")
al <- d[tipo_linha == "alvo"]
w <- dcast(al, variante + id + classe ~ ordem, value.var = "tipo_resultado")
for (o in c("J", "B", "G", "U")) if (o %in% names(w)) w[, (paste0("muda_", o)) := get(o) != A |
  !(al[ordem == o][w, on = .(variante, id), x.lat] == al[ordem == "A"][w, on = .(variante, id), x.lat])]
mud <- w[, .(n = .N, muda_J = sum(muda_J, na.rm = TRUE), muda_B = sum(muda_B, na.rm = TRUE), muda_G = sum(muda_G, na.rm = TRUE), muda_U = sum(muda_U, na.rm = TRUE)), by = .(variante, classe)]
P("6. linhas que mudam em relação a A (exato: B ≥ 2.000 por classe):"); print(mud)
P("   -> %s", if (all(mud[variante == "exato", muda_B] >= 2000)) "OK" else "FALHOU")
t5 <- lapply(c("A", "J", "B"), function(o) rd(sprintf("o14_typo_%s_n500.parquet", o))[order(id)])
P("6b. erro de digitação, 500 linhas: A = J = B (tipo e ponto): %s",
  if (identical(t5[[1]]$tipo_resultado, t5[[2]]$tipo_resultado) && identical(t5[[1]]$tipo_resultado, t5[[3]]$tipo_resultado) &&
      isTRUE(all.equal(t5[[1]]$lat, t5[[3]]$lat)) && isTRUE(all.equal(t5[[1]]$lat, t5[[2]]$lat))) "OK" else "FALHOU")
writeLines(po, file.path(SAI, "ordem_verdade_portoes.txt"))

# ---------------------------------------------------------------- erro nos dois mundos
sink(file.path(SAI, "o14_resultados.txt"), split = TRUE); options(width = 220)
cat("\n\n== ONDE CADA ORDEM RESOLVE (% das linhas da classe)\n")
td <- al[, .(n = .N), by = .(variante, classe, ordem, tipo = fifelse(is.na(tipo_resultado), "NA", tipo_resultado))]
td[, p := round(100 * n / sum(n), 1), by = .(variante, classe, ordem)]
print(dcast(td[p >= 0.5], variante + classe + tipo ~ ordem, value.var = "p", fill = 0), nrows = 200)
long <- rbind(al[, .(variante, ordem, id, classe, d_xh, mundo = "H3 (verdade = X, falta no CNEFE)", e = e_x)],
              al[, .(variante, ordem, id, classe, d_xh, mundo = "H1 (verdade = H, chave do input errada)", e = e_h)])
long[, `:=`(gt500 = is.na(e) | e > 500, gt1k = is.na(e) | e > 1000, cap = fifelse(is.na(e), 2000, pmin(e, 2000)))]
met <- long[, .(n = .N, mediana_m = round(median(e, na.rm = TRUE)), p90_m = round(quantile(e, .9, na.rm = TRUE)),
                pct_gt500 = round(100 * mean(gt500), 2), pct_gt1k = round(100 * mean(gt1k), 2), media_cap2k_m = round(mean(cap), 1)),
            by = .(variante, classe, mundo, ordem)]
setorder(met, variante, classe, mundo, ordem)
cat("\n== ERRO POR MUNDO (todas as linhas da classe)\n"); print(met, nrows = 200)
fwrite(met, file.path(SAI, "o14_metricas.csv"))

# ---------------------------------------------------------------- Δ(π) com bootstrap (alvo = rua: um alvo por rua)
cat("\n== Δ(π) = ordem − A; π = fração de lacunas do CNEFE (mundo H3) entre as linhas da classe\n")
res <- list(); curva <- list()
for (v in unique(al$variante)) for (cl in 2:3) for (o in setdiff(unique(al[variante == v]$ordem), "A")) {
  base <- long[variante == v & classe == cl & ordem == "A"][order(mundo, id)]
  xo <- long[variante == v & classe == cl & ordem == o][order(mundo, id)]
  stopifnot(identical(base$id, xo$id))
  for (m in c("gt500", "gt1k", "cap")) {
    dif <- as.numeric(xo[[m]]) - as.numeric(base[[m]]); esc <- if (m == "cap") 1 else 100
    h1 <- dif[grepl("^H1", base$mundo)] * esc; h3 <- dif[grepl("^H3", base$mundo)] * esc; n <- length(h1)
    W <- matrix(rmultinom(NB, n, rep(1, n)), nrow = n)   # mesma reamostragem de alvos nos dois mundos
    b1 <- colSums(W * h1) / n; b3 <- colSums(W * h3) / n
    for (p in PI) { est <- (1 - p) * mean(h1) + p * mean(h3); bb <- (1 - p) * b1 + p * b3
      curva[[length(curva) + 1]] <- data.table(variante = v, classe = cl, ordem = o, metrica = m, pi = p, delta = est,
                                               lo = quantile(bb, .025), hi = quantile(bb, .975)) }
    cv <- rbindlist(curva)[variante == v & classe == cl & ordem == o & metrica == m]
    melhor <- cv[hi < 0, pi]; pior <- cv[lo > 0, pi]
    res[[length(res) + 1]] <- data.table(variante = v, classe = cl, ordem = o, metrica = m, n = n,
      linhas_mudam = sum(h1 != 0 | h3 != 0), delta_H1 = round(mean(h1), 2), delta_H3 = round(mean(h3), 2),
      pi_empate = if (sign(mean(h1)) != sign(mean(h3)) && mean(h1) != mean(h3)) round(mean(h1) / (mean(h1) - mean(h3)), 2) else NA_real_,
      melhor_que_A_ate_pi = if (length(melhor) && min(melhor) == 0) max(PI[cumsum(!(PI %in% melhor)) == 0]) else NA_real_,
      pior_que_A_desde_pi = if (length(pior) && max(pior) == 1) min(PI[rev(cumsum(rev(!(PI %in% pior))) == 0)]) else NA_real_,
      leitura = if (abs(mean(h1)) < 0.05 && abs(mean(h3)) < 0.05) "igual a A" else if (mean(h1) <= 0 && mean(h3) <= 0) "domina A" else if (mean(h1) >= 0 && mean(h3) >= 0) "dominada por A" else "troca")
  }
}
res <- rbindlist(res); cat("métricas: gt500 / gt1k em p.p.; cap = média do erro truncado em 2 km, em metros\n")
cat("melhor_que_A_ate_pi: maior π da grade até onde o IC 95% inteiro está abaixo de 0 (desde π = 0)\n")
cat("pior_que_A_desde_pi: menor π a partir do qual o IC 95% inteiro está acima de 0 (até π = 1)\n\n")
print(res, nrows = 200)
fwrite(res, file.path(SAI, "o14_delta_resumo.csv")); fwrite(rbindlist(curva), file.path(SAI, "o14_delta_pi.csv"))

# mesma casa registrada duas vezes (homônimo a < 50 m de X) contra homônimo distante
cat("\n== Δ em p.p. (> 500 m) por distância entre X e o homônimo H (exato)\n")
long[, faixa_xh := cut(d_xh, c(-1, 50, 500, 1000, Inf), c("< 50 m", "50–500 m", "500 m–1 km", "> 1 km"))]
fx <- merge(long[variante == "exato" & ordem != "A", .(variante, ordem, id, mundo, faixa_xh, classe, g = gt500)],
            long[variante == "exato" & ordem == "A", .(id, mundo, gA = gt500)], by = c("id", "mundo"))
print(dcast(fx[, .(n = .N, d = round(100 * mean(g - gA), 1)), by = .(classe, ordem, faixa_xh, mundo = substr(mundo, 1, 2))],
            classe + ordem + faixa_xh ~ mundo, value.var = c("n", "d")), nrows = 100)

# sensibilidade (post hoc, não pré-registrada): os homônimos simulados ficam mais longe de X do que as mudanças reais.
# Repondera as linhas simuladas para a distribuição da distância A -> B observada no CadÚnico 10 M (lote 1, ordem B):
# classe 2 ~ da01 -> dn02, classe 3 ~ da01 -> dn03. Faixas: <= 100 m, 100–500 m, 500 m–1 km, > 1 km.
tr <- fread(file.path(SAI, "ordem_transicoes.csv"))[ordem == "B" & t_A == "da01" & t_X %in% c("dn02", "dn03")]
tr <- unique(tr)[, .(classe = fifelse(t_X == "dn02", 2L, 3L), f1 = (100 - p_100m) / 100, f2 = (p_100m - p_500m) / 100,
                     f3 = (p_500m - p_1km) / 100, f4 = p_1km / 100)]
cat("\n\n== SENSIBILIDADE (post hoc): reponderado para a distância real A -> B do CadÚnico, % > 500 m\n")
print(tr)
rw <- list()
for (v in unique(al$variante)) for (cl in 2:3) for (o in setdiff(unique(al[variante == v]$ordem), "A")) {
  base <- long[variante == v & classe == cl & ordem == "A"][order(mundo, id)]
  xo <- long[variante == v & classe == cl & ordem == o][order(mundo, id)]
  dif <- 100 * (as.numeric(xo$gt500) - as.numeric(base$gt500))
  h1 <- dif[grepl("^H1", base$mundo)]; h3 <- dif[grepl("^H3", base$mundo)]
  fa <- as.integer(cut(base$d_xh[grepl("^H1", base$mundo)], c(-1, 100, 500, 1000, Inf)))
  wf <- unlist(tr[classe == cl, .(f1, f2, f3, f4)])
  est <- function(i) { m1 <- tapply(h1[i], factor(fa[i], 1:4), mean); m3 <- tapply(h3[i], factor(fa[i], 1:4), mean)
    c(sum(wf * m1), sum(wf * m3)) }
  pt <- est(seq_along(h1))
  bt <- replicate(NB, { i <- unlist(lapply(split(seq_along(fa), fa), function(s) s[sample.int(length(s), length(s), TRUE)])); est(i) })
  pe <- pt[1] / (pt[1] - pt[2]); bpe <- bt[1, ] / (bt[1, ] - bt[2, ])
  rw[[length(rw) + 1]] <- data.table(variante = v, classe = cl, ordem = o, delta_H1 = round(pt[1], 2), delta_H3 = round(pt[2], 2),
    pi_empate = if (abs(pt[1]) + abs(pt[2]) < 0.05) NA_real_ else round(pe, 2),
    ic95 = if (abs(pt[1]) + abs(pt[2]) < 0.05) "—" else sprintf("%.2f–%.2f", quantile(bpe, .025), quantile(bpe, .975)))
}
rw <- rbindlist(rw); print(rw); fwrite(rw, file.path(SAI, "o14_reponderado.csv"))
sink()
