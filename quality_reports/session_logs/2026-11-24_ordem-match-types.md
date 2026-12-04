# Log de sessão — ordem dos match types (issue #127) — 24/11/2026

**Objetivo:** medir tempo e resultado do `geocode()` com 5 ordens da escada (A atual; B dn01–dn03 antes;
C dn01–dn04 antes; D todo exato antes de interpolar; E determinístico antes de probabilístico) numa amostra
aleatória de 10 M do CadÚnico. Só mede; pacote intocado; nada commitado.
**Plano:** `quality_reports/plans/2026-11-24_ordem-match-types.md` (v2, após 2 revisores adversariais).

## Decisões
- Revisores: tempo por razão X/A por rodada em quadrado latino 5×5 (deriva de 8–18% entre rodadas idênticas no
  43M); log por etapa em toda rodada; sem regra numérica de aprovação; verdade de campo (H1 + H3) só depois do
  passo 3, com OK do usuário.
- Ordem trocada por override de `all_possible_match_types` no namespace (lido só em `geocode.R` e
  `tabelas_necessarias()`).

## Execução (24/11)
- Amostra 10 M ok (UF a ≤ 0,011 p.p. da base). 1 aquecimento + 25 rodadas 10 M + 5 rodadas 1 M: zero falhas.
- Portões passaram: sequência = pretendida; dn01 idêntico; conjunto que sai do bloco numerado idêntico; sem NaN/duplicata.
- Tempo geocode() (razão X/A mediana): B 0,84 (mais rápida pela regra), C 0,91, D 1,08, E 0,95 (sem diferença
  detectável). Só o laço (análise post hoc): B 0,81, C 0,88, D 1,26, E 0,91. `pn02` em D: 32 s contra 17 s.
- Resultado: número exato 39,2% (A) → 43,0% (B) → 44,9% (C) → 45,4% (D); E ≈ A. `→ dn04`: 35% a mais de 1 km,
  16,4% de empate. `da02 → dn03`: mediana 1,05 km.
- Figura (b) do plano (linhas por etapa) trocada: as 5 curvas se sobrepõem; no lugar, aproximado → exato por
  etapa de chegada e distância. Linhas × etapas ficaram em tabela no relatório.
- Não feito: rodadas opcionais em 43,9 M; validador de paleta (sem node); verdade de campo (H1 + H3) — proposta
  no relatório, aguardando OK.
- Relatório: `quality_reports/diagnoses/2026-11-24_ordem-match-types.md`.

## Lote 2 (24/11) — ordens F–T
- Pedido: rodar todas as sequências novas. F–P = reordenações; Q–T = com `pn04`/`pa04`/`pl04`.
- Usuário: `pn04`/`pa04`/`pl04` estão desativadas de propósito (alta chance de erro, custo) → Q–T tratadas só como
  medição, relatadas à parte.
- Achado: o pacote mapeia essas 3 etapas para tabelas não distribuídas no release (`download_cnefe()` falha);
  arnês usou `municipio_logradouro_numero_localidade` / `municipio_logradouro_localidade`.
- 80 rodadas 10 M + 15 de 1 M, zero falhas (o exit 1 do lote foi o `grep` final sem ocorrências). Portões F–P ok.
- Tempo: F–O sem diferença detectável; P mais lenta (1,19); Q–T 1,47–1,62 (laço 2,0–2,5×). B não foi repetida
  no lote 2 — "B mais rápida" (lote 1) não é comparável direto com K/M (≈ B no resultado).
- Resultado: número exato 41,8% (J, L) a 43,7% (O); K e M ≈ B (< 2 mil linhas de diferença); F difere de B em
  26,6 mil linhas. `→ pn04/pa04/pl04`: mediana 3,8 / 6,3 / 8,9 km do ponto de A.
- Figura nova `fig_ordem_c_ganho_risco.png` (`13f_figura2.R`); validador de paleta não rodado (sem node).
- Relatório atualizado (seção "Lote 2"). Nada commitado.

## Verdade simulada H1 + H3 (28/11) — plano aprovado
- Plano: `quality_reports/plans/2026-11-28_verdade-ordem-match-types.md` (v2). Ordens A, J, B, G.
- Revisão adversarial trocou o desenho: uma população pareada (X removido do cache, homônimo H mantido; mesma
  saída pontuada contra X = mundo H3 e contra H = mundo H1) em vez de dois geradores separados; mistura por
  `posicao` descartada (não identificável); saída principal = curva Δ(π), sem razão com IC.
- Execução (28/11): 20 mil pares (10 mil por classe), 17 mil com erro de digitação; 10 rodadas, 0 falhas;
  6 portões OK. J = B = G na classe 2; J = A na classe 3; com erro de digitação só G muda.
- Empate π* (> 500 m): 0,58 (classe 2), 0,64 (classe 3); reponderado pela distância real A → B (post hoc):
  0,70 e 0,64. Ordem nova melhor que A se < ~60–70% das linhas afetadas forem lacunas do CNEFE. π real: não medido
  (precisa de verdade externa, p.ex. PBH).
- Figura `fig_ordem_d_verdade.png` (`14d_figura.R`); validador de paleta não rodado (sem node). Nada commitado.

## Verdade PBH (Belo Horizonte) para as duas regras de G (29/11) — plano aprovado
- Plano: `quality_reports/plans/2026-11-29_pbh-verdade-regras-G.md` (v2). Arquivo PBH: `data_bh/enderecos_bh.csv`
  (764.083 endereços, EPSG 31983; copiado pelo usuário — o servidor recebe 403 da PBH).
- Revisão adversarial trocou o desenho: em vez de ligar o input ao PBH por nome exato único na cidade (é a própria
  regra de G sem chave, viesado a favor de G), teste de existência simétrico — o número existe na rua de B (perto
  do ponto de B) e/ou na rua de G? Ruas CNEFE → PBH por cruzamento espacial, sem string. Saída principal: parcelas
  só-B / só-G / ambos / nenhum e π̂ = só-B / (só-B + só-G). Cortados: ligação fuzzy, teste 2, A vs B.
- Execução (29/11): B e G nas 320.977 linhas de BH (7–9 s cada); pacote = A em 1.000 linhas; 6 portões OK.
  1.922 linhas divergem: regra 1 = 707 (sempre outra grafia de rua), regra 2 = 1.201 (sempre a mesma rua, memo).
- Resultado: regra 2 acerta — G mais perto em 90% (IC 87–92), erro mediano 9 m vs 92 m, π̂ = 0,02. Regra 1 erra —
  G mais perto em 13% (da03; IC 6–26) e 31% (da02, 41 ruas: poder insuficiente), erro mediano ~290 m vs 11–18 m.
  Robusto a "a confimar" e a raio de 1 km. Implicação: B + regra 2 sem regra 1 (mais próxima já medida: P; não testada
  contra a PBH).
- Figura `fig_ordem_e_pbh.png` (`15d_figura.R`); validador de paleta não rodado (sem node). `data_bh/` (132 MB) segue
  fora do `.gitignore` — pendente de OK do usuário. Nada commitado.

### 30/11 — ordem U e resposta à issue
- Ordem U (B + regra 2) rodada nos três benchmarks. Simulação: U = G. PBH: U mais perto em 90,1%. 10 M: 43,50% de
  número exato e tempo 1,15× A (mais lenta; `pn02` dobra). B no lote 3: 1,04× A, então o 0,84 do lote 1 não se repetiu.
- Rascunho de resposta à #127 em `quality_reports/diagnoses/2026-11-30_resposta-issue-127.md` (não postado; `gh`
  sem autenticação).
- Lote 4 (rodadas 26–30) repetiu o tempo: U 1,23× A (1,19 em 10 rodadas, 8 acima de 1,10); B 1,04. Rascunho da
  resposta atualizado para 1,19 / +23 s.
- 30/11: ordem V (sugestão do usuário) derivada de B+G (portão: reconstrói K com 0 dif.); 12,8 mil linhas ≠ B em 10M; BH 50% (IC 31–58), sub-potência.
- 30/11: 43,9 M (rodadas 31-35, 0 falhas): B 1,03 vs A; U 1,17 vs A (3/5) e 1,13 vs B (5/5, mais lenta que B); portões OK; U vs B 233 mil linhas.
- 30/11: busca no espaço inteiro de ordens (matriz BH, portão 0 dif. em B/G/U); robusto = exato(1-3) antes de interpolar (U); dn04 adiantado (W1) depende da leitura da verdade. Tempo de W1 no 10 M rodando (lote 5).
- 01/12: lote 5 (10M, rodadas 41-45, 0 falhas): C = A/B; U 1,21 e W1 1,15 vs A (5/5) — W1 custa o mesmo que U. Em aberto: U ou W1 (dn04).
- 01/12: dn04 x logradouro de confusão (17_dn04_confusao.R): confusão = 12% das linhas novas de dn04 em W1, 80% saltam >1 km; em BH (chave) W1 erra mais que U em todo salto >1 km, com ou sem flag. Ganho de W1 só em saltos <1 km.
- 01/12: usuário confirmou U (dn04 no fim). Rascunho da resposta à #127 atualizado: 43,9 M, seção 4 (espaço de ordens BH, leitura chave), dn04 × confusão; números conferidos com saidas/pbh_ordens_placar_chave.csv. Não postado.
- 01/12: seção 3 da resposta reescrita para U contra a atual (19_pbh_U_vs_atual.R): 93% mais perto, erro mediano 102 → 9 m; matriz/verdade movidas da seção 4 para a 3.
- 01/12: usuário postou a resposta à #127 (ipea/geocodebr) propondo U, com edições próprias no texto. Prometido na issue: subir o relatório 2026-11-24_ordem-match-types.md. Pendente: implementar U em R (all_possible_match_types) e Python (match_types.py) com paridade; data_bh/ no .gitignore.
- 01/12: branch match_sequence criada de origin/main (eb3d724, k=4 mesclado). Plano quality_reports/plans/2026-12-01_match-sequence-U.md (DRAFT v2, após revisão adversarial: teste dos 17 tipos, V2 instrumentado, Rscript sem callr, guarda de paridade da ordem em Python, relatório em commit separado).
- 01/12: plano v3 após 4 revisões em paralelo (R, Python, verificação, processo): sem bloqueio no código; ajustes em higiene de commit, NEWS (só números vs A), V1 em 1M todas as colunas, V2 instrumentado + anti-join, CI python-check com utils.R.
- 01/12: plano v3 APROVADO; .gitignore com /data_bh/ e /cadgeo_novo.parquet. Início da implementação de U.
- 01/12: V1 OK (pacote sem override = U do benchmark, 1 M, todas as colunas). V2a OK (pa01 14.266 / pa02 10.268 ids, 0 fora). V2b FALHOU: premissa de dados falsa (240/234 combinações); comentários corrigidos — o pulo do Jaro não depende dela.
- 01/12: devtools::test (lib do scratchpad): após corrigir o novo teste de ordem (pn02/pn03 não precisam vir antes de da01), test-utils passa. Única falha restante: test-download_cnefe.R:76 (pasta de cache personalizada nesta máquina; não relacionada). 17 tipo_resultado no small_sample inalterado. Python: sem interpretador nesta máquina — pytest pulado, fica para o CI. R CMD check: antes do merge.
