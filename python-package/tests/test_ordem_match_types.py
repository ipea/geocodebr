"""Paridade da ordem do laço de matching entre os pacotes R e Python.

A ordem das etapas (``all_possible_match_types`` em ``r-package/R/utils.R``) define
o resultado do ``geocode()``. Este teste lê o vetor direto do fonte R e exige que
``ALL_POSSIBLE_MATCH_TYPES`` seja idêntico, sem precisar de ``Rscript``. As
invariantes da ordem são testadas no pacote R (``test-utils.R``).
"""

import re
from pathlib import Path

import pytest

from geocodebr.match_types import ALL_POSSIBLE_MATCH_TYPES

RAIZ_REPO = Path(__file__).resolve().parents[2]
UTILS_R = RAIZ_REPO / "r-package" / "R" / "utils.R"
SEM_CHECKOUT_R = not UTILS_R.exists()


def _ordem_do_r(texto: str) -> list[str]:
    # tira comentários (o bloco tem etapas comentadas, como #"pn04", e um vetor
    # alternativo inteiro comentado logo abaixo); não há '#' dentro de strings ali
    sem_comentarios = "\n".join(linha.split("#", 1)[0] for linha in texto.splitlines())
    m = re.search(r"^all_possible_match_types\s*<-\s*c\((.*?)\)", sem_comentarios, re.MULTILINE | re.DOTALL)
    assert m, "all_possible_match_types não encontrado em r-package/R/utils.R"
    return re.findall(r'"([a-z]{2}\d{2})"', m.group(1))


@pytest.mark.skipif(SEM_CHECKOUT_R, reason="checkout não inclui r-package/ (ex.: pacote instalado do PyPI)")
def test_ordem_igual_ao_pacote_r():
    ordem_r = _ordem_do_r(UTILS_R.read_text(encoding="utf-8"))
    assert len(ordem_r) == 25
    assert len(set(ordem_r)) == 25
    assert ordem_r == list(ALL_POSSIBLE_MATCH_TYPES)


def test_parser_ignora_etapas_comentadas():
    texto = '\n'.join([
        "all_possible_match_types <- c(",
        '  "dn01",',
        '  "da04", #"pn04", "pa04", # too costly',
        '  "dl04", # pl04",  # too costly',
        '  "dm01"',
        ")",
        "# all_possible_match_types <- c(",
        '#   "xx01"',
        "# )",
    ])
    assert _ordem_do_r(texto) == ["dn01", "da04", "dl04", "dm01"]
