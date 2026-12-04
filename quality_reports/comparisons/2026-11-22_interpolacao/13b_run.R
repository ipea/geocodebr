# Issue #127 — geocode() ponta a ponta por ORDEM dos match types (plano 2026-11-24_ordem-match-types.md).
# Uso: Rscript 13b_run.R <ordem A–U, W1> <rodada> [base 10M|43M|1M|n<linhas>]   (43M: base inteira, rodadas 31+)
#   10M: resultado_completo = FALSE (tempo; rodada 0 = aquecimento, descartada); grava o output só na rodada 1
#   1M : resultado_completo = TRUE (empate, onde o match foi achado); não entra no tempo
# Cada chamada é um processo novo. A ordem é trocada sobrescrevendo all_possible_match_types no namespace
# (lido só em geocode.R e tabelas_necessarias()); nenhum arquivo do pacote é alterado.
args <- commandArgs(trailingOnly = TRUE)
ORD <- args[1]; RODADA <- as.integer(args[2]); BASE <- if (length(args) > 2) args[3] else "10M"
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")

FIM <- c("dl01", "pl01", "dl02", "pl02", "dl03", "pl03", "dl04", "dc01", "dc02", "db01", "dm01")
ORDENS <- list(
  A = c("dn01", "da01", "pn01", "pa01", "dn02", "da02", "pn02", "pa02", "dn03", "da03", "pn03", "pa03", "dn04", "da04"),
  B = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "dn04", "da04"),
  C = c("dn01", "dn02", "dn03", "dn04", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "da04"),
  D = c("dn01", "dn02", "dn03", "dn04", "pn01", "pn02", "pn03", "da01", "da02", "da03", "da04", "pa01", "pa02", "pa03"),
  E = c("dn01", "da01", "dn02", "da02", "dn03", "da03", "dn04", "da04", "pn01", "pa01", "pn02", "pa02", "pn03", "pa03"),
  # rodada 2 (24/11): hierarquia d > p, n > a, chave 4 mais fraca, e desvios pela chave CEP/bairro
  F = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "pn01", "pa01", "pn02", "pa02", "pn03", "pa03", "dn04", "da04"),
  G = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "pn01", "pn02", "pn03", "pa01", "pa02", "pa03", "dn04", "da04"),
  H = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "dn04", "da04", "pn01", "pa01", "pn02", "pa02", "pn03", "pa03"),
  I = c("dn01", "dn02", "dn03", "da01", "da02", "da03", "dn04", "pn01", "pa01", "pn02", "pa02", "pn03", "pa03", "da04"),
  J = c("dn01", "dn02", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "dn03", "da03", "pn03", "pa03", "dn04", "da04"),
  K = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "da03", "pn02", "pa02", "pn03", "pa03", "dn04", "da04"),
  L = c("dn01", "dn02", "da01", "da02", "dn03", "da03", "pn01", "pa01", "pn02", "pa02", "pn03", "pa03", "dn04", "da04"),
  M = c("dn01", "pn01", "dn02", "dn03", "da01", "pa01", "da02", "pn02", "pa02", "da03", "pn03", "pa03", "dn04", "da04"),
  N = c("dn01", "dn02", "dn03", "da01", "da02", "pn01", "pa01", "pn02", "pa02", "da03", "pn03", "pa03", "dn04", "da04"),
  O = c("dn01", "dn02", "dn03", "da01", "pn01", "pa01", "da02", "pn02", "pa02", "dn04", "da03", "pn03", "pa03", "da04"),
  P = c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03", "da02", "da03", "pa01", "pa02", "pa03", "dn04", "da04"),
  # lote 3 (30/11): B + regra 2 de G (pn02/pn03 antes de pa01/pa02), sem a regra 1 (da02/da03 depois de pn01/pa01)
  U = c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03", "pa01", "da02", "pa02", "da03", "pa03", "dn04", "da04"),
  # lote 5 (30/11): W1 = todo número exato (dn01-03, pn01-03, dn04) antes de toda interpolação (lida da verdade PBH, 16c)
  W1 = c("dn01", "dn02", "dn03", "pn01", "pn02", "pn03", "dn04", "da01", "pa01", "da02", "pa02", "da03", "pa03", "da04"))
# ordens que reativam pn04/pa04/pl04 (vetor completo, bloco numerado + cauda)
FIM1 <- FIM[1:7]; FIM2 <- FIM[8:11]
COMPLETAS <- list(
  Q = c(ORDENS$B, "pn04", "pa04", FIM),
  R = c(ORDENS$B, FIM1, "pn04", "pa04", FIM2),
  S = c(ORDENS$B, FIM1, "pn04", "pa04", "pl04", FIM2),
  T = c(ORDENS$F, FIM1, "pn04", "pa04", "pl04", FIM2))
stopifnot(ORD %in% c(names(ORDENS), names(COMPLETAS)), all(vapply(ORDENS, function(o) setequal(o, ORDENS$A), TRUE)))
ordem <- if (ORD %in% names(COMPLETAS)) COMPLETAS[[ORD]] else c(ORDENS[[ORD]], FIM)

carregar_geocodebr()
ns <- asNamespace("geocodebr")
stopifnot(!geocodebr:::usar_callr(), identical(get("all_possible_match_types", ns), c(ORDENS$A, FIM)))
troca <- function(nm, obj) { if (bindingIsLocked(nm, ns)) unlockBinding(nm, ns); assign(nm, obj, envir = ns) }
troca("all_possible_match_types", ordem)
if (ORD %in% names(COMPLETAS)) {  # pn04/pa04/pl04 apontam para tabelas que não são distribuídas; usa as mesmas de dn04/da04/dl04
  mapa <- get("reference_table_by_match_type", ns)
  mapa[c("pn04", "pa04")] <- "municipio_logradouro_numero_localidade"; mapa["pl04"] <- "municipio_logradouro_localidade"
  troca("reference_table_by_match_type", mapa)
}

# log por etapa: linhas que entram, linhas inseridas, segundos, working set do processo
LOG <- new.env(); LOG$l <- list()
orig_ref <- get("reference_match_fun_by_match_type", ns)
troca("reference_match_fun_by_match_type", function(match_type) {
  f <- orig_ref(match_type)
  function(con, ...) {
    entra <- DBI::dbGetQuery(con, "SELECT count(*) FROM input_padrao_db")[[1]]
    t0 <- proc.time()[["elapsed"]]
    n <- f(con, ...)
    LOG$l[[length(LOG$l) + 1L]] <- data.frame(
      etapa = match_type, entra = entra, inseridas = n, seg = round(proc.time()[["elapsed"]] - t0, 2),
      wset_gb = round(ps::ps_memory_info(ps::ps_handle())[["wset"]] / 2^30, 2))
    n
  }
})

A10 <- file.path(OUT2, "cad10M_ordem127.parquet")
SRC <- if (BASE == "43M") file.path(REPO, "sample_data/cadunico_43M_202312_R.parquet") else A10  # 43M (01/12): base inteira
filtro <- if (BASE %in% c("10M", "43M")) "" else if (BASE == "1M") "WHERE rk <= 1000000" else sprintf("WHERE rk <= %s", sub("^n", "", BASE))
con0 <- DBI::dbConnect(duckdb::duckdb())
df <- DBI::dbGetQuery(con0, sprintf(
  "SELECT id, abbrev_state, code_muni, logradouro, numero, cep, bairro FROM read_parquet('%s') %s ORDER BY id", SRC, filtro))
DBI::dbDisconnect(con0, shutdown = TRUE)
campos <- definir_campos(estado = "abbrev_state", municipio = "code_muni", logradouro = "logradouro",
                         numero = "numero", cep = "cep", localidade = "bairro")
invisible(gc())
COMPLETO <- !BASE %in% c("10M", "43M")

t <- system.time(r <- geocode(df, campos, resultado_completo = COMPLETO, resolver_empates = TRUE,
                              verboso = FALSE, cache = TRUE))[["elapsed"]]
pico <- ps::ps_memory_info(ps::ps_handle())[["peak_wset"]] / 2^30
etapas <- do.call(rbind, LOG$l)
stopifnot(identical(etapas$etapa, ordem[ordem %in% etapas$etapa]))   # portão: sequência registrada = pretendida

lin <- data.frame(base = BASE, n = nrow(df), ordem = ORD, rodada = RODADA, seg = round(t, 1),
                  seg_laco = round(sum(etapas$seg), 1), pico_gb = round(pico, 2), wset_laco_gb = max(etapas$wset_gb),
                  n_saida = nrow(r), n_etapas = nrow(etapas), quando = format(Sys.time()))
grava <- function(d, arq) write.table(d, arq, sep = ",", row.names = FALSE, col.names = !file.exists(arq),
                                      append = file.exists(arq))
grava(lin, file.path(SAI, "ordem_tempo.csv"))
grava(cbind(base = BASE, ordem = ORD, rodada = RODADA, pos = seq_len(nrow(etapas)), etapas), file.path(SAI, "ordem_etapas.csv"))
print(lin); print(etapas)
r <- as.data.frame(r)
if (COMPLETO) {
  cols <- intersect(c("id", "lat", "lon", "tipo_resultado", "empate", "contagem_cnefe", "desvio_metros",
                      "cep_encontrado", "localidade_encontrada", "endereco_encontrado"), names(r))
  arrow::write_parquet(r[, cols], file.path(OUT2, sprintf("ordem_%s_%s.parquet", BASE, ORD)))
} else if (BASE == "43M" && RODADA == 31L) {  # 43M: grava o output na primeira rodada
  arrow::write_parquet(r[, c("id", "lat", "lon", "tipo_resultado")], file.path(OUT2, sprintf("ordem_43M_%s.parquet", ORD)))
} else if (BASE == "10M" && RODADA %in% c(1L, 11L) ||
           (RODADA %in% c(21L, 41L) && !file.exists(file.path(OUT2, sprintf("ordem_10M_%s.parquet", ORD))))) {  # lotes 3 e 5: só ordens novas
  arrow::write_parquet(r[, c("id", "lat", "lon", "tipo_resultado")], file.path(OUT2, sprintf("ordem_10M_%s.parquet", ORD)))
}
