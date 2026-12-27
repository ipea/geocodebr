# Memória do projeto — geocodebr

Correções e fatos aprendidos que persistem entre sessões.

Quando um erro é corrigido, ou quando uma abordagem não óbvia é confirmada, acrescente uma entrada
`[LEARN:categoria]` abaixo, no formato `errado → certo`, com uma linha explicando **por quê**.

Categorias em uso: `cnefe` (quirks da fonte de dados do IBGE), `duckdb`, `cran`, `testes`, `workflow`,
`geocode`, `paridade` (divergências R ↔ Python encontradas e como foram resolvidas), `python` (quirks do
porte Python que não têm equivalente no R).

Não registre aqui o que o próprio repositório já documenta (estrutura do código, histórico do git,
conteúdo do [CLAUDE.md](CLAUDE.md)) — registre o que não é derivável lendo o código.

## Pacote Python e paridade R ↔ Python

Desde setembro/2026 o repo tem dois pacotes: R em `r-package/` e Python em `python-package/` (versão de
testes `0.1.0`). **Regra do projeto: mesma base de input ⇒ output idêntico nos dois pacotes.** Detalhes
da regra, do teste (`python-package/tests/test_r_python_parity.py`) e do fluxo obrigatório ao mudar
lógica de matching estão em [CLAUDE.md](CLAUDE.md), seções "Pacote Python" e "Paridade R ↔ Python".
Consequência prática para a iniciativa de performance abaixo: **toda otimização do R que passe pelo
critério `identical()` ainda precisa de contrapartida (ou confirmação de não-efeito) no Python** antes
de ser considerada fechada.

## Revisão de código em andamento

Os achados da revisão das três funções exportadas principais estão em
[`quality_reports/diagnoses/`](quality_reports/diagnoses/), com evidência e reprodução de cada item.
A lista priorizada de eficiência do `geocode()` — a referência viva para retomar o trabalho — é
`2026-08-24_geocode-eficiencia-consolidado.md`; ela é atualizada a cada item concluído e é o primeiro
lugar a checar no início de uma sessão nova. Status conferido contra o código em **18/09/2026**
(ver essa lista para detalhes de cada um):

| # | item | status |
|---|---|---|
| 1 | Laço pula etapas com campo não declarado | ✅ commitado (`d27b722`) |
| 2 | Jaro redundante em `pa01-03` | ✅ commitado (`282c302`) |
| 3 | `FIRST()`/`QUALIFY` sem `ORDER BY` (não-determinismo) | ✅ commitado (`0592c83`) |
| 4 | `TEMP VIEW` em vez de `TEMP TABLE` | ❌ testado e **refutado** — não retentar |
| 5 | Baixar só as tabelas de referência necessárias | ✅ commitado (`fdf7a9e`) — `tabelas_necessarias()` em `R/utils.R` |
| 6 | Dedup dos quatro `match_*()` | ✅ commitado (`889e331`) — `R/match_helpers.R` |
| 7 | Código morto em `register_cnefe_tables.R` | ⏳ **aberto** (único item pendente da lista) |

Frentes concluídas depois dessa lista:

- **Eficiência de `trata_empates_geocode_duckdb()`** — itens 1-5 em `28b0365`, bugfix do `\b` + `RUA QUATRO`
  em `2cb0034`. Planos em `quality_reports/plans/2026-08-26_empates-*.md`.
- **Registro do `input_padrao` no DuckDB** — `dbWriteTable()` direto em vez de converter para Arrow;
  43M: 88,5 s → 17,6 s. Plano: `2026-08-27_registro-input-padrao.md`.
- **`merge_results_to_input()`** — frente **revertida**; ver `2026-08-27_merge-results-otimizacao.md`.
  Sobreviveu só a guarda de nomes reservados em `check_clean_colnames()`.
- **Migração para o CNEFE `v0.5.0`** — feita em `9d03781`; `data_release` (`R/cache.R:1`) = `"v0.5.0"`.
  Auditoria em `2026-09-15_cnefe-v041-vs-v050-auditoria.md`. Pendências ainda abertas: `n_setor` e
  `code_muni` (colunas novas do v0.5.0) não são consumidas em lugar nenhum de `R/` — o único uso de
  `code_muni` lê de `inst/extdata/munis_bbox_2022.parquet`. O mínimo do `{enderecobr}` já foi alinhado
  (`>= 0.6.1`, commit `a993cf1`, 18/09).
- **Namespace do subprocesso do `callr`** — `86cf874`; ver a entrada `[LEARN:testes]` sobre `package = FALSE`.
- **`geocode_reverso()` passou a usar `municipio_logradouro_cep_localidade`** (`f4bf358`), a tabela sem
  número — captura mais logradouros sem numeração, e em troca o output não tem coluna de número.

Relatórios de diagnóstico mais antigos, ainda com contexto útil:

- `2026-08-22_geocode-pipeline-achados.md` — `geocode()`
- `2026-08-23_geocode-reverso-e-busca-por-cep-achados.md` — `geocode_reverso()` e `busca_por_cep()`
- `2026-08-23_analise-pacote-desempenho-manutencao.md` — análise de manutenibilidade
- `2026-08-24_geocode-revisao-critica.md` — rodada de acompanhamento do relatório de 22/08
- `2026-09-15_perda-performance-v050.md` — hipótese de regressão de performance no v0.5.0 (refutada)

**Ativos de benchmark:** `df_sample_empates.parquet` (1M linhas, ~17 MB, 84.238 empates) e
`df_full_data.parquet` (43.882.020 linhas, ~658 MB) vivem hoje **na raiz do repo e não são rastreados no
git** (`df_sample_empates.parquet` foi commitado em `28b0365` e removido em `f88f12d`). Se sumirem, pedir ao
usuário — não tentar regenerar.

---

<!-- Novas entradas abaixo. Mais recentes no final. -->

- `[LEARN:duckdb]` Chamar `dbDisconnect()` duas vezes na mesma conexão → aviso `"Connection already
  closed."`. Ao acrescentar `on.exit()` numa função que já desconecta explicitamente, guardar com
  `if (DBI::dbIsValid(con))`. **Por quê:** sem o guarda, o aviso apareceria em toda chamada bem-sucedida.

- `[LEARN:duckdb]` `arrow::float16()` no schema de `lat`/`lon` **não** causa perda de precisão — o DuckDB
  mapeia para `DOUBLE`, e o round-trip volta exato. **Por quê:** o tipo assusta (float16 teria erro de
  ~1,5 km em latitude) e o comentário no código diz "Equivalent to NUMERIC(8,6)", que está errado. Não
  "corrigir" o tipo achando que é bug.

- `[LEARN:testes]` `inst/extdata/pontos.rds` é um fixture ruim para testar cardinalidade em
  `geocode_reverso()`: com `dist_max = 1000`, 3 dos 4 pontos não têm endereço próximo e somem em silêncio
  pelo `INNER JOIN`. Derivar pontos de endereços reais do CNEFE. **Por quê:** um teste com esse fixture dá
  o mesmo resultado para código certo e errado.

- `[LEARN:testes]` "O arquivo `.duckdb` pode ser apagado?" **não** é proxy válido para "a conexão fechou?"
  — o arquivo é apagável nos dois casos. Usar `DBI::dbIsValid()` sobre a conexão. **Por quê:** esse proxy
  levou a uma conclusão errada que precisou ser corrigida.

- `[LEARN:testes]` O bloco que adiciona colunas H3 está **duplicado** entre `geocode()` e
  `busca_por_cep()`, e o mesmo bug (usar o vetor `h3_res` no lugar da variável do laço) apareceu nos dois,
  corrigido em cada um numa versão diferente. **Por quê:** ao corrigir algo nesse bloco, checar o outro
  arquivo. Um helper interno único eliminaria a classe do problema.

- `[LEARN:testes]` Ate a 0.6.4.901, `devtools::test()` (e qualquer `geocode()` rodado sob
  `load_all()`) **nao testava** o codigo da sessao: `callr::r(..., package = TRUE)` fazia o subprocesso
  carregar a versao **instalada** do geocodebr, ignorando o `pkgload::load_all()`. Sintoma tipico:
  `could not find function "geocode_core"` ao rodar o reprex do README com uma versao instalada antiga.
  **Corrigido**: `geocode()` agora passa `package = FALSE`, detecta modo dev via `.__DEVTOOLS__` no
  namespace (`caminho_pacote_dev()`) e manda o subprocesso rodar `pkgload::load_all()` no mesmo
  codigo-fonte; se as versoes divergirem, aborta com mensagem explicita em vez de erro criptico.
  **Por que:** uma rodada de teste passou verde depois de um patch que o subprocesso nunca chegou a
  executar; sem isso, a suite valida o codigo errado. Regressao coberta em
  `tests/testthat/test-geocode.R` ("subprocesso do callr enxerga as funcoes internas do pacote").

- `[LEARN:workflow]` O `pkgload::load_all()` que o subprocesso de `geocode()` roda em modo dev custa
  **+9,5 s por chamada** (1,22 s → 10,72 s, medido). Nao adianta tentar baratear com
  `load_all(export_all = FALSE, helpers = FALSE, attach_testthat = FALSE)` — testado, fica igual
  (8,66 s vs 7,94 s); o custo e o parse do `R/` inteiro. Decisao de 2026-09-15: **fica assim**, sem
  flag de escape (`geocodebr_DEV_SUBPROCESS` foi oferecida e recusada). **Por que:** o barato de
  antes era executar o codigo errado. Se o custo voltar a incomodar, as duas saidas ja mapeadas sao
  a variavel de ambiente ou chamar `geocode_core()` direto em processo — nao precisa re-medir.
  Detalhes e numeros de performance em `quality_reports/session_logs/2026-09-15_callr-namespace-fix.md`.

- `[LEARN:testes]` Rodar `devtools::test()` mexe em `tests/testthat/_snaps/` (reescreve com CRLF e apaga
  snapshots nao exercitados, p.ex. `download_cnefe.md`). Conferir `git status` e restaurar com
  `git checkout -- tests/` antes de commitar. **Por que:** entra ruido de snapshot num diff que deveria
  ser so de `R/`.

- `[LEARN:geocode]` As categorias sem logradouro (`dc01`, `dc02`, `db01`, `dm01` — municipio + cep ou
  bairro) **nao devem** entrar no ramo de "empates perdidos": ali o empate e entre enderecos diferentes
  dentro do mesmo CEP/bairro/municipio, e a media ponderada e o centroide que a `precisao` (`cep`,
  `localidade`, `municipio`) promete. O ramo "perdidos" existe para o problema oposto — logradouros
  homonimos espalhados pela cidade, onde a media cai num ponto que nao e nenhum dos candidatos.
  **Corrigido** (26/08, commit `2cb0034`): a exclusao agora e **explicita**, via
  `AND logradouro_encontrado IS NOT NULL` no predicado do ramo E em `trata_empates_geocode_duckdb.R`.
  **Por que:** antes elas ficavam de fora por acidente — propagacao de `NULL` em
  `NOT REGEXP_MATCHES(logradouro_encontrado, ...)` — o que parecia bug e convidava a um `COALESCE`
  "corretivo" que seria regressao. Nao remover a guarda explicita achando que e redundante.

- `[LEARN:duckdb]` `shared_home` (e os demais argumentos de configuracao do driver) pertence ao construtor
  `duckdb::duckdb()`, **nao** ao `DBI::dbConnect()`. Passado ao `dbConnect()` ele e engolido pelo `...` sem
  erro e sem efeito. Verificado em sessoes limpas: so com o argumento no construtor a mensagem
  "duckdb is storing downloaded extensions and secrets under ~/.duckdb" para de aparecer.
  **Por que:** a versao errada foi commitada acreditando-se que funcionava, e nada no R avisa.

- `[LEARN:duckdb]` `shared_home = FALSE` isola o diretorio de extensoes por conexao, e por isso obriga a
  reinstalar a extensao espacial a cada chamada de `geocode_reverso()`: medido **6,96 s** contra **0,05-1,23 s**
  com `shared_home = TRUE`. **Por que:** a recomendacao inicial de usar `FALSE` para evitar concorrencia entre
  processos tinha esse custo escondido; o pacote usa `TRUE`, que preserva o cache de extensoes e silencia a
  mensagem do mesmo jeito.

- `[LEARN:duckdb]` Pré-declarar no schema de `output_db` (em `geocode.R`) uma coluna que outra parte do
  pipeline também cria dinamicamente (ex.: `empate`, via `SELECT d.*, (...) AS empate`) causa **duas
  colunas com o mesmo nome** no resultado da CTE. O DuckDB aceita a query sem erro, mas toda referência
  não-qualificada a essa coluna mais adiante (`WHERE empate = FALSE`) resolve para a coluna errada (a
  original, `NULL`), fazendo os filtros descartarem silenciosamente todas as linhas — sem erro, sem
  warning. **Corrigido** em `trata_empates_geocode_duckdb.R`: a coluna `empate` deixou de ser pré-declarada
  no schema; no ramo de zero-empates agora é criada via `ALTER TABLE output_db ADD COLUMN IF NOT EXISTS
  empate BOOLEAN DEFAULT FALSE` (resolve o bug original de `resultado_completo = TRUE` + zero empates —
  `output_db` sem `output_db2` não tinha a coluna que `merge_results_to_input()` sempre seleciona quando
  `resultado_completo = TRUE`), e nos outros dois ramos ela nasce direto no `SELECT` (`AS empate`, sem
  `REPLACE`, já que nesses pontos a coluna nunca existe previamente). **Por quê:** o padrão "pré-declarar
  no schema pra evitar erro de coluna inexistente" parece a correção óbvia quando o sintoma é um `Binder
  Error: column does not exist`, mas se qualquer CTE downstream recria essa mesma coluna por nome, o fix
  vira uma colisão silenciosa — o sintoma muda de "erro barulhento" pra "todo o output sai `NA`", o que é
  bem mais difícil de depurar. Checar sempre se o nome já existe a montante antes de adicionar ao schema.

- `[LEARN:duckdb]` `FIRST(coluna)` **sem `ORDER BY`** dentro de um `GROUP BY` não é determinístico — o
  DuckDB pode devolver um valor diferente em execuções idênticas (mesma query, mesmo input), porque a
  ordem física de scan dentro do grupo varia com o plano de execução paralelo. Confirmado ao vivo em
  `match_weighted_cases.R`/`match_weighted_cases_probabilistic.R` (tipos `da0x`/`pa0x`, que agregam vários
  candidatos do CNEFE via `GROUP BY tempidgeocodebr, endereco_encontrado` e escolhem `contagem_cnefe`,
  `cod_setor`, `endereco_encontrado` etc. via `FIRST()`): 4 chamadas idênticas a `geocode()` devolveram 3
  valores diferentes de `lat`/`lon` (~1,5 km de diferença) para o mesmo endereço, com `n_cores` no default
  (paralelo). Com `n_cores = 1` as mesmas 4 chamadas foram estáveis. **Por quê:** `contagem_cnefe` escolhido
  por esse `FIRST()` alimenta o critério de desempate em `trata_empates_geocode_duckdb.R`
  (`ORDER BY contagem_cnefe DESC`), então a arbitrariedade se propaga até qual candidato de rua o usuário
  recebe. **Corrigido em 25/08** — `FIRST(col ORDER BY ABS(numero - numero_cnefe), numero_cnefe, lat, lon)`
  em `match_weighted_cases.R`/`match_weighted_cases_probabilistic.R`; ver
  `quality_reports/diagnoses/2026-08-25_first-order-fix-benchmark.md`. Ao adicionar qualquer `FIRST()`/`LAST()`
  novo no pipeline, sempre com `ORDER BY` explícito.

- `[LEARN:duckdb]` A não-determinismo de `FIRST()` sem `ORDER BY` (entrada acima) **não depende só de
  paralelismo** — `n_cores = 1` não é garantia de estabilidade se a *ordem física de scan* mudar por outro
  motivo, como trocar a fonte de uma `TEMP TABLE` materializada por uma `TEMP VIEW` sobre o mesmo parquet.
  Medido: com `n_cores = 1` fixo dos dois lados, 4 de 20.028 linhas (`da02`/`da04`) mudaram de candidato
  (516 m–4.915 m de diferença) só por causa da troca TABLE→VIEW em `register_cnefe_table()` — ver
  `quality_reports/diagnoses/2026-08-24_temp-view-benchmark.md`. **Por quê:** ao comparar dois builds/branches
  para achar regressão de corretude, rodar em `n_cores = 1` reduz o ruído mas não elimina o `FIRST()`/`LAST()`
  como fonte de falso positivo — checar se a linha divergente é justamente `da0x`/`pa0x` antes de investigar
  mais fundo.

- `[LEARN:duckdb]` Trocar `CREATE TEMP TABLE` por `CREATE TEMP VIEW` em `register_cnefe_table()`
  (`R/register_cnefe_tables.R`) **piora** o tempo total do `geocode_core()` em ~42% (medido: 4,18 s → 5,92 s
  de mediana, 20.028 endereços, `n_cores = 7`), apesar da função em si ficar 3,5× mais rápida isoladamente
  (1,51 s → 0,43 s). **Já tentado e revertido** — não retentar sem mudar a abordagem. **Por quê:** um
  benchmark isolado com joins sintéticos (`quality_reports/diagnoses/2026-08-23_geocode-diagnostico-performance.md`
  §3) previu ganho até ~12 usos da mesma tabela porque testava joins de uma coluna; os joins reais do laço
  de matching (múltiplas colunas-chave, CTEs `unique_munis`/`unique_states`, interpolação por número,
  `GROUP BY ... FIRST()`) são caros o bastante por consulta para que reabrir/refiltrar o parquet a cada uma
  das ~10 etapas que usam a tabela mais compartilhada custe mais que materializar uma vez. Um benchmark
  isolado de custo-por-join não é proxy confiável para o custo real de uma query complexa do pacote — sempre
  validar ponta a ponta com `geocode_core()` antes de aplicar uma mudança dessa família.

- `[LEARN:geocode]` O laço de matching em `geocode_core()` (`R/geocode.R`) pulava etapas só quando a
  coluna-chave estava **ausente**, nunca quando ela existia mas era inteiramente `NA` (o caso normal de um
  campo de endereço não declarado, que vira coluna-fantasma `NA_character_`). **Corrigido** em 25/08: nova
  variável `campos_nao_declarados <- names(missing_cols)`, calculada a partir da lista `campos_endereco` já
  existente (não dos dados), e usada no guarda do laço junto com o teste de presença. Medido: 20.028
  endereços só com CEP/bairro/município/UF, 3,28s → 0,78s (4,2×), output `identical()` bit-a-bit antes/depois
  — ver `quality_reports/diagnoses/2026-08-25_geocode-guard-fix-benchmark.md`. **Por quê:** a primeira versão
  cogitada usava `all(is.na(input_padrao[[cc]]))`, um scan O(n) por coluna sobre a tabela padronizada
  inteira — funcionalmente equivalente para o caso comum (campo não declarado), mas com custo proporcional
  ao tamanho do input a cada chamada de `geocode()`. Preferir sempre reaproveitar informação já computada a
  partir da *declaração* do usuário (`campos_endereco`/`missing_cols`, um objeto pequeno e fixo) a escanear
  os *dados* (`input_padrao`, que cresce com o input), quando as duas fontes respondem a mesma pergunta.

- `[LEARN:duckdb]` O `FIRST()` sem `ORDER BY` (entrada acima) **não era a única fonte** de não-determinismo
  no laço de empates. `R/trata_empates_geocode_duckdb.R` tem dois `QUALIFY ROW_NUMBER() OVER (PARTITION BY
  tempidgeocodebr ORDER BY contagem_cnefe DESC) = 1` (ramos "perdidos" e "salváveis") que também escolhiam
  arbitrariamente entre candidatos empatados em `contagem_cnefe` — achado só depois de corrigir o `FIRST()`
  e ver que a reprodutibilidade não fechou 100%. **Corrigido em 25/08, em duas rodadas**: primeiro `ORDER BY
  contagem_cnefe DESC, desvio_metros` (reduziu de 5 para 2-3 linhas divergentes em 20.028, mas não fechou —
  `desvio_metros` é atributo do registro CNEFE, não distância calculada, e ainda empatava às vezes); depois
  `..., endereco_encontrado` como terceiro critério, que fechou o não-determinismo por completo (0/20.028 em
  3 rodadas consecutivas de "duas chamadas idênticas"). Ver
  `quality_reports/diagnoses/2026-08-25_first-order-fix-benchmark.md`. **Por quê:** ao investigar
  não-determinismo em `geocode()`, não presumir que corrigir um `FIRST()`/`QUALIFY` sem `ORDER BY` fecha o
  problema — rodar duas chamadas idênticas de ponta a ponta e comparar de novo depois de cada fix, porque
  pode haver mais de uma fonte no mesmo caminho de código, e um desempate parcial (poucas colunas) pode
  reduzir sem zerar a divergência.

- `[LEARN:geocode]` Os quatro `match_*()` (`match_cases`, `match_cases_probabilistic`,
  `match_weighted_cases`, `match_weighted_cases_probabilistic`) tinham ~80% de código idêntico na montagem
  das colunas `*_encontrado`/`cod_setor`/`logradouro_encontrado`. **Deduplicado em 25/08** em
  `R/match_helpers.R`, função única `monta_colunas_encontradas(y, key_cols, resultado_completo,
  colunas_encontradas, additional_cols, agregado, ordem_first)` — `agregado = TRUE` embrulha cada coluna
  (inclusive `logradouro_encontrado` e `cod_setor`) em `FIRST(... ordem_first)`, para a segunda parte
  (agregada por `GROUP BY`) das queries ponderadas. Duas armadilhas que só apareceram ao estender a função
  para os quatro arquivos, não só o mais simples: (1) o tratamento de `cod_setor` **não era**
  `agregado`-consciente na primeira versão — só `demais_key_cols` tinha o `if (agregado)`; sem o teste teria
  saído `{y}.cod_setor` em vez de `FIRST(cod_setor {ordem_first})` na parte agregada, um bug silencioso.
  (2) o `FIRST(logradouro_encontrado {ordem_first})` da parte 2 nunca passava pelo helper nas duas primeiras
  rodadas — era reconstruído à mão em cada um dos dois arquivos ponderados, e um tinha `AS
  logradouro_encontrado` e o outro não (inconsistência que só a fusão final eliminou). **Por quê:** ao
  estender um helper de 1 caso de uso para 4, testar `identical()` em TODOS os `match_type` (as 25
  categorias), não só no cenário que motivou a extração — o bug do `cod_setor` só existe nas etapas `da0x`/
  `pa0x`, que `match_cases.R` (o primeiro arquivo migrado) nunca exercita.

- `[LEARN:duckdb]` Num regex passado ao DuckDB via string R comum, `\\\\b` no fonte chega ao RE2 como
  *backslash literal + "b"*, não como fronteira de palavra — a forma certa no fonte R é `\\b` (ou raw
  string `r"{...\b...}"`, como `cria_col_logradouro_confusao()` em `utils.R` já faz). Consequência real
  encontrada em 26/08: a exceção de ruas-data (`NOT REGEXP_MATCHES(logradouro_encontrado, '\\bDE
  (JANEIRO|...)\\b')`) em `trata_empates_geocode_duckdb.R` é **código morto** — nunca casa — então uma
  "RUA QUINZE DE NOVEMBRO" empatada a <1 km cai no ramo "perdidos" (fica o candidato top) em vez de
  "salváveis" (média ponderada), contra a intenção documentada no próprio comentário. Repro mínimo:
  `REGEXP_MATCHES('RUA QUINZE DE NOVEMBRO', <padrão>)` → `FALSE` com `\\b` duplo no fonte, `TRUE` com
  simples. **Corrigido** em 26/08 (commit `2cb0034`): o fonte hoje tem `'\\bDE (JANEIRO|…)\\b'` (escape
  simples). O fix veio junto com uma **reestruturação do predicado** — viva, a exceção de datas era um
  conjunto *top-level* e anularia até o critério `max_dist > 1000`; foi movida para dentro do braço do
  regex de números por extenso, e o bug do `\b` estava mascarando essa falha estrutural. Também entrou
  `QUATRO` na lista de logradouros ambíguos de `cria_col_logradouro_confusao()`. Caracterização em 1M:
  43 linhas (0,004%) mudam. A unificação completa das duas listas de logradouro ambíguo foi **avaliada e
  rejeitada** (o flag ancorado perderia números compostos) — não repropor sem evidência nova.
  **Por quê:** o mesmo padrão visual (`\\\\b`) funciona em outras engines que processam escapes na string
  SQL, e o erro é silencioso — a cláusula simplesmente nunca filtra.

- `[LEARN:testes]` Em bases grandes com `n_cores` default, `identical()` bit-a-bit é critério
  **inatingível** para o caminho de empates: a média ponderada (`SUM(lat*contagem_cnefe) OVER (...)`)
  acumula em ordem dependente do paralelismo do DuckDB, e duas execuções do MESMO código sobre
  `df_sample_empates.parquet` (1M linhas, 84.238 empates) diferiram em ~500 valores de `lat`/`lon` com
  diferença máxima de ~4e-14 grau (nanômetros). Verificado em 26/08 antes de atribuir a divergência a uma
  edição — a mesma divergência existe entre run1 e run2 da versão intocada. **Por quê:** para A/B nesse
  caminho, ou rodar pequeno/single-thread (bitwise estável, como o harness sintético de todos os ramos),
  ou comparar com `all.equal()` e inspecionar que as diferenças são só `lat`/`lon` em nível de ulp;
  `identical() == FALSE` sozinho não é evidência de regressão.

- `[LEARN:geocode]` Antes de "corrigir" um valor que parece vazar indevidamente para o output, checar se
  ele já é filtrado a jusante. `match_weighted_cases_probabilistic.R` sempre calculava/agregava
  `similaridade_logradouro` mesmo com `resultado_completo = FALSE`, o que parecia um bug (a regra do
  pacote é: colunas extra só aparecem com `resultado_completo = TRUE`). Mas `merge_results_to_input()`
  (`select_columns_y` em `merge_results_to_input()`, `R/utils.R`) **já exclui** `similaridade_logradouro`
  da lista de colunas selecionadas quando
  `resultado_completo = FALSE`, então o valor nunca chegava ao usuário — confirmado com `identical()`
  antes/depois da "correção" (0 diferença nos dois casos). A mudança foi revertida por não ter efeito
  observável e adicionar complexidade sem necessidade. **Por quê:** um sintoma "essa coluna deveria ser
  condicional e não é" pode já estar coberto por um filtro mais a jusante no pipeline — ler até o fim do
  caminho do dado (aqui, `merge_results_to_input()`) antes de assumir que a origem precisa mudar.

- `[LEARN:duckdb]` "Python é mais lento que R com o mesmo DuckDB no Windows" → **a variável não é a
  toolchain (MSVC vs MinGW), é o heap do processo hospedeiro**. O `Rscript.exe`/`Rterm.exe` optam pelo
  **Segment Heap** no manifest embutido; o `python.exe` (python.org) e o CLI usam o heap NT legacy, cujo
  lock global serializa alocação/free multithread — e o DuckDB no Windows não tem jemalloc pra bypassar
  isso. Piora com MAIS threads (24 threads é pior que 8 no legacy; escala negativa). Causa raiz
  documentada em [duckdb/duckdb#24027](https://github.com/duckdb/duckdb/issues/24027) (autor: Douglas
  Braga, Ipea, máquina 24 cores/512GB igual à nossa); fix upstream [duckdb#24036](https://github.com/duckdb/duckdb/pull/24036)
  conserta **só o CLI** — o wheel Python nunca vai se auto-consertar (manifest pertence ao exe
  hospedeiro). Medido no port Python (10M CadÚnico, 24 threads): total 11:47 → **3:08** rodando com uma
  cópia do interpretador com manifest SegmentHeap (`python-sh.exe`, criada com o
  `patch_segment_heap.py` da reprodução da issue; o `python.exe` original fica intocado).
  Esse mesmo mecanismo explicou dois mistérios: a inflação ~10× dos empates em dados reais (strings
  reais ampliam o tráfego de alocação; 1:51 → 0:05) e o `con.close()` de ~3 min (frees na mesma fila;
  2:56 → 0:05). Mitigação sem patch: `n_cores≈4`. Ver tabela completa em
  `python-package/benchmarks/resultados_benchmark.md`. **Por quê:** a hipótese inicial (toolchain) veio
  da pesquisa de docs e estava errada — a issue nasceu exatamente com essa hipótese errada e o próprio
  autor a refutou com cross-hosting da DLL do R dentro do python.exe (fica lenta) e do MSVC CLI
  patcheado (fica rápido). Ao comparar clientes DuckDB no Windows, parear SEMPRE o processo hospedeiro.

- `[LEARN:testes]` Nesta máquina compartilhada, benchmarks de tempos curtos variam ±15-20% entre
  rodadas (carga da máquina), então comparações antes/depois precisam ser **pareadas e intercaladas na
  mesma janela** (run A, run B, run A, run B) — foi o que fechou o sinal do heap (o primeiro A/B da
  investigação, em janelas separadas, mediu "1,4× de toolchain"; pareado e em escala maior, o fator
  real era ~4×). Fases determinísticas de sort/materialização são reprodutíveis (merge deu 0:41 três
  vezes seguidas) e podem ser lidas de rodada única; fases de matching/empates não. Protocolo fixo no
  `python-package/benchmarks/benchmark_sample.py` (sample 10M em `data/sample_cad_unico.parquet`).
  **Por quê:** direção de melhoria medida em janelas separadas numa máquina compartilhada não é
  evidência — pode ser só a carga do momento.


- `[LEARN:python-port]` Patch de Segment Heap no Windows (v1, `python -m geocodebr._heap_patch`):
  (1) **`GetProcessHeap`/`HeapQueryInformation` NAO e indicador valido de Segment Heap** — reporta 0
  (legacy) ate no exe patcheado que performa bem (wall 3:08 vs 11:47 no benchmark 10M); a deteccao do
  pacote le o RT_MANIFEST do exe (`_heap.py::tem_segment_heap`), nunca consulta o heap. (2) A copia
  patcheada precisa ser criada **na mesma pasta do original** — copiar o exe para outro diretorio
  quebra a resolucao de DLLs (exit 0xC0000135 STATUS_DLL_NOT_FOUND). (3) O patch e size-preserving
  (o recurso RT_MANIFEST tem tamanho fixo no PE): comprime whitespace entre tags e preenche com
  espacos antes de `</assembly>`. (4) Mensagens user-facing no port Python sao ASCII-safe — o
  codepage do console Windows embaralha acentos quando a saida e pipada. **Por que:** os tres
  pontos custaram uma rodada de debugging cada; o (1) contradiz a intuicao da API Win32.

- `[LEARN:python-port]` Registro do Windows NAO liga Segment Heap por processo:
  `AppCompatFlags\Layers` e `Image File Execution Options` persistem a MESMA camada de
  shim do `__COMPAT_LAYER` (env) — ja refutada na Fase 0. Teste pareado (2026-09-10,
  workload canonico 8M, duckdb 1.5.3): 18,9 s com layer no registro vs 20,0 s sem layer
  (gap 1,07x, ambos deteriorando 1,2->6 s) vs 8,4 s plano no exe patcheado via manifesto.
  **Por que:** o shim de compatibilidade nao alcanca o heap criado pelo UCRT no startup,
  por onde passam as alocacoes do DuckDB; so o manifesto (lido no image load) muda o
  escopo do heap. Detalhes no adendo da Fase 0 do plano de 2026-09-08.

- `[LEARN:python-port]` Minimo da curva tempo x threads no heap legacy CONFIRMADO em
  4 threads por sweep real (`benchmarks/verifica_sweep_threads.py`, 2026-09-10,
  workload canonico 8M, 3 rodadas intercaladas, filho fresco por ponto): 4t = 18,9 s
  (minimo), bacia plana 3-6 (±11%/4%), escala negativa a partir de ~8t (+31% em 24t,
  close tambem cresce com threads). **Por que:** o cap `N_CORES_HEAP_LEGACY = 4` do
  `geocode()` era premissa da issue do duckdb ("peak around 4 threads") sem sweep
  proprio; agora e medicao local. Filho fresco por ponto e essencial: a deterioracao
  acumulada do heap dentro de um processo contaminaria a curva.

- `[LEARN:duckdb]` `SET threads = N` NAO e clampeado ao numero de cores: `SET threads = 64`
  numa maquina de 24 cores gruda (`current_setting('threads')` = 64) e o processo cria os
  workers de verdade (92 threads no processo). So rejeita < 1 (SyntaxException). **Por que:**
  um cap de threads aplicado por politica do pacote (ex.: `N_CORES_HEAP_LEGACY = 4`) precisa
  ser `min(cap, os.cpu_count())` para nao gerar oversubscription em maquinas pequenas — o
  DuckDB nao protege contra isso.

- `[LEARN:duckdb]` O DuckDB **canonicaliza o caminho do banco no `connect()`** — o `path` reportado
  por `duckdb_databases()` pode divergir textualmente do que foi passado: no macOS resolve o symlink
  `/var` → `/private/var` e no Windows pode expandir nomes curtos 8.3 do TEMP (`RUNNER~1` →
  `runneradmin`). Comparação textual (`Path ==`) com `tempfile.gettempdir()` falha mesmo sendo o
  mesmo diretório — o `close_geocodebr_db()` (`python-package/geocodebr/db.py`) não apagava o
  `.duckdb` temporário no mac/windows-latest e vazava 1 arquivo por chamada. → Comparar com
  `Path(a).resolve() == Path(b).resolve()` (resolve symlinks e nomes curtos/case). **Por quê:**
  só se manifestou num SO diferente do de desenvolvimento; a CI multi-SO foi o que expôs, a
  máquina local nunca reproduziu.

- `[LEARN:workflow]` Relatório de cobertura pro Codecov precisa ter filenames **relativos à raiz do
  repo**, porque os `paths` das `flags` no `codecov.yml` são comparados com os filenames como
  gravados no relatório processado. Gerar o `coverage.xml` rodando pytest dentro de `python-package/`
  grava filenames tipo `__init__.py` com `<source>` absoluto — o match da flag fica dependente de
  como o uploader junta `<source>` + filename. → Rodar o pytest com `--cov` **a partir da raiz**
  (`working-directory: .` + `uv run --project python-package pytest python-package/tests`), que grava
  `python-package/geocodebr/<modulo>.py` direto no XML. **Por quê:** quando não casa, a flag sobe
  sem cobertura nenhuma no app.codecov.io e nada dá erro — foi a fonte de dor num pacote anterior.

- `[LEARN:testes]` Teste que exercita função com guarda de plataforma (`sys.platform != "win32"`
  → retorno antecipado) precisa **forçar a plataforma** via fixture (`win32` em `tests/test_heap.py`:
  `monkeypatch.setattr(sys, "platform", "win32")`). Escrito e rodado só no Windows, passa; na CI
  Linux/macOS falha com `assert None is False` porque a guarda devolve `None` (contrato documentado
  de `tem_segment_heap`). Quando o objetivo do teste é o parser de bytes e não a guarda, forçar a
  plataforma no teste em vez de acondicionar o comportamento ao SO do dev. **Por quê:** só apareceu
  com a CI multi-SO; localmente era verde o tempo todo.
- `[LEARN:cnefe]` Entre os releases `v0.4.1` e `v0.5.0` do CNEFE pré-processado, o tamanho em disco cai
  27,8% (2.758 → 1.992 MB). **100% disso vem de `lat`/`lon` mudarem de `double` para `float`** — as duas
  colunas somam −766,1 MB de um encolhimento líquido de −765,7 MB; todo o resto se cancela. O v0.5.0 também
  troca `cod_setor` de `string` para `int64` (lossless: sempre 15 dígitos, nunca com zero à esquerda) e
  acrescenta `code_muni` (`int32`) e `n_setor` (`int32`) nas 12 tabelas. As 57.156 linhas a menos (−0,027%)
  **não são perda de dados**: a soma de `n_casos` cai só 0,006%, e o anti-join mostra rotatividade de chaves
  (95.049 saem / 88.756 entram em `municipio_logradouro`) causada por uma padronização mais nova do
  `{enderecobr}` — `SP 270`→`SP-270`, `KUBISCHECK`→`KUBITSCHEK`, `RUA ESTRADA VELHA`→`ESTRADA VELHA`.
  O cast corta as casas decimais armazenadas de ~13 para ~6, mas custa no máximo **40 cm** de posição
  (erro médio medido: 4,4 cm em `lat`, 10,1 cm em `lon`), contra um `desvio_metros` médio de 607 m — as
  casas extras do `double` eram resíduo aritmético da média, não informação. Ponto em aberto: 16,95% das
  coordenadas se moveram mais do que o cast explica (teto combinado medido: 45 cm), causa não confirmada.
  **Por quê:** ao comparar releases, nunca inferir perda de dados a partir do tamanho do arquivo ou da
  contagem de linhas. Atribuir os bytes coluna a coluna (`parquet_metadata()` do DuckDB, que lê só o footer)
  e usar `sum(n_casos)` + anti-join na chave natural como teste real de conteúdo. Ver
  `quality_reports/diagnoses/2026-09-15_cnefe-v041-vs-v050-auditoria.md` e os dois scripts ao lado.

- `[LEARN:workflow]` O porte Python foi desenvolvido na branch `python_test` (bifurcada da `main` em
  27/08/2026, `f88f12d`) e mesclado na `main` em 21/09/2026 (PR #109, `416f006`); o merge trouxe só
  `python-package/`, os workflows `python-*.yaml` e o README, sem tocar `r-package/R/`. Em branches
  anteriores a esse merge, `python-package/` aparece só com `placeholder.txt` — não é sinal de que o
  porte sumiu. **Por quê:** o placeholder induz a conclusão errada de que "o Python ainda não começou".

- `[LEARN:paridade]` A `python_test` bifurcou **antes** da migração do CNEFE para `v0.5.0` (15/09) e
  ficou semanas com R e Python em `v0.4.1` enquanto a `main` já estava em `v0.5.0`; o `DATA_RELEASE` do
  Python só foi alinhado no merge. As rodadas de paridade confirmadas à mão antes do merge (17/09) foram
  contra `v0.4.1` — a paridade contra `v0.5.0` (`lat`/`lon` em `float`, `cod_setor` em `int64`) ainda
  depende do `python-parity.yaml` verde na `main`. **Por quê:** o cast `double → float` do v0.5.0 muda a
  6ª–7ª casa decimal e o teste compara coordenadas com `abs_tol = 1e-6`; se um lado ler um release e o
  outro ler outro, a divergência aparece como falha de paridade e não como release errado. O workflow
  compara as duas constantes antes de rodar justamente por isso — ao mudar `data_release`, mudar nos dois.

- `[LEARN:paridade]` O critério de paridade R ↔ Python para coordenadas é `abs_tol = 1e-6` grau, **não**
  `identical()` — pela mesma razão da entrada `[LEARN:testes]` sobre a média ponderada do desempate
  acumular em ordem dependente do paralelismo (diferenças de ~1e-14). Colunas não numéricas, schema,
  contagem de linhas e distribuição de `tipo_resultado` são comparadas de forma exata. Uma divergência
  em `tipo_resultado` ou em célula de texto é sempre bug de paridade; uma divergência de coordenada só é
  bug se passar de 1e-6. **Por quê:** evita perseguir ruído de ulp como se fosse regressão, e evita
  aceitar como "arredondamento" uma diferença de candidato de rua (que é de metros, não de nanômetros).

- `[LEARN:python]` No Windows, `python.exe` usa o heap NT legado, e o DuckDB multithread degrada nele:
  `geocode()` fica mais lento **e piora a cada chamada na mesma sessão** (duckdb/duckdb#24027;
  `quality_reports/diagnoses/2026-09-04_geocode-deterioracao-python-diagnostico.md`). Nenhuma configuração
  do Windows (`__COMPAT_LAYER=SEGMENTHEAP`, registro) resolve, porque o heap do startup já foi criado; só o
  interpretador com manifesto patcheado (`python -m geocodebr._heap_patch`) resolve. Sem ele, o pacote
  limita a `min(4, núcleos)` threads. **Por quê:** ao comparar tempo R vs Python no Windows, um Python
  "lento" ou "que piora" provavelmente é o heap, não o porte — controlar por isso antes de atribuir ao código.

- `[LEARN:paridade]` Primeira comparação de output `geocode()` R vs Python em escala (CadÚnico, 43,9 M
  de linhas, 21/09): motor em paridade — `tipo_resultado`, `endereco_encontrado`, `cod_setor`,
  `desvio_metros`, `contagem_cnefe`, `empate` e coordenadas (≤ 1,4e-13 grau) iguais em tudo menos 80
  linhas. As duas causas reais: (1) **Python grava `similaridade_logradouro = 1` em todo match
  probabilístico** — `pl.lit(None)` em `geocode.py` tem dtype `Null`, que o DuckDB materializa como
  `INTEGER`, e o `UPDATE` com o Jaro (0,85–0,99) arredonda para 1; fix é `pl.lit(None, dtype=pl.Float64)`.
  (2) **`numero` acima de 2^31−1**: R vira `NA` (`as.integer` no enderecobr) e cai em `dl`/`pl`; Python
  mantém `Int64` e interpola um número absurdo com `desvio_metros = 6`. 3.294 linhas assim no CadÚnico,
  78 divergem. Relatório: `quality_reports/diagnoses/2026-09-21_paridade-geocode-R-vs-Python-cadunico-43M.md`.
  **Resolvido em 22/09 (rodada 2, §6 do relatório):** com o Python corrigido e o mesmo input nos dois
  lados, as 43.882.020 linhas são idênticas em todas as colunas — `tipo_resultado`, `similaridade_logradouro`
  (Jaro igual valor a valor), `empate`, tudo — e a única diferença restante são 25.753 coordenadas em
  `da*`/`pa*` com desvio ≤ 1,8e-13 grau (ordem de acumulação da média ponderada, não lógica). Esse é o
  **baseline de paridade em escala**: qualquer mudança futura em um dos pacotes pode ser validada
  refazendo essa comparação e exigindo 0 divergências fora do ruído de 1e-13.
  **Por quê:** o teste de paridade (`test_r_python_parity.py`) não compara colunas numéricas fora de
  `lat`/`lon`/`distancia_metros`, então (1) passou despercebido; e nenhum fixture tem número > int32,
  então (2) também. Ao comparar outputs, sempre incluir as colunas numéricas de saída e um caso de
  overflow — as duas lacunas do teste continuam abertas mesmo com os bugs corrigidos.

- `[LEARN:python]` Coluna criada com `pl.lit(None)` (sem `dtype`) e registrada no DuckDB vira `INTEGER`
  após `CREATE TABLE AS SELECT *` — qualquer `UPDATE` posterior com `DOUBLE`/`NUMERIC` é arredondado em
  silêncio. Reproduzido com Arrow `null` → DuckDB: `DESCRIBE` mostra `INTEGER`, `UPDATE ... = 0.956` lê
  `1`. Toda coluna de trabalho que nasce nula no polars precisa de `dtype` explícito
  (`pl.lit(None, dtype=pl.Float64)`), espelhando o `NA_real_` do R. **Por quê:** o SQL é idêntico ao do
  R e o bug só aparece no tipo da coluna, então uma revisão de código linha a linha não pega.

- `[LEARN:testes]` Ao comparar dois outputs de `geocode()` por posição de linha, confirmar antes que os
  inputs estavam na mesma ordem: os dois pacotes preservam a ordem do input, então dois outputs com
  ordem diferente denunciam inputs diferentes (aqui: 43 linhas com `numero` distinto e uma coluna `id`
  só de um lado). Parear por chave natural única (`co_familiar_fam`) e checar igualdade das colunas de
  input coluna a coluna antes de atribuir qualquer diferença ao pacote. **Por quê:** o pareamento
  posicional deu 43,87 M de "divergências" de input que eram só ordem.

- `[LEARN:duckdb]` A deterioracao do `geocode()` sem `callr` no R e o mesmo problema de heap do Python
  (duckdb/duckdb#24027), **nao** algo do geocodebr: `Rterm.exe`/`Rgui.exe`/`Rscript.exe` declaram
  `SegmentHeap` no manifesto, o `rsession.exe` do RStudio **nao**. O `callr` sobe `R.home("bin")/Rterm`,
  entao troca o heap alem de zerar o processo. A/B de 24/09 (large_sample, 8 rodadas, Rterm com so a linha
  do heap removida): NT em processo 11,6 -> 18,1 s (1,55x); SegmentHeap em processo plano em ~8 s (o mais
  rapido); com callr, plano em ~11-12 s (overhead ~3,3 s/chamada); 4 threads so atenua (1,21x).
  **Por que:** "o DuckDB degrada sem callr" leva a otimizar o lugar errado. Detalhes e opcoes em
  `quality_reports/diagnoses/2026-09-24_geocode-callr-deterioracao-heap.md`.
  **Implementado em 27/09** (plano v3): `usar_callr()` em `R/geocode.R` decide; `callr` so no Windows sem
  Segment Heap. Linux/macOS medidos planos em processo (Actions, 25/09). Efeito colateral: o custo de
  +9,5 s do `load_all` no filho (entrada acima) so existe agora no RStudio/Windows.

- `[LEARN:paridade]` `similaridade_logradouro` com `resultado_completo = TRUE`: o R fazia
  `UPDATE output_db2 SET ... = COALESCE(..., 1)` **antes** do `LEFT JOIN`, então input sem correspondência
  saía `NA`; o "patch_merge" do Python moveu o `COALESCE` para a projeção **depois** do JOIN e passou a
  devolver `1.0` nessas linhas. O `pytest -m r_parity` não pegou porque os fixtures geocodificam 100% das
  linhas. Em 24/09 o R trocou o `UPDATE` pela projeção já com `CASE WHEN y.tempidgeocodebr IS NULL THEN
  NULL ELSE COALESCE(...) END` (mantém `NA`); a correção do Python ficou para os mantenedores do porte,
  via issue no GitHub — até ela ser mesclada, a paridade nesse ponto segue quebrada. **Por quê:** mover um
  `UPDATE` pré-JOIN para a projeção pós-JOIN muda o valor das linhas sem match; e fixture sem linha
  não encontrada é ponto cego do teste de paridade.

- `[LEARN:duckdb]` `SELECT ... FROM t WHERE cond USING SAMPLE n ROWS` → amostra **antes** do `WHERE` (devolve
  menos que n linhas); certo: `SELECT * FROM (SELECT ... WHERE cond) USING SAMPLE n ROWS`. **Por quê:** a
  cláusula de amostragem se aplica ao resultado do `FROM`; mordeu na montagem dos sintéticos de 21/11.
- `[LEARN:geocode]` Logradouro de input **sem tipo** (`PRESIDENTE KENNEDY`, `HADOCK LOBO`) quase nunca passa
  do nível CEP/bairro: 11,9% da `large_sample` (RJ+AL) e 96,7% desses ficam em `dc`/`db`. Ver comparação com o
  Geocenarios (`quality_reports/diagnoses/2026-11-21_comparacao-geocenarios.md`, lição 1). **Por quê:** o Jaro
  compara o logradouro inteiro, e a falta de "RUA "/"AVENIDA " derruba a similaridade abaixo de 0,85.
- `[LEARN:interpolacao]` A interpolação de número ausente (`da*`/`pa*`, média `1/|Δn|` sobre todos os números
  da rua) é o pior de 8 métodos em leave-one-out na tabela mais completa: mediana 34 m (P1) / 58 m (P2) vs 14 / 23 m
  da interpolação linear entre os vizinhos do mesmo lado (paridade), sem trava. Em ruas curvas a média cai dentro da
  curva (14–18 m do eixo). Ver `quality_reports/diagnoses/2026-11-22_interpolacao-numero-ausente.md`. **Por quê:**
  números distantes ainda pesam (`1/d` decai devagar) e a média de muitos pontos sai do traçado.
  Elevar o peso a `1/|Δn|³` (issue #36) já leva ~80% do ganho (17 / 29 m) por +15–30% de tempo na etapa isolada e
  nenhuma memória extra — a lentidão relatada na issue não se reproduz com o SQL atual. Varredura k = 2…11:
  platô nos internos a partir de k = 3, pontas/P0 melhoram até o nível do vizinho mais próximo; k = 4–5 equilibra;
  o tempo não depende de k. **Decisão (23/11):** adotado k = 4 nos dois pacotes (R e Python), não o M1n.
  **Confirmada pelo mantenedor (23/11) após o teste no CadÚnico 43,9 M** (relatório §3.1): W4 = 6,1 min, igual ao
  k = 1; M1n e M1n sem paridade = 7,0 min (+15%), mesma memória (32,8 GB). O M1n ganha só ~3,6 m de mediana
  (13,8 vs 17,4 m no P1) e o W4 fica a 16 m de mediana do M1n no CadÚnico. **Não reabrir o M1n** por precisão: o
  ganho não paga o tempo extra. Reavaliar só se o custo dos agregados do bracket cair (ex.: pré-cálculo no
  `padronizacao_cnefe`).
- `[LEARN:cnefe]` "Sinuosidade" calculada pelo percurso dos pontos **na ordem dos números** mede a desordem da
  numeração (números que vão e voltam numa rua reta), não a curva — 77% das ruas longas saíam "curvas". Errado:
  path/corda na ordem do número; certo: flecha p90 ÷ extensão em torno do eixo principal (PCA, sem pontos isolados),
  com a desordem como atributo separado. **Por quê:** o CNEFE tem muita numeração não monotônica.
- `[LEARN:desvio]` Nos casos interpolados, `desvio_metros` = média dos desvios dos pontos usados (mediana 6 m) e cobre
  só 3–8% dos erros reais do método atual. Não usar como incerteza da interpolação sem recalibrar.
- `[LEARN:desvio]` (01/12) `max(desvio_vizinho, c·dist(L,U)/2)` **não serve** para `da*/pa*`: no PBH, c = 6,95
  (calibrado em P1) cobre 78,9%, e o c que daria 95% no PBH é ~77 (erro não escala com o vão); 50–70% das linhas não
  têm L e U (fallback cobre 2–9%); custo ~3–6% no geocode. Não reabrir sem outra ideia (§7 do diagnóstico 2026-11-22).
- `[LEARN:desempate]` `desvio_metros` é chave de desempate em `trata_empates_geocode_duckdb.R` (ORDER BY
  contagem_cnefe DESC, desvio_metros, ...). Errado: tratar mudança no cálculo do desvio como só cosmética; certo:
  ela muda o ponto escolhido em empates (0,5% dos ids no CadÚnico 1 M) — portões de identidade com `resolver_empates = FALSE`.
- `[LEARN:duckdb]` `ASOF JOIN` contra a tabela nacional (50 M linhas) ordena a referência inteira a cada chamada
  (~70 s, 27 GB); mesmo filtrada, foi mais lenta que join + `GROUP BY` com `arg_max(...) FILTER (...)`, que dá a
  mesma resposta para vizinho inferior/superior.
- `[LEARN:python]` Chamar de `data/` a pasta de dados embutidos do pacote Python → usar
  `geocodebr/extdata/`. O padrão solto `data/` do `.gitignore` da raiz (linha 32, destinado ao
  sample de benchmark que não é commitado) casa com **qualquer** diretório `data` em qualquer
  nível, e o hatchling exclui do wheel os arquivos cobertos por regras do VCS: os samples
  ficariam de fora do commit e do wheel **sem nenhum erro ou aviso**. `extdata/` espelha
  `inst/extdata` do R e não colide (`git check-ignore` vazio); a igualdade entre as duas cópias
  é guardada por checksum em `tests/test_dados_exemplo.py`, pulado fora do checkout do monorepo
  (ex.: testes contra o wheel do PyPI). Acesso em Python sempre via `importlib.resources`
  (`caminho_dados_exemplo()`/`carregar_dados_exemplo()` em `geocodebr/datasets.py`), nunca path
  relativo. **Por quê:** a falha é duplamente silenciosa — o git não reclama de arquivo
  ignorado e o build não reclama de arquivo ausente; o único fator de risco é o nome da pasta.
- `[LEARN:interpolacao]` Regra "interpolar só dentro da faixa [mín, máx] do grupo" (sugestão 2 da #36): **não adotar**.
  Pré-registrada, simulação CNEFE ponderada para o CadÚnico: W4f +2,5–4,5 p.p. de erros > 500 m; W4f1/W4f5/W4fL também
  falham. Ajuda só quando a casa existe e o CEP/bairro está errado; piora com casa ausente do CNEFE e com digitação
  (77% das interpoladas do CadÚnico não têm o número exato em lugar nenhum). Relatório
  `quality_reports/diagnoses/2026-11-22_interpolacao-numero-ausente.md` §6. Não reabrir sem verdade independente.
- `[LEARN:duckdb]` `hash(x, 'tag')` com vários argumentos dá bits baixos correlacionados entre tags — sorteios
  "independentes" saem acoplados. Usar `hash(x::VARCHAR || 'tag')`. E `/` entre inteiros pode ser divisão
  inteira (e `k * int` estoura INT32): fazer cast para DOUBLE em fórmulas com números do CNEFE (há números ~5e8).
- `[LEARN:geocode]` Em da02/pa02/da04 a `localidade_encontrada` vem NULL (coluna livre); para saber a localidade
  do resultado, extrair de `endereco_encontrado`.

[LEARN:matching] `pn04`/`pa04`/`pl04` "é só descomentar em `all_possible_match_types`" → não é: o mapa de tabelas aponta para `municipio_logradouro_numero` / `municipio_logradouro`, que não existem no release do CNEFE (`download_cnefe()` falha). E estão desativadas de propósito: em 10 M do CadÚnico custam 34 s + 25 s + 11 s (as etapas mais caras do laço), resolvem ~2% das linhas e o ponto cai a 3,8–8,9 km (mediana) do centroide de CEP/bairro que a ordem atual devolve. Ver `quality_reports/diagnoses/2026-11-24_ordem-match-types.md`, "Lote 2".

[LEARN:dados] Cadastro de endereços da PBH (dados.pbh.gov.br, dataset `endereco-cadastro-tecnico-municipal`; o antigo `endereco` foi descontinuado) → o servidor recebe 403 (o firewall bloqueia o IP), inclusive em `ckan.pbh.gov.br`; baixar pelo Chrome do usuário. O CSV (EPSG 31983, CEP como `30170137.0`) faz o sniffer do DuckDB falhar → ler com `data.table::fread(colClasses = "character")`.
[LEARN:matching] Verdade PBH (29/11): a regra 2 de G (`pn02`/`pn03` antes de `pa01`/`pa02`) acerta em 90% das linhas decididas; a regra 1 (`da02`/`da03` antes de `pn01`/`pa01`) erra — salta para outra grafia da rua (G mais perto em só 13–31%). Ver `quality_reports/diagnoses/2026-11-24_ordem-match-types.md`, "Verdade da PBH".
- [LEARN:benchmark] "B é 16% mais rápida que A" (lote 1, 0,84) → não se repetiu no lote 3 (1,04, mesma rodada). Razões de tempo de um lote só não sustentam afirmação; repetir junto antes de citar.
- [LEARN:ordem] Antecipar `pn02` antes de `pa01` (ordens D, P, U) dobra o tempo de `pn02` (~15 → ~31 s em 10 M) e torna o `geocode()` ~19–22% mais lento (U 1,19 e P 1,22 em 10–15 rodadas) → é o custo da regra 2, que a verdade PBH mostrou correta (90% mais perto).
- [LEARN:ordem] testar ordens uma a uma (18 de 32,4 M válidas) → construir a matriz linha × etapa sem DELETE (`16a_matriz_bh.R`): qualquer ordem vira "primeira candidata na ordem" e reproduz a saída real com 0 diferenças; permite busca exaustiva (PD sobre 2^14 subconjuntos).
- [LEARN:verdade] "acerto = número existe na rua escolhida" premia todo salto para homônimo → medir cada candidata contra UMA casa-verdade por linha (única achada, ou a que bate CEP/bairro), e reportar as duas leituras (todas / só chave OK).
- [LEARN:ordem] dn04 adiantado: certo nos saltos de 100 m–1 km (mesma rua, CEP do CNEFE diferente; 10,5 mil × 0,4 mil em BH), cara ou coroa nos saltos > 1 km. Adiantar dn04 não custa tempo (C = A).
- [LEARN:ordem] "dn04 nos saltos > 1 km é cara ou coroa" (leitura "todas") → na leitura "chave" (verdade bate CEP/bairro do input) W1 erra muito mais que U nos saltos > 1 km (204 × 526 acertos em 833), com ou sem logradouro de confusão (RUA A, RUA 10…; 80% deles saltam > 1 km). Decisão 01/12: ordem U adotada nos dois pacotes, dn04 no fim (issue #127, branch match_sequence). Não reabrir sem nova verdade de campo.
- [LEARN:cnefe] "toda combinação (logradouro, cep, localidade) da tabela com número existe na tabela sem número" → falso no v0.5.0: faltam 240 (logr+cep+localidade) e 234 (logr+localidade); logr+cep fecha (0). Não apoiar argumento de correção nessa premissa (20_verifica_U_pacote.R, 01/12).
- [LEARN:rais] "movers" RAIS 2019 × 2023 = mudança de endereço → ~2/3 dos vínculos dos 100 maiores são artefato: na RAIS 2019 só 71% dos logradouros têm tipo (98,5% em 2023) e `RIO APODI` × `RUA RIO APODI` (Jaro 0,82) não passa no corte → dc/db em 2019, dn/da em 2023. Ver `quality_reports/diagnoses/2026-12-02_rais-movers-artefatos-geocode.md`.
- [LEARN:cep] "CEP do input contradiz dn04/da04 → rejeitar" → não adotar: em Contagem o CEP da RAIS aponta no CNEFE para outra rua (match usa CEP em 45–52% × ~88% em BH); ali o dn04/da04 está certo e o dc0x errado.
- [LEARN:geocode_reverso] recorte por município (bbox que contém o ponto) + `ddbs_buffer()` + `intersects` → um retângulo em volta dos pontos alargado em `dist_max` + `ST_DWithin()`, igual ao Python (25/12). O recorte sem alargar perdia o vizinho do outro lado do limite municipal; o buffer é um polígono de 32 lados (alcance real 99,5–100% de `dist_max`) e custava ~5 s contra 0,3 s no join de 10 mil pontos em SP. Carregar quase o CNEFE inteiro custa só ~0,3 s.
- [LEARN:geocode_reverso] distância em UTM 23S (EPSG:31983) para o país inteiro → metros por grau no GRS80, média dos dois pontos, com filtro exato em metros (26/12). A UTM aumentava `distancia_metros` em 0,2% na mediana, 5% a oeste de -60° e até 13% no Acre, e perdia endereços dentro de `dist_max` (246 pontos nos conjuntos de teste; 0 depois). `ST_Distance_Spheroid()` funciona (com `SET geometry_always_xy = true`, no DuckDB 1.5.3 e no 2.0; sem isso o 1.5.3 lê lat/lon e erra em silêncio, e o 2.0 dá erro) e acha os mesmos endereços, mas é até 5 vezes mais lenta: por isso a fórmula continua.
- [LEARN:duckdb] vizinho mais próximo com `ROW_NUMBER() … = 1` → `MIN({'distancia': …, 'linha': rowid})` + join de volta: no DuckDB 2.0.0, 100 mil pontos numa cidade caem de 25 para 7,5 s e de 3,7 para 0,4 GB, e o empate passa a ser determinístico (primeira linha do CNEFE).
- [LEARN:duckdb] Python com `duckdb` 1.x → `duckdb>=2.0.1` (26/12), que exige Python ≥ 3.11 (não há DuckDB 2.x para o 3.10). No 2.x, `con.execute(q).to_arrow_table()` emite um aviso em inglês a cada chamada: usar `con.sql(q).to_arrow_table()`. E `con.sql()`, `con.register()` e `con.create_function()` param com `ResourceInUseException` se o último `execute()` ainda tem linhas por ler (`fetchone()` deixa aberto; `fetchall()` não).
- [LEARN:performance] "o DuckDB 2.x resolve a piora do `geocode()` a cada chamada no Windows com heap legado" → não: 200 mil endereços, 3 chamadas seguidas, 70/115/168 s no 2.0.1 contra 80/166/217 s no 1.5.3. O limite de 4 threads (`_heap.py`) e o `_heap_patch` continuam necessários (26/12).
- [LEARN:sf] `st_bbox()` / `st_coordinates()` / `st_is_empty()` para ler as coordenadas do input do usuário → ler ponto a ponto da geometria (`vapply(…, as.numeric(p)[1:2])`) (26/12, issue #133). `st_bbox()` devolve o bbox guardado no objeto, `NA` ou desatualizado depois de `data.table::rbindlist()`; `st_coordinates()` troca coordenadas entre as linhas quando há pontos XY e XYZ juntos (saía endereço de outra cidade); `st_is_empty()` é `FALSE` num ponto com só uma das coordenadas (WKB, `sfheaders`).
