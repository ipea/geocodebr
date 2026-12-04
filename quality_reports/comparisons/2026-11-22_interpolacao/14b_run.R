# Issue #127 — verdade simulada: roda uma ORDEM no input pareado, com o cache de rascunho (X removido).
# Uso: Rscript 14b_run.R <A|J|B|G|U> <exato|typo> [n<linhas>]
#      Rscript 14b_run.R pkg controle      (pacote sem override, cache normal, só as linhas de controle: portão 1)
# Saída: OUT2/o14_<variante>_<ordem>[_n].parquet (todas as colunas de resultado_completo = TRUE); saidas/o14_etapas.csv
args <- commandArgs(trailingOnly = TRUE)
ORD <- args[1]; VAR <- args[2]; NLIM <- if (length(args) > 2) as.integer(sub("^n", "", args[3])) else NA_integer_
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
FIM <- c("dl01", "pl01", "dl02", "pl02", "dl03", "pl03", "dl04", "dc01", "dc02", "db01", "dm01")
ORDENS <- list(   # = 13b_run.R
  A = c("dn01", "da01", "pn01", "pa01", "dn02", "da02", "pn02", "pa02", "dn03", "da03", "pn03", "pa03", "dn04", "da04"),
  J = c("dn01", "dn02", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "dn03", "da03", "pn03", "pa03", "dn04", "da04"),
  B = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "dn04", "da04"),
  G = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "pn01", "pn02", "pn03", "pa01", "pa02", "pa03", "dn04", "da04"),
  U = c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03", "pa01", "da02", "pa02", "da03", "pa03", "dn04", "da04"))  # 30/11: B + regra 2
stopifnot(ORD %in% c(names(ORDENS), "pkg"), VAR %in% c("exato", "typo", "controle"))

carregar_geocodebr()
ns <- asNamespace("geocodebr")
stopifnot(!geocodebr:::usar_callr(), identical(get("all_possible_match_types", ns), c(ORDENS$A, FIM)))
troca <- function(nm, obj) { if (bindingIsLocked(nm, ns)) unlockBinding(nm, ns); assign(nm, obj, envir = ns) }
LOG <- new.env(); LOG$l <- list()
if (ORD != "pkg") {
  ordem <- c(ORDENS[[ORD]], FIM); troca("all_possible_match_types", ordem)
  C14 <- file.path(OUT2, "cache_o14"); troca("listar_pasta_cache", function() C14)   # só neste processo
  stopifnot(geocodebr::listar_pasta_cache() == C14)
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
arq <- file.path(OUT2, sprintf("o14_input_%s.parquet", if (VAR == "typo") "typo" else "exato"))
df <- as.data.frame(arrow::read_parquet(arq))
if (VAR == "controle") df <- df[df$id >= 900000, ]
if (!is.na(NLIM)) df <- df[df$id %in% sort(df$id[df$id < 900000])[seq_len(min(NLIM, sum(df$id < 900000)))], ]
campos <- definir_campos(estado = "estado", municipio = "municipio", logradouro = "logradouro",
                         numero = "numero", cep = "cep", localidade = "localidade")
t <- system.time(r <- geocode(df, campos, resultado_completo = TRUE, resolver_empates = TRUE,
                              verboso = FALSE, cache = TRUE))[["elapsed"]]
r <- as.data.frame(r)
if (ORD != "pkg") {
  etapas <- do.call(rbind, LOG$l)
  stopifnot(identical(etapas$etapa, ordem[ordem %in% etapas$etapa]))   # portão 1: sequência registrada = pretendida
  arqe <- file.path(SAI, "o14_etapas.csv")
  write.table(cbind(variante = VAR, ordem = ORD, n_input = nrow(df), pos = seq_len(nrow(etapas)), etapas), arqe, sep = ",",
              row.names = FALSE, col.names = !file.exists(arqe), append = file.exists(arqe))
}
suf <- if (is.na(NLIM)) "" else sprintf("_n%d", NLIM)
arrow::write_parquet(r, file.path(OUT2, sprintf("o14_%s_%s%s.parquet", VAR, ORD, suf)))
cat(ORD, VAR, nrow(df), "entradas,", nrow(r), "linhas,", round(t, 1), "s\n")
