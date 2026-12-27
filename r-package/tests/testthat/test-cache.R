# skip tests because they take too much time
skip_if(Sys.getenv("TEST_ONE") != "")
testthat::skip_on_cran()
testthat::skip_if_not_installed("arrow")

cache_config_file <- geocodebr:::listar_arquivo_config()
default_cache_dir <- geocodebr:::listar_pasta_cache_padrao()

# definir_pasta_cache -----------------------------------------------------------

tester <- function(path = NULL) definir_pasta_cache(path)

test_that("errors with incorrect input", {
  expect_error(tester(1))
  expect_error(tester(c("aaa", "bbb")))
  expect_error(tester(path))

})

test_that("behaves correctly", {
  # if the cache config file exists, we save its current content just to make
  # sure our tests don't disturb any workflows we have. if it doesn't, we delete
  # the file we created during the test

  if (fs::file_exists(cache_config_file)) {
    config_file_content <- readLines(cache_config_file)
    on.exit(writeLines(config_file_content, cache_config_file), add = TRUE)
  } else {
    on.exit(fs::file_delete(cache_config_file), add = TRUE)
  }

  # by default uses a versioned dir inside the default R cache dir

  fn_result <- suppressMessages(definir_pasta_cache(path = NULL))
  expect_type(fn_result, "character")
  expect_identical(fn_result, as.character(default_cache_dir))
  expect_identical(readLines(cache_config_file), unclass(default_cache_dir))

  # um caminho relativo e salvo como caminho completo
  fn_result <- suppressMessages(definir_pasta_cache("aaa"))
  expect_type(fn_result, "character")
  expect_identical(fn_result, as.character(fs::path_abs("aaa")))
  expect_identical(readLines(cache_config_file), fn_result)
})

test_that("definir_pasta_cache rejeita caminho vazio e nao muda a pasta salva", {
  base <- local_cache_isolado()
  suppressMessages(definir_pasta_cache(file.path(base, "escolhida")))
  antes <- listar_pasta_cache()

  for (vazio in c("", "   ")) {
    expect_error(
      definir_pasta_cache(vazio),
      "`path` n\u00e3o pode ser vazio",
      class = "geocodebr_error_pasta_cache_vazia"
    )
  }

  expect_identical(listar_pasta_cache(), antes)
})

test_that("caminho relativo aponta sempre para a mesma pasta", {
  base <- local_cache_isolado()
  dir.create(file.path(base, "trabalho"))
  wd <- setwd(base)
  on.exit(setwd(wd), add = TRUE)

  suppressMessages(definir_pasta_cache("dados"))
  antes <- listar_pasta_cache()
  expect_true(fs::is_absolute_path(antes))
  expect_identical(basename(antes), "dados")

  setwd("trabalho")
  expect_identical(listar_pasta_cache(), antes)
})

test_that("messages are formatted correctly", {
  if (fs::file_exists(cache_config_file)) {
    config_file_content <- readLines(cache_config_file)
    on.exit(writeLines(config_file_content, cache_config_file), add = TRUE)
  } else {
    on.exit(fs::file_delete(cache_config_file), add = TRUE)
  }

  expect_snapshot(
    definir_pasta_cache(path = NULL),
    transform = function(x) sub(default_cache_dir, "<path_to_default_dir>", x),
    cnd_class = TRUE
  )
})

# listar_pasta_cache -----------------------------------------------------------

test_that("behaves correctly", {
  # if the cache config file exists, we save its current content just to make
  # sure our tests don't disturb any workflows we have. if it doesn't, we delete
  # the file we created during the test

  if (fs::file_exists(cache_config_file)) {
    config_file_content <- readLines(cache_config_file)
    on.exit(writeLines(config_file_content, cache_config_file), add = TRUE)
  } else {
    on.exit(fs::file_delete(cache_config_file), add = TRUE)
  }

  # if the cache config file exists, return its content. otherwise, returns the
  # default cache dir

  if (fs::file_exists(cache_config_file)) fs::file_delete(cache_config_file)
  expect_identical(listar_pasta_cache(), as.character(default_cache_dir))

  writeLines("aaa", cache_config_file)
  expect_identical(listar_pasta_cache(), "aaa")
})

# listar_dados_cache --------------------------------------------------------

test_that("errors with incorrect input", {
  expect_error(listar_dados_cache(1))
  expect_error(listar_dados_cache(NA))
  expect_error(listar_dados_cache(c(TRUE, TRUE)))
})

test_that("behaves correctly", {
  # if the cache config file exists, we save its current content just to make
  # sure our tests don't disturb any workflows we have. if it doesn't, we delete
  # the file we created during the test

  if (fs::file_exists(cache_config_file)) {
    config_file_content <- readLines(cache_config_file)
    on.exit(writeLines(config_file_content, cache_config_file), add = TRUE)
  } else {
    on.exit(fs::file_delete(cache_config_file), add = TRUE)
  }

  # we set the cache dir to a temporary directory to not mess with any cached
  # data we may already have

  tmpdir <- tempfile()
  fs::dir_create(tmpdir)

  suppressMessages(definir_pasta_cache(tmpdir))

  expect_identical(listar_dados_cache(), character(0))

  # previously, we used download_cnefe(progress = FALSE) here to download cnefe
  # data before listing the content. however, this takes a long time, and
  # afterall we only need to make sure that the function lists whatever files we
  # have in the directory. so we create empty temp files to test if the function
  # is working

  file.create(fs::path(tmpdir, c("oie.parquet", "hello.parquet")))

  cnefe_files <- listar_dados_cache()
  expect_identical(basename(cnefe_files), c("hello.parquet", "oie.parquet"))

  # expect a tree-like message and invisible value when print_tree=TRUE

  expect_snapshot(
    listar_dados_cache(print_tree = TRUE),
    transform = function(x) sub(listar_pasta_cache(), "<path_to_cache_dir>", x)
  )
})

# deletar_pasta_cache ---------------------------------------------------------

mostra_pasta <- function(x) {
  # as mensagens quebram linha conforme o tamanho do caminho: junta antes
  x <- gsub("\\s+", " ", paste(x, collapse = " "))
  gsub(fs::path_abs(listar_pasta_cache()), "<pasta>", x, fixed = TRUE)
}

test_that("deletar_pasta_cache apaga a pasta padrao inteira", {
  base <- local_cache_isolado()
  padrao <- file.path(base, "padrao")

  # inclusive dados de versoes antigas, salvos com outro nome
  cria_release(padrao)
  dir.create(file.path(padrao, "data_release_v0.2.0"))

  expect_snapshot(
    res <- deletar_pasta_cache(),
    cnd_class = TRUE,
    transform = mostra_pasta
  )
  expect_identical(res, as.character(fs::path_norm(padrao)))
  expect_false(dir.exists(padrao))

  # pasta que nao existe: nao diz que apagou
  expect_message(deletar_pasta_cache(), "Nenhum dado em cache local")
  expect_message(listar_dados_cache(), "Nenhum dado em cache local")
})

test_that("deletar_pasta_cache apaga a pasta que versoes antigas salvavam dentro da padrao", {
  base <- local_cache_isolado()
  antiga <- file.path(base, "padrao", "data_release_v0.2.0")
  dir.create(antiga, recursive = TRUE)
  file.create(file.path(antiga, "municipio.parquet"))
  suppressMessages(definir_pasta_cache(antiga))

  suppressMessages(deletar_pasta_cache())
  expect_false(dir.exists(antiga))
})

test_that("deletar_pasta_cache mantem os arquivos do usuario numa pasta escolhida por ele", {
  base <- local_cache_isolado()
  escolhida <- file.path(base, "escolhida")
  do_usuario <- c("analise.R", ".Renviron", "backup_geocodebr_data_release_v0.4.1")

  dir.create(escolhida)
  file.create(file.path(escolhida, do_usuario[1:2]))
  dir.create(file.path(escolhida, do_usuario[3]))
  cria_release(escolhida)
  cria_release(escolhida, "v0.0.1")
  suppressMessages(definir_pasta_cache(escolhida))

  expect_snapshot(
    res <- deletar_pasta_cache(),
    cnd_class = TRUE,
    transform = mostra_pasta
  )
  expect_identical(res, as.character(fs::path_norm(escolhida)))
  expect_setequal(list.files(escolhida, all.files = TRUE, no.. = TRUE), do_usuario)

  # sem dados do geocodebr na pasta, nada e apagado
  expect_snapshot(
    deletar_pasta_cache(),
    cnd_class = TRUE,
    transform = mostra_pasta
  )
  expect_setequal(list.files(escolhida, all.files = TRUE, no.. = TRUE), do_usuario)
})

test_that("deletar_pasta_cache nao apaga a pasta de trabalho", {
  # ate a v0.7.0, definir_pasta_cache("") salvava ".", a pasta de trabalho
  base <- local_cache_isolado()
  projeto <- file.path(base, "projeto")
  dir.create(projeto)
  file.create(file.path(projeto, "analise.R"))
  cria_release(projeto)
  dir.create(file.path(base, "config"))
  writeLines(".", file.path(base, "config", "cache_dir"))

  wd <- setwd(projeto)
  on.exit(setwd(wd), add = TRUE)

  # a mensagem mostra o caminho completo, e nao "."
  expect_message(deletar_pasta_cache(), "projeto")
  expect_identical(list.files(projeto), "analise.R")
})

test_that("deletar_pasta_cache da erro quando nao consegue apagar", {
  # so no Windows um arquivo aberto impede que ele seja apagado
  skip_if_not(.Platform$OS.type == "windows")

  base <- local_cache_isolado()
  escolhida <- file.path(base, "escolhida")
  arquivo <- file.path(cria_release(escolhida), "municipio.parquet")
  suppressMessages(definir_pasta_cache(escolhida))

  con <- file(arquivo, open = "rb")
  on.exit(close(con), add = TRUE)

  expect_error(
    deletar_pasta_cache(),
    "N\u00e3o foi poss\u00edvel apagar",
    class = "geocodebr_error_cache_nao_apagado"
  )
})

# caminho_parquet --------------------------------------------------------------

test_that("caminho_parquet monta o caminho dentro do release corrente", {
  if (fs::file_exists(cache_config_file)) {
    config_file_content <- readLines(cache_config_file)
    on.exit(writeLines(config_file_content, cache_config_file), add = TRUE)
  } else {
    on.exit(fs::file_delete(cache_config_file), add = TRUE)
  }

  tmpdir <- tempfile()
  fs::dir_create(tmpdir)
  suppressMessages(definir_pasta_cache(tmpdir))

  caminho <- geocodebr:::caminho_parquet("municipio_cep")

  expect_type(caminho, "character")
  expect_length(caminho, 1)
  expect_identical(basename(caminho), "municipio_cep.parquet")
  expect_identical(
    basename(dirname(caminho)),
    paste0("geocodebr_data_release_", geocodebr:::data_release)
  )
  expect_identical(
    as.character(fs::path_norm(dirname(dirname(caminho)))),
    as.character(fs::path_norm(tmpdir))
  )

  # o arquivo nao precisa existir, mas o input precisa ser uma string unica
  expect_error(geocodebr:::caminho_parquet(1))
  expect_error(geocodebr:::caminho_parquet(c("aaa", "bbb")))
})

# apaga_data_release_antigo ----------------------------------------------------

test_that("apaga_data_release_antigo preserva o release corrente", {
  if (fs::file_exists(cache_config_file)) {
    config_file_content <- readLines(cache_config_file)
    on.exit(writeLines(config_file_content, cache_config_file), add = TRUE)
  } else {
    on.exit(fs::file_delete(cache_config_file), add = TRUE)
  }

  # usa uma pasta temporaria para nao mexer em dados que ja estejam em cache
  tmpdir <- tempfile()
  fs::dir_create(tmpdir)
  suppressMessages(definir_pasta_cache(tmpdir))

  dir_corrente <- paste0("geocodebr_data_release_", geocodebr:::data_release)

  cria_releases <- function(dirs) {
    unlink(list.dirs(tmpdir, recursive = FALSE), recursive = TRUE)
    for (d in dirs) {
      fs::dir_create(fs::path(tmpdir, d))
      file.create(fs::path(tmpdir, d, "municipio.parquet"))
    }
  }

  releases_no_cache <- function() {
    basename(list.dirs(geocodebr:::listar_pasta_cache(), recursive = FALSE))
  }

  # release antigo convivendo com o corrente: apaga so o antigo
  cria_releases(c("geocodebr_data_release_v0.0.1", dir_corrente))
  geocodebr:::apaga_data_release_antigo()
  expect_identical(releases_no_cache(), dir_corrente)
  expect_true(file.exists(fs::path(tmpdir, dir_corrente, "municipio.parquet")))

  # pasta de release com nome fora do padrao nao derruba a funcao
  cria_releases(c("geocodebr_data_release_dev", dir_corrente))
  expect_no_error(geocodebr:::apaga_data_release_antigo())
  expect_identical(releases_no_cache(), dir_corrente)

  # pasta do usuario que so tem o nome parecido nao e apagada
  parecida <- "backup_geocodebr_data_release_v0.0.1"
  cria_releases(c(parecida, dir_corrente))
  geocodebr:::apaga_data_release_antigo()
  expect_setequal(releases_no_cache(), c(parecida, dir_corrente))

  # so o release corrente: nada e apagado
  cria_releases(dir_corrente)
  geocodebr:::apaga_data_release_antigo()
  expect_identical(releases_no_cache(), dir_corrente)

  # cache sem nenhuma pasta de release
  cria_releases(character(0))
  expect_no_error(geocodebr:::apaga_data_release_antigo())
})
