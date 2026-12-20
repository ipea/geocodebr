# 1 hospital sara (id_satab 37113180001876): por que foi encontrado na pl03, e nao pl02 o CEP esta presente e correto. E o geocodebe tenta pl02 antes de pl03.
# 2 hospital Felicio Rocho (id_satab 17214149000176): por que foi encontrado na db01, e nao dc02 o CEP esta presente e correto. E o geocodebe tenta dc02 antes de db01
# 3 fiat. # mudou bairro para nome "errado". dai perde precisao mesmo....  alternativa.... pegar end do b-cadastro


library(geocodebr)
library(dplyr)

# generate data
cnpjs <- c("37113180001876", "17214149000176", "16701716000156", "19674909000153")

input <- c(2019, 2023) |>
  purrr::map(
    function(yr) {
      ipeadatalake::ler_rais(yr, "estab") |>
        select(
          id_estab, cei_vinc, razao_social, no_logradouro, nu_logradouro, bairro, cep,
          codemun, uf, qt_vinc_ativos
        ) |>
        filter(id_estab %in% cnpjs) |>
        mutate(year = yr) |>
        # ipeadatalake::adicionar_geoloc("rais", yr) |>
        collect()
    }
  ) |>
  bind_rows()

head(input)

# geocode
fields <- geocodebr::definir_campos(
  logradouro = "no_logradouro",
  numero = "nu_logradouro",
  cep = "cep",
  localidade = "bairro",
  municipio = "codemun",
  estado = "uf"
)

df2 <- geocodebr::geocode(
  enderecos = input,
  campos_endereco = fields,
  resolver_empates = TRUE
)


# interactive visualization
a2 <- sfheaders::sf_point(
  obj = df2,
  x = 'lon',
  y = 'lat',
  keep = TRUE
)
sf::st_crs(a2) <- 4674

mapview::mapview(a1, col.regions = "red")
  # mapview::mapview(a2, col.regions = "green")





library(duckdb)

conn <- DBI::dbConnect(duckdb::duckdb())

# Jaro similarity
DBI::dbGetQuery(conn, "
  SELECT jaro_similarity('SETOR DE HABITACOES INDIVIDUAIS NORTE 11', 'SETOR DE HABITACOES INDIVIDUAIS NORTE 12') AS similarity
")


#
#
#
f <- geocodebr::listar_dados_cache()
aaaaa <- f[2] |> arrow::open_dataset()

aaaaa <- aaaaa |>
  collect() |>
  filter(stringr::str_detect(cep, "9\\d{2}$")) |>
  # filter(cep == "30110-934") |>

 aaaaa |>
  filter(municipio == "CONFINS") |>
  collect()


aaaaa <- sfheaders::sf_point(
  obj = aaaaa,
  x = 'lon',
  y = 'lat',
  keep = TRUE
)
sf::st_crs(aaaaa) <- 4674

mapview::mapview(aaaaa)
#
#
#
#
#
#
#
# es <- ipeadatalake::ler_bcadastro(data = 202402, base = 'cnpj-estabelecimentos')
#
# es2 <- es |>
#   filter(id == '16701716000156') |>
#   collect()
#
#
# glimpse(es2)
#
#
#
# cnpjs <- c("37113180001876", "17214149000176", "16701716000156", "19674909000153")
#
#
