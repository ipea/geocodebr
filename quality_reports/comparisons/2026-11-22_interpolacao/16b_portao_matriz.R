# Issue #127 — portão da matriz (plano 2026-11-30_espaco-de-ordens-bh.md): "primeira candidata na ordem" tem de
# reproduzir exatamente as saídas reais de B, G e U em BH (tipo, lat, lon, logradouro_encontrado).
# Também define ordem_da_matriz(), reaproveitada por 16c.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
con <- DBI::dbConnect(duckdb::duckdb()); q <- function(s) DBI::dbGetQuery(con, s); x <- function(s) invisible(DBI::dbExecute(con, s))
x(sprintf("CREATE TABLE mz AS SELECT * FROM read_parquet('%s') m
  WHERE NOT ((etapa ^@ 'da' AND EXISTS (SELECT 1 FROM read_parquet('%1$s') d WHERE d.id = m.id AND d.etapa = 'dn' || substr(m.etapa, 3)))
          OR (etapa ^@ 'pa' AND EXISTS (SELECT 1 FROM read_parquet('%1$s') d WHERE d.id = m.id AND d.etapa = 'pn' || substr(m.etapa, 3))))",
  file.path(OUT2, "pbh_matriz.parquet")))
nan_rest <- q("SELECT count(*) FROM mz WHERE isnan(lat) OR isnan(lon)")[[1]]
ORDENS <- list(
  B = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "dn04", "da04"),
  G = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "pn01", "pn02", "pn03", "pa01", "pa02", "pa03", "dn04", "da04"),
  U = c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03", "pa01", "da02", "pa02", "da03", "pa03", "dn04", "da04"))
ordem_da_matriz <- function(o) {  # SQL: id, etapa, lat, lon, logradouro_encontrado da primeira candidata na ordem o
  duckdb::duckdb_register(con, "rk", data.frame(etapa = o, rk = seq_along(o)), overwrite = TRUE)
  "SELECT mz.* FROM mz JOIN rk USING (etapa) QUALIFY row_number() OVER (PARTITION BY id ORDER BY rk) = 1"
}
res <- list()
for (o in names(ORDENS)) {
  sq <- ordem_da_matriz(ORDENS[[o]])
  r <- q(sprintf("WITH m AS (%s), real AS (SELECT id, tipo_resultado t, lat, lon, logradouro_encontrado l FROM read_parquet('%s'))
    SELECT '%s' ordem, count(*) n_real_bloco, sum((m.id IS NULL)::INT) falta_na_matriz,
      sum((m.etapa IS DISTINCT FROM real.t)::INT) tipo_dif,
      sum((abs(m.lat - real.lat) > 1e-9 OR abs(m.lon - real.lon) > 1e-9)::INT) ponto_dif,
      sum((m.logradouro_encontrado IS DISTINCT FROM real.l)::INT) rua_dif,
      (SELECT count(*) FROM m WHERE id NOT IN (SELECT id FROM real WHERE regexp_matches(t, '^(dn|da|pn|pa)0[1-4]$'))) sobra_na_matriz
    FROM real LEFT JOIN m USING (id) WHERE regexp_matches(real.t, '^(dn|da|pn|pa)0[1-4]$')", sq, file.path(OUT2, sprintf("pbh_cad_%s.parquet", o)), o))
  res[[o]] <- r
}
r <- do.call(rbind, res); print(r, row.names = FALSE)
cat("NaN restantes na matriz depois de tirar as inalcançáveis:", nan_rest, "\n")
ok <- nan_rest == 0 && all(r$falta_na_matriz == 0, r$tipo_dif == 0, r$ponto_dif == 0, r$rua_dif == 0, r$sobra_na_matriz == 0)
cat(if (ok) "PORTAO OK\n" else "PORTAO FALHOU\n")
writeLines(c(capture.output(print(r, row.names = FALSE)), paste("NaN restantes:", nan_rest), if (ok) "PORTAO OK" else "PORTAO FALHOU"),
           file.path(SAI, "pbh_matriz_portao.txt"))
x(sprintf("COPY mz TO '%s'", file.path(OUT2, "pbh_matriz_alcancavel.parquet")))
