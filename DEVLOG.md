# obus development log

Dated development history: root causes, verification evidence, and the
reasoning behind non-obvious decisions. `AGENTS.md` documents obus's
*current* state (working principles, scope, architecture) and does not
carry this kind of narrative; `TODO.md` tracks only what's currently open.
Git commit messages remain the most granular record -- entries here are a
longer-form, human-browsable index of the same history.

Chronological, oldest first (new entries get appended at the bottom, like a
lab notebook).

This file was split out of `TODO.md` on 2026-09-04, which had grown to 1,156
lines of which four fifths was history. The convention follows opus's, which
had already made the same split.

---

## 2026-08-31 -- verification record against the full archive

The HL logic was re-derived from `obus_retired`'s final state and checked
against ICES primary documentation. What was done and found:

- **`obus_retired` master is the authoritative version.** All HL work was done
  on `explore/hl-tidy-redesign` and fast-forward merged (branch tips
  identical). `claude/jolly-lumiere-bffdbc` is 12 commits behind, pre-split,
  and still carries bug #1 unfixed. No dangling commit touches HL code. Its
  worktree is gone.
- **All 21 synthetic regression tests ported and passing** — they encode all
  three bugs `obus_retired` found and fixed.
- **All 4 hand-verified real-data cases from its dev notes pass** on the full
  archive (Can-Mar sex duplication → 2; BITS cross-sex collision → 4; NS-IBTS
  SpeciesCategory 11+12 → 660; NS-IBTS weight dedup → matches).
- **Mismatch composition tracks the benchmark**: R 44,625 / C 21,862 / S 135 /
  P 60 against the retired R 44,568 / C 21,865 / S 134 / P 62.

### Bugs found and fixed in this pass

0. **`DataType == "R"` + missing `SubsamplingFactor` was coalesced to 1.**
   Inherited from the DATRAS R package. The official field descriptions make
   the field **mandatory**, define `1` as the specific claim *not subsampled*,
   and instruct submitters that a field with no information is submitted as
   `-9` — so `NA` means "no information", a different statement from `1`. The
   coalesce silently converted "raising factor unknown" into "catch fully
   measured", understating `n_haul` wherever the true factor exceeded 1. Now
   propagates `NA`. Costs 24,298 length rows (0.17%), 0.003% of total
   `n_haul`; 98% Can-Mar. Note the earlier figures quoted from
   `obus_retired`'s notes (5.35% of BTS's R rows, 2.46% of NS-IBTS's) counted
   *all* R rows including catch-totals rows that never reach the arithmetic —
   restricted to length rows, BTS is zero and NS-IBTS is 37 (0.00%).

1. **`NULL = NULL` in the lazy reconciliation join (serious, mine).** SQL
   treats `NULL = NULL` as unknown, so every NA-`sex` row — 54% of HL — failed
   to match its own length-derived expectation, never reconciled, and fell to
   the fallback collapse, undercounting. `obus_retired` never hit this because
   its build collected eagerly first; making the build fully lazy made the SQL
   semantics live. Its own dev notes flag the same trap, but only for
   validation scripts. Fixed with `na_matches = "na"` (renders as
   `IS NOT DISTINCT FROM`). Caught by the BITS gold case returning 3, not 4.
2. **`DevelopmentStage` missing from the record key.** ICES defines
   `TotalNumber` and `SpeciesCategoryWeight` per *"haul, species, sex, devstage
   and subsampling category"*; `obus_retired` cites the same five-part key in
   its own notes but its code used four. 289 groups span >1 devstage, 21 with
   colliding `TotalNumber` (+29 fish archive-wide). Now in the key for counts,
   and a grain column on `HL_length` (5,476 groups were being summed together).
   Weight is deliberately still not keyed on devstage or sex — DATRAS
   demonstrably repeats one weight across those rows whatever its spec says.
3. **`n_measured`/`p_females` computed at the wrong grain.** Both were computed
   at `.id x aphia` and joined onto a `.id x aphia x SpeciesValidity` table, so
   the same value was repeated onto every record-type row — the exact mixing
   ICES warns against. Now computed at the table's own grain. Visible fix: the
   BITS case reports `n_measured` 219 on the validity-`"1"` row that carried
   the lengths and `0` on the validity-`"4"` "total number only" row; both
   previously said 219.

### Both tables are now exactly unique at the ICES record key

Verified 0 duplicated groups: `HL_length` at `.id x aphia x length_mm x
length_cm x accuracy x LengthType x sex x DevelopmentStage x SpeciesValidity`
(14,001,605 rows); `HL_summary` at `.id x aphia x SpeciesValidity`.

### The benchmark statistic is knife-edge — do not over-read it

13,829 groups sit at a difference of **exactly 0.5**, so the `> 0.5` tolerance
`obus_retired` measured its 3.5% at lands directly on a cluster. The count
drifts ~±10 between identical runs purely from the order DuckDB's parallel
`sum()` adds length classes. **Superseded 2026-08-31** — the tolerance framing was itself the wrong tool.
See "Where the two routes disagree" in `vignettes/articles/catch-tables.qmd`:
compare in submission units and count whole fish. 89.01% reconcile exactly,
7.14% differ by less than one fish (arithmetic, excluded), and **3.85% differ
by at least one fish** — the figure to quote.

## 2026-08-31 -- `-9` in HL: what it means, and why it is NULL

Raised while asking whether the NA-in-joins problem should be solved by
keeping `-9`. It should not, and the reason turns out to be a deliberate,
well-drawn opus policy rather than a loss.

**The meanings**, read from the dictionary embedded in the parquet footer
(`opus::op_enums("HL", column = ...)`):

    SpeciesSex        -9 = "not sampled"      (vs U = "Unidentified")
    DevelopmentStage  -9 = "No information"

**The raw archive contains zero `-9` in HL** — not in the character join keys
and not in any numeric field. Every one is NULL.

**That is opus policy, and it is principled.** `op_sentinels()` carries a
`resolution$labels_meaning_absent` list — "not known", "not available",
"not provided", **"not sampled"**, "missing value", **"no information"**,
"unknown", "na" — and nulls any `-9` whose vocabulary label matches. Both HL
labels match it literally. The complementary `resolution$keep` list preserves
`-9` for exactly three fields, and the line between them is coherent:

| field | `-9` label | kept? |
|---|---|---|
| `HH/LT Tickler` | "No ticklers are allowed" | keep — asserts a fact about the gear |
| `CA AgePlusGroup` | "No plus group" | keep — asserts a fact about the reading |
| `HH/LT DataType` | "Invalid hauls" | keep — asserts a classification |
| `HL SpeciesSex` | "not sampled" | null — asserts the *absence* of an observation |
| `HL DevelopmentStage` | "No information" | null — asserts nothing |

Keep a sentinel that states something; null one that states nothing. Nothing
to raise upstream, and nothing for obus to change.

**It also validates obus's own documentation.** `dr_HL_length()`'s roxygen
says `sex` is `NA` for "never assessed" and keeps `"U"` (assessed,
undetermined) distinct from it. Given `-9` = "not sampled" nulls to `NA`,
that reading is exactly right — the `NA` level of the `sex` grain is a
meaningful category, not merely missing data, which is why it earns its own
row rather than being dropped.

**Still not a reason to use `-9` as a join key.** `na_matches = "na"` is
exact, explicit, and renders as SQL's own `IS NOT DISTINCT FROM`.
Substituting a sentinel to make `=` work would put a non-value into the value
space of numeric fields that are summed (`TotalNumber`,
`SpeciesCategoryWeight`), silently corrupting totals rather than merely
failing to match — trading a loud join bug for a quiet arithmetic one.

## 2026-08-31 -- the HL_summary/HL_length disagreement, properly classified

Redone after the first attempt used relative-magnitude buckets — which is the
error `obus_retired`'s own notes warn about: a summary statistic cannot tell
arithmetic apart from a miscount. Full write-up in
`vignettes/articles/catch-tables.qmd`. Two method points that did the work:

1. **Compare in submission units.** `DataType == "C"` scales both sides by
   `HaulDuration/60`, so a real one-fish gap in a 30-minute haul reads as 0.5
   and hides under any sub-unit tolerance. The earlier 3.37% figure was wrong
   in both directions — it counted sub-unit arithmetic as disagreement *and*
   missed real C-type gaps.
2. **A sub-unit gap is arithmetic, categorically.** A non-integer raising
   factor on integer counts cannot give an integer; the reported
   `TotalNumber` is one. No magnitude judgment needed, and it belongs out of
   the statistic entirely.

Result: 89.01% exact, 7.14% arithmetic (excluded), **3.85% real** (73,596
groups). And the real part is two populations, which any single statistic
blends into a meaningless middle:

- **1-2 fish, direction ~50/50** (32,034 groups, 44%) — two independent counts
  of one haul. Not an error in either table.
- **6-50 fish, 81-86% one-directional** (3,891 groups, 5%) — systematic
  under-raising. **The part actually worth chasing.**
- **Can-Mar** (30,214, 41%) — median 13 fish, 98% directional, known
  provider-side conversion.
- **>50 fish** (462, 0.6%) — direction *flips*, 61.5% length-sum-higher; NSSS
  100% and PT-IBTS 95%. Consistent with duplicated length rows.

- [x] **Schema-pin test added** (`tests/testthat/test-published-schema.R`,
      2026-09-01). Pins the published column names of HL_summary, HL_length,
      hl_flag, hl_flag_code and species, the dr_con()/dr_con_raw() table sets,
      and `.id`'s value. Verified by simulating a `w_haul` -> `w_catch` rename;
      it fails with a column-by-column diff.

      **Scope corrected the same day.** This was first justified as the defence
      against silent renames, using `n_haul` -> `n_totalnumber` as the example.
      That example does not hold. `n_haul` in HL_length is a DIFFERENT quantity
      (raised length frequency) from HL_summary's reported `TotalNo`, and every
      `n_haul` reference in imbus and datrasdoodle2 turned out to be to the
      length-derived one, which never changed. Distinct names for distinct
      quantities was a fix, not a hazard. The rename broke nothing.

      What the test is actually worth: a guard against ACCIDENTAL renames and
      reorderings during refactoring, and — via its online half — against a
      published file drifting behind its source, which did happen here.

- [ ] **Schedule a render of the consumers. This, not schema pinning, is the
      real fix.** The drift that actually broke imbus and datrasdoodle2 was
      REMOVED FUNCTIONS (`dr_HL_standardised()` x30, `dr_get()` x15, the
      `dr_check_*` family), and those fail loudly the moment anything runs
      them. Nothing noticed because nothing re-executes obus: measured across
      imbus, **0 obus calls inside executable chunks, 53 in prose**. A weekly
      CI render of either consumer would have caught the lot on day one.

- [ ] **Chase the 6-50 fish directional bucket (~3,900 groups).** Same
      signature as Can-Mar's lost raising factor but in surveys with no known
      conversion event. This is the real open question, and it is two orders
      of magnitude smaller than the headline rate made it look.

## 2026-09-01 -- official-document audit

15-agent audit of every ICES primary source in `imbus/DATRAS/external`, with two
adversarial verifiers re-checking quotes against sources and recomputing every
figure. Written up in `vignettes/articles/catch-tables.qmd`. Headlines:

**obus reads the documents correctly; the documents are the broken party.**
`TotalNo=SUM(HLNoAtLngt)` in the field descriptions is a defect, disproved from
inside the same workbook: its own `Example file` sheet shows
`TotalNumber = 9766.059` against `sum(NumberAtLength) = 237`, `NoMeas = 237`,
`SubFactor = 41.207` — i.e. 237 x 41.207, the *raised* sum. Corroborated by the
FAQ's DataType R rule, its Annex I, and both its worked examples. The stale
fragment survives a March-2024 rewrite of the same cell.

**ICES's own index procedures never read `TotalNo`** (zero hits in
`Indices_Calculation_Steps_IBTS/BITS`); they raise the length frequencies —
which is `dr_HL_length()`. But it is NOT true that ICES never consumes it:
WKDATR13 (2013) 3.2.1.3 agreed exactly this comparison as a submission check,
with a worked 2,473-fish example, and WKABSENS 2021 step 17a uses `TotalNo` as
a fallback. What no document states is what a *user* should do when the two
disagree.

**`TotalNo`'s scope is documented three incompatible ways** — FAQ (2014 on) per
species x sex x category; spreadsheet (<=2023) haul x species; spreadsheet
(2024 on) per species x sex x devstage x category. Both submitter conventions
are in the archive with nothing marking which a row follows. obus's hybrid
dedup is an arbitration between mutually exclusive published rules, not a
deviation from one.

**obus's DataType C handling has published precedent** — WKABSENS 2021 3.3
step 17 gives the HaulDur/60 multiplier verbatim. One genuine divergence: its C
multiplier is HaulDur/60 *only*, with no `SubFactor` term, where obus also
multiplies by `SubsamplingFactor`.

- [x] **FIXED for DataType P (2026-09-01) — was inflated for 1,702 haul x species groups
      (428,460,564 g, 1.81% of all weight mass).** Weight repeated across
      `SpeciesCategory` is summed once per category. Under `DataType` P this is
      the documented convention ("CatCatchweight value is same in each
      subcategory"), so 1,491 P groups are affected — close to 29% of all P
      weight mass, because sub-category sampling is used precisely on the big
      catches. A further 211 R groups are affected and are **undocumented**,
      135 of them NS-IBTS 2025 Q3 GB platform 74E9. Worked case:
      `NS-IBTS:2016:1:GB-SCT:748S:GOV:12:12` aphia 126437 returns
      `w_haul = 210,600 g` for a 105,300 g catch.

      **A fix must be DataType-conditional.** For `R` the NL control case in
      ICES's own worked spreadsheet proves summing weight over `CatIdentifier`
      is correct (ratio 1.0), so simply dropping `SpeciesCategory` from the key
      would break `R`. The count path is unaffected: for all 1,491 P blocks the
      underlying length frequencies differ.

      Left unfixed deliberately — the user's instruction is that the functions
      stay as they are pending a decision.

- [ ] **Verify the published parquets against a fresh build.** `data-raw/raw`
      and `data-raw/to_https` were cleaned during the audit. The server copies
      carry the current schema (`n_totalnumber`, `DevelopmentStage`), but a
      rebuild is needed to confirm they match the current code byte-for-byte.

## 2026-09-01 -- the flag tables

`hl_flag.parquet` + `hl_flag_code.parquet`, built by
`data-raw/DATASET_hl_flag.R` from `data-raw/hl_flag_code.csv`. Long format,
one row per `.id x aphia x code`, only for records that carry a code; the
lookup is a 15-row CSV that is edited by hand and is where the judgement sits.

Kept as separate files rather than columns in the products: `HL_length` is
~200 MB, and the flags encode current *understanding* while the data does not
change, so revising a code costs a 12 MB republish rather than a 200 MB one.

**`kind` is the column to filter on**, because most flagged records are not
defects:

| kind | groups | meaning |
|---|---|---|
| `property` | 1,050,534 | a fact about the record (no lengths, no weight, factor absent) |
| `intrinsic` | 185,246 | the two totals legitimately differ; neither table is wrong |
| `suspect` | 20,332 | likely a submission problem, direction known |
| `unexplained` | 4,296 | flagged, mechanism not established |
| `inflated` | 1,700 | obus's own output overstates a value |

Only **22,031 of 2,291,457 groups (0.96%)** carry `inflated` or `suspect`.

ICES's D2.2 guideline settled two things the codes rest on: the count chain is
`NumberAtLength --SUM--> SubsampledNumber --x SubsamplingFactor--> TotalNumber`
(so obus's raising is right and `TotalNo=SUM(HLNoAtLngt)` is the error), and
the DataType P raising factor IS category weight / sample weight, which is
*why* the category weight repeats across pseudocategory rows.

- [x] **Published `hl_flag` and `hl_flag_code`** (2026-09-01 21:05 GMT). Verified
      against the server: 1,262,108 rows, 15 codes, `kind` breakdown matches the
      local build, spot-check on the worked weight case returns the right codes.
      `dr_con("hl_flag")` and `dr_con("hl_flag_code")` work with no `path`.

      **The `kind` assignments are accepted as they stand**, including the two
      that were flagged as arguable: `CNT_RAISE_LOST` = `suspect` (20,004 groups,
      overwhelmingly Can-Mar, with an explicit "prefer the reported total"
      recommendation) and `CNT_C_SMALL` = `intrinsic` (10,004 groups, a heuristic
      that cannot be proven per individual record). Do not reopen these without
      new evidence.
- [ ] **`CNT_OTHER` (3,949) and `CNT_DIRECTIONAL` (249) are the unexplained
      residue.** Everything else now has either a mechanism or a reason not to
      worry. This is the remaining analytical question, and it is two orders of
      magnitude smaller than the headline disagreement rate suggested.

## 2026-09-01 -- the DataType P weight fix

`dr_HL_summary()` now deduplicates catch weight on the **main** category under
`DataType == "P"`, not on the reported `CatIdentifier`.

ICES's own guidance makes this structural: a pseudocategory's raising factor
**is** category weight / sample weight (290.1 / 122.1988 = 2.374 in its worked
haddock example), so the category weight necessarily sits on every
pseudocategory row. `CatIdentifier` is a two-part code under `P` — verified,
every P code in the archive is exactly two digits (11-14, 21-23, 31).

**Effect: 1,458 groups changed, 409,946,801 g removed (1.73% of all `w_haul`
mass), every change a decrease and none an increase.** The worked case
`NS-IBTS:2016:1:GB-SCT:748S:GOV:12:12` aphia 126437 went from 210,600 g to
105,300 g for a 105,300 g catch. `HL_length` and `n_totalnumber` are untouched;
the count cross-check is unchanged at 3.85%.

Two regression tests, both from ICES's worked examples: the haddock case
(expects `991 + 290100`, not `+ 290100` twice) and the `R` control case
(expects 1,950 + 572,030 **summed**, guarding against over-collapsing).

**Deliberately NOT extended to `DataType R`.** 209 groups there also repeat a
weight across categories, but the cause is not established: 135 are a single
vessel-year (NS-IBTS 2025 GB 74E9), and of the 29 where `TotalNumber` differs,
some ties are implausible (two categories both exactly 9992 g) and some
plausible (two tiny catches both 12 g). Worth 485,711 g, 0.1% of the P defect.
They stay flagged. A `TotalNumber`-based discriminator was considered and
rejected — `TotalNo` and `CatCatchWgt` are independent fields, and one
repeating says nothing reliable about the other.

## 2026-09-01 -- published

All six parquets republished after the DataType P weight fix, and verified
against the server: worked case `w_haul` = 105,300 g (was 210,600), row counts
match the local build on all five tables, and the flag lookup is consistent
with the data again.

Two flag codes were re-tiered by the fix:

| code | was | now | why |
|---|---|---|---|
| `WGT_CAT_REPEAT_P` | `inflated` | `property` | obus collapses these correctly now; the repetition is a real feature of the submission, but `w_haul` is right |
| `WGT_CAT_REPEAT_R` | `inflated` | `unexplained` | "inflated" claimed more than is known — whether summing those 209 is wrong is unresolved |

**There are no `inflated` records left**, because obus no longer inflates
anything. Defect-flagged groups (`suspect`): 22,031 -> 20,332.

## 2026-09-01 -- `n_haul` in HL_summary

`HL_summary` now carries **both** routes to a catch total, side by side:

| column | source | meaning |
|---|---|---|
| `n_totalnumber` | reported `TotalNo` | what the submission declares |
| `n_haul` | Sum(`NumberAtLength` x `SubFactor`) | what the length frequencies reconstruct |
| `n_measured` | Sum `NumberAtLength` | how many fish were measured |

Same name as in `HL_length` on purpose: it is the same quantity computed the
same way, summed to this grain. `NA` where the species has no length data
(379,201 rows) or its raising factor is unknown.

**Why, having earlier argued against it.** Derivability was the wrong test —
`n_measured` is equally derivable and is stored anyway. The deciding points:
the derivation is a trap (a naive `left_join()` to `HL_length` fans out and
silently multiplies, so it must be a grouped sum); and the whole `hl_flag`
table exists to surface this disagreement, so making a user do a grouped join
to see its size was backwards. The 3.85% is now `n_totalnumber - n_haul`.

Cost: HL_summary 49.5 -> 53.3 MB. Verified zero disagreement with
`sum(HL_length$n_haul)` over 1,912,256 groups.

## 2026-09-01 -- dropped obus's own field names

The derived tables now carry opus's current names exactly as the raw archive
stages them. `Valid_Aphia` and `SpeciesSex` throughout; the former
`aphia`/`sex` renames are gone.

**Why.** The benefit was cosmetic — `aphia` reads better than `Valid_Aphia`.
The costs were permanent:

- every raw-to-derived join needed `by = c("Valid_Aphia" = "aphia")`
- a third naming layer that `op_crosswalk()` could not describe, so the
  authoritative mapping was incomplete by construction
- `dr_HL_summary()` errored on raw data unless the caller knew to rename first
- ICES's legacy `Sex` maps to `SpeciesSex` in HL but `IndividualSex` in CA —
  two genuinely different measurements (visual vs by dissection) that a single
  `sex` column would have flattened the moment a CA product appeared

It also cut against obus's own stated principle: never invent a fact opus or
ICES already owns.

**Timing.** Consumers referenced `aphia` 111 times, but were already broken
(30 dead `dr_HL_standardised()` calls in datrasdoodle2, 53 stale references in
imbus) and need rewriting regardless. The marginal cost was near zero on the
day the tables were first published, and rises from here.

### A collision the change exposed

Renaming the key to `Valid_Aphia` put it one capital letter away from
`valid_aphia`, the species lookup's WoRMS-forwarding column — two genuinely
different things (the code as submitted vs the currently accepted code; e.g.
124635 *Leptopentacta elongata* forwards to 1474372 *Paraleptopentacta
elongata*). Confusing them would silently join the wrong species.

So the WoRMS columns took a prefix: `status`/`valid_aphia`/`valid_name` ->
`worms_status`/`worms_aphia`/`worms_name`. Nothing now distinguishes two
meanings by capitalisation alone.

Note the latent trap in ICES's own name: `Valid_Aphia` means *the
datacenter-resolved code*, NOT *the currently-valid code*.

### Also fixed

`DATASET_species.R` now retries a failed WoRMS chunk with backoff. One
transient 500 anywhere in ~40 sequential requests previously discarded the
whole sweep several minutes in — observed on 2026-09-01, where the failing id
resolved perfectly on its own moments later.

Verified after rebuild: species unchanged in content (2,022 codes, 15
non-accepted, 11 forwarding), and the cross-check identical at 89.01% / 7.14% /
3.85% — the rename changed names, not values.

---

## 2026-09-02 -- length-weight, rebuilt

Regenerated from `obus_retired`'s cascade, keyed on `Valid_Aphia`, published as
its own table rather than folded into `species`. Verified end to end: the build
runs, and `dr_compare_length_weight()` on NS-IBTS 2015 Q1 reproduces the retired
build's headline numbers on the same data — **7,145 haul × species, median ratio
1.046, 27.4% outside ±25%** against retired's 7,145 / 1.04 / 27%.

Tier coverage over the 1,176 length-bearing species (retired's figures in
brackets): `ca_fit` 242 [244], `fishbase_bayes` 527 [525], `sealifebase_species`
61 [61], `_genus` 52 [51], `_family` 50 [47], `default_constant` 172 [172],
`unresolved` 29 [28], `not_applicable` 43 [43].

- [x] **Published 2026-09-02.** `length_weight.parquet` and
      `length_type_conversion.parquet` are live. Verified after upload: both
      byte-identical to the local build (2,022 and 2 rows), tier coverage
      matches, and `test-published-schema.R`'s online test now runs all seven
      tables and passes. Test suite 209 pass / 0 fail / 0 skip; `R CMD check`
      `Status: OK` (0/0/0) once `^docs$` was added to `.Rbuildignore` — that
      NOTE was pre-existing, not caused by this work.

      Note that commit `3ae5580`'s message says "R CMD check: 1 error" and
      explains it as the stale server file. True when written, stale now --
      publishing cleared it.

- [ ] **The midpoint fix shifted the external tiers, and nobody has arbitrated
      it.** `LengthClass` is a bin's lower boundary, so weights are now
      predicted from `length_cm_mid` (see AGENTS.md, Key Facts). `ca_fit`
      absorbed the change — its own coefficients moved with it (median `a`
      −15.1%, `b` +1.31%) and its median ratio is unchanged at 1.04, on 86% of
      the comparisons. The tiers fitted elsewhere did not.

      Isolated properly — one build, one set of coefficients, only `length_col`
      changing, NS-IBTS 2015 Q1. (Do NOT compare against the figures in
      `obus_retired`'s `dev/length_weight_notes.qmd`: those predate a different
      archive and a different FishBase snapshot, so the difference there is not
      attributable to the length convention.)

      | tier | n | lower bound | midpoint | lift |
      |---|---:|---:|---:|---:|
      | `ca_fit` | 6174 | 0.995 | 1.038 | 2.9% |
      | `fishbase_bayes` | 381 | 0.986 | 1.063 | 5.8% |
      | `sealifebase_species` | 301 | 1.068 | 1.149 | 9.5% |
      | `sealifebase_genus` | 154 | 1.346 | 1.454 | 2.2% |
      | `default_constant` | 82 | 1.174 | 1.434 | 20.6% |
      | `sealifebase_family` | 53 | 0.785 | 0.798 | 2.5% |

      The `ca_fit` row is not a retired-vs-new comparison — both its columns use
      the new midpoint-fitted coefficients, so its lower-bound column pairs them
      with a length convention they were not fitted under. `default_constant`
      moves most because its species are smallest: median 5.5 cm in 1 cm bins,
      where the correction is ~30%, against `ca_fit`'s 20 cm in 0.5 cm bins at
      ~4%.

      **This is not a regression to tune away.** External coefficients are
      fitted on actual measured fish, so feeding them the midpoint is the
      correct operation and the previous ~1.0 was two errors cancelling. But it
      leaves a real open question — whether the residual over-prediction is
      FishBase's coefficients, the reported `SpeciesCategoryWeight`, or both —
      and the house rule is to surface a two-measurement mismatch, not to pick
      a winner. `dr_add_predicted_weight(exclude_tiers = ...)` is the caller's
      lever meanwhile.

      One thing that did improve: `sealifebase_genus`'s median ratio is 1.45,
      against the 3.94 the retired build reported. Not attributed — the
      archive, SeaLifeBase's own contents and the length convention all changed
      at once, and no one has separated them.

- [ ] **The midpoint assumes lengths are uniform within a bin.** They are not
      quite: a declining length-frequency puts slightly more fish below the
      midpoint. The bias from that is second-order (~0.03% at 30 cm with 1 cm
      bins, against the 5.1% the lower bound cost) and correcting it means
      assuming a within-bin distribution. Recorded, not planned.

- [ ] **`datrasdoodle2`'s chapter 09 (`09-weight-from-length.qmd`) is stale.**
      It calls `dr_lookup_length_weight` (an eager `.rda` that no longer
      exists — it is `dr_con("length_weight")` now), `dr_con("CA")` (now
      `dr_con_raw("CA")`) and `aphia` (now `Valid_Aphia`), and predicts from
      `length_cm` throughout. Nothing re-executes obus, so none of this fails
      until someone renders it.

---

## 2026-09-04 -- the engine question: duckdbfs, and duckplyr rejected
### The engine question, which arrived with it: drop duckdbfs?

**Tested 2026-09-04, works.** `duckdbfs` appears in the shipped package
exactly twice — `duckdbfs::open_dataset(full_path)` at `R/dr_con.R:63` and
`:174` — and both call sites pass a **single resolved file path**. Nothing
duckdbfs exists for is used: no partitioning, no globbing, no S3, no
multi-file datasets, because every obus path is one unpartitioned parquet.

A ~12-line replacement on plain `DBI` + `dbplyr` + `duckdb` passed six checks
against the live archive:

| check | result |
|---|---|
| lazy table | `tbl_duckdb_connection`, same class duckdbfs returns |
| verbs push to SQL | `SELECT COUNT(*) … FROM read_parquet('https://…') WHERE …` |
| NS-IBTS 2022 Q1 hauls | 249 |
| **cross-file join** (raw HL x `species.parquet`) | whiting 4151, herring 3444, haddock 3069 |
| identical to duckdbfs | `TRUE` |
| local path | works |

```r
.e <- new.env(parent = emptyenv())
dr_conn <- function() {
  if (is.null(.e$con) || !DBI::dbIsValid(.e$con)) {
    .e$con <- DBI::dbConnect(duckdb::duckdb())
    try(DBI::dbExecute(.e$con, "INSTALL httpfs"), silent = TRUE)
    DBI::dbExecute(.e$con, "LOAD httpfs")
  }
  .e$con
}
dr_open <- function(p) dplyr::tbl(dr_conn(),
  dbplyr::sql(paste0("SELECT * FROM read_parquet('", p, "')")))
```

**Not a dependency-trimming argument.** duckdbfs imports `DBI, dbplyr, dplyr,
duckdb, fs, glue`; obus would declare `DBI`, `dbplyr`, `duckdb` explicitly and
shed only `fs` and `glue`. Two light packages. The real reasons are:

1. **obus would own the invariant it calls load-bearing.** `AGENTS.md` states
   that both connections resolving to one DuckDB connection "is load-bearing,
   not incidental" — and that currently rests on another package's internal
   cache.
2. **The dependency graph would become honest.** The whole architecture
   discussion is about DBI connections and dbplyr join semantics, and obus
   declares none of DBI, dbplyr or duckdb; it declares duckdbfs and receives
   them by accident.
3. **The metadata work above wants direct `COPY` control anyway.** Assembling
   raw SQL fragments and handing them to a wrapper that comma-collapses them is
   odd layering, and the `dbQuoteString()` escaping trap sits right there.

### Correction, written after implementing it (2026-09-04)

**The case above overstated itself, and the record should say so.** Two of the
three arguments did not survive being tested.

1. **"Nothing duckdbfs exists for is used" was wrong.** That judgement came
   from evaluating the *dataset abstraction* — partitioning, globbing, S3 —
   which is genuinely unused. It missed the **connection registry**, which was
   the real value: a shared cached connection meant obus's tables could be
   joined to anything else a user opened with duckdbfs, with no ceremony.
   Dropping it broke cross-package interop, which surfaced only when the user
   asked whether datrasdoodle2 still worked —
   `appendix-cpuel-vs-standardised.qmd` failed with "`x` and `y` must share the
   same source". Two new exports (`dr_duckdb()`, `dr_parquet()`) exist to
   rebuild an obus-only version of what duckdbfs provided globally.
2. **"The metadata work needs raw `COPY`" is largely void.** Tested earlier the
   same day: `duckdbfs::write_dataset(options = c("COMPRESSION 'zstd'",
   "KV_METADATA {…}"))` works, five cases including JSON payloads and multiple
   keys in one block. duckdbfs would have carried the metadata work. What
   remains of the objection is layering aesthetics, not capability.
3. **Only "obus should own the invariant it calls load-bearing" stands**, and
   it is a modest argument on its own.

**What obus now maintains that duckdbfs maintained for it:** the connection
registry, connection lifecycle and `.onUnload`, extension install/load, the
`shared_home` argument-position trap, SQL literal escaping, and lazy httpfs
loading — around 70 lines plus two exports, in exchange for shedding two light
packages (`fs`, `glue`). The tell is that most of the work after the decision
was re-solving problems duckdbfs had already solved, including the
`shared_home` trap that opus had also fallen into (`dbConnect(..., shared_home
= FALSE)` is a no-op; it belongs to `duckdb::duckdb()` — fixed in opus
2026-09-04, where the explicit `INSTALL httpfs` is load-bearing because
`autoinstall_known_extensions` defaults to FALSE).

**Had the registry been assessed properly up front, the recommendation would
have been:** keep duckdbfs for the connection, use a raw `COPY` only in
`dr_write()` for the metadata. That is still the cheapest position if this is
ever revisited.

**Why it was reverted the same day, and what this paragraph used to claim.**
It previously read "left in place — reverting would cost more than it
recovers", citing the removal build's own verification: `HL_length`
byte-equivalent to the reference build (14,001,605 rows, `EXCEPT` 0 both
directions, 207.8 MB), 243 tests passing, `R CMD check` 0/0/0. Every one of
those numbers was true and **none of them touched the property that mattered**,
because cross-package interop is not observable from inside obus's own test
suite — which is precisely where the failure was. That is the lesson worth
keeping: a verification that cannot see the thing you broke is not evidence.
`duckdbfs` stays. The durable product of the exercise is the accessor that
should have existed all along — `dr_duckdb()` and `dr_parquet()`, exported
2026-09-04 — plus the raw `COPY` in `dr_write()`, which is kept for SQL
literal escaping at the point the literal is built, not for capability.

**The regression, which is not hypothetical — it happened.** A user could
join `dr_con("HH")` to their own `duckdbfs::open_dataset(...)` because both
landed on duckdbfs's shared cache. The private connection broke that with
exactly the error `AGENTS.md` documents ("`x` and `y` must share the same
source"), and it surfaced from *outside* obus, in datrasdoodle2's CPUEL
appendix. Hence the two exports: `dr_duckdb()`, so a local frame can be
`copy_to()`'d onto the connection, and `dr_parquet()`, so an arbitrary file
opens on it too. Nine test call sites moved off
`duckdbfs::cached_connection()` onto the accessor and their skips moved from
`"duckdbfs"` to `"duckdb"` — churn, though the tests arguably should not have
depended on a third party's cache in the first place.

### Going all the way to duckplyr: tested and NO (2026-09-04)

duckplyr 1.2.1 installed on the user's instruction and run against the real
local archive (`data-raw/raw`, HL 14.4M rows). The read side works; **the
package's own core does not translate**, and the argument for switching
inverts once measured.

**What works.** Remote and local parquet via
`read_parquet_duckdb(path, prudence = "stingy")`; the return is a
`prudent_duckplyr_df / duckplyr_df / tbl_df / data.frame` — a data.frame
subclass, not a `tbl_lazy`. Same answers as dbplyr (249 NS-IBTS 2022 Q1 hauls
both routes). The **cross-file join works** — raw HL x `species.parquet` gives
whiting 4151, herring 3444, haddock 3069, identical to the dbplyr POC.
`compute_parquet(x, path, options = list(COMPRESSION = "zstd"))` writes.

**What does not translate**, tested one operation at a time on a stingy frame:

| translates | does **not** translate |
|---|---|
| `as.integer()`, `if_else()`, `coalesce()`, `n_distinct()`, `count()`, `select()`, logical ops | `as.character()`, `paste0()`, `paste()`, `sprintf()`, `format()`, `nchar()`, `toupper()`, `substr()`, `as.numeric()`, **`case_when()`**, `first()` in `summarise()` |

**That blocks obus at step one.** `dr_add_id()` fails immediately —
`.dr_concat_ws()` needs `as.character()` and `paste0()`, so `.id`, the join key
both catch tables are built on, cannot be constructed. `dr_add_length_cm()`,
`dr_add_length_mm()`, `n_haul` and `n_hour` are all `case_when()`, so they are
blocked too. Nothing downstream of those runs. The full-build test got three
green lines (reading the inputs) and then stopped.

There is an irony worth recording: `.dr_concat_ws()` exists **because**
`paste(sep=)` resolves differently in eager R than through dbplyr's
`CONCAT_WS()`. duckplyr cannot translate `paste()` at all.

**The escape hatch is the disqualifying part, not the rescue.** Under
`prudence = "lavish"` the pipeline completes — `dr_add_id()` on 150,217 HH rows
in 1.3s — but with `fallback_config(info = TRUE)` the mechanism is plain:

```
Error processing duckplyr query with DuckDB, falling back to dplyr.
Caused by error in `dplyr::mutate()`:
! Can't translate function `as.character()`.
```

followed by **seven more** falling back on `case_when()`. Eight R-side
fallbacks in one call to one obus function.

**So the prize this file claimed is backwards.** The stated argument for
duckplyr was that one evaluation engine would delete the eager/lazy divergence
class that `.dr_concat_ws()` and `.dr_coalesce_with_provenance()` exist to work
around. In fact duckplyr would run obus's pipeline through **both** engines —
DuckDB where it can, R where it cannot — which is *more* engine mixing than
today, at a boundary that is invisible unless fallback info is switched on. The
current dbplyr arrangement at least puts the boundary where obus chose it and
tests both sides deliberately.

**Verdict: not viable for obus as written.** Not "a verb sweep" as this file
previously guessed — the gap is the string and `case_when()` families, which is
most of what obus's derived columns are made of. Rewriting around it would mean
expressing every derived column in `if_else()`/`coalesce()`/`as.integer()`, and
`.id` has no expression at all without string concatenation.

**Asked and answered: would `tidyr::unite()` do it instead of
`.dr_concat_ws()`?** No, and nothing else does either. Tested 2026-09-04 on a
stingy frame — every route to a concatenated key fails:

| route | result |
|---|---|
| `tidyr::unite()` | `Materialization is disabled, use collect()…` |
| `stringr::str_c()` | not translated |
| `stringr::str_glue()` | not translated |
| `glue::glue()` | blocked on `as.character()` |
| `concat()` — DuckDB's own name | not translated |
| `concat_ws()` — DuckDB's own name | not translated |

The decisive detail is the last two rows: **duckplyr does not pass unknown
functions through to SQL.** It works from a closed allowlist, so naming
DuckDB's native `concat_ws` does not reach it. There is no expression for `.id`
under `stingy` in 1.2.1.

`unite()`'s failure is also broader in kind, and worth knowing separately:
it is not a translation gap but the fact that **tidyr verbs are not part of the
duckplyr backend at all** — they operate on the data frame and therefore force
materialisation. obus's own tidyr surface is small (`tidyr::nest()` in
`dr_length_weight.R:70`, and one doc reference to `tidyr::separate()`), but any
future lazy pipeline reaching for a tidyr verb would hit this rather than a
missing translation.

**Revisit only when duckplyr gains string and `case_when()` translation.**
Worth a re-test at each release; the read-side story is otherwise good and the
`stingy` failure mode is genuinely well designed — it names the unsupported
function at the call site, which is how this was diagnosed in minutes.

**Unaffected by any of this:** dropping duckdbfs for plain
`DBI`/`dbplyr`/`duckdb` (tested, works, previous subsection) and the metadata
work, which needs raw `COPY` either way. duckplyr's `compute_parquet()` also
cannot write `KV_METADATA` — all four syntaxes fail with
`Expected kv_metadata argument to be a STRUCT`, because duckplyr renders option
values as SQL scalars and DuckDB needs an unquoted struct literal.

### Downstream

A datrasdoodle2 chapter on reading the archive's metadata is still only
proposed: the archive is readable without any R package (`SELECT decode(value)
FROM parquet_kv_metadata(…)`), and `datras:known_issues` ships a record of the
archive's own defects — its first entry is `sentinel_replacement_data_loss`,
severity `opus-internal`. It would suit an early chapter that the known-issues
chapter later collects from.

What *did* get written that day was a different chapter: datrasdoodle2's
`interoperability.qmd`, drafted from the two `data-raw/CHECK_datras_*.R`
harnesses and live-verified on every render — the `N` matrix, `HaulN`,
`HaulWgt`, `SweptArea` and a stratified index all identical whether the source
is `HL_length` + `HL_summary` or a `DATRASraw` read from the exchange file.
The three survey documents that used to sit at this repo's top level went there
too, as a parked appendix, before the branch holding them was deleted.

## 2026-09-04 -- resolved TODO items, moved out of TODO.md

Eleven items that were carrying `[x]` in `TODO.md` -- a file whose header
says it tracks outstanding work only. Each is a finding with its reasoning,
so they belong here rather than being deleted. Verbatim, in the order they
appeared, grouped by the section they came from.

The `## Done` section went too, unmoved: nine checkbox lines inventorying
what obus exports and what was verified, all of it already stated better in
`AGENTS.md`'s Implementation and "Measured on the full archive" sections.

- [x] **RESOLVED — `SpeciesValidity` stays in the grain.** Settled against
      ICES's own documentation (`~/R/Pakkar/imbus/DATRAS/`), not inference:
      `SpeciesValidity` is a *record type* field, the HL format deliberately
      allows several per species per haul, and the docs state plainly that
      aggregating over `.id x aphia` without it "silently mixes record types."
      Archive measurement independently reproduces ICES's own reported
      pattern (commonest pairs `{1,5}` and `{4,7}`). Filtering to one code
      makes `.id x aphia` exactly unique. **Caveat: Can-Mar** puts real length
      data on `"5"` rows, so filtering to `"1"` there discards genuine data —
      treat Can-Mar separately.

- [x] **Test suite exists** — 24 tests in `tests/testthat/`, ported from
      `obus_retired` and extended, running inside `R CMD check`. They encode
      all three of the retired package's bugs plus this pass's five. Crucially
      they run **eager** while the build runs **lazy**, which is what caught
      both R/SQL `NA` divergences; keep both paths.

- [x] ~~**Drop `duckdbfs` for plain `DBI`/`dbplyr`/`duckdb`.**~~
      **Implemented and reverted, both on 2026-09-04.** The dataset
      abstraction is genuinely unused, but the *connection registry* is not,
      and a private connection broke cross-package joins silently. What
      survives is the position the correction below arrives at: keep
      `duckdbfs` for the connection, export an accessor (`dr_duckdb()`,
      `dr_parquet()`), and use a raw `COPY` only in `dr_write()` for the
      metadata. That is what the tree does as of 2026-09-07. Full account in
      the section at the end.

- [x] ~~Decide whether to go all the way to `duckplyr`.~~ **Tested
      2026-09-04: no.** duckplyr 1.2.1 does not translate `as.character()`,
      `paste0()`/`paste()` or `case_when()`, so `dr_add_id()` and every
      derived-column function are blocked; under `lavish` it completes only by
      falling back to R eight times in one call. Re-test when the string and
      `case_when()` families land. Full findings in the section at the end.

- [x] **CHECKED — `DataType == "-9"` is benign.** 40 hauls archive-wide, and
      **every one is independently `HaulValidity == "I"`** — the vocabulary's
      "Invalid hauls" and the haul-validity flag agree completely, with no
      contradicting case. They carry 32 HL rows and **zero length rows**, so
      they contribute nothing to `HL_length`; their 32 `HL_summary` rows come
      out all-`NA` because the underlying `TotalNumber`/weights are themselves
      absent. Spread thinly over BITS, FR-CGFS, NS-IBTS and EVHOE, 2004-2018.
      No warning needed; callers wanting them gone can pass
      `haulval = "V"`.

- [x] **CLOSED — the `.id` item was misleadingly worded and is a non-issue.**
      It referred only to the *raw* archive (`datras/raw/*.parquet`), which
      ships without `.id`, so `data-raw/DATASET_products.R` computes it with
      `dr_add_id()` during a rebuild. Every **published** obus table —
      `HH`, `HL_length`, `HL_summary` — carries `.id` as a stored column;
      nothing recomputes it at read time, and `dr_con()` users never pay for
      it. The build cost is seconds, once per rebuild.

- [x] **Sentinel handling needs nothing from obus** — resolved 2026-08-31.
      opus applies its own `op_sentinels()` policy when building the raw
      archive, so `-9` is already resolved before obus reads it, per a
      documented and coherent rule. See the `-9` section below. obus must not
      re-introduce sentinels locally: it cannot tell which NULLs were `-9`.

- [x] **RESOLVED — NS-IBTS 2022 Q1 is not truncated; 32,767 is a
      coincidence.** Investigated 2026-08-31. The suspicion was that HL had
      been cut at exactly 2^15-1 rows. It had not: the survey was simply
      smaller that year, and the row count is exactly what the haul count
      predicts.

      1. **HH is down too.** 249 hauls, against 325-387 in every other year
         2014-2026. A truncated HL would leave HH untouched.
      2. **Rows per haul is normal** — 131.6, inside the 117-145 range of
         neighbouring years. Regressing rows on hauls over the other twelve
         years predicts 37,755 rows for 249 hauls, 95% PI 25,207-50,303.
         Observed 32,767 sits inside it, so there is no shortfall to explain.
      3. **No truncated tail.** A file cut mid-stream would leave its last
         hauls abnormally short. The 2022 rows-per-haul distribution
         (min 3, median 129, max 344) matches 2021 (1 / 134 / 259) and 2023
         (3 / 142.5 / 263) — and 2022's *maximum* is the largest of the three.

      **What actually happened: reduced survey effort, concentrated in two
      countries.** NS-IBTS Q1 hauls, 2021 -> 2022 -> 2023: DE 67 -> **10** ->
      22; GB-SCT 61 -> **15** -> 54; DK 45 -> 27 -> 45. FR/NL/NO/SE are flat.
      Across all surveys in 2022, GB-SCT ran 307 hauls against 428 in 2021
      (-28%), so its reduction was fleet-wide; DE's total was steady
      (461 -> 428), so its shortfall was specific to NS-IBTS Q1.

      The original reasoning contained a base-rate error worth remembering:
      "it is the only one of 971 groups sitting on exactly that value" is not
      evidence of anything — nearly every specific row count is hit at most
      once. The question that settles it is whether the count is anomalous
      *given the haul count*, and it is not.

- [x] **RESOLVED — `Inf` from `HaulDuration <= 0`.** An hourly rate is
      undefined with no time fished, so `*_hour` is now `NA`, not `Inf`.
      `DataType == "C"` is the mirror image — it reports a rate directly, so
      there the rate survives and the per-haul figure goes `NA` instead of a
      plausible-looking `0`. Verified: 0 `Inf` and 0 `NaN` anywhere in either
      table. Only 7 hauls with duration <= 0 actually carry HL rows (6 `P`,
      1 `R`) — exactly the 7 `obus_retired` named — so the `C` and negative
      guards are correct but touch no published row today; they protect
      future submissions. The 2 negative-duration hauls (Can-Mar 2017, both
      already `HaulValidity == "I"`) likewise have no HL rows.

- [x] **RESOLVED — `n_haul` renamed to `n_totalnumber` in `HL_summary`.** By
      design it is the *reported* `TotalNumber`, while `dr_HL_length()`'s
      `n_haul` reaches the same conceptual quantity by raising measured length
      frequencies. Calling both `n_haul` invited exactly the confusion the
      3.44% disagreement makes material. `n_hour` follows as
      `n_totalnumber_hour`. `w_haul`/`w_hour` keep their names —
      `SpeciesCategoryWeight` is their only possible source, so there is no
      competing quantity to confuse them with.

- [x] **SUPERSEDED 2026-09-01 — `n_haul` added to `HL_summary`.** The earlier
      "nothing to add" reasoning was inconsistent: `HL_summary` already carried
      `n_measured`, the raw un-raised sum of `NumberAtLength`, so the table
      already crossed the length-path boundary. It carried the un-raised length
      count but not the raised one, which is the only figure directly
      comparable to `n_totalnumber`. That was arbitrary. Verified after the
      change: zero of 1,912,256 groups differ from summing `HL_length`.

---

## 2026-09-08 -- the archive verified live, and two findings it will not support

Committed the same day: the conventions article rebuilt around what the two
catch tables are *for* (`17b73e3`, `46022c1`) and a QC check suite proposed
for HH, HL and CA (`7d1bd5c`, `5415117`). What follows is the evidence that
did not fit in either.

### All ten published tables answer, and match the code

The "Publish" item had been open since 2026-09-03. Checked against the live
server rather than against `data-raw/to_https/`: every table answers with
exactly the columns the code produces, and the relation obus leans on --
`dr_con(tbl)` is `dr_con_raw(tbl)` plus `.id` and nothing else -- holds for
`HH`, `HL` and `CA`. Row counts: HH 150,217; HL 14,423,771; CA 5,968,027;
`HL_length` 14,001,605; `HL_summary` 2,291,457; `hl_flag` 1,422,576;
`hl_flag_code` 19; `species` 2,022; `length_weight` 2,022;
`length_type_conversion` 2.

Two files at the server root are **not** produced by any current build script
and are not read by anything in obus: `HL_standardised.parquet` (15,483,270
rows, the deprecated stacked shape, still carrying the abandoned `aphia`
rename) and `LT.parquet` (79,451 rows, a retired-era build at the root, where
`dr_con_raw("LT")` in fact reads `raw/LT.parquet`). Left in place they look
current. The deletion command is in `TODO.md`. `CPUEL.parquet` at the root is
deliberate -- it is ICES's own product, mirrored.

### A realised unit error in BITS catch weights, 1991-2002

Found while writing `datrasdoodle2`'s plaice chapter. Catch weight per fish in
**BITS Q1** is implausible by roughly two orders of magnitude for two country
blocks, and it is the same story in every species checked -- cod, plaice,
herring:

| country | affected years | median g/fish in block | first normal year |
|---|---|---:|---|
| DK | 1991-1994 | 0.4 - 8.2 | **1995** (201.0) |
| DE | 1991-2002 | 1.4 - 3.0 | **2003** (224.1) |

Sweden reads 155-337 g/fish over the same years, which rules out the survey,
the species and obus's arithmetic and leaves the submission. Each block ends
abruptly on a year, which is the signature of a corrected submission format
rather than of drift, and it matches the pattern IBTSWG 2025 Table 3.8.1
already records for CEFAS (`CatCatchWgt` "per 100g (/100)").

Two consequences worth carrying. `w_haul`/`w_hour` are unusable for BITS
before 2003, so any biomass series crossing that boundary is wrong by ~100x on
most of its early hauls. And **no `hl_flag` code fires on it**: the records are
internally consistent, and what fails is a biological plausibility check, of
which the flag table contains none. That is the generic H-W4 hypothesis in
`TODO.md`, now with a known positive to validate a check against.

### HH's hydrography cannot carry an environmental explanation

Measured on BITS Q1 (11,753 hauls) while scoping whether `datrasdoodle2` could
test an anoxia hypothesis against the survey's own fields. It cannot, for four
separate reasons: there is **no oxygen field in HH at all** (absent, not
sparse); `BottomSalinity` is on 0% of BITS Q1 hauls before 2000 and reaches
~60% only in the 2010s, so a before/after comparison reaching to the 1990s has
hydrography on one side only; among deep, eastern hauls that do carry a
salinity reading, hauls recorded `HaulValidity == "N"` are indistinguishable
from hauls that fished normally and caught nothing (11.0 PSU against 10.7,
6.3 C against 6.0); and `HaulValidity == "N"` first appears in BITS in 2001
with a non-monotonic frequency thereafter, so its absence earlier is a
recording change rather than a signal.

What the fields *do* support is a positive statement, and it is a live rival
to an oxygen story rather than a version of one: plaice abundance is ordered
by `BottomSalinity` **within** every longitude band, so salinity is not
standing in for "west". East of 17E, the ~75 hauls above 13 PSU carry about
ten times the plaice of their fresher neighbours.

---

## 2026-09-09 -- the grain was documented wrong, and the adapter was in three places

### Both catch tables were keyed wrong in the documentation

`dr_con()`'s roxygen described `HL_length` as one row per `.id` x
`Valid_Aphia` x `length_mm` x `SpeciesSex`, and `HL_summary` as one row per
`.id` x `Valid_Aphia`. Both are wrong. `HL_length` needs **all eight** key
fields and `HL_summary` needs **three**:

| table | documented | actual |
|---|---|---|
| `HL_length` | 4 fields | `.id`, `Valid_Aphia`, `length_mm`, `accuracy`, `LengthType`, `SpeciesSex`, `DevelopmentStage`, `SpeciesValidity` |
| `HL_summary` | 2 fields | `.id`, `Valid_Aphia`, `SpeciesValidity` |

All 15 shorter subsets of `HL_length`'s key were measured, and every one fans
out. The four-field key in the roxygen duplicates 9,581 of 14,001,605 rows;
`HL_summary`'s two-field key collapses 2,291,457 rows onto 2,290,235 groups,
losing 1,222. **The near misses are the trap**, not
the documented key: dropping `SpeciesValidity` alone leaves 15 duplicated
rows, and dropping `accuracy` alone leaves 15. Fifteen rows survive any spot
check a consumer is likely to run, and still double-count.

`SpeciesValidity` on `HL_summary` is part of the key rather than a carried
attribute because HL deliberately allows more than one record type per species
per haul -- 1,219 of 2,290,235 groups carry two or more, commonly a full
length-frequency series (`"1"`) alongside a presence marker (`"5"`), or a
count-only row (`"4"`) with `"7"`. Within a single code the pair is exactly
unique, and that now holds for **all eight** codes the table carries
(`"0" "1" "2" "4" "5" "6" "7" "10"`), not merely the common four checked in
August.

**Nothing failed, because nothing asserted it.** The grain had already been
"fixed in the docs rather than the code" once before, which is precisely why
prose is not enough: a wrong key in a test fails, a wrong key in a sentence
does not. So `PUBLISHED_GRAIN` now sits beside `PUBLISHED_SCHEMA` in
`tests/testthat/test-published-schema.R` and is asserted twice -- once against
the code on synthetic fixtures, once against the **published files**. The
second is the one that would have caught this, and it is cheap: both counts
push down to SQL, so the 14M-row tables cost the same as the 19-row one.

### The adapter was in three places, and is now one exported function

`data-raw/CHECK_datras_adapter.R` defined a ~60-line `dr_as_datras()` locally,
and the same function had been pasted verbatim into `datrasdoodle2`'s
interoperability chapter. Three copies, no owner. It is now
`dr_get_datras()` in `R/dr_get_datras.R`, and the CHECK script calls the
shipped function rather than a local definition, so the harness validates what
consumers actually get. Re-run 2026-09-11 against the shipped function:
**11/11, every gap 0**, including an identical stratified index.

Why obus builds a `DATRASraw` rather than calling {DATRAS} to do it:
{DATRAS} publishes no constructor. `readExchange()`, `readExchangeDir()`,
`readICES()`, `getDatrasExchange()`, `downloadExchange()` and
`DATRASextra::read_datras()` all parse a DATRAS exchange file, and
`write_datras()` writes one back rather than serialising the object, so every
documented route in goes through the CSV parser. `addExtraVariables()`, which
derives everything the object carries beyond the submitted columns, is
unexported. obus therefore reproduces that derivation -- and needs no {DATRAS}
code to do it, since a `DATRASraw` is a three-element list (CA, HH, HL,
indexed positionally) with a class attribute. {DATRAS} is `Suggests`, used
only for the optional `Roundfish` column, which lives in a CSV inside that
package.

The function is split into `.dr_datras_fetch()` (everything touching
`dr_con()`) and the pure `.dr_as_datras_build()`, for the same reason
`dr_HL_length()` takes its tables as arguments: the reshape is then testable
offline on synthetic frames, which is where the 17 new tests live.

Two traps it inherits and cannot fix, both documented on it. {DATRAS}'s
derived quantities are `haul` x `length` matrices on HH with **no species
dimension**, so everything from `add_numbers_at_length()` onward is one
species at a time -- and because HL keeps `Valid_Aphia` untouched, subsetting
*after* deriving looks like it worked and does not (`HaulN` measured 19x too
high on DATRASextra's own `mini`). And `$.DATRASraw` redirects `x$foo` into
HH with partial matching, registered when the namespace *loads*, not when it
is attached, so `x$HH` is `NULL` on a machine that has {DATRAS} installed.
Use `x[["HH"]]`.

### `dr_get()`, and the measurements that justify its NULL defaults

`dr_get()` is `dr_con()` plus `collect()`, with the three filters worth
pushing down first. It exists to *name* the lazy/eager boundary rather than to
hide it. An earlier obus had a `dr_get()` that was deliberately left out of
the rebuild; this one is a different function -- it fetches from the parquet
archive, not from the live XML service.

It does not warn about an unfiltered pull, and that is a measured decision
rather than an assumption. **DATRAS is not big data** (24 GB Mac, one table at
a time with `gc()` between):

| table | rows | collect | peak |
|---|---:|---:|---:|
| `HL` | 14,423,771 | 12.1 s | 2.9 GB |
| `HL_length` | 14,001,605 | 25.0 s | 1.8 GB |
| `CA` | 5,968,027 | 5.5 s | 1.5 GB |
| `HL_summary` | 2,291,457 | 6.9 s | |
| `HH` | 150,217 | 1.0 s | |
| `species` | 2,022 | 0.6 s | |

Every published table, end to end, in under a minute. There is nothing to warn
about.

The one genuinely heavy call is `dr_get_datras(survey = NULL)`: 63.5 s wall
and **peak RSS 10.4 GB** for a 2.7 GB object. The ~4x transient is the
*reshape* -- `bind_rows` over 14M rows, two joins, and factorising every
character column -- not the collect. It is the wrong thing to run on a 16 GB
machine. Its row counts double as a check: CA is 5,968,027 less 305,976
orphans, and HL is `HL_length`'s 14,001,605 plus 366,013 bulk-only rows from
`HL_summary`.

Also re-measured, because an earlier note in `AGENTS.md` put it at ~43 s: an
unfiltered `head()` on the **raw** archive costs 7-8 s against 0.4 s for
obus's own parquet. A bare `LIMIT` has no predicate to push down and opus's
raw row groups are large; obus's own files, written by `build_helpers.R`'s
zstd writer, do not inherit it. The 43 s figure is not reproducible.

---

## 2026-09-11 -- TODO.md overran a second time, and the intake rule that follows

`TODO.md` was split on 2026-09-04 at 1,156 lines, four fifths of which was
history. One week later it stood at 439 lines of which **54 were outstanding
work** -- seven eighths non-task, a worse ratio than the one that triggered
the split. The split had treated the symptom. What leaked was the intake rule,
which did not exist.

The rule now stated in the file's header: **an entry with no next action is
not a TODO.** Measured against it, what the file was actually holding:

| content | lines | moved to |
|---|---:|---|
| Open tasks | 54 | stayed |
| Labelled hypotheses (H-C1a/b, H-W0-W8) | 108 | `PLAN-qc-checks.md` s8 |
| "Metadata on the derived tables (**design decision**)" | 109 | `AGENTS.md` |
| HH position traps, hydrography, Can-Mar totals | 120 | `AGENTS.md` Key Facts |
| The eager/lazy `NA` divergence | 16 | `AGENTS.md` Working Principle 6 |
| `- [x] Publish -- DONE` | 9 | dropped; the 09-08 entry above records it |

Three of those had said so in their own text -- the HH-positions item opened
"Nothing is wrong in obus today", the hydrography item called itself "a note
for whoever reaches for them", and the hypotheses block was headed "Kept here
because the article was their only home". A file that admits its contents do
not belong is not short of evidence, only of a rule.

The hypotheses went to `PLAN-qc-checks.md` rather than to `AGENTS.md` because
a hypothesis with a stated test is a **specification for work**, not settled
design. That plan was already reaching back the other way -- its
`BIO_MEAN_WEIGHT_SHIFT` check carried the note "TODO.md carries the
neighbouring observation already" -- so the cross-reference is now a real one.

`AGENTS.md` was reviewed with the same eyes in the same pass, and was carrying
three things it should not have:

1. **An open action item.** "Still open as of 2026-09-08" duplicated the
   orphan-server-files TODO almost word for word. A file for settled design
   should carry no open items at all; it now points at `TODO.md` instead.
2. **A claim that had gone stale that morning.** "Neither catch table's grain
   is what its documentation used to claim, and both were fixed in the docs
   rather than the code" stopped being true at commit 49732c4, which put the
   grain in a test. It now describes the assertion rather than the error.
3. **A dangling pointer.** The `HL_summary` grain paragraph ended "**Open
   decision, see `TODO.md`**", and no such open decision was in `TODO.md`.
   The decision had in fact been made -- `HL_summary` deliberately carries no
   length-derived total, because summing `HL_length`'s `n_haul` reproduces
   ICES's row-level formula exactly over 1,925,444 groups -- so the reasoning
   moved to `AGENTS.md` as settled, which is what it is.

One number was also dropped as history rather than fact: `AGENTS.md` carried a
parenthetical that its `HL_length` row count "read 13,996,129 until
2026-09-03 -- exactly 5,476 short, which is the count of groups that split on
`DevelopmentStage`. It was a pre-`DevelopmentStage`-grain number left behind;
the roxygen already carried 14,001,605." Recorded here; the current figure
stands unannotated there.

### Later the same day: the server root cleaned, and a function named wrongly

**The two orphans are gone.** `LT.parquet` and `HL_standardised.parquet` were
deleted from the server root; verified 404 on both, while `raw/LT.parquet` and
`CPUEL.parquet` still answer 200, so nothing was over-deleted. That closes the
last Immediate item. The lesson worth keeping is not the cleanup but why it
took so long to notice: **a published file that nothing reads is invisible,
not harmless.** `dr_con()`'s refusal to serve the retired-era names is exactly
what kept them undiscovered for weeks, and a provenance block carrying
`dict_sha256` is the fix that would make the next one self-evident.

**`dr_impute_spread()` was the wrong function, and it does not exist here.**
`TODO.md` had been telling whoever builds swept area that the decision to make
was "what `dr_impute_spread()` does about" the two HH position traps. Two
errors in one clause. The function is not in obus at all -- it is in
`obus_retired/R/dr_swept_area.R`, along with the rest of the family, and
resurrecting it is pending rather than done. And it is the wrong member of
that family regardless: `dr_impute_spread()` fills *gear opening*
(WingSpread/DoorSpread); positions are `dr_impute_distance()`'s business.

Reading the retired code then changed the item rather than just renaming it.
`dr_impute_distance()` takes positions at **tier 3 of 11**
(`haversine_positions`, capped at 10 km), and its `fill()` helper accepts a
tier's value only where it is `> 0` -- commented, in the retired source, as
"Positive guard prevents zero-distance artefacts from perfectly coincident
positions or zero speed." So the trap that looked like the dangerous one, 2,780
hauls whose end position repeats the shoot position, is already handled: the
haul is demoted to a coarser tier rather than anchoring a zero-distance tow.
The 20.7% with no end position need nothing special either; tier 3 is simply
unavailable and the cascade continues.

What is actually open is **reporting**, which is a different piece of work
from the fallback the item had been asking for. After the guard fires, a
demoted haul is indistinguishable from one that never carried a position --
and at RU 41.8% and EE 40.2% of hauls, that is a data-quality signal being
routed around silently. A `dr_check_*` surfacing it is the house-rule answer.

Both errors are the same shape as the intake problem above, one level down: a
TODO written from memory of the retired package rather than from reading it.
The check that catches it is cheap -- grep the repo for a function name before
putting it in a sentence.

---

---

## 2026-09-11 -- should obus own swept area? No. And a conversion table that fires once

Raised as a challenge before writing any code: DATRAS and DATRASextra already
do this, so why would obus? Four rounds of measurement, and the answer changed
three times. What follows is the settled position, not the route to it.

**All statistics below exclude beam trawls** (gear labelled "beam" in opus's
dictionary, or a `BT*` code — 44,063 hauls, 29.3% of the archive). For a beam
trawl the spread *is* the beam width, a known gear constant, so including them
in spread-coverage figures measures nothing. That leaves **106,154 otter-trawl
and other hauls**, and it materially changes the picture: counted over the
whole archive, FishGlob's spread models look like they cover 56.2%; counted
where a spread model is actually needed, they cover **79.5%**.

### There are three implementations and two methods

| | what it is | where |
|---|---|---|
| ICES WKSAE-DATRAS | sr.2021.10 Component 1, the OSPAR request method | `~/R/Pakkar/WKSAE-DATRAS/`; `obus_retired` implements it |
| FishGlob | per-survey `lm()` fits, Maureaud + van Denderen | `FishGlob_data/cleaning_codes/source_DATRAS_wing_doorspread.R`, ported into DATRASextra as `method = "fishglob"` |
| DATRASextra "simple" | gear-median spread and speed, ~90 lines | `DATRASextra` only, the default |

`DATRAS` itself exports nothing for swept area. So "DATRASextra or obus_retired"
was the wrong question throughout: **neither method is DATRASextra's**, and the
two real ones disagree by construction. Which to stand behind is a science
decision, parked in `TODO.md`.

Both are the same *shape* — a per-stratum spread-rule table plus a distance
cascade — and differ in the strata, the numbers, and one substantive point:
**ICES uses positions and FishGlob does not.** WKSAE's scripts carry
`1.852*360*60/2*pi*acos(...)`, a spherical law of cosines, where `Distance` is
missing. So the position tier is ICES-official rather than an obus invention,
which is worth knowing before anyone defends it as ours.

Spread-rule coverage of the 106,154 hauls that need one: FishGlob 84,431
(79.5%), ICES 66,120 (62.3%), either 88,065 (83.0%), **neither 18,089
(17.0%)**. Ten surveys have both, which is where a comparison would be
meaningful. ICES-only: IE-IAMS, SCOROC, SCOWCGFS. FishGlob-only: BITS,
PT-IBTS.

### Publish the rules, not the results

The first design here was wrong and is worth recording as such. The proposal
was an eleventh published table keyed `.id x method`. That fails on a fact the
key makes obvious in hindsight: **`.id` grows.** Every archive refresh brings
hauls that a published per-haul table would not cover, and a consumer holding
last quarter's file against this quarter's HH gets `NA` on every new haul --
indistinguishable from "not computable here", which is the exact failure this
whole investigation was complaining about elsewhere.

The test that settles it: **is deriving it expensive?** `HL_length` and
`HL_summary` are published because they are 14.4M-row reconciliations.
Swept area is per-row arithmetic on 150k hauls against a 116-row lookup --
about two seconds. Publishing it saves nothing and buys a staleness liability.

So the durable artefact is the **rule table**, and `obus_retired` already
distilled the WKSAE scripts into one: `dr_lookup_spread_algorithm`, 116 rules
keyed `Country x Survey x Ship x Quarter x year-range x Target x Priority`,
13 formula shapes with coefficients `a`-`d`. **77 of the 116 (66%) are
open-ended** (`FinalYear = Inf`), so they already apply to hauls not yet
collected. That is what belongs on the server, served like `hl_flag_code`
(19 rows) and `length_type_conversion` (2 rows) already are. The values get
computed on demand, and `method` becomes a function argument rather than a
table key — which dissolves the long-vs-wide question entirely.

### Reaching DATRASextra is cheaper than it looks

It does **not** need `dr_get_datras()`. A bare data.frame fails
(`$.DATRASraw` is `x[[2]][[name]]`, so `x[[2]]` is the second *column*), but
`.check_class_datras()` only tests the class attribute — there is no
structural validation — so a three-line wrapper suffices:
`list(CA = NULL, HH = df, HL = df[0, ])` with
`class(o) <- c("datras_raw", "DATRASraw")`. Fourteen HH columns are enough, of
which `opus::op_rename(to = "legacy")` renames seven in one call. The whole
archive costs 0.7 s to collect and 1.8 s to wrap and compute. The 63.5 s /
10.4 GB figure for `dr_get_datras(survey = NULL)` is all HL and CA, and swept
area needs neither.

Nothing is renamed on the way back, because HH is not brought back: only
`SweptArea` and `SweptArea_imputed`, joined onto obus's untouched HH on `.id`.
Verified on NS-IBTS 2018-2023 — 4,188 rows in, 4,188 out, all matched, obus's
names and parquet types intact. The lossy return leg documented on
`dr_get_datras()` is about round-tripping; this is extraction.

And the haversine tier is no reason to go eager: it pushes down to DuckDB in
full (`ASIN`, `SQRT`, `POW`, `SIN`, `COS` all translate) over 119,179 hauls,
median 3,215 m, with 2,780 exactly zero — independently reproducing the
identical-shoot-and-haul-position count in `AGENTS.md`, of which **2,774 are
otter trawls**. The retired functions' `stop("requires an eager data frame")`
is an implementation artefact, not a necessity; only the GAM depth fill is
inherently eager.

### What neither method does, measured where it matters

Of the 20,207 otter-trawl hauls with no recorded `Distance`, **3,428 (17.0% of
them, 3.2% of otter hauls) carry both shoot and haul positions but no ground
speed**. FishGlob gives those a modelled speed; the ICES method would compute
a great-circle distance. That is the one input gap, and it is smaller than the
whole-archive figure of 7,967 suggested.

Separately, DATRASextra's `max_dist_dev` plausibility gate **fails open**:
`badDist` is `NA` wherever `GroundSpeed` is missing, and R's assignment with
an NA logical index skips those rows rather than erroring. So a recorded
`Distance` goes unchecked on 18,999 of 85,947 otter hauls that carry one
(22.1%) — the hauls with least corroborating evidence, with nothing in the
output saying which.

### DATRASextra is a lossy port, and the same is true for length-weight

| | FishGlob `length.weight_DATRAS.csv` | DATRASextra `species_info` |
|---|---|---|
| rows | 1,652 — 371 taxa x 9 surveys x 5 LMEs | 467 flat `a`/`b` |
| regional | median 3 coefficients per taxon | one global value |
| provenance | `level_inferred`, six levels | none |
| length type | `type.length` + a 21-taxon conversion file | none |

An earlier claim in this conversation that "this ecosystem has no provenance"
was wrong: FishGlob has a six-level inference cascade and the port collapses
it. Against FishGlob rather than the port, obus's `length_weight` wins on
breadth (1,124 species with a coefficient against 371 taxa), on fit quality
(`r2`, `sigma`, `n_ca` — FishGlob has none, so no bias correction is
possible), on having a `ca_fit` tier at all (242 species fitted from DATRAS's
own CA), and on survey coverage. It loses on regional specificity, and on
length-type conversions.

The interop route already exists: `add_weight_at_length(lw_pars = ...)` takes a
user table and `.normalize_lw_pars()` even renames `aphia` to `Valid_Aphia`.
obus's table feeds DATRASextra unchanged. That is the pattern to copy, not a
fork.

### The finding nobody was looking for

Chasing whether obus should adopt FishGlob's 21 length-type conversions turned
up something worse in obus. **`length_type_conversion` fires on exactly one
record in 14,001,605.**

Both rows are keyed `from_type = 4` (Pre Anal-Fin Length). Archive-wide,
`LengthType` is `NA` on 70.74% of `HL_length`, Total Length on 20.98%,
Standard Length on 6.66%, and Pre Anal-Fin on **602 rows** — of which one
belongs to a species the table covers. The table is **structurally inert**,
not merely narrow, and nothing caught it because no test asserts that a lookup
matches anything.

The cause is the key, not the row count. `dr_add_length_tl()` reads a missing
`LengthType` as "assume Total Length", so on 70.74% of the table the question
never arises; keying the rest on `(Valid_Aphia, from_type)` reduces it to a
rounding error. FishGlob keys on **taxon alone** — a claim about how a species
is measured in practice rather than about what a submitter typed — which is
why its equivalent applies and obus's does not.

What it costs: 17 taxa carry an obus length-weight coefficient and no
conversion, over 317,406 measured fish. With `W = a*L^b` and b around 3.15, an
unconverted Pre-Anal-Fin length is wrong by **19x to 118x** — *Malacocephalus
laevis* 118x, *Nezumia sclerorhynchus* 76x, *Nezumia aequalis* 63x. obus does
not decline to predict for these; it predicts from the wrong length.

A neat irony sits in the roxygen. `dr_add_length_tl()` records that it excluded
Alepocephalidae and Chimaeridae because Marine Scotland's `7_Species_QA` gave
no primary citation — the right call on the evidence then available. FishGlob
carries those same families cited to Mindel et al. 2016, so the citation obus
was waiting for exists. But they are the *mild* cases, 1-2x; the severe ones
are Macrouridae obus never had at all. Still open beyond that:
`LengthType == "2"` (Standard Length) covers 932,218 rows with no conversion
available at all.

---

## 2026-09-17 — `dr_HL_collapse()`, and two facts the TODO had backwards

Built the collapse verb. It is 16 exports now, `R CMD check` 0/0/0, 387 tests
(up 50). The function itself was the easy part; what is worth recording is
that writing it corrected the item that specified it, twice.

### `SpeciesValidity` is a record type, and it collapses

`TODO.md` said "`SpeciesValidity` is a filter, not a collapse — like
`haulval`", so the first implementation refused it and the error message told
the caller to `filter(SpeciesValidity == "V")` first. Both halves wrong.

`"V"` is a `HaulValidity` code. `SpeciesValidity` is numeric —
`1` on 13,310,442 rows, then `2` (393,143), `0` (71,070), `10` (218,076),
`5` (8,863), `6` (10), `4` (1). The roxygen example as first written returned
**zero rows**, and passed `R CMD check` because it was in `\dontrun{}`. That
is the second `\dontrun{}` example in this package to be wrong in a way only
running it catches.

The advice was worse than the typo. `datrasdoodle2`'s `catch-and-length.qmd`
has a section headed "`SpeciesValidity` separates records; it is not a
filter": it is a **record type**, DATRAS deliberately allows several per
species per haul — lengths on one row, a total-only count on another — so
filtering to `1` discards real records rather than bad ones. It then says
plainly that summing over it "is the right operation for a total and costs
nothing measurable — but do it deliberately."

Which is exactly what the verb is for. Naming a dimension in `collapse` *is*
the deliberateness. So `SpeciesValidity` moved from refused to freely
collapsible, and the CPUEL example lost its filter and got simpler:
obus's eight fields reduce to CPUEL's three in one call, no filtering at all.
The Can-Mar caveat — real length data on validity-`5` rows where no other
survey does that — is carried in the roxygen.

### `accuracy` and `LengthType` are refused by the data, not by the signature

The TODO said the argument "refuses two fields", full stop. But its own
done-criterion was "a one-line example turning obus's eight fields into
CPUEL's three", and CPUEL's three are haul × species × length class — which
you cannot reach without dropping `accuracy` and `LengthType`. An
unconditional refusal makes the stated goal unreachable, so the refusal has to
be data-dependent.

Measured 2026-09-17 to settle it. Collapsing to `.id` × `Valid_Aphia` ×
`length_mm` gives **13,214,965 groups**, of which **18 mix `accuracy`** and
**4,051 mix `LengthType`** — 0.031%. (Higher than the per-dimension 15 and
3,909 in `dr_HL_length()`'s roxygen, because dropping five dimensions at once
merges more rows than dropping one.) So the check errors on exactly the 4,069
groups where summing would invent a count, and lets the other 99.969% through.
`{DATRAS}`'s `addSpectrum()` collapses a mixed `LngtCode` to the coarsest with
only a warning; this errors and names the group.

Two things fell out of building it:

- **The check is against the *resulting* grain, not the input.** Two rows that
  differ in `LengthType` but also in `SpeciesSex` never land in one group, so
  collapsing `LengthType` alone is safe there. A test asserted the wrong thing
  first and the code was right — worth a regression test, which it now has.
- **The full-archive example errors**, correctly, because the archive does mix
  `LengthType`. The roxygen example is scoped to one survey, which is how
  anyone works anyway. Scoping an example to make it pass would have been the
  wrong fix; scoping it because the unscoped claim is false is not.

### The `DataType == "C"` guard needs no `DataType` column

`HL_length` does not carry `DataType`, so `dr_HL_length()`'s
`first(DataType) == "C"` rule cannot be re-applied here. It does not need to
be: `DataType` is haul-level and `.id` is never collapsed, so every row of an
output group shares it, and a group's `n_measured` is therefore all-`NA` or
none. The ordinary all-`NA` guard reproduces the rule exactly. Verified on
BITS 2019 (a genuinely mixed survey): 16,589 `NA` on both backends, zero
spurious zeros. That is also why `.id` is refused in `collapse` — the error
message says so, because collapsing it would silently break the guard.

### Testing across backends, offline

The two guards only *diverge* across backends — `sum(x, na.rm = TRUE)` over an
empty group is `0` in R and `NULL` in SQL — so testing one proves nothing. The
new test file runs every aggregation assertion twice: once on a synthetic
eager data frame and once on the same rows in an **in-memory DuckDB**, which
is the same SQL translation the published tables use and needs no network.
`DBI`, `duckdb` and `withr` added to `Suggests` for it.

The same divergence bites the mixing check itself: `n_distinct()` counts `NA`
as a level in R while `COUNT(DISTINCT)` ignores `NULL` in SQL, and
`LengthType` is `NA` on 70.74% of `HL_length` — so the backends would have
disagreed on exactly the rows that matter. Coalescing to a sentinel string
before counting makes them agree; there is a test for it.

### The `mid_lengths` citations were wrong

Fixed in `TODO.md` the same day. The item cited `R/weight.R:641` and
`R/length.R:572`. There is no `length.R:572` — **all three sites are
`DATRASextra/R/weight.R`**, at `:572` (`.get_wgt_one_custom()`), `:641`
(`.get_wgt_one_lookup()`) and `:688` (`.get_wgt_one_ca()`), and the item named
two of the three. The bug is confirmed: `cm_breaks[-1] + dls/2` is the upper
bound plus half a width, i.e. the midpoint of the bin *above*, against
`addSpectrum()`'s `cut(right = FALSE)`.

The evidence is stronger than the item claimed. At `:576` and `:692` the
plus-group branch rewrites the last element as `cm_breaks[nl-1] +
dls[nml-1]/2` — the *correct* lower-bound form — so the right formula is
sitting in the same function, applied to one bin only.
`.get_wgt_one_lookup()` has no such branch at all.

Same shape as the 09-11 `dr_impute_spread()` error: a TODO written from memory
of a package rather than from reading it. Third instance. The check is still
cheap — open the file before citing a line in it.

### Same day: the `SpeciesValidity` filter advice was wrong in four places

Following the finding above to its sources. `AGENTS.md` said "for most
surveys, filter to `SpeciesValidity == \"1\"`", and the same advice had been
copied into `dr_HL_summary()`'s roxygen, `dr_con()`'s table description, and
the `catch-tables.qmd` article. It was wrong in all of them, and it is the
kind of wrong that deletes data rather than merely misleading.

Measured 2026-09-17 before changing anything, since the claim that it was
wrong needed to be measured too:

- Filtering `HL_summary` to `"1"` drops **464,858 of 2,291,457 records
  (20.3%)**. The codes are `1` (1,826,599), `4` (169,955), `7` (90,803),
  `5` (76,762), `2` (49,882), `10` (37,371), `0` (20,523), `6` (19,562).
- Filtering `HL_length` drops **691,163 of 14,001,605 rows (4.9%)**, covering
  **37,302,307 fish**.
- **Can-Mar is the only survey with validity-`5` rows in `HL_length`** — 8,863
  of them, and no other survey has a single one. So a blanket filter does not
  thin a survey's data, it deletes that survey's measurements outright.

The remedy is to sum across `SpeciesValidity`, which is what
`dr_HL_collapse()` now names. Corrected in `AGENTS.md` (which says what it
used to say, so the change is auditable) and in both roxygen sites. The
article's line at `catch-tables.qmd:1574` is left alone — it is a deliverable,
and editing one is a separate decision from reporting the defect.

Worth naming the pattern rather than just the fix: the wrong advice was in
four files because it was *copied*, and the correct reasoning was sitting in
`datrasdoodle2` the whole time. That is the four-repo drift problem in its
most concrete form yet — obus was not stale relative to ICES, it was stale
relative to its own downstream consumer.

`TODO.md` trimmed the same day, under its own intake rule: the status line had
started accumulating a changelog, and the swept-area and
`length_type_conversion` items had grown into ~60 lines of evidence that
`DEVLOG.md` already carries verbatim. Checked key by key that nothing existed
only in `TODO.md` before removing it. 168 lines down to 105, six items, each
now action + why + done + pointer.

### And the article, plus a hole in the verb it exposed

Fixed `catch-tables.qmd:1574` too, on request. The section around it was
already better than `AGENTS.md` had been — it says the codes describe *what
data is present, not how good it is*, that there is no ordering and so no
"most valid" code to collapse to, and it already carried the Can-Mar warning.
The defect was narrower than expected: a single chunk labelled `# the usual
starting point` presented the filter as the default, contradicting the
section's own reasoning four paragraphs further down. Replaced with the two
options stated as not equivalent, the measured cost of the filter, and a
worked sum. Can-Mar strengthened with the measurement: **all 8,863
validity-`"5"` rows in `HL_length` are Can-Mar's**, so the filter does not
thin that survey, it removes its length data entirely while leaving every
other survey untouched — the most misleading shape a filter can have.

Writing the replacement found a hole in `dr_HL_collapse()`, shipped an hour
earlier. The obvious thing to write in an `HL_summary` section is
`dr_con("HL_summary") |> dr_HL_collapse("SpeciesValidity")` — and it would
have **silently done the wrong thing**. `HL_summary` carries `n_haul` and
`n_measured`, so the "does this look like a length table" test passed, and the
verb would then have put `w_haul`, `n_totalnumber` and `p_females` into the
*grain* rather than summing them: a result that is not wrong-looking, just
wrong. Now refused by name, with the reason `p_females` cannot be summed at
all. Test added; 388.

The general point is worth keeping. `dr_HL_collapse()` identified its input by
the columns it *needs* rather than by the columns that would disqualify it,
and a sibling table satisfied the first test while failing the intent. Writing
the documentation is what found it, which is the second time this week that
using the API in prose has caught something the tests did not.

Confirmed while checking the article's chunks that collapsing
`SpeciesValidity` on `HL_length` returns 14,001,590 rows from 14,001,605 —
exactly the 15 merged groups the roxygen claims, arrived at independently.

### Working Principle 8: stop writing down numbers that were never the argument

Prompted by the obvious objection to the day's work — DATRAS grows, so every
count anyone states is already stale, and chasing them is unbounded. True, and
the repo had already diagnosed it: `PLAN-qc-checks.md` §7 says opus's 13
curated findings "cannot be re-measured, because their extents are prose".

Counted the exposure before writing the rule. Hard-coded grouped numbers in
prose: `DEVLOG.md` 143, article 115, `AGENTS.md` 72, `PLAN-qc-checks.md` 30,
`TODO.md` 3. And the article runs **26 evaluated chunks against the live
archive while using inline `` `r ` `` for none of its 115** — it has the
machinery to measure itself and uses it only for displayed code, never for
sentences.

The principle refuses the framing that this is one problem. The numbers do
three jobs: **invariants** (belong in tests, not prose), **load-bearing
findings** (which are nearly always a qualitative claim — *only, exactly one,
none* — wearing a number, and the qualitative form survives growth), and
**denominators** (backdrop, always stale, nothing moves). Only the middle kind
needs a mechanism. The test before writing any number: if it were 10%
different, would the sentence change?

Deliberately paired with Principle 4 rather than qualifying it — measure
everything, write down only what argues. And `DEVLOG.md` is explicitly exempt:
frozen numbers in a dated notebook are correct, and are what make stripping
the other files safe.

Not acted on yet. The article pass and the §7 snapshot mechanism are the work
this implies; the principle only says which numbers are worth the effort.

### The article pass, and why it converted 11 numbers and not 115

Applied Working Principle 8 to `vignettes/articles/catch-tables.qmd`. The
naive reading of "convert the hard-coded numbers" would have been wrong and
expensive, so this records the line that was drawn.

**Most of the 115 are not counts.** They are results of analyses that took
real work — the CPUEL reconciliation buckets, a 95% CI of [49.69-50.85] on
directional noise, the rounding-regime classification, the `SpeciesCategory`
multiplier comparison. Computing those inline would embed whole analyses in a
reference article and add minutes to every render, to re-derive a figure whose
*claim* does not move. Those stay as dated evidence, which is what Principle 8
asks for.

**What did convert is the structural counts**, which are the ones that
actually drifted: `HL_length` rows (5 occurrences), `HL_summary` rows (3), and
`HL_summary`'s `.id x Valid_Aphia` group count — the last recorded as
**2,290,203** in the article and **2,290,235** in `dr_con()`'s roxygen, two
vintages of one quantity. Measured today: 2,290,235, so the article's copy was
the stale one. It is now computed, so that particular disagreement cannot
recur.

A hidden setup block measures them once (11.4 s for three queries, against a
render already in minutes) into a list `M`, with an `N()` formatter so the
prose reads exactly as before. Nine inline `` `r ` `` references replace the
typed figures. Verified in the rendered HTML that every one prints the same
string it used to — except the stale one, which now prints 2,290,235.

**One case earned a fourth query on its own.** The prose said "366,013 of
`HL_summary`'s rows have no length rows behind them", and the displayed chunk
*immediately below it* computes that same number. Matching today, but on the
next refresh the article would have contradicted itself on the same screen —
the worst shape this failure can take, because it discredits the surrounding
prose too. Both the count and the percentage are now computed; the chunk stays
displayed, because it is also the runnable example.

Added a short note to the introduction saying which numbers re-measure and
which are dated, so the distinction is visible to a reader rather than being a
private convention. Article renders clean, 53/53 chunks, no warnings.

Cost worth recording: the setup block adds ~13 s to every render, and the
`.qmd` can no longer be read as plain text for those figures. That was the
trade Principle 8 named in advance; it applies to one file.

### The AGENTS.md pass — four edits, not seventy-two

Applied Principle 8 to `AGENTS.md`. Inline `` `r ` `` is not available here
(the file is never rendered), so the moves are different from the article's:
an invariant goes to a test, a relation replaces the figures it produced, and
a snapshot gets labelled as one. Four edits, from 72 numbers.

**The grain invariant left the prose.** It read "eight fields, 0 duplicated
groups over all 14,001,605 rows (re-verified 2026-09-08)" — a *property*
dressed as a measurement, complete with a hand-re-verification date. It is
already asserted by `PUBLISHED_GRAIN` in `test-published-schema.R` against the
published files on every run, so the prose now says the table is exactly
unique at those eight fields and points at the test. No row count, nothing to
re-verify by hand. The per-dimension duplicate counts stay, dated, because
there the *relative sizes* are the argument for why all eight are
load-bearing.

**A relation replaced three counts.** "CA is 5,968,027 - 305,976 orphans, and
HL is HL_length's 14,001,605 + 366,013 bulk-only rows" is really two
identities that survive the archive growing, stated in the one form that does
not. Verified both per-survey before rewriting (NIGFS, 2026-09-17, exact on
CA and HL).

I had meant to make those identities a test, and stopped. Two reasons, both
worth recording rather than quietly dropping: `dr_get_datras()` takes **93 s
for a single small survey**, against a whole suite that runs in ~60 s, so it
does not belong in `R CMD check`; and NIGFS turns out to have zero orphans and
zero bulk-only rows, so it would have asserted `x == x + 0` and proved
nothing. Putting it in `data-raw/CHECK_datras_adapter.R` would be the right
home, but doing it properly means replicating that script's exact
survey/year/quarter/aphia/haulval/stdspec filter, and a check that is subtly
mis-filtered is worse than none. Left undone deliberately.

**The full-archive block is now labelled a dated snapshot, deliberately
frozen** — which is what it always was. While labelling it I checked which of
its claims are actually load-bearing elsewhere: `.id` uniqueness is asserted
(`PUBLISHED_GRAIN` carries `HH = ".id"`), so it is not resting on the
snapshot; **zero orphan HL rows is asserted nowhere**, and the file now says
so, because that is exactly the kind of claim someone would rely on assuming
it was checked.

The performance block (2026-09-09 timings) and the historical findings in
Principles 4-6 were left alone: they are dated evidence for claims that do not
move — "DATRAS is not big data", "under a minute" — which is the form
Principle 8 asks for.

`R CMD check` 0/0/0, 388 tests.

### The article gains a formal specification, and the collapse verb

Two gaps, both found by reading the article as a newcomer would rather than as
its author.

**It never said what the tables contain.** For a document that calls itself a
reference article, `HL_length` and `HL_summary` were introduced only
obliquely: "What each table answers" is a *comparison* (one row is / which
species / numbers / weight), 350 lines in, and "Why these columns, and which
of them could go" argues about trimming them. Nowhere was there a plain
field-by-field statement. A reader had to reconstruct the schema from prose or
go read the roxygen.

New section **"The two tables, formally"**, placed immediately after the
opening motivation and before any argument. It is built the Principle 8 way:
**the column list and types are read from the published files at render**, and
only the meanings are authored. A column added to obus and not described shows
up in the rendered table as "undocumented -- add it to `DESC`", so the article
cannot silently fall behind the data. Currently 0 such gaps across 18 + 16
columns. `n_haul` and `n_measured` are described per-table rather than per-
name, because they are genuinely different quantities in the two.

**"You never need an AphiaID"** earned its own note. Both tables carry
`latin`, `species` and `rank`, so `filter(species == "Atlantic herring")`
works. That is not cosmetic: `Valid_Aphia == 126425` is unverifiable on sight
(it is *Sprattus sprattus*), and a typo returns an empty table rather than an
error -- the same quiet failure as a wrong survey code.

**`dr_HL_collapse()` now appears where the reader meets the problem**, in
"What makes a row unique", which is the section explaining the eight
identifying fields and warning that dropping one is silent. It is introduced
as what a hand-rolled `group_by()` loses rather than as a convenience, and it
says plainly that it does not reproduce `HL_summary`.

One rendering defect fixed on the way: em dashes inside the R description
strings came out as literal `<U+2014>` through `kable()`. Replaced with `--`
inside the chunk, which pandoc converts properly. Em dashes in the prose are
untouched -- this is a chunk-string problem, not a file-wide one.

Article renders clean at 2,146 lines.

### Appendices, and a table that had become redundant

Moved the reference and evidence material out of the reading path rather than
splitting the article in two. The split was the other option and was
deliberately not taken: Part II would stand alone — it is about the exchange
format and would be almost unchanged if obus did not exist — but Part I's
central claim, that every analysis performs these same steps and everyone gets
them subtly wrong, is *proved* by Part II's eight ranked obstacles. Separating
them leaves the proposal without its evidence and the catalogue without its
motivation. Appendices are also reversible, where a split changes anchors and
the pkgdown index.

Four blocks moved, 446 lines: the CPUEL reconstruction, the
`{DATRAS}`/`{DATRASextra}` interoperability run, the field-name crosswalk, and
the register of cross-document discrepancies, plus the R/SQL `NA` note.
Reading path **2,142 -> 1,717 lines**; Part I is now 502 and Part II 1,090.

Heading text was left byte-identical on every moved section, deliberately.
Auto-generated anchors derive from heading text, so renaming them to
"Appendix A" and so on would have silently broken every inbound link for a
cosmetic gain. Verified after rendering: **405 internal links, 0 broken**, and
81 headings against 80 before — the one addition being `# Appendices` itself.

**"What each table answers" was the casualty of the new spec section.** Adding
a formal field listing made four of its seven rows redundant — `One row is`,
`Numbers`, `Weight`, `Sex` all restate column meanings now stated once. Cut to
three rows and renamed **"Which table for which job"**, which is what it was
actually for and what a column list genuinely cannot show. The one distinction
worth keeping got promoted out of the table into prose, because it is the one
that catches people out: `HL_length` holds only what was *measured*, so a
species list taken from it is not a list of what was caught.

Two pointers updated for the move: the introduction now says two parts *with
appendices* and names what is in them, and the proof-of-concept reference that
read "which is shown below" now says "worked through in the appendices".

### Legacy field names out of the prose, current names in

The article had accumulated ICES's legacy field names — `CatIdentifier`,
`TotalNo`, `SubFactor`, `HLNoAtLngt`, `NoMeas` and a dozen more — in ordinary
prose, where the current names belong. **90 replacements across 69 lines.**
The mapping is opus's `op_field_spec()`, not a hand-written list: 65 old/new
pairs, of which 13 actually occur here.

**What the pass had to protect, which is most of the interest.** A blanket
replace would have been wrong in five distinct ways, and the first attempt
committed one of them:

- **`Sex` is not a single mapping.** ICES's legacy `Sex` is `SpeciesSex` in HL
  and `IndividualSex` in CA. Excluded entirely — and it turned out every
  occurrence was either an English word ("Sex-specific numbers") or CPUEL's
  own lower-case `sex` column, so nothing needed changing anyway.
- **Quotations must keep the quoted document's spelling.** The first
  implementation protected quotes per line and so rewrote `HaulDur` *inside* a
  quotation that wrapped across two lines. Caught in the preview, not after.
  Rewritten to mask protected spans globally across the document.
- **Claims about what a document literally contains.** "…contains no
  occurrence of `SpecVal`" becomes false if you rename it. Also "zero grep
  hits". Excluded by pattern.
- **Fields ICES did *not* rename.** `Ship`, `StNo` and `HaulNo` appear in a
  sentence saying exactly that they are not renamed.
- **The register and the documentation-error section** are about what ICES
  documents say, so legacy names are the subject there, not an artefact.

The bounded-quote regex needed two passes: unbounded, any two quote marks
anywhere in the file protected everything between them, which silently cut the
change set from 85 to 17. Both failure directions were only visible because
the script printed a diff preview before writing.

**Two things the pass exposed.** The field glossary read `Legacy (current)`;
it now reads `Field (legacy name)` with the current name leading, which is the
whole point. And the stated identities were left inconsistent by an earlier
edit — one instance converted, four siblings still legacy — so
`TotalNumber = SubsampledNumber × SubsamplingFactor` and
`SubsamplingFactor = SpeciesCategoryWeight / SubsampleWeight` now read the
same way everywhere.

### "HL row 20" identified nothing to a reader

Raised in the same pass. The article cites ICES's field descriptions as "HL
row 20", "HH row 29", "HL row 17" — which is precise for anyone with the
spreadsheet open and opaque to everyone else. Added a short note where the
citations first appear saying what the form means (one sheet per record type,
one row per field), and **named the field each cited row defines** at every
remaining bare occurrence: `HH row 29 (DataType)`, `HL row 17, TotalNumber`,
`HL row 19 (SubsampledNumber)`, `HL row 25 (NumberAtLength)`. Several already
did this; now they all do.

405 internal links, 0 broken, renders clean.

### One sentence that claimed to know what ICES's authors were thinking

"ICES's own authors were not certain whether duration belongs in the divisor."
Removed, and worth recording why rather than just fixing it.

The evidence behind it is a bracketed editorial query in the 2006
variance-estimation report — *"[Are they assuming each haul is one hour? If
not should number of hours fished be included in the division?]"* — beside a
CPUE formula with no duration term, and the 2007 successor's deletion of the
question while keeping the formula. That is good documentary evidence. The
sentence drawn from it was not a reading of the evidence but an inference
about people's state of mind, and it fails the article's own opening standard:
every claim is either a quotation from an ICES document or a measurement of
the archive, and this was neither.

It was also loose on its own terms. The query reads "Are **they** assuming" —
a reviewer questioning someone else's formula in a document marked `DRAFT` on
its cover. So it is not evidence of *the authors'* uncertainty even taken at
face value; it is evidence that a reviewer raised a question.

What the documents actually support is narrower and, as it turns out, sharper:
the query was **closed by removal rather than by an answer**. What survives in
print is a CPUE formula with no duration term, and no longer the note that
challenged it. That is a statement about the documentation, which is the
article's subject, rather than about the competence of the people who wrote
it, which is not.

Swept the article for the same move and found none: the only two other hits
for this class of phrasing both use "oversight" in the opposite direction, to
say explicitly that something is *not* one. The register entry built on the
same evidence (D13) was already clean — "carries an unresolved editorial query
in its body text" — which is why this stood out.

### Trimming the nit-picking: 225 lines out of the reading path

The test applied was "does this matter for *selling* `HL_length` and
`HL_summary`?", and it turns out the article had two jobs fighting each other.
Selling the tables needs enough evidence that the format is genuinely hard,
stated crisply. Being a complete forensic record needs exhaustiveness. The
second actively damages the first: it buries the three or four findings that
would persuade an ICES audience under a mass of equally-weighted detail.

The sharper version of the problem, which is what decided the cuts:
**spending 340 lines decomposing a 3.85% disagreement makes the disagreement
look like a defect of the tables rather than of the submissions.**
Over-documenting a flaw invites a reader to file it as yours. The finding that
sells the tables is that the two routes disagree and the gap is *information* —
which is why both numbers are published. The bucket-by-bucket forensics argue
against the product.

Moved to the appendices, not deleted, so nothing is lost:

- From obstacle 2, the forensic decomposition — *What explains the
  disagreement*, *Can-Mar, unexplained*, *Duplicated length series*, *What is
  not responsible* (135 lines). The headline finding, *Where the two routes
  disagree*, stays in the flow, followed by a short paragraph saying what the
  decomposition found and why the gap is a property of the submissions.
- From obstacle 3, *The same weight written on two category codes* (89 lines),
  with the finding and `{obus}`'s treatment kept in the flow.

Folded rather than moved: *Other weight questions, all open* (27 lines). Two
of its three bullets were already in *What remains open* verbatim — the
`DataType` C standardisation and the `SpeciesSex` weight-key item, both
carrying their `[D11]` reference — so it was a second list of unfinished
business running beside the first, which is the one thing that genuinely
weakens a proposal. Its unique contribution, the `w_haul / n_haul` instrument
that would make the whole family testable at once, is preserved as a closing
paragraph there.

**Part II 1,090 -> 876 lines; reading path 1,717 -> 1,503.** 404 internal
links, 0 broken; 80 headings against 81, the one loss being the folded
section. Verified line by line against the pre-trim copy that the only text
not carried forward is the folded block and five headings promoted from `###`
to `##`.

One splice bug caught in verification rather than by eye: the paragraph
establishing that `w_haul` is `NA` and not `0` for an unweighed species sits
at the end of the weight-forensics section but is a core statement about a
published column, so it was kept in the flow — and the splice inserted a copy
while the original was still there. It rendered twice. Fixed, and the check
that caught it was searching the rendered HTML for `WGT_NONE` rather than
re-reading the source.

### Five worked examples in Part II, where the density was inverted

Read the article through as a newcomer would and measured what was actually
wrong, rather than guessing. The examples were in the wrong half:

| | lines | examples |
|---|---:|---|
| Part I | 502 | one per **41** lines |
| Part II | 872 | one per **96** lines |

And inside Part II they were in the wrong *sections*. Obstacle 1 —
sub-sampling and the raising factor, which the article's own roadmap says
"sets every number in both tables" — ran 95 lines across three explanatory
subsections **without showing a single record**, while obstacles 4-7, which
the same roadmap says "no longer cost anything once handled", had six examples
between them. Obstacle 3 and obstacle 8 had none at all.

Five added, each a real record checked before it was written up:

1. **`DataType` R against `DataType` C, side by side.** The R cod record raises
   21 measured fish by 1.4466 to a reported 30; the C record shows five fish
   measured in a 30-minute haul appearing as 10, with the factor at 1. The
   same arithmetic is false under R and true under C, which is the whole of
   the documentation error two sections later.
2. **A pseudo-category record**, four rows, showing all three claims of the
   `P` memo at once: `11`/`12` sharing a first digit so they are one main
   category, factors 16.032 and 1.000 differing within it, and one
   `SpeciesCategoryWeight` of 2020 written four times.
3. **Both candidate formulas computed on a real record** — documented 21
   against live rule 30.3786 against reported 30. The archive-wide version was
   tried and rejected: 22 s to run and it *weakens* the point, because 79.8%
   of `R` groups do satisfy the documented formula, simply because most were
   never sub-sampled.
4. **The same P record read back from `HL_summary`** — `w_haul` 2020, not
   8080. The collapse demonstrated rather than asserted.
5. **`SpeciesSex` counts**, showing `NA` (7.6M, not sampled) and `"U"` (3.3M,
   unidentified) as genuinely separate populations.

Part II 872 -> 967 lines, density one per 96 -> one per 64.

**The examples exposed a display bug that had been there all along.** `pillar`
prints three significant figures by default, so the raising factor rendered as
`1.45` — and 1.45 x 21 does not give 30. Worse, the sprat walkthrough in Part I
has said "1606.3 against 1606.304" since it was written, while the table above
it printed `1606.3` in both columns: **the distinction the sentence is built on
was never on screen.** Set `pillar.sigfig = 7` in the setup chunk. Seven rather
than five because the two routes differ at the fourth decimal and that
difference is the entire point of the comparison.

Also corrected a species named from memory: 126444 is Norway pout, not
haddock. Caught by running the example before describing it.

475 internal links, 0 broken. Reading path 1,601 lines.

### Reordering, and three kinds of number that were never doing any work

**"Why these columns, and which of them could go" moved** to sit after "Why
two tables and not one" rather than before it. It argues against the column
set, and it was doing so before the reader had been given a reason to want the
tables at all.

**A refinement to Principle 8, learned by getting it wrong.** The sentence
"`length_cm` is exactly `length_mm / 10` — checked on all 14,001,605 rows, no
exceptions" was *converted to a computed figure* on 2026-09-17 and *cut*
on 2026-09-18. Making a number re-measure itself fixes staleness, not
relevance, and "no exceptions" had already said the whole thing. The
denominator was never doing any work; automating it only meant it would be
wrong less often. Principle 8 now says so explicitly, because the mechanism is
seductive enough to substitute for the judgement. Swept for the same shape —
a large count sitting beside an absolute claim — and found only this one; the
others ("1,925,444 groups, zero differing") genuinely need their scope, since
zero differing over a dozen groups is not the same claim as over 1.9 million.

**The storage accounting is gone.** "That costs 3.3 MB against `n_hour`'s
25.8", "13.5 MB of 190", "23.7 MB together", "`.id` … 66.6 MB, 35%". The
figures argued *against* the section they were in: `HL_length` is under
200 MB, so quoting megabytes invites the reader to conclude the redundancy
costs nothing — which is true, and leaves the case for trimming with no force.
The cost that actually matters is **interface**: every column is one more
thing a user has to understand and a maintainer has to keep true. The section
now says that instead, and the per-hour bullet makes the sharper point it was
burying — publishing `HaulDuration` and letting the user standardise is the
table that stops presuming what the next analysis needs.

**Who decides was too narrow.** "What they should carry is for the survey
groups to settle" named one constituency of three. The survey working groups
know what their data can support, the Data Centre knows what it can build and
keep correct, and the assessment and ecosystem groups downstream are who the
columns are for. Saying "survey groups" alone also quietly wrote the Data
Centre — who would actually host this — out of a decision about their own
product.

One transient render failure worth not mis-diagnosing: the archive was briefly
unreachable mid-render and the run halted at chunk 3. Nothing to do with the
edits; re-ran clean. 475 links, 0 broken.

### The CPUEL claim was arguing against itself

"`HL_length` is that same table for all 29" followed immediately by "98.5% of
CPUEL's rows and 94.1% of its counts" is a sentence that undermines its own
first half. For two tables that should be the same calculation, 1.5% and 5.9%
are not rounding residuals — they are **roughly eighty thousand rows and three
hundred thousand counts**, and quoting them as a match rate rather than as
absolute numbers made them look smaller than they are.

The hedging around them made it worse: "where the two snapshots are of the
same vintage it reproduces CPUEL on effectively every haul and count that can
be *fairly compared*" is three qualifiers deep before any figure appears, and
reads as excuse-making rather than measurement.

Rewritten to separate two claims that were tangled together:

- **Definition and coverage** — `HL_length` computes the same quantity, by the
  same arithmetic, for 29 surveys rather than 8. Unqualified, and the strong
  claim.
- **Numerical agreement** — closely, not exactly, and the gap is *not closed*.
  The vintage confound is stated as a limitation of the comparison rather than
  smuggled in as a precondition; BITS's two documented causes keep their D-
  references; SWC-IBTS stays unexplained and is now said to remain so.

It ends on "the same calculation, demonstrably; the same numbers, not yet",
and says a reader should know which of the two claims they are relying on.
Admitting the gap is the stronger position: the previous version invited a
reader to find the 1.5% themselves and conclude it had been glossed.

**An internal contradiction fell out of this.** The appendix asserted "the
residual is accounted for and none of it is arithmetic" while the main text
said SWC-IBTS was unexplained. "Accounted for" claims quantification that was
never done — the causes are *named*, and their shares are not measured. The
appendix now says exactly that, and that the comparison cannot separate a
vintage difference from a real disagreement.

Also dropped the article's only `datrasdoodle2` reference, which pointed at a
chapter of another book for "the full comparison" — an article that argues a
case should not send the reader elsewhere for its own central evidence.

### A read-through after the edits: four things the edits themselves broke

Nothing structural — the article reads in order now — but a week of targeted
edits leaves seams, and three of these were created by earlier fixes rather
than found in the original.

- **A heading that asserted what its own body withdraws.** "`HL_length` is
  CPUEL, generalised" survived the rewrite that ended the same section on "the
  same calculation, demonstrably; the same numbers, not yet". Fixing the
  paragraph and leaving the heading is the same overclaim one level up. Now
  "The same calculation as CPUEL, and where the numbers differ", which
  previews both halves. Safe to rename: the anchor is referenced only by the
  auto-generated table of contents, not from prose.
- **A cross-reference to the wrong section.** The formal specification tells a
  reader that `dr_HL_collapse()` "is described under record types" — true when
  it was written, and false since the fuller treatment went into "what makes a
  row unique". A pointer written before the thing it points at settles.
- **"Two differences run the other way"** lost its referent when the paragraph
  above it was rewritten. It had meant "as against the disagreement just
  described"; now it reads as if something has been reversed. Replaced with
  what it actually means: two differences that are by design, not residual.
- A ragged line left by cutting the storage figures mid-paragraph.

The habit worth keeping from this: after changing a paragraph, read the
heading above it and the sentence after it. Both of the substantive breaks
above are that exact shape — an edit that was correct in itself and left its
neighbours asserting something else.

475 links, 0 broken.

### "Those steps" pointed 180 lines uphill

`What that saves you downstream` opened on "so **this** is done once" and
"none of **those steps** is hard" — two unanchored back-references to the four
bullets in the parent section. They were adjacent when written; the formal
specification (99 lines) and the CPUEL section (46) have since been inserted
between them, so the reader was being asked to hold a list from four screens
earlier.

Fixed by restating the four inline rather than by adding a link: a reader who
has to jump back has already lost the thread, and the restatement is one
sentence. Both references now resolve on the spot.

One slip caught on re-reading the fix: the first attempt said "the four steps
this section opened with", but the bullets open the parent `##` section, not
the `###` the sentence sits in. Naming them makes any locator unnecessary, so
it went.

This is the same shape as the four seams fixed yesterday — a passage that was
correct when written and was invalidated by something inserted above it. Worth
noting that moving material is not a free operation even when nothing is
deleted: every relocation lengthens some back-reference somewhere.

### The article's opening sentence was wrong for a third of the archive

Challenged, and correctly. The framing sentence read:

> Taken at face value a length row says "*n* fish measured", not "*n* fish
> caught".

Under `DataType` C that is false in both halves. The submitter has already
raised the number *and* already divided by the hours fished, so the row
carries a catch rate; `SubsamplingFactor` is 1 and no physical count of
measured fish survives at that grain. Measured today: **4,651,701 of
14,001,605 length rows (33.2%), from 49,717 of 150,217 hauls.**

Two things make this worth more than a correction. First, **the article
already knew**: obstacle 1 says `n_measured` is `NA` for C precisely because
the convention reports a rate, the field glossary says "Per-hour for
`DataType` C only", and the worked C example added two days ago shows five
measured fish appearing as a `NumberAtLength` column summing to 10. The
opening paragraph and the body had been contradicting each other, and the body
was right. Second, it is the **first substantive sentence of the argument** —
the one a reader uses to decide whether the author understands the format.

Rewritten to make the variability the point rather than a caveat: under most
conventions the number is fish measured and the factor relates it to fish
caught; under C it is neither; so **the same column does not carry the same
quantity in every submission** — and which one it carries is not visible in HL
at all, only in `DataType`, over in the haul record. That is a stronger
opening than the original, because it is the actual hazard, and it sets up the
raising section instead of having to be walked back there.

The first of the four steps gained its exception in the same edit: "raise the
measured numbers by the sub-sampling factor — *except where the convention has
already done it*". Swept for the same error elsewhere and found none; the
glossary and the obstacle sections had it right all along.

The general lesson is about where errors of this kind survive. This one lived
in the **introduction**, which is the part least likely to be re-read against
the evidence, and it was contradicted by three separate passages further down
without anyone noticing — including by an example I added myself while
believing the opening was fine.

### Naming the actual defect: HL is untidy, and the two tables are its normal form

A suggestion that turned out to be the missing spine of Part I. The article
described the *symptoms* of HL's shape in five separate places — a total
repeated across length rows, a weight repeated across sex rows, a weight
shared across P sub-categories, `TotalNumber` standing on all fourteen rows of
the sprat haul — and never once named the single structural fact underneath
them. The word "tidy" appeared twice in the whole file, both times as a
`tidyr::` call.

New section, **"What is wrong with the HL table"**, placed after the four
steps and before the specification, because it is the groundwork the
specification was resting on unstated:

- **HL is one table doing two jobs.** `LengthClass`/`NumberAtLength` describe
  a length class; `TotalNumber`, `SubsampledNumber`, `SubsamplingFactor` and
  `SpeciesCategoryWeight` describe the species category as a whole. The second
  set is one value each, written onto every length row because the file has
  only one row shape available. That is Wickham's *multiple observational
  units in the same table* [@wickham2014tidy], and its consequence is the one
  DATRAS users keep meeting: **a column you must not add up.**
- Two properties compound it: `LengthClass` is a number whose unit lives in
  another column (`LengthCode`), and `NumberAtLength` is a quantity whose
  identity lives in another *table* (`DataType`, in HH) — which is the point
  the opening paragraph gained yesterday, now doing structural work rather
  than sitting as a caveat.

The payoff is that **the split into two tables stops looking like a packaging
decision**. One table per observational unit is the tidy prescription, and
`HL_length` and `HL_summary` are exactly that: one row per observation of one
kind, each column a single variable in a stated unit, with the `DataType` and
`LengthCode` branching resolved once at build time instead of in every
analysis. "Why two tables and not one" now opens by saying the structural
answer is above, then keeps its two empirical reasons — which is the right
order, since a normalisation argument that did not also fall along a seam the
data has would be academic.

Kept honest in two ways. The claim is scoped to "every repeated-value hazard
in Part II", not every hazard — obstacles 5 to 8 are other things. And the
section says outright that both tables are deliberately *denormalised* in
carrying a few derivable columns, pointing at the section that argues which
could go, rather than claiming a purity they do not have.

One lead-in needed fixing as a consequence: "The two tables, formally" began
"Before the argument for them, what they actually are", and there is now an
argument immediately above it.

Part I 502 -> 587 lines. 477 links, 0 broken.

### Read-through after the tidy section: it was spoiling its own worked example

The framing lands, but adding a general statement ahead of a concrete
demonstration created three problems that only a sequential read shows.

**It gave away the punchline.** The new section said "the sprat haul below
shows it plainly: one total of 1606.3 fish, standing on all fourteen rows" —
and 220 lines later the sprat walkthrough reveals exactly that, with the same
phrase "fourteen times the catch". The walkthrough is the better teacher, so
the general section now only points forward, and the walkthrough's fourth
bullet ties back: *this is the untidiness named above, in one record — a
category-level value with nowhere of its own to live.* The abstraction states
it, the record proves it, and neither pre-empts the other.

**"The first of these" pointed at the wrong antecedent.** The sentence "the
tidy prescription for the first of these is one table per observational unit"
followed two bullets about compounding properties, so "these" read as those
bullets — and one-table-per-unit does not fix `LengthClass`'s units. It names
the problem explicitly now.

**Part II's roadmap was left unconnected.** It says the first three obstacles
"account for essentially all of it", which is true and, after this change,
explicable: they are the three faces of the one structural fact. A
category-level value with nowhere to live is obstacles 2 and 3; a column whose
meaning is set in another table is obstacle 1. One sentence, and the two parts
now share a spine instead of each having their own.

Checked the mapping before asserting it rather than after.

### The observational-unit vocabulary carried into Part II

Three additions, each chosen because the vocabulary *explains* something the
section previously asserted, rather than to spread a phrase around.

**Obstacle 1 — the identities are the bridge between the two units.**
`NumberAtLength` belongs to the length class; `SubsampledNumber`,
`SubsamplingFactor` and `TotalNumber` belong to the species category. ICES
could not give each its own table, so it specified the arithmetic relating
them instead. That reframes the format's redundancy as a *deliberate
compensation for the untidiness* rather than a happy accident, and explains
why every check in the article runs across that boundary rather than within
one side of it.

**Obstacle 2 — the two routes are the two units, asked the same question.**
One is the category reporting its own total; the other is the length classes
summed up to that level. In a tidy record they would be two tables that happen
to agree, and a disagreement would be conspicuous. In HL they are two columns
of one row, which is why the disagreement is easy to miss — and why `{obus}`
publishes them apart, under different names, rather than reconciling them.

**Obstacle 3 — why there is no arithmetic cross-check.** The section has
always asserted this; the units explain it. Numbers are recorded at both
levels, so the two can be set against each other. Weight is never recorded per
length class, because nobody weighs a 20-cm cod separately from a 21-cm one,
so the category weight has nothing beneath it to be tested against.

**That third one had to be corrected before it was committed.** The first
draft said "weight is recorded at one level only", which is false and, worse,
contradicted a subsection twenty lines further down: `SubsampleWeight` exists,
and *"a cross-check that exists but is not stated in words"* proposes
`SubsamplingFactor = SpeciesCategoryWeight / SubsampleWeight` as its analogue.
The precise claim is that weight is never recorded at the **length-class**
level — `SubsampleWeight` is a second value at the *same* level, not a finer
one — so the candidate bridge is within a unit rather than between two, and is
unstated by ICES besides. It now says that and links to the subsection instead
of walking into it.

Caught by reading the section the addition was about, which is the same check
that the last three of these entries have turned on.

### It is three tallies, not two — and the third is measurable

Challenged on the framing added yesterday, and the challenge was right. HL is
not one table doing two jobs but **three**:

| Tally | Columns | What it counts |
|---|---|---|
| by length | `LengthClass`, `NumberAtLength` | fish in each length class |
| of the sub-sample | `SubsampledNumber`, `SubsamplingFactor`, `SubsampleWeight` | what was examined, and how it scales |
| of the catch | `TotalNumber`, `SpeciesCategoryWeight` | what came aboard |

The two-way version had collapsed the sub-sample into the catch, on the
reasoning that both carry one value per species category. That is true under
`R` and `S` and **false under `P`**, and the archive says so plainly. Measured
2026-09-18: of the 1,464 `DataType` `P` main categories carrying more than one
sub-category, **1,463 have a `SubsamplingFactor` that varies between
sub-categories** while `TotalNumber` stays constant in 1,452 and
`SpeciesCategoryWeight` in 1,456. The factor belongs to the sub-category; the
total and the weight belong to the main category. Three grains, one row shape.

**That explains something the article had only asserted.** ICES's identity
`TotalNumber = SubsampledNumber × SubsamplingFactor` cannot hold under `P`,
because its three terms are not all at the same level — which is why pseudo
category sampling needs a section of its own and why D6 records that no
published document gives `P` a raising rule. The worked record shows it: 70
fish at factor 16.032 plus 1 at factor 1.000 gives 1123.24, and
`SubsampledNumber` x the larger factor gives 1138.

The three-way scheme also improved the section it was not written for.
Obstacle 3's claim is now exact rather than nearly right: **numbers appear in
all three tallies, so ICES could state two bridges between them; weight
appears in only two**, because nobody weighs a 20-centimetre cod separately
from a 21-centimetre one. That leaves weight one possible bridge instead of
two — and ICES states it nowhere, which is precisely what the
`SubsamplingFactor = SpeciesCategoryWeight / SubsampleWeight` hypothesis is
proposing. Yesterday's version of that passage called `SubsampleWeight` "a
second value at the same level", which the `P` evidence shows is wrong.

Part II's roadmap re-mapped to match: obstacle 1 is the bridges between the
tallies, obstacle 2 is two of them disagreeing, obstacle 3 is the tally weight
never reaches.

### Two fixes from the flow review: the spread, and the missing third table

**The conventions are now shown distributed, not just aggregated.** The
article named surveys 118 times but almost always as *exceptions* — "Can-Mar
puts length data on validity-5", "BITS differs". It never showed a convention
spread across the archive, so `DataType` C read as "33.2% of rows", an
abstract figure a reader working on one survey cannot place themselves in.

Measured 2026-09-18, and the result is the best single argument in the article
for why any of this needs saying at all: **20 of the 29 surveys submit under a
single `DataType` for their whole history** — 14 only ever `R`, 6 only ever
`C`. Within one survey `NumberAtLength` therefore has one stable meaning, and
nothing in the record announces that it means something else in the next
survey along. The column is unambiguous locally and ambiguous only
archive-wide, which is exactly the kind of defect that survives decades:
*every individual dataset is self-consistent.*

Two refinements came from being challenged on it rather than from the first
pass:

- **The pattern nests by country.** Of the 17 survey x country combinations in
  the two big mixed surveys, 8 use a single convention — BITS is `R`+`C`
  overall, but PL, SE, LV, RU and EE are `C` throughout, and `P` in NS-IBTS is
  GB-SCT's alone. So a national programme inside a mixed survey can still only
  ever have seen one. Kept to one sentence deliberately; it refines the point
  rather than replacing it.
- **`S` and `P` never define a survey.** All 969 `S` hauls sit inside surveys
  that otherwise submit `R`, and `P` appears only in three surveys that also
  use `R` and `C`. The two conventions that stand alone are precisely the two
  that disagree about what `NumberAtLength` counts, which is the whole point.

Also noted, without building on it: length units run the other way — 20 of 29
surveys use more than one `LengthCode`, so that variation is *inside* the
series rather than between them.

**The third tally now has an honest paragraph.** Naming HL as three tallies
and then shipping two tables left an obvious question unanswered, which is the
weakest place to leave a framing. `SubsamplingFactor`, `SubsampledNumber` and
`SubsampleWeight` appear in **neither** published table — checked, not assumed.
What survives is `n_measured`; the factor is applied and discarded. The
article now says that, says it is a real loss rather than a tidy-up
(`n_measured` is not recoverable where one row aggregates raw rows raised by
different factors, and `SubsampleWeight` takes the weight path's only
candidate cross-check with it), and says plainly that **whether the sub-sample
deserves a table of its own is open** and a serious proposal to ICES would have
to answer it rather than inherit this article's two.

One hypothesis killed on the way, which is why it is not in the text: I
expected EVHOE's single anomalous `C` year (2018, in an otherwise `R` series
1997-2025) to surface in the published tables as `NA` `n_haul`. It does not —
zero `NA` in 2018 — because obus converts C to per-haul using the duration, so
the series stays continuous. The guess was wrong and checking it cost one
query.

### A new check family: is a `DataType` label right?

Prompted by a challenge — could EVHOE's single `C` year (2018, in an otherwise
`R` series from 1997) be a mislabelling? Tested rather than guessed, and the
answer is no, but the *test* turned out to be the interesting part and is now
`PLAN-qc-checks.md` §3.13.

**Why the label is checkable at all.** `C` means `NumberAtLength` is already
standardised to one hour, `R` means it is a per-haul count. So at a boundary
where a series switches between them with tow duration unchanged, the raw
numbers must step by `60 / HaulDuration` — a prediction that comes from ICES's
own definition and needs no external reference.

**EVHOE 2018 corroborates its own label.** Everything else about the year
matches its neighbours: 155 hauls against 151-161, median tow 30 minutes
throughout, `SubsamplingFactor` of 1 in every year, so the label is the only
thing that changes. Median summed `NumberAtLength` per haul x species over
four common species: 2016 **49.00**, 2018 **73.50**, 2019 **32.50**. The 2018
raw figure is about twice its neighbours, exactly as `C` on a half-hour tow
requires, and obus's conversion returns it to **36.75**, back in range. Had
the label been wrong the raw value would have sat at neighbour level and the
conversion would have halved correct data.

**The population is small and known**: over 51 `(survey, country)` series
there are 25 convention changes between consecutive reported years, in 13
series. Sixteen are `R` <-> `C` and therefore scale-testable; the `R` <-> `P`
and `R` <-> `S` changes are not, since neither implies a scale factor.

Three checks, and the third matters as much as the first two:
`CNV_STEP_MISSING` (no step where one is required — the mislabel case),
`CNV_STEP_WRONG_SIZE` (deliberately a separate code, because a wrong-sized
step points at an unrecorded effort change rather than a wrong label), and
`CNV_DURATION_CONFOUND` (duration also changed, so the test is *void*, not
passed — emitted so a silent absence is not read as a clean bill).

Scoped honestly in the plan: the same four species give 26.50 in 2020 and
21.00 in 2021, so year-to-year variation is large and a boundary can only be
judged where the flanking years are stable. The check reports observed and
expected ratios and leaves the call to a reader.

This is the only family in the plan that tests **ICES's metadata against ICES's
data** rather than a record against a written rule, and it is cheap — 16
boundaries, one profile query. Plan now has thirteen families; `TODO.md`
updated from twelve.

### `SubsamplingFactor` below 1: obus publishes an impossible number

Followed up from a question about the observed minimum, 0.24, against ICES's
rule that the factor is 1 or greater. It is a real defect, it is small, and
obus carries it through.

**The factor is the weight ratio.** On **342 of 342** rows where both weights
are present, `SubsamplingFactor` equals `SpeciesCategoryWeight /
SubsampleWeight` within 0.01. So a factor below 1 says the category weighed
less than the sub-sample drawn from it, which cannot happen. Note the sample
is biased — it was selected *by* the ratio — so this does not settle whether
the identity generalises; the unbiased test in `PLAN-qc-checks.md` §8 is still
unrun. What it does establish is that the factor is weight-derived for these
providers, which is what makes the diagnosis below credible rather than
speculative.

**Extent.** 372 HL rows, 60 haul x species x category groups, 56 hauls, **all
`DataType` R**. SP-NORTH ES 50 groups (2000, then 2020-2022), BITS DK/DE, one
each EVHOE and SP-ARSA. Rare, concentrated, and recurring rather than one bad
year.

**Two populations, which is why the check reports in bands:**

| band | groups | counts also inverted |
|---|---:|---:|
| 0.99-1.00 | 5 | 0 |
| 0.90-0.99 | 28 | 12 |
| below 0.90 | 27 | 21 |

The top band is benign — the sub-sample *was* the whole catch and two
weighings differ by rounding. Below 0.90, four in five have
`TotalNumber < SubsampledNumber` as well, so the weight and the count agree
that something is reversed.

**The likely cause, with a worked case.** `SP-NORTH:2000:4:ES:29CS:BAK:066:66`,
`Valid_Aphia` 126484: a sub-sample of 104 g and 11 fish against a category of
25 g and 3 fish. The two ratios agree — 104/25 = 4.2, 11/3 = 3.7 — which is
what a **swap of `SubsampleWeight`/`SpeciesCategoryWeight` and their counts**
looks like, and what two independent errors would not. That promotes §8's
labelled hypothesis from a guess to a diagnosis with an instance.

**What it costs obus.** 512 `HL_length` rows, and on **372 of them
`n_haul < n_measured`** — the raised whole-haul count below the number of fish
actually measured. One row reads `n_haul` 0.24 against `n_measured` 1. This is
the first case found where obus publishes a value that is not merely uncertain
but physically impossible.

**And the flag that exists makes it worse, not better.** All 56 hauls carry
`CNT_ARITH` — but that code is `kind: intrinsic`, "sub-unit arithmetic
difference", i.e. rounding. The article and the QC plan both tell consumers to
filter on `kind` before treating a flag as a problem, which is right for the
99% and precisely wrong here: following that advice discards these records as
noise. An impossible input is not a rounding difference, which is the argument
for `WGT_SUB_EXCEEDS_CAT` having its own code rather than widening an existing
one.

Check added to `PLAN-qc-checks.md` §3.8 (the weight chain), stating the rule
and the bands, with the evidence here.

### Keeping `PLAN-qc-checks.md` a plan

Prompted by the question of whether it still is one. Measured: 1,188 lines, of
which **434 inside spec blocks and 605 prose outside them** — 1.4 prose lines
per spec line. Nothing is built, so it is still a proposal; but the two checks
added on 2026-09-18 were the heaviest in the file and neither was pseudocode.
They carried full investigations inside `note` blocks.

That is exactly what `TODO.md` did before it was split twice, and the rule
that file now carries applies here unchanged: **an entry that records what was
measured is `DEVLOG.md`.** Both investigations moved here; the checks keep
their rule, their severity bands and a pointer. The plan lost 45 lines and no
information.

The distinction worth holding to for the next one: the rule and its threshold
belong in the plan, one line on why anyone should believe it fires belongs in
the plan, and the measurement, the worked case and the diagnosis belong here.

### A pkgdown by-product had quietly broken `R CMD check`

`vignettes/_quarto.yaml` appeared during a `pkgdown::build_site()` run and was
never tracked. Traced to `pkgdown:::build_quarto_articles`, which writes it
deliberately and leaves it:

```r
project_path <- path(pkg$src_path, "vignettes", "_quarto.yaml")
if (!file_exists(project_path)) {
  yaml::write_yaml(list(project = list(render = list("*.qmd"))), project_path)
}
```

Its effect on the package was not cosmetic. Because `vignettes/articles` and
`vignettes/.quarto` are both build-ignored and there is no `VignetteBuilder`
field, this file was the **only** thing shipping in `vignettes/` — a directory
containing one non-vignette — which is exactly the shape that draws both
messages:

```
> checking files in 'vignettes' ... WARNING
  Files in the 'vignettes' directory but no files in 'inst/doc': '_quarto.yaml'
> checking package vignettes ... NOTE
  Package has 'vignettes' subdirectory but apparently no vignettes.
```

Check had been 0/0/0 before it existed, so this was latent: it would have
surfaced at the next release check with no obvious connection to a pkgdown run
weeks earlier.

**The first instinct — gitignore it — was wrong, and wrong in an instructive
way.** Git has no bearing on `R CMD build`. Two separate questions were being
conflated: *is this part of the source* (yes — pkgdown writes it and reads it
back, and committing it stops the article build depending on someone having
run `build_site()` once), and *does it belong in the tarball* (no). So it is
committed **and** added to `.Rbuildignore` as `^vignettes/_quarto\.yaml$`.
Check back to 0/0/0.

## 2026-10-04/05 — the table-first redesign

**Why.** datrasdoodle2 had become technical, and the book is the evidence for
what obus should export. The repeated work across the book, datrasdoodle v1,
tidydatras, imbus and the OSPAR FC-1 repository is the same handful of
summaries of a haul table (hauls per year and survey, share of hauls with a
species, mean CPUE per haul, numbers at length), each preceded by a hand-written
zero-fill. The user chose, in three questions: tables first and `autoplot()`
draws them; grouping as bare columns after the species, like `dplyr::count()`;
maps as tables of cells.

**Evidence behind the shape.**
- `ggplot(lazy_tbl)` builds without error and silently collects every row
  (ggplot2 4.0.3, checked); a custom Stat runs after that, so nothing can
  aggregate in DuckDB through ggplot2. Hence no custom stat or geom (the retired
  `geom_envelope()`/`geom_predict()` became bloat) and a `fortify.tbl_lazy` that
  aborts.
- `ramb::rb_grade()` misbins positions exactly on a cell edge (`%/%` floating
  point, about 1% of positions at 0.1 degrees); `ramb::rb_midpoint()` rounds the
  quotient first and is what `dr_add_cell()` follows.
- Intervals are computed in R from counts and sums (Wilson for occurrence, a
  normal approximation floored at 0 for CPUE), so the lazy and in-memory paths
  give identical results and no resampling is needed.

**Speed.** `dr_con()` opened the remote file three times per verb call, about
4.5 s; a handle cache brought a repeat verb call to 1.5-2 s, with about 9 s for
the first call in a session (HH 0.4 s; occurrence, CPUE and the map 1.5-2 s;
length 2.0 s, all measured 2026-10-04).

**Bugs caught on the way.** `.dr_length()` collided on `Year` when joining
`HL_length` to the haul keys (it now selects only `.id`, `latin`, `length_cm`,
`n_hour` first). Numbers at length combed in 2020, when finer length classes
appear; classes are merged to whole centimetres. And `dr_add_catch()` keeps an
unknown catch rate as `NA`, where the book's hand-built zero-fill had counted
such a haul as absent: two quoted figures in `catch-and-length` moved (wolffish
rank correlation +0.12 to +0.10, squid share 41.6% to 41.7%).

**Later the same days.** The point-in-rectangle map (after osmx's
`sm_plot_glyph()`), first as bars, then lines, then points at the user's
suggestion, with `autoplot(top = )` taking a function of the plotted values
(default the 95th percentile). The hauls-in-tile fade was removed at the user's
request: it added a legend and no information.

**A counting slip, recorded so it is not repeated.** The plan said seventeen
exports; two it meant to demote (`dr_add_length_tl()`, `dr_hl_collapse()`)
stayed exported, so there are nineteen current functions. The pushed commit
message says seventeen. The user's response — counts go stale, keep AGENTS.md
on the bigger issues — is why AGENTS.md now carries no count of exports.

R CMD check 0/0/0; 567 test expectations, all passing (2026-10-05).

## 2026-10-05 — two routes to a haul total, measured archive-wide

Prompted by converting datrasdoodle2's `before-the-model` to the verbs. Its
hand-built BITS Q1 plaice rate equals `HL_length`'s `n_hour` to 7e-12 on all
10,924 valid hauls, while `dr_add_catch()`'s `n_totalnumber_hour` (the totals
route, `HL_summary`) differs on 7.7% of them, by up to 7,088 fish an hour. So
that chapter was not converted.

**BITS Q1 plaice.** Of 6,153 hauls with a plaice record, 843 (13.7%) differ:
R hauls 17.6%, C hauls 6.7%; 4.0% in 1991-99, 8.1% in 2000-14, 21.5% in
2015-26. The covariate is `SubsamplingFactor`: 0.7% of hauls with a factor of 1
differ, 69-85% of those above 1. By cause: rounding under 1%, 730 hauls (0.01%
of fish per hour); total only with no length rows, 50 (49 of them
`SpeciesValidity` 4); 1-10%, 27; over 10%, 25 (several DataType C); and 11
hauls whose submission carries the whole length distribution twice, so the
length route doubles (14,176 against 7,088 fish an hour on
`BITS:2021:1:DK:26HF:TVS:77:35`, with `TotalNumber` 3,307.83 correct). Those 11
carry 0.69% of all plaice per hour; overall the length route is 0.68% higher.

**Archive-wide**, 2,295,064 haul-species pairs: 74.3% exactly equal; 15.9% total
only (no length rows), carrying 15.8% of all individuals per hour; within 1%
7.0%; over 10% 1.3% (0.39% of individuals per hour); 1-10% 0.9%; the length
route about 2x on 366 pairs (0.018%), concentrated in BITS 2017-2021, PT-IBTS
2022 and NSSS 2012-2018. Overall the length route sums to 0.838 of the totals
route.

Split by `class` (fish = Teleostei, Elasmobranchii, Holocephali, Actinopteri,
Petromyzonti, Myxini, Cladistia; the rest is mostly invertebrates plus anything
without a class): fish pairs are 87.2% equal, 8.2% within 1%, 2.6% differ
more (0.57% of fish per hour), 1.4% total only (0.70%), 0.02% doubled; the
length route sums to 0.988 of the totals route. For the rest, 68.1% of pairs
are total only, 40.4% of that group's individuals per hour, and the length
route sums to 0.596. The top total-only taxa are *Ophiura ophiura*, *Asterias
rubens*, *Polybius holsatus*, *Ophiothrix fragilis*, *Astropecten irregularis*;
by survey DYFS, BTS and SNS. Among fish, total-only pairs sit mainly in BITS
and NS-IBTS.

**Most of this was already written down**: the 16% of `HL_summary` rows with no
length data in `AGENTS.md`, and the disagreement rates, the rounding and the
counted-not-measured direction in datrasdoodle2's "The two routes disagree, and
that is on purpose". The user asked why it was being rediscovered. The new
parts are the weight in individuals per hour, the fish/invertebrate split, and
duplicated submissions as the largest per-haul cause. The qualitative claims
went into `AGENTS.md` ("Two routes to a haul total"); the figures stay here.

## 2026-10-05 — the live DATRAS field list against opus

`https://datras.ices.dk/WebServices/DATRASWebService.asmx/getDatrasFieldList`
is ICES's own field list: one block per record type and field with
`RecordHeader`, `FieldName`, `FieldNameOld`, `DataFormat`, `Description`. 349
entries (CA 33, FA 21, HH 71, HL 27, LT 22). Its XML namespace is
`ices.dk.local/DATRAS`, which an XPath query has to name exactly. `DataFormat`
is space-padded. `Year` is `char` in HH, HL and CA; opus types it
`number(ordinal)`, consistent with its analysis-level types. Fields in ICES's
list that opus's HH/CA dictionary lacks: `SurveyIndexArea`, `EDMO`,
`ReasonHaulDisruption`, `LiverWeight`. (`IndividualAge` also looked missing in
this comparison, but opus records it, as ICES's name for CA `Age`; the archive
keeps `Age`.) In opus and not in
ICES's list: `DateofCalculation`, `Valid_Aphia` (both added by DATRAS
processing). `Distance` is `float` in ICES's list and INT32 in the archive; opus's
registry entry on field-list type divergence covers only `Year` and the species
code. In ICES's `FA` record three descriptions are shifted by one row:
`StationName` carries `HaulNumber`'s text, `HaulNumber` carries `Year`'s, and
`Year` carries `SpeciesCodeType`'s (checked on the live list). Handed to opus in
its `TODO.md` and known-issues registry.

## 2026-10-05 — the working documents rewritten to current state

At the user's direction, `AGENTS.md`, `TODO.md` and Claude's memory now hold
current state and rules only. How things were found goes here, and earlier
versions of `AGENTS.md` are in git (the last one before the rewrite is in commit
`ae1b5ec`). Counts that go stale on an archive refresh were taken out; the
archive itself was rebuilt by opus on 2026-10-04, so every count tied to the
earlier build was already stale.

What the rewrite changed, beyond removing narrative:
- **Principle 9** (two audiences; a quirk matters where it moves a product,
  manufactures a finding, or is invoked to dismiss one that survives it) and a
  widened **Principle 7** (ICES's documents in `imbus/DATRAS/external` and opus's
  YAMLs are the evidence; read what is recorded before measuring; where ICES
  contradicts itself, say so).
- **Two statements were wrong and are replaced.** The file said `HL_summary`
  carries no length-derived total and that its `n_haul` comes from
  `TotalNumber`. The code (`dr_standardize.R`, the `hl_raised` block) builds
  `n_haul` from the raised length frequencies; `n_totalnumber` is `TotalNumber`.
- **ICES contradicts itself on `TotalNumber`**: the field description says
  `SUM(HLNoAtLngt)`; the DATRAS FAQ, the D2.2 guideline and the IBTSWG 2023
  report say `NoMeas x SubFactor`, and the IBTSWG calls the specification
  ambiguous. Now written as a conflict, with sources.
- **`SpeciesValidity` and summing.** Of 1,219 haul-species pairs with more than
  one validity record in `HL_summary`, 1,206 carry the identical total on each
  (mostly codes 1+5 and 4+7; BTS 568 pairs, Can-Mar 535). `dr_add_catch()` sums
  them, double-counting 0.017% of all individuals per hour. Recorded in `TODO.md`
  to fix as its own change. The file's two earlier statements — "summing
  double-counts" and "the remedy is to sum across `SpeciesValidity`" —
  contradicted each other; the second holds for filtering versus keeping
  records, not for adding a repeated total.
- **`HaulValidity`**: "only I means invalid" was too simple. Per ICES, C
  (calibration) is not used in products, A is excluded from indices, and BITS
  products use V and N.
- The stale `inst/DATRAS-data-dict.yaml` references were removed (opus renamed it
  `DATRAS-imbus.yaml` and added `DATRAS-ices.yaml`).

## 2026-10-06 — `dr_add_catch()` no longer double-counts a repeated total

A review of `TODO.md`'s "Next" found two items already answered by what was on
record, and the fix for the first item had to be wider than the item said.

**`HL_length` does not repeat rows across `SpeciesValidity`.** The 2026-09-17
entry had it: collapsing `SpeciesValidity` merges 15 groups. Looked at today,
all 15 are 1+10 pairs over 10 haul-species (BTS, DYFS, NS-IBTS, 2021-2023)
whose two rows carry *different* counts at the same length class (e.g. 14 and
9.7 fish), separate samples rather than copies. So summing `HL_length`'s counts
across validity codes is safe, and `dr_hl_collapse()` needs no guard.

**What `HL_summary` repeats, column by column**, over the 1,219 haul-species
pairs with more than one validity record (1,216 with two, 3 with three):

| column | all equal | differ | one value | all `NA` |
|---|---|---|---|---|
| `n_totalnumber` | 1,206 | 13 | | |
| `n_totalnumber_hour` | 1,205 | 14 | | |
| `w_haul`, `w_hour` | 1,080 | 0 | | 139 |
| `n_haul` | 9 | 544 | 322 | 344 |

So the weights are repeated exactly like the count totals, which `TODO.md` did
not say. `n_haul` is the other way round: where it is on several records, the
length rows are split between them, and the sum of `n_haul` over the records
matches the repeated total (median ratio 1). Of the 9 pairs with an identical
`n_haul`, 7 are different length classes that happen to add up to the same
count (Can-Mar total 9, `n_haul` 4 + 4 at different lengths); 2 Can-Mar pairs
show the same two classes under both codes.

**Three of the 13 "differing" totals are one total in float noise**:
`212.40000000000001` against `212.39999999999998`, `36.2` likewise, and one
`n_totalnumber_hour`. `HL_summary` adds category totals in no fixed order. That
leaves 10 pairs with genuinely different totals: 6 BTS pairs with validity 1
alongside 4 or 7 (e.g. 24 and 21) where the weight is still repeated, and 4
NL-BSAS 2023 pairs with validity 1 and 6 whose second total is the first halved
and rounded up (14/7, 30/15, 5/3, 7/4). Unexplained; summed, as before.

**The rule, in `.dr_catch()`:** `n_haul` is summed; the submitted columns
(`n_totalnumber`, `n_totalnumber_hour`, `w_haul`, `w_hour`) are taken once when
their non-missing values agree to within a relative 1e-9, and summed otherwise.
"Agree" is `sd()` against the mean rather than `max() - min()`, because `max()`
warns in R over an all-`NA` group; it translates to DuckDB's `STDDEV` and gives
identical results on both backends. A test with the three shapes runs on both.

**Effect, measured on the live archive:** 1,209 haul-species pairs were doubled
(or tripled), and change; 6 more change in weight only; the 10 genuinely
different ones keep their sum. Archive-wide the old sum overstated individuals
per hour by 0.017% and weight per hour by 0.018%. By survey, numbers per hour
fall 2.7% in NL-BSAS and about 0.1% in BTS and Can-Mar; weight per hour falls
2.0% in DYFS, 0.4% in Can-Mar and 0.2% in BTS. Small in aggregate; the doubling
is per haul, which is where a map cell or a single year could carry it. Worked
case: Can-Mar 1979 witch flounder (`Can-Mar:1979:4:CA:18LH:W2A:5:73`) now has
`n_totalnumber` 9, not 18, with `n_haul` 10.

**The same wrong advice was in three help pages.** `dr_con()`,
`dr_hl_summary()` and `dr_hl_collapse()`'s refusal message said to sum
`HL_summary` across `SpeciesValidity`; each now says the rule is per column.

**`CNT_LEN_DUP` already covers a length distribution submitted twice.** It fires
on the documented BITS plaice haul (`BITS:2021:1:DK:26HF:TVS:77:35`, checked
live). Its duplicate key includes `SpeciesCategory`, so a resubmission under a
second category code would not be caught; `TODO.md` now asks for that check.

**The book, re-checked the same day.** Occurrence cannot move (`present` is
unchanged), and exactly one changed pair touches a species and survey the book
uses: NS-IBTS 2023 Q1 haddock in `catch-and-length`, whose CPUE goes from 2115
to 2114 fish per hour. That chapter was re-rendered with its cache cleared and
every quoted number stands (datrasdoodle2 `DEVLOG.md`, 2026-10-06).

## 2026-10-06 — the articles: catch-tables corrected, the issues given their own

A review of the catch-tables article, knitted against the archive, found it
quoting about fifteen figures that no longer matched the chunk printed beside
them (the archive was rebuilt on 2026-10-04), describing `.id` as it was before
2026-09-03, counting `-9` and `NA` as codes ("five DataType conventions, five
LengthCode values, fourteen categories": four, four, thirteen), and saying
ROCKALL sexes everything (98.5% of its sex codes are `U`). The policy that
"analytical figures are stated once, as dated evidence" had produced undated
numbers; the article knits in a few minutes, so every number is now computed on
render, including the eight-survey CPUEL comparison that had been frozen as too
slow (it runs in seconds and reproduced the 2026-09-02 table exactly). The
`{DATRAS}` harnesses were re-run: adapter 13/13, interop 25/25. `c85a92c`.

The user then asked for the data's issues to leave datrasdoodle2 (which is for
the downstream analyst) for a separate obus article usable in dialogue with
data providers and ICES. Part III of catch-tables already was that, so it
moved: `data-issues.qmd` (`4b11ba8`, `b6d7e4a`) groups the entries by who can
act — A, specification questions for ICES; B, records an institute could
correct; C, ICES's derived products; D, what is not an error — with a "find
your own records" recipe and per-country rates shown beside the share of the
commonest issue, so that one consistent practice (Canada's `CNT_SF_RESET`,
Lithuania's `CNT_C_SUBFACTOR_CONFLICT`) does not read as scattered error.
Issues about what ICES publishes about the data stay in opus's `issues.qmd`.

Measured while writing it:
- Where one factor of 2 or more separates the two readings of `TotalNumber`,
  the archive follows the raised one in 93% of groups and the field
  description's `SUM(HLNoAtLngt)` in none.
- A total shared across a species' categories is *commoner* in survey years
  from 2024 (18% of multi-category groups, against 3.7% before 2015), though
  the March 2024 definition made the total per category. Survey year is not
  submission date, but 2024 data cannot predate the change.
- Unexplained weight repeats under `DataType` R grew from 209 records to 330
  since the article's figures were set; cause not checked.

**Later the same day: CPUEL, from the book into C1.** The book's CPUEL appendix
retired into `data-issues` C1 (the SWC-IBTS investigation, the dated
web-service check of CPUEL's sex column) and A7 (the ratio validation). The
catch-tables sentence "CPUEL gear-standardises cod and nothing else ... both
documented" had no source; measured, BITS species other than cod agree on the
count 98.1% and cod 39.9%, and cod agrees on TVL and on none of the 11 other
gears in ICES's conversion table (`BITS_ConversionFactor_to_TVL.csv`, cod
only), while the four gears it does not list agree. The sentence's second half
("does not always preserve the submitted length grid") showed no signal: 99.9%
of BITS cod rows match a length class. It was dropped.

---

## 2026-12-14 — the tables rebuilt from a full download, published as `tables-v2026.12`

heima.hafro.is stopped serving (its TLS certificate no longer matches the
host), so the data moved to GitHub releases of `einarhjorleifsson/mimisbrunnur`:
`raw-v2026.12` (opus's archive from a full XML download on 2026-12-14) and
`tables-v2026.12` (this build). `DR_WEB` and opus's `OP_WEB` point at the pair;
the build scripts print upload commands instead of `scp` lines
(`dr_publish_hint()`). October's inputs and outputs are kept, gitignored, in
`data-raw/raw-2026-10-04/` and `data-raw/to_https-2026-10-04/`.

- **Read from the release.** `dr_cache_raw()` downloaded HH, HL and CA from
  `raw-v2026.12`; HL came back byte-identical to opus's local build.
- **Every table has October's columns and types.** Rows: HH 150,480 ->
  151,426; HL 14,458,213 -> 14,549,399; CA 5,978,396 -> 6,022,638;
  `HL_length` 14,035,984 -> 14,116,632; `HL_summary` 2,296,286 -> 2,321,101;
  `hl_flag` 1,424,062 -> 1,440,363; `species` and `length_weight` 2,022 ->
  2,033; `hl_flag_code` 19 and `length_type_conversion` 2, unchanged.
- **Per survey, 22 of 29 unchanged, six grew (new 2025-2026 data; IE-IAMS,
  PT-IBTS and SCOROC by 5-10% of hauls), one shrank.** IE-IGFS lost 11 hauls:
  2024 Q4 was resubmitted on 2026-11-02 without 9 invalid (`HaulValidity` I)
  hauls, two invalid 2023 Q4 hauls went, and one 2021 Q4 haul changed `.id`.
- **Build checks.** `.id` unique in HH, no HL row without a haul, CA rows with
  no haul 305,976 (5.08%). `n_totalnumber` against summed `n_haul`: 89.03% of
  1,931,716 groups exact, 3.82% apart by a fish or more, 1.24% by six or more.
  The grain and schema assertions of `test-published-schema.R`, run against the
  local files before upload, held; after upload the whole suite passed against
  the release (591 tests, none skipped), with the working-tree opus installed
  in a temporary library because the installed one still points at heima.

**CPUEL's calculation batches, re-measured on today's fetch.** The July
reading, "a second, coarser, sex-blind batch", does not describe what ICES
serves now, and its rule (keep the fullest batch) loses data:
- In EVHOE (2,801 hauls) and IE-IGFS (2,118 hauls) the second batch, dated
  2018-12-05, holds hake (127023) and nothing else, and the haul's full batch
  never holds hake. The two are complementary; keeping the fullest drops hake
  from every one of those hauls.
- In BITS, 137 hauls carry two or three batches (54 and 83), and the batches
  overlap and disagree: of the length cells (sex ignored) present in both the
  fullest batch and the next, 1,480 of 2,679 carry the same value. Where one
  species of a haul has two batches (273 haul-species, all in 1994, 1997, 1998
  and 2005, dated 2025-04-01 and 2025-04-29), `HL_length`'s `n_hour` agrees with
  29 of 1,177 cells of the later batch and 577 of 2,374 of the earlier.
- NS-IBTS 2027 Q1 in CPUEL is the 57 Dutch (64T2) NS-IBTS 2024 Q1 hauls again,
  resubmitted with Year 2027 (calculated 2026-12-02; the 2024 copy 2026-06-25).
  The exchange service serves the same 57 hauls as HH 2027 Q1: same haul
  numbers, shoot positions, months and days, depth changed on 3 and
  temperatures on about 20. opus's download stops at 2026, so HH has no 2027,
  and the 2027 CPUEL rows get no `.id`.
- CPUEL's `LngtClas` is in mm (cod 10-1400, every value a multiple of 10).

**CPUEL and FL, fetched and published.** `DATASET_ices_products.R` fetched
both products for all 983 survey-quarters in ICES's catalogue (one CPUEL cell,
NS-IBTS 2017 Q1, stalled in `wget` for ten minutes and came through on the
rerun; the script now sets `--timeout=120 --tries=2`). Every survey-year that
had data in July has data now, and none that was empty in July has data now,
for both products. Written as served plus `.id`: CPUEL 13,545,816 rows, 8
surveys, `.id` on 92.0%; FL 61,658 rows, 24 surveys, `.id` on 98.2%. Against the
July files no survey lost rows; CPUEL grew 0-3.5% (July's copy had dropped
batches), FL by up to 83% (DYFS and SNS now reach back to 1985; July's started
in 2000).
- FL repeats a haul key in 6 surveys: in five through more than one calculation
  batch (NS-IBTS 454 keys), in DYFS (209) within one batch, where the key lacks
  `StationName`.
- FL's `DateofCalculation` is YYYYDDMM in ICES's own XML (`20263103`, `20212210`
  for July's 2021-10-22); CPUEL's `Cal_DateID` is YYYYMMDD. July's script had
  parsed FL's into dates; the book's calculation-vintage figure
  (`appendix-spread-methods.qmd`) read those.

## 2026-12-15 — the CPUEL and FL readers switched to `tables-v2026.12`, every batch kept

The two articles, `CHECK_cpuel_multiplier.R` and the book's two chapters now
read CPUEL and FL from the release, under ICES's names. Every calculation batch
is kept: each comparison keys on `Cal_DateID`, so a batch's record is compared
on its own and never added to another's. `CHECK_cpuel_multiplier.R`: 19 checks
passed, 0 differences.

**Batches overlap only on BITS.** Of the non-zero CPUEL cells (keyed on the six
short-key fields, `AphiaID` and `LngtClas`), 2,654 of BITS's 1,365,909 sit in
two batches, 1,348 of them with the same value; in the other seven surveys no
non-zero cell is in two batches. Hauls with more than one batch: IE-IGFS 2,118
of 2,600, EVHOE 2,801 of 3,853, SWC-IBTS 2,327 of 2,327, SCOROC 249 of 333,
ROCKALL 153 of 364, BITS 137 of 17,348; none in NS-IBTS or SCOWCGFS.

**SWC-IBTS's disagreement is one batch.** The batch of 2018-12-05 is hake
(127023) alone in five surveys. Agreement of its counts with `HL_length`:
IE-IGFS 9,246 of 9,246; SWC-IBTS 39 of 10,870; EVHOE 34 of 9,369; SCOROC 1 of
170; ROCKALL 0 of 30. Its per-haul hake totals equal `HL_length`'s (SWC-IBTS:
ratio 1 on every haul). Every other batch outside BITS agrees on 94.4% or more
(SWC-IBTS 20181122: 347,416 of 347,817). By survey, counts now agree: NS-IBTS
97.5%, BITS 83.6%, EVHOE 96.1%, IE-IGFS 99.7%, SWC-IBTS 96.9%, SCOWCGFS 96.6%,
SCOROC 99.0%, ROCKALL 99.7%. The articles no longer call SWC-IBTS
unexplained; C1 shows the batch table.

**CPUEL's `IndividualSex` is not empty everywhere.** EVHOE 2005-2016 Q4 carries
it on 251,061 of 802,445 EVHOE rows (M 55,270, F 57,582, U 138,209), in the
batches of 2016-04-27 and 2018-05-07. EVHOE 2018 Q4 has none: 45,171 rows,
batch 2019-03-05, the same count as the September web-service check. The
articles compute the surveys and years on render.

**FL repeats 739 hauls by `.id`**, each under two dates, the later always
2026-03-31 (BTS-GSA17 102, NS-IBTS 454, SCOROC 43, SP-NORTH 60, SP-PORC 80).
The two rows carry the same spreads; 2 of 739 differ in swept area, 4 in
`Cal_Distance`, 105 in a flag. DYFS's 1,121 rows have no `.id`.

## 2026-12-15 -- data-issues moves to the book; the site goes on GitHub Pages

**data-issues is no longer an obus article.** It is a register about DATRAS,
written for the providers, survey groups and Data Centre, not documentation of
the package, so it moved to datrasdoodle2 as an appendix (`data-issues.qmd`),
from main's committed version. The catch-tables article's links to it were
removed rather than repointed, since the book has no public address and none
of them carried the article's argument; two places name the register in plain
text. The data-issues drafts on the `check-functions` branch are ported to the
book's appendix when that branch is merged.

**catch-tables gains a CPUE example**: the NS-IBTS quarter 1 GOV hauls from
1984, `dr_add_catch()` for cod, haddock, whiting and herring, and
`stat_summary(fun.data = mean_cl_boot)` by year. About 20 s against the live
tables.

**The pkgdown site** is built by a GitHub Action on every push to `main` and
served from `gh-pages` at https://einarhjorleifsson.github.io/obus/.

## 2026-12-15 — check functions, phase 1: positions and weights

`PLAN-check-functions.md` phase 1, on the branch `check-functions`:
`dr_check_positions()`, `dr_check_weights()`, `dr_summarise_checks()` and its
`autoplot()`, with the codes in `inst/check_code.csv`. B6 and B7 of the
data-issues article call them.

**B6 reproduced.** 1,460,614 haul-species tested by the old route
(`dr_compare_length_weight(flag = TRUE)` joined to HH) and the new; the
quartiles and 95th percentile are identical, as are all 1,717
survey-country-quarter-years with at least five records (records equal; median
ratios within 6.7e-16), the 278 above threefold, and the 45-row run table. The
comparison now stays in DuckDB until it is summarised: 4 s against 58 s.
`dr_compare_length_weight()` shares the comparison (`.dr_lw_compare()`) and
returns what it did.

**B7 reproduced, one denominator changed on purpose.** Totals identical:
151,426 hauls, 31,038 with no end position, 2,780 copied. `POS_END_COPIED`
does not test a haul that has an end position but no shoot position, which the
old query counted as not copied: 23 hauls (IE 1, GB-SCT 17 — SWC-IBTS 16,
SCOWCGFS 1 — PT 5). No rounded percentage in the article moves. SUHH has no end
position on any of its 329 hauls; the old sum returned `NA` there (SQL's `NULL`
over an all-`NA` group), the summary returns 0 tested and a share of `NA`. The
table's rows tied at 0% now come out sorted by country rather than in
DuckDB's order.

**The two checks the plan takes from `{DATRASextra}`, measured before adding
them:** wing spread larger than door spread on 1 of 41,918 hauls that report
both (NS-IBTS, NO); hauls with no length records in a whole survey, country,
year and quarter in 2 of 2,129 such cells (DYFS NL, NS-IDPS NO; 52 hauls), and
in 1 survey-year-quarter (NS-IDPS 2012 Q1, one haul).

## 2026-12-16 — length_weight: two build fixes, replaced in place

`dr_compare_length_weight(flag = TRUE)` over the whole archive had 121
species rows with a median predicted/reported weight ratio above 10 or below
0.1: 85 SeaLifeBase, 18 `fishbase_bayes`, 17 `default_constant`, 1 `ca_fit`.
Two causes were obus's and are fixed; the rest are in the DATRAS data, for the
book's data-issues register, and are not corrected.

**Fixed in the build (215c1f1). Coefficients only; no DATRAS value touched.**
- **Shrimp measured in total length got a carapace-length relation.** The
  build gave every Malacostraca the carapace-length dimension (`CLASS_DIM`),
  so *Crangon crangon* took SeaLifeBase's CL record (a = 0.940, b = 3.07). It
  is right for carapace length, but DYFS records total length (`LengthType`
  "1" on 98.8% of its rows, every typed row TL), and the reported 1.13 g per
  shrimp fits SeaLifeBase's TL record. Ratio 158, now 1.21; hauls within ±25%
  0%, now 67%. `TL_TAXA` (*Crangon*, *Palaemon*, the Palaemonidae code,
  *Pandalus montagui*) is matched on name or genus, not family, because the
  Iberian surveys measure *Pontophilus* and *Philocheras* on carapace length.
  `LengthType` is not taken from the data in general: SP-NORTH labels
  cephalopod mantle lengths "1", and they come out at about 1 on the
  mantle-length relation.
- **The finfish constant stood in for elongate groups FishBase knows.** 173 of
  the 175 length-bearing `default_constant` codes are above species rank. The
  pipefish codes came out about twenty times too heavy (Syngnathidae 19.5,
  *Syngnathus* 18.6), while their own species' FishBase estimates came out at
  0.86–1.05. New tiers `fishbase_genus` and `fishbase_family` pool
  `estimate()` over every FishBase species of the genus, else family
  (`.dr_lw_from_group_estimate()`). Syngnathidae now 1.21, *Syngnathus* 1.04,
  Synaphobranchidae 13.8 → 1.76. The constant remains for 11 codes.
  - Outside the B6 weight years, the moved rows went from a median of 1.29 to
    0.94, and from 29% to 43% of hauls within ±25%.
  - 14 rows are still off in the new tiers: 11 are B6 years (0.6–1.3 outside
    them), the other 3 have at most 3 hauls.
- The build now reports SeaLifeBase taxa whose recorded `LengthType`
  disagrees with the assumed dimension (26 today, e.g. *Necora puber* CW).
  Reported only.

The rebuild against `raw-v2026.12` and the published `species` changed exactly
172 rows (164 tier moves, 8 total-length overrides). Nothing else moved, so
FishBase and SeaLifeBase had not drifted since the 2026-12-14 build.

**What the other 116 rows were, not fixed here:**
- **Lengths in mm coded as cm (79 rows, most of the SeaLifeBase outliers).**
  The same species on the same coefficient comes out at about 1 in PT-IBTS and
  elsewhere, and at 100–30,000 in the Spanish surveys (*Parapenaeus* 1.03 /
  32,562; *Polybius henslowii* 0.93 / 896). The ratio scales as 10^b: a length
  error, not a weight error.
  - SP-NORTH and SP-PORC code *Nephrops* "." (mm) throughout. From 2008 they
    code their other decapods "1" (cm) with mm values, and SP-NORTH does the
    same with sepiolids from 2009.
  - SP-ARSA reports *Parapenaeus* carapace length in 0.1 mm: under "1" in
    1996–2017 (a hundredfold), under "." from 2018 (tenfold), with the values
    unchanged.
  - The same at EVHOE (*Palinurus mauritanicus*) and Can-Mar (Munididae,
    *Pandalus montagui*).
  - `Galatea` (492282, a bivalve genus) in SP-NORTH carries carapace lengths:
    the squat lobster *Galathea* under its homonym's code.
- **B6 weights (16 rows)**: NS-IBTS ≤2003, BITS ≤2002 and SWC-IBTS Q4
  1996–98; *Sebastes norvegicus* 104 there and about 1.1 elsewhere.
- **Macrourid pre-anal length on a total-length relation (10 rows).** The
  surveys that measure pre-anal length (IE-IAMS, IE-IGFS, DWS, PT-IBTS,
  SCOROC, SCOWCGFS) come out at 0.006–0.023, EVHOE and Can-Mar (total
  length) at 0.8–0.9, and the Spanish surveys (pre-anal in mm under "1") at
  5–14. The `length_type_conversion` TODO therefore needs keying on taxon ×
  survey, not taxon alone.
- 13 rows of residue (49 hauls in all), mostly a single haul each.

**The release rule for development (db113f6).** With three users, all on the
development team, and more build fixes expected, a new pair per fix would be
bookkeeping. Until the first stable release a tables file may be replaced in
place, recorded in the release notes and here; the raw release is never
replaced (`AGENTS.md`, "Scope and the releases"). `dr_publish_hint()` prints
`--clobber`.

**Replaced in `tables-v2026.12`, 2026-12-16 11:23 UTC.** The asset's sha256
is `ac16e45a…5554`, matching the local build. The replaced file is kept,
gitignored, at `data-raw/to_https/replaced-2026-12-16/`. A dated line went
into the release notes.

Two things to know for the next replacement:
- **Check the asset's digest, not a download.** For about three minutes
  after the upload, the release's download URL still served the old file,
  while the asset's sha256 in the API was already the new one's.
- **Edit release notes from R under a UTF-8 locale**
  (`LC_ALL=en_US.UTF-8`). Under the default locale, `gh::gh()` sent × and …
  back as literal `<c3><97>` escapes; the notes were restored the same
  minute.

## 2026-12-16 — the catch-weight unit error is not BITS's alone: NS-IBTS and SWC-IBTS

The unit error of 2026-09-08 ("A realised unit error in BITS catch weights,
1991-2002") runs through the North Sea IBTS and the Scottish west coast IBTS
too. Found while writing the plotting article, where NS-IBTS Q1 haddock biomass
rose about fiftyfold from the early 1990s. Written up as B6 in the book's
data-issues appendix (datrasdoodle2 c816bf2 and 3b5dc7b), every number computed
on render. Measured on `tables-v2026.12` after the `length_weight` replacement
above.

**Method.** `dr_compare_length_weight(flag = TRUE)` over every BITS, NS-IBTS and
SWC-IBTS haul: 576,411 haul-species records. Over BITS and NS-IBTS its `ratio`
equals `WGT_VS_LENGTH`'s `observed` from `dr_check_weights()` on
`check-functions` to 1e-11. The median ratio per survey × quarter × country ×
year (at least five records), rounded to a power of ten:
- 1,074 cells: 798 at 1, 260 at 100, 15 at 10, 1 at 1000.
- Only 6 are more than a factor of 1.5 off a power of ten: NS-IBTS DK Q1
  1975-77 (about 50), BITS DK Q1 1994 (156), BITS EE Q4 2005 (2.1) and 2006
  (23).
- In a hundredfold cell, 98% of the records are more than thirtyfold apart, so
  whole submissions are affected, not a scatter of records.
- No hundredfold year is later than 2004, and none in NS-IBTS later than 2003.

**NS-IBTS hundredfold runs**, with the first year in grams after each:

| quarter | country | years | next in grams |
|---|---|---|---|
| 1 | DE | 1967-68, 1970-82, 1990-2003 | 2004 |
| 1 | DK | 1971-79, 1982-99 | 2000 |
| 1 | FR | 1978 | 1979 |
| 1 | GB | 1972-73, 1977-90, 2001-03 | — |
| 1 | GB-SCT | 1974, 1985-87, 1991-92 | 1993 |
| 1 | NO | 1971-72, 1974-78, 1980-82, 1989-96, 1998-2003 | 2004 |
| 1 | SE | 1972-90, 1993-2001 | 2002 |
| 2 | DE, GB, NO, SE | within 1991-97 | — |
| 3 | DE | 1992, 1996-2003 | 2004 |
| 3 | DK | 1998-99 | 2000 |
| 3 | FR | 1992-94, 1996 | — |
| 3 | GB | 1991-2003 | 2004 |
| 3 | GB-SCT | 1993, 1995-96 | 1997 |
| 3 | NO | 1999-2002 | 2003 |
| 3 | SE | 1991-98 | 1999 |
| 4 | DK, FR, GB, NO | within 1991-96 | — |

- The Q3 runs are, country by country and year for year, those IBTSWG 2022
  Annex 8 listed from a February 2022 download (7 of 7 countries). None of the
  conversion factors the working group asked for in 2022 has reached the
  archive.
- Tenfold: Norway Q1 2010-11 and 2014-15, Q2 2011-12, Q3 2010-14, all
  `DataType` C. IBTSWG 2023 Annex 7 found Norwegian catch rates at a tenth of
  their value in nine surveys after 2004.

**BITS**, beyond Q1 DE (1991-2002) and DK (1991-94): RU Q1 1995-2001, SE Q3
1991-93, DE Q4 1995 and 2000-02, DK Q4 2000-02 (about 80), and short runs for
DE (Q2 1996), EE, LV and RU in Q2-Q4. Poland is at 100 (Q1 2000), 920 (Q1 2002), about 9
(Q1 2003, Q4 2002-03) and 69 (Q4 2004), which no single unit explains.

**SWC-IBTS** is Scotland only: Q4 1996-98 at about 100, in grams from 1999; Q1
(1997-2010) is in grams throughout. No ICES document in the corpus examines
BITS or SWC-IBTS weights; IBTSWG 2022 used NS-IBTS Q3 data only.

**Nowhere else.** All 25 surveys were scanned the same way before the
`length_weight` replacement. The only other cells off a power of ten were DYFS
BE Q3 2014-15 (about 160), every record brown shrimp: the carapace-length
relation fixed in the entry above, not a weight error.

**B6 does not depend on `length_weight`'s weak rows.** Before the replacement,
restricting the comparison to `ca_fit` and `fishbase_bayes` rows left every cell
in its class; the other sources were 2.9% of the records. After it, `ca_fit`
alone is 94% of them, and the counts are those above.

**What it does to a product.** NS-IBTS Q1 haddock, pooled over every haul: the
reported weight is 34% of the length-predicted weight up to 2003 and 94% after,
a 2.8× step in a pooled biomass series, and the full hundredfold in any one
country's series or map. Example `NS-IBTS:1995:1:DE:06NI:GOV:75:34`: 2,250
haddock of 13-34 cm reported at 4,397 g (2 g a fish), where the lengths predict
436 kg. Grams per fish (`w_haul / n_totalnumber`, GOV, `HaulValidity` V) shows
the same runs for cod, haddock and whiting in Q1 and Q3.

**The other rows of the entry above are in the book too** (3b5dc7b): lengths
in millimetres under a centimetre code as B11, *Galatea* for *Galathea* in B10,
and the macrourid pre-anal length as A12.

## 2026-12-16 — a zero only where a rate could be measured

The question came from a dashboard that pre-computes `dr_summarise_cpue()`:
which hauls count? `dr_summarise_cpue()`'s documentation said a haul with a
missing or non-positive `HaulDuration` was left out of the mean. `.dr_catch()`
did that only where the species was caught (the record's hourly rate is `NA`).
Where it was absent, every measure became 0 whatever the duration, so such a
haul entered the mean exactly when it caught nothing.

**Where it bites (tables-v2026.12).** 270 hauls have `HaulDuration` missing
or <= 0. 229 are BITS, all `HaulValidity` N and `DataType` C (199 at 0, 30
missing), none with a catch record. The rest are Can-Mar 17, NS-IBTS 10,
SP-PORC 4, DYFS 3, SP-ARSA 3, and one each in NIGFS, NSSS, PT-IBTS and
SP-NORTH, all `I` except one NS-IBTS `A`. 37 of the 270 are not C.

**Dropping the 229 would have raised every species' BITS CPUE by the same
factor**, the hauls over the hauls with a known duration, because none of them
has a catch record. The largest change is 7.5% (2020 Q4, 23 of 307 V or N
hauls), then 6.0% (2021 Q4) and 5.9% (2005 Q4), mostly under 3%, and none
before 2004 Q4. That is too small to make or reverse a cod trend, whose Q4
CPUE halves between 2017 and 2018. All N stations against V only lower BITS cod
CPUE by up to 12% (2011 Q4), median 3%.

**Duration was the wrong switch.** ICES's variance-estimation workshop report:
where oxygen deficiency is shown, the haul need not be made, but "zero catch
must be added to DATRAS", marked N. The BITS index calculation steps include
"valid and non-oxygen haul data". Recorded durations of N stations follow the
country, not the tow: SE 30 min (313 stations), LV often 5 min (123), PL, RU
and DK mostly 0 or blank. Only 7 of 873 N stations carry any catch record.
Excluding by duration would have kept some countries' N stations and dropped
others'.

**What was done.** An absent species gets what `HL_summary` would give a
caught one on that haul: 0 where the measure is defined, `NA` where it is not.
Rates need C or a positive duration; C per-haul figures need a positive
duration; `n_haul` needs R, P or S, or C with a duration. The test checks the
absent-species values against `dr_hl_summary()` on a one-fish record for every
`DataType` × duration. `DataType` and `HaulDuration` are read from HH by `.id`
(injectable as `hh`), not required in `data`. The book's OSPAR script passes
`.id, Survey, Gear, Quarter, Year` only. `dr_summarise_length()` gets the same
rule by `HL_length`'s own definition of `n_hour` (C, or R, P and S with a
positive duration), with `n_hauls` unchanged and the mean over the hauls with a
defined rate.

**Verified against the committed code.** V or N hauls: cod CPUE by survey, year
and quarter identical; cod and plaice numbers at length identical. All hauls:
18 cod CPUE survey-year-quarters move, by at most 2.1% (Can-Mar, DYFS, NIGFS,
NS-IBTS, SP-PORC). 40 length survey-year-quarters move, by at most 7.0% (BITS,
Can-Mar, DYFS, FR-CGFS, NIGFS, NS-IBTS, SP-PORC). Occurrence identical. 77
hauls leave the length denominator, all `I` but one NS-IBTS `A`; the 40 with
`DataType` -9 are why it is more than the 37 for CPUE. Lazy and in memory agree
on the synthetic cases and on BITS 2018 on.

**Left open: a missing `SubsamplingFactor` in `dr_summarise_length()`.** On V
or N hauls with a defined rate, 12,964 haul-species have every `HL_length`
`n_hour` `NA` (Can-Mar 12,953, NS-IBTS 11), all from a missing factor (23,713
raw rows, every one `NA`). `dr_summarise_length()` counts them as zero at every
length, while `dr_summarise_cpue()` uses their `TotalNumber` rate, defined for
all but 11. For cod they are up to 9.2% of a Can-Mar survey-year-quarter's
hauls (1981 Q1, 11 of 119).

### Later the same day: the missing factor, closed

`dr_summarise_length()` now leaves a haul out of a species' mean when the
species was caught there but none of its lengths has a rate. That is the
length-route form of the rule `dr_summarise_cpue()` already applies to a record
with no value. A length class seen only on such hauls has no known fish and no
row; `n_hauls` is unchanged. Against the version just before, on V or N hauls,
for cod, plaice and haddock: 79 species-survey-year-quarters rise, by 0.3% to
10.2%, all Can-Mar cod and haddock (39 each) and one NS-IBTS plaice. The
largest is Can-Mar cod 1981 Q1 and haddock 1980 Q3. 16 length rows go, nothing
else moves, and lazy and in memory agree on Can-Mar 1980–1985.

**Both length changes against the committed code** (cod, plaice and haddock,
numbers at length by survey, year and quarter; `n_hauls` unchanged throughout):
- **V or N hauls:** only the missing-factor rule moves anything. 79
  species-survey-year-quarters in 42 survey-year-quarters, all Can-Mar (cod
  39, up 1.0% to 10.2%; haddock 39, up 0.5% to 9.9%) but one NS-IBTS plaice
  (0.3%). 16 Can-Mar length rows go. The largest are cod 1981 Q1 (10.2%),
  haddock 1980 Q3 (9.9%) and cod 1993 Q3 (8.6%).
- **All hauls:** 175 species-survey-year-quarters in 81 survey-year-quarters.
  Can-Mar rises by up to 10.7% (cod 1981 Q1). Elsewhere, apart from that
  NS-IBTS plaice, it is the duration rule that moves BITS, DYFS, EVHOE,
  FR-CGFS, NIGFS, NS-IBTS and SP-PORC, by at most 7.6% (FR-CGFS 2017 Q4), all
  through hauls flagged `I` or `A`.

## 2026-12-17 — `interval` and `coarse` for the summaries

Two opt-in arguments, asked for by a dashboard that pre-computes the summaries
(`~/R/Pakkar/obusdash`): `dr_summarise_cpue(interval = "bootstrap")` and
`dr_summarise_length(coarse = "spread")`. Defaults unchanged.

**Why a bootstrap.** Figures from the dashboard build (tables-v2026.12, V and N
hauls, Survey × Quarter × Year × species), not re-measured here: the floor at
0 sets the normal interval's lower end in 51% of species-years with a catch
(42,838 of 84,274); by hauls that caught the species that year, about 100% at
1–2, 85% at 3–5, 42% at 6–10, 22% at 11–30 and 6% above 30. Against
`Hmisc::smean.cl.boot()` (B = 2000) on six cases, widths agree (median ratio
0.96–1.01), the upper end is typically 1–5% higher (at most 35%, tope), and
the bootstrap's lower end stays above 0 where the normal one is floored.

**How.** With n hauls in the mean and k of them non-zero, a resample draws its
number of non-zero hauls from Binomial(n, k/n) and that many rates from the k:
the plain bootstrap exactly, at a cost of reps × k. Checked against a plain
bootstrap of 60 values (12 non-zero), 20,000 replicates each: 2.5% and 97.5%
points 3.02 and 92.3 against 2.90 and 92.3. Timed on a synthetic archive-sized
load (84,274 groups, 2.2M non-zero values, 2000 replicates): 105 s. One fixed
seed per group, rates sorted first; `withr::with_preserve_seed()` restores the
caller's seed and generator, which moved withr from Suggests to Imports
(ggplot2 imports it already).

**On the archive**, NS-IBTS Q1, V and N hauls, by year (62 years): thornback
ray's lower end is at the floor in 13 years under the normal interval and 1
under the bootstrap; cod in none under either; median width ratio
bootstrap/normal 0.98 for both. Lazy and in memory identical (cod, 2015 on).

**Why spreading.** `accuracy` 5 occurs only in NS-IBTS (5,079 `HL_length`
rows), all at multiples of 5 cm: NL across all quarters to 2001, DE 1989,
SUHH 1974–1982, one DK row; mostly large fish (cod, haddock, ling, monkfish,
hake, rays, wolffish). The only coarser width in `HL_length` is 5; 0.1 and
0.5 are merged to whole centimetres as before. Spreading is done in R on the
sums per class and width, which is linear and so equals spreading every
record. Cod, NS-IBTS Q1 1975–1980: totals per year unchanged (largest relative
difference 1.8e-15); 0.4–6.1% of each year's numbers come from spread classes;
the share of numbers in classes divisible by 5, 0.19–0.24 kept, is 0.18–0.21
spread (1976: 0.24 to 0.19), against 0.2 for an even spread.

Tests: 238, none failed. `R CMD check` (no tests, vignettes or manual): 0
errors, 0 warnings, 0 notes.

## 2026-12-17 -- `dr_check_units()`: defaults set on the archive

The phase-2 unit check of `PLAN-check-functions.md`: per submission (survey,
country, year, quarter) and species, `LEN_UNIT_SCALE`, `LEN_UNIT_WEIGHT` and
`WGT_UNIT`. Measured on tables-v2026.12, whole archive (54 s). The analysis it
is the routine form of is `data-raw/CHECK_catch_weight_units.R`.

**`ratio` = 5.** `LEN_UNIT_SCALE` has a reference for 101,705 submission ×
species; the log10 factor has quartiles -0.08 and 0.07. Above, a separate bump
at +1 (533 in 0.85–1.15) over a trough at +0.65–0.75 (71 in that 0.1 bin).
Below, a smooth tail to about -0.7 and no bump at -1: surveys of young fish
(DYFS, BTS, NSSS; turbot, lumpsucker, red gurnard, cod), which catch other
sizes. A factor of 5 (+0.70) sits in the trough and below most of that tail. At
3 instead, `LEN_UNIT_SCALE` fails 1,384 against 666, the extra mostly small
fish in those surveys, and `WGT_UNIT` judges 161 fewer submissions, since it
needs the lengths to pass. `LEN_UNIT_WEIGHT`: a hundredfold weight sits at
100^(1/3) = 4.6 (bump at 0.6–0.75 in log10), a length unit at 10, so at 5 the
code separates them only roughly, and the documentation reads the codes
together rather than claiming that a weight unit fails it.

**`tol` = 0.15.** Among CA-fitted submissions whose median weight factor is
more than 10^0.5 off, the distance to the nearest power of ten falls from 5,751
in 0–0.05 to 1,803, 555, 250 and 158 in the next 0.05 bins, against a flat
background of about 110 per bin beyond 0.25: 0.1–0.15 is mostly real, 0.15–0.2
half. It is the tolerance the chance tests in the analysis settled on.

**`share` = 0.5, `min_hauls` = 3.** `WGT_UNIT`, tested and failed:

| setting | tested | failed |
|---|---|---|
| defaults | 48,222 | 6,155 |
| share 0 | 48,222 | 6,229 |
| share 0.75 | 48,222 | 5,471 |
| min_hauls 1 | 61,617 | 7,976 |
| min_hauls 5 | 41,537 | 5,194 |
| tol 0.1 | 48,222 | 5,744 |
| tol 0.2 | 48,222 | 6,303 |

`share` removes about 1% of the failures, those whose median sits on a power of
ten that few hauls share. `min_hauls` 3 is the analysis's; below it a median is
one or two hauls.

**Against the analysis.** Submissions compared by both, CA-fitted: 63,227. Both
call a weight unit in 6,120; the check alone in 35; the analysis alone in 73,
mostly submissions split evenly or below `share`. Failing since 2004: NS-IBTS
NO 2010–2015, tenfold (307 submissions); then 8 or fewer each (EVHOE FR, PT-IBTS
PT, NS-IBTS SE, SP-PORC ES 2004–2006, BITS PL 2004, single others).

**Length units** (both length codes fail, 57 submission × species): Capros aper
in SP-PORC 2019–2022, 2024, 2025 and SP-NORTH 2016, 2017, 2019, 2020, 2024,
2025, every other year passing; PT-IBTS 2025, eight elasmobranchs and a chimaera
at a tenth; NS-IBTS FR cephalopods tenfold (Sepia officinalis 2007–2013,
Todaropsis eblanae 2003–2009); SP-ARSA Nephrops 2000–2012; SP-NORTH 2011 six
cephalopods; SP-NORTH Sardina pilchardus 2021–2023; BTS-VIII FR 2014–2016
Chelidonichthys obscurus and 2014 Argyrosomus regius (with EVHOE) at a tenth.

**What it cannot settle.** `LEN_UNIT_SCALE` fails where the weights cannot
judge in 577: mostly species with no CA-fitted relation, whose lengths are
tenfold in one survey (rattails in SP-PORC and Can-Mar, Maurolicus in SP-NORTH,
Nephrops in NS-IBTS and SWC-IBTS) or survey-specific (Parapenaeus
longirostris, SP-ARSA about 60 times PT-IBTS). It fails alone in 32, 27 of them
Can-Mar's Nezumia bairdii at about 9: the weights agree with those lengths
because the relation is fitted from age data in the same scale, so the check
cannot say which survey is right.

Tests: the unit check on a five-survey synthetic archive, eager and lazy.

---

## 2026-12-17 -- a catch with no number is unknown, not zero

**Found on obusdash.** Neptunea antiqua in NS-IBTS Q3 drew catch per hour at
exactly 0 in every year, beside a share of hauls that caught it above 0 in
most years from 2004. Every one of its HL_summary records is `SpeciesValidity` 5 (presence
only), all from GB: GB caught it in 436 of its 1,744 hauls from 2004 on, and
none carries a number. `dr_add_catch()` was right to give those hauls
`n_totalnumber_hour` `NA`; `.dr_cpue()` then averaged over the hauls with a
value, which were only the hauls that caught nothing, so the mean was 0 with a
zero-width interval.

**The rule now.** A haul that caught the species, whose rate is defined, and
that gave no number is unknown: it leaves the mean and is counted in a new
column, `n_unknown`. Where every haul that caught the species is unknown, the
mean and its interval are `NA` rather than 0. `dr_summarise_length()` applies
the same rule: a haul with an HL_summary record for the species but no rated
length rows (counted but not measured, validity 4–7, or its
`SubsamplingFactor` missing) leaves the length mean and is counted in
`n_unknown`. `.dr_catch()` now keeps `.rate_ok` for this, and `dr_add_catch()`
drops it. This is the existing principle (whether a haul enters a mean is
decided by the haul, never by its catch) applied to the catching hauls too.

**What moved, on obusdash's tables** (every survey, quarter and species with a
catch, `interval = "bootstrap"`):

- Catch per hour: 89,712 species-years with a catch. 5,436 were 0 and are now
  `NA`, in 575 survey-quarter-species where every caught year was so; BTS
  2,739, NS-IBTS 2,381, DYFS 216, BITS 57, the rest fewer. Another 4,297 keep a
  mean that now leaves some catching hauls out, and 2,949 of those leave out a
  tenth or more; nearly all are invertebrates in BTS Q3 (Flustra, Alcyonium,
  Crangon, Mytilus). No other value changed.
- Fish barely move: BTS Q3 sole has 1–3% of catching hauls uncounted a year
  (NL, 161 hauls in all); NS-IBTS Q1 cod has some in 21 of 62 years.
- Numbers at length: of 67,583 species-years, 3,834 rise and none fall
  (median 3.7%, a quarter above 10%, at most ninefold: FR-CGFS Q4 2019
  Alloteuthis, 58 hauls counted but not measured).
- Maps: rectangles that caught the species with an unknown catch per hour,
  5,870 → 56,199 one-year cells and 169 → 19,947 decade cells.

So the old rule manufactured a finding (Principle 9): a species recorded
present only, and only by one country, read as absent wherever it was caught.

Tests: `n_unknown` in both summaries; a haul that caught the species but has no
lengths leaves the length mean; a species caught only in hauls that gave no
number has no catch per hour, with either interval, eager and lazy. Full suite
and `R CMD check` clean (the worktree's `.git` NOTE aside).

## 2026-12-17 -- H-W0, H-W1 and H-W4 tested, out of `PLAN-qc-checks.md` §8

Three of §8's labelled hypotheses about the weight path have been tested, so
they leave the plan, which keeps hypotheses awaiting a test. Measured on
tables-v2026.12 and raw-v2026.12.

**H-W0 — `SubsamplingFactor = SpeciesCategoryWeight / SubsampleWeight`.**
True in the field description's example file, stated in words nowhere. Over
every HL category row with all three fields positive (674,658 distinct rows),
the raised sub-sample weight, `SubsampleWeight × SubsamplingFactor`, within 25%
of `SpeciesCategoryWeight`:
- outside `DataType` C from 1990: 99.7% of 656,996 rows. Most of the failures
  are 10 to 80 times off, spread smoothly rather than gathered at a power of
  ten;
- outside C before 1990: 0 of 808 rows, all Can-Mar;
- under C: 1.4% of 16,854 rows. Here the category weight is a rate per hour,
  and raised back to the haul (`× HaulDuration / 60`) it fits 75.7%: BITS PL
  76.2% of 12,939 (2001–2026) and NS-IBTS SE 78.5% of 3,609 (2003–2005). BITS
  LT puts both weights per hour (the identity holds on 98.9% of 186), and BITS
  DK on all 12.

So the identity holds wherever the two weights are on one footing, and under C
it says which footing each weight is on. It is the weight path's first
arithmetic cross-check; no check is built on it yet.

**H-W1 — `DataType` C weights standardised asymmetrically**, so that
`w_haul / n_haul` would be wrong by `60 / HaulDuration`. **Refuted.**
- In the code, `dr_hl_summary()` raises a C category weight by
  `HaulDuration / 60` exactly as it raises a C count.
- In the data, a submission that put one of the two per hour and the other per
  haul would make predicted over reported weight (`.dr_lw_compare()`,
  CA-fitted relations, `HaulDuration` positive) move with `log10(HaulDuration)`
  at a slope of ±1. Within species × survey × country × quarter the slope is
  0.10 under C from 2004 (se 0.007, 195,272 haul-species) and −0.01 under R.
- Over all years under C it is 1.30. That is the hundredfold catch weights
  before 2004 (the 2026-12-16 entry), which coincide with the longer early
  tows; the naive test §8 specified (grams per fish on duration, within species
  only, slope −1.36) is confounded the same way.

**H-W4 — unit errors in catch weights.** Realised and located: BITS Q1
(2026-09-08), then NS-IBTS and SWC-IBTS (2026-12-16), and built as
`dr_check_units()`'s `WGT_UNIT` (2026-12-17, defaults set on the archive in
that entry). The code §8 proposed for it, `WGT_IMPLAUSIBLE` (catch weight per
fish against a per-species reference), is superseded by `WGT_UNIT`, which
compares a catch weight with what its own lengths predict, so the reference
cannot side with an error that is the majority in a survey.

## 2026-12-17 -- check functions, phase 2: ranges, links, keys, dependencies, coverage, taxa

`PLAN-check-functions.md` phase 2, on `main` after the merge of
`check-functions`: `dr_check_ranges()`, `dr_check_links()`, `dr_check_keys()`
and `dr_check_dependencies()` (record tables, `R/dr_check_records.R`), and
`dr_check_coverage()` and `dr_check_taxa()` (hauls, `R/dr_check.R`). Measured
on tables-v2026.12 and raw-v2026.12, whole archive; the record checks give the
same rows lazy and in memory on BITS 2020 as well as on the fixtures.

**Ranges** (`RNG_OUT` against opus's declared `range_min`/`range_max`;
`RNG_PLACEHOLDER` for 0 or −1 below the range and 99, 999, 9.9, … at or above
it). 10 s on HH, 16 s on CA, 34 s on HL.
- HH, out of range: `WindSpeed` 1,673 of 109,942 hauls, `CodendMesh` 543 of
  43,328, `HaulDuration` 397, `TowDirection` 95, `WindDirection` 62, then
  fewer than 25 each in nine fields. `WindSpeed` is the odd one: values 29 to
  35 against opus's maximum of 28, spread over BTS, NS-IBTS, IE-IGFS, EVHOE,
  FR-CGFS and others from 1988 to 2026. In m/s that is a storm no survey
  trawls in, so knots are the likelier reading; the range belongs to opus,
  and whether it or the data is wrong is opus's question.
- HH, placeholders: `CodendMesh` 0 on 542 hauls (SP-NORTH 2021–2025 462,
  NIGFS 2025 80), `HaulDuration` 0 on 217 (BITS 199), `WindDirection` 999 on
  57, then single digits. 99 inside a declared range (`DoorSpread` 329,
  `TowDirection` 204) is not called a placeholder: there it can be a value.
- CA `Age`: −1 on 2,322 records (SP-NORTH 2021, 2022, 2025; SP-PORC 2021),
  and 99 on 54 (BITS 2007–2012), which is inside the range.
- HL: `SpeciesCategoryWeight` −900 on 2,562 rows, all NS-IBTS FR 1988–1998;
  `SubsamplingFactor` below 1 on 374 rows; `LengthClass` on 1.
- `SubsamplingFactor` below 1 is found twice, by `RNG_OUT` per row and by
  `DEP_FACTOR_BELOW_1` per category, in the same surveys, countries and years.
  The overlap is accepted: the dependency check is the one with the
  category's key.

**Links.** `LNK_HL_NO_HAUL` 0 of 14,549,399 HL rows. `LNK_CA_NO_HAUL` 305,976
of 6,022,638 CA rows: NS-IBTS 236,181, SWC-IBTS 47,625 (32% of its CA),
EVHOE 16,695, NSSS 3,065, BTS 2,289, SCOWCGFS 108, SCOROC 13.

**Keys.** `KEY_HL_DUP` 120 of 14,160,912 length classes (BTS GB 49, 2014–2018;
BITS LT 19; NS-IBTS DK 13; BITS PL 12; DYFS BE and NL 8 each; then single
digits). `KEY_HL_LENGTHTYPE` 7,849 rows in 3,909 classes: BITS DK 2017–2021
3,551, NSSS DK 2012–2022 2,600, PT-IBTS PT 2022 1,550, DYFS NL 118, FR-CGFS FR
30. Every class submitted under two `LengthType` codes carries the identical
count under each, so these are one series sent twice, not two measurements.

**Dependencies.**
- `DEP_WING_DOOR` 1 of 41,918 hauls with both spreads positive (NS-IBTS NO
  2024, wing 141.8 m against door 97.9 m). Six EVHOE 2018 hauls with
  `DoorSpread` 0 are not tested.
- `DEP_FACTOR_BELOW_1` 61 of 2,244,345 categories (SP-NORTH ES 50, BITS DK 7,
  BITS DE 2, EVHOE 1, SP-ARSA 1).
- `DEP_MATURITY_NO_SCALE` 2,018,805 of 2,811,502 CA records with a maturity
  code (72%); all of Can-Mar, NS-IBTS GB and SWC-IBTS GB-SCT. The share by
  decade falls from 100% before 1980 to 74% in the 2010s and 13% in the 2020s:
  `MaturityScale` is a late field, and a code without one is mostly an old
  record. Whether a code belongs to the scale it names is not tested: codes
  outside their scale exist (M6 records with 1–6 as well as A–F, SMSF with
  61–66), but the scale's members are opus's to publish (`TODO.md`).

**Coverage.** 2,129 survey-year-quarter-country submissions. `COV_NO_RECORDS`
2 (NS-IDPS 2012 Q1 NO, one haul; DYFS 2025 Q4 NL, 51 hauls);
`COV_NO_LENGTHS` 2 (SNS 1996 Q4 NL; NS-IBTS 1969 Q1 DE). The same with
`HaulValidity` V and N only. This is phase 1's measurement of the
{DATRASextra} check, now a function.

**Taxa** (24 s). `TAX_IMPLAUSIBLE` 5 of 7 tested records of air-breathing
classes: smew (*Mergellus albellus*) in DYFS NL, 320 in one haul in 2021 and
4, 4 and 8 in 2023, and Baird's sandpiper (*Calidris bairdii*), 4 in 2022; a
seal and a porpoise, one each, pass. `TAX_UNRESOLVED` 27,281 of 1,224,204
haul-species records: above species rank in a family where the other
countries in the same survey, year and quarter identify to species at least
nine times in ten. By country, DYFS NL 7,518, BTS GB 5,697, BTS NL 3,272,
NS-IBTS GB 3,104, DYFS DE 2,678; by family, Gobiidae 3,915, Triglidae 2,937,
Ammodytidae 1,909. The gurnards of NS-IBTS GB (2004–2018) and BTS GB
(2002–2018) reproduce B10. Much of the rest is benthos and families whose
species are hard to tell apart at sea (gobies, sandeels, argentines), so the
check is a pointer for the specialist, not a defect count.

## 2026-12-17 -- scoping lengths, look-alikes and corrections

The evidence behind `PLAN-check-functions.md` phases 6 and 7 and its §6,
scoped from the Fish atlas's chapter on data processing (Daan, Heessen and
Ellis 2015, chapter 5) across every survey. Measured on tables-v2026.12 with
throwaway scripts that are not kept; nothing is built.

**Maximum length** (FishBase and SeaLifeBase `species()`, `Length` with its
`LTypeMaxM`).
- Untyped: 0.87% of length rows lie beyond the maximum and 0.80% beyond 1.1
  times it. FishBase's L∞ flags 2.06%, about twice as many, most of them real
  large fish.
- FishBase's maximum is standard length for 214 of 727 fish species with one.
  Of the 226 given as standard or fork length, 132 convert to total length
  through `length_length()` (median ratio at 20 cm, kept between 0.8 and 2).
- Matched to the length type, 12.53 M of 14.12 M rows are testable. Can-Mar is
  13.6% testable: it declares `LengthType` 2 on 932 k fish rows (haddock, cod,
  …), where FishBase gives total length.
- 43,514 rows lie beyond 1.1 times the maximum. 34,903 of them are in
  submissions whose typical length is more than three times, or less than a
  third of, the other surveys': the unit codes' territory.
- Outside those submissions, rows flagged per 10,000 tested:

  | survey | per 10,000 |
  |---|---|
  | DWS | 282 |
  | SP-NORTH | 72 |
  | IS-IDPS | 31 |
  | SP-PORC | 28 |
  | PT-IBTS | 25 |
  | SP-ARSA | 12 |
  | IE-IAMS | 11 |
  | Can-Mar | 6 |
  | EVHOE | 5.4 |
  | BTS | 2.7 |
  | IE-IGFS | 2 |
  | BITS | 1.2 |
  | NS-IBTS | 1.1 |
  | the rest | under 1 |

- Fish flagged alone sit at a median 1.29 times the maximum. Sixty per cent of
  those rows are species flagged in several survey-countries: either the
  reference is too low, or a misidentification is systematic.
- The largest runs:
  - small cephalopods in SP-NORTH (*Rondeletiola minor* at six times its
    maximum, *Sepietta oweniana* at four);
  - *Polybius henslowii* at eight times;
  - *Notacanthus bonaparte* at 1.3 to 1.7 times in SP-PORC, DWS and SP-NORTH,
    where FishBase's maximum is likely too low.
- A threshold of the larger of 1.1 times the maximum and the second-largest
  survey-country maximum cuts the rows flagged in one survey-country only:

  | survey | before | after |
  |---|---|---|
  | NS-IBTS | 442 | 68 |
  | SP-PORC | 1,138 | 31 |
  | DWS | 527 | 67 |
  | BTS | 383 | 156 |
  | SP-NORTH | 4,652 | 3,541 |

  SP-NORTH falls least because many of its species have no second
  survey-country.
- What is left looks like real error: dab of 426 cm (BTS DE 1992), sardine of
  230 cm (SP-NORTH 2021), sprat of 140 cm (BITS EE), *Glossanodon* of 88 cm
  (PT-IBTS). The second maximum can itself be an error (sprat's is 89 cm), so
  the consensus should use a percentile.

**Latitude.** The test used 115 species with at least three 2° bands of
latitude holding 2,000 fish or more each, total length only, with shifted
submissions left out.
- The ratio of the largest to the smallest band's 99th percentile has median
  1.27, upper quartile 1.42 and 90th percentile 1.77.
- The species is larger in the north in 73 species, and in the south in 38.
- Examples: *Scyliorhinus canicula* 57 cm at 36°N against 76 cm at 60°N;
  *Lepidorhombus whiffiagonis* 39 against 56 cm; hake 39–46 cm off Iberia
  against 67–86 cm further north.
- Survey, gear and depth are confounded with latitude.
- FishBase `popchar()` gives a maximum for some locality for 471 of 935
  archive fish species. 182 have one in the north-east Atlantic, 33 have two
  or more there, and plaice has none.

**Gap rule** (Allison and Ellis, IBTSWG 2025, WD 3).
- On NS-IBTS 1975–2024 in whole cm, a break of two empty classes reproduces
  131 of their 172 upper thresholds exactly; a break of one reproduces 71. It
  reproduces none of their lower thresholds, whose definition differs.
- Of their 2,207 outliers found in the archive, set against 1.1 times the
  maximum:

  | where the outlier sits | outliers |
  |---|---|
  | beyond 1.1 × the maximum (128 in shifted submissions) | 206 |
  | above the species' median, inside 1.1 × the maximum | 1,411 |
  | below the species' median | 478 |
  | species with no maximum | 203 |

  The ones inside the maximum sit at a median 0.64 times it.
- Across the archive per survey and species, 2,082 of 4,648 have fewer than
  ten length classes.
- The gap above and the maximum each flag about half of what the other flags.
  Rows flagged by the gap alone sit at a median 0.63 times the maximum.
- The gap below flags 122,575 rows, concentrated in DYFS, FR-CGFS, SP-ARSA and
  SP-NORTH: nursery and shrimp surveys.

**Look-alikes.**
- The groups were the atlas's Table 5.1 plus red mullets, sea scorpions,
  dragonets, sandeels, pipefish, argentines, shads, smooth-hounds, rocklings,
  pearlfish, sand smelts, snailfish, redfish, grey mullets, gobies,
  *Triglops*, clingfish, loliginid and ommastrephid squids, *Trisopterus* and
  gurnards.
- The unit is survey, country, quarter, five-year window and group. A unit is
  flagged where its own share of a species is at least 0.25, at least five
  times the neighbours' share, and at least three hauls.
- Compared across whole families instead, the flags are mostly habitat
  differences (DYFS NL *Trisopterus luscus*, BTS BE *Microstomus kitt*).
- With neighbours from the same survey only, NS-IBTS, BTS, DYFS and BITS are
  testable. With neighbours from any survey, 1,581 units in 21 surveys are
  testable:

  | survey | units |
  |---|---|
  | NS-IBTS | 887 |
  | BTS | 189 |
  | DYFS | 133 |
  | BITS | 80 |
  | EVHOE | 58 |
  | SNS | 55 |
  | IE-IGFS | 53 |
  | SP-ARSA, SP-PORC, DWS and Can-Mar | 2 or 3 each |

- 111 runs are flagged. The longest:
  - NS-IBTS FR *Taurulus bubalis* 1985–99 (own share 1.0 against the
    neighbours' 0.06);
  - NS-IBTS SE *Callionymus maculatus*;
  - BITS DK *Gobius niger*;
  - EVHOE FR *Illex coindetii*;
  - IE-IGFS IE *Illex illecebrosus*, a north-west Atlantic species;
  - NS-IBTS DK *Mullus barbatus* 2000–09.
- A switch within one survey, country and quarter: a species dominant (at
  least 60%) in two consecutive windows gives way to another, and falls below
  10% afterwards. Of 703 series, 17 switch:
  - Dutch *Alloteuthis subulata* to *A. media* in 2025 in BTS, DYFS and SNS
    at once;
  - Norwegian *Alloteuthis* to *Loligo forbesii* in NS-IBTS (2015 in Q3,
    2020 in Q1);
  - Polish *Hyperoplus immaculatus* to *H. lanceolatus* in BITS (2020);
  - Danish *Callionymus maculatus* to *C. lyra* in BITS (2005);
  - *Eutrigla gurnardus* to *Chelidonichthys lucerna* in DYFS BE and DE.

**One-country series**, in the multi-country surveys.
- The test covered survey, five-year window and species with at least ten
  hauls. A series counts as one country's where that country holds at least
  80% of the hauls with the species, while holding at most half of the hauls
  in those rectangles.
- That describes 433 of 4,801 series. For fish it is 52 of 2,744, about half
  of them in look-alike groups: BTS NL *Hyperoplus lanceolatus* 1995–2004,
  NS-IBTS FR *Ammodytes tobianus* 2000–09, NS-IBTS DK *M. barbatus*. Others
  are at the edge of a range, such as BITS DK haddock 2000–14.
- The rest are invertebrates, almost all NS-IBTS GB from 2000: recording
  scope, not identification.

**Truncated rates under `DataType` C (B3).**
- B3's haul `BITS:1992:1:SE:77AR:GOV:50:1` is 63 minutes long. Its 22 length
  classes add up exactly to its `SubsampledNumber` of 30, and its
  `TotalNumber` of 28 is 30 × 60 / 63 truncated, not rounded.
- Truncation fits where rounding does not in only a handful of records: BITS
  SE 1992–93, BITS RU 1995–98, NS-IBTS FR 1995 and NS-IBTS NL 1971. It is a
  local practice, not a bias across the archive.

## 2026-12-18 -- a guard in the ICES products build for leaked XML attributes

`{icesDatras}` takes a response's column names from its first record, and the
web service writes an empty field as `<HaulDur xsi:nil="true" />`. When the
first record is empty in a field, the attribute becomes part of the name.
This is icesDatras issue #48, filed in January and still open. It is in CRAN's
1.4.1 and in 1.5.4 on GitHub's `master` and every other upstream branch. The
fix exists only on the fork's `einar_dev/xsi-nil-colname-leak`, not its
`master`.

- **The build had met none.** None of the 823 cells cached on 2026-12-14 has
  such a name, and `CPUEL.parquet` and `FL.parquet` in tables-v2026.12 are
  clean. That was luck: nothing in the script stopped one.
- **The case still happens live.** `getCPUELength("SWC-IBTS", 2012, 1)` returns
  `HaulDur xsi:nil="true"` as text holding the string `"NA"`. The same hauls
  served under SCOWCGFS come back as an integer `HaulDuration`. ICES's survey
  list now ends SWC-IBTS in 2010, so the build no longer asks for that cell.
- **`DATASET_ices_products.R` now repairs it at FETCH, and logs each repair.**
  `repair_xsi_nil()` drops the attribute, makes the text `"NA"` missing, and
  re-applies icesDatras's own `simplify()` and `formatDatras()` to those
  columns only. On the live cell, names and the repaired column's type then
  match the clean SCOWCGFS cell, and every other column is untouched.
- **WRITE now stops** if any cached cell has a name with a space, `=` or a
  quote in it, and names the cells to fetch again. It passes on the current
  cache.

## 2026-12-26 -- a dictionary for the derived tables

`inst/obus-tables.yaml` describes the seven tables obus derives, in the
data-dict format opus uses, and a new article, `tables.qmd`, is generated from
it. The column descriptions of `HL_length` and `HL_summary` moved there out of
a chunk in `catch-tables.qmd`, which now reads them from the file.

- **It agrees with the files.** `data-dict validate-data` passes on all seven
  tables of tables-v2026.12: required columns, keys, codes, and every
  `Valid_Aphia` and flag code found in its lookup. The key of `HL_length` has
  columns that may be missing, which the format's `primary_key` does not allow,
  so it is written as a `Key:` line and tested in R.
- **Negative catch weights.** 2,563 HL records have a negative
  `SpeciesCategoryWeight`: 2,562 are -900, all French NS-IBTS from 1988 to 1998,
  and one is -100 (BITS, DK 1999). -900 looks like a `-9` for "not weighed" that
  went through a unit conversion. They pass through to `w_haul`, which is
  negative for 1,510 haul and species records. Nothing is changed.
