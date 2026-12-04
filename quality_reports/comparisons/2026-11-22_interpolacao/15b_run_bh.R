# Issue #127 — verdade PBH: roda uma ORDEM nas 320.977 linhas do CadÚnico de Belo Horizonte
# (plano quality_reports/plans/2026-11-29_pbh-verdade-regras-G.md).
# Uso: Rscript 15b_run_bh.R <A|B|G|U|pkg> [n<linhas>]
#   pkg = pacote sem override (portão 1: deve ser idêntico a A nas mesmas linhas)
# Saída: OUT2/pbh_cad_<ordem>[_n].parquet (resultado_completo = TRUE); saidas/pbh_etapas.csv
args <- commandArgs(trailingOnly = TRUE)
ORD <- args[1]; NLIM <- if (length(args) > 1) as.integer(sub("^n", "", args[2])) else NA_integer_
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
FIM <- c("dl01", "pl01", "dl02", "pl02", "dl03", "pl03", "dl04", "dc01", "dc02", "db01", "dm01")
ORDENS <- list(   # = 13b_run.R
  A = c("dn01", "da01", "pn01", "pa01", "dn02", "da02", "pn02", "pa02", "dn03", "da03", "pn03", "pa03", "dn04", "da04"),
  B = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "dn04", "da04"),
  G = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "pn01", "pn02", "pn03", "pa01", "pa02", "pa03", "dn04", "da04"),
  U = c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03", "pa01", "da02", "pa02", "da03", "pa03", "dn04", "da04"))  # 30/11: B + regra 2
stopifnot(ORD %in% c(names(ORDENS), "pkg"))

carregar_geocodebr()
ns <- asNamespace("geocodebr")
stopifnot(!geocodebr:::usar_callr(), identical(get("all_possible_match_types", ns), c(ORDENS$A, FIM)))
troca <- function(nm, obj) { if (bindingIsLocked(nm, ns)) unlockBinding(nm, ns); assign(nm, obj, envir = ns) }
LOG <- new.env(); LOG$l <- list()
if (ORD != "pkg") {
  ordem <- c(ORDENS[[ORD]], FIM); troca("all_possible_match_types", ordem)
  orig_ref <- get("reference_match_fun_by_match_type", ns)
  troca("reference_match_fun_by_match_type", function(match_type) {
    f <- orig_ref(match_type)
    function(con, ...) {
      entra <- DBI::dbGetQuery(con, "SELECT count(*) FROM input_padrao_db")[[1]]
      n <- f(con, ...)
      LOG$l[[length(LOG$l) + 1L]] <- data.frame(etapa = match_type, entra = entra, inseridas = n)
      n
    }
  })
}
IN43 <- file.path(REPO, "sample_data/cadunico_43M_202312_R.parquet")
con0 <- DBI::dbConnect(duckdb::duckdb())
df <- DBI::dbGetQuery(con0, sprintf(
  "SELECT id, abbrev_state, code_muni, logradouro, numero, cep, bairro FROM read_parquet('%s')
   WHERE code_muni = 3106200 ORDER BY id %s", IN43, if (is.na(NLIM)) "" else sprintf("LIMIT %d", NLIM)))
DBI::dbDisconnect(con0, shutdown = TRUE)
campos <- definir_campos(estado = "abbrev_state", municipio = "code_muni", logradouro = "logradouro",
                         numero = "numero", cep = "cep", localidade = "bairro")
t <- system.time(r <- geocode(df, campos, resultado_completo = TRUE, resolver_empates = TRUE,
                              verboso = FALSE, cache = TRUE))[["elapsed"]]
r <- as.data.frame(r)
if (ORD != "pkg") {
  etapas <- do.call(rbind, LOG$l)
  stopifnot(identical(etapas$etapa, ordem[ordem %in% etapas$etapa]))   # portão 1: sequência registrada = pretendida
  arqe <- file.path(SAI, "pbh_etapas.csv")
  write.table(cbind(ordem = ORD, n_input = nrow(df), pos = seq_len(nrow(etapas)), etapas), arqe, sep = ",",
              row.names = FALSE, col.names = !file.exists(arqe), append = file.exists(arqe))
}
suf <- if (is.na(NLIM)) "" else sprintf("_n%d", NLIM)
arrow::write_parquet(r, file.path(OUT2, sprintf("pbh_cad_%s%s.parquet", ORD, suf)))
cat(ORD, nrow(df), "entradas,", nrow(r), "linhas,", round(t, 1), "s\n")
