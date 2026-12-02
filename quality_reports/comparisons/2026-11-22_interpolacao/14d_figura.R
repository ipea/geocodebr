# Issue #127 — figura da verdade simulada: Δ(π) em % de linhas com erro > 500 m (ordem − A), por classe.
# Lê só saidas/o14_delta_pi.csv e o14_delta_resumo.csv (14c_eval.R).
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
library(ggplot2)
cv <- read.csv(file.path(SAI, "o14_delta_pi.csv")); rs <- read.csv(file.path(SAI, "o14_delta_resumo.csv"))
sel <- function(d) d[d$metrica == "gt500" & ((d$variante == "exato" & d$ordem == "B") | (d$variante == "typo" & d$ordem == "G")), ]
cv <- sel(cv); rs <- sel(rs)
lab <- function(v) ifelse(v == "exato", "nome exato: J, B, G e U (J só na classe 2)", "nome com erro de digitação: G e U")
cv$serie <- lab(cv$variante); rs$serie <- lab(rs$variante)
cls <- c("2" = "Classe 2: número existe no mesmo CEP, em outro bairro", "3" = "Classe 3: número existe no mesmo bairro, em outro CEP")
cv$painel <- cls[as.character(cv$classe)]; rs$painel <- cls[as.character(rs$classe)]
rs$y <- 0; rs$rot <- paste0("empate em\nπ = ", format(rs$pi_empate, decimal.mark = ","))
rs$vj <- ifelse(rs$variante == "exato", -0.6, 1.5)
cores <- c("#2a78d6", "#eb6834"); names(cores) <- lab(c("exato", "typo"))
g <- ggplot(cv, aes(pi, delta, colour = serie, fill = serie)) +
  geom_hline(yintercept = 0, colour = "#52514e", linewidth = 0.4) +
  geom_ribbon(aes(ymin = lo, ymax = hi), alpha = 0.18, colour = NA) +
  geom_line(linewidth = 0.9) +
  geom_point(data = rs, aes(pi_empate, y), size = 2.4, show.legend = FALSE) +
  geom_text(data = rs[rs$variante == "exato", ], aes(pi_empate, y, label = rot), hjust = 1.08, vjust = -0.3, size = 3,
            colour = "#0b0b0b", lineheight = 0.9, show.legend = FALSE) +
  facet_wrap(~painel, ncol = 1, scales = "free_y") +
  scale_colour_manual(values = cores, breaks = names(cores), name = NULL) + scale_fill_manual(values = cores, breaks = names(cores), name = NULL) +
  scale_x_continuous(breaks = seq(0, 1, 0.2), labels = function(x) paste0(format(100 * x), "%")) +
  scale_y_continuous(labels = function(x) format(x, decimal.mark = ",")) +
  labs(title = "Quando antecipar o número exato vale a pena",
       subtitle = paste0("Diferença em pontos percentuais de linhas com erro > 500 m (ordem nova − A); abaixo de 0, a ordem nova erra menos.\n",
                         "π = parcela das linhas afetadas em que a casa falta no CNEFE (H3); 1 − π = chave do input errada (H1).\n",
                         "Simulação no CNEFE, 10 mil pares por classe; faixa = IC 95% por bootstrap."),
       x = "π: parcela de lacunas do CNEFE entre as linhas afetadas", y = "diferença em p.p. (ordem − A)") +
  theme_minimal(base_size = 11) +
  theme(plot.background = element_rect(fill = "#fcfcfb", colour = NA), panel.grid.minor = element_blank(),
        panel.grid.major = element_line(colour = "#e7e6e2", linewidth = 0.3), legend.position = "top", legend.justification = "left",
        plot.title = element_text(face = "bold", colour = "#0b0b0b"), plot.title.position = "plot",
        plot.subtitle = element_text(colour = "#52514e", size = 9), axis.text = element_text(colour = "#52514e"),
        strip.text = element_text(hjust = 0, face = "bold", colour = "#0b0b0b"), text = element_text(colour = "#0b0b0b"))
ggsave(file.path(SAI, "fig_ordem_d_verdade.png"), g, width = 7.6, height = 6.6, dpi = 200, bg = "#fcfcfb")
