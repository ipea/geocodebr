# Issue #127 — base inteira do CadÚnico (43,9 M): ordens A, B, G, P, U (30/11).
# Tempo: rodadas 31–35 (quadrado latino; o piloto A na rodada 0 é aquecimento e fica de fora), razão X/A e X/B na
# mesma rodada; regra: fora de ±10% em >= 80% das rodadas (4 de 5).
# Resultado: OUT2/ordem_43M_<ordem>.parquet (gravado na rodada 31) de cada ordem contra o de A, com os mesmos
# portões do 10 M (13e_compara2.R). Escreve saidas/ordem43_resultados.txt e saidas/ordem43_*.csv.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
ORD <- c("A", "B", "G", "P", "U"); ORD <- ORD[file.exists(file.path(OUT2, sprintf("ordem_43M_%s.parquet", ORD)))]
DBF <- file.path(OUT2, "compara43.duckdb"); unlink(DBF)
con <- con_interp(threads = 16L, file = DBF)  # em disco: os joins de 43,9 M não cabem confortavelmente em :memory:
q <- function(...) DBI::dbGetQuery(con, sprintf(...))
x <- function(...) invisible(DBI::dbExecute(con, sprintf(...)))
fam <- "CASE WHEN %1$s ~ '^(dn|pn)' THEN '1 numero' WHEN %1$s ~ '^(da|pa)' THEN '2 numero_aprox'
             WHEN %1$s ~ '^(dl|pl)' THEN '3 logradouro' ELSE '4 cep_bairro_mun' END"
sink(file.path(SAI, "ordem43_resultados.txt")); options(width = 220)

# ---------------------------------------------------------------- tempo
tp <- read.csv(file.path(SAI, "ordem_tempo.csv")); tp <- tp[tp$base == "43M" & tp$rodada >= 31, ]
base_o <- function(o) { d <- tp[tp$ordem == o, c("rodada", "seg", "seg_laco")]; names(d)[2:3] <- paste0(c("s_", "l_"), o); d }
m <- merge(merge(tp, base_o("A"), by = "rodada"), base_o("B"), by = "rodada")
rt <- do.call(rbind, lapply(split(m, m$ordem), function(d) data.frame(
  ordem = d$ordem[1], rodadas = nrow(d), seg_mediana = median(d$seg), seg_min = min(d$seg), seg_max = max(d$seg),
  laco_seg = median(d$seg_laco), razao_A = round(median(d$seg / d$s_A), 3), razao_laco_A = round(median(d$seg_laco / d$l_A), 3),
  A_acima_1.10 = sum(d$seg / d$s_A > 1.1), A_abaixo_0.90 = sum(d$seg / d$s_A < 0.9),
  razao_B = round(median(d$seg / d$s_B), 3), B_acima_1.10 = sum(d$seg / d$s_B > 1.1), B_abaixo_0.90 = sum(d$seg / d$s_B < 0.9),
  pico_gb = max(d$pico_gb))))
rt$veredito_A <- with(rt, ifelse(A_acima_1.10 >= 0.8 * rodadas, "mais lenta", ifelse(A_abaixo_0.90 >= 0.8 * rodadas, "mais rapida", "sem diferenca detectavel")))
cat("== TEMPO 43,9 M (rodadas 31-35): razão X/A e X/B na mesma rodada\n")
cat("A por rodada (s):", paste(tp$rodada[tp$ordem == "A"], tp$seg[tp$ordem == "A"], sep = ":", collapse = "  "), "\n")
print(rt, row.names = FALSE); write.csv(rt, file.path(SAI, "ordem43_tempo.csv"), row.names = FALSE)
et <- read.csv(file.path(SAI, "ordem_etapas.csv")); et <- et[et$base == "43M" & et$rodada >= 31, ]
ag <- aggregate(cbind(entra, inseridas, seg, wset_gb) ~ ordem + pos + etapa, et, median); ag <- ag[order(ag$ordem, ag$pos), ]
write.csv(ag, file.path(SAI, "ordem43_etapas_resumo.csv"), row.names = FALSE)
cat("\n== etapas mais caras por ordem (mediana, s)\n")
for (o in ORD) { d <- ag[ag$ordem == o, ]; d <- d[order(-d$seg), ][1:4, ]
  cat(sprintf("%s: %s\n", o, paste(sprintf("%s %.1fs (%.2fM)", d$etapa, d$seg, d$entra / 1e6), collapse = " | "))) }

# ---------------------------------------------------------------- resultados
for (o in ORD) x("CREATE TABLE r_%s AS SELECT * FROM read_parquet('%s')", o, file.path(OUT2, sprintf("ordem_43M_%s.parquet", o)))
N <- q("SELECT count(*) FROM r_A")[[1]]
num <- "'^(dn|da|pn|pa)'"
cat("\n\n== PORTOES e resumo por ordem (43,9 M)\n")
gate <- list(); famd <- list(); trf <- list()
for (o in ORD) {
  g <- q("SELECT '%1$s' AS ordem, count(*) AS n, count(DISTINCT id) AS ids,
            sum((lat IS NULL OR isnan(lat) OR isinf(lat) OR lon IS NULL OR isnan(lon) OR isinf(lon))::INT) AS coord_ruim FROM r_%1$s", o)
  famd[[o]] <- setNames(q(paste0("SELECT ", sprintf(fam, "tipo_resultado"), " AS familia, round(100.0 * count(*) / %d, 3) AS p FROM r_%s GROUP BY ALL"), N, o),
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
    trf[[o]] <- cbind(ordem = o, q(paste0("SELECT t_A, t_X, count(*) AS n, round(median(d)) AS med_m,
        round(100 * avg((d > 1000)::INT), 1) AS p_1km FROM m GROUP BY ALL ORDER BY n DESC LIMIT 12")))
  }
  gate[[o]] <- g
}
gt <- data.table::rbindlist(gate, fill = TRUE); print(as.data.frame(gt), row.names = FALSE)
write.csv(gt, file.path(SAI, "ordem43_resumo.csv"), row.names = FALSE)
cat("\n== familia de precisao (% das linhas)\n")
fd <- Reduce(function(a, b) merge(a, b, all = TRUE), famd); fd[is.na(fd)] <- 0; print(fd, row.names = FALSE)
write.csv(fd, file.path(SAI, "ordem43_dist_familia.csv"), row.names = FALSE)
cat("\n== A -> X: as 12 maiores transicoes\n")
for (o in names(trf)) { cat("\n-- ", o, "\n"); print(trf[[o]][, -1], row.names = FALSE) }
if (all(c("B", "U") %in% ORD)) { cat("\n\n== X contra B (tipo diferente ou ponto a mais de 1 m)\n")
  for (o in setdiff(ORD, c("A", "B"))) print(q("SELECT '%1$s' AS ordem, count(*) AS n, round(median(d)) AS med_m,
      round(100 * avg((d > 500)::INT), 1) AS p_500m, round(100 * avg((d > 1000)::INT), 1) AS p_1km
    FROM (SELECT hav(b.lat, b.lon, c.lat, c.lon) AS d, b.tipo_resultado AS t_B, c.tipo_resultado AS t_X
          FROM r_B b JOIN r_%1$s c USING (id)) WHERE t_B <> t_X OR d > 1", o), row.names = FALSE) }
sink()
DBI::dbDisconnect(con, shutdown = TRUE); unlink(DBF)
cat(readLines(file.path(SAI, "ordem43_resultados.txt")), sep = "\n")
