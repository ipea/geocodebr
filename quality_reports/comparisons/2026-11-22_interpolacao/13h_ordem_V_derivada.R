# V = B com da02 antes de pa01 e da03 antes de pa02/pn03. Derivação exata a partir de B e G:
#   V = G nas linhas (B=pa01 & G=da02) ou (B in pa02,pn03 & G=da03); senão V = B.
# Portão: a mesma regra reconstrói K (B com da03 antes de pn02/pa02) => (B in pn02,pa02 & G=da03).
library(duckdb); con <- dbConnect(duckdb()); dbExecute(con, "SET threads=4")
D <- "C:/Users/r1701707/AppData/Local/Temp/2/claude/33618e22a2702c6c/427a6eaf-071a-41dc-9168-5d59170fbe46/scratchpad/interp"
f <- function(o) sprintf("read_parquet('%s/ordem_10M_%s.parquet')", D, o)
q <- function(s) dbGetQuery(con, s)

deriva <- function(cond) sprintf("SELECT b.id, CASE WHEN %s THEN g.tipo_resultado ELSE b.tipo_resultado END tipo,
   CASE WHEN %1$s THEN g.lat ELSE b.lat END lat, CASE WHEN %1$s THEN g.lon ELSE b.lon END lon, b.tipo_resultado tb
   FROM %s b JOIN %s g USING (id)", cond, f("B"), f("G"))
condK <- "(b.tipo_resultado IN ('pn02','pa02') AND g.tipo_resultado='da03')"
condV <- "((b.tipo_resultado='pa01' AND g.tipo_resultado='da02') OR (b.tipo_resultado IN ('pa02','pn03') AND g.tipo_resultado='da03'))"
cat("\nPortao K derivado vs K real (tipo diferente | ponto > 1e-9):\n")
print(q(sprintf("SELECT count(*) n, sum((d.tipo IS DISTINCT FROM k.tipo_resultado)::INT) tipo_dif,
  sum((abs(d.lat-k.lat)>1e-9 OR abs(d.lon-k.lon)>1e-9)::INT) pt_dif FROM (%s) d JOIN %s k USING (id)", deriva(condK), f("K"))))
dbExecute(con, sprintf("CREATE TABLE v AS %s", deriva(condV)))
cat("\nV vs B: transicoes\n"); print(q("SELECT tb, tipo tv, count(*) n FROM v WHERE tb IS DISTINCT FROM tipo GROUP BY ALL ORDER BY n DESC"))
fam <- "CASE WHEN regexp_matches(%1$s,'^(dn|pn)') THEN '1 numero' WHEN regexp_matches(%1$s,'^(da|pa)') THEN '2 numero_aprox' ELSE '3 resto' END"
print(q(sprintf("SELECT fam, round(100.0*n/sum(n) OVER (),3) p FROM (SELECT %s fam, count(*) n FROM v GROUP BY 1) ORDER BY 1", sprintf(fam,"tipo"))))
# mudancas vs A, mesmo criterio do 13e (tipo diferente ou ponto > 1 m)
hav <- "2*6371000*asin(sqrt(pow(sin(radians(%3$s-%1$s)/2),2)+cos(radians(%1$s))*cos(radians(%3$s))*pow(sin(radians(%4$s-%2$s)/2),2)))"
for (ref in c("A","B")) print(q(sprintf("SELECT '%s' AS referencia, sum(m::INT) mudam, round(median(d) FILTER (m)) med_m, round(100*avg((d>1000)::INT) FILTER (m),1) p_1km
  FROM (SELECT (tipo IS DISTINCT FROM tipo_resultado OR d>1) m, d FROM (SELECT v.*, r.tipo_resultado, %s d FROM v JOIN %s r USING (id)) x) y", ref,
  sprintf(hav,"v.lat","v.lon","r.lat","r.lon"), f(ref))) )
# BH: grava pbh_cad_V.parquet a partir de pbh_cad_B/G (linhas inteiras)
pb <- function(o) sprintf("read_parquet('%s/pbh_cad_%s.parquet')", D, o)
cb <- gsub("tipo_resultado", "b.tipo_resultado", gsub("g.tipo_resultado", "G_T", condV)); cb <- gsub("G_T", "g.tipo_resultado", cb)
dbExecute(con, sprintf("COPY (SELECT g.* FROM %s b JOIN %s g USING (id) WHERE %s UNION ALL
  SELECT b.* FROM %s b JOIN %s g USING (id) WHERE NOT %s ORDER BY id) TO '%s/pbh_cad_V.parquet'",
  pb("B"), pb("G"), condV, pb("B"), pb("G"), condV, D))
print(q(sprintf("SELECT count(*), count(DISTINCT id) FROM read_parquet('%s/pbh_cad_V.parquet')", D)))
