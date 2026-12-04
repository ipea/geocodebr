Oi, Daniel. Obrigado pela issue. Ela levou a uma rodada de testes bem maior do que eu esperava. Resumo abaixo; o relatório completo está em `quality_reports/diagnoses/2026-11-24_ordem-match-types.md`.

## Resumo

Você tem razão no diagnóstico: hoje a interpolação `da01` captura casos em que o número exato existe no CNEFE com uma chave mais curta. Mas a sugestão completa (todo número exato antes de qualquer interpolação) não é a melhor saída. Testamos mais de 20 ordens nomeadas em quatro benchmarks complementares e, por fim, todas as 32,4 milhões de ordens válidas do bloco numerado contra uma verdade de campo em Belo Horizonte. A ordem que pretendemos adotar é:

```
atual: dn01 da01 pn01 pa01 dn02 da02 pn02 pa02 dn03 da03 pn03 pa03 dn04 da04
nova:  dn01 dn02 dn03 da01 pn01 pn02 pn03 pa01 da02 pa02 da03 pa03 dn04 da04
```

(são as 14 etapas com número; as outras 11 do laço, sem número — `dl`, `pl`, `dc`, `db`, `dm` —, vêm depois destas e não mudam). Em resumo:

- `dn02`/`dn03` (número exato com CEP **ou** bairro) passam para antes de qualquer interpolação;
- `pn02`/`pn03` (o mesmo, com logradouro por similaridade) passam para antes de `pa01`/`pa02`;
- `dn04` (número exato só com município) **continua no fim**: antecipá-lo dá mais número exato, mas sem nenhuma checagem de CEP/bairro, e cerca de 1/3 das linhas que ele captura saltam mais de 1 km para um homônimo (seção 4);
- `da02`/`da03` continuam depois de `pn01`/`pa01`: o nome exato numa chave mais frouxa não deve vencer um nome parecido na chave do input.

## O que foi testado

Todos os testes foram feitos no pacote R (o Python tem paridade de resultado com o R, então a ordem adotada vai valer para os dois).

### 1. CadÚnico, 10 milhões de endereços (tempo e resultado)

Amostra de 10 M de endereços do CadÚnico, cada ordem rodada 5 a 15 vezes em processos novos, em quadrado latino, com regra de decisão fixada antes de rodar. B, G, P e U foram repetidas juntas, com a atual, em 10 rodadas (dois lotes de 5).

| Ordem | O que muda | Número exato | Número aproximado | Linhas que mudam | % dessas a > 1 km do ponto atual | Tempo vs. atual (razão na mesma rodada) |
|---|---|---|---|---|---|---|
| A (atual) | — | 39,2% | 21,0% | — | — | 1 |
| B | `dn02 dn03` antes de `da01` | 43,0% | 17,2% | 377 mil | 9,4% | sem diferença (0,84 no primeiro lote; 1,04 nas 10 rodadas junto com U) |
| C | B + `dn04` antes | 44,9% | 15,3% | 575 mil | 18,4% | sem diferença (0,91) |
| D | sua sugestão completa | 45,4% | 14,7% | 651 mil | 18,7% | sem diferença (1,08); só o laço, 1,26 |
| U | B + `pn02 pn03` antes de `pa01` (proposta) | 43,5% | 16,7% | 430 mil | 9,0% | **1,19, mais lenta** (8 de 10 rodadas acima de 1,10); só o laço, 1,44 |

"Mais lenta/rápida" exige a razão fora de ±10% em pelo menos 80% das rodadas.

Pontos principais:

- A ordem só redistribui linhas **dentro** do bloco numerado. A taxa de match e as categorias de logradouro/CEP/bairro/município não mudam em nenhuma ordem.
- B tira 17,9% das linhas hoje interpoladas e as leva para número exato (sua medição foi 10,7%, em outra base e com outro denominador; a ordem de grandeza bate).
- Antecipar `dn04` (C, D) rende mais ~2 p.p., mas 35% dessas linhas mudam mais de 1 km e 16% empatam (mediana de 6,5 km entre os candidatos empatados). É o perfil de homônimo no município.
- O custo de tempo está na etapa `pn02` (similaridade de Jaro), a mais cara do laço. Em D e em U ela roda antes de `pa01`, recebe ~5,6 M de linhas em vez de ~5,0 M e passa de ~15 s para ~31 s em 10 M. Em U isso dá cerca de +23 s por 10 M de endereços (mediana de 158 s, contra 135 s da ordem atual).

Repetimos A, B, G, P e U na **base inteira do CadÚnico (43,9 M de endereços)**, 5 rodadas cada. Tudo bateu com o 10 M: mesma distribuição de categorias (U: 43,5% número exato, contra 39,2% hoje) e mesmo custo. U leva 414 s, contra 352 s da ordem atual e 365 s de B: é mais lenta que B em 5 de 5 rodadas (razão 1,13, ~+49 s na base inteira). O custo vem todo de `pn02`/`pn03` (de ~33 s para ~65 s e de ~15 s para ~38 s).

O problema desse benchmark é que ele diz **quanto** o ponto muda, não **qual ponto está certo**. Daí os testes seguintes.

### 2. Verdade simulada no CNEFE

Para cada linha que muda de ordem há duas explicações:

- **H1:** a casa existe no CNEFE e o CEP/bairro do input está errado. A ordem nova acerta.
- **H3:** a casa falta no CNEFE e o mesmo logradouro + número existe em outro CEP/bairro. A ordem nova pula para o homônimo.

Simulamos as duas sobre os mesmos 10 mil pares por classe (homônimo no mesmo CEP / no mesmo bairro), com nome exato e com erro de digitação. Resultado: a ordem nova só perde para a atual se **mais de 56–70%** das linhas afetadas forem casas faltando no CNEFE (e não chave errada no input). O que decide, então, é essa proporção real, que a simulação não dá.

### 3. Verdade de campo: cadastro de endereços da Prefeitura de Belo Horizonte

O cadastro técnico de endereços da PBH (764 mil registros, coordenadas independentes do CNEFE) serviu de verdade para as 321 mil linhas do CadÚnico de BH.

**Como.** Rodamos as 14 etapas com número nas linhas de BH **sem** apagar as linhas já encontradas. Isso dá, para cada linha, todas as etapas que casariam e o ponto de cada uma; o resultado de qualquer ordem é "a primeira candidata na ordem". Essa matriz reproduz as saídas reais do `geocode()` sem nenhuma diferença. Cada candidata é ligada à PBH (rua do CNEFE → rua da PBH por proximidade espacial, sem comparar texto, para não favorecer nenhum lado), e cada linha ganha uma casa-verdade: a única casa da PBH achada entre todas as candidatas, ou, se houver homônimos, a que bate o CEP ou o bairro do input. Os números abaixo usam só as linhas cuja casa-verdade bate o CEP ou o bairro do input (227 mil); com todas as linhas com verdade (235 mil) o quadro é o mesmo.

**Resultado da ordem nova contra a atual:**

| | Linhas em BH que mudam (ruas) | Ordem nova mais perto da casa* | Erro mediano atual → nova | ≤ 100 m da casa atual → nova | > 500 m atual → nova |
|---|---|---|---|---|---|
| **todas as mudanças** | 20.178 (2.376) | **93%** (IC 95%: 91–94) | 102 m → 9 m | 49,7% → 97,7% | 10,9% → 0,4% |
| `dn02`/`dn03` antes da interpolação | 19.215 (1.926) | 93% (91–94) | 103 m → 9 m | 49,4% → 97,7% | 11,0% → 0,4% |
| `pn02`/`pn03` antes de `pa01`/`pa02` | 963 (460) | 90% (88–93) | 89 m → 9 m | 55,1% → 97,5% | 9,2% → 0,2% |

\* entre as linhas em que os erros das duas ordens diferem (18.889). IC por bootstrap agrupado por rua.

- As duas mudanças vão na mesma direção: o número exato existe na mesma rua, só que fora do CEP ou do bairro informado (ou o CEP/bairro do CNEFE difere do input), e cair nele vence interpolar dentro da chave.
- Na base de BH inteira, a ordem nova leva o acerto a ≤ 100 m de 92,1% para 96,4%, e a parcela a mais de 500 m de 1,31% para 0,37%.
- Uma terceira mudança, que testamos e **não** entrou (`da02`/`da03` antes de `pn01`/`pa01`), erra na verdade de BH: a ordem com ela fica mais perto da casa em só 13–31% das linhas que muda. Tipicamente o input traz uma grafia (`RUA DA LIBERDADE`), o CNEFE grafa a rua local de outro jeito (`RUA LIBERDADE`) e tem a grafia exata do input em outro bairro. O nome parecido na chave certa ganha do nome exato na chave errada.

### 4. Todas as ordens possíveis contra a verdade de BH

Para não depender das ordens que nos ocorreram testar, usamos a mesma matriz e a mesma verdade da seção 3 para avaliar todas as 32,4 milhões de ordens válidas do bloco com número. Mesma leitura (227 mil linhas cuja casa-verdade bate o CEP ou o bairro do input):

| Ordem | Ponto a ≤ 100 m da casa | Ponto a > 500 m |
|---|---|---|
| A (atual) | 92,1% | 1,31% |
| B | 96,2% | 0,41% |
| D (sua sugestão completa) | 96,6% | 0,51% |
| U (proposta) | 96,4% | **0,37%** |
| W1 = U com `dn04` antes da interpolação | 96,7% | 0,46% |
| melhor ordem possível | 96,6–96,8% | 0,36–0,45% |

- **A maior parte do ganho é B:** de 92,1% para 96,2% de acerto, e a cauda acima de 500 m cai a um terço.
- **Não há uma ordem ótima única:** num bootstrap por rua, a ótima mais frequente aparece em só 8% das réplicas. O que é estável (≥ 98% das réplicas nesta leitura) é a regra de U: número exato com CEP ou bairro, inclusive por similaridade (`pn02`/`pn03`), antes de qualquer interpolação.
- **`dn04` antecipado (W1, D):** ganha um pouco de acerto a ≤ 100 m, mas piora a cauda. O ganho vem de saltos curtos (até 1 km: mesma rua com outro CEP no CNEFE, `dn04` mais perto em 1.095 linhas contra 54). Nos saltos acima de 1 km, `dn04` erra muito mais: acerta 204 de 833 linhas, contra 526 de U. Logradouros como `RUA A`, `RUA 10`, `RUA UM` são o pior caso (80% das linhas deles que mudam saltam > 1 km, no 10 M), mas não o único: 73% dos saltos longos são nomes comuns repetidos em bairros diferentes. Antecipar `dn04` não custa tempo; o problema é só de resultado.

O preço de U é tempo: no `geocode()` inteiro, cerca de 13–20% a mais que a ordem atual ou que B (+23 a 25 s por 10 M de endereços; +49 s na base de 43,9 M). Acho que compensa: nas linhas afetadas em BH, o erro mediano cai de ~100 m para ~9 m, e U tem a menor cauda de erros grandes entre as ordens nomeadas. Mas fica registrado: se tempo for prioridade, B leva quase todo o ganho sem custo.

## Limites

- A verdade de campo é de uma cidade só, e BH é uma capital bem endereçada.
- A verdade da PBH cobre 235 mil das 321 mil linhas de BH (as demais não têm a casa no cadastro ou têm homônimos não resolvidos).
- Os testes foram feitos no R. A ordem adotada será espelhada em `python-package/geocodebr/match_types.py` no mesmo PR, com o teste de paridade R ↔ Python.

Mais uma vez, obrigado: a issue apontou um problema real, e a medição ajudou a separar a parte da sugestão que melhora o resultado da parte que piora.
