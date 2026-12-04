# Plano — adotar a ordem U no laço do `geocode()` (issue #127)

**Status:** APPROVED (01/12, com data_bh/ e cadgeo_novo.parquet no .gitignore) — v3 (após 5 revisões adversariais: 1 + 4 lentes) · 2026-12-01 · branch `match_sequence`, criada de
`origin/main` `eb3d724` (já com o IDW k = 4; código de `r-package/R` e `python-package/geocodebr` idêntico ao
`8971172`, onde os benchmarks de U rodaram). Nada é commitado sem `/commit`.

## Objetivo

Trocar a ordem das 14 etapas com número em `geocode()`, nos dois pacotes, com output idêntico entre R e Python:

```
atual: dn01 da01 pn01 pa01 dn02 da02 pn02 pa02 dn03 da03 pn03 pa03 dn04 da04
U:     dn01 dn02 dn03 da01 pn01 pn02 pn03 pa01 da02 pa02 da03 pa03 dn04 da04
```

As 11 etapas sem número (`dl01 … dm01`) vêm depois e não mudam. Evidência e decisão:
`quality_reports/diagnoses/2026-11-24_ordem-match-types.md`; resposta já postada na issue #127.

**O que as revisões confirmaram (sem bloqueio no código):** a mudança só altera "qual etapa vence primeiro". As
tabelas `unique_logr_*` continuam criadas pelas mesmas etapas (`pn01`, `pn03`); os descartes de tabela continuam
seguros; a invariante `dn0k` < `da0k`, `pn0k` < `pa0k` vale; laço, pulo do Jaro, descarte de tabelas e saída antecipada
são equivalentes em R e Python, então não há divergência que só apareça em U.

## Mudanças de código (commit 1)

**R (`r-package/`)**
1. `R/utils.R` — `all_possible_match_types`: bloco numerado na ordem U, comentário curto apontando a issue #127 e o
   relatório. O bloco comentado "2nd best viable sequence" fica como está.
2. `R/utils.R:515-527` e `R/match_weighted_cases_probabilistic.R:28-30` — reescrever a justificativa do pulo do Jaro em
   `pa01`–`pa03` (hoje: "`pn0k` é a etapa imediatamente anterior", falso em U). Novo argumento: `pn0k` continua antes
   de `pa0k`; uma linha cujo logradouro foi escolhido só em `pn02`/`pn03` (similaridade > 0,90 numa chave mais curta)
   não casa em `pa01`/`pa02`, porque esse logradouro com o CEP e o bairro do input já teria sido candidato de `pn01`
   (> 0,85). Declarar a premissa de dados: toda combinação (logradouro, cep, bairro) da tabela com número existe na
   tabela sem número, idem (logradouro, bairro). Código da guarda não muda.
3. `NEWS.md` (0.7.0.9000, "Mudanças pequenas"), pt-BR, só números medidos contra a ordem atual:
   - nova ordem: número exato com CEP ou bairro (inclusive por similaridade) antes de qualquer interpolação;
   - efeito: mais resultados com número exato (39 % → 43,5 % numa base administrativa de 44 M de endereços, o
     CadÚnico); cerca de 4 % dos resultados mudam de coordenada;
   - validação: contra o cadastro de endereços da Prefeitura de Belo Horizonte, a ordem nova fica mais perto da casa
     verdadeira em 93 % das linhas que mudam;
   - custo: `geocode()` ~15–20 % mais lento no R (≈ +1 min por 44 M de endereços), concentrado na busca
     probabilística;
   - link para a issue #127.
4. `tests/testthat/test-utils.R` — teste que fixa a ordem (vetor numerado = U) e as invariantes (`dn0k` < `da0k`;
   `pn0k` < `pa0k`; `pn01` < `pn02`, `pn03`; `dn02`/`dn03`/`pn02`/`pn03` antes de qualquer `da`/`pa`; `dn04` depois de
   toda interpolação com chave). `tests/testthat/test-geocode.R:49` (17 `tipo_resultado` no `small_sample`): conferir
   sob U; se mudar, gravar o conjunto esperado (não só a contagem) com a razão.

**Python (`python-package/`)**
5. `geocodebr/match_types.py` — `ALL_POSSIBLE_MATCH_TYPES` na ordem U; comentários de `MATCH_TYPES_JARO_REDUNDANTE`
   e `:66-68` espelhando o R.
6. Teste novo de paridade da ordem: lê `all_possible_match_types` de `r-package/R/utils.R` e exige igualdade com
   `ALL_POSSIBLE_MATCH_TYPES`. Parser robusto: remover `#.*$` de cada linha antes; casar
   `^all_possible_match_types <- c\(` (MULTILINE) até o primeiro `)`; extrair `"([a-z]{2}\d{2})"`; exigir 25 itens sem
   duplicata; `skip` sem `r-package/` (padrão `SEM_CHECKOUT_R` de `tests/test_dados_exemplo.py:47-50`). As invariantes
   ficam só no teste do R.
7. `tests/test_matching.py:411-428` — nome/comentário na ordem nova, e versão ligada à ordem: depois de `pa02`
   (`ALL_POSSIBLE_MATCH_TYPES[i+1:]`) a tabela `municipio_logradouro_numero_cep_localidade` não é mais necessária.
   `tests/test_regression_news_port.py:326-355`: docstring do pulo do Jaro atualizada.
8. `CHANGELOG.md` — "[Não publicado] / Alterado": a nova ordem, o efeito e a validação, **sem** número de tempo
   (medido só no R), dizendo que é a mesma ordem do pacote R.
9. `.github/workflows/python-check.yaml` — acrescentar `r-package/R/utils.R` aos `paths`, para o teste do item 6
   rodar também num PR que mexa só na ordem do R.

**Documentação do projeto**
10. `CLAUDE.md` — Etapa 4: trocar "em ordem fixa, da mais precisa para a menos precisa" (falso já hoje) pela ordem U e
    a regra; reescrever a frase do pulo do Jaro ("`pn0k` imediatamente anterior"). `MEMORY.md`: `[LEARN:ordem]` com a
    decisão (U; `dn04` no fim por homônimos sem checagem de CEP/bairro).
    Sem mudança: `precision_section.R`, vinheta `geocode.qmd`, README, `DESCRIPTION`/`codemeta.json` (listam
    categorias, não a ordem; nenhuma versão muda). Scripts em `tests/tests_rafa/` citam a ordem antiga, mas estão fora
    do build.

## Relatório prometido na issue (commit 2, mesma branch)

11. Versionar `quality_reports/diagnoses/2026-11-24_ordem-match-types.md`, plano e log da sessão, os scripts de
    `quality_reports/comparisons/2026-11-22_interpolacao/` que o relatório cita (`12*`–`19*`, incluindo `13h`) e todo
    `saidas/*` citado (`ordem*_*.txt/csv`, `pbh_*`, `dn04_confusao.txt`, `fig_ordem_A_U.png`). Antes: conferir que
    nenhuma saída da PBH traz endereço linha a linha. Parquets e bases ficam fora.

## Higiene do commit (bloqueio da revisão de processo)

A árvore de trabalho tem mudanças alheias: `MEMORY.md` já com ~25 linhas de `[LEARN]` da interpolação não commitadas,
`r-package/geocodebr.Rproj`, `tests/tests_rafa/benchmark_reg_adm.R`, diagnóstico/log de 22/11, scripts
`2026-11-21_geocenarios/`, `data_bh/` (132 MB) e `cadgeo_novo.parquet` (2,4 GB, **não** ignorado: o `.gitignore` tem
`.parquet`, não `*.parquet`).
- Stage só por caminho explícito; em `MEMORY.md`, só os hunks deste trabalho (`git add -p`).
- Portão: `git diff --cached --name-only` igual à lista do commit, antes de cada commit.
- **Precisa do seu OK:** acrescentar ao `.gitignore` `data_bh/` e `/cadgeo_novo.parquet` (ou `*.parquet`).

## Verificação (resultado real reportado; pulado = pulado)

Rodadas em R via `Rscript` com `stopifnot(!geocodebr:::usar_callr())` e com o vetor do namespace **sem override**
igual a `c(U, FIM)` (o `13b_run.R` não serve: ele exige a ordem A).

- **V1 — equivalência com o benchmark (1 M, todas as colunas):** script novo com a mesma chamada do benchmark 1 M
  (`resultado_completo = TRUE`, `resolver_empates = TRUE`, `cache = TRUE`, input `ORDER BY id`, mesmo `00_config`),
  contra `ordem_1M_U.parquet`: mesma contagem e ordem de ids; `tipo_resultado`, `empate`, `contagem_cnefe`,
  `cep_encontrado`, `localidade_encontrada`, `endereco_encontrado` iguais com `IS NOT DISTINCT FROM`; `lat`, `lon`,
  `desvio_metros` dentro de 1e-9.
- **V2 — premissa do pulo do Jaro, no mesmo processo do V1:** envolver `reference_match_fun_by_match_type` no namespace
  (como o `13b`, sem editar o pacote); gravar os ids com `similaridade_logradouro` não nula depois de `pn01` e de
  `pn02`, e os ids inseridos por `pa01`/`pa02`. Exigir `pa01` e `pa02` com > 0 linhas, ids de `pa01` ⊂ conjunto
  pós-`pn01`, ids de `pa02` ⊂ conjunto pós-`pn02`. Mais o anti-join nos parquets v0.5.0 (esperado 0 linhas):
  (logradouro, cep, bairro) da tabela com número que falta na `municipio_logradouro_cep_localidade`; idem
  (logradouro, bairro) contra `municipio_logradouro_localidade`.
- **V3 — R:** `devtools::test("r-package")`; `R CMD check --as-cran` via `/r-package-check r-package` antes do merge.
- **V4 — Python:** `uv run pytest -q -m "not r_parity"` (inclui o teste do item 6).
- **V5 — paridade:** `uv run pytest -m r_parity -q` se rodar aqui; se não, pulado, e fica com o `python-parity.yaml`
  no PR. Comparação Python × R no CadÚnico de BH (321 mil linhas), obrigatória se o cache do Python existir;
  senão, reportada como pulada.
- Memória: sem afirmação. Se o 10 M for rodado (opcional), comparar o pico com as linhas de A em
  `saidas/ordem_tempo.csv`.

## Fora do escopo

Reativar `pn04`/`pa04`/`pl04`; mudar as 11 etapas sem número; otimizar o custo de `pn02`; empate de similaridade por
arredondamento `NUMERIC(5,3)` (teórico, apontado pela revisão, já existe hoje); commit/PR (só com `/commit`).
