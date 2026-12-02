# Issue #127 (01/12) — verificação da branch match_sequence (plano 2026-12-01_match-sequence-U.md, V1 + V2).
# V1: geocode() do pacote alterado, SEM override de ordem, no 1 M do CadÚnico, contra ordem_1M_U.parquet
#     (U por override no benchmark de 30/11): todas as colunas.
# V2: premissa do pulo do Jaro — ids casados em pa01 (pa02) já tinham similaridade depois de pn01 (pn02);
#     mais o anti-join nas tabelas do CNEFE (esperado 0).
# Uso: Rscript --vanilla 20_verifica_U_pacote.R   (fora do RStudio: sem callr). Saída: saidas/verifica_U_pacote.txt
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
sink(file.path(SAI, "verifica_U_pacote.txt"), split = TRUE); options(width = 200)
U   <- c("dn01","dn02","dn03","da01","pn01","pn02","pn03","pa01","da02","pa02","da03","pa03","dn04","da04")
FIM <- c("dl01","pl01","dl02","pl02","dl03","pl03","dl04","dc01","dc02","db01","dm01")

carregar_geocodebr()
ns <- asNamespace("geocodebr")
stopifnot(!geocodebr:::usar_callr())
stopifnot(identical(get("all_possible_match_types", ns), c(U, FIM)))   # ordem vem do pacote, sem override
cat("ordem do pacote = U: OK\n")

# instrumentação (só envolve a função; nenhum arquivo do pacote é alterado)
EV <- new.env(); EV$ids <- list()
troca <- function(nm, obj) { if (bindingIsLocked(nm, ns)) unlockBinding(nm, ns); assign(nm, obj, envir = ns) }
orig_ref <- get("reference_match_fun_by_match_type", ns)
troca("reference_match_fun_by_match_type", function(match_type) {
  f <- orig_ref(match_type)
  function(con, ...) {
    n <- f(con, ...)
    if (match_type %in% c("pn01", "pn02"))
      EV$ids[[paste0("sim_apos_", match_type)]] <- DBI::dbGetQuery(con,
        "SELECT tempidgeocodebr FROM input_padrao_db WHERE similaridade_logradouro IS NOT NULL")[[1]]
    if (match_type %in% c("pa01", "pa02"))
      EV$ids[[match_type]] <- DBI::dbGetQuery(con, sprintf(
        "SELECT DISTINCT tempidgeocodebr FROM output_db WHERE tipo_resultado = '%s'", match_type))[[1]]
    n
  }
})
# similaridade: input_padrao_db perde as linhas casadas a cada etapa; o conjunto "pós-pn0k" precisa incluir as
# linhas que pa0k vai casar, que ainda estão no input nesse momento

con0 <- DBI::dbConnect(duckdb::duckdb())
df <- DBI::dbGetQuery(con0, sprintf("SELECT id, abbrev_state, code_muni, logradouro, numero, cep, bairro
  FROM read_parquet('%s') WHERE rk <= 1000000 ORDER BY id", file.path(OUT2, "cad10M_ordem127.parquet")))
DBI::dbDisconnect(con0, shutdown = TRUE)
campos <- definir_campos(estado = "abbrev_state", municipio = "code_muni", logradouro = "logradouro",
                         numero = "numero", cep = "cep", localidade = "bairro")
t <- system.time(r <- geocode(df, campos, resultado_completo = TRUE, resolver_empates = TRUE,
                              verboso = FALSE, cache = TRUE))[["elapsed"]]
cat(sprintf("geocode 1 M: %.1f s, %d linhas\n", t, nrow(r)))
r <- as.data.frame(r)
cols <- c("id","lat","lon","tipo_resultado","empate","contagem_cnefe","desvio_metros",
          "cep_encontrado","localidade_encontrada","endereco_encontrado")
NOVO <- file.path(OUT2, "verifica_U_pacote_1M.parquet")
arrow::write_parquet(r[, cols], NOVO)

con <- DBI::dbConnect(duckdb::duckdb()); q <- function(s) DBI::dbGetQuery(con, s)
cat("\n== V1: pacote (sem override) x benchmark U por override, 1 M\n")
v1 <- q(sprintf("WITH a AS (SELECT *, row_number() OVER () rn FROM read_parquet('%s')),
                      b AS (SELECT *, row_number() OVER () rn FROM read_parquet('%s'))
  SELECT (SELECT count(*) FROM a) n_pacote, (SELECT count(*) FROM b) n_bench,
    sum((a.id IS DISTINCT FROM b.id)::INT) id_ou_ordem_dif,
    sum((a.tipo_resultado IS DISTINCT FROM b.tipo_resultado)::INT) tipo_dif,
    sum((a.empate IS DISTINCT FROM b.empate)::INT) empate_dif,
    sum((a.contagem_cnefe IS DISTINCT FROM b.contagem_cnefe)::INT) contagem_dif,
    sum((a.cep_encontrado IS DISTINCT FROM b.cep_encontrado)::INT) cep_dif,
    sum((a.localidade_encontrada IS DISTINCT FROM b.localidade_encontrada)::INT) local_dif,
    sum((a.endereco_encontrado IS DISTINCT FROM b.endereco_encontrado)::INT) endereco_dif,
    sum(((a.lat IS NULL) <> (b.lat IS NULL) OR abs(a.lat - b.lat) > 1e-9 OR abs(a.lon - b.lon) > 1e-9)::INT) ponto_dif,
    sum(((a.desvio_metros IS NULL) <> (b.desvio_metros IS NULL) OR abs(a.desvio_metros - b.desvio_metros) > 1e-9)::INT) desvio_dif
  FROM a FULL JOIN b USING (rn)", NOVO, file.path(OUT2, "ordem_1M_U.parquet")))
print(v1, row.names = FALSE)
ok1 <- v1$n_pacote == v1$n_bench && all(unlist(v1[, -(1:2)]) == 0)
cat(if (ok1) "V1 OK\n" else "V1 FALHOU\n")

cat("\n== V2a: ids casados em pa0k já tinham similaridade depois de pn0k\n")
v2 <- data.frame(etapa = c("pa01", "pa02"), casados = c(length(EV$ids$pa01), length(EV$ids$pa02)),
  fora_do_conjunto = c(length(setdiff(EV$ids$pa01, EV$ids$sim_apos_pn01)),
                       length(setdiff(EV$ids$pa02, EV$ids$sim_apos_pn02))))
print(v2, row.names = FALSE)
ok2a <- all(v2$casados > 0) && all(v2$fora_do_conjunto == 0)
cat(if (ok2a) "V2a OK\n" else "V2a FALHOU\n")

cat("\n== V2b: premissa de dados (combinações da tabela com número ausentes da tabela sem número; esperado 0)\n")
pq <- function(t) sprintf("read_parquet('%s')", file.path(CACHE, paste0(t, ".parquet")))
for (t in c("municipio_logradouro_numero_cep_localidade", "municipio_logradouro_cep_localidade",
            "municipio_logradouro_numero_localidade", "municipio_logradouro_localidade"))
  cat(t, ":", paste(names(q(sprintf("SELECT * FROM %s LIMIT 0", pq(t)))), collapse = ", "), "\n")
v2b <- rbind(
  q(sprintf("SELECT 'logr+cep+localidade (pa01 x pn01)' caso, count(*) faltam FROM (SELECT DISTINCT estado, municipio, logradouro, cep, localidade FROM %s)
     ANTI JOIN (SELECT DISTINCT estado, municipio, logradouro, cep, localidade FROM %s) USING (estado, municipio, logradouro, cep, localidade)",
     pq("municipio_logradouro_numero_cep_localidade"), pq("municipio_logradouro_cep_localidade"))),
  q(sprintf("SELECT 'logr+cep (pa02 x pn02)' caso, count(*) faltam FROM (SELECT DISTINCT estado, municipio, logradouro, cep FROM %s)
     ANTI JOIN (SELECT DISTINCT estado, municipio, logradouro, cep FROM %s) USING (estado, municipio, logradouro, cep)",
     pq("municipio_logradouro_numero_cep_localidade"), pq("municipio_logradouro_cep_localidade"))),
  q(sprintf("SELECT 'logr+localidade (pa03 x pn03)' caso, count(*) faltam FROM (SELECT DISTINCT estado, municipio, logradouro, localidade FROM %s)
     ANTI JOIN (SELECT DISTINCT estado, municipio, logradouro, localidade FROM %s) USING (estado, municipio, logradouro, localidade)",
     pq("municipio_logradouro_numero_localidade"), pq("municipio_logradouro_localidade"))))
print(v2b, row.names = FALSE)
ok2b <- all(v2b$faltam == 0)
cat(if (ok2b) "V2b OK\n" else "V2b FALHOU\n")
cat(if (ok1 && ok2a && ok2b) "\nVERIFICACAO OK\n" else "\nVERIFICACAO COM FALHA\n")
sink(); DBI::dbDisconnect(con, shutdown = TRUE)
