data_release <- "v0.5.0"

listar_pasta_cache_padrao <- function() {
  fs::path(
    tools::R_user_dir("geocodebr", which = "cache")
  )
}

listar_arquivo_config <- function() {
  fs::path(
    tools::R_user_dir("geocodebr", which = "config"),
    "cache_dir"
  )
}

#' Define um diretório de cache para o geocodebr
#'
#' Define um diretório de cache para os dados do geocodebr. Essa configuração
#' é persistente entre sessões do R.
#'
#' @param path Uma string. O caminho para o diretório usado para armazenar os
#'   dados em cache. Um caminho relativo é convertido no caminho completo a
#'   partir da pasta de trabalho atual. Se `NULL`, o pacote usará um diretório
#'   versionado salvo dentro do diretório retornado por [tools::R_user_dir()].
#' @template verboso
#'
#' @return Retorna de forma invisível o caminho do diretório de cache.
#'
#' @examples
#' definir_pasta_cache(tempdir())
#'
#' # retoma pasta padrão do pacote
#' definir_pasta_cache( path = NULL)
#'
#' @export
definir_pasta_cache <- function(path, verboso = TRUE) {
  checkmate::assert_string(path, null.ok = TRUE)
  checkmate::assert_logical(verboso, null.ok = FALSE)

  if (is.null(path)) {
    cache_dir <- listar_pasta_cache_padrao()
  } else if (!nzchar(trimws(path))) {
    error_pasta_cache_vazia()
  } else {
    # caminho completo: um caminho relativo passaria a apontar para outra pasta
    # assim que a pasta de trabalho mudasse. path.expand(), e nao
    # fs::path_expand(), porque no Windows as duas dao pastas diferentes para "~"
    cache_dir <- fs::path_abs(path.expand(path))
  }

  if (isTRUE(verboso)) {
    cli::cli_inform(
      c("i" = "Definido como pasta de cache {.file {cache_dir}}."),
      class = "geocodebr_cache_dir"
    )
  }

  arquivo_config <- listar_arquivo_config()

  if (!fs::file_exists(arquivo_config)) {
    fs::dir_create(fs::path_dir(arquivo_config))
    fs::file_create(arquivo_config)
  }

  cache_dir <- as.character(cache_dir)

  writeLines(cache_dir, con = arquivo_config)

  return(invisible(cache_dir))
}


#' Obtém a pasta de cache usado no geocodebr
#'
#' Obtém o caminho da pasta utilizada para armazenar em cache os dados do
#' geocodebr. Útil para inspecionar a pasta configurada com [definir_pasta_cache()]
#' em uma sessão anterior do R. Retorna a pasta de cache padrão caso nenhuma
#' pasta personalizado tenha sido configurada anteriormente.
#'
#' @return O caminho da pasta de cache.
#'
#' @examples
#' listar_pasta_cache()
#'
#' @export
listar_pasta_cache <- function() {
  arquivo_config <- listar_arquivo_config()

  if (fs::file_exists(arquivo_config)) {
    cache_dir <- readLines(arquivo_config)
    cache_dir <- fs::path_norm(cache_dir)
  } else {
    cache_dir <- listar_pasta_cache_padrao()
  }

  cache_dir <- as.character(cache_dir)

  return(cache_dir)
}

#' Listar dados em cache
#'
#' Lista os dados salvos localmente na pasta de cache
#'
#' @param print_tree Um valor lógico. Indica se o conteúdo da pasta de cache
#'   deve ser exibido em um formato de árvore. O padrão é `FALSE`.
#'
#' @return O caminho para os arquivos em cache
#'
#' @examples
#' listar_dados_cache()
#'
#' listar_dados_cache(print_tree = TRUE)
#'
#' @export
listar_dados_cache <- function(print_tree = FALSE) {
  checkmate::assert_logical(print_tree, any.missing = FALSE, len = 1)

  cache_dir <- listar_pasta_cache()

  if (!fs::dir_exists(cache_dir)) {
    message_cache()
    return(NULL)
  }

  cached_data <- list.files(cache_dir, recursive = TRUE, full.names = TRUE)

  if (print_tree) {
    fs::dir_tree(cache_dir)
    return(invisible(cached_data))
  }

  return(cached_data)
}


#' Deletar pasta de cache do geocodebr
#'
#' Deleta os dados do CNEFE salvos na pasta de cache. Se a pasta de cache é a
#' padrão do pacote, ela é apagada inteira. Se foi escolhida com
#' [definir_pasta_cache()], são apagadas apenas as subpastas
#' `geocodebr_data_release_*`, criadas pelo pacote; a pasta e os outros arquivos
#' dentro dela são mantidos.
#'
#' @return Retorna de forma invisível o caminho do diretório de cache.
#'
#' @examplesIf identical(TRUE, FALSE)
#' deletar_pasta_cache()
#'
#' @export
deletar_pasta_cache <- function() {
  cache_dir <- listar_pasta_cache()

  # a pasta padrao pertence so ao geocodebr e pode ter dados de versoes antigas,
  # salvos com outro nome (ate a v0.2.1), entao e apagada inteira. Uma pasta
  # escolhida pelo usuario pode ter arquivos dele
  pasta_padrao <- fs::path_has_parent(cache_dir, listar_pasta_cache_padrao())

  if (pasta_padrao) {
    apagar <- cache_dir[dir.exists(cache_dir)]
  } else {
    apagar <- pastas_de_release(cache_dir)
  }

  unlink(apagar, recursive = TRUE, expand = FALSE)

  # unlink() nao da erro quando falha
  if (any(dir.exists(apagar))) {
    error_cache_nao_apagado(fs::path_abs(cache_dir))
  }

  if (length(apagar) > 0 && pasta_padrao) {
    message_removed_cache_dir(fs::path_abs(cache_dir))
  } else if (length(apagar) > 0) {
    message_removed_release_dirs(fs::path_abs(cache_dir))
  } else if (pasta_padrao) {
    message_cache()
  } else {
    message_no_release_dirs(fs::path_abs(cache_dir))
  }

  return(invisible(cache_dir))
}

message_removed_cache_dir <- function(cache_dir) {
  geocodebr_message(
    c(
      "v" = "Deletada a pasta de cache que se encontrava em {.path {cache_dir}}."
    )
  )
}

message_removed_release_dirs <- function(cache_dir) {
  geocodebr_message(
    c(
      "v" = "Apagados os dados do CNEFE que estavam em {.path {cache_dir}}.",
      "i" = "A pasta foi mantida, assim como qualquer outro arquivo dentro dela."
    )
  )
}

message_no_release_dirs <- function(cache_dir) {
  geocodebr_message(
    c(
      "i" = "Nenhuma subpasta de dados do geocodebr (geocodebr_data_release_*) foi encontrada em {.path {cache_dir}}. Nada foi apagado."
    )
  )
}

error_pasta_cache_vazia <- function() {
  geocodebr_error(
    c(
      "`path` n\u00e3o pode ser vazio.",
      "i" = "Use `NULL` para voltar \u00e0 pasta padr\u00e3o do pacote."
    ),
    call = rlang::caller_env()
  )
}

error_cache_nao_apagado <- function(cache_dir) {
  geocodebr_error(
    c(
      "N\u00e3o foi poss\u00edvel apagar todos os dados em {.path {cache_dir}}.",
      "i" = "Feche outras sess\u00f5es que usem o geocodebr e tente novamente."
    ),
    call = rlang::caller_env()
  )
}


# Subpastas de dados criadas pelo geocodebr dentro da pasta de cache, uma por
# release do CNEFE. Sao filhas diretas da pasta de cache, entao nao ha motivo
# para descer recursivamente
pastas_de_release <- function(cache_dir) {
  pastas <- list.dirs(cache_dir, recursive = FALSE)

  return(pastas[startsWith(basename(pastas), "geocodebr_data_release_")])
}


#' Caminho de um parquet do CNEFE dentro da pasta de cache
#'
#' Monta o caminho do arquivo `.parquet` de uma tabela de referência do CNEFE
#' dentro da pasta do release corrente. Centraliza a construção desse caminho.
#'
#' @param nome_tabela Uma string. O nome da tabela de referência, sem a extensão,
#'   e.g. `"municipio_logradouro_cep_localidade"`.
#' @param pasta_dados Uma string. A pasta onde os dados do CNEFE foram baixados,
#'   tal como devolvida por [download_cnefe()]. Com `cache = FALSE` essa pasta é
#'   um diretório temporário, e não a pasta de cache — por isso ela precisa ser
#'   informada, e não redescoberta aqui.
#'
#' @return Uma string com o caminho do arquivo. O arquivo não precisa existir.
#'
#' @keywords internal
caminho_parquet <- function(nome_tabela, pasta_dados = listar_pasta_cache()) {
  checkmate::assert_string(nome_tabela)
  checkmate::assert_string(pasta_dados)

  caminho <- fs::path(
    pasta_dados,
    glue::glue("geocodebr_data_release_{data_release}"),
    paste0(nome_tabela, ".parquet")
  )

  return(as.character(caminho))
}


#' Apaga do cache os dados de releases antigos
#'
#' Detecta se a pasta de cache contem dados de releases anteriores ao utilizado
#' pela versao atual do pacote. Se sim, apaga **apenas** as pastas desses
#' releases antigos, preservando a pasta do release corrente.
#'
#' @return Retorna de forma invisível o caminho do diretório de cache.
#'
#' @keywords internal
apaga_data_release_antigo <- function() {

  cache_dir <- listar_pasta_cache()

  local_release_path <- pastas_de_release(cache_dir)

  if (length(local_release_path) == 0) {
    return(invisible(cache_dir))
  }

  # a comparacao e feita pelo nome da pasta, e nao por uma versao numerica
  # extraida dele: assim uma pasta com nome inesperado e tratada como release
  # antigo, em vez de virar NA e derrubar a comparacao
  dir_release_corrente <- as.character(
    glue::glue("geocodebr_data_release_{data_release}")
  )

  releases_antigos <- local_release_path[
    basename(local_release_path) != dir_release_corrente
  ]

  if (length(releases_antigos) > 0) {
    unlink(releases_antigos, recursive = TRUE)
  }

  return(invisible(cache_dir))
}
