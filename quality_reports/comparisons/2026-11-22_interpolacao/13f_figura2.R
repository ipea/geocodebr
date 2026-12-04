# Issue #127, lotes 2 e 3 — figura: ganho em número exato × linhas deslocadas a mais de 1 km, por ordem (A–P e U).
# Lê só os CSVs gravados por 13e_compara2.R. Q–T ficam de fora (acrescentam etapas; não são reordenações).
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
library(ggplot2)
rs <- read.csv(file.path(SAI, "ordem2_resumo.csv")); fd <- read.csv(file.path(SAI, "ordem2_dist_familia.csv"))
tp <- read.csv(file.path(SAI, "ordem2_tempo.csv"))
ex <- unlist(fd[grepl("^1", fd$familia), -1])
d <- data.frame(ordem = c(LETTERS[2:16], "U")); d$ganho <- ex[d$ordem] - ex["A"]
d$longe <- with(rs[match(d$ordem, rs$ordem), ], mudam * p_1km / 100) / 1e3
d$tempo <- tp$veredito[match(d$ordem, tp$ordem)]
d$tempo <- factor(c("mais rapida" = "mais rápida que A", "sem diferenca detectavel" = "sem diferença detectável", "mais lenta" = "mais lenta que A")[d$tempo],
                  c("mais rápida que A", "sem diferença detectável", "mais lenta que A"))
d$rot <- d$ordem; d$rot[d$ordem == "B"] <- "B · K · M"; d$rot[d$ordem %in% c("K", "M")] <- ""; d$rot[d$ordem == "U"] <- ""; d$rotU <- ifelse(d$ordem == "U", "U", "")
d$esq <- d$ordem %in% c("N", "G", "D"); d <- d[c(2:nrow(d), 1), ]  # B por ultimo: fica por cima de K e M
g <- ggplot(d, aes(ganho, longe)) +
  geom_point(aes(colour = tempo, shape = tempo), size = 3.2) +
  geom_text(data = d[!d$esq, ], aes(label = rot), hjust = 0, nudge_x = 0.09, size = 3.5, colour = "#0b0b0b") +
  geom_text(data = d[d$esq, ], aes(label = rot), hjust = 1, nudge_x = -0.09, size = 3.5, colour = "#0b0b0b") +
  geom_text(data = d[d$ordem == "U", ], aes(label = rotU), hjust = 1, nudge_x = -0.09, nudge_y = 2.5, size = 3.5, colour = "#0b0b0b") +
  scale_colour_manual(values = c("#2a78d6", "#52514e", "#eb6834"), name = "tempo de geocode()", drop = FALSE) +
  scale_shape_manual(values = c(17, 16, 15), name = "tempo de geocode()", drop = FALSE) +
  scale_x_continuous(limits = c(0, 6.8), breaks = 0:6, labels = function(x) format(x, decimal.mark = ",")) +
  scale_y_continuous(limits = c(0, 130), breaks = seq(0, 125, 25)) +
  labs(title = "Ganho em número exato e deslocamento grande, por ordem",
       subtitle = "Cada ponto é uma ordem, comparada com a atual (A). 10 M de endereços do CadÚnico.\nA distância não é erro: sem verdade de campo, não diz qual dos dois pontos está certo.",
       x = "ganho em número exato (pontos percentuais sobre A)", y = "milhares de linhas que mudam mais de 1 km") +
  theme_minimal(base_size = 11) +
  theme(plot.background = element_rect(fill = "#fcfcfb", colour = NA), panel.grid.minor = element_blank(),
        panel.grid.major = element_line(colour = "#e7e6e2", linewidth = 0.3), legend.position = "top", legend.justification = "left",
        plot.title = element_text(face = "bold", colour = "#0b0b0b"), plot.title.position = "plot",
        plot.subtitle = element_text(colour = "#52514e", size = 9.5), axis.text = element_text(colour = "#52514e"), text = element_text(colour = "#0b0b0b"))
ggsave(file.path(SAI, "fig_ordem_c_ganho_risco.png"), g, width = 7.6, height = 5, dpi = 200, bg = "#fcfcfb")
print(d)
