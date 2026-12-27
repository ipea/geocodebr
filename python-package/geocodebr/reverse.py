from __future__ import annotations

import math
import warnings
from typing import TYPE_CHECKING, Any

import duckdb
import pyarrow as pa

from .cache import caminho_parquet
from .constants import RESERVED_COLUMN_NAMES_REVERSO
from .db import close_geocodebr_db, create_geocodebr_db
from .download_cnefe import download_cnefe
from .geo import table_coords_to_geodataframe
from .utils import check_clean_colnames, quote_ident, sql_string, db_table_columns

if TYPE_CHECKING:
    import geopandas as gpd

def geocode_reverso(
    pontos: Any,
    dist_max: int = 1000,
    verboso: bool = True,
    cache: bool = True,
    n_cores: int | None = None,
) -> gpd.GeoDataFrame:
    """Geocodificação reversa de coordenadas geográficas para endereços.

    Recebe um `GeoDataFrame` de pontos e retorna o endereço mais próximo
    dentro de uma distância máxima de busca. Requer o extra `geo`
    (`pip install geocodebr[geo]`).

    Parameters
    ----------
    pontos : geopandas.GeoDataFrame
        Tabela de dados com geometria do tipo POINT no sistema de referência
        SIRGAS 2000 (EPSG 4674). A tabela não pode ter colunas com nomes que
        a função cria no output ou usa internamente: `estado`, `municipio`,
        `logradouro`, `cep`, `localidade`, `distancia_metros`, `rn` ou
        `tempidgeocodebr`. Maiúsculas e minúsculas não fazem diferença.
    dist_max : int, opcional
        Distância máxima aceitável (em metros) entre os pontos de input e o
        endereço encontrado. Por padrão, é 1000 metros. Valores aceitos entre
        500 e 100000 metros.
    verboso : bool, opcional
        Indica se mensagens devem ser exibidas durante o download dos dados
        do CNEFE. O padrão é `True`.
    cache : bool, opcional
        Indica se os dados do CNEFE devem ser salvos ou lidos do cache,
        reduzindo o tempo de processamento em chamadas futuras. O padrão é
        `True`. Quando `False`, os dados do CNEFE são baixados para um
        diretório temporário.
    n_cores : int, opcional
        O número de núcleos de CPU a serem utilizados no processamento dos
        dados. Por padrão, `n_cores = None` e o pacote utiliza o número
        máximo de núcleos disponíveis.

    Returns
    -------
    geopandas.GeoDataFrame
        O próprio `GeoDataFrame` de input acrescido das colunas do endereço
        encontrado e da coluna `distancia_metros`, que indica a distância
        entre o ponto de input e o endereço mais próximo. A geometria do
        output é o próprio ponto de input. Pontos sem coordenadas (geometria
        vazia ou ausente) e pontos sem nenhum endereço dentro de `dist_max`
        ficam fora do output, e a função emite um aviso com o número de pontos
        em cada caso. Se nenhum ponto encontrar endereço, o output é uma tabela
        vazia, com as mesmas colunas.
    """
    _validate_pontos(pontos)
    _assert_no_reserved_columns_reverso(pontos)
    if not isinstance(dist_max, (int, float)) or dist_max < 500 or dist_max > 100000:
        raise ValueError("dist_max deve estar entre 500 e 100000 metros.")
    if n_cores is not None and (not isinstance(n_cores, int) or n_cores < 1):
        raise ValueError("n_cores deve ser um inteiro positivo ou None.")

    n_input = len(pontos)
    pontos = pontos[pontos.geometry.x.notna() & pontos.geometry.y.notna()]
    if len(pontos) == 0:
        raise ValueError("Nenhum ponto do input tem coordenadas válidas.")

    cnefe_dir = download_cnefe(
        "municipio_logradouro_cep_localidade",
        verboso=verboso,
        cache=cache,
    )

    con = create_geocodebr_db(n_cores=n_cores, load_spatial=True)
    try:
        _register_points_input(con, pontos)
        input_columns = db_table_columns(con, "pontos_input")
        check_clean_colnames(input_columns)

        attrs_columns = [
            col for col in input_columns if col not in {"_geocodebr_lon", "_geocodebr_lat"}
        ]
        point_select = ", ".join(
            [
                *(quote_ident(col) for col in attrs_columns),
                "CAST(_geocodebr_lon AS DOUBLE) AS _geocodebr_lon",
                "CAST(_geocodebr_lat AS DOUBLE) AS _geocodebr_lat",
            ]
        )

        con.execute(
            f"""
            CREATE OR REPLACE TEMP TABLE pontos_db AS
            SELECT
              {point_select},
              ROW_NUMBER() OVER ()::INTEGER AS tempidgeocodebr
            FROM pontos_input
            """
        )

        bbox = _validate_points_bbox(con)

        # raio de busca em graus, com folga: nenhum grau de latitude vale menos
        # que 110500 m, e o de longitude encolhe com o cosseno da latitude. Serve
        # para achar os candidatos e para recortar o CNEFE a um retangulo em volta
        # de todos os pontos. O filtro exato, em metros, vem depois.
        lat_max = max(abs(bbox[1]), abs(bbox[3])) + float(dist_max) / 110_500
        raio_graus = float(dist_max) / (110_500 * math.cos(math.radians(lat_max)))
        xmin, ymin, xmax, ymax = (
            bbox[0] - raio_graus,
            bbox[1] - raio_graus,
            bbox[2] + raio_graus,
            bbox[3] + raio_graus,
        )

        path_to_parquet = caminho_parquet(
            "municipio_logradouro_cep_localidade", cnefe_dir
        )

        con.execute(
            f"""
            CREATE OR REPLACE TEMP TABLE cnefe_tb AS
            SELECT *, ST_Point(lon, lat) AS geom, {_metros_por_grau("lat")}
            FROM (
              SELECT estado, municipio, logradouro, cep, localidade,
                     lon::DOUBLE AS lon, lat::DOUBLE AS lat
              FROM read_parquet({sql_string(path_to_parquet)})
              WHERE lon BETWEEN {xmin} AND {xmax}
                AND lat BETWEEN {ymin} AND {ymax}
            )
            """
        )
        con.execute(
            f"""
            CREATE OR REPLACE TEMP TABLE pontos_tb AS
            SELECT
              tempidgeocodebr,
              _geocodebr_lon AS lon,
              _geocodebr_lat AS lat,
              ST_Point(_geocodebr_lon, _geocodebr_lat) AS geom,
              {_metros_por_grau("_geocodebr_lat")}
            FROM pontos_db
            """
        )

        original_columns = [
            col
            for col in input_columns
            if col not in {"_geocodebr_lon", "_geocodebr_lat", "tempidgeocodebr"}
        ]
        select_original = ", ".join(f"p.{quote_ident(col)}" for col in original_columns)
        leading_comma = ", " if select_original else ""

        # MIN() sobre o par (distancia, linha do CNEFE) devolve o endereco mais
        # proximo e, em caso de empate, sempre o que vem primeiro no CNEFE. E mais
        # rapido que ROW_NUMBER() quando ha muitos enderecos por ponto
        con.execute(
            f"""
            CREATE OR REPLACE TEMP TABLE geocodebr_reverse_result AS
            WITH candidatos AS (
              SELECT
                p.tempidgeocodebr,
                c.rowid AS linha,
                (p.lon - c.lon) * (p.m_lon + c.m_lon) / 2 AS dx,
                (p.lat - c.lat) * (p.m_lat + c.m_lat) / 2 AS dy,
                sqrt(dx * dx + dy * dy) AS distancia
              FROM pontos_tb p
              JOIN cnefe_tb c
                ON ST_DWithin(p.geom, c.geom, {raio_graus})
            ),
            mais_proximo AS (
              SELECT
                tempidgeocodebr,
                MIN({{'distancia': distancia, 'linha': linha}}) AS m
              FROM candidatos
              WHERE distancia <= {float(dist_max)}
              GROUP BY tempidgeocodebr
            )
            SELECT
              {select_original}{leading_comma}
              c.estado, c.municipio, c.logradouro, c.cep, c.localidade,
              p._geocodebr_lon,
              p._geocodebr_lat,
              mp.m.distancia AS distancia_metros
            FROM mais_proximo mp
            JOIN cnefe_tb c ON c.rowid = mp.m.linha
            JOIN pontos_db p ON p.tempidgeocodebr = mp.tempidgeocodebr
            ORDER BY mp.tempidgeocodebr
            """
        )
        table = con.sql("SELECT * FROM geocodebr_reverse_result").to_arrow_table()

        # avisa quantos pontos ficaram fora do output, e por que
        n_sem_coords = n_input - len(pontos)
        if n_sem_coords > 0:
            warnings.warn(
                f"{_pontos_fora_do_output(n_sem_coords)}: sem coordenadas.",
                stacklevel=2,
            )
        n_sem_endereco = len(pontos) - table.num_rows
        if n_sem_endereco > 0:
            warnings.warn(
                f"{_pontos_fora_do_output(n_sem_endereco)}: nenhum endereço num "
                f"raio de {dist_max:.10g} metros. Para ampliar a busca, aumente "
                "`dist_max`.",
                stacklevel=2,
            )

        return table_coords_to_geodataframe(table, "_geocodebr_lon", "_geocodebr_lat")
    finally:
        close_geocodebr_db(con)


def _metros_por_grau(lat: str) -> str:
    """Metros por grau de longitude e de latitude, na latitude da coluna `lat`.

    A distancia e medida na superficie da Terra (elipsoide GRS80, o do SIRGAS
    2000), e nao num mapa plano. Uma projecao UTM so e precisa perto do seu
    meridiano central: com a zona 23S no pais inteiro, as distancias saiam ate
    13% maiores no oeste do Acre, e o raio de busca ficava menor que `dist_max`.
    A distancia entre dois pontos usa a media dos metros por grau dos dois.

    Nao trocar por ST_Distance_Spheroid(): ela acha os mesmos enderecos (com SET
    geometry_always_xy = true), mas deixa a busca ate 5 vezes mais lenta.
    """
    w = f"(1 - 0.0066943800229 * pow(sin(radians({lat})), 2))"
    return (
        f"radians(6378137.0) * cos(radians({lat})) / sqrt({w}) AS m_lon, "
        f"radians(6335439.3270839) / pow({w}, 1.5) AS m_lat"
    )


def _pontos_fora_do_output(n: int) -> str:
    return f"{n} {'ponto ficou' if n == 1 else 'pontos ficaram'} fora do output"


def _validate_pontos(pontos: Any) -> None:
    if not _looks_like_geodataframe(pontos):
        raise ValueError(
            "pontos deve ser um GeoDataFrame com geometria do tipo POINT."
        )
    # geometria ausente (None) conta como ponto sem coordenadas, como no pacote R
    if any(gt != "Point" for gt in pontos.geom_type.dropna()):
        raise ValueError(
            "pontos deve ser um GeoDataFrame com geometria do tipo POINT."
        )
    epsg = pontos.crs.to_epsg() if pontos.crs is not None else None
    if epsg != 4674:
        raise ValueError(
            "Dados de input precisam estar com sistema de coordenadas "
            "geograficas SIRGAS 2000, EPSG 4674."
        )


def _assert_no_reserved_columns_reverso(pontos: Any) -> None:
    # a comparacao ignora maiusculas e minusculas porque o DuckDB trata 'CEP' e
    # 'cep' como a mesma coluna. 'geometry' so e conflito quando e uma coluna
    # comum: a geometria do output tem esse nome e a substituiria em silencio
    geometry_name = pontos.geometry.name
    reserved_cols = [
        col
        for col in map(str, pontos.columns)
        if col.lower() in RESERVED_COLUMN_NAMES_REVERSO
        or (col == "geometry" and geometry_name != "geometry")
    ]
    if reserved_cols:
        raise ValueError(
            "O input tem colunas com nomes reservados. A função "
            "geocode_reverso() cria ou usa internamente colunas com estes "
            "nomes, e por isso eles não podem estar no input. "
            f"Renomeie ou remova de `pontos`: {reserved_cols}"
        )


def _register_points_input(con: duckdb.DuckDBPyConnection, pontos: Any) -> None:
    geometry_name = pontos.geometry.name
    attrs = pontos.drop(columns=[geometry_name]).copy()
    attrs["_geocodebr_lon"] = pontos.geometry.x
    attrs["_geocodebr_lat"] = pontos.geometry.y
    con.register("pontos_input_view", attrs)
    con.execute("CREATE OR REPLACE TEMP TABLE pontos_input AS SELECT * FROM pontos_input_view")
    con.unregister("pontos_input_view")


def _looks_like_geodataframe(value: Any) -> bool:
    return hasattr(value, "geometry") and hasattr(value, "crs")


def _validate_points_bbox(
    con: duckdb.DuckDBPyConnection,
) -> tuple[float, float, float, float]:
    xmin, ymin, xmax, ymax = con.execute(
        """
        SELECT
          MIN(_geocodebr_lon), MIN(_geocodebr_lat),
          MAX(_geocodebr_lon), MAX(_geocodebr_lat)
        FROM pontos_db
        """
    ).fetchone()
    bbox_brazil = {
        "xmin": -73.99044997,
        "ymin": -33.75208127,
        "xmax": -28.83594354,
        "ymax": 5.27184108,
    }
    if (
        xmin < bbox_brazil["xmin"]
        or xmax > bbox_brazil["xmax"]
        or ymin < bbox_brazil["ymin"]
        or ymax > bbox_brazil["ymax"]
    ):
        raise ValueError("Coordenadas de input localizadas fora do bounding box do Brasil.")
    
    return xmin, ymin, xmax, ymax
