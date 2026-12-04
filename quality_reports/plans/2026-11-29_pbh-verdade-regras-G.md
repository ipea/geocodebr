# Plan — PBH ground truth for G's two rules (issue #127)

**Status:** COMPLETED v2 (after adversarial review) · 2026-11-29 · on approval, saved as
`quality_reports/plans/2026-11-29_pbh-verdade-regras-G.md`. This plan only measures: no package change, no commit.
The outcome is a pt-BR section in `quality_reports/diagnoses/2026-11-24_ordem-match-types.md`. The decision on the
order stays with the user.

## Context

G differs from B by two rules:

- **R1:** `da02`/`da03` run before `pn01`/`pa01`. An exact street name under a looser key beats a similar name at the
  input's key.
- **R2:** `pn02`/`pn03` run before `pa01`/`pa02`. A fuzzy name with the exact number under a looser key beats
  interpolation at the input's key.

The CNEFE simulation (28/11) gave only conditional tie points π\*, and R1 was never tested. The PBH registry
(`data_bh/enderecos_bh.csv`) has coordinates that do not come from CNEFE. It allows a test on real CadÚnico input from
Belo Horizonte, where the real mix of wrong keys and CNEFE gaps is already present.

**Change from v1 (review):** v1 linked the input to PBH by an exact name that is unique in the city. That link
applies G's own rule without a key, so it is biased toward G. Same-name cases are where G is risky, and the link
drops or mislabels exactly those. It also gave R2 no clean truth.

v2 never links the raw input. It asks, for each side's own answer, whether the house exists there.

## Facts checked (read-only, 29/11)

**PBH file:**
- 764,083 rows. `data.table::fread` reads it cleanly; DuckDB's sniffer fails.
- Every point parses and falls in BH in EPSG 31983.
- CEP is stored as `30170137.0`; 9,110 rows have none.
- Flags: 53,909 rows are "Número Inválido"; 166,462 have `EXISTENCIA_NUM_LOCAL = "Não"` and 77,224 "a confimar".

**CadÚnico, 43.9M rows:**
- 320,977 rows in BH (`code_muni = 3106200`).
- 10M sample, BH rows where B ≠ G:
  - R1: about 150 (B `pn01`/`pa01`/`pn02`/`pa02` → G `da02`/`da03`);
  - R2: about 277 (B `pa01`/`pa02` → G `pn02`/`pn03`).
- On all BH rows that scales to about 650 R1 and 1,200 R2.

**CNEFE numbered table, BH:** 463,847 rows.

## Design

**1. PBH preparation (`15a_pbh_prep.R`).**
- Read with `fread`, reproject to EPSG 4674 with `sf`, and clean the CEP to 8 digits.
- Truth set: exclude "Número Inválido" and `EXISTENCIA_NUM_LOCAL = "Não"`. Keep "a confimar" in the main run;
  excluding it is the sensitivity run.
- Ignore the letter. Collapse records with the same (PBH street id, number) that lie within 30 m of each other.

**2. Street crosswalk CNEFE → PBH, spatial, no string matching.**
- Each CNEFE street segment (street, CEP, localidade) maps to the PBH street id with the most PBH points within 30 m of
  its CNEFE points.
- Coverage is reported.

**3. Runs (`15b_run_bh.R`).**
- Orders B and G on all 320,977 BH CadÚnico rows, `resultado_completo = TRUE`.
- Uses the override from `13b_run.R`; the cache is untouched.
- A runs only on 1,000 rows, for the equivalence check in gate 1.

**4. Affected rows and cells.**
- Rows where B and G differ are grouped by (B type, G type) into four cells:
  - R1-`da02` and R1-`da03`;
  - R2-memo: `pn02`/`pn03` reuse the street that `pn01` stored, so the question is really "the number exists only
    outside the input's bairro or CEP";
  - R2-fresh: no stored street, so `pn02`/`pn03` run a new search.
- Memo vs fresh is told apart by whether G's street equals B's street.

**5. Truth by existence, the same test for both sides (`15c_eval.R`).**
- For each side, take its street (from `logradouro_encontrado`, through the crosswalk) and its point.
- Look for the input number on that PBH street: the nearest record with that number, within 500 m of the side's
  point.
- Classify each row:

  | Class | Meaning |
  |---|---|
  | **only-B** | The house exists where B looked. G's jump was wrong; it is a CNEFE gap or a name variant. |
  | **only-G** | The house exists only where G looked. The input key or name was wrong. |
  | **both** | Real ambiguity. Reported as a share, never dropped. |
  | **neither** | The number does not exist on either street in PBH. Reported. |

- **Main results per cell:**
  - the shares of only-B, only-G, both and neither;
  - the estimated real π: π̂ = only-B / (only-B + only-G), compared with the tie points π\* from the 28/11
    simulation;
  - the share of rows where B's and G's points are less than 30 m apart (rows that carry no information).
- **Secondary results:**
  - error distance of each side's point to the house found, on only-B and only-G rows, and on "both" rows when both
    sides find the same PBH record (one house, two guesses);
  - the share of rows with G's point closer, with a sign test clustered by street (1,000 bootstrap replicates).
- **Plausibility check:** on only-G rows, how often the input CEP or bairro differs from the PBH record's. It should be
  high.

**6. Power, stated before the run.**
- Minimum detectable effect: about ±8 points in "share of rows where G is closer", at n ≈ 300 rows per cell.
- A cell needs at least 50 distinct streets; below that, its result is reported as underpowered, with no verdict.

## Gates (a failure is reported, not worked around)

1. **Order and equivalence:** the logged step sequence equals the intended order, and the unmodified package equals A
   on 1,000 rows.
2. **Output shape:** rows = input, ids unique, no NaN.
3. **Crosswalk:** at least 95% of CNEFE streets on affected rows are mapped. Coverage is reported for B's streets and
   G's streets separately (asymmetry check).
4. **Lookup failures** (street not mapped, so no lookup): their share, split by B side and G side.
5. **Hand check:** 20 rows per cell, oversampling same-name cases, printed with the input, both answers and the PBH
   record found.
6. **Noise floor:** PBH ↔ CNEFE distance on rows both orders resolve by `dn01`. This is reported only, not a stop
   rule; near 0 m would mean CNEFE draws on PBH.

## What this cannot show

- **One city.** Belo Horizonte is a large, well-addressed capital.
- **PBH completeness is assumed.** If PBH misses a house too, an only-G row could be a "neither" in reality. The share
  of "neither" bounds this.
- **No timing,** and no order A vs B (cut as scope creep, except for the gate).

## Cut after review

- The v1 link that is exact and unique across the city.
- The fuzzy sensitivity link (it is circular).
- Test 2 (PBH records as input).
- The A vs B comparison.
- The median Δ as the headline result.

## Deliverables

- `15a_pbh_prep.R`, `15b_run_bh.R`, `15c_eval.R` and `15d_figura.R`, in
  `quality_reports/comparisons/2026-11-22_interpolacao/`. The figure follows `/dataviz`; the palette validator is not
  run because node is not installed.
- Large outputs go in the scratchpad; small ones in `saidas/`.
- The report section "Verdade PBH (Belo Horizonte)", the session log, and a `[LEARN]` entry only if something new
  comes up.
- **Recommended, needs your OK:** add `data_bh/` to `.gitignore` (a 132 MB untracked file inside the repo).

## Verification

- Gates 1–6 are written to `saidas/pbh_portoes.txt`.
- Every number in the report is regenerated by `15c_eval.R`.
- `git status` shows only `quality_reports/` files (plus `.gitignore` if approved). Nothing is committed.
