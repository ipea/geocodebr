# Issue #127 — compara tempo e resultado das 5 ordens (plano 2026-11-24_ordem-match-types.md).
# Lê saidas/ordem_tempo.csv, saidas/ordem_etapas.csv e OUT2/ordem_{10M,1M}_{A..E}.parquet.
# Escreve saidas/ordem_resultados.txt e os CSVs ordem_*.csv usados no relatório e na figura.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
ORD <- c("A", "B", "C", "D", "E"); ALT <- ORD[-1]
con <- con_interp(threads = 16L, file = ":memory:")
q <- function(...) DBI::dbGetQuery(con, sprintf(...))
x <- function(...) invisible(DBI::dbExecute(con, sprintf(...)))
fam <- "CASE WHEN %1$s ~ '^(dn|pn)' THEN '1 número exato' WHEN %1$s ~ '^(da|pa)' THEN '2 número aproximado'
             WHEN %1$s ~ '^(dl|pl)' THEN '3 logradouro' ELSE '4 cep/bairro/município' END"
sink(file.path(SAI, "ordem_resultados.txt")); on.exit(sink())
options(width = 200)

# ---------------------------------------------------------------- tempo
tp <- read.csv(file.path(SAI, "ordem_tempo.csv")); tp <- tp[tp$base == "10M" & tp$rodada >= 1, ]
w <- reshape(tp[, c("ordem", "rodada", "seg")], idvar = "rodada", timevar = "ordem", direction = "wide")
names(w) <- sub("seg\\.", "", names(w)); w <- w[order(w$rodada), c("rodada", ORD)]
rz <- cbind(rodada = w$rodada, round(w[, ALT] / w$A, 3))
cat("== TEMPO geocode() 10 M, segundos por rodada (quadrado latino; rodada 0 de aquecimento descartada)\n"); print(w, row.names = FALSE)
cat("\n== razão X/A por rodada\n"); print(rz, row.names = FALSE)
res_t <- data.frame(ordem = ORD,
  seg_mediana = sapply(ORD, function(o) median(w[[o]])), seg_min = sapply(ORD, function(o) min(w[[o]])),
  seg_max = sapply(ORD, function(o) max(w[[o]])),
  razao_mediana = c(1, sapply(ALT, function(o) median(rz[[o]]))),
  rodadas_acima_1.10 = c(0, sapply(ALT, function(o) sum(rz[[o]] > 1.10))),
  rodadas_abaixo_0.90 = c(0, sapply(ALT, function(o) sum(rz[[o]] < 0.90))),
  pico_gb = sapply(ORD, function(o) median(tp$pico_gb[tp$ordem == o])),
  wset_laco_gb = sapply(ORD, function(o) median(tp$wset_laco_gb[tp$ordem == o])))
res_t$veredito <- with(res_t, ifelse(rodadas_acima_1.10 >= 4, "mais lenta", ifelse(rodadas_abaixo_0.90 >= 4, "mais rápida",
                                     "sem diferença detectável")))
res_t$veredito[1] <- "referência"
cat("\n== resumo de tempo e memória (mediana de 5 rodadas; regra: fora de ±10% em >= 4 de 5 rodadas)\n"); print(res_t, row.names = FALSE)
write.csv(res_t, file.path(SAI, "ordem_tempo_resumo.csv"), row.names = FALSE)
write.csv(rz, file.path(SAI, "ordem_tempo_razao.csv"), row.names = FALSE)
wl <- reshape(tp[, c("ordem", "rodada", "seg_laco")], idvar = "rodada", timevar = "ordem", direction = "wide")
names(wl) <- sub("seg_laco\\.", "", names(wl)); wl <- wl[order(wl$rodada), c("rodada", ORD)]
rzl <- cbind(rodada = wl$rodada, round(wl[, ALT] / wl$A, 3))
cat("\n== só o laço de matching: segundos por rodada e razão X/A (o resto do geocode() não depende da ordem)\n")
print(wl, row.names = FALSE); print(rzl, row.names = FALSE)
cat("mediana da razão do laço:", paste(ALT, sapply(ALT, function(o) median(rzl[[o]])), collapse = " | "),
    "\nfora do laço (seg - seg_laco), min-max por ordem:",
    paste(ORD, sapply(ORD, function(o) paste(range(round(tp$seg[tp$ordem == o] - tp$seg_laco[tp$ordem == o])), collapse = "-")),
          collapse = " | "), "\n")
write.csv(rzl, file.path(SAI, "ordem_tempo_razao_laco.csv"), row.names = FALSE)

et <- read.csv(file.path(SAI, "ordem_etapas.csv")); et <- et[et$base == "10M" & et$rodada >= 1, ]
ag <- aggregate(cbind(entra, inseridas, seg, wset_gb) ~ ordem + pos + etapa, et, median)
ag <- ag[order(ag$ordem, ag$pos), ]
write.csv(ag, file.path(SAI, "ordem_etapas_resumo.csv"), row.names = FALSE)
cat("\n== etapas (mediana das 5 rodadas): linhas que entram (milhões) e segundos, por ordem\n")
for (o in ORD) { d <- ag[ag$ordem == o, ]
  cat(sprintf("\n-- ordem %s | laço %.0f s | linhas x etapas no bloco numerado = %.1f M\n", o, sum(d$seg),
              sum(d$entra[grepl("^(dn|da|pn|pa)", d$etapa)]) / 1e6))
  print(data.frame(etapa = d$etapa, entra_M = round(d$entra / 1e6, 2), inseridas_M = round(d$inseridas / 1e6, 3),
                   seg = d$seg, wset_gb = d$wset_gb), row.names = FALSE) }

# ---------------------------------------------------------------- resultados 10 M
for (o in ORD) x("CREATE TABLE r_%s AS SELECT * FROM read_parquet('%s')", o, file.path(OUT2, sprintf("ordem_10M_%s.parquet", o)))
cat("\n\n== PORTÕES (10 M)\n")
for (o in ORD) print(q("SELECT '%1$s' AS ordem, count(*) AS n, count(DISTINCT id) AS ids,
  sum((lat IS NULL OR lon IS NULL)::INT) AS sem_coord, sum((isnan(lat) OR isinf(lat) OR isnan(lon) OR isinf(lon))::INT) AS nan_inf,
  sum((tipo_resultado IS NULL)::INT) AS sem_tipo FROM r_%1$s", o), row.names = FALSE)
x("CREATE TABLE j AS SELECT a.id, a.lat AS lat_A, a.lon AS lon_A, a.tipo_resultado AS t_A,
     b.lat AS lat_B, b.lon AS lon_B, b.tipo_resultado AS t_B, c.lat AS lat_C, c.lon AS lon_C, c.tipo_resultado AS t_C,
     d.lat AS lat_D, d.lon AS lon_D, d.tipo_resultado AS t_D, e.lat AS lat_E, e.lon AS lon_E, e.tipo_resultado AS t_E
   FROM r_A a JOIN r_B b USING (id) JOIN r_C c USING (id) JOIN r_D d USING (id) JOIN r_E e USING (id)")
num <- "'^(dn|da|pn|pa)'"
for (o in ALT) print(q("SELECT '%1$s' AS ordem, count(*) AS n_join,
  sum((t_A = 'dn01' AND t_%1$s <> 'dn01')::INT) + sum((t_A <> 'dn01' AND t_%1$s = 'dn01')::INT) AS dn01_diferente,
  sum(((t_A ~ %2$s) <> (t_%1$s ~ %2$s))::INT) AS sai_do_bloco_numerado_diferente,
  sum((NOT t_A ~ %2$s AND (t_A <> t_%1$s OR hav(lat_A, lon_A, lat_%1$s, lon_%1$s) > 1))::INT) AS fora_do_bloco_mudou
  FROM j", o, num), row.names = FALSE)

cat("\n== distribuição de tipo_resultado (% das 10 M linhas)\n")
dist <- Reduce(function(a, b) merge(a, b, all = TRUE), lapply(ORD, function(o)
  setNames(q("SELECT tipo_resultado AS tipo, round(100.0 * count(*) / 1e7, 3) AS p FROM r_%s GROUP BY ALL", o), c("tipo", o))))
dist[is.na(dist)] <- 0; print(dist, row.names = FALSE)
write.csv(dist, file.path(SAI, "ordem_dist_tipo.csv"), row.names = FALSE)
cat("\n== por família de precisão (%)\n")
famd <- Reduce(function(a, b) merge(a, b, all = TRUE), lapply(ORD, function(o)
  setNames(q(paste0("SELECT ", sprintf(fam, "tipo_resultado"), " AS familia, round(100.0 * count(*) / 1e7, 3) AS p FROM r_%s GROUP BY ALL"), o),
           c("familia", o))))
print(famd, row.names = FALSE); write.csv(famd, file.path(SAI, "ordem_dist_familia.csv"), row.names = FALSE)

MUD <- "(t_A <> t_%1$s OR hav(lat_A, lon_A, lat_%1$s, lon_%1$s) > 1)"
DST <- "count(*) AS n, round(median(d)) AS med_m, round(quantile_cont(d, 0.9)) AS p90_m,
        round(100 * avg((d > 100)::INT), 1) AS p_100m, round(100 * avg((d > 500)::INT), 1) AS p_500m,
        round(100 * avg((d > 1000)::INT), 1) AS p_1km"
tr_all <- list()
for (o in ALT) {
  x(paste0("CREATE OR REPLACE TABLE m AS SELECT id, t_A, t_%1$s AS t_X, hav(lat_A, lon_A, lat_%1$s, lon_%1$s) AS d FROM j WHERE ", MUD), o)
  cat(sprintf("\n\n== A -> %s: linhas cujo resultado muda (tipo diferente ou ponto a mais de 1 m)\n", o))
  print(q(paste0("SELECT round(100.0 * count(*) / 1e7, 2) AS p_das_10M, ", DST, " FROM m")), row.names = FALSE)
  cat("-- por família (A -> X)\n")
  print(q(paste0("SELECT ", sprintf(fam, "t_A"), " AS fam_A, ", sprintf(fam, "t_X"), " AS fam_X, ", DST,
                 " FROM m GROUP BY ALL ORDER BY n DESC")), row.names = FALSE)
  cat("-- transições (as 25 maiores)\n")
  tr <- q(paste0("SELECT t_A, t_X, ", DST, " FROM m GROUP BY ALL ORDER BY n DESC"))
  print(utils::head(tr, 25), row.names = FALSE)
  tr_all[[o]] <- cbind(ordem = o, tr)
  cat("-- número aproximado em A que vira exato em X, por etapa de chegada\n")
  print(q(paste0("SELECT t_X, ", DST, " FROM m WHERE t_A ~ '^(da|pa)' AND t_X ~ '^(dn|pn)' GROUP BY ALL ORDER BY t_X")), row.names = FALSE)
}
write.csv(do.call(rbind, tr_all), file.path(SAI, "ordem_transicoes.csv"), row.names = FALSE)

# ---------------------------------------------------------------- subamostra 1 M (resultado_completo = TRUE)
if (all(file.exists(file.path(OUT2, sprintf("ordem_1M_%s.parquet", ORD))))) {
  cat("\n\n== SUBAMOSTRA 1 M (resultado_completo = TRUE): empate\n")
  for (o in ORD) x("CREATE TABLE c_%s AS SELECT * FROM read_parquet('%s')", o, file.path(OUT2, sprintf("ordem_1M_%s.parquet", o)))
  print(do.call(rbind, lapply(ORD, function(o) q("SELECT '%1$s' AS ordem, count(*) AS n, round(100 * avg(empate::INT), 2) AS p_empate,
    round(100 * avg(CASE WHEN tipo_resultado ~ '^(dn|pn)' THEN empate::INT END), 2) AS p_empate_exato,
    round(100 * avg(CASE WHEN tipo_resultado ~ '^(da|pa)' THEN empate::INT END), 2) AS p_empate_aprox FROM c_%1$s", o))), row.names = FALSE)
  for (o in ALT) {
    cat(sprintf("-- A -> %s: aproximado em A que vira exato em X — empate em X e distância, por etapa de chegada\n", o))
    print(q("SELECT x.tipo_resultado AS t_X, count(*) AS n, round(100 * avg(x.empate::INT), 1) AS p_empate_X,
               round(100 * avg(a.empate::INT), 1) AS p_empate_A,
               round(median(hav(a.lat, a.lon, x.lat, x.lon))) AS med_m,
               round(median(CASE WHEN x.empate THEN hav(a.lat, a.lon, x.lat, x.lon) END)) AS med_m_com_empate,
               round(median(CASE WHEN NOT x.empate THEN hav(a.lat, a.lon, x.lat, x.lon) END)) AS med_m_sem_empate
             FROM c_A a JOIN c_%1$s x USING (id)
             WHERE a.tipo_resultado ~ '^(da|pa)' AND x.tipo_resultado ~ '^(dn|pn)' GROUP BY ALL ORDER BY 1", o), row.names = FALSE)
  }
}
sink(); on.exit()
DBI::dbDisconnect(con, shutdown = TRUE)
cat(readLines(file.path(SAI, "ordem_resultados.txt")), sep = "\n")
