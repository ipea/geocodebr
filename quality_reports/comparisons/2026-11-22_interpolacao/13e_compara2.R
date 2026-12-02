# Issue #127 — rodada 2: compara TODAS as ordens (A–U) com a ordem atual A.
# Tempo: rodadas 1–5 (lote 1: A–E), 11–15 (lote 2: A + F–T) e 21–25 (lote 3, 30/11: A, B, G, P, U),
# sempre razão X/A dentro da mesma rodada. B, G e P têm 10 rodadas (dois lotes); o veredito exige >= 80% das rodadas.
# Resultado: OUT2/ordem_10M_<ordem>.parquet de cada ordem contra o de A.
# Escreve saidas/ordem2_resultados.txt e saidas/ordem2_*.csv.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
ORD <- LETTERS[1:21]; ORD <- ORD[file.exists(file.path(OUT2, sprintf("ordem_10M_%s.parquet", ORD)))]; ALT <- setdiff(ORD, "A")
con <- con_interp(threads = 16L, file = ":memory:")
q <- function(...) DBI::dbGetQuery(con, sprintf(...))
x <- function(...) invisible(DBI::dbExecute(con, sprintf(...)))
fam <- "CASE WHEN %1$s ~ '^(dn|pn)' THEN '1 numero' WHEN %1$s ~ '^(da|pa)' THEN '2 numero_aprox'
             WHEN %1$s ~ '^(dl|pl)' THEN '3 logradouro' ELSE '4 cep_bairro_mun' END"
sink(file.path(SAI, "ordem2_resultados.txt")); options(width = 220)

# ---------------------------------------------------------------- tempo
tp <- read.csv(file.path(SAI, "ordem_tempo.csv")); tp <- tp[tp$base == "10M" & tp$rodada >= 1, ]
A <- tp[tp$ordem == "A", c("rodada", "seg", "seg_laco")]; names(A)[2:3] <- c("seg_A", "laco_A")
m <- merge(tp[tp$ordem != "A", ], A, by = "rodada"); m$rz <- m$seg / m$seg_A; m$rzl <- m$seg_laco / m$laco_A
rt <- do.call(rbind, lapply(split(m, m$ordem), function(d) data.frame(ordem = d$ordem[1], rodadas = nrow(d),
  seg_mediana = median(d$seg), razao = round(median(d$rz), 3), acima_1.10 = sum(d$rz > 1.10), abaixo_0.90 = sum(d$rz < 0.90),
  razao_laco = round(median(d$rzl), 3), laco_acima_1.10 = sum(d$rzl > 1.10), laco_abaixo_0.90 = sum(d$rzl < 0.90),
  laco_seg = median(d$seg_laco), pico_gb = median(d$pico_gb))))
rt$veredito <- with(rt, ifelse(acima_1.10 >= 0.8 * rodadas, "mais lenta", ifelse(abaixo_0.90 >= 0.8 * rodadas, "mais rapida", "sem diferenca detectavel")))
cat("== TEMPO 10 M: razao X/A na mesma rodada (regra: fora de +-10% em >= 80% das rodadas, = 4 de 5)\n")
cat("A por rodada (s):", paste(A$rodada, A$seg_A, sep = ":", collapse = "  "), "\n"); print(rt, row.names = FALSE)
write.csv(rt, file.path(SAI, "ordem2_tempo.csv"), row.names = FALSE)
write.csv(m[, c("ordem", "rodada", "seg", "seg_laco", "rz", "rzl")], file.path(SAI, "ordem2_tempo_rodadas.csv"), row.names = FALSE)
# lote 3 sozinho: razão contra A e contra B na mesma rodada (U = B + regra 2)
t3 <- tp[tp$rodada >= 21, ]
if (nrow(t3)) {
  base3 <- function(o) { d <- t3[t3$ordem == o, c("rodada", "seg", "seg_laco")]; names(d)[2:3] <- paste0(c("seg_", "laco_"), o); d }
  m3 <- merge(merge(t3, base3("A"), by = "rodada"), base3("B"), by = "rodada")
  r3 <- do.call(rbind, lapply(split(m3, m3$ordem), function(d) data.frame(ordem = d$ordem[1], rodadas = nrow(d),
    seg_mediana = median(d$seg), seg_min = min(d$seg), seg_max = max(d$seg), laco_seg = median(d$seg_laco),
    razao_A = round(median(d$seg / d$seg_A), 3), razao_laco_A = round(median(d$seg_laco / d$laco_A), 3),
    razao_B = round(median(d$seg / d$seg_B), 3), razao_laco_B = round(median(d$seg_laco / d$laco_B), 3),
    B_acima_1.10 = sum(d$seg / d$seg_B > 1.10), B_abaixo_0.90 = sum(d$seg / d$seg_B < 0.90), pico_gb = median(d$pico_gb))))
  cat("\n== LOTE 3 (rodadas 21-25): razões X/A e X/B na mesma rodada\n"); print(r3, row.names = FALSE)
  write.csv(r3, file.path(SAI, "ordem3_tempo.csv"), row.names = FALSE)
}
et <- read.csv(file.path(SAI, "ordem_etapas.csv")); et <- et[et$base == "10M" & et$rodada >= 1, ]
ag <- aggregate(cbind(entra, inseridas, seg, wset_gb) ~ ordem + pos + etapa, et, median); ag <- ag[order(ag$ordem, ag$pos), ]
write.csv(ag, file.path(SAI, "ordem2_etapas_resumo.csv"), row.names = FALSE)
cat("\n== etapas mais caras por ordem (mediana, s) e etapas novas\n")
for (o in ORD) { d <- ag[ag$ordem == o, ]; d <- d[order(-d$seg), ][1:4, ]
  cat(sprintf("%s: %s\n", o, paste(sprintf("%s %.1fs (%.2fM)", d$etapa, d$seg, d$entra / 1e6), collapse = " | "))) }
print(ag[ag$etapa %in% c("pn04", "pa04", "pl04"), ], row.names = FALSE)

# ---------------------------------------------------------------- resultados
for (o in ORD) x("CREATE TABLE r_%s AS SELECT * FROM read_parquet('%s')", o, file.path(OUT2, sprintf("ordem_10M_%s.parquet", o)))
num <- "'^(dn|da|pn|pa)'"
DST <- "count(*) AS n, round(median(d)) AS med_m, round(quantile_cont(d, 0.9)) AS p90_m,
        round(100 * avg((d > 500)::INT), 1) AS p_500m, round(100 * avg((d > 1000)::INT), 1) AS p_1km"
cat("\n\n== PORTOES e resumo por ordem (10 M)\n")
gate <- list(); famd <- list(); trf <- list(); trt <- list()
for (o in ORD) {
  g <- q("SELECT '%1$s' AS ordem, count(*) AS n, count(DISTINCT id) AS ids,
            sum((lat IS NULL OR isnan(lat) OR isinf(lat) OR lon IS NULL OR isnan(lon) OR isinf(lon))::INT) AS coord_ruim FROM r_%1$s", o)
  famd[[o]] <- setNames(q(paste0("SELECT ", sprintf(fam, "tipo_resultado"), " AS familia, round(100.0 * count(*) / 1e7, 3) AS p FROM r_%s GROUP BY ALL"), o),
                        c("familia", o))
  if (o != "A") {
    x("CREATE OR REPLACE TABLE m AS SELECT a.id, a.tipo_resultado AS t_A, b.tipo_resultado AS t_X,
         hav(a.lat, a.lon, b.lat, b.lon) AS d FROM r_A a JOIN r_%s b USING (id)", o)
    g <- cbind(g, q("SELECT count(*) AS n_join, sum(((t_A = 'dn01') <> (t_X = 'dn01'))::INT) AS dn01_dif,
                       sum(((t_A ~ %1$s) <> (t_X ~ %1$s))::INT) AS sai_bloco_dif,
                       sum((NOT t_A ~ %1$s AND NOT t_X ~ %1$s AND (t_A <> t_X OR d > 1))::INT) AS fora_bloco_mudou,
                       sum((t_A <> t_X OR d > 1)::INT) AS mudam, round(100.0 * avg((t_A <> t_X OR d > 1)::INT), 2) AS p_mudam
                     FROM m", num))
    x("DELETE FROM m WHERE NOT (t_A <> t_X OR d > 1)")
    g <- cbind(g, q("SELECT round(median(d)) AS med_m, round(100 * avg((d > 500)::INT), 1) AS p_500m, round(100 * avg((d > 1000)::INT), 1) AS p_1km FROM m"))
    trf[[o]] <- cbind(ordem = o, q(paste0("SELECT ", sprintf(fam, "t_A"), " AS fam_A, ", sprintf(fam, "t_X"), " AS fam_X, ", DST, " FROM m GROUP BY ALL ORDER BY n DESC")))
    trt[[o]] <- cbind(ordem = o, q(paste0("SELECT t_A, t_X, ", DST, " FROM m GROUP BY ALL ORDER BY n DESC")))
  }
  gate[[o]] <- g
}
gt <- data.table::rbindlist(gate, fill = TRUE); print(as.data.frame(gt), row.names = FALSE)
write.csv(gt, file.path(SAI, "ordem2_resumo.csv"), row.names = FALSE)
cat("\n== familia de precisao (% das 10 M linhas)\n")
fd <- Reduce(function(a, b) merge(a, b, all = TRUE), famd); fd[is.na(fd)] <- 0; print(fd, row.names = FALSE)
write.csv(fd, file.path(SAI, "ordem2_dist_familia.csv"), row.names = FALSE)
cat("\n== tipo_resultado (% das 10 M linhas)\n")
td <- Reduce(function(a, b) merge(a, b, all = TRUE), lapply(ORD, function(o)
  setNames(q("SELECT tipo_resultado AS tipo, round(100.0 * count(*) / 1e7, 3) AS p FROM r_%s GROUP BY ALL", o), c("tipo", o))))
td[is.na(td)] <- 0; print(td, row.names = FALSE); write.csv(td, file.path(SAI, "ordem2_dist_tipo.csv"), row.names = FALSE)
trf <- do.call(rbind, trf); trt <- do.call(rbind, trt)
write.csv(trf, file.path(SAI, "ordem2_transicoes_familia.csv"), row.names = FALSE)
write.csv(trt, file.path(SAI, "ordem2_transicoes.csv"), row.names = FALSE)
cat("\n== A -> X por familia (linhas que mudam)\n"); print(trf, row.names = FALSE)
cat("\n== A -> X: as 12 maiores transicoes de cada ordem nova\n")
for (o in setdiff(ALT, c("B", "C", "D", "E"))) { cat("\n-- ", o, "\n"); print(utils::head(trt[trt$ordem == o, -1], 12), row.names = FALSE) }

# diferenca em relacao a B (base das ordens K–T): quantas linhas mudam alem do que B ja muda
if ("B" %in% ORD) { cat("\n\n== X contra B (linhas com tipo diferente ou ponto a mais de 1 m)\n")
  for (o in setdiff(ALT, c("B", "C", "D", "E"))) print(q("SELECT '%1$s' AS ordem, count(*) AS n, round(median(d)) AS med_m,
      round(100 * avg((d > 500)::INT), 1) AS p_500m, round(100 * avg((d > 1000)::INT), 1) AS p_1km
    FROM (SELECT hav(b.lat, b.lon, c.lat, c.lon) AS d, b.tipo_resultado AS t_B, c.tipo_resultado AS t_X
          FROM r_B b JOIN r_%1$s c USING (id)) WHERE t_B <> t_X OR d > 1", o), row.names = FALSE) }

# ---------------------------------------------------------------- 1 M: empate
O1 <- ORD[file.exists(file.path(OUT2, sprintf("ordem_1M_%s.parquet", ORD)))]
cat("\n\n== SUBAMOSTRA 1 M: % de empate\n")
print(do.call(rbind, lapply(O1, function(o) q("SELECT '%1$s' AS ordem, count(*) AS n, round(100 * avg(empate::INT), 2) AS p_empate,
    round(100 * avg(CASE WHEN tipo_resultado ~ '^(dn|pn)' THEN empate::INT END), 2) AS p_empate_exato,
    round(100 * avg(CASE WHEN tipo_resultado ~ '^(da|pa)' THEN empate::INT END), 2) AS p_empate_aprox
  FROM read_parquet('%2$s')", o, file.path(OUT2, sprintf("ordem_1M_%s.parquet", o))))), row.names = FALSE)
sink()
DBI::dbDisconnect(con, shutdown = TRUE)
cat(readLines(file.path(SAI, "ordem2_resultados.txt")), sep = "\n")
