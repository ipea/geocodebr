# diagnóstico de erros de geolocalização

library(dplyr)
library(sf)
library(ggplot2)
# targets::tar_load(rais_anual)

# dois clusters (fiat e aeroporto de confins) e os locais onde caíram
# cells <- tibble::tribble(
#   ~h3_09,            ~cluster, ~true_loc,
#   "89a88cd0213ffff", "fiat",   1        , 
# 	"89a88cd041bffff", "fiat",   0        ,
# 	"89a88cd0e2fffff", "fiat",   0        ,
# 	"89a88c535a3ffff", "cnf",    1        ,
# 	"89a88c52637ffff", "cnf",    0        
# )

true_addr <- tibble::tribble(
  ~uf  , ~municipio, ~logradouro       , ~numero, ~cep       , ~bairro           , ~h3_09           ,           
  "MG" , "BETIM"   , "avenida contorno", 3455   , "32669-900", "paulo camilo"    , "89a88cd0213ffff", 
  "MG" , "CONFINS" , "rodovia LMG-800" , 7900   , "33500-900", "bairro aeroporto", "89a88c535a3ffff" 
)
true_addr$cluster <- c("fiat", "cnf")
true_addr$lat <- c(-19.957365, -19.632278) 
true_addr$lon <- c(-44.110931, -43.963911)


# estabelecimentos verdadeiros - filtrar pelo cep (grande usuário)
rais <- ipeadatalake::ler_rais(2023, "estab") |>
	select(razao_social, no_logradouro, nu_logradouro, bairro, codemun, cep, uf, 
id_estab, cei_vinc, clas_cnae20, qt_vinc_ativos) |> 
	filter(cep %in% c("32669-900", "33500-900"))

cluster_ceps <- select(true_addr, cluster, cep)
rais <- inner_join(rais, cluster_ceps) |> 
  collect() 

## geocode v1: fornecer endereço completo
geo_1 <- geocodebr::geocode(
	rais,
	campos_endereco = geocodebr::definir_campos(
		estado = "uf", municipio = "codemun", logradouro = "no_logradouro", numero = "nu_logradouro",
		cep = "cep", localidade = "bairro"
	),
	resultado_completo = T,
	resolver_empates = T,
	h3_res = 9
) |> 
	mutate(iteration = "Todos os campos")

## geocode v2: só com cep
geo_2 <- geocodebr::geocode(
	rais,
	campos_endereco = geocodebr::definir_campos(
		estado = "uf", municipio = "codemun", cep = "cep", localidade = "bairro"
	),
	resultado_completo = T,
	resolver_empates = T,
	h3_res = 9
) |> 
	mutate(iteration = "Só o CEP")


## geocode inputado: passar o endereço "certinho" pra ver se ele consegue pescar
rais_addr_fixed <- rais |> 
	select(-c(uf, codemun, no_logradouro, nu_logradouro, cep, bairro)) |> 
	left_join(select(true_addr, -c(h3_09, lat, lon)))

### v3: completo
geo_3 <- geocodebr::geocode(
	rais_addr_fixed,
	campos_endereco = geocodebr::definir_campos(
		estado = "uf", municipio = "municipio", numero = "numero", cep = "cep", localidade = "bairro"
	),
	resultado_completo = T,
	resolver_empates = T,
	h3_res = 9
) |> 
	mutate(iteration = "Imputado, completo")

### v4: SEM o cep
geo_4 <- geocodebr::geocode(
	rais_addr_fixed,
	campos_endereco = geocodebr::definir_campos(
		estado = "uf", municipio = "municipio", numero = "numero", localidade = "bairro"
	),
	resultado_completo = T,
	resolver_empates = T,
	h3_res = 9
) |> 
	mutate(iteration = "Imputado, sem CEP")

### v5: apelar (geocode ex-ante)
geo_5 <- rais |> 
	left_join(select(true_addr, cluster, lat, lon, h3_09)) |> 
  mutate(iteration = "Endereço real", precisao = "manual", desvio_metros = 0)

rais_long <- bind_rows(geo_1, geo_2, geo_3, geo_4, geo_5) |> 
	group_by(h3_09, cluster, precisao, iteration) |> 
  summarise(
    F001 = n_distinct(razao_social), T001 = sum(qt_vinc_ativos),
		desvio_metros = mean(desvio_metros)
	)

rais_long <- mutate(rais_long, geometry = st_as_sfc(h3o::h3_from_strings(h3_09))) |> 
	st_as_sf()

rais_long |> 
	group_by(cluster) |> 
  group_split() |> 
	purrr::map(
		function(x) {
			y <- x$cluster[1]
      msl <-ifelse(y == "fiat", 0.01, 0.005)  
			p <- ggplot(x) +
				geom_sf(aes(fill = T001)) + #desvio_metros
        # geom_sf(data = pts, color = "red") +
				# scale_fill_viridis_c(limits = c(0, 3500)) +
        ggrepel::geom_text_repel(
					aes(label = paste(iteration, precisao, sep = ", "), geometry = geometry), 
					stat = "sf_coordinates", nudge_x = msl, min.segment.length = 0,
				) +
        scale_fill_distiller(palette = "RdPu", direction = 1) +
				labs(title = y) +
				# facet_grid(~iteration) +
        theme_linedraw()
      return(p)
		} 
	) #|> 
		# patchwork::wrap_plots(nrow = 2, guides = "collect")

library(mapview)
mapviewOptions(platform = "leafgl")

cache <- geocodebr::listar_dados_cache() |> 
	grep(pattern = "cep", x = _, value = T)

cep <- arrow::open_dataset(cache) |> 
	filter(cep == "32669-900") |> 
	collect()

cep$lat
cep$lon

geo_1 |> 
	# filter(stringr::str_detect(endereco_encontrado, "AVENIDA DO CONTORNO")) |> 
	select(lat, lon, razao_social, qt_vinc_ativos, cep, endereco_encontrado) |> 
	mutate(ll = paste(round(lat, 4), round(lon, 4), sep = ", "), .keep = "unused") |> 
	slice_max(qt_vinc_ativos, by = ll) |> 
	pull(ll)


bha <- ipeadatalake::ler_rais(2023, "estab") |> 
	select(razao_social, no_logradouro, nu_logradouro, bairro, codemun, cep, uf, 
    id_estab, cei_vinc, clas_cnae20, qt_vinc_ativos) |> 
  filter(cep == "33500-900") |> 
	# filter(id_estab == "19674909000153") |> 
	collect()

cep_bha <- arrow::open_dataset(cache) |> 
	filter(code_muni == 3117876) |> 
	collect()


bha <- ipeadatalake::adicionar_geoloc(bha, "rais", 2023)

geo_bha <-  geocodebr::geocode(
	bha,
	campos_endereco = geocodebr::definir_campos(
		estado = "uf", municipio = "codemun", logradouro = "no_logradouro", numero = "nu_logradouro",
		cep = "cep", localidade = "bairro"
	),
	resultado_completo = T,
	resolver_empates = T,
	h3_res = 9
)




bsb <- ipeadatalake::ler_rais(2023, "estab") |> 
	filter(cep == "71608-900") |> 
  # filter(id_estab == "15559082000186") |> 
	collect()
bsb_3 <- ipeadatalake::ler_rais(2002, "estab") |> 
	filter(clas_cnae10 == "62103") |> 
  # filter(id_estab == "15559082000186") |> 
	collect()

	geo_1 <- geocodebr::geocode(
	bsb,
	campos_endereco = geocodebr::definir_campos(
		estado = "uf", municipio = "codemun", logradouro = "no_logradouro", numero = "nu_logradouro",
		cep = "cep", localidade = "bairro"
	),
	resultado_completo = T,
	resolver_empates = T,
	h3_res = 9
)

geo_2 <- geocodebr::geocode(
	bsb,
	campos_endereco = geocodebr::definir_campos(
		estado = "uf", municipio = "codemun", cep = "cep", localidade = "bairro"
	),
	resultado_completo = T,
	resolver_empates = T,
	h3_res = 9
)