import io
import sys
from pathlib import Path

import pyarrow as pa
import pyarrow.parquet as pq
import pytest
import requests

from geocodebr import download_cnefe
from geocodebr.constants import ALL_CNEFE_FILES, DATA_RELEASE
from geocodebr.download_cnefe import _download_file
from geocodebr.errors import GeocodeBRError


def _parquet_bytes() -> bytes:
    """Menor parquet válido, para fazer as vezes de um arquivo baixado."""
    buffer = io.BytesIO()
    pq.write_table(pa.table({"a": [1]}), buffer)
    return buffer.getvalue()


class FakeResponse:
    def __init__(self, chunks, status_ok=True):
        self._chunks = chunks
        self._status_ok = status_ok

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return None

    def raise_for_status(self):
        if not self._status_ok:
            raise requests.HTTPError("404 Client Error")

    def iter_content(self, chunk_size):
        return iter(self._chunks)


def test_download_file_writes_and_renames(tmp_path, monkeypatch):
    conteudo = _parquet_bytes()
    monkeypatch.setattr(
        requests, "get",
        lambda *args, **kwargs: FakeResponse([conteudo[:9], b"", conteudo[9:]]),
    )
    dest = tmp_path / "tabela.parquet"

    _download_file("http://fake/tabela.parquet", dest)

    assert dest.read_bytes() == conteudo
    # sem sobra do arquivo temporario
    assert list(tmp_path.iterdir()) == [dest]


@pytest.mark.parametrize(
    "conteudo",
    [
        pytest.param(b"<html>Acesso bloqueado pelo proxy</html>", id="html"),
        pytest.param(_parquet_bytes()[:-20], id="corte"),
        pytest.param(b"", id="vazio"),
    ],
)
def test_download_incompleto_da_erro_e_nao_fica_no_cache(cache_isolado, monkeypatch, conteudo):
    # status 200 nos tres casos: so o conteudo mostra que o arquivo nao presta
    completo = _parquet_bytes()
    pedidos = []

    def get(url, **kwargs):
        nome = url.rsplit("/", 1)[-1]
        pedidos.append(nome)
        return FakeResponse([conteudo if nome == "municipio_cep.parquet" else completo])

    monkeypatch.setattr(requests, "get", get)
    tabelas = ["municipio", "municipio_cep"]
    data_dir = cache_isolado / "padrao" / f"geocodebr_data_release_{DATA_RELEASE}"

    with pytest.raises(GeocodeBRError, match="Não foi possível baixar"):
        download_cnefe(tabelas, verboso=False)

    # so o arquivo completo fica, sem sobras de arquivos temporarios
    assert [p.name for p in data_dir.iterdir()] == ["municipio.parquet"]

    # e a chamada seguinte baixa apenas o que falta
    pedidos.clear()
    conteudo = completo
    download_cnefe(tabelas, verboso=False)
    assert pedidos == ["municipio_cep.parquet"]


def test_arquivo_incompleto_no_cache_e_baixado_de_novo(cache_isolado, monkeypatch):
    data_dir = cache_isolado / "padrao" / f"geocodebr_data_release_{DATA_RELEASE}"
    data_dir.mkdir(parents=True)
    completo = _parquet_bytes()
    (data_dir / "municipio.parquet").write_bytes(completo)
    (data_dir / "municipio_cep.parquet").write_bytes(b"Not Found")
    (data_dir / "municipio_localidade.parquet").write_bytes(b"")

    pedidos = []

    def get(url, **kwargs):
        pedidos.append(url.rsplit("/", 1)[-1])
        return FakeResponse([completo])

    monkeypatch.setattr(requests, "get", get)
    download_cnefe(["municipio", "municipio_cep", "municipio_localidade"], verboso=False)

    assert sorted(pedidos) == ["municipio_cep.parquet", "municipio_localidade.parquet"]
    assert all(p.read_bytes() == completo for p in data_dir.iterdir())


def test_tabela_repetida_e_baixada_uma_vez(cache_isolado, monkeypatch):
    pedidos = []
    monkeypatch.setattr(
        sys.modules["geocodebr.download_cnefe"], "_download_file",
        lambda url, dest: pedidos.append(dest.name),
    )

    download_cnefe(["municipio", "municipio"], verboso=False)

    assert pedidos == ["municipio.parquet"]


def test_pasta_temporaria_e_apagada_no_fim_da_sessao(monkeypatch):
    registrados = []
    modulo = sys.modules["geocodebr.download_cnefe"]
    monkeypatch.setattr(modulo, "_download_file", lambda url, dest: dest.write_bytes(b"fake"))
    monkeypatch.setattr(
        modulo.atexit, "register",
        lambda func, *args, **kwargs: registrados.append((func, args, kwargs)),
    )

    pasta = Path(download_cnefe("municipio", verboso=False, cache=False))
    assert pasta.exists()

    (func, args, kwargs), = registrados
    func(*args, **kwargs)
    assert not pasta.exists()


def test_download_file_propagates_http_error(tmp_path, monkeypatch):
    monkeypatch.setattr(
        requests, "get",
        lambda *args, **kwargs: FakeResponse([], status_ok=False),
    )
    dest = tmp_path / "tabela.parquet"

    with pytest.raises(requests.HTTPError):
        _download_file("http://fake/tabela.parquet", dest)

    assert not dest.exists()


def test_download_cnefe_rejects_non_iterable(cache_tmp):
    with pytest.raises(TypeError, match="tabela"):
        download_cnefe(123, verboso=False)


def test_select_files_rejects_unknown_table():
    from geocodebr.download_cnefe import _select_files

    with pytest.raises(ValueError, match="municipio"):
        _select_files("nao_existe")


def test_select_files_accepts_empty_list():
    from geocodebr.download_cnefe import _select_files

    assert _select_files([]) == []


def test_select_files_all():
    from geocodebr.constants import ALL_CNEFE_FILES
    from geocodebr.download_cnefe import _select_files

    assert _select_files("todas") == ALL_CNEFE_FILES


def test_download_cnefe_with_and_without_cache(cache_tmp, monkeypatch):
    import sys

    monkeypatch.setattr(
        sys.modules["geocodebr.download_cnefe"], "_download_file",
        lambda url, dest: dest.write_bytes(b"fake"),
    )

    dir_with_cache = download_cnefe("municipio", verboso=False, cache=True)
    assert (
        Path(dir_with_cache) / f"geocodebr_data_release_{DATA_RELEASE}" / "municipio.parquet"
    ).exists()

    dir_without_cache = download_cnefe("municipio", verboso=False, cache=False)
    assert dir_without_cache != dir_with_cache
    assert (
        Path(dir_without_cache) / f"geocodebr_data_release_{DATA_RELEASE}" / "municipio.parquet"
    ).exists()


def test_download_cnefe_parallel_downloads_all_files(cache_tmp, monkeypatch):
    import sys

    monkeypatch.setattr(
        sys.modules["geocodebr.download_cnefe"], "_download_file",
        lambda url, dest: dest.write_bytes(b"fake"),
    )

    cache_dir = download_cnefe("todas", verboso=False, cache=True)
    data_dir = Path(cache_dir) / f"geocodebr_data_release_{DATA_RELEASE}"

    baixados = sorted(path.name for path in data_dir.iterdir())
    assert baixados == sorted(ALL_CNEFE_FILES)


def test_download_cnefe_wraps_download_errors(cache_tmp, monkeypatch):
    import sys

    def falha(url, dest):
        raise requests.HTTPError("500 Server Error")

    monkeypatch.setattr(
        sys.modules["geocodebr.download_cnefe"], "_download_file", falha
    )

    with pytest.raises(GeocodeBRError, match="CNEFE"):
        download_cnefe("municipio", verboso=False, cache=True)
