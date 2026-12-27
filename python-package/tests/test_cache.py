import os
from pathlib import Path

import pytest

from geocodebr import (
    definir_pasta_cache,
    deletar_pasta_cache,
    listar_dados_cache,
    listar_pasta_cache,
)
from geocodebr.cache import (
    apaga_data_release_antigo,
    listar_pasta_cache_padrao,
)


def test_cache_roundtrip(tmp_path):
    assert definir_pasta_cache(str(tmp_path), verboso=False) == str(tmp_path)
    assert listar_pasta_cache() == str(tmp_path)

    (tmp_path / "a.parquet").write_text("", encoding="utf-8")
    (tmp_path / "b.parquet").write_text("", encoding="utf-8")
    assert [Path(path).name for path in listar_dados_cache()] == ["a.parquet", "b.parquet"]


def test_definir_pasta_cache_falls_back_to_default(restore_empty_config):
    assert listar_pasta_cache() == listar_pasta_cache_padrao()


def test_definir_pasta_cache_verboso_prints(tmp_path, capsys):
    definir_pasta_cache(str(tmp_path), verboso=True)
    assert "Definido como pasta de cache" in capsys.readouterr().out


def test_listar_dados_cache_missing_dir(restore_empty_config, capsys):
    definir_pasta_cache(str(Path(listar_pasta_cache_padrao()) / "nao_existe"), verboso=False)
    assert listar_dados_cache() == []
    assert "cache" in capsys.readouterr().out


def test_listar_dados_cache_print_tree(tmp_path, capsys):
    definir_pasta_cache(str(tmp_path), verboso=False)
    (tmp_path / "sub").mkdir()
    (tmp_path / "sub" / "a.parquet").write_text("", encoding="utf-8")

    listar_dados_cache(print_tree=True)

    out = capsys.readouterr().out
    assert "a.parquet" in out


def _cria_release(pasta: Path, release: str = "v9") -> Path:
    data_dir = pasta / f"geocodebr_data_release_{release}"
    data_dir.mkdir(parents=True)
    (data_dir / "municipio.parquet").write_text("", encoding="utf-8")
    return data_dir


@pytest.mark.parametrize("vazio", ["", "   "])
def test_definir_pasta_cache_rejeita_caminho_vazio(cache_isolado, vazio):
    definir_pasta_cache(cache_isolado / "escolhida", verboso=False)
    antes = listar_pasta_cache()

    with pytest.raises(ValueError, match="`path` não pode ser vazio"):
        definir_pasta_cache(vazio)

    assert listar_pasta_cache() == antes


def test_caminho_relativo_aponta_sempre_para_a_mesma_pasta(cache_isolado, monkeypatch):
    (cache_isolado / "trabalho").mkdir()
    monkeypatch.chdir(cache_isolado)

    assert definir_pasta_cache("dados", verboso=False) == listar_pasta_cache()
    antes = listar_pasta_cache()
    assert os.path.isabs(antes)
    assert Path(antes).name == "dados"

    monkeypatch.chdir(cache_isolado / "trabalho")
    assert listar_pasta_cache() == antes


def test_deletar_pasta_cache_apaga_a_pasta_padrao_inteira(cache_isolado, capsys):
    padrao = cache_isolado / "padrao"
    _cria_release(padrao)
    (padrao / "data_release_v0.2.0").mkdir()

    assert deletar_pasta_cache() == str(padrao)
    assert not padrao.exists()
    assert "Deletada a pasta de cache" in capsys.readouterr().out

    # pasta que nao existe: nao diz que apagou
    deletar_pasta_cache()
    assert capsys.readouterr().out.strip() == "Nenhum dado em cache local"


def test_deletar_pasta_cache_mantem_arquivos_do_usuario(cache_isolado, capsys):
    escolhida = cache_isolado / "escolhida"
    _cria_release(escolhida)
    _cria_release(escolhida, "v0.0.1")
    (escolhida / "analise.py").write_text("", encoding="utf-8")
    (escolhida / ".env").write_text("", encoding="utf-8")
    (escolhida / "backup_geocodebr_data_release_v0.4.1").mkdir()
    do_usuario = {"analise.py", ".env", "backup_geocodebr_data_release_v0.4.1"}
    definir_pasta_cache(str(escolhida), verboso=False)

    assert deletar_pasta_cache() == str(escolhida)
    assert {p.name for p in escolhida.iterdir()} == do_usuario
    out = capsys.readouterr().out
    assert f"Apagados os dados do CNEFE que estavam em {escolhida}." in out
    assert "A pasta foi mantida" in out

    # sem dados do geocodebr na pasta, nada e apagado
    deletar_pasta_cache()
    assert {p.name for p in escolhida.iterdir()} == do_usuario
    assert "Nada foi apagado" in capsys.readouterr().out


def test_deletar_pasta_cache_nao_apaga_a_pasta_de_trabalho(cache_isolado, monkeypatch, capsys):
    # antes, definir_pasta_cache("") salvava ".", a pasta de trabalho
    projeto = cache_isolado / "projeto"
    _cria_release(projeto)
    (projeto / "analise.py").write_text("", encoding="utf-8")
    (cache_isolado / "config").mkdir()
    (cache_isolado / "config" / "cache_dir").write_text(".", encoding="utf-8")
    monkeypatch.chdir(projeto)

    deletar_pasta_cache()

    assert [p.name for p in projeto.iterdir()] == ["analise.py"]
    # a mensagem mostra o caminho completo, e nao "."
    assert "projeto" in capsys.readouterr().out


def test_deletar_pasta_cache_nao_se_engana_com_dois_pontos_no_caminho(cache_isolado):
    # caminho que passa pela pasta padrao, mas termina fora dela. So pode vir de
    # uma versao antiga, que salvava o caminho como digitado
    minha = cache_isolado / "minha_pasta"
    minha.mkdir()
    (minha / "analise.py").write_text("", encoding="utf-8")
    (cache_isolado / "padrao").mkdir()
    (cache_isolado / "config").mkdir()
    (cache_isolado / "config" / "cache_dir").write_text(
        str(cache_isolado / "padrao" / ".." / "minha_pasta"), encoding="utf-8"
    )

    deletar_pasta_cache()

    assert (minha / "analise.py").exists()


def test_apaga_data_release_antigo_removes_only_stale(tmp_path):
    definir_pasta_cache(str(tmp_path), verboso=False)
    (tmp_path / "geocodebr_data_release_v9").mkdir()
    (tmp_path / "geocodebr_data_release_v8").mkdir()
    (tmp_path / "outra_pasta").mkdir()
    (tmp_path / "backup_geocodebr_data_release_v8").mkdir()

    apaga_data_release_antigo("v9")

    names = {path.name for path in tmp_path.iterdir()}
    assert names == {
        "geocodebr_data_release_v9",
        "outra_pasta",
        "backup_geocodebr_data_release_v8",
    }


def test_apaga_data_release_antigo_missing_dir(tmp_path):
    definir_pasta_cache(str(tmp_path / "vazio"), verboso=False)
    result = apaga_data_release_antigo("v9")
    assert result == str(tmp_path / "vazio")

