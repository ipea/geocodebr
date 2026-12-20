library(targets)
library(dplyr)
library(sf)
library(ggplot2)

tar_load(output_censurado, branches = c(28, 44))
rais <- arrow::open_dataset(output_censurado)

rmbh <- geobr::read_metro_area(2024, 31) |> 
  filter(type == "RM de Belo Horizonte (MG)")

rais <- rais |> 
  filter(code_muni %in% rmbh$code_muni) |> 
  select(h3_address, year, T001, F001, code_muni) |> 
  collect()

rais <- rais |> 
  group_by(code_muni) |> 
  tidyr::complete(h3_address, tidyr::nesting(year), fill = list(T001 = 0, F001 = 0))

rais_sf <- rais |> 
  mutate(geometry = h3o::h3_from_strings(h3_address) |> st_as_sfc()) |> 
  st_as_sf()

trio <- filter(rmbh, name_muni %in% c("Belo Horizonte", "Contagem", "Betim"))

brk_firms <- purrr::map_dbl(2:8, ~2^.x)
brk_vinc <- purrr::map_dbl(1:7, ~round(3.5^.x))

ggplot(rais_sf) +
  geom_sf(aes(fill = F001, color = F001)) +
  scale_fill_viridis_b(breaks = brk_firms) +
  scale_color_viridis_b(breaks = brk_firms) +
  facet_wrap(~year) +
  spatialops::geom_bbox(trio) +
  theme_void() +
	theme(strip.text = element_text(face = "bold"))
ggsave("sidequests/firms_static.png", dpi = 300, bg = "white")

ggplot(rais_sf) +
  geom_sf(aes(fill = T001, color = T001)) +
  scale_fill_viridis_b(breaks = brk_vinc) +
  scale_color_viridis_b(breaks = brk_vinc) +
  facet_wrap(~year) +
  spatialops::geom_bbox(trio) +
  theme_void()
ggsave("sidequests/jobs_static.png", dpi = 300, bg = "white")

rais_delta <- rais_sf |> 
  filter(year %in% c(2019, 2023)) |> 
  tidyr::pivot_wider(names_from = year, values_from = c(T001, F001)) |> 
  mutate(T001 = T001_2023 - T001_2019, F001 = F001_2023 - F001_2019, .keep = "unused") |> 
  sf::st_as_sf()

quantile(rais_delta$T001, seq(0, 1, 0.1))
quantile(rais_delta$F001, seq(0, 1, 0.1))

args_firms <- list(low = "#B2182B", mid = "#F7F7F7", high = "#2166AC",
  midpoint = 0, limits = c(-362, 362))
args_vinc <- list(low = "#B2182B", mid = "#F7F7F7", high = "#2166AC",
  midpoint = 0, limits = c(-15e3, 15e3))

ggplot(rais_delta) +
  geom_sf(aes(fill = T001, color = T001)) +
  do.call(scale_fill_gradient2, args_vinc) +
  do.call(scale_color_gradient2, args_vinc) +
  spatialops::geom_bbox(trio) +
  labs(
    title = "Mudança de empregos de 2019 para 2023:",
    subtitle = "Movimentos reais ou erros de geolocalização?"
  ) +
  theme_void()
ggsave("sidequests/jobs_change.png", dpi = 300, bg = "white")

ggplot(rais_delta) +
  geom_sf(aes(fill = F001, color = F001)) +
  do.call(scale_fill_gradient2, args_firms) +
  do.call(scale_color_gradient2, args_firms) +
  spatialops::geom_bbox(trio) +
  labs(
    title = "Mudança de estabelecimentos de 2019 para 2023:",
    subtitle = "Reconfiguração urbana ou erros de geolocalização?"
  ) +
  theme_void()
ggsave("sidequests/firms_change.png", dpi = 300, bg = "white")

ibge6 <- stringr::str_sub(trio$code_muni, 1, 6) |> as.double()
rais_full <- c(2019, 2023) |> 
  purrr::map(
    \(yr) ipeadatalake::ler_rais(yr, "estab") |> 
    select(id_estab, cei_vinc, codemun, razao_social, qt_vinc_ativos) |> 
    filter(codemun %in% ibge6) |> 
    mutate(year = yr) |> 
    ipeadatalake::adicionar_geoloc("rais", yr)
  )
rais_full <- do.call(arrow::concat_tables, rais_full)

movers <- rais_full |> 
  summarise(n_hex = n_distinct(h3_09), .by = c(cei_vinc, id_estab)) |> 
  filter(n_hex > 1) |> 
  collect() |> 
  select(cei_vinc, id_estab)

movers <- rais_full |> 
  inner_join(movers) |> 
  collect()

moved_distance <- movers |>
  select(id_estab, cei_vinc, year, precisao, qt_vinc_ativos, h3_09) |> 
  tidyr::pivot_wider(names_from = year, values_from = c(precisao, h3_09, qt_vinc_ativos))

moved_distance <- moved_distance |> 
  mutate(
		dist = h3o::grid_distance(h3o::h3_from_strings(h3_09_2019), h3o::h3_from_strings(h3_09_2023))
	) |> 
  arrange(desc(dist))

move_vec <- c("municipio", "localidade", "logradouro", "cep", "numero_aproximado", "numero")
moved_distance <- moved_distance |> 
  mutate(across(starts_with("precisao"), ~factor(.x, levels = move_vec)))
# move_types <- distinct(moved_distance, precisao_2019, precisao_2023)
# move_types |> 
#   mutate(across(starts_with(precisao)))

n0 <- rais_full |> distinct(id_estab, cei_vinc) |> compute() |> nrow()
ggplot(moved_distance) +
	stat_ecdf(aes(x = dist)) +
  scale_y_continuous(labels = scales::label_percent()) +
	labs(
		title = "Relocação vs erro de geoloc — BH, Contagem e Betim",
		subtitle = paste(nrow(moved_distance), "de", n0, "firmas mudaram de endereço.",
			"Em 25% dos casos, o novo endereço fica a mais de 10 hexágonos de distância"),
		x = "Distância traversa", y = "Total acumulado"
	) #+
	# facet_grid(rows = vars(precisao_2023), cols = vars(precisao_2019))
ggsave("sidequests/movers_ecdf.png", dpi = 300, bg = "white")

moved_distance |> 
	count(precisao_2019, precisao_2023) |> 
	tidyr::pivot_wider(names_from = precisao_2023, values_from = n, names_sort = T, values_fill = 0)

moved_sankey <- moved_distance |> 
	rename(`2019` = precisao_2019, `2023` = precisao_2023) |> 
	ggsankey::make_long(`2019`, `2023`)

ggplot(
	moved_sankey, 
	aes(x = x, next_x = next_x, node = node, next_node = next_node, fill = factor(node))
) +
	ggsankey::geom_sankey(flow.alpha = 0.5) +
	ggsankey::geom_sankey_label(aes(label = node), hjust = -0.1) +
	scale_fill_brewer(palette = "Set2") +
	labs(title = "Migração de endereços por categoria de precisão") +
	ggsankey::theme_sankey() +
	theme(legend.position = "none")
ggsave("sidequests/precision_sankey.png", dpi = 300, bg = "white")

# top_vinc <- movers |>
# 	filter(year == 2023) |> 
# 	left_join(moved_distance) |> 
# 	filter(dist > 2) |> 
# 	select(id_estab, codemun, razao_social, qt_vinc_ativos, precisao, endereco_encontrado, dist) |> 
# 	arrange(desc(qt_vinc_ativos)) |> 
# 	slice_head(n = 20)

# rais_full |> 
# 	filter(id_estab == "17214149000176") |> 
# 	glimpse()

cnpjs <- c("37113180001876", "17214149000176", "16701716000156", "19674909000153")
rais_case <- c(2019, 2023) |> 
	purrr::map(
		function(yr) {
			ipeadatalake::ler_rais(yr, "estab") |> 
			select(
				id_estab, cei_vinc, razao_social, no_logradouro, nu_logradouro, bairro, cep, 
				codemun, uf, qt_vinc_ativos
			) |> 
			filter(id_estab %in% cnpjs) |> 
			mutate(year = yr) |> 
			ipeadatalake::adicionar_geoloc("rais", yr) |> 
			collect()
		} 
	) |> 
		bind_rows()

dput(rais_case)
