# Issue #127 — figura da verdade PBH: parcela das linhas decididas em que o ponto da ordem nova (G ou U) fica mais perto
# da casa (IC 95% por bootstrap de ruas), por célula, sempre contra B. Lê só saidas/pbh_celulas.csv e
# pbh_celulas_U.csv (15c_eval.R G / 15c_eval.R U).
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
library(ggplot2)
le <- function(arq, ord) { d <- read.csv(file.path(SAI, arq)); d <- d[d$sens == "principal (válidos, 500 m)", ]; d$ord <- ord; d }
t <- rbind(le("pbh_celulas.csv", "G"), le("pbh_celulas_U.csv", "U"))
t$chave <- paste(t$ord, t$celula)
rot <- c("G R1-da02" = "G · regra 1, da02\nnome exato no mesmo CEP, outro bairro",
         "G R1-da03" = "G · regra 1, da03\nnome exato no mesmo bairro, outro CEP",
         "G R2-memo" = "G · regra 2\nnúmero exato na mesma rua, fora do CEP/bairro",
         "U R2-memo" = "U = B + regra 2 (todas as linhas em que U muda)\nnúmero exato na mesma rua, fora do CEP/bairro")
t <- t[match(names(rot), t$chave), ]
t$nota <- sprintf("%s%% (IC %s–%s) · %s linhas, %d ruas%s", format(round(100 * t$p_G_mais_perto)),
                  round(100 * t$ic_lo), round(100 * t$ic_hi), trimws(format(t$n_decididas, big.mark = ".")), t$ruas,
                  ifelse(t$ruas < 50, " · poder insuficiente", ""))
t$cel <- factor(paste0(rot[t$chave], "\n", t$nota), levels = rev(paste0(rot[t$chave], "\n", t$nota)))
g <- ggplot(t, aes(p_G_mais_perto, cel)) +
  geom_vline(xintercept = 0.5, colour = "#52514e", linewidth = 0.4, linetype = "22") +
  geom_errorbar(aes(xmin = ic_lo, xmax = ic_hi), width = 0, orientation = "y", linewidth = 2, colour = "#2a78d6", alpha = 0.35) +
  geom_point(size = 3.2, colour = "#2a78d6") +
  annotate("text", x = 0.5, y = 4.62, label = "empate", size = 3, colour = "#52514e", hjust = -0.1) +
  scale_x_continuous(limits = c(0, 1), breaks = seq(0, 1, 0.25), labels = function(x) paste0(100 * x, "%")) +
  scale_y_discrete(expand = expansion(add = c(0.5, 0.8))) +
  labs(title = "Verdade da PBH: a regra 2 acerta, a regra 1 erra; U fica só com a regra 2",
       subtitle = paste0("Parcela das linhas em que o ponto da ordem nova (G ou U) fica mais perto da casa no cadastro da PBH (vs. ordem B).\n",
                         "CadÚnico de Belo Horizonte, 320.977 endereços; só as linhas em que a ordem nova difere de B e a casa foi achada."),
       x = "linhas em que a ordem nova fica mais perto que B", y = NULL) +
  theme_minimal(base_size = 11) +
  theme(plot.background = element_rect(fill = "#fcfcfb", colour = NA), panel.grid.minor = element_blank(),
        panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = "#e7e6e2", linewidth = 0.3),
        plot.title = element_text(face = "bold", colour = "#0b0b0b"), plot.title.position = "plot",
        plot.subtitle = element_text(colour = "#52514e", size = 9), axis.text = element_text(colour = "#52514e"),
        axis.text.y = element_text(colour = "#0b0b0b", hjust = 0, lineheight = 0.95), text = element_text(colour = "#0b0b0b"))
ggsave(file.path(SAI, "fig_ordem_e_pbh.png"), g, width = 7.6, height = 5.2, dpi = 200, bg = "#fcfcfb")
