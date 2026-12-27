# skip tests because they take too much time
skip_if(Sys.getenv("TEST_ONE") != "")
testthat::skip_on_cran()
testthat::skip_if_not_installed("arrow")

# O caminho do cache entra em consultas SQL. Um apostrofo nele (e.g. numa pasta
# C:/Users/d'avila) nao pode quebrar nenhuma delas

cnefe_falso <- data.frame(
  code_muni = 5300108L,
  estado = "DF",
  municipio = "BRASILIA",
  logradouro = "AVENIDA TESTE",
  numero = 1L,
  cep = "70390-025",
  localidade = "ASA NORTE",
  lat = -15.79,
  lon = -47.89,
  endereco_completo = "AVENIDA TESTE, 1 - ASA NORTE, BRASILIA - DF",
  n_casos = 1L,
  n_setor = 1L,
  desvio_metros = 0L,
  cod_setor = "530010805000001"
)

# grava a tabela falsa numa pasta de cache com apostrofo e devolve a pasta
cache_com_apostrofo <- function(tabela, env = parent.frame()) {
  base <- local_cache_isolado("d'avila", env = env)
  suppressMessages(definir_pasta_cache(file.path(base, "cache")))

  arquivo <- caminho_parquet(tabela)
  fs::dir_create(dirname(arquivo))
  arrow::write_parquet(cnefe_falso, arquivo)

  stopifnot(grepl("'", listar_pasta_cache(), fixed = TRUE))
  return(listar_pasta_cache())
}

test_that("busca_por_cep funciona com apostrofo no caminho do cache", {
  cache_com_apostrofo("municipio_logradouro_cep_localidade")

  res <- busca_por_cep("70390-025", verboso = FALSE)
  expect_identical(res$logradouro, "AVENIDA TESTE")
})

test_that("geocode_reverso funciona com apostrofo no caminho do cache", {
  cache_com_apostrofo("municipio_logradouro_cep_localidade")

  ponto <- sf::st_as_sf(
    data.frame(id = 1L, lon = -47.8901, lat = -15.7901),
    coords = c("lon", "lat"),
    crs = 4674
  )
  res <- geocode_reverso(ponto, verboso = FALSE, n_cores = 1)
  expect_identical(res$logradouro, "AVENIDA TESTE")
})

test_that("as tabelas do geocode() sao lidas com apostrofo no caminho do cache", {
  con <- create_geocodebr_db(n_cores = 1)
  on.exit(duckdb::dbDisconnect(con), add = TRUE)
  DBI::dbWriteTable(con, "input_padrao_db", cnefe_falso[c("estado", "municipio")])

  pasta <- cache_com_apostrofo("municipio_logradouro_cep_localidade")

  # tabela de logradouros unicos (match probabilistico) primeiro: ela so le o
  # parquet enquanto a tabela de referencia ainda nao existe no banco
  unicos <- register_unique_logradouros_table(con, "pl01", pasta)
  expect_identical(DBI::dbReadTable(con, unicos)$logradouro, "AVENIDA TESTE")

  register_cnefe_table(con, "dl01", pasta)
  tabela <- DBI::dbReadTable(con, get_reference_table("dl01"))
  expect_identical(tabela$logradouro, "AVENIDA TESTE")
})
