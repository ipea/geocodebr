# Issue #127 (01/12): verdade PBH para a ordem adotada (U) — U contra a atual (A), e a decomposição A -> B -> U.
# Usa a matriz de candidatas (16a/16b) e a casa-verdade por linha (16c, pbh_cand_score2.parquet).
# Linhas que mudam = etapa escolhida diferente. Decididas = erros diferem > 1 m. IC 95% por bootstrap agrupado por rua.
# Saída: saidas/pbh_U_vs_atual.txt
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
sink(file.path(SAI, "pbh_U_vs_atual.txt"), split = TRUE); options(width = 200)
set.seed(127)
con <- DBI::dbConnect(duckdb::duckdb()); q <- function(s) DBI::dbGetQuery(con, s)
O <- list(
  A = c("dn01","da01","pn01","pa01","dn02","da02","pn02","pa02","dn03","da03","pn03","pa03","dn04","da04"),
  B = c("dn01","dn02","dn03","da01","pn01","pa01","da02","pn02","pa02","da03","pn03","pa03","dn04","da04"),
  U = c("dn01","dn02","dn03","da01","pn01","pn02","pn03","pa01","da02","pa02","da03","pa03","dn04","da04"))
duckdb::duckdb_register(con, "rk", data.frame(etapa = O$A, rA = seq_along(O$A), rB = match(O$A, O$B), rU = match(O$A, O$U)))
DBI::dbExecute(con, sprintf("CREATE TABLE s AS SELECT s.*, rk.rA, rk.rB, rk.rU FROM read_parquet('%s') s JOIN rk USING (etapa)
  WHERE nivel IN ('T1','T2')", file.path(OUT2, "pbh_cand_score2.parquet")))
for (o in names(O)) DBI::dbExecute(con, sprintf("CREATE TABLE p%s AS SELECT id, in_log, chave_ok, etapa, erro FROM s
  QUALIFY row_number() OVER (PARTITION BY id ORDER BY r%s) = 1", o, o))

ic <- function(d) {  # % de X mais perto entre decididas, IC por bootstrap de ruas
  r <- aggregate(cbind(perto = d$x_perto, dec = d$decid) ~ in_log, d, sum)
  b <- replicate(1000, { i <- sample(nrow(r), replace = TRUE); sum(r$perto[i]) / sum(r$dec[i]) })
  sprintf("%.0f%% (%.0f-%.0f)", 100 * sum(r$perto) / sum(r$dec), 100 * quantile(b, .025), 100 * quantile(b, .975))
}
compara <- function(x, y, leitura) {
  d <- q(sprintf("SELECT a.id, a.in_log, a.etapa ea, b.etapa eb, a.erro e_a, b.erro e_b,
      CASE WHEN b.etapa IN ('dn02','dn03') THEN '1 dn02/dn03 (B)' WHEN b.etapa IN ('pn02','pn03') THEN '2 pn02/pn03 (U)' ELSE '3 outras' END grupo
    FROM p%s a JOIN p%s b USING (id) WHERE a.etapa <> b.etapa %s", x, y, if (leitura == "chave") "AND a.chave_ok" else ""))
  d$decid <- as.integer(abs(d$e_a - d$e_b) > 1); d$x_perto <- as.integer(d$e_b < d$e_a - 1)
  linha <- function(dd, g) data.frame(leitura = leitura, de = x, para = y, grupo = g, linhas = nrow(dd), ruas = length(unique(dd$in_log)),
    decididas = sum(dd$decid), para_mais_perto = if (sum(dd$decid) > 0) ic(dd) else NA,
    erro_med_de = round(median(dd$e_a)), erro_med_para = round(median(dd$e_b)),
    acerto100_de = round(100 * mean(dd$e_a <= 100), 1), acerto100_para = round(100 * mean(dd$e_b <= 100), 1),
    p500_de = round(100 * mean(dd$e_a > 500), 1), p500_para = round(100 * mean(dd$e_b > 500), 1))
  rbind(linha(d, "todas"), do.call(rbind, lapply(split(d, d$grupo), function(dd) linha(dd, dd$grupo[1]))))
}
res <- do.call(rbind, lapply(c("chave", "todas"), function(l) rbind(compara("A", "U", l), compara("A", "B", l), compara("B", "U", l))))
print(res, row.names = FALSE)
write.csv(res, file.path(SAI, "pbh_U_vs_atual.csv"), row.names = FALSE)
cat("\nbase inteira com verdade (acerto <= 100 m / > 500 m):\n")
for (l in c("chave", "todas")) for (o in names(O)) print(q(sprintf("SELECT '%s' leitura, '%s' ordem, count(*) n, round(100*avg((erro <= 100)::INT), 2) acerto,
  round(100*avg((erro > 500)::INT), 2) p500 FROM p%s %s", l, o, o, if (l == "chave") "WHERE chave_ok" else "")), row.names = FALSE)
sink(); DBI::dbDisconnect(con, shutdown = TRUE)
