# Plan — benchmark of match-type order (issue #127)

**Status:** APPROVED v2 (after 2 adversarial reviews: design validity / measurement and scope) · 2026-11-24
This plan only measures; no package change, no commit. Outcome: a report with the trade-off; the decision
stays with the user. If an order is later adopted, it must be mirrored in Python (`match_types.py`) in the
same PR.

## Context

Issue [ipea/geocodebr#127](https://github.com/ipea/geocodebr/issues/127) (dnasc): the ladder runs
`dn01, da01, pn01, pa01, dn02, …`, so the interpolation `da01` (CEP + locality, approximate number) runs
before `dn02`/`dn03`/`dn04` (exact number, fewer keys). An address that exists exactly in CNEFE but whose
input CEP or bairro differs is returned as `numero_aproximado`. The author suggests running every
exact-number step before any interpolation.

Our range-rule study (report §6) agrees on the size: among CadÚnico rows interpolated today, the exact
(street, number) exists elsewhere for 23% (same CEP 6.5%, same bairro 5.4%, municipality only 11.1%).

The trade-off goes both ways:
- **Gain:** the input CEP/bairro is wrong and the house exists → exact point instead of interpolated.
- **Risk:** CNEFE lacks the house at that CEP/bairro and the same street name + number exists elsewhere
  in the municipality (homonym) → `dn03`/`dn04` send the address far away; `da01` would have stayed close.
- **Cost:** weak-key exact steps run on more rows and both numbered tables stay alive longer.

## Orders under test (frozen)

Only the numbered block changes; `dl*`, `pl*`, `dc*`, `db01`, `dm01` keep their place at the end.

| | Numbered block | Role |
|---|---|---|
| **A** | `dn01 da01 pn01 pa01 · dn02 da02 pn02 pa02 · dn03 da03 pn03 pa03 · dn04 da04` | current |
| **B** | `dn01 dn02 dn03 · da01 pn01 pa01 · da02 pn02 pa02 · da03 pn03 pa03 · dn04 da04` | exact first, only with CEP or locality in the key |
| **C** | `dn01 dn02 dn03 dn04 · da01 pn01 pa01 · da02 pn02 pa02 · da03 pn03 pa03 · da04` | all deterministic exact first (issue's minimum) |
| **D** | `dn01–dn04 · pn01–pn03 · da01–da04 · pa01–pa03` | issue's full suggestion |
| **E** | `dn01 da01 dn02 da02 dn03 da03 dn04 da04 · pn01 pa01 pn02 pa02 pn03 pa03` | alternative already commented in `utils.R`; **performance only**, does not address #127 |

A "move only `dn02`" order is not needed: it is read from B's transitions (A:`da01` → B:`dn02` vs `dn03`).

Checked in the code by the reviewer: all five keep `dn0k` before `da0k`, `pn0k` before `pa0k`/`pl0k`, and
`pn01` before `pn02` (the unique-street table's schema is set by its first creator); the Jaro skip only
needs "before", not "immediately before"; table drops are recomputed from the remaining steps. Effects
specific to D, to be reported: `da*` on the original street pre-empts `pa*`; `pn01`'s per-row Jaro runs on
the whole interpolation mass; both large tables live to the end.

## How the order is switched

Override `all_possible_match_types` in the geocodebr namespace (`unlockBinding` + `assign`), in-process.
It is read only at `geocode.R:600,626-627` and `utils.R:670`. A wrapper around
`reference_match_fun_by_match_type()` logs, per step: name, seconds, rows matched, process working set
(`ps`). The log is on in **every** run (25 timer calls cost nothing). Caveat to state: lazy table
registration is charged to the first step that uses a table. Reuses `00_config.R` / `carregar_geocodebr()`.

## Step 1 — the 10M sample

From `sample_data/cadunico_43M_202312_R.parquet` (`id` is unique, 1..43,882,020): the 10,000,000 rows with
the smallest `hash(id::VARCHAR || 'ordem127')`, saved once to the scratchpad, ordered by `id`. A 1M
sub-sample is the first 1M of the same hash order. One query compares UF and missing-CEP/number shares
with the full file.

## Step 2 — performance (10M, each run in a fresh Rscript process)

- One discarded warm-up run, then **5 rounds × 5 orders as a cyclic Latin square** (each order once in
  each position). Same call as `10_cadunico_43M.R`: `resultado_completo = FALSE`, `resolver_empates = TRUE`.
- Analysis is **per-round ratio X/A** (earlier runs show 8–18% drift between identical runs, so absolute
  medians are not enough). X is called slower/faster only if the ratio is beyond ±10% in at least 4 of 5
  rounds; otherwise "no detectable difference".
- Also reported: rows entering each step (a noise-free cost measure), seconds per step, and the maximum
  working set **during the matching loop** (the process peak was order-blind at 43.9M).
- Optional, only for A and the best candidate: one run each on the full 43.9M (~7 min each), because 10M
  does not stress input-side memory.
- Cost: 26 runs × ~2 min ≈ 1 h.

## Step 3 — results on CadÚnico (descriptive, no truth)

From round 1 of each order (`id, lat, lon, tipo_resultado`), joined in DuckDB. Population of interest:
**rows whose result differs from A**.
- distribution of `tipo_resultado` per order; transition matrix A → X; share of rows that change;
- distance between the A point and the X point per transition (median, p90, % > 100 m, > 500 m, > 1 km).
  This is the truth-free risk proxy: A:`da*` → X:`dn02` (same CEP), → `dn03` (same bairro), → `dn04`
  (municipality only) are reported separately, since the homonym risk differs by class;
- on the 1M sub-sample with `resultado_completo = TRUE`: `empate` rate per transition (an earlier `dn04`
  should multiply ties) and where the exact match was found.

**Gates, on the full 10M outputs** (a failure is reported, not worked around):
- the logged step sequence equals the intended vector;
- every row that is `dn01` in A is `dn01` in every order;
- the set of rows leaving the numbered block (reaching `dl*` or later) is identical across orders;
- no `NaN`/`Inf` coordinates, no duplicated `id`, row count = input.

## Step 4 — ground truth: proposed after Step 3, not run by default

Step 3 shows how much changes and how far; it cannot say which order is right. If a non-trivial share of
changed rows moves > 500 m, I will come back with a short truth design for your OK, built on the existing
CNEFE simulation (`12c_sim_cnefe.R`): H1 (house exists, wrong CEP/bairro — the gain) together with a new
H3 (house removed at its own key, homonym kept — the risk). Known requirements from the review: the removal
rule must be stated per table (else `da03` hits a zero distance), targets must be oversampled where the
number exists elsewhere, break-even is reported per class (same CEP / same bairro / municipality only),
and the simulation cannot rank D vs C or E vs A (it uses exact street names).

## Deliverables

- `13a_amostra10M.R`, `13b_run.R <ordem> <rodada>`, `13c_compara.R` in
  `quality_reports/comparisons/2026-11-22_interpolacao/`; small outputs in `saidas/`, large in the scratchpad.
- pt-BR report `quality_reports/diagnoses/2026-11-24_ordem-match-types.md` with one figure (time ratio and
  rows per step by order; `/dataviz` rules). It states the trade-off; no numeric pass/fail rule.
- Session log updated; `[LEARN]` in `MEMORY.md` only if something new emerges.

## Verification

- Gates of Step 3 pass; transition matrices sum to 10,000,000.
- Every number in the report is regenerated from the saved parquet/CSV by `13c_compara.R`.
- `git status` shows only files under `quality_reports/`; nothing committed.
