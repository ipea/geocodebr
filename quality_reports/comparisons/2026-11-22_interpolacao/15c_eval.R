# Issue #127 — verdade PBH: classifica as linhas em que B e uma ordem X diferem pelo teste de existência simétrico,
# calcula portões e métricas (plano quality_reports/plans/2026-11-29_pbh-verdade-regras-G.md).
# Uso: Rscript 15c_eval.R [X]   (X = G por padrão; 30/11: U = B + regra 2). No código e nos CSVs, "g"/"G" = lado X.
# Entradas (OUT2): pbh_cad_{B,X}.parquet, pbh_cad_{pkg,A}_n1000.parquet (15b), pbh_pontos.parquet, pbh_cx_cnefe.parquet (15a)
# Saídas (saidas/): pbh_portoes<SUF>.txt, pbh_resultados<SUF>.txt, pbh_celulas<SUF>.csv, pbh_conferencia<SUF>.csv
#   SUF = "" para X = G (saídas originais de 29/11), "_<X>" para as demais
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
ALT <- if (length(commandArgs(TRUE))) commandArgs(TRUE)[1] else "G"; SUF <- if (ALT == "G") "" else paste0("_", ALT)
sa <- function(base, ext) file.path(SAI, paste0(base, SUF, ext))
con <- con_interp(threads = 16L, file = ":memory:")
x <- function(s) invisible(DBI::dbExecute(con, s)); q <- function(s) DBI::dbGetQuery(con, s)
pq <- function(n) file.path(OUT2, n)
RAIO <- 500; RAIO_SENS <- 1000; SEMENTE <- 20261129L

# pontos de saída em UTM 31983 (mesma projeção do PBH)
utm <- function(arq) {
  d <- q(sprintf("SELECT id, logradouro, numero, cep, bairro, lat, lon, tipo_resultado tipo, logradouro_encontrado rua
                  FROM read_parquet('%s')", pq(arq)))
  ok <- !is.na(d$lat)
  d$x <- NA_real_; d$y <- NA_real_
  xy <- sf::st_coordinates(sf::st_transform(sf::st_as_sf(d[ok, c("lon", "lat")], coords = c("lon", "lat"), crs = 4674), 31983))
  d$x[ok] <- xy[, 1]; d$y[ok] <- xy[, 2]
  d
}
b <- utm("pbh_cad_B.parquet"); g <- utm(sprintf("pbh_cad_%s.parquet", ALT))
duckdb::duckdb_register(con, "b", b); duckdb::duckdb_register(con, "g", g)
x(sprintf("CREATE TABLE p AS SELECT * FROM read_parquet('%s')", pq("pbh_pontos.parquet")))
x(sprintf("CREATE TABLE cx AS SELECT logradouro, x, y, pbh_rua FROM read_parquet('%s') WHERE pbh_rua IS NOT NULL", pq("pbh_cx_cnefe.parquet")))

# ---- portões 1 e 2 ----
pk <- q(sprintf("SELECT * FROM read_parquet('%s') ORDER BY id", pq("pbh_cad_pkg_n1000.parquet")))
aa <- q(sprintf("SELECT * FROM read_parquet('%s') ORDER BY id", pq("pbh_cad_A_n1000.parquet")))
et <- read.csv(file.path(SAI, "pbh_etapas.csv"))
port <- c(
  `1a sequência registrada = pretendida (stopifnot em 15b; ordens no log)` = all(c("A", "B", ALT) %in% et$ordem),
  `1b pacote sem override = A (1.000 linhas)` = isTRUE(all.equal(pk, aa, check.attributes = FALSE)),
  `2 linhas = input, ids únicos, sem NaN (B e X)` = nrow(b) == 320977 && nrow(g) == 320977 && !anyDuplicated(b$id) &&
    !anyDuplicated(g$id) && !any(is.nan(c(b$lat, g$lat, b$lon, g$lon))))

# ---- linhas afetadas e células ----
x("CREATE TABLE af AS
   SELECT b.id, b.logradouro in_log, TRY_CAST(b.numero AS INTEGER) num, b.cep in_cep, b.bairro in_bairro,
          b.tipo tb, g.tipo tg, b.rua rua_b, g.rua rua_g, b.x xb, b.y yb, g.x xg, g.y yg,
          sqrt(pow(b.x - g.x, 2) + pow(b.y - g.y, 2)) d_bg,
          CASE WHEN g.tipo = 'da02' AND b.tipo IN ('pn01','pa01','pn02','pa02') THEN 'R1-da02'
               WHEN g.tipo = 'da03' AND b.tipo IN ('pn01','pa01','pn02','pa02') THEN 'R1-da03'
               WHEN g.tipo IN ('pn02','pn03') AND b.tipo IN ('pa01','pa02') AND g.rua = b.rua THEN 'R2-memo'
               WHEN g.tipo IN ('pn02','pn03') AND b.tipo IN ('pa01','pa02') THEN 'R2-nova'
               WHEN g.tipo IN ('pn02','pn03') AND b.tipo IN ('da02','da03') THEN 'R3-pn-antes-da'  -- só em U/P
               ELSE 'outra' END celula
   FROM b JOIN g USING (id)
   WHERE b.tipo IS DISTINCT FROM g.tipo OR b.lat IS DISTINCT FROM g.lat")
cel_n <- q("SELECT celula, count(*) n, count(DISTINCT in_log) ruas FROM af GROUP BY 1 ORDER BY 1")

# ---- rua PBH de cada lado: moda do pbh_rua dos pontos CNEFE da mesma rua a <= RAIO do ponto do lado ----
x(sprintf("CREATE TABLE lado AS
  WITH s AS (SELECT id, 'B' lado, rua_b rua, xb x, yb y FROM af UNION ALL SELECT id, 'G', rua_g, xg, yg FROM af),
       m AS (SELECT s.id, s.lado, cx.pbh_rua, count(*) n, avg(sqrt(pow(cx.x - s.x, 2) + pow(cx.y - s.y, 2))) dm
             FROM s JOIN cx ON cx.logradouro = s.rua
             WHERE sqrt(pow(cx.x - s.x, 2) + pow(cx.y - s.y, 2)) <= %d GROUP BY ALL)
  SELECT s.id, s.lado, s.x, s.y, m.pbh_rua FROM s LEFT JOIN
    (SELECT * FROM m QUALIFY row_number() OVER (PARTITION BY id, lado ORDER BY n DESC, dm, pbh_rua) = 1) m USING (id, lado)", RAIO))

# ---- existência: registros PBH válidos (rua mapeada, número do input) a <= raio do ponto de cada lado ----
classifica <- function(raio, filtro) {
  x("DROP TABLE IF EXISTS hit")
  x(sprintf("CREATE TABLE hit AS
    SELECT l.id, l.lado, p.x px, p.y py, p.cep8, p.bairro_pop, sqrt(pow(p.x - l.x, 2) + pow(p.y - l.y, 2)) d
    FROM lado l JOIN af USING (id) JOIN p ON p.pbh_rua = l.pbh_rua AND p.numero = af.num AND %s
    WHERE sqrt(pow(p.x - l.x, 2) + pow(p.y - l.y, 2)) <= %d", filtro, raio))
  q("WITH hb AS (SELECT id, px, py FROM hit WHERE lado = 'B'), hg AS (SELECT id, px, py FROM hit WHERE lado = 'G'),
          comum AS (SELECT DISTINCT hb.id, hb.px, hb.py FROM hb JOIN hg ON hb.id = hg.id AND hb.px = hg.px AND hb.py = hg.py),
          cs AS (SELECT c.id, min(least(sqrt(pow(c.px - af.xb, 2) + pow(c.py - af.yb, 2)), sqrt(pow(c.px - af.xg, 2) + pow(c.py - af.yg, 2)))) m,
                        arg_min(sqrt(pow(c.px - af.xb, 2) + pow(c.py - af.yb, 2)), least(sqrt(pow(c.px - af.xb, 2) + pow(c.py - af.yb, 2)), sqrt(pow(c.px - af.xg, 2) + pow(c.py - af.yg, 2)))) eb,
                        arg_min(sqrt(pow(c.px - af.xg, 2) + pow(c.py - af.yg, 2)), least(sqrt(pow(c.px - af.xb, 2) + pow(c.py - af.yb, 2)), sqrt(pow(c.px - af.xg, 2) + pow(c.py - af.yg, 2)))) eg
                 FROM comum c JOIN af USING (id) GROUP BY c.id),
          tb AS (SELECT id, arg_min(px, d) px, arg_min(py, d) py FROM hit WHERE lado = 'B' GROUP BY id),
          tg AS (SELECT id, arg_min(px, d) px, arg_min(py, d) py FROM hit WHERE lado = 'G' GROUP BY id)
     SELECT af.id, af.celula, af.in_log, af.d_bg,
            lb.pbh_rua IS NOT NULL mapeado_b, lg.pbh_rua IS NOT NULL mapeado_g,
            CASE WHEN cs.id IS NOT NULL THEN 'ambos-mesma'
                 WHEN tb.id IS NOT NULL AND tg.id IS NOT NULL THEN 'ambos-distintas'
                 WHEN tb.id IS NOT NULL THEN 'so-B' WHEN tg.id IS NOT NULL THEN 'so-G' ELSE 'nenhum' END classe,
            CASE WHEN cs.id IS NOT NULL THEN cs.eb WHEN tb.id IS NOT NULL AND tg.id IS NULL THEN sqrt(pow(tb.px - af.xb, 2) + pow(tb.py - af.yb, 2))
                 WHEN tg.id IS NOT NULL AND tb.id IS NULL THEN sqrt(pow(tg.px - af.xb, 2) + pow(tg.py - af.yb, 2)) END erro_b,
            CASE WHEN cs.id IS NOT NULL THEN cs.eg WHEN tb.id IS NOT NULL AND tg.id IS NULL THEN sqrt(pow(tb.px - af.xg, 2) + pow(tb.py - af.yg, 2))
                 WHEN tg.id IS NOT NULL AND tb.id IS NULL THEN sqrt(pow(tg.px - af.xg, 2) + pow(tg.py - af.yg, 2)) END erro_g
     FROM af LEFT JOIN lado lb ON lb.id = af.id AND lb.lado = 'B' LEFT JOIN lado lg ON lg.id = af.id AND lg.lado = 'G'
          LEFT JOIN cs ON cs.id = af.id LEFT JOIN tb ON tb.id = af.id LEFT JOIN tg ON tg.id = af.id
     WHERE af.celula <> 'outra'")
}
resumo <- function(r, rotulo) {
  do.call(rbind, lapply(split(r, r$celula), function(d) {
    n <- nrow(d); k <- table(factor(d$classe, c("so-B", "so-G", "ambos-mesma", "ambos-distintas", "nenhum")))
    dec <- !is.na(d$erro_b) & !is.na(d$erro_g) & abs(d$erro_b - d$erro_g) > 1e-6
    gw <- d$erro_g[dec] < d$erro_b[dec]
    # bootstrap por rua do input (cluster) para a parcela em que G fica mais perto
    set.seed(SEMENTE); ruas <- split(which(dec), d$in_log[dec]); bs <- replicate(1000, {
      i <- unlist(ruas[sample(length(ruas), replace = TRUE)], use.names = FALSE); mean(d$erro_g[i] < d$erro_b[i]) })
    data.frame(sens = rotulo, celula = d$celula[1], n = n, ruas = length(unique(d$in_log)),
               so_B = k[["so-B"]], so_G = k[["so-G"]], ambos_mesma = k[["ambos-mesma"]], ambos_distintas = k[["ambos-distintas"]],
               nenhum = k[["nenhum"]], pi_hat = round(k[["so-B"]] / (k[["so-B"]] + k[["so-G"]]), 3),
               n_decididas = sum(dec), p_G_mais_perto = round(mean(gw), 3),
               ic_lo = round(quantile(bs, 0.025), 3), ic_hi = round(quantile(bs, 0.975), 3),
               p_bg_menos_30m = round(mean(d$d_bg < 30, na.rm = TRUE), 3),
               mediana_erro_B = round(median(d$erro_b[dec])), mediana_erro_G = round(median(d$erro_g[dec])),
               p500_B = round(100 * mean(d$erro_b[dec] > 500), 1), p500_G = round(100 * mean(d$erro_g[dec] > 500), 1),
               mapeado_B = round(mean(d$mapeado_b), 3), mapeado_G = round(mean(d$mapeado_g), 3), row.names = NULL)
  }))
}
r0 <- classifica(RAIO, "p.valido")
tab <- rbind(resumo(r0, "principal (válidos, 500 m)"),
             resumo(classifica(RAIO, "p.confirmado"), "sem 'a confimar'"),
             resumo(classifica(RAIO_SENS, "p.valido"), "raio 1.000 m"))
r0 <- classifica(RAIO, "p.valido")   # restaura hit do principal para a plausibilidade e a conferência
write.csv(tab, sa("pbh_celulas", ".csv"), row.names = FALSE)

# plausibilidade: nas linhas só-G, CEP/bairro do input x registro PBH encontrado pelo lado G
norm <- function(s) toupper(stringi::stri_trans_general(trimws(s), "Latin-ASCII"))
pl <- q("SELECT af.id, af.celula, af.in_cep, af.in_bairro, arg_min(h.cep8, h.d) cep_pbh, arg_min(h.bairro_pop, h.d) bairro_pbh
         FROM af JOIN hit h ON h.id = af.id AND h.lado = 'G' GROUP BY ALL")
pl <- merge(pl, r0[r0$classe == "so-G", c("id", "classe")], by = "id")
pl$cep_difere <- gsub("\\D", "", pl$in_cep) != pl$cep_pbh
pl$bairro_difere <- norm(pl$in_bairro) != norm(pl$bairro_pbh)
plaus <- aggregate(cbind(cep_difere, bairro_difere, algum = cep_difere | bairro_difere) ~ celula, pl, function(v) round(mean(v, na.rm = TRUE), 3))

# portões 3–6
cob <- aggregate(cbind(mapeado_b, mapeado_g) ~ celula, r0, mean)
port <- c(port, `3 ruas mapeadas >= 95% (B e G, todas as células)` = all(cob$mapeado_b >= 0.95 & cob$mapeado_g >= 0.95))
set.seed(SEMENTE)
conf <- do.call(rbind, lapply(split(r0, r0$celula), function(d) d[sample(nrow(d), min(20, nrow(d))), ]))
conf <- merge(conf[, c("id", "celula", "classe", "erro_b", "erro_g")],
              q("SELECT id, in_log, num, in_cep, in_bairro, tb, rua_b, tg, rua_g, round(d_bg) d_bg FROM af"), by = "id")
write.csv(conf[order(conf$celula, conf$id), ], sa("pbh_conferencia", ".csv"), row.names = FALSE)
# piso de ruído: linhas dn01 nas duas ordens; registro PBH válido mais próximo com a mesma rua mapeada e o mesmo número
x("CREATE TABLE dn AS SELECT b.id, TRY_CAST(b.numero AS INTEGER) num, b.x, b.y, b.rua FROM b JOIN g USING (id)
   WHERE b.tipo = 'dn01' AND g.tipo = 'dn01' AND b.x IS NOT NULL AND hash(b.id::VARCHAR || 'pbh') % 20 = 0")
piso <- q("WITH m AS (SELECT dn.id, arg_min(cx.pbh_rua, sqrt(pow(cx.x - dn.x, 2) + pow(cx.y - dn.y, 2))) pbh_rua
                     FROM dn JOIN cx ON cx.logradouro = dn.rua AND abs(cx.x - dn.x) < 50 AND abs(cx.y - dn.y) < 50 GROUP BY dn.id)
           SELECT count(*) n, count(d) achadas, median(d) mediana, quantile_cont(d, 0.9) p90 FROM
             (SELECT dn.id, min(sqrt(pow(p.x - dn.x, 2) + pow(p.y - dn.y, 2))) d FROM dn JOIN m USING (id)
              LEFT JOIN p ON p.pbh_rua = m.pbh_rua AND p.numero = dn.num AND p.valido GROUP BY dn.id)")

sink(sa("pbh_portoes", ".txt"))
cat("Verdade PBH — portões (plano 2026-11-29_pbh-verdade-regras-G.md)\n\n")
for (i in seq_along(port)) cat(if (port[i]) "OK   " else "FALHA", names(port)[i], "\n")
cat("\nOrdens registradas em pbh_etapas.csv:", paste(unique(et$ordem), collapse = ", "), "\n")
cat("\nPortão 3/4 — parcela de lados com rua PBH mapeada (o resto não tem consulta):\n"); print(cob, row.names = FALSE)
cat("\nPortão 5 — conferência manual: saidas/pbh_conferencia", SUF, ".csv (20 linhas por célula)\n", sep = "")
cat("\nPortão 6 — piso de ruído PBH x CNEFE (amostra 1/20 das linhas dn01 nas duas ordens), metros:\n"); print(piso, row.names = FALSE)
sink()
sink(sa("pbh_resultados", ".txt"))
cat("Ordem X =", ALT, "(colunas *_G / so_G = lado X)\n")
cat("Linhas em que B e X diferem, por célula (ruas = logradouros distintos no input):\n"); print(cel_n, row.names = FALSE)
cat("\nClasses e métricas por célula (pi_hat = só-B / (só-B + só-X); p_G_mais_perto = X mais perto, IC 95% por bootstrap de ruas):\n")
print(tab, row.names = FALSE)
cat("\nPlausibilidade — linhas só-X: CEP/bairro do input diferem do registro PBH achado do lado de X:\n"); print(plaus, row.names = FALSE)
sink()
cat(readLines(sa("pbh_portoes", ".txt")), sep = "\n"); cat(readLines(sa("pbh_resultados", ".txt")), sep = "\n")
