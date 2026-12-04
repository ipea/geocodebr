# Ordem dos match types (issue #127) — benchmark em 10 M do CadÚnico

**Data:** 24/11/2026 · **Plano:** `quality_reports/plans/2026-11-24_ordem-match-types.md` (v2, dois revisores adversariais)
**Escopo:** só medição. Nenhum arquivo do pacote foi alterado; nada commitado.
**Scripts:** `quality_reports/comparisons/2026-11-22_interpolacao/13a`–`13d`; saída completa em `saidas/ordem_resultados.txt`.

## Resumo

- **Passar `dn02` e `dn03` para antes da interpolação (ordem B) tira 3,75 p.p. das linhas de "número aproximado"
  e as leva a "número exato"** (39,2% → 43,0%), e o `geocode()` ficou mais rápido: razão de tempo 0,84
  (abaixo de 0,90 em 4 de 5 rodadas).
- **Incluir também `dn04` (ordem C) rende mais 1,94 p.p., mas é o ganho de maior risco:** nessas linhas o novo
  ponto fica a mais de 1 km do ponto atual em 35% dos casos, e 16% delas empatam (mediana de 6,5 km entre os
  dois pontos quando há empate).
- **A sugestão completa da issue (ordem D) acrescenta 0,53 p.p. a C** e é a única ordem com laço mais lento
  (razão 1,26 no laço; `pn02` passa de 17 s para 32 s). Também muda 23 mil linhas de aproximado para aproximado,
  com mediana de 1,2 km.
- **Este benchmark não diz qual ponto está certo.** A distância entre o ponto de A e o de X mede o tamanho da
  mudança, não o erro. Para decidir sobre `dn04` (e sobre `da02 → dn03`) é preciso verdade de campo — ver
  "Próximo passo".

## Desenho

Amostra: 10.000.000 de linhas do CadÚnico 12/2023 (as de menor `hash(id || 'ordem127')`); participação por UF a
no máximo 0,011 p.p. da base de 43,9 M; número ausente em 24,75% (24,77% na base).

Só o bloco numerado muda; as 11 etapas finais (`dl*`, `pl*`, `dc*`, `db01`, `dm01`) ficam no lugar.

| | Bloco numerado | Papel |
|---|---|---|
| **A** | `dn01 da01 pn01 pa01 · dn02 da02 pn02 pa02 · dn03 da03 pn03 pa03 · dn04 da04` | atual |
| **B** | `dn01 dn02 dn03 · da01 pn01 pa01 · da02 pn02 pa02 · da03 pn03 pa03 · dn04 da04` | exato antes, só com CEP ou bairro na chave |
| **C** | `dn01 dn02 dn03 dn04 · da01 pn01 pa01 · da02 pn02 pa02 · da03 pn03 pa03 · da04` | todo determinístico exato antes |
| **D** | `dn01–dn04 · pn01–pn03 · da01–da04 · pa01–pa03` | sugestão completa da issue |
| **E** | `dn01 da01 dn02 da02 dn03 da03 dn04 da04 · pn01 pa01 pn02 pa02 pn03 pa03` | alternativa comentada em `utils.R`; não trata a #127 |

Tempo: 1 rodada de aquecimento descartada + 5 rodadas × 5 ordens em quadrado latino, cada rodada num processo
`Rscript` novo, `resultado_completo = FALSE`, `resolver_empates = TRUE`. Regra fixada antes de rodar: X é "mais
lenta/rápida" só se a razão X/A sair de ±10% em pelo menos 4 das 5 rodadas. As 31 rodadas terminaram sem falha.

## Portões (todos passaram)

- Sequência de etapas registrada = sequência pretendida, em todas as rodadas.
- 10.000.000 de linhas e de ids distintos em cada ordem; nenhuma coordenada `NaN`/`Inf`; nenhuma linha sem resultado.
- Toda linha `dn01` em A é `dn01` nas outras quatro ordens (0 diferenças).
- O conjunto de linhas que sai do bloco numerado é idêntico (0 diferenças), e nenhuma linha fora do bloco muda
  de tipo ou de ponto. **A ordem só redistribui linhas dentro do bloco numerado; a taxa de match não muda.**

## Tempo e memória

Segundos do `geocode()` ponta a ponta, 10 M:

| Ordem | Mediana (s) | Mín–máx | Razão X/A (mediana) | Rodadas fora de ±10% | Veredito (regra pré-fixada) |
|---|---|---|---|---|---|
| A | 144,2 | 130,8–164,4 | 1 | — | referência |
| B | 123,8 | 119,6–138,7 | 0,84 | 4 abaixo | mais rápida |
| C | 127,3 | 121,5–132,4 | 0,91 | 2 abaixo | sem diferença detectável |
| D | 151,2 | 138,6–171,4 | 1,08 | 2 acima | sem diferença detectável |
| E | 131,7 | 113,4–168,8 | 0,95 | 2 abaixo, 1 acima | sem diferença detectável |

O laço de matching é menos da metade do tempo total (≈ 60 de ≈ 140 s); o resto (padronização, leitura, merge)
não depende da ordem e variou de 60 a 90 s entre rodadas. Olhando só o laço (análise acrescentada depois, não
prevista na regra): B 0,81 · C 0,88 · D 1,26 · E 0,91.

![Tempo do laço](../comparisons/2026-11-22_interpolacao/saidas/fig_ordem_a_tempo.png)

Por etapa (medianas; tabela completa em `saidas/ordem_etapas_resumo.csv`):

- O custo do laço está nas etapas probabilísticas com Jaro: `pn02` leva 15–17 s em A, B, C e E e **32 s em D**
  (em D ela recebe 5,7 M de linhas, contra 5,3 M em A, e roda antes de qualquer interpolação).
- As etapas `dn*` custam ~1 s cada onde quer que estejam. Antecipá-las reduz o que chega às etapas caras:
  a soma de linhas × etapas no bloco numerado cai de 83,2 M (A) para 80,7 M (B), 79,5 M (C), 80,7 M (D), 79,2 M (E).
- Memória: o pico do processo é o mesmo em todas (20,2–21,0 GB). O que muda é por quanto tempo as duas tabelas
  numeradas ficam vivas juntas: em A e B o working set só sobe para ~19 GB em `da03`; em C, D e E sobe em
  `dn04`/`da03` e fica ali por 9 a 11 etapas.

Ressalva: o registro de cada tabela de referência é cobrado da primeira etapa que a usa (por isso `dn04` custa
3,7–4,1 s em C e D e 0,6–1,0 s em A, B e E).

## Resultado

Distribuição por família de precisão (% das 10 M linhas):

| Família | A | B | C | D | E |
|---|---|---|---|---|---|
| Número exato (`dn*`, `pn*`) | 39,22 | 42,97 | 44,91 | 45,43 | 39,26 |
| Número aproximado (`da*`, `pa*`) | 20,95 | 17,19 | 15,26 | 14,73 | 20,91 |
| Logradouro (`dl*`, `pl*`) | 12,52 | 12,52 | 12,52 | 12,52 | 12,52 |
| CEP / bairro / município | 27,32 | 27,32 | 27,32 | 27,32 | 27,32 |

Em relação às linhas hoje interpoladas, deixam de sê-lo 17,9% (B), 27,2% (C) e 29,7% (D). A issue mediu 10,7%
em outra base.

Linhas cujo resultado muda em relação a A (tipo diferente ou ponto a mais de 1 m):

| Ordem | Linhas | % das 10 M | Distância mediana | p90 | > 500 m | > 1 km |
|---|---|---|---|---|---|---|
| B | 377.263 | 3,77 | 158 m | 944 m | 20,3% | 9,4% |
| C | 574.956 | 5,75 | 206 m | 3,6 km | 29,2% | 18,4% |
| D | 650.557 | 6,51 | 209 m | 3,7 km | 29,4% | 18,7% |
| E | 76.062 | 0,76 | 868 m | 12,9 km | 62,0% | 47,1% |

Número aproximado em A que vira exato, por etapa de chegada (as três primeiras linhas valem para toda ordem que
inclui a etapa):

| Chega em | Chave do match exato | Linhas | Mediana | > 500 m | > 1 km | Empate na chegada* |
|---|---|---|---|---|---|---|
| `dn02` (B, C, D) | logradouro + número + CEP | 262.575 | 152 m | 17,2% | 6,5% | 1,4% |
| `dn03` (B, C, D) | logradouro + número + bairro | 112.531 | 174 m | 27,0% | 15,9% | 1,0% |
| `dn04` (C, D) | logradouro + número, só município | 193.717 | 390 m | 45,3% | 34,6% | 16,4% |
| `pn02` (D) | idem `dn02`, logradouro por Jaro | 39.014 | 140 m | 15,0% | 5,6% | 0,8% |
| `pn03` (D) | idem `dn03`, logradouro por Jaro | 13.790 | 128 m | 18,3% | 8,0% | 0,6% |

\* subamostra de 1 M com `resultado_completo = TRUE`.

![Ganho por etapa de chegada](../comparisons/2026-11-22_interpolacao/saidas/fig_ordem_b_ganho.png)

Leitura por classe:

- **`da01 → dn02` (254 mil) e `da01 → dn03` (84 mil):** o grosso de B. Medianas de 147 m e 113 m, 5–6% a mais
  de 1 km. É a ordem de grandeza do erro da própria interpolação, o que é coerente com "mesma casa, CEP ou
  bairro digitado diferente".
- **`da02 → dn03` (22 mil):** aqui o CEP do input bate com o logradouro, mas o número exato só existe no mesmo
  bairro com outro CEP. Mediana de 1,05 km, 53% a mais de 1 km. É a parte de B que merece desconfiança.
- **`→ dn04` (194 mil):** 35% a mais de 1 km e 16,4% de empate (8,9% nas mesmas linhas em A). Com empate, a
  mediana entre os dois pontos é 6,5 km; sem empate, 281 m. É o perfil esperado de homônimos no município.
- **D além de C:** 53 mil linhas `pa01 → pn02/pn03` com distâncias pequenas (mediana ~140 m), mas também 23 mil
  linhas que continuam aproximadas e mudam de ponto (`pa* → da*`, mediana 1,2 km, 54% a mais de 1 km): a
  interpolação no logradouro original passa a ganhar da interpolação no logradouro corrigido por Jaro.
- **E:** quase não muda a distribuição, mas 18,7 mil linhas saem de exato probabilístico (`pn*`) para
  aproximado determinístico (`da*`), e as mudanças são as mais distantes (47% a mais de 1 km). Não resolve a
  #127 e não traz ganho de tempo detectável.

## O que este benchmark não mostra

1. **Qual ponto está certo.** Não há verdade de campo no CadÚnico. Uma mudança de 150 m é compatível tanto com
   ganho quanto com perda pequena; uma de 5 km é ou um CEP errado corrigido ou um homônimo.
2. **Efeito em 43,9 M.** As duas rodadas opcionais na base inteira não foram feitas. Em 10 M a memória do
   input pesa pouco; o tempo extra das duas tabelas vivas pode pesar mais em escala.
3. **Tempo no Python.** Só o R foi medido. Qualquer ordem adotada tem de ser espelhada em
   `python-package/geocodebr/match_types.py` no mesmo PR, com `pytest -m r_parity`.
4. A figura não passou pelo validador de paleta do `/dataviz` (exige `node`, que não está instalado). As cores
   são as da paleta padrão já usada nos relatórios anteriores.

## Próximo passo (proposta — não executado)

Como 20% (B) a 29% (C, D) das linhas alteradas se movem mais de 500 m, o plano previa voltar com um desenho de
verdade de campo antes de qualquer decisão. Proposta, sobre a simulação já existente no CNEFE (`12c_sim_cnefe.R`):

- **H1 (ganho):** a casa existe no CNEFE e o input chega com CEP ou bairro trocado. Mede quanto `dn02`/`dn03`/`dn04`
  acertam contra `da01`.
- **H3 (risco):** a casa é removida na sua própria chave e um homônimo permanece em outro lugar do município.
  Mede quão longe `dn03`/`dn04` mandam o endereço, contra a interpolação.
- Requisitos já levantados na revisão: regra de remoção declarada por tabela; sobreamostrar alvos em que o
  número existe em outro lugar; ponto de equilíbrio por classe (mesmo CEP / mesmo bairro / só município). A
  simulação usa nomes de logradouro exatos, então não ordena D contra C nem E contra A.

O que os dados daqui já sustentam sem a simulação: B é barata e a maior parte do seu efeito tem perfil de ganho;
`dn04` antecipado é onde está o risco; D custa tempo e E não ajuda.

---

## Lote 2 (24/11) — ordens F a T

Pedido: rodar de novo com todas as sequências discutidas depois do lote 1. Mesma amostra de 10 M, mesmo arnês,
5 rodadas (11–15) em quadrado latino cíclico com A + 15 ordens novas; 80 rodadas de 10 M e 15 de 1 M, zero falhas.
As ordens estão em `13b_run.R` (`ORDENS` e `COMPLETAS`); a análise é `13e_compara2.R`, que relê também o lote 1.

**Cuidado ao comparar os lotes.** A rodou mais rápido no lote 2 (107–140 s) do que no lote 1 (131–164 s), e B–E
não foram repetidas. A razão X/A é sempre dentro da mesma rodada, mas "B é 16% mais rápida" e "K não difere de A"
vêm de lotes diferentes — e K e M dão praticamente o mesmo resultado de B (ver abaixo). Para afirmar que B é mais
rápida que K/M seria preciso rodá-las juntas.

### F–P: reordenações puras das 25 etapas

Portões: todos passaram nas 11 ordens (10 M linhas e ids, sem coordenada inválida, `dn01` idêntico, conjunto que
sai do bloco numerado idêntico, nada muda fora do bloco). Logradouro (12,52%) e CEP/bairro/município (27,32%)
não se movem em nenhuma: reordenar as etapas existentes não tira linha da cauda.

| Ordem | Número exato % | Aproximado % | Linhas que mudam | Mediana (m) | % > 1 km | Linhas > 1 km | Razão de tempo X/A | Veredito de tempo |
|---|---|---|---|---|---|---|---|---|
| A (atual) | 39,22 | 20,95 | — | — | — | — | 1 | — |
| B (lote 1) | 42,97 | 17,19 | 377.263 | 158 | 9,4 | 35 mil | 0,84 | mais rápida |
| F | 42,87 | 17,29 | 403.913 | 170 | 10,9 | 44 mil | 1,00 | sem diferença |
| G | 43,37 | 16,79 | 453.921 | 165 | 10,3 | 47 mil | 1,02 | sem diferença |
| H | 42,86 | 17,30 | 436.144 | 192 | 15,3 | 67 mil | 1,02 | sem diferença |
| I | 42,95 | 17,21 | 415.486 | 178 | 12,5 | 52 mil | 1,03 | sem diferença |
| J | 41,84 | 18,32 | 263.677 | 153 | 6,6 | 17 mil | 0,98 | sem diferença |
| K | 42,97 | 17,20 | 378.955 | 160 | 9,7 | 37 mil | 0,99 | sem diferença |
| L | 41,81 | 18,35 | 297.874 | 173 | 9,5 | 28 mil | 0,98 | sem diferença |
| M | 42,97 | 17,19 | 375.313 | 158 | 9,3 | 35 mil | 0,99 | sem diferença |
| N | 42,90 | 17,26 | 395.444 | 167 | 10,6 | 42 mil | 0,97 | sem diferença |
| O | 43,65 | 16,51 | 447.126 | 176 | 13,3 | 59 mil | 1,05 | sem diferença |
| P | 43,50 | 16,66 | 444.409 | 162 | 10,0 | 44 mil | 1,19 | mais lenta |

Pico de memória entre 19,9 e 20,9 GB em todas. Empate (1 M): 5,57% a 5,71% no total, contra 5,57% em A.

Leitura:

- **K e M ≈ B.** Diferem de B em 1.692 e 1.950 linhas de 10 M. Mover `da02`/`da03` para depois de `pa01` (K) ou
  `pn01` para logo depois de `dn01` (M) quase não altera o resultado.
- **F (hierarquia estrita d > p, n > a) custa em relação a B.** Mesmo ganho em número exato (−0,1 p.p.), mas 26.650
  linhas diferentes de B, e nelas a distância é grande (mediana 497 m, 32% a mais de 1 km): 17.066 linhas trocam
  uma interpolação por outra (`pa01 → da02`/`da03`, mediana 595 m) e 9.584 saem de número exato para aproximado
  (`pn01 → da02`/`da03`). É o efeito de preferir "determinístico com menos chave" a "probabilístico com CEP + bairro".
- **J é a mais conservadora:** só antecipa `dn02`. 262.575 linhas de aproximado para exato, mediana 152 m, 6,5% a
  mais de 1 km. Entrega 70% do ganho de B com metade das linhas a mais de 1 km.
- **G e P ganham ~0,5 p.p. sobre B** antecipando `pn02`/`pn03`, com perfil de distância parecido com o de B. P paga
  em tempo (`pn02` passa de 14 s para 28 s); G não.
- **O (dn04 antes do nível 3) e H/I (dn04 antes do probabilístico)** aumentam as linhas a mais de 1 km sem ganho
  proporcional — mesma leitura do lote 1 sobre `dn04` antecipado.

Figura: `saidas/fig_ordem_c_ganho_risco.png` (ganho em número exato × linhas deslocadas a mais de 1 km, B–P).

### Q–T: só medição — etapas `pn04` / `pa04` / `pl04`

Estas ordens **não são candidatas**. As três etapas estão desativadas no pacote de propósito (alta chance de
resultado errado e custo); o lote mede esses dois pontos. Q = B + `pn04 pa04` logo depois de `da04`; R = B com as
duas depois de `dl04`; S = R + `pl04`; T = bloco de F com a cauda de S.

Nota de arnês: o pacote mapeia as três etapas para `municipio_logradouro_numero` / `municipio_logradouro`, tabelas
que **não são distribuídas** no release do CNEFE (o `download_cnefe()` falha). Para medir, o arnês as apontou para
`municipio_logradouro_numero_localidade` e `municipio_logradouro_localidade`. Ligar essas etapas no pacote exigiria
resolver isso nos dois pacotes.

| | Q | R | S | T |
|---|---|---|---|---|
| Razão de tempo X/A (5 de 5 rodadas acima de 1,10) | 1,47 | 1,52 | 1,62 | 1,61 |
| Razão só do laço | 2,04 | 2,12 | 2,50 | 2,36 |
| Linhas resolvidas pelas etapas novas | 144.045 | 143.148 | 206.699 | 206.699 |
| CEP/bairro/município % (A: 27,32) | 25,89 | 25,89 | 25,25 | 25,25 |

- **Custo:** `pn04` ≈ 34 s, `pa04` ≈ 25 s, `pl04` ≈ 11 s — as duas primeiras são as etapas mais caras de todo o
  laço (a mais cara hoje é `pn02`, 13–15 s). Para resolver ~1,4% das linhas (2,1% com `pl04`).
- **Onde o ponto novo cai, em relação ao ponto que A devolve (centroide de CEP ou de bairro):**

| Transição A → X | Linhas | Mediana | p90 | % > 1 km |
|---|---|---|---|---|
| CEP/bairro/município → `pn04` | 47.521 | 3,8 km | 15,6 km | 79,8 |
| CEP/bairro/município → `pa04` | 95.627 | 6,3 km | 22,4 km | 91,5 |
| CEP/bairro/município → `pl04` | 63.551 | 8,9 km | 39,2 km | 96,0 |

  Para comparação, `da01 → dn02` em B tem mediana de 147 m e 6% a mais de 1 km. Um ponto a vários quilômetros do
  centroide do próprio CEP do input é sinal forte de logradouro homônimo — mas é um indicador, não uma medida de
  erro: o CEP do input também pode estar errado, e não há verdade de campo.
- Pelos dois critérios (custo medido, risco indicado), o lote é coerente com a decisão de manter as três desativadas.

### O que o lote 2 não muda

Continua sem verdade de campo: as distâncias dizem quanto o ponto muda, não qual está certo. A proposta de
simulação H1 + H3 segue valendo, e agora com candidatas mais bem delimitadas: J, B (≈ K ≈ M) e G.

---

## Verdade simulada (H1 + H3) — ordens A, J, B, G (28/11)

Plano aprovado: `quality_reports/plans/2026-11-28_verdade-ordem-match-types.md` (v2, depois de revisão
adversarial). Scripts `14a_sim_ordem.R` (pares e cache de rascunho), `14b_run.R` (ordem × variante),
`14c_eval.R` (portões, métricas, Δ(π)), `14d_figura.R`. Portões em `saidas/ordem_verdade_portoes.txt`; números em
`saidas/o14_resultados.txt`, `o14_metricas.csv`, `o14_delta_resumo.csv`, `o14_delta_pi.csv`, `o14_reponderado.csv`.

### Desenho

Os dois mundos que explicam uma linha que muda de ordem:

- **H1:** a casa existe no CNEFE e o CEP ou o bairro do input está errado. A ordem nova acerta; A interpola no
  trecho errado.
- **H3:** a casa falta no CNEFE na sua própria chave, e o mesmo logradouro + número existe em outro CEP ou bairro
  (homônimo). A interpola perto do lugar certo; a ordem nova pula para o homônimo.

**Uma população pareada, duas verdades.** Pega-se um registro X do CNEFE cujo (logradouro, número) aparece
exatamente uma outra vez no município (H):

- **classe 2:** mesmo CEP, outro bairro (é o caso de `dn02`);
- **classe 3:** mesmo bairro, outro CEP (é o caso de `dn03`).

X sai de um cache de rascunho só na sua própria chave, e o input é a chave de X. A mesma saída é pontuada contra X
(mundo H3) e contra H (mundo H1). Assim Δ(π) = (1 − π)·Δ_H1 + π·Δ_H3 vale exatamente sobre as mesmas linhas, sendo
π a parcela de lacunas do CNEFE.

Filtros:

- o segmento de X tem pelo menos 2 outros números, para que A interpole de fato;
- um homônimo só, para não haver desempate;
- um alvo por (município, logradouro);
- 10 mil pares por classe, mais 200 linhas de controle.

Variante com **erro de digitação** no logradouro: uma letra da última palavra trocada. Ela é mantida só se:

- a similaridade de Jaro com o nome verdadeiro for > 0,90;
- o nome verdadeiro for o mais próximo dentro de (CEP, bairro);
- o nome com erro não existir no município;
- a rua não for "de confusão".

Sobram 8.455 linhas na classe 2 e 8.542 na classe 3.

Remoção de X por tabela:

- **chave-1** (`numero_cep_localidade`): apaga a linha de X;
- **chave-3** (`numero_localidade`): na classe 2, apaga o grupo de X; na classe 3, o grupo vira o ponto de H, uma
  aproximação declarada que nenhuma linha usou (todas resolvem antes);
- tabelas sem número: intactas.

### Portões — todos passaram

1. Sequência registrada = pretendida em todas as rodadas. O pacote sem override, no cache normal, é idêntico à
   ordem A no cache de rascunho nas 200 linhas de controle.
2. Controle: todas as ordens devolvem `dn01` a < 1 m da verdade (800/800).
3. Cache de rascunho:
   - a chave-1 perdeu exatamente 20.000 linhas, e nenhum X ficou;
   - todos os 20.000 H continuam lá;
   - a chave-3 perdeu exatamente 10.000 linhas (classe 2);
   - os 10.000 grupos da classe 3 têm o ponto de H.
4. Nenhuma linha devolve o registro removido.
5. Linhas = input, ids únicos, sem NaN.
6. Linhas que mudam em relação a A:
   - classe 2: 100% em J, B e G;
   - classe 3: 100% em B e G, e 66 linhas em J (só coordenada, sem mudar o tipo);
   - nome com erro: só G muda (100%).
   - Com nome com erro, A = J = B em 500 linhas.

### Como cada ordem resolve (confirma o traçado do código)

- **Nome exato, classe 2:** A → `da01`; J, B e G → `dn02`.
- **Nome exato, classe 3:** A e J → `da01`; B e G → `dn03`. **J é idêntica a A na classe 3.**
- **Nome com erro:** A, J e B → `pa01`; G → `pn02` (classe 2) ou `pn03` (classe 3). **G é a única que muda com
  erro de digitação, e faz com o nome aproximado o mesmo que B faz com o nome exato.**

### Erro nos dois mundos (% de linhas com erro > 500 m)

| Classe | Nome | Ordem | H1: verdade = H | H3: verdade = X |
|---|---|---|---|---|
| 2 (mesmo CEP) | exato | A | 49,8 | 12,5 |
| 2 | exato | J = B = G | 0,0 | 48,7 |
| 3 (mesmo bairro) | exato | A = J | 17,8 | 6,8 |
| 3 | exato | B = G | 0,0 | 16,6 |
| 2 | com erro | A = J = B | 46,0 | 11,9 |
| 2 | com erro | G | 0,0 | 45,0 |
| 3 | com erro | A = J = B | 16,2 | 6,4 |
| 3 | com erro | G | 0,0 | 15,2 |

Os dois mundos são espelho um do outro: a distância X–H é o erro de quem escolheu o lado errado. A assimetria vem de
um só lugar. **A interpolação de A também erra quando a casa falta** (12,5% acima de 500 m na classe 2, 6,8% na 3),
enquanto a ordem nova acerta em cheio no mundo H1.

### Ponto de empate π\* — a ordem nova é melhor que A se menos de π\* das linhas afetadas forem lacunas do CNEFE

| Classe | Ordens | π\* (> 500 m) | π\* (> 1 km) | π\* (erro médio truncado em 2 km) | Reponderado pela distância real (post hoc) |
|---|---|---|---|---|---|
| 2 — nome exato | J, B, G | 0,58 | 0,56 | 0,58 | 0,70 (IC 0,68–0,72) |
| 3 — nome exato | B, G (J = A) | 0,64 | 0,64 | 0,67 | 0,64 (IC 0,63–0,66) |
| 2 — nome com erro | G | 0,58 | 0,56 | 0,58 | 0,69 (IC 0,67–0,70) |
| 3 — nome com erro | G | 0,65 | 0,64 | 0,68 | 0,64 (IC 0,62–0,66) |

Leituras do bootstrap: na grade de π, a ordem nova é melhor que A com IC 95% inteiro abaixo de 0 até π = 0,55
(classe 2) e 0,60 (classe 3). É pior a partir de 0,60 e 0,70. As três métricas concordam em sinal e quase em valor.

**Reponderação (post hoc, não pré-registrada).** Os homônimos simulados da classe 2 ficam mais longe de X (mediana de
462 m) do que as mudanças reais `da01 → dn02` no CadÚnico (mediana de 147 m). Por isso as linhas foram reponderadas
para a distribuição real da distância A → B, nas faixas ≤ 100 m / 100–500 m / 500 m–1 km / > 1 km. Com homônimos
mais próximos, o ponto de empate sobe na classe 2: perto da mesma casa, a ordem nova ganha nos dois mundos.

Isso acontece porque, quando o homônimo está a < 50 m, a ordem nova erra menos **nos dois mundos**: −7,5 p.p. A
interpolação de A erra mais que a distância entre os dois registros.

![Δ(π)](../comparisons/2026-11-22_interpolacao/saidas/fig_ordem_d_verdade.png)

### O que isto diz e o que não diz

- **Diz:** com nome exato, J, B e G só perdem para A se **mais de 56–70%** das linhas afetadas forem casas que
  faltam no CNEFE, e não chave errada no input. A faixa depende da classe e da ponderação. G aplica a mesma troca às
  linhas com erro de digitação, com o mesmo ponto de empate.
- **Não diz qual é o π real.** Este é o número que decide, e ele precisa vir de fora. Candidato natural: o conjunto
  da PBH (verdade de campo), quando o arquivo chegar. Antecipar o número exato tem chance de valer a pena se for
  plausível que, no CadÚnico, CEP/bairro errado seja mais comum que casa faltando no CNEFE.
- **Simplificações:**
  - um homônimo só, sem desempate;
  - chave errada só do tipo "outro CEP/bairro que a rua de fato tem";
  - classes 1 e 4 fora (todas as quatro ordens tratam igual a classe 4);
  - nada aqui mede tempo (ver lotes 1–2).
- **Escolha entre as candidatas, com o que se tem:**
  - J só difere de A na classe 2;
  - B acrescenta a classe 3 com o mesmo perfil de troca;
  - G acrescenta as linhas com erro de digitação, de novo com o mesmo perfil.

  Não há ganho "de graça" em nenhuma: todas trocam acerto em H1 por erro em H3, e na mesma proporção.

---

## Verdade da PBH (Belo Horizonte) — as duas regras de G (29/11)

Plano aprovado: `quality_reports/plans/2026-11-29_pbh-verdade-regras-G.md` (v2, depois de revisão adversarial).
Scripts:

- `15a_pbh_prep.R`: cadastro da PBH e cruzamento de ruas CNEFE → PBH;
- `15b_run_bh.R`: roda as ordens;
- `15c_eval.R`: classificação, portões e métricas;
- `15d_figura.R`: figura.

Portões em `saidas/pbh_portoes.txt`; números em `saidas/pbh_resultados.txt`, `pbh_celulas.csv` e
`pbh_conferencia.csv`.

### Pergunta e desenho

G difere de B por duas regras:

- **Regra 1:** `da02`/`da03` antes de `pn01`/`pa01`. O nome exato sob uma chave mais frouxa vence o nome parecido na
  chave do input.
- **Regra 2:** `pn02`/`pn03` antes de `pa01`/`pa02`. O número exato fora do CEP/bairro vence a interpolação na chave do
  input.

**Verdade.** Cadastro técnico de endereços da PBH (`data_bh/enderecos_bh.csv`, 764.083 registros, coordenadas
independentes do CNEFE). Ficam 547.719 registros válidos, sem "Número Inválido" e sem `EXISTENCIA_NUM_LOCAL = "Não"`.

**Input.** As 320.977 linhas do CadÚnico de BH, rodadas nas ordens B e G (`resultado_completo = TRUE`). Assim a
mistura real de chave errada e lacuna do CNEFE já está no dado.

**Teste de existência simétrico.** O input nunca é ligado ao PBH: ligar por nome exato único na cidade seria aplicar a
própria regra de G sem chave, com viés a favor de G (revisão adversarial). Em vez disso, para cada lado (B e G):

1. pega-se a rua escolhida;
2. ela é levada à rua da PBH por cruzamento **espacial** — sem comparar texto: 99,6% dos pontos do CNEFE em BH têm um
   registro da PBH a ≤ 30 m, mediana de 5,2 m;
3. procura-se o número do input nessa rua, a ≤ 500 m do ponto do lado.

Cada linha cai em uma classe:

- **só-B:** a casa só existe onde B procurou;
- **só-G:** a casa só existe onde G procurou;
- **ambos-mesma:** os dois lados acham a mesma casa, e vence quem cai mais perto;
- **ambos-distintas:** ambiguidade real;
- **nenhum:** a casa não foi achada em nenhum lado.

### Portões — todos passaram

1. Sequência registrada = pretendida; o pacote sem override é idêntico à ordem A em 1.000 linhas.
2. Linhas = input, ids únicos, sem NaN.
3. Ruas mapeadas: 100% do lado de B e ≥ 99,7% do lado de G, nas três células.
4. Consulta impossível por rua não mapeada: ≤ 0,3%.
5. Conferência manual: 20 linhas por célula em `pbh_conferencia.csv`.
6. Piso de ruído PBH × CNEFE nas linhas `dn01`: mediana de 7,6 m, p90 de 19 m.

### Onde as ordens divergem

São 1.922 de 320.977 linhas (0,6%):

- **Regra 1:** 707 linhas. G sempre escolhe **outra** rua (outra grafia). São 332 em `da02`, em 41 ruas, e 375 em
  `da03`, em 72 ruas.
- **Regra 2:** 1.201 linhas, em 573 ruas. G sempre fica na **mesma** rua que B: o logradouro memoizado na primeira
  etapa probabilística é reusado, e G acha o número exato fora do CEP/bairro do input. A célula "busca nova" ficou
  vazia.
- 14 linhas com diferença só por empate ficam fora.

### Resultado

| Célula | Linhas | só-B | só-G | ambos-mesma | nenhum | π̂ = só-B/(só-B+só-G) | G mais perto (IC 95%) | Erro mediano B / G | > 500 m B / G |
|---|---|---|---|---|---|---|---|---|---|
| Regra 1, `da02` | 332 (41 ruas) | 94 | 46 | 127 | 65 | 0,67 | **31%** (13–44) — poder insuficiente | 18 m / 297 m | 16,5% / 26,6% |
| Regra 1, `da03` | 375 (72 ruas) | 162 | 24 | 105 | 78 | 0,87 | **13%** (6–26) | 11 m / 282 m | 3,1% / 26,5% |
| Regra 2 | 1.201 (573 ruas) | 2 | 92 | 850 | 256 | 0,02 | **90%** (87–92) | 92 m / 9 m | 8,8% / 0,2% |

"G mais perto" e os erros valem sobre as linhas decididas (a casa foi achada e os dois erros diferem): 267, 291 e 944.

![Verdade PBH](../comparisons/2026-11-22_interpolacao/saidas/fig_ordem_e_pbh.png)

**As duas sensibilidades pré-registradas não mudam nada:**

- sem os registros "a confimar": G mais perto em 31%, 12% e 90%;
- raio de 1.000 m: 31%, 14% e 90%.

Os π̂ da regra 1 caem para 0,86 e 0,83 no raio de 1.000 m. Isso acontece porque o lado G passa a achar a mesma casa de
B: em boa parte dos casos as duas grafias do CNEFE são a mesma rua física.

**Plausibilidade.** Nas linhas só-G, o CEP ou o bairro do input difere do registro achado em 50% (regra 1, `da02`), 83%
(regra 1, `da03`) e 61% (regra 2) dos casos. O resto aponta lacunas de grafia ou de cadastro, não de chave.

### Leitura

- **A regra 2 acerta.** Em 90% das linhas decididas o ponto de G cai mais perto da casa: erro mediano de 9 m, contra
  92 m da interpolação de B. Na prática, o número existe na mesma rua, logo além do CEP ou do bairro informado. Cair
  no número exato vence interpolar dentro da chave. O π̂ de 0,02 fica muito abaixo de qualquer ponto de empate da
  simulação, onde π\* ficava entre 0,58 e 0,70.
- **A regra 1 erra.**
  - O padrão típico: o input traz uma grafia (`RUA DA LIBERDADE`, `RUA CONDE DEU`). O CNEFE grafa a rua local de outro
    jeito (`RUA LIBERDADE`, `RUA CONDE D EU`) e tem a grafia exata do input em outro bairro ou CEP.
  - B fica na rua local pelo nome parecido e acerta (erro mediano de 11–18 m). G salta para a grafia exata (erro
    mediano de 280–300 m, às vezes km).
  - Em `da03`, G fica mais perto em só 13% das linhas.
  - `da02` tem 41 ruas, abaixo do mínimo de 50 do plano, então não há veredito formal. A direção e o IC (13–44%)
    coincidem com `da03`.
- **Implicação para a escolha da ordem (decisão do mantenedor):** em BH, o melhor seria **B com a regra 2 e sem a
  regra 1**:
  - `pn02`/`pn03` antes de `pa01`/`pa02`;
  - `da02`/`da03` continuam depois de `pn01`/`pa01`.

  Nenhuma das ordens já medidas é exatamente isso. A mais próxima é P (`dn01 dn02 dn03 da01 pn01 pn02 pn03 da02 da03
  pa01 pa02 pa03 dn04 da04`), que ficou 1,19× mais lenta no lote 2. Essa ordem ainda não foi testada contra esta
  verdade.

### O que isto não diz

- **Uma cidade só.** BH é uma capital bem endereçada, e a grafia do CNEFE de BH pode ser mais (ou menos) consistente
  que a de outras cidades.
- **A completude da PBH é suposta.** As linhas "nenhum" (20–21% em todas as células) limitam esse viés, mas não o
  eliminam.
- **Só o efeito das regras dentro de BH.** Nada aqui mede tempo, e o efeito nacional não foi medido. No 10M nacional, a
  regra 2 afeta cerca de 50 mil linhas e a regra 1 cerca de 26 mil.

---

## Ordem U = B + regra 2 (30/11) — os três benchmarks

Pedido: criar a ordem que fica só com a regra 2 de G, sem a regra 1. Ela é a única que satisfaz as duas restrições
da seção PBH:

`U = dn01 dn02 dn03 da01 pn01 pn02 pn03 pa01 da02 pa02 da03 pa03 dn04 da04` (+ as 11 etapas finais)

Diferença de P: em U, `da02`/`da03` continuam depois de `pa01`.

**10 M do CadÚnico (lote 3, rodadas 21–25: A, B, G, P e U na mesma rodada, em quadrado latino; 26 rodadas, zero
falhas).**

- Portões: todos passaram (10 M de linhas e ids, sem coordenada inválida, `dn01` idêntico, nada muda fora do bloco).
- Resultado: número exato 43,50%, aproximado 16,66% — iguais a P. 430.496 linhas mudam em relação a A, com mediana de
  155 m; 19,7% a mais de 500 m e 9,0% a mais de 1 km (39 mil linhas).

Tempo (`saidas/ordem3_tempo.csv`):

| Ordem | Mediana (s) | Razão X/A | Razão só do laço X/A | Razão X/B | Rodadas X/B > 1,10 |
|---|---|---|---|---|---|
| A | 137,6 | 1 | 1 | 0,96 | 1 |
| B | 143,7 | 1,04 | 1,06 | 1 | — |
| G | 138,5 | 1,01 | 1,10 | 1,01 | 0 |
| P | 166,6 | 1,20 | 1,41 | 1,18 | 4 |
| U | 159,5 | **1,15** | 1,40 | 1,15 | 4 |

- **U é mais lenta** pela regra pré-fixada (4 de 5 rodadas acima de 1,10, contra A e contra B). A causa é a mesma de
  P: `pn02` roda antes de `pa01`, recebe 5,63 M de linhas em vez de 4,97 M e leva 30,7 s em vez de 15,4 s.
- **B não repetiu o ganho de tempo do lote 1** (0,84 lá, 1,04 aqui). Juntando os lotes, o veredito de B passa a "sem
  diferença detectável". O ganho de 0,84 do lote 1 não deve ser citado sozinho.

**Simulação no CNEFE.** U dá saída idêntica a G nas duas variantes (mesmos `tipo_resultado` e coordenadas). A
simulação só exercita `dn02`/`dn03` e, com erro de digitação, `pn02`/`pn03`; a regra 1 nunca entra. Então U herda os
π\* de G (tabela acima).

**Verdade PBH (`15c_eval.R U`; `saidas/pbh_*_U.*`).**

- U difere de B em 1.330 linhas de BH: 1.329 são regra 2 (589 ruas; sempre a mesma rua) e 1 é empate. A célula
  `pn02`/`pn03` → `da02`/`da03` ficou vazia.
- Classes: só-B 2, só-U 104, ambos-mesma 953, ambos-distintas 1, nenhum 269; π̂ = 0,019.
- U fica mais perto em **90,1%** (IC 87,4–92,5) das 1.059 linhas decididas. Erro mediano: B 91 m, U 9 m. Acima de
  500 m: 9,0% e 0,2%.
- Sensibilidades: 90,1% sem "a confimar" e 90,1% no raio de 1 km.
- Por construção, U não tem as 707 linhas da regra 1, onde G errava.

**Leitura.** U é a única ordem medida que tem o lado bom de G sem o lado ruim. O preço é ~15% de tempo no `geocode()`
(+22 s por 10 M), concentrado em `pn02`. A escolha entre U e B (ou G, que custa o mesmo que A mas carrega a regra 1)
é do mantenedor. Rascunho de resposta à issue: `2026-11-30_resposta-issue-127.md`.

![Ganho × risco, com U](../comparisons/2026-11-22_interpolacao/saidas/fig_ordem_c_ganho_risco.png)

### Lote 4 (30/11) — repetição do tempo

Mesmas cinco ordens, rodadas 26–30, rotação deslocada, uma rodada de aquecimento descartada; 26 rodadas, zero falhas.
O resultado do lote 3 se repete:

| Ordem | Razão X/A lote 3 | Razão X/A lote 4 | Lotes 3+4 (10 rodadas) | Rodadas > 1,10 | Só o laço (3+4) |
|---|---|---|---|---|---|
| B | 1,04 | 1,04 | 1,04 | 2 (e 2 < 0,90) | 1,06 |
| G | 1,01 | 0,99 | 1,01 | 2 | 1,08 |
| P | 1,20 | 1,26 | 1,22 | 10 | 1,48 |
| U | 1,15 | 1,23 | **1,19** | 8 | 1,44 |

U fica ~19% mais lenta que A (mediana de 158 s contra 135 s, +23 s por 10 M). B não difere de A; o 0,84 do lote 1
fica isolado. Com os três lotes juntos, B tem razão de 0,96 em 15 rodadas, "sem diferença detectável".

## Ordem V (sugerida em 30/11) — derivada, sem rodar

`V = dn01 dn02 dn03 · da01 pn01 · da02 pa01 · pn02 da03 · pa02 pn03 · pa03 · dn04 da04` = B com duas trocas
adjacentes: `da02` antes de `pa01`, e `da03` antes de `pa02`/`pn03`. É uma versão branda da regra 1 (o `da` só passa à
frente do `pa`, não do `pn`) e não tem a regra 2.

Como as etapas são joins determinísticos, V sai exatamente de B e G: V = G nas linhas (B = `pa01` e G = `da02`) ou
(B ∈ {`pa02`,`pn03`} e G = `da03`), senão V = B. Portão: a mesma regra reconstrói K a partir de B e G com 0 diferenças
em 10 M linhas (tipo e ponto). Script: `comparisons/2026-11-22_interpolacao/13h_ordem_V_derivada.R`; BH via
`15c_eval.R V` (o portão 1a "FALHA" ali é esperado: V não foi rodada, foi derivada).

- 10 M: só 12.837 linhas mudam contra B (11.419 `pa01`→`da02`; 1.418 `pa02`→`da03`; nenhuma `pn03`→`da03`).
  Mediana de deslocamento 769 m, 43,5% a mais de 1 km. Número exato 42,97% (= B).
- BH (verdade PBH, V contra B): `da02` 197 linhas / 32 ruas, 157 decididas, V mais perto em 50% (IC 31–58); erro
  mediano 139 → 279 m; > 500 m 28,0% → 22,3%. `da03`: 20 linhas / 9 ruas. Ambas abaixo de 50 ruas: sem veredito.
- Tempo: não medido. `pn02` não muda de posição, então a expectativa é tempo de B (não verificado).

Leitura: V é quase B (0,13% das linhas), e o que muda é cara-ou-coroa em BH. Não traz o ganho da regra 2, que é o
que separa U de B.

## Base inteira do CadÚnico, 43,9 M (30/11) — A, B, G, P, U

Rodadas 31–35 em quadrado latino (piloto A na rodada 0 = aquecimento), 25 execuções, 0 falhas. Script de análise:
`comparisons/2026-11-22_interpolacao/13g_compara_43M.R`; saída `saidas/ordem43_resultados.txt`.

**Tempo** (mediana de 5 rodadas; razão na mesma rodada):

| Ordem | `geocode()` (s) | vs A | rodadas > 1,10 vs A | vs B | rodadas > 1,10 vs B | só o laço vs A | pico (GB) |
|---|---|---|---|---|---|---|---|
| A | 352 | 1 | — | 0,97 | 0 | 1 | 32,9 |
| B | 365 | 1,03 | 0 | 1 | — | 1,00 | 32,9 |
| G | 393 | 1,04 | 2 | 1,04 | 1 | 1,06 | 33,2 |
| P | 418 | 1,16 | 3 | 1,14 | **5** | 1,42 | 32,7 |
| U | 414 | 1,17 | 3 | 1,13 | **5** | 1,43 | 32,7 |

Pela regra fixada (fora de ±10% em ≥ 80% das rodadas), U e P ficam "sem diferença detectável" contra A (a rodada 31 de
A foi lenta, 457 s, e puxa razões para baixo), mas são **mais lentas que B em 5 de 5 rodadas**. O custo é o mesmo do
10 M: `pn02` passa de ~33 s para ~65 s (entra com 24,7 M linhas em vez de 21,8 M) e `pn03` de ~15 s para ~38 s.
U custa ~+49 s por 43,9 M de endereços contra B.

**Resultado** — portões todos OK em todas as ordens: 43.882.020 linhas e ids, 0 coordenada inválida, `dn01`
idêntico, nada muda fora do bloco numerado.

| | A | B | G | P | U |
|---|---|---|---|---|---|
| Número exato | 39,22% | 42,96% | 43,37% | 43,49% | 43,49% |
| Número aproximado | 20,94% | 17,20% | 16,79% | 16,67% | 16,67% |
| Linhas que mudam vs A | — | 1,65 M (3,8%) | 1,99 M | 1,95 M | 1,89 M (4,3%) |
| Mediana do deslocamento / > 1 km | — | 158 m / 9,4% | 165 m / 10,3% | 162 m / 9,9% | 155 m / 9,0% |

U contra B: 232.703 linhas diferem, mediana de 138 m, 6,3% a mais de 1 km. Tudo na mesma proporção do 10 M (B tira
17,9% das interpoladas para número exato; U mais 0,5 p.p.). Leitura: o 43,9 M confirma o 10 M; nenhuma surpresa de
escala.

## Todas as ordens válidas contra a verdade PBH (30/11)

Plano: `plans/2026-11-30_espaco-de-ordens-bh.md`. Scripts `16a_matriz_bh.R`, `16b_portao_matriz.R`,
`16c_avalia_ordens_bh.R` (em `comparisons/2026-11-22_interpolacao/`).

**Método.** O resultado de uma linha só depende de quais etapas numeradas casariam com ela e de qual delas vem
primeiro (o logradouro do Jaro é memoizado em `pn01`, que precede `pn02`/`pn03` em toda ordem válida). Rodei as 14
etapas nas 320.977 linhas de BH sem apagar as encontradas (`update_input_db` neutralizado; empates resolvidos por
etapa) → matriz linha × etapa com o ponto de cada candidata. Candidatas inalcançáveis (`da0k` quando `dn0k` casa;
`pa0k` quando `pn0k` casa — dão NaN) saem. Com a matriz, qualquer ordem vira "primeira candidata na ordem".
Há 32.432.400 ordens válidas (`dn01` primeiro; `dn0k` < `da0k`; `pn0k` < `pa0k`; `pn01` < `pn02`, `pn03`).

**Portão:** a matriz reproduz B, G e U reais em todas as 306.428 linhas de BH resolvidas no bloco numerado — 0
diferenças de tipo, ponto e logradouro (`saidas/pbh_matriz_portao.txt`).

**Verdade por linha.** Cada candidata passa pelo teste de existência do 15c (rua CNEFE → rua PBH; casa PBH com o
número do input a ≤ 500 m). A linha ganha uma casa-verdade se (T1) só uma casa distinta é achada entre todas as
candidatas, ou (T2) há homônimos e exatamente um bate CEP/bairro do input; toda candidata é medida contra ela.
235.474 linhas têm verdade; 68.462 sem casa e 2.492 homônimos não resolvidos ficam fora. Duas leituras, limites
opostos do viés:
- **todas** (T1+T2). Em 8.343 linhas a única casa achada não bate a chave do input; aí a verdade cai no salto por
  falta de alternativa (favorece `dn04`).
- **chave**: só as linhas cuja casa-verdade bate CEP ou bairro do input (227.131). Favorece quem respeita a chave.

(Uma primeira versão, "acerto = o número existe na rua escolhida", foi descartada: dava acerto a todo salto para
homônimo.)

**Placar** (acerto = ponto a ≤ 100 m da casa-verdade; `saidas/pbh_ordens_placar*.csv`):

| Ordem | acerto (todas) | > 500 m (todas) | acerto (chave) | > 500 m (chave) |
|---|---|---|---|---|
| A (atual) | 90,91% | 2,21% | 92,12% | 1,31% |
| B | 95,03% | 1,27% | 96,21% | 0,41% |
| C (B + `dn04` antes) | 96,08% | 0,81% | 96,49% | 0,52% |
| D (sugestão da issue) | 96,24% | 0,80% | 96,64% | 0,51% |
| G | 95,06% | 1,28% | 96,24% | 0,42% |
| U (proposta) | 95,21% | 1,23% | 96,39% | **0,37%** |
| V | 95,01% | 1,27% | 96,19% | 0,41% |
| W1 = `dn01 dn02 dn03 pn01 pn02 pn03 dn04 · da01 pa01 da02 pa02 da03 pa03 da04` | 96,28% | 0,76% | **96,69%** | 0,46% |
| W3 = W1 com `dn04` no fim | 95,21% | 1,23% | 96,39% | 0,37% (= U) |
| ótima por PD (cada leitura) | 96,36% | 0,75% | 96,64–96,78% | 0,36–0,45% |

**Estabilidade** (bootstrap por rua, 100 réplicas da ótima): nenhuma ordem ótima única — a mais frequente aparece em
8% das réplicas. O que é estável:
- **número exato com chave 1–3 (`dn` e `pn`) antes de toda interpolação**: estável nas duas leituras (≥ 98% das
  réplicas em "chave"; ≥ 76% em "todas", o pior par sendo `pn02` × `da01`). U e W3 já fazem isso e têm o mesmo
  placar (o par `da01`/`pn01` quase nunca compete).
- **`dn04` antes da interpolação**: 100% das réplicas em "todas", 18–100% em "chave". Ou seja, depende de como se
  trata o caso "só o homônimo existe no PBH".
- Dentro da interpolação, a ordem entre chaves é instável (ganhos de poucas dezenas de linhas).

**`dn04` por distância do salto** (contra a primeira interpolação candidata, verdade com chave OK): salto de
100 m–1 km — `dn04` mais perto em 10.522 linhas, interpolação em 400 (mesma rua, CEP/bairro do CNEFE diferente do
input); salto > 1 km — 935 contra 827, cara ou coroa. O risco de homônimo existe, mas em BH é minoria frente ao
ganho na mesma rua.

**Leitura.** A parte robusta da busca confirma U (regra "número exato antes de interpolar", incluindo `pn02`/`pn03`).
A pergunta aberta é `dn04`: adiantá-lo (W1) melhora o acerto a ≤ 100 m nas duas leituras (+0,3 a +1,1 p.p. sobre U),
mas na leitura "chave" piora a cauda > 500 m (0,37% → 0,46%), por causa dos saltos longos.

### Lote 5 (30/11–01/12) — tempo de W1 no 10 M, com A, B, C, U

Rodadas 41–45, quadrado latino, 0 falhas (`13i_lote5.R`, `saidas/ordem5_resultados.txt`).

| Ordem | mediana (s) | vs A | > 1,10 vs A | vs B | > 1,10 vs B | só o laço vs A | veredito |
|---|---|---|---|---|---|---|---|
| A | 115 | 1 | — | 0,98 | 0 | 1 | — |
| B | 117 | 1,02 | 0 | 1 | — | 1,06 | sem diferença |
| C | 116 | 1,01 | 0 | 0,99 | 0 | 1,05 | sem diferença |
| U | 140 | 1,21 | 5 | 1,18 | 4 | 1,45 | mais lenta (A e B) |
| W1 | 137 | 1,15 | 5 | 1,17 | 4 | 1,45 | mais lenta (A e B) |

W1 custa o mesmo que U (o custo é `pn02`/`pn03` antes da interpolação; adiantar `dn04` é de graça, como mostra C).
Resultado no 10 M: portões OK (10 M linhas e ids, 0 coordenada inválida, `dn01` idêntico, nada muda fora do bloco
numerado). Número exato 45,43% (U 43,50%; B 42,97%). W1 contra U: 193.288 linhas mudam, quase todas interpolação →
`dn04` (`da02` 72 mil, `da03` 64 mil, `da01` 48 mil), mediana de 325–484 m, ~33% a mais de 1 km.

**Decisão em aberto: U ou W1.** As duas custam ~+20% de tempo sobre A/B. W1 = U + `dn04` antes da interpolação:
+1,9 p.p. de número exato e melhor acerto a ≤ 100 m em BH nas duas leituras da verdade; mas ~1/3 das linhas que
muda saltam > 1 km, e nesses saltos longos a verdade PBH dá empate (935 × 827). A resposta rascunhada à issue diz
que `dn04` "continua no fim" por risco de homônimo; isso precisa ser revisto à luz desta seção.

## dn04 antecipado e logradouros "de confusão" (01/12)

Pergunta: os saltos > 1 km de W1 vêm dos logradouros marcados por `cria_col_logradouro_confusao()`
(RUA A, RUA 10, RUA UM…)? O flag não protege `dn04`: ele só tira a linha do Jaro e muda o desempate; um
`dn04` com um único homônimo no município que tem aquele número casa sem nenhuma checagem de CEP/bairro.
Script `17_dn04_confusao.R`, saída `saidas/dn04_confusao.txt`.

- **10 M, linhas que U -> W1 leva para dn04 (193.288):** 11,9% são de confusão, mas 79,8% delas saltam > 1 km
  (mediana 5,3 km), contra 28,4% nas demais. São 27% de todos os saltos > 1 km.
- **BH, verdade PBH, leitura "chave"** (casa verdadeira bate CEP/bairro do input), linhas com salto > 1 km:
  confusão — W1 acerta 30 de 169, U 121; demais — W1 acerta 174 de 664, U 405. Salto 100 m–1 km: W1 mais
  perto em 1.095 linhas contra 54.
- **Leitura:** a preocupação procede e é maior do que o flag. Logradouros de confusão são o pior caso
  (quase sempre salto longo e quase sempre errado), mas 73% dos saltos > 1 km são nomes comuns repetidos em
  bairros diferentes, e ali W1 também erra mais que U. O ganho de W1 está todo nos saltos < 1 km (mesma rua,
  CEP diferente no CNEFE). A leitura "todas" favorece dn04 nos saltos longos porque inclui linhas cuja casa
  verdadeira não bate a chave do input — justamente o caso que ela não deveria premiar.

## Verdade PBH para a ordem adotada, U contra a atual (01/12)

Decisão do usuário: U (`dn04` no fim). Script `19_pbh_U_vs_atual.R`, saída `saidas/pbh_U_vs_atual.{txt,csv}`;
mesma matriz e mesma casa-verdade do 16c. Leitura "chave" (227.131 linhas): A → U muda 20.178 linhas (2.376 ruas);
U mais perto em 93% das 18.889 decididas (IC 91–94, bootstrap por rua); erro mediano 102 → 9 m; ≤ 100 m
49,7% → 97,7%; > 500 m 10,9% → 0,4%. As mudanças A → B (`dn02`/`dn03`, 19.215 linhas) e B → U (`pn02`/`pn03`,
963 linhas) são disjuntas e somam A → U. Leitura "todas": mesmo quadro (93%, 106 → 9 m). Usado na seção 3 da
resposta à #127, no lugar da comparação contra B do 15c.
