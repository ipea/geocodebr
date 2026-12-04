# Issue #127, lote 5 (30/11): A, B, C, U, W1 no 10 M, rodadas 41–45 (quadrado latino; rodada 0 = aquecimento).
# Tempo: razão X/A e X/B na mesma rodada; regra fora de ±10% em >= 80% das rodadas (4 de 5).
# Resultado: W1 (ordem nova) contra A e B com os portões do 13e. Escreve saidas/ordem5_resultados.txt e ordem5_*.csv.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
sink(file.path(SAI, "ordem5_resultados.txt")); options(width = 220)
tp <- read.csv(file.path(SAI, "ordem_tempo.csv")); tp <- tp[tp$base == "10M" & tp$rodada >= 41 & tp$rodada <= 45, ]
base_o <- function(o) { d <- tp[tp$ordem == o, c("rodada", "seg", "seg_laco")]; names(d)[2:3] <- paste0(c("s_", "l_"), o); d }
m <- merge(merge(tp, base_o("A"), by = "rodada"), base_o("B"), by = "rodada")
rt <- do.call(rbind, lapply(split(m, m$ordem), function(d) data.frame(
  ordem = d$ordem[1], rodadas = nrow(d), seg_mediana = median(d$seg), laco_seg = median(d$seg_laco),
  razao_A = round(median(d$seg / d$s_A), 3), razao_laco_A = round(median(d$seg_laco / d$l_A), 3),
  A_acima_1.10 = sum(d$seg / d$s_A > 1.1), A_abaixo_0.90 = sum(d$seg / d$s_A < 0.9),
  razao_B = round(median(d$seg / d$s_B), 3), B_acima_1.10 = sum(d$seg / d$s_B > 1.1), B_abaixo_0.90 = sum(d$seg / d$s_B < 0.9),
  pico_gb = max(d$pico_gb))))
vd <- function(a, b, n) ifelse(a >= 0.8 * n, "mais lenta", ifelse(b >= 0.8 * n, "mais rapida", "sem diferenca"))
rt$veredito_A <- vd(rt$A_acima_1.10, rt$A_abaixo_0.90, rt$rodadas); rt$veredito_B <- vd(rt$B_acima_1.10, rt$B_abaixo_0.90, rt$rodadas)
cat("== TEMPO 10 M, lote 5 (rodadas 41-45)\n"); print(rt, row.names = FALSE)
write.csv(rt, file.path(SAI, "ordem5_tempo.csv"), row.names = FALSE)
et <- read.csv(file.path(SAI, "ordem_etapas.csv")); et <- et[et$base == "10M" & et$rodada >= 41 & et$rodada <= 45, ]
ag <- aggregate(cbind(entra, inseridas, seg) ~ ordem + pos + etapa, et, median)
cat("\n== etapas mais caras por ordem (mediana, s)\n")
for (o in unique(ag$ordem)) { d <- ag[ag$ordem == o, ]; d <- d[order(-d$seg), ][1:4, ]
  cat(sprintf("%s: %s\n", o, paste(sprintf("%s %.1fs (%.2fM)", d$etapa, d$seg, d$entra / 1e6), collapse = " | "))) }

con <- con_interp(threads = 16L, file = ":memory:"); q <- function(...) DBI::dbGetQuery(con, sprintf(...))
f <- function(o) sprintf("read_parquet('%s')", file.path(OUT2, sprintf("ordem_10M_%s.parquet", o)))
num <- "'^(dn|da|pn|pa)'"
cat("\n== W1: portões e mudanças (tipo diferente ou ponto a mais de 1 m)\n")
for (ref in c("A", "B", "U")) print(q("SELECT '%3$s' AS referencia, count(*) n, count(DISTINCT id) ids,
    sum((wlat IS NULL OR isnan(wlat) OR wlon IS NULL OR isnan(wlon))::INT) coord_ruim,
    sum(((rt = 'dn01') <> (wt = 'dn01'))::INT) dn01_dif,
    sum((regexp_matches(rt, %4$s) <> regexp_matches(wt, %4$s))::INT) sai_bloco_dif,
    sum((NOT regexp_matches(rt, %4$s) AND (rt <> wt OR d > 1))::INT) fora_bloco_mudou,
    sum((rt <> wt OR d > 1)::INT) mudam,
    round(median(d) FILTER (rt <> wt OR d > 1)) med_m,
    round(100 * avg((d > 1000)::INT) FILTER (rt <> wt OR d > 1), 1) p_1km
  FROM (SELECT id, r.tipo_resultado rt, w.tipo_resultado wt, w.lat wlat, w.lon wlon, hav(r.lat, r.lon, w.lat, w.lon) d
        FROM %1$s r JOIN %2$s w USING (id)) x", f(ref), f("W1"), ref, num), row.names = FALSE)
cat("\n== familia de precisao (% das linhas)\n")
for (o in c("A", "B", "U", "W1")) print(q("SELECT '%s' ordem, round(100 * avg(regexp_matches(tipo_resultado, '^(dn|pn)')::INT), 3) numero,
  round(100 * avg(regexp_matches(tipo_resultado, '^(da|pa)')::INT), 3) numero_aprox FROM %s", o, f(o)), row.names = FALSE)
cat("\n== U -> W1: maiores transições\n")
print(q("SELECT u.tipo_resultado t_U, w.tipo_resultado t_W1, count(*) n, round(median(hav(u.lat, u.lon, w.lat, w.lon))) med_m,
  round(100 * avg((hav(u.lat, u.lon, w.lat, w.lon) > 1000)::INT), 1) p_1km
  FROM %s u JOIN %s w USING (id) WHERE u.tipo_resultado <> w.tipo_resultado GROUP BY ALL ORDER BY n DESC LIMIT 10", f("U"), f("W1")), row.names = FALSE)
sink(); DBI::dbDisconnect(con, shutdown = TRUE)
cat(readLines(file.path(SAI, "ordem5_resultados.txt")), sep = "\n")
