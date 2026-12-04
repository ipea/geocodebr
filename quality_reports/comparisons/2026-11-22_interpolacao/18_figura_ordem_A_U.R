# Issue #127 (01/12): figura para a resposta — posição de cada etapa numerada na ordem atual (A) e na nova (U).
# Gráfico de inclinação (slope chart). Saída: saidas/fig_ordem_A_U.png
library(ggplot2)
SAI <- "L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/saidas"
A <- c("dn01","da01","pn01","pa01","dn02","da02","pn02","pa02","dn03","da03","pn03","pa03","dn04","da04")
U <- c("dn01","dn02","dn03","da01","pn01","pn02","pn03","pa01","da02","pa02","da03","pa03","dn04","da04")
d <- data.frame(etapa = A, pA = seq_along(A), pU = match(A, U))
d$mov <- factor(ifelse(d$pU < d$pA, "antecipada", ifelse(d$pU > d$pA, "adiada", "mesma posição")),
                levels = c("antecipada", "adiada", "mesma posição"))
d$delta <- ifelse(d$pU == d$pA, "", ifelse(d$pU < d$pA, sprintf("\u25B2 %d", d$pA - d$pU), sprintf("\u25BC %d", d$pU - d$pA)))
cores <- c("antecipada" = "#2a78d6", "adiada" = "#eb6834", "mesma posição" = "#b4b2a9")
ink <- "#0b0b0b"; ink2 <- "#52514e"; sup <- "#fcfcfb"
x0 <- 1; x1 <- 2
g <- ggplot(d) +
  geom_segment(aes(x = x0, xend = x1, y = pA, yend = pU, colour = mov), linewidth = 1.1, lineend = "round") +
  geom_point(aes(x = x0, y = pA, colour = mov), size = 3.2, stroke = 1.2, fill = sup, shape = 21) +
  geom_point(aes(x = x1, y = pU, colour = mov), size = 3.2, stroke = 1.2, fill = sup, shape = 21) +
  geom_text(aes(x = x0 - 0.05, y = pA, label = sprintf("%s   %2d", etapa, pA)), hjust = 1, family = "mono", size = 3.9, colour = ink) +
  geom_text(aes(x = x1 + 0.05, y = pU, label = sprintf("%2d   %s", pU, etapa)), hjust = 0, family = "mono", size = 3.9, colour = ink) +
  geom_text(aes(x = x1 + 0.47, y = pU, label = delta), hjust = 0, size = 3.4, colour = ink2) +
  annotate("text", x = c(x0, x1), y = 0, label = c("ordem atual", "ordem nova"), fontface = "bold", size = 4.3, colour = ink) +
  scale_y_reverse(limits = c(14.6, -0.4)) +
  scale_x_continuous(limits = c(0.45, 2.8)) +
  scale_colour_manual(values = cores, name = NULL) +
  labs(title = "Posição das etapas com número no laço do geocode()",
       subtitle = "14 das 25 etapas do laço. As outras 11 (sem número: dl, pl, dc, db, dm)
vêm depois destas e não mudam de ordem",
       caption = paste0("d = logradouro exato · p = logradouro por similaridade · n = número exato · a = número interpolado\n",
                        "chave: 01 = CEP + bairro · 02 = CEP · 03 = bairro · 04 = só município")) +
  theme_void(base_size = 12) +
  theme(plot.background = element_rect(fill = sup, colour = NA),
        plot.title = element_text(face = "bold", colour = ink, margin = margin(b = 4)),
        plot.subtitle = element_text(colour = ink2, lineheight = 1.15, margin = margin(b = 10)),
        plot.caption = element_text(colour = ink2, hjust = 0, size = 9.5, lineheight = 1.2, margin = margin(t = 10)),
        legend.position = "top", legend.justification = "left", legend.text = element_text(colour = ink, size = 10.5),
        plot.margin = margin(16, 20, 12, 20))
ggsave(file.path(SAI, "fig_ordem_A_U.png"), g, width = 6.4, height = 7.2, dpi = 200, bg = sup)
