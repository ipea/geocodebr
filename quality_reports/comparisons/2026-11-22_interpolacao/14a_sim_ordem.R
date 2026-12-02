# Issue #127 — verdade simulada H1 + H3 para a ordem dos match types (plano 2026-11-28_verdade-ordem-match-types.md).
# População pareada: registro X do CNEFE cujo (logradouro, número) existe exatamente uma outra vez no município (H),
#   classe 2 = mesmo CEP, outro bairro; classe 3 = mesmo bairro, outro CEP. X sai do cache de rascunho só na sua
#   própria chave; o input é a chave de X. Verdade H3 = X; verdade H1 = H (a mesma saída, pontuada duas vezes).
# Saídas: OUT2/o14_input_exato.parquet, OUT2/o14_input_typo.parquet, OUT2/o14_verdade.parquet,
#         OUT2/cache_o14/geocodebr_data_release_v0.5.0/ (cache de rascunho), saidas/o14_construcao.txt
source("L:/Proj_acess_oport/git_rafa/geocodebr/quality_reports/comparisons/2026-11-22_interpolacao/00_config.R")
N_CLASSE <- 10000L; N_CONTROLE <- 200L
con <- con_interp(threads = 16L, file = file.path(OUT2, "o14.duckdb"))
x <- function(...) invisible(DBI::dbExecute(con, sprintf(...)))
q <- function(...) DBI::dbGetQuery(con, sprintf(...))
P1 <- file.path(CACHE, "municipio_logradouro_numero_cep_localidade.parquet")
P3 <- file.path(CACHE, "municipio_logradouro_numero_localidade.parquet")
PL1 <- file.path(CACHE, "municipio_logradouro_cep_localidade.parquet")
PL3 <- file.path(CACHE, "municipio_logradouro_localidade.parquet")
sink(file.path(SAI, "o14_construcao.txt"), split = TRUE); options(width = 200)

x("CREATE OR REPLACE TABLE k1 AS SELECT estado, municipio, code_muni, logradouro, numero, cep, localidade,
     lat::DOUBLE lat, lon::DOUBLE lon FROM read_parquet('%s')
   WHERE code_muni NOT IN (%s) AND numero IS NOT NULL AND cep IS NOT NULL AND localidade IS NOT NULL",
  P1, paste(MUNIS_FORA, collapse = ","))
cat("chave-1 é única em (estado, municipio, logradouro, numero, cep, localidade)? ",
    q("SELECT count(*) = count(DISTINCT (estado, municipio, logradouro, numero, cep, localidade)) FROM k1")[[1]], "\n")
x("CREATE OR REPLACE TABLE seg AS SELECT estado, municipio, logradouro, cep, localidade, count(*) n_seg FROM k1 GROUP BY ALL")
# pares: (logradouro, número) que aparece exatamente 2 vezes no município; as duas orientações são candidatas
x("CREATE OR REPLACE TABLE cand AS
  WITH g AS (SELECT estado, municipio, logradouro, numero FROM k1 GROUP BY ALL HAVING count(*) = 2),
  p AS (SELECT k.* FROM k1 k SEMI JOIN g USING (estado, municipio, logradouro, numero))
  SELECT a.estado, a.municipio, a.code_muni, a.logradouro, a.numero,
         a.cep cep_x, a.localidade loc_x, a.lat lat_x, a.lon lon_x, b.cep cep_h, b.localidade loc_h, b.lat lat_h, b.lon lon_h,
         CASE WHEN a.cep = b.cep AND a.localidade <> b.localidade THEN 2
              WHEN a.localidade = b.localidade AND a.cep <> b.cep THEN 3 ELSE 4 END AS classe,
         hav(a.lat, a.lon, b.lat, b.lon) AS d_xh, s.n_seg - 1 AS outros_no_segmento
  FROM p a JOIN p b USING (estado, municipio, logradouro, numero)
  JOIN seg s ON s.estado = a.estado AND s.municipio = a.municipio AND s.logradouro = a.logradouro AND s.cep = a.cep AND s.localidade = a.localidade
  WHERE a.cep <> b.cep OR a.localidade <> b.localidade")
cat("\n-- candidatos (orientações X->H) por classe e filtro (a): outros números no segmento de X >= 2\n")
print(q("SELECT classe, count(*) n, sum((outros_no_segmento >= 2)::INT) passa_a FROM cand GROUP BY 1 ORDER BY 1"), row.names = FALSE)
# (b) e (c) valem por construção: o par é o único registro do (logradouro, número) além de X no município.
x("CREATE OR REPLACE TABLE alvo AS
  WITH c AS (SELECT * FROM cand WHERE classe IN (2, 3) AND outros_no_segmento >= 2
             QUALIFY row_number() OVER (PARTITION BY estado, municipio, logradouro
                                        ORDER BY hash(numero::VARCHAR || cep_x || loc_x || 'O14o')) = 1)
  SELECT row_number() OVER (ORDER BY classe, hash(estado || municipio || logradouro || 'O14s')) AS id, *
  FROM c QUALIFY row_number() OVER (PARTITION BY classe ORDER BY hash(estado || municipio || logradouro || 'O14s')) <= %d", N_CLASSE)
cat("\n-- alvos por classe; (d) homônimo a < 50 m de X = mesma casa registrada duas vezes\n")
print(q("SELECT classe, count(*) n, sum((d_xh < 50)::INT) d_lt_50m, round(median(d_xh)) med_d_xh, round(quantile_cont(d_xh, .9)) p90_d_xh,
           round(100 * avg((d_xh > 500)::INT), 1) pct_d_gt500, round(100 * avg((d_xh > 1000)::INT), 1) pct_d_gt1km
         FROM alvo GROUP BY 1 ORDER BY 1"), row.names = FALSE)
# controle: registros de ruas não usadas, (logradouro, número) único no município, cache intacto ali
x("CREATE OR REPLACE TABLE controle AS
  WITH u AS (SELECT estado, municipio, logradouro, numero FROM k1 GROUP BY ALL HAVING count(*) = 1)
  SELECT 900000 + row_number() OVER (ORDER BY hash(k.estado || k.municipio || k.logradouro || k.numero::VARCHAR || 'O14c')) AS id, k.*
  FROM k1 k SEMI JOIN u USING (estado, municipio, logradouro, numero)
  WHERE NOT EXISTS (SELECT 1 FROM alvo a WHERE a.estado = k.estado AND a.municipio = k.municipio AND a.logradouro = k.logradouro)
  QUALIFY row_number() OVER (ORDER BY hash(k.estado || k.municipio || k.logradouro || k.numero::VARCHAR || 'O14c')) <= %d", N_CONTROLE)

# ---------------------------------------------------------------- cache de rascunho
C14 <- file.path(OUT2, "cache_o14", "geocodebr_data_release_v0.5.0"); dir.create(C14, recursive = TRUE, showWarnings = FALSE)
x("COPY (SELECT * FROM read_parquet('%s') c WHERE NOT EXISTS (SELECT 1 FROM alvo a WHERE a.estado = c.estado AND a.municipio = c.municipio
        AND a.logradouro = c.logradouro AND a.numero = c.numero AND a.cep_x = c.cep AND a.loc_x = c.localidade))
      TO '%s' (FORMAT parquet)", P1, file.path(C14, basename(P1)))
# chave-3: classe 2 -> grupo de X é de um CEP só (H está em outro bairro): apaga; classe 3 -> grupo multi-CEP: vira o ponto de H
x("COPY (SELECT c.* REPLACE (coalesce(h.lat_h::FLOAT, c.lat) AS lat, coalesce(h.lon_h::FLOAT, c.lon) AS lon,
                             CASE WHEN h.id IS NULL THEN c.n_casos ELSE 1 END AS n_casos)
         FROM read_parquet('%s') c
         LEFT JOIN (SELECT * FROM alvo WHERE classe = 3) h ON h.estado = c.estado AND h.municipio = c.municipio
           AND h.logradouro = c.logradouro AND h.numero = c.numero AND h.loc_x = c.localidade
         WHERE NOT EXISTS (SELECT 1 FROM alvo a WHERE a.classe = 2 AND a.estado = c.estado AND a.municipio = c.municipio
           AND a.logradouro = c.logradouro AND a.numero = c.numero AND a.loc_x = c.localidade))
      TO '%s' (FORMAT parquet)", P3, file.path(C14, basename(P3)))
for (f in setdiff(list.files(CACHE), c(basename(P1), basename(P3)))) file.copy(file.path(CACHE, f), file.path(C14, f), overwrite = TRUE)
cat("\n-- cache de rascunho:", paste(list.files(C14), collapse = ", "), "\n")

# ---------------------------------------------------------------- variante com erro de digitação no logradouro
a <- q("SELECT id, classe, estado, municipio, logradouro, numero, cep_x, loc_x,
               (hash(id::VARCHAR || 'O14t1') %% 1000003)::INT h1, (hash(id::VARCHAR || 'O14t2') %% 1000003)::INT h2 FROM alvo ORDER BY id")
ult <- sub("^.* ", "", a$logradouro)
ok_palavra <- grepl("^[A-Z]{4,}$", ult) & grepl(" ", a$logradouro)
p <- 2L + a$h1 %% pmax(nchar(ult) - 1L, 1L)
ch <- substr(ult, p, p); i <- match(ch, LETTERS)
novo <- ifelse(is.na(i), NA, LETTERS[((i - 1L + 1L + a$h2 %% 25L) %% 26L) + 1L])
w2 <- ult; substr(w2, p, p) <- ifelse(is.na(novo), ch, novo)
typo <- ifelse(ok_palavra & !is.na(novo), paste0(sub(" [^ ]*$", "", a$logradouro), " ", w2), NA_character_)
std_typo <- ifelse(is.na(typo), NA, enderecobr::padronizar_logradouros(ifelse(is.na(typo), "", typo)))
std_true <- enderecobr::padronizar_logradouros(a$logradouro)
DBI::dbWriteTable(con, "ty", data.frame(id = a$id, typo = std_typo, std_ok = std_true == a$logradouro), overwrite = TRUE)
num_ext <- paste0("(", paste("RUA", c("UM","DOIS","TRES","QUATRO","CINCO","SEIS","SETE","OITO","NOVE","DEZ","ONZE","DOZE","TREZE"), collapse = "|"), ")$")
x("CREATE OR REPLACE TABLE typo AS
  WITH t AS (SELECT a.*, ty.typo, ty.std_ok FROM alvo a JOIN ty USING (id)),
  ul AS (SELECT DISTINCT estado, municipio, cep, localidade, logradouro FROM read_parquet('%1$s')
         WHERE (estado, municipio, cep, localidade) IN (SELECT (estado, municipio, cep_x, loc_x) FROM alvo)),
  m AS (SELECT DISTINCT estado, municipio, logradouro FROM read_parquet('%2$s')
        WHERE (estado, municipio) IN (SELECT (estado, municipio) FROM alvo)),
  top AS (SELECT t.id, max(CASE WHEN ul.logradouro <> t.logradouro THEN jaro_similarity(t.typo, ul.logradouro) END) j_outra
          FROM t JOIN ul ON ul.estado = t.estado AND ul.municipio = t.municipio AND ul.cep = t.cep_x AND ul.localidade = t.loc_x
          WHERE t.typo IS NOT NULL GROUP BY 1)
  SELECT t.id, t.classe, t.typo, jaro_similarity(t.typo, t.logradouro) j_true, top.j_outra,
    (t.typo IS NOT NULL) f_gerado, t.std_ok f_std,
    (jaro_similarity(t.typo, t.logradouro) > 0.90) f_jaro,
    (coalesce(top.j_outra, 0) < jaro_similarity(t.typo, t.logradouro)) f_top,
    NOT EXISTS (SELECT 1 FROM m WHERE m.estado = t.estado AND m.municipio = t.municipio AND m.logradouro = t.typo) f_nao_existe,
    NOT ((regexp_matches(t.logradouro, '^(RUA|TRAVESSA|RAMAL|BECO|BLOCO|AVENIDA|RODOVIA|ESTRADA)\\s+([A-Z]{1,2}-?|[0-9]{1,3}|[A-Z]{1,2}-?[0-9]{1,3}|[A-Z]{1,2}\\s+[0-9]{1,3}|[0-9]{1,3}-?[A-Z]{1,2})(\\s+KM( \\d+)?)?$')
          OR regexp_matches(t.logradouro, '%3$s'))
         AND NOT regexp_matches(t.logradouro, '\\bDE (JANEIRO|FEVEREIRO|MARCO|ABRIL|MAIO|JUNHO|JULHO|AGOSTO|SETEMBRO|OUTUBRO|NOVEMBRO|DEZEMBRO)\\b')) f_sem_confusao
  FROM t LEFT JOIN top USING (id)", PL1, PL3, num_ext)
cat("\n-- variante com erro de digitação: filtros (cumulativos)\n")
print(q("SELECT classe, count(*) alvos, sum(f_gerado::INT) gerado, sum((f_gerado AND f_std)::INT) std_idempotente,
           sum((f_gerado AND f_std AND f_jaro)::INT) jaro_gt_090, sum((f_gerado AND f_std AND f_jaro AND f_top)::INT) verdadeira_e_a_mais_proxima,
           sum((f_gerado AND f_std AND f_jaro AND f_top AND f_nao_existe)::INT) nao_existe_no_mun,
           sum((f_gerado AND f_std AND f_jaro AND f_top AND f_nao_existe AND f_sem_confusao)::INT) final
         FROM typo GROUP BY 1 ORDER BY 1"), row.names = FALSE)

# ---------------------------------------------------------------- arquivos de input e verdade
ie <- q("SELECT id, estado, municipio, logradouro, numero, cep_x cep, loc_x localidade FROM alvo
         UNION ALL SELECT id, estado, municipio, logradouro, numero, cep, localidade FROM controle ORDER BY id")
it <- q("SELECT a.id, a.estado, a.municipio, t.typo logradouro, a.numero, a.cep_x cep, a.loc_x localidade
         FROM alvo a JOIN typo t USING (id) WHERE f_gerado AND f_std AND f_jaro AND f_top AND f_nao_existe AND f_sem_confusao ORDER BY id")
ve <- q("SELECT id, 'alvo' tipo_linha, classe, estado, municipio, code_muni, logradouro, numero, cep_x, loc_x, lat_x, lon_x,
                cep_h, loc_h, lat_h, lon_h, d_xh FROM alvo
         UNION ALL SELECT id, 'controle', NULL, estado, municipio, code_muni, logradouro, numero, cep, localidade, lat, lon,
                NULL, NULL, NULL, NULL, NULL FROM controle ORDER BY id")
arrow::write_parquet(ie, file.path(OUT2, "o14_input_exato.parquet"))
arrow::write_parquet(it, file.path(OUT2, "o14_input_typo.parquet"))
arrow::write_parquet(ve, file.path(OUT2, "o14_verdade.parquet"))
cat("\ninput exato:", nrow(ie), "linhas | input typo:", nrow(it), "linhas | verdade:", nrow(ve), "\n")
cat("exemplos de erro de digitação:\n"); print(utils::head(q("SELECT a.logradouro, t.typo, round(t.j_true, 3) j FROM alvo a JOIN typo t USING (id)
  WHERE f_gerado AND f_jaro AND f_top ORDER BY id"), 6), row.names = FALSE)
sink()
DBI::dbDisconnect(con, shutdown = TRUE)
