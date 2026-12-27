"""O caminho do cache entra em consultas SQL. Um apóstrofo nele (e.g. numa pasta
``C:/Users/d'avila``) não pode quebrar nenhuma delas."""

import pyarrow.parquet as pq
import pytest

from geocodebr import busca_por_cep, definir_pasta_cache, geocode_reverso
from geocodebr.constants import DATA_RELEASE
from geocodebr.match_types import get_reference_table
from geocodebr.tables import register_cnefe_table, register_unique_logradouros_table

TABELA = "municipio_logradouro_cep_localidade"


@pytest.fixture
def cache_com_apostrofo(cache_isolado, cnefe_table):
    pasta = cache_isolado / "d'avila"
    data_dir = pasta / f"geocodebr_data_release_{DATA_RELEASE}"
    data_dir.mkdir(parents=True)
    pq.write_table(cnefe_table(), data_dir / f"{TABELA}.parquet")
    definir_pasta_cache(str(pasta), verboso=False)
    return str(pasta)


def test_busca_por_cep(cache_com_apostrofo):
    out = busca_por_cep("70000-000", verboso=False)

    assert out.column("logradouro").to_pylist() == ["RUA TESTE"]


def test_geocode_reverso(cache_com_apostrofo):
    gpd = pytest.importorskip("geopandas")
    ponto = gpd.GeoDataFrame(
        {"id": [1]}, geometry=gpd.points_from_xy([-47.9001], [-15.8001]), crs="EPSG:4674"
    )

    out = geocode_reverso(ponto, verboso=False)

    assert out["logradouro"].tolist() == ["RUA TESTE"]


def test_tabelas_do_geocode(match_env, cache_com_apostrofo):
    con = match_env.con
    match_env.insert_input([{"estado": "DF", "municipio": "BRASILIA"}])

    # tabela de logradouros unicos (match probabilistico) primeiro: ela so le o
    # parquet enquanto a tabela de referencia ainda nao existe no banco
    unicos = register_unique_logradouros_table(con, "pl01", cache_com_apostrofo)
    assert con.execute(f"SELECT logradouro FROM {unicos}").fetchall() == [("RUA TESTE",)]

    register_cnefe_table(con, "dl01", pasta_dados=cache_com_apostrofo)
    tabela = get_reference_table("dl01")
    assert con.execute(f"SELECT logradouro FROM {tabela}").fetchall() == [("RUA TESTE",)]
