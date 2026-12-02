# Issue #127 — figuras: (a) razão de tempo do laço X/A por rodada; (b) aproximado -> exato por etapa de chegada e distância.
# Lê só os CSVs gravados por 13b_run.R / 13c_compara.R.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
library(ggplot2)
cores <- c(A = "#52514e", B = "#2a78d6", C = "#eb6834", D = "#1baf7a", E = "#eda100")  # A = referência (neutro); B–E slots 1–4
rot <- c(A = "A  atual", B = "B  dn01–dn03 antes", C = "C  dn01–dn04 antes", D = "D  todo exato antes (issue)",
         E = "E  determinístico antes")
tema <- theme_minimal(base_size = 11) +
  theme(plot.background = element_rect(fill = "#fcfcfb", colour = NA), panel.grid.minor = element_blank(),
        panel.grid.major = element_line(colour = "#e7e6e2", linewidth = 0.3), legend.position = "top",
        legend.justification = "left", plot.title = element_text(face = "bold", colour = "#0b0b0b"),
        plot.subtitle = element_text(colour = "#52514e", size = 9.5), axis.text = element_text(colour = "#52514e"),
        text = element_text(colour = "#0b0b0b"))
vg <- function(x, d = 2) format(round(x, d), nsmall = d, decimal.mark = ",")

# (a) razão do laço por rodada
rz <- read.csv(file.path(SAI, "ordem_tempo_razao_laco.csv"))
l <- reshape(rz, direction = "long", varying = c("B", "C", "D", "E"), v.names = "razao", timevar = "ordem",
             times = c("B", "C", "D", "E"), idvar = "rodada")
l$x <- match(l$ordem, c("B", "C", "D", "E")); med <- aggregate(razao ~ ordem + x, l, median)
ga <- ggplot(l, aes(x, razao, colour = ordem)) +
  annotate("rect", xmin = -Inf, xmax = Inf, ymin = 0.9, ymax = 1.1, fill = "#e7e6e2", alpha = 0.6) +
  geom_hline(yintercept = 1, colour = "#52514e", linewidth = 0.4) +
  annotate("text", x = 0.45, y = 1.03, label = "A (atual) = 1; faixa cinza = ±10%", hjust = 0, size = 3.1, colour = "#52514e") +
  geom_point(size = 2.6, alpha = 0.75, position = position_jitter(width = 0.08, height = 0, seed = 1)) +
  geom_segment(data = med, aes(x = x - 0.28, xend = x + 0.28,
                               y = razao, yend = razao), linewidth = 1.1) +
  geom_text(data = med, aes(x = x + 0.33, label = vg(razao)), hjust = 0, size = 3.4, colour = "#0b0b0b") +
  scale_colour_manual(values = cores, guide = "none") + scale_x_continuous(breaks = 1:4, labels = rot[2:5], limits = c(0.45, 4.6)) +
  scale_y_continuous(breaks = seq(0.6, 1.4, 0.2), labels = function(x) vg(x, 1), limits = c(0.6, 1.45)) +
  labs(title = "Tempo do laço de matching, relativo à ordem atual",
       subtitle = "Razão X/A em cada uma das 5 rodadas (pontos) e mediana (traço). 10 M de endereços.",
       x = NULL, y = "razão de tempo X/A") + tema
ggsave(file.path(SAI, "fig_ordem_a_tempo.png"), ga, width = 7, height = 4.2, dpi = 200, bg = "#fcfcfb")

# (b) número aproximado em A que vira exato na ordem D, por etapa de chegada e distância entre os dois pontos
tr <- read.csv(file.path(SAI, "ordem_transicoes.csv"))
tr <- tr[tr$ordem == "D" & grepl("^(da|pa)", tr$t_A) & grepl("^(dn|pn)", tr$t_X), ]
fx <- c("até 100 m", "100–500 m", "500 m–1 km", "mais de 1 km")
b <- do.call(rbind, lapply(split(tr, tr$t_X), function(d) data.frame(t_X = d$t_X[1], faixa = factor(fx, fx),
  n = c(sum(d$n * (100 - d$p_100m)), sum(d$n * (d$p_100m - d$p_500m)), sum(d$n * (d$p_500m - d$p_1km)), sum(d$n * d$p_1km)) / 100)))
nomes <- c(dn02 = "dn02  mesmo CEP, outro bairro\n(ordens B, C, D)", dn03 = "dn03  mesmo bairro, outro CEP\n(ordens B, C, D)",
           dn04 = "dn04  só o município\n(ordens C, D)", pn02 = "pn02  probabilístico, CEP\n(ordem D)",
           pn03 = "pn03  probabilístico, bairro\n(ordem D)")
b$classe <- factor(nomes[b$t_X], rev(nomes))
tot <- aggregate(n ~ classe, b, sum); longe <- b[b$faixa == fx[4], ]
tot$rot <- paste0(round(tot$n / 1e3), " mil · ", round(100 * longe$n[match(tot$classe, longe$classe)] / tot$n), "% a mais de 1 km")
gb <- ggplot(b, aes(n / 1e3, classe)) +
  geom_col(aes(fill = faixa), width = 0.62, colour = "#fcfcfb", linewidth = 0.6, position = position_stack(reverse = TRUE)) +
  geom_text(data = tot, aes(label = rot), hjust = -0.04, size = 3.3, colour = "#0b0b0b") +
  scale_fill_manual(values = c("#c6dcf7", "#7fb0ee", "#2a78d6", "#104281"), name = "distância entre o ponto de A e o novo ponto") +
  scale_x_continuous(expand = expansion(c(0, 0.42)), labels = function(x) format(x, big.mark = ".", decimal.mark = ",")) +
  guides(fill = guide_legend(title.position = "top")) +
  labs(title = "O que deixa de ser interpolado, e quão longe o ponto vai",
       subtitle = "Linhas com número aproximado na ordem atual que passam a número exato, por etapa de chegada.\n10 M de endereços do CadÚnico. A distância não é erro: sem verdade de campo, não diz qual ponto está certo.",
       x = "milhares de linhas", y = NULL) + tema + theme(panel.grid.major.y = element_blank(), plot.title.position = "plot")
ggsave(file.path(SAI, "fig_ordem_b_ganho.png"), gb, width = 8, height = 4.8, dpi = 200, bg = "#fcfcfb")
