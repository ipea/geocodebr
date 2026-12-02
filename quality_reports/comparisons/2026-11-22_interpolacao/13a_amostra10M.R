# Issue #127 (ordem dos match types) — amostra aleatória de 10 M do CadÚnico (plano 2026-11-24_ordem-match-types.md).
# As 10 M linhas de menor hash(id::VARCHAR || 'ordem127'); rk = posição nessa ordem (rk <= 1e6 = subamostra de 1 M).
# Hash concatenado, não hash(id, 'tag'): ver [LEARN:duckdb] no MEMORY.md.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
IN43 <- file.path(REPO, "sample_data/cadunico_43M_202312_R.parquet")
A10  <- file.path(OUT2, "cad10M_ordem127.parquet")
con <- DBI::dbConnect(duckdb::duckdb()); DBI::dbExecute(con, "SET threads = 16")
DBI::dbExecute(con, sprintf("
  COPY (
    SELECT id, abbrev_state, code_muni, logradouro, numero, cep, bairro, rk FROM (
      SELECT id, abbrev_state, code_muni, logradouro, numero, cep, bairro,
             row_number() OVER (ORDER BY hash(id::VARCHAR || 'ordem127'), id) AS rk
      FROM read_parquet('%s'))
    WHERE rk <= 10000000 ORDER BY id
  ) TO '%s' (FORMAT parquet)", IN43, A10))
q <- function(src) DBI::dbGetQuery(con, sprintf("
  SELECT abbrev_state AS uf, count(*) AS n, sum((cep IS NULL)::INT) AS sem_cep,
         sum((numero IS NULL)::INT) AS sem_numero, sum((bairro IS NULL)::INT) AS sem_bairro
  FROM read_parquet('%s') GROUP BY ALL", src))
a <- q(IN43); b <- q(A10)
m <- merge(a, b, by = "uf", suffixes = c("_43M", "_10M"))
m$p_43M <- 100 * m$n_43M / sum(m$n_43M); m$p_10M <- 100 * m$n_10M / sum(m$n_10M)
falt <- function(d) round(100 * c(sem_cep = sum(d$sem_cep), sem_numero = sum(d$sem_numero),
                                  sem_bairro = sum(d$sem_bairro)) / sum(d$n), 3)
sink(file.path(SAI, "ordem_amostra10M.txt"))
cat("Amostra 10 M (hash(id::VARCHAR || 'ordem127')) x base completa 43,9 M\n")
cat("linhas:", sum(b$n), "| ids distintos:",
    DBI::dbGetQuery(con, sprintf("SELECT count(DISTINCT id) FROM read_parquet('%s')", A10))[[1]], "\n")
cat("maior diferença de participação de UF (p.p.):", round(max(abs(m$p_43M - m$p_10M)), 3), "\n")
cat("% faltante:\n"); print(rbind(base_43M = falt(a), amostra_10M = falt(b)))
print(data.frame(uf = m$uf, p_43M = round(m$p_43M, 3), p_10M = round(m$p_10M, 3)), row.names = FALSE)
sink()
DBI::dbDisconnect(con, shutdown = TRUE)
cat(readLines(file.path(SAI, "ordem_amostra10M.txt")), sep = "\n")
