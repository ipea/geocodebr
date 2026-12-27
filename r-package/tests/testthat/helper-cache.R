# Redireciona, so durante o teste, a pasta de cache padrao e o arquivo que guarda
# a pasta escolhida para dentro de uma pasta temporaria. Todo teste que apaga
# dados TEM que usar esta funcao: sem ela, deletar_pasta_cache() apagaria o cache
# de verdade de quem roda os testes
local_cache_isolado <- function(nome = "geocodebr_teste", env = parent.frame()) {
  base <- tempfile(nome)
  dir.create(base)

  testthat::local_mocked_bindings(
    listar_pasta_cache_padrao = function() fs::path(base, "padrao"),
    listar_arquivo_config = function() fs::path(base, "config", "cache_dir"),
    .package = "geocodebr",
    .env = env
  )

  # trava: a pasta em uso tem que ser temporaria
  stopifnot(fs::path_has_parent(geocodebr::listar_pasta_cache(), tempdir()))

  return(base)
}

# cria uma subpasta de dados do geocodebr com um arquivo dentro
cria_release <- function(pasta, release = geocodebr:::data_release) {
  dir_release <- file.path(pasta, paste0("geocodebr_data_release_", release))
  dir.create(dir_release, recursive = TRUE)
  file.create(file.path(dir_release, "municipio.parquet"))
  return(dir_release)
}

# menor parquet valido, para fazer as vezes de um arquivo baixado
grava_parquet <- function(arquivos) {
  for (arquivo in arquivos) {
    arrow::write_parquet(data.frame(a = 1L), arquivo)
  }
}
