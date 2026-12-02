# Plan — ground truth for the match-type order (issue #127): H1 + H3 on A, J, B, G

**Status:** COMPLETED 28/11 (v2, after adversarial review) · 2026-11-28 · to be saved as
`quality_reports/plans/2026-11-28_verdade-ordem-match-types.md`.
Measures only: no package change, no commit. Outcome: a pt-BR section in
`quality_reports/diagnoses/2026-11-24_ordem-match-types.md`. The decision stays with the user.

## Context

Batches 1–2 (10M CadÚnico) showed that moving `dn02`/`dn03` ahead of the interpolation changes 2.6–4.5% of rows.
Those rows go from approximate to exact number, and the point moves a median of ~150 m. Without truth we cannot say
which point is right. Two worlds explain a changed row:

- **H1 (gain):** the house exists in CNEFE and the input CEP or bairro is wrong. The new order finds the house;
  A interpolates on the wrong segment.
- **H3 (risk):** the house is missing from CNEFE at its own, correct key, and the same street + number exists under
  another CEP or bairro (a "homonym"). A interpolates near the true spot; the new order jumps to the homonym.

Candidates: **J** (only `dn02` early), **B** (`dn02`+`dn03` early; K ≈ M ≈ B), **G** (B plus `da02`/`da03` and
`pn02`/`pn03` early). **A** is the baseline. All four keep `dn04 da04` last, so the "municipality only" class is the
same in all of them and is out of scope.

## Facts checked (read-only)

- `dn02` and `dn03` read the same table as `dn01` (`municipio_logradouro_numero_cep_localidade`, "key-1") with fewer
  key columns. `numero_localidade` ("key-3") is read only by `da03`, `pa03`, `dn04` and `da04`.
- Key-3 rows cannot be rebuilt from key-1 when the group spans several CEPs (0.3% of groups); single-CEP groups are 1:1.
- In CNEFE, 954k records share (street, number, CEP) with another bairro and 339k share (street, number, bairro)
  with another CEP. In the CadÚnico audit of rows A interpolates, these two classes are 5.4% and 6.5%.

## Design: one paired population, two truths

Changed by the review: a single population replaces separate H1 and H3 generators. Under the earlier design, the
break-even would have compared two unrelated populations.

**Generator (`14a_sim_ordem.R`).**
1. Pick a CNEFE record **X** that has exactly **one** homonym **H**:
   - class 2: same (street, number, CEP), other bairro;
   - class 3: same (street, number, bairro), other CEP.
2. Remove X from a draft cache, at its own key only.
3. Input = X's own key, with X's street and number.

The same input and output are then scored twice:
- **H3 world:** the truth is X (CNEFE missed the house).
- **H1 world:** the truth is H (the house is H and the input key was wrong).

Δ(π) = (1−π)·Δ_H1 + π·Δ_H3 is then exact on the same rows, where π is the share of gaps among those rows.

**Filters** (counts of what each removes go in the report):
- (a) X's segment (street, CEP, bairro) has other numbers, so A really interpolates there.
- (b) Exactly one homonym at the `dn02`/`dn03` key, so there is no tie resolution.
- (c) Class 3: the number is absent under (street, H's CEP) in every bairro except H's own.
- (d) Homonyms less than 50 m from X are the same house recorded twice. They are kept, but reported apart (and
  excluded from the leakage gate).
- At most one target per (municipality, street); draws by `hash(x::VARCHAR || 'O14…')`.
- About 10k targets per class, plus 200 control rows (house present, correct key) on the normal cache.

**Typo variant** (isolates G):
- The same rows with one letter of the street's last word replaced. Not the first letter of the word.
- Kept only if, after `enderecobr` standardization:
  - Jaro to the true name is above 0.90;
  - the true street is the top Jaro match within (CEP, bairro);
  - the typo is not an existing street in the municipality;
  - `log_causa_confusao` is FALSE.

**Draft cache (H3 removal rule):**
- Key-1: delete X's row.
- Key-3, X's (street, number, bairro) group:
  - single-CEP group: delete the row;
  - multi-CEP group (class 3): set it to the mean of the remaining key-1 rows. This is declared; it matters only
    for rows reaching `da03`/`pa03`/`dn04`/`da04`, which are counted.
- Unnumbered tables: untouched. X still weighs about 1/n in the street point; this is declared, and those tables
  only feed steps after the numbered block.
- Other files: copied unchanged.

## Runs (`14b_run.R <ordem> <exato|typo>`)

- Reuses the order override and per-step log from `13b_run.R`, and the cache override from `12d_run.R`.
- Settings: `resultado_completo = TRUE`, `resolver_empates = TRUE`.
- Exact names: A, J, B and G (by the trace, J = B in class 2 and J = A in class 3; the runs confirm it).
- Typos: A and G, plus J and B on 500 rows as a gate that A = J = B.
- Control and gate: the unmodified package on the normal cache.
- Minutes in total.

## Evaluation (`14c_eval.R`)

**Errors:**
- Error = haversine to the truth point. "Not found" counts as above 500 m, and as 2 km in the capped mean.
- Primary metric: % above 500 m.
- Pre-registered sensitivity: capped mean (2 km) and % above 1 km. Any sign change is flagged.

**Per class × name variant × order:**
- In each world: n, median, p90 and the three metrics.
- Δ = X − A on all rows, with a 95% bootstrap (1,000 replicates, clustered by street).

**Main output — the Δ(π) curve:**
- A grid of π from 0 to 1 with its bootstrap band.
- The range of π where X is better than A (upper bound below 0).
- No ratio CI.
- When Δ_H1 and Δ_H3 have the same sign, the result is "dominates" or "is dominated".

**What it cannot give:** the real π. That has to come from outside, for example the PBH truth set when its file
arrives. The `posicao` mixture estimate is dropped: `posicao` is a property of the input and CNEFE, not of the
truth, so it cannot be identified.

## Gates (a failure is reported, not worked around)

1. The logged step sequence equals the intended order. The unmodified package equals order A on the control rows.
2. Control rows: every order returns `dn01` within 1 m of the truth.
3. Draft cache:
   - every X is absent from key-1, and from key-3 when its group is single-CEP;
   - every H is still present;
   - the row deltas equal the target counts.
4. No output row returns X's removed record. Checked on the record, not on distance.
5. Row count equals the input, ids are unique, and no coordinate is NaN.
6. At least 2,000 rows where B ≠ A per class with exact names, and enough rows where G ≠ A with typos. Otherwise,
   enlarge before evaluating.

## What this cannot show (stated in the report)

- **The real H1/H3 mix:** the curve says "B is better than A if fewer than x% of the changed rows are CNEFE gaps".
- **Built-in symmetry:** the two worlds are mirror images, so the break-even sits near 50%. It moves only through
  A's interpolation error and through ties, and that is the honest finding, not an artefact to hide.
- **Out of scope:** classes 1 and 4, and orders C/D/H/I/O.

## Deliverables

In `quality_reports/comparisons/2026-11-22_interpolacao/`:
- `14a_sim_ordem.R`, `14b_run.R`, `14c_eval.R`;
- `14d_figura.R`: Δ(π) per class and order, following `/dataviz`. The palette validator is not run (no node).

Small outputs go in `saidas/`, large ones in the scratchpad. Also: a pt-BR report section "Verdade simulada
(H1 + H3)", the session log, and a `[LEARN]` entry only if something new comes up.

## Verification

- Gates 1–6 pass, printed in `saidas/ordem_verdade_portoes.txt`.
- Every number in the report is regenerated from saved files by `14c_eval.R`.
- `git status` shows only files under `quality_reports/`, plus `MEMORY.md` if a `[LEARN]` is added. Nothing is
  committed.
