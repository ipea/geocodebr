from __future__ import annotations

import atexit
import shutil
import tempfile
import uuid
from collections.abc import Iterable
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

import requests
from tqdm import tqdm

from .cache import apaga_data_release_antigo, listar_pasta_cache
from .constants import ALL_CNEFE_FILES, DATA_RELEASE
from .errors import GeocodeBRError
from .messages import message_downloading_cnefe, message_using_local_cnefe

MAX_DOWNLOAD_WORKERS = 8


def download_cnefe(
    tabela: str | Iterable[str] = "todas",
    verboso: bool = True,
    cache: bool = True,
) -> str:
    """Faz o download dos dados do CNEFE.

    Faz o download de uma versão pré-processada e enriquecida do CNEFE
    (Cadastro Nacional de Endereços para Fins Estatísticos) que foi criada
    para o uso deste pacote.

    Parameters
    ----------
    tabela : str ou Iterable[str], opcional
        Nome de uma ou mais tabelas a serem baixadas. Pode ser uma única
        string ou uma lista de strings. Por padrão, baixa `"todas"` as
        tabelas de referência do CNEFE (não pode ser combinado com outros
        nomes). Os nomes válidos são os mesmos nomes-base dos arquivos
        `.parquet` distribuídos pelo pacote (e.g. `"municipio_cep"`,
        `"municipio_logradouro_cep_localidade"`).
    verboso : bool, opcional
        Indica se mensagens devem ser exibidas durante o download dos dados
        do CNEFE. O padrão é `True`.
    cache : bool, opcional
        Indica se os dados do CNEFE devem ser salvos ou lidos do cache,
        reduzindo o tempo de processamento em chamadas futuras. O padrão é
        `True`. Quando `False`, os dados do CNEFE são baixados para um
        diretório temporário, apagado quando a sessão do Python termina.

    Returns
    -------
    str
        O caminho para o diretório onde os dados foram salvos.
    """
    if not isinstance(tabela, Iterable):
        raise TypeError("`tabela` deve ser uma string ou lista de strings.")

    files = _select_files(tabela)
    urls = [
        f"https://github.com/ipeaGIT/padronizacao_cnefe/releases/download/{DATA_RELEASE}/{file}"
        for file in files
    ]

    if cache:
        apaga_data_release_antigo(DATA_RELEASE)
        cache_dir = Path(listar_pasta_cache())
    else:
        cache_dir = Path(tempfile.mkdtemp(prefix="geocodebr_temp"))
        # como no R, onde o tempdir() da sessao e apagado no fim dela. Nao da
        # para apagar antes: o caminho e devolvido a quem chamou
        atexit.register(shutil.rmtree, cache_dir, ignore_errors=True)

    data_dir = cache_dir / f"geocodebr_data_release_{DATA_RELEASE}"
    data_dir.mkdir(parents=True, exist_ok=True)

    # um arquivo incompleto conta como ausente e e baixado de novo
    to_download = [
        (url, data_dir / file)
        for url, file in zip(urls, files)
        if not _parquet_completo(data_dir / file)
    ]

    if not to_download:
        message_using_local_cnefe(verboso)
        return str(cache_dir)

    message_downloading_cnefe(verboso)
    _download_files_parallel(to_download, verboso=verboso)

    return str(cache_dir)


def _select_files(tabela: str | Iterable[str]) -> list[str]:
    if tabela == "todas":
        return ALL_CNEFE_FILES.copy()

    valid = {Path(file).stem: file for file in ALL_CNEFE_FILES}
    tabelas = [tabela] if isinstance(tabela, str) else list(tabela)
    invalidas = [t for t in tabelas if t not in valid]
    if invalidas:
        options = ", ".join(sorted(valid))
        invalidas_str = ", ".join(map(str, invalidas))
        raise ValueError(
            f"`tabela` deve ser 'todas' ou um vetor com uma ou mais das "
            f"seguintes opções: {options}. Valores inválidos: {invalidas_str}."
        )
    # Lista vazia (character(0) no R) e valida: devolve [] sem baixar nada.
    # dict.fromkeys(): uma tabela repetida e baixada uma vez so, como no R
    return [valid[t] for t in dict.fromkeys(tabelas)]


def _download_files_parallel(
    to_download: list[tuple[str, Path]], verboso: bool = True
) -> None:
    # Baixa os arquivos concorrentemente. Os downloads sao I/O-bound, entao
    # threads bastam: o requests libera o GIL enquanto espera a rede. Cada
    # thread chama requests.get direto (Session descartavel), sem estado
    # compartilhado entre elas -- logo nao ha race condition.
    #
    # Espelha perform_requests_in_parallel() em r-package/R/download_cnefe.R,
    # que usa httr2::req_perform_parallel(). Isolado numa funcao propria para
    # facilitar mock nos testes.
    max_workers = min(len(to_download), MAX_DOWNLOAD_WORKERS)

    with ThreadPoolExecutor(max_workers=max_workers) as pool:
        futures = [pool.submit(_download_file, url, dest) for url, dest in to_download]
        erros = []
        for future in tqdm(as_completed(futures), total=len(futures), disable=not verboso):
            try:
                future.result()
            except Exception as exc:  # noqa: BLE001 -- agrega e reporta no fim
                erros.append(exc)

    if erros:
        raise GeocodeBRError(
            "Não foi possível baixar os dados do CNEFE. Verifique a conexão com a "
            "internet (inclusive proxy ou firewall) e o espaço livre em disco, e "
            "tente novamente."
        ) from erros[0]


def _download_file(url: str, dest: Path) -> None:
    # O arquivo e baixado com um nome temporario e so recebe o nome final se
    # estiver completo. O nome e unico, para que duas sessoes baixando ao mesmo
    # tempo nao escrevam no mesmo arquivo. Espelha download_files() em
    # r-package/R/download_cnefe.R
    tmp = dest.with_name(f"{dest.name}_{uuid.uuid4().hex}.part")
    try:
        with requests.get(url, stream=True, timeout=120) as response:
            response.raise_for_status()
            with tmp.open("wb") as file:
                for chunk in response.iter_content(chunk_size=1024 * 1024):
                    if chunk:
                        file.write(chunk)
        # e.g. pagina de erro que um proxy devolve com status 200
        if not _parquet_completo(tmp):
            raise GeocodeBRError(f"Arquivo incompleto: {dest.name}")
        try:
            tmp.replace(dest)
        except OSError:
            # no Windows, falha se outra sessao terminou antes e esta lendo o
            # arquivo. Nesse caso o arquivo final ja esta completo
            if not _parquet_completo(dest):
                raise
    finally:
        tmp.unlink(missing_ok=True)


def _parquet_completo(path: Path) -> bool:
    """Todo arquivo parquet completo termina com os 4 bytes ``PAR1``.

    Arquivos que não existem, ou menores do que o menor parquet possível,
    contam como incompletos.
    """
    if not path.is_file() or path.stat().st_size < 12:
        return False
    with path.open("rb") as file:
        file.seek(-4, 2)
        return file.read(4) == b"PAR1"

