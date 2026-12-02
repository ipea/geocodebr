# Issue #127 — matriz de candidatas em BH (plano quality_reports/plans/2026-11-30_espaco-de-ordens-bh.md).
# Roda as 14 etapas numeradas nas 320.977 linhas do CadÚnico de BH SEM apagar as linhas encontradas
# (update_input_db neutralizado) e resolve empates POR ETAPA (trata_empates envolvido). Resultado: para cada linha,
# todas as etapas que casariam e o ponto que cada uma daria.
# Saída: OUT2/pbh_matriz.parquet (id, etapa, lat, lon, logradouro_encontrado, desvio_metros)
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
NUM <- c("dn01", "dn02", "dn03", "dn04", "da01", "da02", "da03", "da04", "pn01", "pn02", "pn03", "pa01", "pa02", "pa03")
# ordem de execução: qualquer ordem válida serve (sem DELETE a ordem não muda as candidatas); pn01 antes de pn02/pn03
EXEC <- c("dn01", "dn02", "dn03", "dn04", "da01", "da02", "da03", "da04", "pn01", "pa01", "pn02", "pa02", "pn03", "pa03")
carregar_geocodebr()
ns <- asNamespace("geocodebr")
troca <- function(nm, obj) { if (bindingIsLocked(nm, ns)) unlockBinding(nm, ns); assign(nm, obj, envir = ns) }
troca("all_possible_match_types", EXEC)
troca("update_input_db", function(con, update_tb = "input_padrao_db", reference_tb, match_type = NULL) 0L)  # 0: o laço nunca sai cedo
orig_emp <- get("trata_empates_geocode_duckdb", ns)
ARQ <- file.path(OUT2, "pbh_matriz_tmp.parquet")
troca("trata_empates_geocode_duckdb", function(con, resultado_completo, resolver_empates, verboso) {
  DBI::dbExecute(con, "ALTER TABLE output_db RENAME TO all_out")
  partes <- character(0)
  for (s in EXEC) {
    DBI::dbExecute(con, sprintf("CREATE TABLE output_db AS SELECT * FROM all_out WHERE tipo_resultado = '%s'", s))
    n <- orig_emp(con, resultado_completo, resolver_empates, FALSE)
    tb <- if (n == 0) "output_db" else "output_db2"
    nm <- paste0("cand_", s)
    DBI::dbExecute(con, sprintf("CREATE TABLE %s AS SELECT tempidgeocodebr, '%s' AS etapa, lat, lon,
                                 logradouro_encontrado, desvio_metros FROM %s", nm, s, tb))
    DBI::dbExecute(con, sprintf("DROP TABLE IF EXISTS %s", tb)); DBI::dbExecute(con, "DROP TABLE IF EXISTS output_db")
    partes <- c(partes, nm)
  }
  DBI::dbExecute(con, sprintf("COPY (%s) TO '%s'", paste("SELECT * FROM", partes, collapse = " UNION ALL "), ARQ))
  # devolve ao pipeline só dn01, para ele terminar normalmente (o resultado final é descartado)
  DBI::dbExecute(con, "CREATE TABLE output_db AS SELECT * FROM all_out WHERE tipo_resultado = 'dn01'")
  orig_emp(con, resultado_completo, resolver_empates, FALSE)
})
IN43 <- file.path(REPO, "sample_data/cadunico_43M_202312_R.parquet")
con0 <- DBI::dbConnect(duckdb::duckdb())
df <- DBI::dbGetQuery(con0, sprintf("SELECT id, abbrev_state, code_muni, logradouro, numero, cep, bairro
  FROM read_parquet('%s') WHERE code_muni = 3106200 ORDER BY id", IN43))
campos <- definir_campos(estado = "abbrev_state", municipio = "code_muni", logradouro = "logradouro",
                         numero = "numero", cep = "cep", localidade = "bairro")
t <- system.time(invisible(geocode(df, campos, resultado_completo = TRUE, resolver_empates = TRUE,
                                   verboso = FALSE, cache = TRUE)))[["elapsed"]]
# tempidgeocodebr = posição da linha no input (geocode.R: 1:nrow) -> id
duckdb::duckdb_register(con0, "ids", data.frame(tempidgeocodebr = seq_len(nrow(df)), id = df$id))
DBI::dbExecute(con0, sprintf("COPY (SELECT i.id, m.etapa, m.lat, m.lon, m.logradouro_encontrado, m.desvio_metros
  FROM read_parquet('%s') m JOIN ids i USING (tempidgeocodebr) ORDER BY i.id, m.etapa) TO '%s'",
  ARQ, file.path(OUT2, "pbh_matriz.parquet")))
print(DBI::dbGetQuery(con0, sprintf("SELECT etapa, count(*) n, count(DISTINCT id) ids, sum(isnan(lat)::INT) nan
  FROM read_parquet('%s') GROUP BY 1 ORDER BY 1", file.path(OUT2, "pbh_matriz.parquet"))))
DBI::dbDisconnect(con0, shutdown = TRUE); unlink(ARQ)
cat("tempo", round(t, 1), "s\n")
