# get_reference_table ---------------------------------------------------------

# todos os match_types que get_key_cols() conhece
match_types_conhecidos <- c(
  "dn01", "dn02", "dn03", "dn04",
  "da01", "da02", "da03", "da04",
  "pn01", "pn02", "pn03", "pn04",
  "pa01", "pa02", "pa03", "pa04",
  "dl01", "dl02", "dl03", "dl04",
  "pl01", "pl02", "pl03", "pl04",
  "dc01", "dc02", "db01", "dm01"
)

test_that("get_reference_table cobre todos os match_types", {
  lookup <- geocodebr:::reference_table_by_match_type

  expect_setequal(names(lookup), match_types_conhecidos)
  expect_false(any(duplicated(names(lookup))))

  # nenhuma etapa do laco pode ficar sem tabela de referencia
  expect_true(all(geocodebr:::all_possible_match_types %in% names(lookup)))

  # todo match_type conhecido devolve uma unica string, sem nome
  for (mt in match_types_conhecidos) {
    tb <- geocodebr:::get_reference_table(mt)
    expect_type(tb, "character")
    expect_length(tb, 1)
    expect_null(names(tb))
  }

  # match_type desconhecido falha de forma explicita
  expect_error(geocodebr:::get_reference_table("zz99"))
})

test_that("get_reference_table mantem o mapeamento historico", {
  # mapeamento congelado: mexer aqui muda quais dados do CNEFE cada etapa do
  # matching le, e portanto as coordenadas devolvidas ao usuario
  esperado <- c(
    dn01 = "municipio_logradouro_numero_cep_localidade",
    dn02 = "municipio_logradouro_numero_cep_localidade",
    dn03 = "municipio_logradouro_numero_cep_localidade",
    dn04 = "municipio_logradouro_numero_localidade",
    da01 = "municipio_logradouro_numero_cep_localidade",
    da02 = "municipio_logradouro_numero_cep_localidade",
    da03 = "municipio_logradouro_numero_localidade",
    da04 = "municipio_logradouro_numero_localidade",
    pn01 = "municipio_logradouro_numero_cep_localidade",
    pn02 = "municipio_logradouro_numero_cep_localidade",
    pn03 = "municipio_logradouro_numero_cep_localidade",
    pn04 = "municipio_logradouro_numero",
    pa01 = "municipio_logradouro_numero_cep_localidade",
    pa02 = "municipio_logradouro_numero_cep_localidade",
    pa03 = "municipio_logradouro_numero_localidade",
    pa04 = "municipio_logradouro_numero",
    dl01 = "municipio_logradouro_cep_localidade",
    dl02 = "municipio_logradouro_cep_localidade",
    dl03 = "municipio_logradouro_cep_localidade",
    dl04 = "municipio_logradouro_localidade",
    pl01 = "municipio_logradouro_cep_localidade",
    pl02 = "municipio_logradouro_cep_localidade",
    pl03 = "municipio_logradouro_cep_localidade",
    pl04 = "municipio_logradouro",
    dc01 = "municipio_cep_localidade",
    dc02 = "municipio_cep",
    db01 = "municipio_localidade",
    dm01 = "municipio"
  )

  obtido <- vapply(
    names(esperado),
    geocodebr:::get_reference_table,
    character(1)
  )

  expect_identical(obtido, esperado)
})

test_that("as etapas ativas so leem tabelas que o pacote baixa", {
  # as 8 tabelas listadas em `all_files`, dentro de download_cnefe()
  tabelas_distribuidas <- c(
    "municipio",
    "municipio_cep",
    "municipio_cep_localidade",
    "municipio_localidade",
    "municipio_logradouro_cep_localidade",
    "municipio_logradouro_localidade",
    "municipio_logradouro_numero_cep_localidade",
    "municipio_logradouro_numero_localidade"
  )

  usadas <- unique(vapply(
    geocodebr:::all_possible_match_types,
    geocodebr:::get_reference_table,
    character(1)
  ))

  # pn04, pa04 e pl04 apontam para tabelas que nao sao distribuidas, e por isso
  # estao fora de all_possible_match_types. Reativar uma delas exige acrescentar
  # a tabela correspondente ao download
  expect_true(all(usadas %in% tabelas_distribuidas))
})

# tabelas_necessarias ----------------------------------------------------------

test_that("tabelas_necessarias() sem campos faltando cobre as 8 tabelas distribuidas", {
  tabelas_distribuidas <- c(
    "municipio",
    "municipio_cep",
    "municipio_cep_localidade",
    "municipio_localidade",
    "municipio_logradouro_cep_localidade",
    "municipio_logradouro_localidade",
    "municipio_logradouro_numero_cep_localidade",
    "municipio_logradouro_numero_localidade"
  )

  expect_setequal(
    geocodebr:::tabelas_necessarias(character(0)),
    tabelas_distribuidas
  )
})

test_that("tabelas_necessarias() concorda com o guarda do laco de matching em geocode.R", {
  # replica, aqui no teste, exatamente o criterio do guarda em geocode.R:
  # `!any(key_cols %in% campos_nao_declarados)` -- o outro termo do guarda,
  # `all(key_cols %in% names(input_padrao))`, e sempre TRUE nesse ponto do
  # fluxo (campos nao declarados viram coluna-fantasma antes do laco rodar)
  simula_laco <- function(campos_nao_declarados) {
    tabelas <- character(0)
    for (mt in geocodebr:::all_possible_match_types) {
      key_cols <- geocodebr:::get_key_cols(mt)
      if (!any(key_cols %in% campos_nao_declarados)) {
        tabelas <- c(tabelas, geocodebr:::get_reference_table(mt))
      }
    }
    unique(unname(tabelas))
  }

  cenarios <- list(
    character(0),
    c("logradouro", "numero"),
    "cep",
    "localidade",
    "numero"
  )

  for (cn in cenarios) {
    expect_setequal(geocodebr:::tabelas_necessarias(cn), simula_laco(cn))
  }
})

test_that("tabelas_necessarias() nao falha em cenario degenerado (todo match_type excluido)", {
  # todo match_type tem 'estado' em key_cols (inclusive dm01, o mais
  # permissivo) -- se por algum motivo 'estado' aparecer em
  # campos_nao_declarados, o resultado correto e character(0), nunca erro
  expect_identical(geocodebr:::tabelas_necessarias("estado"), character(0))
})

test_that("tabelas_necessarias() cobre as tabelas que register_unique_logradouros_table() usaria", {
  # Por design, nao por coincidencia: register_unique_logradouros_table()
  # (R/register_cnefe_tables.R) usa, pros match_types probabilisticos
  # (pn0X/pa0X/pl0X), uma tabela SEM a coluna 'numero' -- a distancia de
  # Jaro so deve comparar o texto do logradouro, nunca o numero do imovel.
  # Essa tabela e sempre a do match_type "irmao" sem numero (dl0X), cujo
  # key_cols e subconjunto do key_cols do probabilistico correspondente --
  # entao, sempre que um pn0X/pa0X/pl0X sobrevive ao filtro de
  # tabelas_necessarias(), a tabela que ele precisa ja esta no conjunto
  # devolvido. Este teste protege essa propriedade de design.
  tabela_do_match_probabilistico <- function(match_type) {
    if (match_type %in% c("pn03", "pa03", "pl03")) {
      "municipio_logradouro_localidade"
    } else {
      "municipio_logradouro_cep_localidade"
    }
  }

  probabilisticos <- Filter(
    function(mt) startsWith(mt, "p"),
    geocodebr:::all_possible_match_types
  )

  cenarios <- list(
    character(0),
    c("logradouro", "numero"),
    "cep",
    "localidade",
    "numero"
  )

  for (cn in cenarios) {
    tabelas <- geocodebr:::tabelas_necessarias(cn)

    ativos <- Filter(
      function(mt) !any(geocodebr:::get_key_cols(mt) %in% cn),
      probabilisticos
    )

    esperadas <- unique(vapply(ativos, tabela_do_match_probabilistico, character(1)))

    expect_true(all(esperadas %in% tabelas))
  }
})

test_that("ordem das etapas com numero (issue #127)", {
  ordem <- geocodebr:::all_possible_match_types
  numeradas <- ordem[grepl("^(dn|da|pn|pa)0[1-4]$", ordem)]

  # ordem adotada: numero exato com chave CEP e/ou bairro antes de interpolar
  expect_identical(
    numeradas,
    c("dn01", "dn02", "dn03", "da01", "pn01", "pn02", "pn03",
      "pa01", "da02", "pa02", "da03", "pa03", "dn04", "da04")
  )
  # as etapas sem numero vem depois do bloco numerado
  expect_identical(ordem[seq_along(numeradas)], numeradas)

  pos <- function(mt) match(mt, ordem)
  for (k in c("01", "02", "03", "04")) {
    expect_lt(pos(paste0("dn", k)), pos(paste0("da", k)))
  }
  for (k in c("01", "02", "03")) {
    expect_lt(pos(paste0("pn", k)), pos(paste0("pa", k)))
  }
  # memoizacao do Jaro: pn01 preenche similaridade_logradouro antes de pn02/pn03
  expect_lt(pos("pn01"), pos("pn02"))
  expect_lt(pos("pn01"), pos("pn03"))

  interpolacao_com_chave <- c("da01", "da02", "da03", "pa01", "pa02", "pa03")
  # numero exato com CEP ou bairro antes de qualquer interpolacao
  expect_lt(max(pos(c("dn02", "dn03"))), min(pos(interpolacao_com_chave)))
  # o mesmo por similaridade, antes de toda interpolacao exceto da01
  expect_lt(max(pos(c("pn02", "pn03"))), min(pos(setdiff(interpolacao_com_chave, "da01"))))
  # dn04 (so municipio) depois de toda interpolacao com chave CEP/bairro
  expect_gt(pos("dn04"), max(pos(interpolacao_com_chave)))
})
