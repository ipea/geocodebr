# Issue #127 — verdade PBH: prepara o cadastro de endereços da PBH e o cruzamento espacial de ruas CNEFE → PBH
# (plano quality_reports/plans/2026-11-29_pbh-verdade-regras-G.md).
# Entrada: data_bh/enderecos_bh.csv (cadastro técnico municipal, EPSG 31983).
# Saídas (OUT2):
#   pbh_pontos.parquet    todos os registros com ponto, rua PBH (ID_LOGRADOURO), número, flags, x/y UTM, lat/lon 4674
#   pbh_cx_cnefe.parquet  cada ponto da tabela numerada do CNEFE em BH + rua PBH do registro mais próximo a <= 30 m
# saidas/pbh_prep.txt: contagens.
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
f <- file.path(REPO, "data_bh/enderecos_bh.csv")
d <- data.table::fread(f, colClasses = "character", encoding = "UTF-8")
names(d) <- sub("^\ufeff", "", names(d))
xy <- data.table::tstrsplit(sub("^POINT \\((.*)\\)$", "\\1", d$GEOMETRIA), " ")
d[, `:=`(x = as.numeric(xy[[1]]), y = as.numeric(xy[[2]]))]
stopifnot(!anyNA(d$x), !anyNA(d$y))
d[, cep8 := sprintf("%08d", as.integer(round(as.numeric(ifelse(CEP == "", NA, CEP)))))]
d[cep8 == "      NA", cep8 := NA_character_]
d[, numero := suppressWarnings(as.integer(NUMERO_IMOVEL))]
d[, valido := SITUACAO_PBH != "Número Inválido" & EXISTENCIA_NUM_LOCAL != "Não"]   # conjunto-verdade principal
d[, confirmado := valido & EXISTENCIA_NUM_LOCAL != "a confimar"]                     # sensibilidade
s <- sf::st_as_sf(d[, .(x, y)], coords = c("x", "y"), crs = 31983)
ll <- sf::st_coordinates(sf::st_transform(s, 4674))
d[, `:=`(lon = ll[, 1], lat = ll[, 2])]
p <- unique(d[!is.na(numero), .(pbh_rua = as.integer(ID_LOGRADOURO), tipo = DESC_TIPO_LOGRADOURO, nome = NOME_LOGRADOURO,
                                numero, letra = LETRA_IMOVEL, bairro_pop = NOME_BAIRRO_POPULAR, bairro_ofi = NOME_BAIRRO_OFICIAL,
                                cep8, valido, confirmado, x = round(x, 1), y = round(y, 1), lon, lat)])
arrow::write_parquet(p, file.path(OUT2, "pbh_pontos.parquet"))

# cruzamento CNEFE → PBH: rua PBH do registro mais próximo (qualquer flag) a <= 30 m de cada ponto do CNEFE
con <- con_interp(threads = 16L, file = ":memory:")
cn <- DBI::dbGetQuery(con, sprintf("SELECT logradouro, numero, cep, localidade, lon, lat FROM read_parquet('%s')
                                     WHERE estado = 'MG' AND municipio = 'BELO HORIZONTE'", PQ_NUM))
cxy <- sf::st_coordinates(sf::st_transform(sf::st_as_sf(cn, coords = c("lon", "lat"), crs = 4674), 31983))
cn$x <- cxy[, 1]; cn$y <- cxy[, 2]; cn$cid <- seq_len(nrow(cn))
duckdb::duckdb_register(con, "cn", cn); duckdb::duckdb_register(con, "p", as.data.frame(p))
cx <- DBI::dbGetQuery(con, "
  WITH pc AS (SELECT pbh_rua, x, y, floor(x / 30)::BIGINT gx, floor(y / 30)::BIGINT gy FROM p),
       off AS (SELECT a dx, b dy FROM range(-1, 2) t1(a), range(-1, 2) t2(b)),
       cc AS (SELECT cid, x, y, floor(x / 30)::BIGINT + dx gx, floor(y / 30)::BIGINT + dy gy FROM cn, off),
       viz AS (SELECT cc.cid, pc.pbh_rua, sqrt(pow(cc.x - pc.x, 2) + pow(cc.y - pc.y, 2)) d
               FROM cc JOIN pc ON pc.gx = cc.gx AND pc.gy = cc.gy)
  SELECT cid, pbh_rua, d AS d_pbh FROM viz WHERE d <= 30 QUALIFY row_number() OVER (PARTITION BY cid ORDER BY d, pbh_rua) = 1")
cn <- merge(cn, cx, by = "cid", all.x = TRUE)
arrow::write_parquet(cn, file.path(OUT2, "pbh_cx_cnefe.parquet"))

sink(file.path(SAI, "pbh_prep.txt"))
cat("PBH: linhas", nrow(d), "| com número", sum(!is.na(d$numero)), "| registros únicos (rua, número, letra, ponto)", nrow(p), "\n")
cat("válidos (sem 'Número Inválido' e sem EXISTENCIA = 'Não'):", sum(p$valido), "| confirmados (sem 'a confimar'):", sum(p$confirmado), "\n")
cat("ruas PBH:", length(unique(p$pbh_rua)), "| CEP ausente:", sum(is.na(p$cep8)), "\n")
cat("bbox lon/lat:", round(range(p$lon), 4), "/", round(range(p$lat), 4), "\n")
cat("CNEFE BH (tabela numerada):", nrow(cn), "pontos | com rua PBH a <= 30 m:", sum(!is.na(cn$pbh_rua)),
    sprintf("(%.1f%%)", 100 * mean(!is.na(cn$pbh_rua))), "| distância mediana:", round(median(cn$d_pbh, na.rm = TRUE), 1), "m\n")
sink()
cat(readLines(file.path(SAI, "pbh_prep.txt")), sep = "\n")
