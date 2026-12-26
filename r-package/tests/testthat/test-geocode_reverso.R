# skip tests because they take too much time
skip_if(Sys.getenv("TEST_ONE") != "")
testthat::skip_on_cran()
testthat::skip_if_not_installed("arrow")


# amostra de pontos espaciais
points <- readRDS(
  system.file("extdata/pontos.rds", package = "geocodebr")
)

points <- points[1:10,]


tester <- function(pontos = points,
                   dist_max = 1000,
                   verboso = FALSE,
                   cache = TRUE,
                   n_cores = 1) {
  geocode_reverso(
    pontos = pontos,
    dist_max = dist_max,
    verboso = verboso,
    cache = cache,
    n_cores = n_cores
  )
}

test_that("expected output", {

  # radio de busca de 1 Km
  testthat::expect_warning(std_output <- tester(), "^6 pontos ficaram fora")
  testthat::expect_true(nrow(std_output) == 4)

  # radio de busca de 5 Km
  testthat::expect_warning(
    std_output_5K <- tester(dist_max = 5000),
    "^1 ponto ficou fora"
  )
  testthat::expect_true(nrow(std_output_5K) == 9)

  # output in sf format
  testthat::expect_true(is(std_output , 'sf'))
})





# pontos em que a busca antiga (por municipio + buffer) errava:
# 1) BA, logo ao sul do limite de Gaviao: endereco mais proximo a 408 m, em Gaviao
# 2) CE, perto do limite de Chaval: unico endereco no raio a 715 m, em Chaval
# 3) MG: unico endereco no raio a 995,0 m
dificeis <- sf::st_as_sf(
  data.frame(
    id = 1:3,
    lon = c(-39.76564184, -41.253238364, -42.578866),
    lat = c(-11.59347856, -3.184648907, -21.119082)
  ),
  coords = c("lon", "lat"),
  crs = 4674
)

test_that("endereco mais proximo perto de limite municipal e do limite do raio", {

  # todos os pontos encontram endereco: nenhum aviso
  testthat::expect_no_warning(output <- tester(pontos = dificeis))
  testthat::expect_equal(output$id, 1:3)
  testthat::expect_equal(output$municipio, c("GAVIAO", "CHAVAL", "MIRAI"))
  testthat::expect_equal(
    output$distancia_metros,
    c(407.5544, 715.3430, 994.9707),
    tolerance = 1e-6
  )

  # o resultado de um ponto nao depende dos outros pontos do input
  for (i in 1:3) {
    testthat::expect_equal(
      sf::st_drop_geometry(tester(pontos = dificeis[i, ])),
      sf::st_drop_geometry(output[i, ])
    )
  }
})


test_that("input chega intacto ao output", {

  p <- dificeis[c(3, 1, 1), ]
  p[["nome com espaco"]] <- 1:3
  p$order <- c("a", NA, "S\u00e3o")
  p$ID <- 4:6
  p$fator <- factor(c("b", "a", "b"))
  p$z <- as.Date("2026-01-01") + 0:2

  output <- tester(pontos = p)
  cols_input <- c("id", "nome com espaco", "order", "ID", "fator", "z")
  testthat::expect_equal(
    names(output),
    c(cols_input, "estado", "municipio", "logradouro", "cep", "localidade",
      "distancia_metros", "geometry")
  )
  testthat::expect_equal(
    as.data.frame(output)[, cols_input],
    as.data.frame(p)[, cols_input],
    ignore_attr = "row.names"
  )
  testthat::expect_identical(
    sf::st_coordinates(output),
    sf::st_coordinates(p)
  )

  # coluna de geometria com outro nome, como em arquivos GeoPackage
  p <- dificeis
  sf::st_geometry(p) <- "geom"
  testthat::expect_equal(tester(pontos = p), tester(pontos = dificeis))
})


# issue #133
test_that("pontos sem coordenadas saem do output com aviso", {

  sem_coords <- "^1 ponto ficou fora do output: sem coordenadas"
  esperado <- tester(pontos = dificeis)

  # junta tabelas com data.table::rbindlist(), que guarda no resultado o bbox da
  # primeira tabela
  empilha <- function(...) {
    sf::st_as_sf(as.data.frame(data.table::rbindlist(list(...), fill = TRUE)))
  }

  # ponto vazio no meio dos outros
  p <- dificeis
  p$geometry[2] <- sf::st_point()
  testthat::expect_warning(output <- tester(pontos = p), sem_coords)
  testthat::expect_equal(output$id, c(1, 3))

  # bbox NA: a primeira tabela so tem um ponto vazio
  vazio <- sf::st_sf(id = 4L, geometry = sf::st_sfc(sf::st_point(), crs = 4674))
  testthat::expect_warning(
    output <- tester(pontos = empilha(vazio, dificeis)),
    sem_coords
  )
  testthat::expect_equal(output, esperado)

  # bbox desatualizado: o da primeira tabela nao inclui os outros pontos
  testthat::expect_no_warning(
    output <- tester(pontos = empilha(dificeis[1, ], dificeis[2:3, ]))
  )
  testthat::expect_equal(output, esperado)

  # geometria ausente
  p <- empilha(dificeis[1, ], data.frame(id = 4L), dificeis[2:3, ])
  testthat::expect_warning(output <- tester(pontos = p), sem_coords)
  testthat::expect_equal(output, esperado)

  # ponto com so uma das coordenadas, que sf::st_is_empty() nao pega
  p <- dificeis
  p$geometry[[3]][2] <- NA_real_
  testthat::expect_false(any(sf::st_is_empty(p)))
  testthat::expect_warning(output <- tester(pontos = p), sem_coords)
  testthat::expect_equal(output$id, 1:2)

  # nenhum ponto com coordenadas
  erro <- "Nenhum ponto do input tem coordenadas"
  testthat::expect_error(tester(pontos = p[3, ]), erro)
  testthat::expect_error(tester(pontos = vazio), erro)
  testthat::expect_error(tester(pontos = dificeis[0, ]), erro)
})


test_that("pontos com e sem altitude na mesma tabela", {
  p <- rbind(
    sf::st_sf(
      id = 0L,
      geometry = sf::st_sfc(sf::st_point(c(-46.579009, -23.554753, 7)), crs = 4674)
    ),
    dificeis
  )
  testthat::expect_no_warning(output <- tester(pontos = p))
  testthat::expect_equal(
    output$municipio,
    c("SAO PAULO", "GAVIAO", "CHAVAL", "MIRAI")
  )
})


test_that("separador decimal com virgula", {
  original <- options(OutDec = ",")
  on.exit(options(original))
  testthat::expect_equal(
    tester(pontos = dificeis, dist_max = 1000.5)$municipio,
    c("GAVIAO", "CHAVAL", "MIRAI")
  )
})


# As distancias esperadas foram calculadas a parte, com a geodesica do GRS80
# (pyproj). Em Rio Branco, a zona UTM 23S aumentava a distancia em 8% e o ponto
# sumia do output
test_that("distancia medida na superficie da Terra, longe do meridiano -45", {
  rio_branco <- sf::st_as_sf(
    data.frame(id = 1, lon = -67.69935991, lat = -10.085550363),
    coords = c("lon", "lat"),
    crs = 4674
  )
  output <- tester(pontos = rio_branco, dist_max = 1000)
  testthat::expect_equal(output$municipio, "RIO BRANCO")
  testthat::expect_equal(output$distancia_metros, 980.3156, tolerance = 1e-6)
  testthat::expect_warning(
    output <- tester(pontos = rio_branco, dist_max = 980),
    "raio de 980 metros"
  )
  testthat::expect_equal(nrow(output), 0)
})


test_that("nenhum endereco no raio de busca", {
  mar <- sf::st_as_sf(
    data.frame(id = 1, lon = -30, lat = -20),
    coords = c("lon", "lat"),
    crs = 4674
  )
  mar <- rbind(mar, mar)
  mar$fator <- factor(c("a", "b"))
  testthat::expect_warning(
    output <- tester(pontos = mar),
    "^2 pontos ficaram fora do output: nenhum"
  )

  # tabela vazia, com as mesmas colunas e tipos de um resultado normal
  p <- dificeis[1:2, ]
  p$fator <- mar$fator
  testthat::expect_equal(output, tester(pontos = p)[0, ], ignore_attr = "bbox")
})


test_that("input com colunas de nomes reservados", {

  # antes da guarda, o endereco encontrado era descartado em silencio e o output
  # ficava com o valor do usuario ('logradouro' etc), ou a funcao duplicava ou
  # perdia pontos ('rn'). O DuckDB ignora maiusculas, dai o teste com 'Cep'
  reservadas <- c(
    'estado', 'municipio', 'logradouro', 'cep', 'localidade',
    'distancia_metros', 'rn', 'tempidgeocodebr',
    'Cep', 'LOGRADOURO', 'RN'
  )

  for (coluna in reservadas) {
    p <- points
    p[[coluna]] <- "a"
    # nome entre aspas, como aparece na lista de colunas em conflito
    testthat::expect_error(
      tester(pontos = p),
      regexp = paste0('"', coluna, '"'),
      fixed = TRUE,
      info = coluna
    )
  }

  # a mensagem lista todas as colunas em conflito, e so elas
  p <- points
  p$rn <- 1
  p$Cep <- "a"
  p$cep_original <- "a"
  erro <- testthat::expect_error(tester(pontos = p), regexp = "nomes reservados")
  testthat::expect_match(conditionMessage(erro), '"rn" e "Cep"', fixed = TRUE)
  testthat::expect_no_match(conditionMessage(erro), 'cep_original')

  # coluna comum chamada 'geometry', quando a de geometria tem outro nome
  p <- points
  sf::st_geometry(p) <- "geom"
  p$geometry <- "a"
  testthat::expect_error(tester(pontos = p), regexp = '"geometry"', fixed = TRUE)

  # nomes apenas parecidos seguem aceitos e chegam intactos ao output. O mesmo
  # vale para 'h3_09', criada por geocode(h3_res = 9): esta funcao nao cria
  # colunas H3, entao nao ha conflito
  p <- points
  p$cep_original <- "a"
  p$logradouro_input <- "b"
  p$h3_09 <- "c"
  testthat::expect_warning(output <- tester(pontos = p), "^6 pontos")
  testthat::expect_true(all(output$cep_original == "a"))
  testthat::expect_true(all(output$logradouro_input == "b"))
  testthat::expect_true(all(output$h3_09 == "c"))
  testthat::expect_warning(padrao <- tester(), "^6 pontos")
  testthat::expect_equal(output$logradouro, padrao$logradouro)
})


test_that("errors with incorrect input", {

  # input nao eh sf
  testthat::expect_error(tester(unclass(points)))

  # input tem geometry diferente de POINT
  testthat::expect_error( tester(pontos = sf::st_cast(points, "LINESTRING")) )

  # input na projecao espacial errada
  testthat::expect_error(tester(sf::st_transform(points, 4326)))

  # input sem CRS
  testthat::expect_error(tester(sf::st_set_crs(points, NA)), "EPSG 4674")

  # input fora do bbox do Brazil
  p <- sf::st_sfc(sf::st_point(c(53.12682, 25.61657)))
  p <- sf::st_sf(p)
  sf::st_crs(p) <- 4674
  testthat::expect_error(tester(p))



  testthat::expect_error(tester(dist_max = 'A'))
  testthat::expect_error(tester(dist_max = NA))
  testthat::expect_error(tester(dist_max = TRUE))

  testthat::expect_error(tester(n_cores = "a"))
  testthat::expect_error(tester(n_cores = 0))
  testthat::expect_error(tester(n_cores = Inf))

  testthat::expect_error(tester(verboso = 1))
  testthat::expect_error(tester(verboso = NA))
  testthat::expect_error(tester(verboso = c(TRUE, TRUE)))

  testthat::expect_error(tester(cache = 1))
  testthat::expect_error(tester(cache = NA))
  testthat::expect_error(tester(cache = c(TRUE, TRUE)))
})

