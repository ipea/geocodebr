# Issue #127 (01/12): os saltos de dn04 em W1 vêm de logradouros "de confusão" (RUA A, RUA 10, RUA UM...)?
# Flag = mesmo regex de cria_col_logradouro_confusao() (R/utils.R). Em dn04 o logradouro encontrado é o próprio
# logradouro padronizado do input (join exato), então o flag é calculado sobre ele.
# Parte 1: BH, verdade PBH — linhas em que W1 escolhe dn04 e U escolhe outra etapa.
# Parte 2: 10 M — linhas em que U -> W1 vira dn04 (logradouro do input padronizado com enderecobr).
# Saída: saidas/dn04_confusao.txt
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
sink(file.path(SAI, "dn04_confusao.txt"), split = TRUE); options(width = 200)
con <- con_interp(threads = 16L, file = ":memory:"); q <- function(s) DBI::dbGetQuery(con, s); x <- function(s) invisible(DBI::dbExecute(con, s))
ext <- paste0("(", paste("RUA", c("UM","DOIS","TRES","QUATRO","CINCO","SEIS","SETE","OITO","NOVE","DEZ","ONZE","DOZE","TREZE"), collapse = "|"), ")$")
x(paste0(r"{CREATE MACRO confusao(l) AS (regexp_matches(l, '^(RUA|TRAVESSA|RAMAL|BECO|BLOCO|AVENIDA|RODOVIA|ESTRADA)\s+([A-Z]{1,2}-?|[0-9]{1,3}|[A-Z]{1,2}-?[0-9]{1,3}|[A-Z]{1,2}\s+[0-9]{1,3}|[0-9]{1,3}-?[A-Z]{1,2})(\s+KM( \d+)?)?$') OR regexp_matches(l, '}",
  ext, r"{')) AND NOT regexp_matches(l, '\bDE (JANEIRO|FEVEREIRO|MARCO|ABRIL|MAIO|JUNHO|JULHO|AGOSTO|SETEMBRO|OUTUBRO|NOVEMBRO|DEZEMBRO)\b')}"))
stopifnot(q("SELECT confusao('RUA A') a, confusao('RUA 10') b, confusao('RUA DOIS') c, NOT confusao('RUA 15 DE NOVEMBRO') d, NOT confusao('RUA DA BAHIA') e")[1, ] |> unlist() |> all())

U  <- c("dn01","dn02","dn03","da01","pn01","pn02","pn03","pa01","da02","pa02","da03","pa03","dn04","da04")
W1 <- c("dn01","dn02","dn03","pn01","pn02","pn03","dn04","da01","pa01","da02","pa02","da03","pa03","da04")
duckdb::duckdb_register(con, "rk", data.frame(etapa = U, rU = seq_along(U), rW = match(U, W1)))
x(sprintf("CREATE TABLE s AS SELECT s.*, mz.lat, mz.lon, mz.logradouro_encontrado lg, rk.rU, rk.rW FROM read_parquet('%s') s
  JOIN read_parquet('%s') mz USING (id, etapa) JOIN rk USING (etapa)",
  file.path(OUT2, "pbh_cand_score2.parquet"), file.path(OUT2, "pbh_matriz_alcancavel.parquet")))
x("CREATE TABLE par AS
  WITH u AS (SELECT * FROM s QUALIFY row_number() OVER (PARTITION BY id ORDER BY rU) = 1),
       w AS (SELECT * FROM s QUALIFY row_number() OVER (PARTITION BY id ORDER BY rW) = 1)
  SELECT w.id, u.etapa eU, w.lg, confusao(w.lg) conf, w.nivel, w.chave_ok, u.erro erroU, w.erro erroW,
         hav(u.lat, u.lon, w.lat, w.lon) salto
  FROM u JOIN w USING (id) WHERE w.etapa = 'dn04' AND u.etapa <> 'dn04'")
cat("== Parte 1: BH, linhas em que W1 = dn04 e U = outra etapa, com verdade (T1/T2)\n")
cat("acerto = ponto a <= 100 m da casa verdadeira; leitura 'chave' = só linhas cuja casa verdadeira bate o CEP/bairro do input\n")
for (leit in c("todas", "chave")) {
  cat(sprintf("\n-- leitura %s\n", leit))
  print(q(sprintf("SELECT conf AS confusao,
      CASE WHEN salto < 100 THEN '1 <100 m' WHEN salto < 1000 THEN '2 100 m-1 km' ELSE '3 >1 km' END salto,
      count(*) linhas, sum((erroW <= 100)::INT) W1_acerta, sum((erroU <= 100)::INT) U_acerta,
      sum((erroW < erroU - 1)::INT) W1_mais_perto, sum((erroU < erroW - 1)::INT) U_mais_perto
    FROM par WHERE nivel IN ('T1','T2') %s GROUP BY ALL ORDER BY 1, 2", if (leit == "chave") "AND chave_ok" else "")), row.names = FALSE)
}
cat("\nlinhas W1=dn04 (U outra) por flag, com e sem verdade:\n")
print(q("SELECT conf, count(*) linhas, round(100*avg((salto > 1000)::INT),1) p_salto_1km FROM par GROUP BY 1 ORDER BY 1"), row.names = FALSE)
cat("\nlogradouros 'de confusão' mais comuns nesse grupo:\n")
print(q("SELECT lg, count(*) n FROM par WHERE conf GROUP BY 1 ORDER BY 2 DESC LIMIT 12"), row.names = FALSE)

cat("\n== Parte 2: 10 M, U -> W1 vira dn04\n")
f <- function(o) sprintf("read_parquet('%s')", file.path(OUT2, sprintf("ordem_10M_%s.parquet", o)))
ch <- q(sprintf("SELECT u.id, hav(u.lat, u.lon, w.lat, w.lon) salto, i.logradouro
  FROM %s u JOIN %s w USING (id) JOIN read_parquet('%s') i USING (id)
  WHERE w.tipo_resultado = 'dn04' AND u.tipo_resultado <> 'dn04'", f("U"), f("W1"), file.path(OUT2, "cad10M_ordem127.parquet")))
ch$lg <- enderecobr::padronizar_logradouros(ch$logradouro)
duckdb::duckdb_register(con, "ch", ch[, c("id", "salto", "lg")])
print(q("SELECT confusao(lg) confusao, count(*) linhas, round(100*avg((salto > 1000)::INT),1) p_salto_1km,
    round(median(salto)) med_m, sum((salto > 1000)::INT) saltos_1km FROM ch GROUP BY 1 ORDER BY 1"), row.names = FALSE)
cat("\nparcela dos saltos > 1 km que são de logradouro de confusão:\n")
print(q("SELECT round(100*avg(confusao(lg)::INT) FILTER (salto > 1000), 1) pct_conf_entre_saltos_1km,
               round(100*avg(confusao(lg)::INT), 1) pct_conf_entre_todas FROM ch"), row.names = FALSE)
sink(); DBI::dbDisconnect(con, shutdown = TRUE)
