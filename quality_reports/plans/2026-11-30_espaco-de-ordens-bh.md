# Plano — espaço inteiro de ordens contra a verdade PBH (issue #127)

**Status:** APPROVED (pedido do usuário em 30/11: "try this and other alternatives … against the ground truth data set
of BH to compare performance and accuracy") · só medição; nenhum arquivo do pacote muda; nada é commitado.

## Ideia

O resultado de uma linha depende só de (a) quais etapas numeradas casariam com ela (conjunto de candidatas) e
(b) qual delas vem primeiro na ordem. O logradouro memoizado do Jaro é fixado em `pn01`, que precede `pn02`/`pn03` em
toda ordem válida; logo o conjunto de candidatas não depende da ordem. (Evidência: K reconstruída de B+G com 0 dif.)

Ordens válidas (dn01 primeiro; dn0k < da0k; pn0k < pa0k; pn01 < pn02, pn03): 32.432.400.

## Passos

1. `16a_matriz_bh.R` — roda o `geocode()` nas 320.977 linhas de BH com as 14 etapas numeradas, `update_input_db`
   neutralizado (sem DELETE) e `trata_empates_geocode_duckdb` envolvido para resolver empates **por etapa**. Grava a
   matriz linha × etapa (tipo, lat, lon, logradouro_encontrado). Candidatas inalcançáveis (da0k com dn0k; pa0k com
   pn0k) são descartadas.
2. **Portão:** a matriz + "primeira candidata na ordem" (cauda tirada de B, que não depende da ordem do bloco
   numerado) reproduz `pbh_cad_B/G/U.parquet` exatamente (tipo, ponto, logradouro). Falhou → para e reporta.
3. `16b_avalia_bh.R` — cada candidata (linha, etapa) passa pelo teste de existência de `15c_eval.R` (rua CNEFE → rua
   PBH; número do input na rua PBH a ≤ 500 m do ponto) → acerto (casa existe ali) e erro em metros.
4. Busca: programação dinâmica sobre subconjuntos (2^14) para a ordem ótima sob dois objetivos decomponíveis —
   (i) nº de acertos; (ii) erro médio com teto de 1.000 m (sem casa = 1.000 m). Mais: tabela de preferências par a
   par (quando s e t casam, qual acerta), e as ordens nomeadas (A, B, C, D, G, K, P, U, V) no mesmo placar.
   Bootstrap por rua para a estabilidade da ordem ótima.
5. Tempo: as 2–3 finalistas + A + B no 10 M, quadrado latino de 5 rodadas (mesma regra ±10% em ≥ 80%).
6. Relatório (seção nova), log, MEMORY se houver `[LEARN]`; rascunho da resposta só se a recomendação mudar.

## Limites

Uma cidade; ótimo em BH pode sobreajustar (daí bootstrap e preferências par a par); PBH incompleto conta como "sem
casa" para todas as ordens igualmente.
