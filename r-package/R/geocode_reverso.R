#' Geocode reverso de coordenadas espaciais no Brasil
#'
#' @description
#' Geocode reverso de coordenadas geográficas para endereços. A função recebe um
#' `sf data frame` com pontos e retorna o endereço mais próximo dando uma
#' distância máxima de busca.
#'
#' @param pontos Uma tabela de dados com classe espacial `sf data frame` no
#'        sistema de coordenadas geográficas SIRGAS 2000, EPSG 4674. A tabela não
#'        pode ter colunas com nomes que a função cria no output ou usa
#'        internamente: `estado`, `municipio`, `logradouro`, `cep`,
#'        `localidade`, `distancia_metros`, `rn` ou `tempidgeocodebr`.
#'        Maiúsculas e minúsculas não fazem diferença. Uma coluna `geometry`
#'        só é aceita se for a coluna de geometria da tabela.
#' @param dist_max Integer. Distancia máxima aceitável (em metros) entre os
#'        pontos de input e o endereço Por padrão, a distância é de 1000 metros.
#' @template verboso
#' @template cache
#' @template n_cores
#'
#' @return Retorna o `sf data.frame` de input adicionado das colunas do endereço
#'         encontrado. O output inclui uma coluna "distancia_metros" que indica
#'         a distância entre o ponto de input e o endereço mais próximo
#'         encontrado. Pontos sem coordenadas (geometria vazia) e pontos sem
#'         nenhum endereço dentro de `dist_max` ficam fora do output, e a função
#'         mostra um aviso com o número de pontos em cada caso. Se nenhum ponto
#'         encontrar endereço, o output é uma tabela vazia, com as mesmas
#'         colunas.
#'
#' @examplesIf identical(tolower(Sys.getenv("NOT_CRAN")), "true")
#' library(geocodebr)
#'
#' # ler amostra de dados
#' pontos <- readRDS(
#'     system.file("extdata/pontos.rds", package = "geocodebr")
#'     )
#'
#' pontos <- pontos[1:3,]
#'
#' # geocode reverso
#' df_enderecos <- geocodebr::geocode_reverso(
#'   pontos = pontos,
#'   dist_max = 5000,
#'   verboso = TRUE
#'   )
#'
#'head(df_enderecos)
#'
#' @export
geocode_reverso <- function(
    pontos,
    dist_max = 1000,
    verboso = TRUE,
    cache = TRUE,
    n_cores = NULL
  ){

  # check input
  checkmate::assert_class(pontos, 'sf')
  checkmate::assert_number(dist_max, lower = 500, upper = 100000) # max 100 Km
  checkmate::assert_logical(verboso)
  checkmate::assert_logical(cache)

  # check if geometry type is POINT. Uma geometria ausente (NULL) tem tipo NA e
  # conta como ponto sem coordenadas
  if (any(sf::st_geometry_type(pontos) != 'POINT', na.rm = TRUE)) {
    cli::cli_abort(
      "Input precisa ser um sf data frame com geometria do tipo POINT."
    )
  }

  # o epsg eh NA quando o input nao tem CRS
  epsg <- sf::st_crs(pontos)$epsg
  if (!isTRUE(epsg == 4674)) {
    cli::cli_abort(
      "Dados de input precisam estar com sistema de coordenadas geogr\u00e1ficas SIRGAS 2000, EPSG 4674."
    )
  }

  # nomes reservados: colunas que a propria funcao cria no output ou usa como
  # chave interna, aqui ou no pacote Python (mesma lista nos dois). Sem esta
  # checagem, o output teria colunas repetidas (e.g. 'logradouro'). A comparacao
  # ignora maiusculas e minusculas porque o DuckDB trata 'CEP' e 'cep' como a
  # mesma coluna. 'geometry' so eh conflito quando eh uma coluna comum: a coluna
  # de geometria do output tem esse nome e a substituiria em silencio
  cols_reservadas <- c(
    'estado', 'municipio', 'logradouro', 'cep', 'localidade',
    'distancia_metros', 'rn', 'tempidgeocodebr'
  )
  cols_conflito <- names(pontos)[
    tolower(names(pontos)) %in% cols_reservadas |
      (names(pontos) == 'geometry' & names(pontos) != attr(pontos, 'sf_column'))
  ]

  if (length(cols_conflito) > 0) {
    cols_conflito <- cli::cli_vec(
      cols_conflito,
      list("vec-sep2" = " e ", "vec-last" = " e ")
    )
    cli::cli_abort(c(
      "O input tem colunas com nomes reservados.",
      "x" = "A fun\u00e7\u00e3o {.fn geocode_reverso} cria ou usa internamente colunas com estes nomes, e por isso eles n\u00e3o podem estar no input.",
      "i" = "Renomeie ou remova de {.arg pontos}: {.val {cols_conflito}}"
    ))
  }

  # longitude e latitude de cada ponto (uma coluna por ponto), lidas direto da
  # geometria. As funcoes do sf nao servem aqui:
  # - st_bbox() devolve o bbox guardado no objeto, que fica NA ou desatualizado
  #   depois de data.table::rbindlist()
  # - st_coordinates() troca as coordenadas entre os pontos quando so alguns deles
  #   tem altitude
  # - st_is_empty() nao pega um ponto com so uma das coordenadas
  coords <- vapply(
    sf::st_geometry(pontos),
    function(ponto) as.numeric(ponto)[1:2],
    numeric(2)
  )
  com_coords <- colSums(is.na(coords)) == 0

  if (!any(com_coords)) {
    cli::cli_abort("Nenhum ponto do input tem coordenadas v\u00e1lidas.")
  }

  # check if input falls within Brazil
  bbox <- c(
    xmin = min(coords[1, com_coords]),
    ymin = min(coords[2, com_coords]),
    xmax = max(coords[1, com_coords]),
    ymax = max(coords[2, com_coords])
  )

  bbox_brazil <- data.frame(
    xmin = -73.99044997,
    ymin = -33.75208127,
    xmax = -28.83594354,
    ymax = 5.27184108
  )

  error_msg <- 'Coordenadas de input localizadas fora do bounding box do Brasil.'
  if (
    bbox[[1]] < bbox_brazil$xmin |
    bbox[[3]] > bbox_brazil$xmax |
    bbox[[2]] < bbox_brazil$ymin |
    bbox[[4]] > bbox_brazil$ymax
  ) {
    cli::cli_abort(error_msg)
  }

  # download cnefe  -------------------------------------------------------

  # downloading cnefe
  cnefe_dir <- geocodebr::download_cnefe(
    tabela = 'municipio_logradouro_cep_localidade',
    verboso = verboso,
    cache = cache
  )

  # creating a temporary db and register the input table data
  conn <- create_geocodebr_db(
    n_cores = n_cores,
    load_spatial = TRUE
  )

  # rede de seguranca: garante que a conexao seja fechada mesmo se a funcao
  # falhar no meio do caminho. O dbDisconnect() explicito mais abaixo continua
  # sendo o fechamento normal, e o teste dbIsValid() evita o aviso
  # "Connection already closed" quando a funcao termina sem erro
  on.exit(if (DBI::dbIsValid(conn)) duckdb::dbDisconnect(conn), add = TRUE)

  # registra pontos de input -------------------------------------------------------

  # as colunas do usuario passam pelo DuckDB com nomes neutros (v1, v2, ...) e
  # recuperam o nome original no final. Assim, nomes com espaco, palavras
  # reservadas de SQL ou pares como 'id' e 'ID' nao quebram a consulta
  input_df <- as.data.frame(sf::st_drop_geometry(pontos))
  nomes_input <- names(input_df)
  names(input_df) <- sprintf("v%d", seq_along(input_df))
  input_df$tempidgeocodebr <- seq_len(nrow(input_df))
  duckdb::duckdb_register(conn, "pontos_input", input_df)

  coords_df <- data.frame(
    tempidgeocodebr = which(com_coords),
    lon = coords[1, com_coords],
    lat = coords[2, com_coords]
  )
  duckdb::duckdb_register(conn, "pontos_coords", coords_df)

  # busca do endereco mais proximo  -------------------------------------------------------
  # Mesma busca do pacote Python (reverse.py): qualquer mudanca aqui precisa ser
  # replicada la

  # A distancia eh medida na superficie da Terra (elipsoide GRS80, o do SIRGAS
  # 2000), e nao num mapa plano. Uma projecao UTM so eh precisa perto do seu
  # meridiano central: com a zona 23S no pais inteiro, as distancias saiam ate
  # 13% maiores no oeste do Acre, e o raio de busca ficava menor que dist_max.
  #
  # metros_por_grau: quantos metros vale 1 grau de longitude e 1 grau de latitude
  # na latitude de cada ponto. A distancia entre dois pontos usa a media dos dois.
  # Nao trocar por ST_Distance_Spheroid(): ela acha os mesmos enderecos (com SET
  # geometry_always_xy = true), mas deixa a busca ate 5 vezes mais lenta
  metros_por_grau <- "
    radians(6378137.0) * cos(radians(lat)) /
      sqrt(1 - 0.0066943800229 * pow(sin(radians(lat)), 2)) AS m_lon,
    radians(6335439.3270839) /
      pow(1 - 0.0066943800229 * pow(sin(radians(lat)), 2), 1.5) AS m_lat"

  # raio de busca em graus, com folga: nenhum grau de latitude vale menos que
  # 110500 m, e o de longitude encolhe com o cosseno da latitude. Serve para
  # achar os candidatos e para recortar o CNEFE a um retangulo em volta de todos
  # os pontos. O filtro exato, em metros, vem depois.
  # Os numeros entram na consulta via sprintf() porque glue() segue
  # options(OutDec) e escreveria '0,5' quando o separador decimal eh a virgula
  lat_max <- max(abs(bbox[c("ymin", "ymax")])) + dist_max / 110500
  raio_graus <- dist_max / (110500 * cos(lat_max * pi / 180))
  limites <- sprintf(
    "lon BETWEEN %.10f AND %.10f AND lat BETWEEN %.10f AND %.10f",
    bbox[["xmin"]] - raio_graus,
    bbox[["xmax"]] + raio_graus,
    bbox[["ymin"]] - raio_graus,
    bbox[["ymax"]] + raio_graus
  )
  raio_graus <- sprintf("%.10f", raio_graus)
  raio_metros <- sprintf("%.10f", dist_max)

  # build path to local file
  path_to_parquet <- caminho_parquet(
    "municipio_logradouro_cep_localidade",
    cnefe_dir
  )

  # aspas via DBI: o caminho pode ter apostrofo
  path_to_parquet <- DBI::dbQuoteString(conn, path_to_parquet)

  DBI::dbExecute(conn, glue::glue(
    "CREATE OR REPLACE TEMP TABLE cnefe_tb AS
     SELECT *, ST_Point(lon, lat) AS geom, {metros_por_grau}
     FROM (
       SELECT estado, municipio, logradouro, cep, localidade,
              lon::DOUBLE AS lon, lat::DOUBLE AS lat
       FROM read_parquet({path_to_parquet})
       WHERE {limites}
     );"
  ))

  DBI::dbExecute(conn, glue::glue(
    "CREATE OR REPLACE TEMP TABLE pontos_tb AS
     SELECT *, ST_Point(lon, lat) AS geom, {metros_por_grau}
     FROM pontos_coords;"
  ))

  # MIN() sobre o par (distancia, linha do CNEFE) devolve o endereco mais proximo
  # e, em caso de empate, sempre o que vem primeiro no CNEFE. Eh varias vezes mais
  # rapido que ROW_NUMBER() quando ha muitos enderecos por ponto
  output <- DBI::dbGetQuery(conn, glue::glue(
    "WITH candidatos AS (
       SELECT p.tempidgeocodebr,
              c.rowid AS linha,
              (p.lon - c.lon) * (p.m_lon + c.m_lon) / 2 AS dx,
              (p.lat - c.lat) * (p.m_lat + c.m_lat) / 2 AS dy,
              sqrt(dx * dx + dy * dy) AS distancia
       FROM pontos_tb AS p
       JOIN cnefe_tb AS c
         ON ST_DWithin(p.geom, c.geom, {raio_graus})
     ),
     mais_proximo AS (
       SELECT tempidgeocodebr,
              MIN({{'distancia': distancia, 'linha': linha}}) AS m
       FROM candidatos
       WHERE distancia <= {raio_metros}
       GROUP BY tempidgeocodebr
     )
     SELECT i.*, c.estado, c.municipio, c.logradouro, c.cep, c.localidade,
            mp.m.distancia AS distancia_metros
     FROM mais_proximo AS mp
     JOIN cnefe_tb AS c ON c.rowid = mp.m.linha
     JOIN pontos_input AS i ON i.tempidgeocodebr = mp.tempidgeocodebr
     ORDER BY i.tempidgeocodebr;"
  ))

  duckdb::dbDisconnect(conn)

  # avisa quantos pontos ficaram fora do output, e por que
  n_sem_coords <- sum(!com_coords)
  if (n_sem_coords > 0) {
    cli::cli_warn(
      "{n_sem_coords} ponto{?s} {?ficou/ficaram} fora do output: sem coordenadas."
    )
  }

  n_sem_endereco <- sum(com_coords) - nrow(output)
  if (n_sem_endereco > 0) {
    raio <- sprintf("%.10g", dist_max)
    cli::cli_warn(
      "{n_sem_endereco} ponto{?s} {?ficou/ficaram} fora do output: nenhum
      endere\u00e7o num raio de {raio} metros. Para ampliar a busca, aumente
      {.arg dist_max}."
    )
  }

  # output  -------------------------------------------------------

  # a geometria do output eh o proprio ponto de input
  geometria <- sf::st_geometry(pontos)[output$tempidgeocodebr]
  output$tempidgeocodebr <- NULL
  names(output)[seq_along(nomes_input)] <- nomes_input

  output <- sf::st_sf(dplyr::as_tibble(output), geometry = geometria)

  return(output)
}
