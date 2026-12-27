# Changelog

## [Não publicado]

### Alterado

- O pacote agora requer `duckdb` 2.0.1 ou superior e, por consequência, Python
  3.11 ou superior: o DuckDB 2.x não tem versão para o Python 3.10.
- `geocode()`: nova ordem das etapas com número, a mesma do pacote R. As buscas
  por número exato com CEP ou bairro (`dn02`, `dn03` e, com logradouro por
  similaridade, `pn02`, `pn03`) passam a rodar antes de qualquer interpolação de
  número (`da*`, `pa*`); a busca só por município (`dn04`) continua por último.
  Mais endereços saem com número exato, e cerca de 4% dos resultados mudam de
  coordenada numa base administrativa de 44 milhões de endereços. Contra o
  cadastro de endereços da Prefeitura de Belo Horizonte, a ordem nova fica mais
  perto da casa verdadeira em 93% das linhas que mudam
  ([issue #127](https://github.com/ipea/geocodebr/issues/127)).
- `geocode()`: na precisão `"numero_aproximado"` (`da*` e `pa*`), a
  interpolação do número ausente passa a ponderar os números vizinhos do CNEFE
  por `1/|Δn|^4`, em vez de `1/|Δn|`, como no pacote R. Em testes de validação
  cruzada com números removidos do CNEFE, o erro mediano caiu de 34 m para
  17 m, com custo de tempo desprezível
  ([issue #36](https://github.com/ipea/geocodebr/issues/36)).
- Documentação de `geocode()` e README: na precisão `"numero_aproximado"`
  (`da*` e `pa*`), o `desvio_metros` mede a dispersão dos pontos do CNEFE dos
  números vizinhos usados na interpolação, e não o erro da interpolação, que
  pode ser bem maior.
- `geocode_reverso()`: a função agora para com uma mensagem clara quando o input
  tem colunas com nomes que ela cria no output ou usa internamente (`estado`,
  `municipio`, `logradouro`, `cep`, `localidade`, `distancia_metros`, `rn` ou
  `tempidgeocodebr`, sem diferenciar maiúsculas de minúsculas), como no pacote
  R. Antes, os campos de endereço encontrados saíam com o sufixo `_encontrado`
  nesses casos, e as colunas `rn` e `distancia_metros` podiam levar a um
  resultado errado. O mesmo vale para uma coluna comum chamada `geometry` quando
  a coluna de geometria tem outro nome: antes, ela sumia do output sem aviso.
- `geocode()`: a função agora para com uma mensagem clara quando o input tem
  colunas com nomes que começam com `h3_`, como no pacote R. Antes, uma coluna
  `h3_09` no input com `h3_res=9` gerava um erro obscuro do DuckDB.
- `geocode_reverso()`: a distância agora é medida na superfície da Terra, e não
  mais num mapa plano com uma única zona UTM (23S) para o país inteiro, como no
  pacote R. Antes, a coluna `distancia_metros` saía em geral maior do que a
  distância real: cerca de 0,2% na maioria dos pontos, 5% no oeste da Amazônia e
  até 13% no extremo oeste do Acre. Por isso, alguns pontos com endereço dentro
  de `dist_max` sumiam do output. O endereço encontrado continua o mesmo, mas o
  valor de `distancia_metros` muda um pouco em quase todos os pontos. Quando dois
  endereços estão exatamente à mesma distância, a função agora devolve sempre o
  mesmo.
- `geocode_reverso()`: a função agora emite um aviso com o número de pontos que
  ficaram fora do output, por não terem coordenadas ou por não terem nenhum
  endereço dentro de `dist_max`, como no pacote R. Antes, esses pontos sumiam do
  output sem aviso. Quando nenhum ponto tem endereço dentro de `dist_max`, a
  função devolve uma tabela vazia, com esse mesmo aviso, em vez de parar com
  `SemCorrespondenciaError`.

### Corrigido

- `geocode_reverso()`: um input com alguma geometria ausente (`None`) não é mais
  recusado: os outros pontos são processados normalmente. Se nenhum ponto do
  input tem coordenadas, a função agora para com uma mensagem clara. Antes,
  parava com um `TypeError` que não explicava o problema
  ([issue #133](https://github.com/ipea/geocodebr/issues/133)).
- `deletar_pasta_cache()`: a função não apaga mais os arquivos do usuário.
  Antes, se a pasta escolhida com `definir_pasta_cache()` tivesse outros
  arquivos, a função apagava tudo; com `definir_pasta_cache("")`, apagava o
  conteúdo da pasta de trabalho. Agora, numa pasta escolhida pelo usuário, ela
  apaga apenas as subpastas `geocodebr_data_release_*`, criadas pelo pacote, e
  mantém a pasta e o resto do conteúdo. A pasta padrão do pacote continua sendo
  apagada inteira.
- `definir_pasta_cache()`: a função agora salva o caminho completo da pasta.
  Antes, um caminho relativo (e.g. `"dados"`) passava a apontar para outra pasta
  quando a pasta de trabalho mudava, e os dados eram baixados de novo. A função
  também para com `ValueError` quando o caminho é vazio. Quem usou um caminho
  relativo ou `""` numa versão anterior deve chamar `definir_pasta_cache()` de
  novo, e pode ter dados em subpastas `geocodebr_data_release_*` de antigas
  pastas de trabalho.
- Download do CNEFE: a página de erro que um proxy devolve no lugar do arquivo
  não é mais salva no cache como se fosse um arquivo de dados. Antes, todas as
  chamadas seguintes falhavam, até que o cache fosse apagado. Arquivos
  incompletos que já estejam no cache são baixados de novo automaticamente. Duas
  sessões do Python também podem baixar os dados ao mesmo tempo para a mesma
  pasta.
- `geocode()`, `geocode_reverso()` e `busca_por_cep()` agora funcionam quando o
  caminho da pasta de cache tem um apóstrofo (e.g. `C:/Users/d'avila`).
- `cache=False`: a pasta temporária com os dados baixados (até 1,2 GB por
  chamada) agora é apagada quando a sessão do Python termina, como no pacote R.
  Antes, ela nunca era apagada.

## [0.2.0] - 2026-10-01

### Adicionado

- Dados de exemplo embutidos no pacote, espelhando os arquivos
  `inst/extdata` do pacote R (`small_sample.csv` e
  `large_sample.parquet`). Acesse-os com as novas funções
  `carregar_dados_exemplo()`, que devolve um `pyarrow.Table` pronto para o
  `geocode()`, e `caminho_dados_exemplo()`, que devolve o caminho do
  arquivo (equivalente ao `system.file()` do R).

### Corrigido

- `geocode()`: a coluna interna usada na busca probabilística
  (`temp_lograd_determ`) passa a começar nula, como no pacote R, e não como
  texto vazio. Antes, se a base do CNEFE tivesse um logradouro vazio, endereços
  sem candidato na busca por similaridade poderiam ser dados como encontrados
  nesse logradouro (`pn01`). O release atual do CNEFE não tem logradouro vazio,
  então o resultado com os dados atuais não muda.
- `geocode()`: com `resultado_completo=True`, endereços não encontrados passam
  a devolver `similaridade_logradouro` nula, como no pacote R. Antes essas
  linhas vinham com valor 1: o preenchimento da similaridade dos matches
  determinísticos (nula no banco, exibida como 1) era aplicado também às
  linhas sem correspondência no `LEFT JOIN` com o resultado.
  [Encerra #116](https://github.com/ipea/geocodebr/issues/116)

### Modificado

- `geocode()`: a cada etapa do matching, a remoção dos endereços já encontrados
  passou a considerar só os resultados da etapa corrente, em vez de varrer
  todos os resultados acumulados, e deixou de fazer duas contagens extras por
  etapa. Espelha a otimização já presente no pacote R. O resultado não muda.
- `geocode()`: menor uso de memória. As tabelas de referência do CNEFE passam a
  ser apagadas assim que nenhuma etapa seguinte do matching precisa delas, assim
  como as tabelas intermediárias depois do laço e da resolução de empates; e as
  colunas do CNEFE que o pacote não usa (`code_muni`, `n_setor` e, sem
  `resultado_completo`, `cod_setor`) deixam de ser carregadas. Pico de memória
  ~12% menor com 20 mil endereços e ~33% menor com 1 milhão. Espelha o pacote
  R. O resultado não muda.
- `geocode()`: busca probabilística mais rápida. O cálculo de similaridade de
  logradouros passou a ser feito uma vez por combinação distinta de chave e
  logradouro (em vez de uma vez por endereço), sem candidatos repetidos, e as
  etapas sem número deixam de recalcular endereços com número, já testados na
  etapa anterior. Mesma query do pacote R. O resultado não muda.
- `geocode()`: interpolação por número (resultados `da01`–`da04` e
  `pa01`–`pa03`) mais rápida. O endereço encontrado passou a ser montado uma
  vez por grupo de candidatos, e não uma vez por candidato, e o agrupamento
  usa colunas curtas em vez do texto do endereço. Mesma query do pacote R. O
  resultado não muda.
- `geocode()`: as tabelas de logradouros usadas na busca probabilística passam
  a ser filtradas também pelos estados do input, e não só pelos municípios,
  deixando de carregar municípios homônimos de outros estados. Espelha o
  pacote R. O resultado não muda.

## [0.1.1] - 2026-09-23

### Modificado

- `download_cnefe()`: o download das tabelas do CNEFE passou a ser feito em
  paralelo, com `ThreadPoolExecutor` (até 8 workers, um por arquivo), em vez do
  laço sequencial anterior. Espelha o comportamento do R
  (`httr2::req_perform_parallel()`) e reduz o tempo de download. Erros de
  download agora são agregados e relançados como `GeocodeBRError`, e a barra de
  progresso passa a contar arquivos concluídos.

## [0.1.0] - 2026-09-22

Primeira versão pública do pacote Python `geocodebr`, um porte do pacote R
[{geocodebr}](https://github.com/ipeaGIT/geocodebr) (v0.6.4/desenvolvimento).
Preserva a dinâmica de uso do R, incluindo os nomes de funções em português e a
taxonomia de `precisao` / `tipo_resultado`, usando DuckDB como motor principal
de dados.

### Adicionado

- `geocode()`: geolocaliza endereços brasileiros a partir de uma tabela na qual
  cada coluna descreve um campo do endereço (logradouro, número, CEP, etc.). O
  resultado preserva as colunas originais e adiciona `lat`, `lon`, `precisao`,
  `tipo_resultado`, `desvio_metros` e `endereco_encontrado` (e, com
  `resultado_completo=True`, também `cod_setor`, `contagem_cnefe`, `empate` e as
  colunas `*_encontrado`/`*_encontrada`). Aceita `pyarrow.Table`,
  `polars.DataFrame`, `pandas.DataFrame` ou o caminho de um arquivo `.csv` ou
  `.parquet`.
- `geocode_reverso()`: busca o endereço mais próximo de pontos de um
  `geopandas.GeoDataFrame` dentro de `dist_max` metros, devolvendo o próprio
  `GeoDataFrame` de input acrescido do endereço encontrado e da coluna
  `distancia_metros`.
- `busca_por_cep()`: retorna os endereços e coordenadas associados a um ou mais
  CEPs.
- `definir_campos()`: monta o dicionário de correspondência entre os campos do
  endereço e as colunas da tabela de input. `estado` e `municipio` são
  obrigatórios.
- `download_cnefe()`: baixa uma ou mais tabelas da versão pré-processada e
  enriquecida do CNEFE usada pelo pacote.
- `definir_pasta_cache()`, `listar_pasta_cache()`, `listar_dados_cache()` e
  `deletar_pasta_cache()`: gerenciamento da pasta de cache local dos dados do
  CNEFE, persistente entre sessões.
- `enderecobr_padronizar_enderecos()`: padronização dos campos de endereço,
  espelhando `enderecobr::padronizar_enderecos` do R.

### Detalhes de implementação e diferenças em relação ao R

- **Retorno padrão em `pyarrow.Table`.** As três funções principais retornam um
  `pyarrow.Table` por padrão. Com `resultado_gpd=True`, o retorno é um
  `geopandas.GeoDataFrame` de pontos no CRS SIRGAS 2000 (EPSG 4674),
  equivalente ao `sf` do R. Esse retorno exige o extra `geo`
  (`pip install geocodebr[geo]`).
- **Pipeline DuckDB-first.** O fluxo interno registra as entradas no DuckDB,
  executa joins, filtros e matches em SQL e só materializa o resultado no final.
  A padronização de endereços é a única etapa fora do DuckDB, feita em `polars`.
- **Ciclo de vida da conexão DuckDB.** `geocode()`, `geocode_reverso()` e
  `busca_por_cep()` fecham a conexão com o banco ao final da execução, inclusive
  quando interrompidas por um erro no meio do caminho (bloco `finally`).
  Diferentemente do pacote R, o `geocode()` roda no próprio processo do usuário
  (sem subprocesso equivalente ao `callr::r()`).
- **Paralelismo configurável.** `geocode()` e `geocode_reverso()` aceitam
  `n_cores`.
- **Mitigação no Windows.** Sem Segment Heap, o `geocode()` limita
  automaticamente o DuckDB a `min(4, núcleos)` threads e emite um aviso uma vez
  por sessão. A criação opcional de uma cópia do interpretador com Segment Heap
  (`python -m geocodebr._heap_patch`) chega a reduzir o tempo de uma carga de 10
  milhões de endereços de ~11:47 para ~3:08 (benchmarks internos).
- **Suíte de testes de paridade R vs Python.** Testes comparam a saída do
  Python com a do pacote R nos arquivos de exemplo, marcados com `r_parity` e
  pulados automaticamente quando `Rscript` não está disponível.

### Validação de paridade com o R

- Em uma carga real de **43,9 milhões de endereços**, o
  `geocode()` retornou resultado **idêntico** ao do pacote R em todas as linhas,
  comparadas uma a uma: mesmas categorias (`tipo_resultado`, `precisao`), mesmo
  endereço encontrado, mesmos `desvio_metros`, `cod_setor` e `contagem_cnefe`, e
  mesmas coordenadas. As duas saídas foram geradas a partir do **mesmo arquivo de
  input**.
