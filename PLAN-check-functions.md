# Plan: check functions behind the data-issues register

**Drafted:** 2026-12-15. **Status:** phases 1 and 2 built, on `main`; phases 3
to 7 are proposal. Phases 6 and 7 (with §6) were scoped on 2026-12-17 against
every survey of the 2026.12 release, starting from the Fish atlas's chapter on
data processing (Daan, Heessen and Ellis 2015, chapter 5 of Heessen, Daan and
Ellis (eds); in `../imbus/DATRAS/external/`).
**Builds on `PLAN-qc-checks.md`**, which holds the rule inventory (§3), the
`kind` taxonomy (§1), the output schema (§4) and the ratchet (§7). This plan is
narrower: the API for the checks the data-issues register (an appendix of the
book, `../datrasdoodle2/data-issues.qmd`) already demonstrates on the live
archive, and the order in which to build them.

---

## 1. Why functions, and for whom

Today the checks live in three places: `hl_flag`, computed by a build script
over the whole archive; `dr_compare_length_weight()`, the one exported check;
and code chunks inside the register, which is where most of them are. None of
them can be run on a chosen survey, quarter and years, and the register's
copies cannot be reused without being copied again.

Three callers need the same checks:

1. **The data-issues register**, which should call the functions rather than
   carry its own copies, so that the register and the checks cannot drift.
2. **A routine survey report** (the IMBUS T4.1 demonstration), parametrised by
   survey, quarter, years and species.
3. **The release build**, which can publish one run over the whole archive as
   the `qc_flag` side table that `PLAN-qc-checks.md` §4 proposes.

**Done looks like:** every row of data-issues' routine-check table is computed
by a function; the article and a report template call them; and running them
on the next release says what changed.

---

## 2. What already exists, and what this plan does not repeat

Read from the packages' source (`{DATRAS}` 1.01.2, `{DATRASextra}` 0.6.4).

- **`{DATRAS}` has no data checks.** `checkSpectrum()` only stops when
  `addSpectrum()` has not been run, and `minus9toNA()` converts sentinels rather
  than checking them.
- **`{DATRASextra}`** has five functions that check or clean:
  - `check_outliers()`: plausibility limits of its own (haul duration, depth,
    speed, gear spreads, positions, length, age, individual weight), two code
    lists in CA, one rule between fields (wing spread larger than door spread),
    and optional percentile limits within survey × quarter × gear. It lists
    the rows and hauls that fail, and with `action = "remove"` drops the hauls.
  - `check_lengths()`: the pooled length distribution against the species'
    maximum length.
  - `check_weights()`: the length–weight relation of individual fish in CA,
    against published coefficients.
  - `clean_datras()`: filters (`HaulVal` V and N, `StdSpecRecCode` 1), and on
    the way lists survey-year-quarters that have hauls but no length records.
  - `correct_species()`: moves selected taxa to genus. A correction, not a
    check.

What follows for this plan:

- **Ranges overlap.** `dr_check_ranges()` does not repeat `check_outliers()`'s
  limits. It adds what they lack: the ranges ICES declares (through opus), which
  differ from them field by field and cover fields `check_outliers()` does not
  (wind, swell, codend mesh), and the placeholder test, a value repeated exactly
  at or past a limit.
- **Two checks are taken from `{DATRASextra}`:** wing spread larger than door
  spread, into `dr_check_dependencies()`, and hauls with no length records in a
  whole survey, country, year and quarter, as `dr_check_coverage()`. Both fire
  on almost nothing in today's archive. They are cheap, and newly submitted data
  is where they would matter.
- **Not repeated:** the percentile limits, `check_lengths()`, and
  `check_weights()`, which covers individual fish in CA, as DATSU's outlier
  graphs already do for the submitter. This plan's weight check is a different
  one: the catch weight in HL against its own lengths. Its unit check,
  `dr_check_units()`, is not `check_lengths()` either: it tests a whole
  submission's scale against the other surveys and against its own weights,
  not single lengths against a maximum. Phase 6 reopens a check of single
  lengths, with the length type matched and two references from the archive
  itself, which `check_lengths()` lacks.
- **The rest exists in neither package:** the count chain, duplicates, repeated
  totals, record links, the weight and length units, positions and
  identifications. That is where most of the data-issues entries sit.
- **A different contract.** `{DATRASextra}`'s checks list what failed, and two
  of them can drop hauls. This plan keeps every tested unit, so that shares by
  country and year have a denominator, and drops nothing (decision 2).

---

## 3. Decisions

**1. Verbs on the table that holds the unit, data first.**

```r
dr_con("HH") |>
  filter(Survey == "BITS", Quarter == 1) |>
  dr_check_weights()

dr_con("HL") |>
  filter(Survey == "BITS", Quarter == 1) |>
  dr_check_counts()
```

A check whose unit is a haul, or a haul and species, takes the hauls as `data`,
as the `dr_summarise_*()` verbs do, and reads its other tables from `dr_con()`
restricted to those hauls; HH also carries `Country`, which `HL_summary` and
`HL_length` lack. A check whose unit is a record (a length row, an age record)
takes its record table, which carries `Survey`, `Year`, `Quarter` and `Country`
itself. Lazy in, lazy out; in memory in, in memory out (Principle 6): the check
runs in DuckDB and the caller collects, and the tests run every check both
ways.

**2. One row per tested unit, not per failure.** Every check returns:

| column | meaning |
|---|---|
| `check` | the code, from the code table (decision 4) |
| the unit's key | `.id`, plus `Valid_Aphia`, `SpeciesCategory`, `SpeciesSex`, a field name, … as fine as the unit is |
| `Survey`, `Year`, `Quarter`, `Country` | for grouping |
| `observed` | the number the check measured: a ratio, a gap, a count |
| `threshold` | the value `observed` was tested against (decision 5) |
| `pass` | `TRUE`, `FALSE`, or `NA` where the check does not apply (outside its era, another `DataType`) |

The reason is the denominator. Every entry in data-issues reports a share by
country, and its first lesson for a routine report is *report practices, not
records*, which needs the number tested as well as the number failed. The
retired `dr_check_*` functions returned counts and lost the units; the
`qc_flag` of `PLAN-qc-checks.md` §4 keeps the units but only the failures.
Keeping every tested unit gives both: `qc_flag` is `filter(!pass)` of the same
result, so the published table and a run on one survey come from one
implementation.

**3. One summary verb and one plot.** `dr_summarise_checks(data, ...)` groups by
check, threshold and the columns in `...` (none: one row per check) and returns
`n_tested`, `n_failed`, `share` and `median_observed`, with the code table's
`kind`, `affects` and `label` joined on. Several checks are summarised together
by binding their results first (`bind_rows()` in memory, `union_all()` lazy,
which fills the key columns one check lacks). `autoplot()` draws the share as
tiles of country by year, one panel per check, which is the layout the draft
survey report already uses. The summary is reported per `kind`, never as a bare
count of flags (`PLAN-qc-checks.md` §6).

**4. One code table, shared with `hl_flag`.** `inst/check_code.csv` takes
`hl_flag_code.csv`'s columns (`code`, `kind`, `affects`, `label`, `meaning`,
`evidence`) and adds `family`, `unit` and `entry` (the register's entry, as
`data-issues.qmd#<anchor>`, where there is one). `era_from` and `era_to` join
it with the first check that has an era, not before: a column nothing honours
is a trap. `hl_flag`'s codes keep their names. The build
invariants carry over and also apply at run time: a check that emits a code the
table does not document is an error.

**5. Thresholds are arguments**, defaulting to the values the article uses (a
weight ratio above 3; totals equal within float noise), and they are carried in
the result as `threshold`, so a summary says what it was run with and keeps two
runs with different thresholds apart.

**6. Declared ranges come from opus**, through `opus::op_dict()`, as B8 already
does. obus declares no range of its own (Principle 1). Per-survey ranges
(`PLAN-qc-checks.md` §1, decision 4) are an opus change and outside this plan.

**7. Names: `dr_check_<family>()`.** The retired family used the same prefix
for different code, and none of it is reused. When the first function lands,
the list of retired names in `AGENTS.md` drops `dr_check_*`.

**8. Written to move, destination open.** obus is a proof of concept, and the
one documented long-term home for its code is ICES's DATRAS R library, through
WP5's D5.3 (ICES, month 18; the proposal's T5.3, and D2.3). No IMBUS document
names `{DATRASextra}`, and D4.1 (DTU, month 18) is specified only as an R
package for exploring survey data, with a vignette. So the functions take plain
tables with ICES's current field names, use dplyr verbs only, and depend on
nothing of obus's beyond `.id` and the published tables, which lets them go
wherever that is decided. Moving them into `{DATRASextra}` would need an adapter
at its edge: its functions take a `datras_raw` object (its subclass of
`{DATRAS}`'s `DATRASraw`) with the legacy field names.

---

## 4. The functions

Grouped as in data-issues' routine-check table. Each is one function per
family; a family's checks are distinguished by `check`.

| function | compares | entries | tested unit | reads | starts from |
|---|---|---|---|---|---|
| `dr_check_ranges()` | a value against the range ICES declares; a placeholder repeated at or past the limit; a sentinel beyond the upper tail. Not `check_outliers()`'s own limits | A10, B8, B9 | record × field | HH, HL, CA | B8's chunk, `opus::op_dict()` |
| `dr_check_required()` | a mandatory field left empty, with the value the record's other fields imply | A7 | haul × species × category × sex | HL | `CNT_SF_MISSING` |
| `dr_check_dependencies()` | a factor of at least 1; `DataType` C with a factor of 1, and which rule reproduces `TotalNumber` when not; a maturity code with its scale; wing spread no larger than door spread | B1, B2, A11 | haul × species × category; CA record; haul | HL + HH, CA, HH | `CNT_C_SUBFACTOR_CONFLICT`; `check_outliers()`'s spread rule |
| `dr_check_counts()` | `NumberAtLength` summed, `SubsampledNumber` and `TotalNumber` through the factor; a length row with no fish; the `CNT_` classification | A6, B3, B5 | haul × species × category × sex | HL + HH | `DATASET_hl_flag.R` |
| `dr_check_keys()` | a length class twice within its key; a series repeated under a second `LengthType` | B4, A9 | length class | HL | `CNT_LEN_DUP` |
| `dr_check_repeats()` | one total or weight written on several sex, category or record-type rows | A2–A5, A8 | haul × species (× category) | HL | `WGT_CAT_REPEAT_*` |
| `dr_check_links()` | every age record, and every length record, names a haul | B9 | record | CA, HL + HH | B9's chunk |
| `dr_check_weights()` | reported catch weight against the weight its lengths predict | B6 | haul × species | HL_length + HL_summary | `dr_compare_length_weight()` |
| `dr_check_units()` | a submission's lengths against the species' lengths in the other surveys; its catch weights against the weight its lengths predict, read as a length unit (through the exponent b) or a weight unit (a power of ten) | B6, B11; A12 is what it can be mistaken for | survey × country × year × quarter × species | HL_length + HL_summary + length_weight | `.dr_check_weights()`, B11's chunk |
| `dr_check_positions()` | an end position missing, or identical to the shoot position | B7 | haul | HH | B7's chunk |
| `dr_check_coverage()` | hauls with no length records in a whole survey, country, year and quarter, which would otherwise enter an analysis as hauls that caught nothing | — | survey × country × year × quarter | HH + HL | `clean_datras()`'s check |
| `dr_check_taxa()` | records identified only above species rank, set beside the other countries in the survey; taxa outside what the gear can catch; in phase 6, one species of a look-alike group reported where the neighbours report another, and a switch between look-alikes over time | B10 | haul × species; for look-alikes, survey × country × quarter × five-year window × group | HL_summary + species | B10's chunk, `species$rank`, `species$class` |
| `dr_check_lengths()` (phase 6) | a length class against the species' published maximum, matched to the length measured; against the species' maximum in its region, from the archive; above the survey's own continuous distribution | new; B11 and A12 are what it can be mistaken for | length class | HL_length + species maxima | Allison and Ellis (IBTSWG 2025, WD 3); the Fish atlas, §5.2.3 |

Two of them are not straight lifts. `dr_check_counts()` is the logic of
`DATASET_hl_flag.R`, which lives in a build script today and has to move into
`R/` (phase 3). `dr_check_taxa()` generalises B10, which is written for one
species group: it compares within the taxonomic family, against the other
countries in the same survey, year and quarter, as built (`DEVLOG.md`,
2026-12-17).

**Phase 2 as built** (`DEVLOG.md`, 2026-12-17, with what each finds):

- **A record check takes its record table** (HH, HL or CA, recognised by its
  columns) and is in `R/dr_check_records.R`: ranges, links, keys and
  dependencies. Coverage and taxa take the hauls, like the phase 1 checks.
- **`dr_check_ranges()`** has two codes: `RNG_OUT`, and `RNG_PLACEHOLDER` for
  0 or -1 below a lower bound and all nines at or above an upper one, which is
  also how a sentinel the ceiling made legal (an age of 99) is caught; a
  separate upper-tail test was not needed. Within a range a 99 is ambiguous (a
  door spread, a direction) and is not called a placeholder. Its `threshold`
  is `NA`, because the bounds differ by field; a summary groups by `field`.
- **`dr_check_dependencies()`** does not test whether a maturity code belongs
  to the scale it names: ICES's code lists per scale (vocabulary
  `MaturityStage`) are not in opus. `DEP_MATURITY_NO_SCALE` tests that a code
  has a scale.
- **`dr_check_coverage()`** has two codes: no catch record at all (the zeros)
  and no length row (totals only).
- **`dr_check_taxa()`** adds `TAX_IMPLAUSIBLE`: a bird, mammal or reptile
  recorded more than once in a haul.

`dr_check_units()` is new. For each submission (survey, country, year and
quarter) and species it reads one comparison three ways:

- `LEN_UNIT_SCALE`: `observed` is the submission's typical length (class
  midpoints, weighted by the raised numbers) over the species' reference
  length. It needs no weights, so it also sees submissions that reported none.
- `LEN_UNIT_WEIGHT`: `observed` is the length factor the catch weights imply,
  the median of predicted over reported weight to the power 1/b.
- `WGT_UNIT`: `observed` is that median itself, a weight factor. It fails only
  where the factor is a unit: close to a power of ten other than 1, shared by
  most of the submission's hauls, and with lengths that pass
  `LEN_UNIT_SCALE`. Where the lengths fail or have no reference it is `NA`: at
  b near 3, lengths ten times too long and a weight a thousand times too low
  give the same ratio, and only the length code tells them apart.

The two length codes fail beyond one `ratio` either way, and a median near 10
or a tenth names a unit, as it does for `WGT_VS_LENGTH`. Read together: both
length codes fail, a length unit (B11); `WGT_UNIT` fails, a weight unit (B6);
`LEN_UNIT_SCALE` alone, a length to another landmark (A12) or a reference
outvoted by a survey whose own lengths are wrong.

- **The reference comes from the whole release**, through `dr_con()`, never
  from `data`, so that a run on one survey is the whole-archive run filtered
  to it (decision 2); otherwise a survey report would compare a survey only
  with itself. Each survey has one vote and the unit's own survey is left out,
  so a survey that dominates a species cannot set its own reference. `pass` is
  `NA` where no other survey records the species. An external maximum length
  (FishBase, SeaLifeBase) is not used: juveniles sit far below one, so it
  catches lengths too long but not too short.
- **The weight codes apply only where the species' relation is fitted from the
  archive's own age data** (`lw_source` `ca_fit`), and are `NA` elsewhere. A
  borrowed relation is not biased, but it scatters too widely to judge a
  weight.
- **The weight comparison is `.dr_check_weights()`'s**, aggregated to the
  submission, so both checks test the same haul-species and the comparison is
  written once.
- **`WGT_UNIT` reports a factor, and nothing applies it.** In `qc_flag`
  (phase 5) it lets an analyst correct a biomass series with one
  multiplication while the reported weight stays as submitted. The IBTSWG's
  report on its 2024 meeting raises the same: keep the original catch weight,
  with any corrected value in a field of its own, so that a correction can be
  redone.

Its unit is wider than a haul, but it takes the hauls as `data` like the other
haul checks (decision 1): the submissions tested are those of the hauls passed
in. It is built, and its defaults were set on the archive (`DEVLOG.md`,
2026-12-17): `ratio` 5, between the sizes surveys of young fish catch and a
factor of ten; `tol` 0.15; `share` 0.5; `min_hauls` 3. Through the power 1/b a
hundredfold weight moves `LEN_UNIT_WEIGHT` by about 4.6, so the codes are read
together rather than `LEN_UNIT_WEIGHT` alone. Its article entries are not yet
switched to it.

---

## 5. Order of work

**Phase 1 (built): the shape, on two checks that need no refactoring.**
`dr_check_weights()` and `dr_check_positions()`, `check_code.csv` with their
codes, `dr_summarise_checks()` and its `autoplot()`. Synthetic fixtures run
eager and lazy with identical results; the design rules in
`tests/testthat/test-design.R` cover the new verbs. B6 and B7 in the register
are to call the functions, with the rendered numbers unchanged, when the
drafts that do so move into the book. This phase proves
the output shape, the summary and the code table before the other checks
depend on them.

**Phase 2 (built): the simple record checks.** `dr_check_ranges()`,
`dr_check_links()`, `dr_check_keys()`, the B1, A11 and spread parts of
`dr_check_dependencies()`, `dr_check_coverage()` and `dr_check_taxa()`, and
`dr_check_units()`, which builds on phase 1's weight comparison. The register's
entries switch to the functions in the book.

**Phase 3: the count chain and the repeats.** First move the classification
out of `data-raw/DATASET_hl_flag.R` into an internal function, have the build
script call it, and confirm that the rebuilt `hl_flag` is identical, row for
row, to the published one. Only then build `dr_check_counts()`,
`dr_check_repeats()`, `dr_check_required()` and B2 on top of it. This is the
largest and riskiest step, which is why it is not first.

**Phase 4: the report template.** The successor of `reports/survey-report.qmd`:
parametrised by survey, quarter, years and species, it runs every check on that
selection, shows `dr_summarise_checks()` by kind, and adds the products a
report also carries (catch rates, length distributions, maps) from obus's
existing verbs. This is the T4.1 demonstration.

**Phase 5: the ratchet.** `PLAN-qc-checks.md` §7: a dated snapshot, and the
difference in `dr_summarise_checks()` between two releases. Publishing
`qc_flag` in the tables release belongs here.

**Phase 6: plausible lengths and look-alike identifications.** Two checks the
Fish atlas made by hand (§5.2.3) and the register has no entry for. Scoped on
the whole archive (`DEVLOG.md`, 2026-12-17); nothing is built.

`dr_check_lengths()` tests each length class of `HL_length` against three
references, because each catches what the others miss:

- `LEN_OVER_MAX`: longer than the species' maximum length in FishBase or
  SeaLifeBase by more than a margin (the atlas allowed 10%), and longer than
  the other survey-countries record. The second condition is the atlas's own
  practice: where several countries' distributions tail off past the published
  maximum, the maximum is wrong (its Norway pout). The maximum is matched to the
  length measured. FishBase gives standard or fork length for a large share of
  fish; these convert to total length through its own length-length relations
  where one exists, and are not tested where none does. Cephalopods are mantle
  length on both sides. A missing `LengthType` is read as total length for fish
  and mantle length for cephalopods; other invertebrates are tested only where
  they declare a type. The conversion is the one `length_type_conversion` needs
  once it is keyed on taxon (`TODO.md`). This code catches a whole series that
  is too long, which is how a misidentification shows: France's *Taurulus
  bubalis* in NS-IBTS, the atlas's case, is still among the largest.
- `LEN_OVER_REGION`: longer than the species' maximum in its region, taken from
  the archive as a consensus of the upper percentiles of the other
  survey-countries fishing there. The unit's own is left out, as
  `dr_check_units()` leaves out the unit's survey. Maximum size changes with
  latitude within a species, often by more than the atlas's margin, so a global
  maximum passes a length that is impossible further south. FishBase's maxima
  by locality cover too few species to serve.
- `LEN_GAP`: above the end of the survey's own continuous length distribution,
  Allison and Ellis's rule. The end is the last class before two empty 1 cm
  classes, which reproduces most of their NS-IBTS thresholds. It catches the
  isolated value well inside every maximum. It cannot see a systematic
  misidentification, whose distribution is continuous. A species needs enough
  length classes to have a gap, so the rare species, where misidentifications
  sit, go untested.

What the length check does not do:

- **No asymptotic length** (`Loo`, L∞). It is a growth model's mean, below the
  largest fish by construction, so it flags real large fish.
- **No lower bound.** A gap below the distribution is mostly real juveniles in
  the nursery surveys, and fish under the atlas's 2 cm minimum are too few to
  move anything.
- **Read with `dr_check_units()`.** Most lengths beyond the maximum are in
  submissions the unit codes fail (B11, A12); there it is the unit that is
  wrong, not the fish.
- **Can-Mar declares standard length** on nearly all its fish, against
  FishBase's total length, so it goes almost untested. Whether it measures
  standard length is a question for the survey.

The look-alike check lives in `dr_check_taxa()` and runs on a curated list of
look-alike groups. The list starts from the atlas's Table 5.1 (the species it
combined), extended with groups the atlas did not need (red mullets, sea
scorpions, dragonets, sandeels, pipefish, squids, …). A comparison across a
whole family finds mostly habitat differences, so the list is the check, and
one the analyst can use as well. Two codes:

- `TAX_LOOKALIKE`: a country reports one species of a group where the
  neighbours in the same rectangles, quarter and five-year window report
  another. Neighbours come from any survey, which reaches the single-country
  surveys. At the edges of the area (the Iberian and deep-water surveys,
  Can-Mar) few rectangles are shared, and little is testable. It finds both of
  the atlas's cases, which are still in the archive.
- `TAX_SWITCH`: within one survey, country and quarter, the group's dominant
  species gives way to another between two windows, and the first is no longer
  reported. It needs no neighbour, so it works in every survey. The clearest
  case is current: the Dutch *Alloteuthis* in three surveys at once, from 2025.

Read by species, the same comparison says which species series are one
country's identifications. For fish they are few, and mostly look-alikes. For
invertebrates the same pattern is recording scope (one country recording the
benthos), a different thing, which the book covers.

**Phase 7: corrections, applied by the user (§6).** One verb over the codes
already built first; it does not wait for phase 6. Its first decision is open
question 2.

**Out of scope.** Checks on a single exchange file before upload, which needs
opus to stage one file under the archive's names; vocabulary checks, which
DATSU runs (`PLAN-qc-checks.md` §3.1); and the geospatial family (§3.9), which
needs layers obus does not carry.

---

## 6. Corrections, applied by the user

A check reports and never repairs (§7), and the published tables never change.
But a check that knows what is wrong often knows the correction too.
`WGT_UNIT` reports the factor (§4), and `CNT_LEN_DUP` already says to prefer
the reported total. The atlas corrected rather than deleted: deleting the
French sea scorpions would also have deleted the bullrout among them. Every code
in `check_code.csv` and `hl_flag_code.csv`, the weight codes included, falls
into one class:

| class | what the user applies | codes |
|---|---|---|
| rescale | the factor the check reports | `WGT_UNIT` (B6); `LEN_UNIT_SCALE` read with `LEN_UNIT_WEIGHT` (B11); `DEP_FACTOR_BELOW_1`, the reciprocal where the category's own totals show one. `LEN_UNIT_SCALE` alone is another landmark (A12), a conversion with no published factor |
| choose a route | the submitted total over the length route, or the weight the lengths predict over the reported one | `CNT_RAISE_LOST`, `CNT_LEN_DUP`, `CNT_SF_RESET` (the submitted total); `CNT_C_SUBFACTOR_CONFLICT` (the reading that reproduces `TotalNumber`, B2); `WGT_VS_LENGTH` (the predicted weight) |
| deduplicate | one copy | `KEY_HL_DUP` (B4), `KEY_HL_LENGTHTYPE` (A9); `WGT_CAT_REPEAT_R`, where whether the repeat is one weight is unresolved |
| leave out | the unit leaves the product, or the value becomes `NA` | `COV_NO_RECORDS` (its hauls would otherwise be zeros), `TAX_IMPLAUSIBLE`, `LNK_HL_NO_HAUL`, `POS_END_COPIED`, `RNG_OUT`, `RNG_PLACEHOLDER`, `DEP_WING_DOOR`; the phase 6 length codes, or a cap at the maximum, as the MSS range check for OSPAR does |
| reassign the taxon | pooling to the look-alike group or to the rank left unresolved; or moving a run to the species an errata table names | `TAX_UNRESOLVED`; phase 6's `TAX_LOOKALIKE` and `TAX_SWITCH` |
| impute (inferential) | a value nobody measured: a length distribution borrowed from neighbouring hauls (the atlas's Box 5.1), a factor of 1 ({DATRAS}'s assumption), a weight predicted from lengths, a towed distance from speed and duration, a maturity scale from the code's form, a pooled taxon split in proportion | `CNT_NO_LENGTH`, `COV_NO_LENGTHS`, `CNT_SF_MISSING`, `WGT_NONE`, `POS_END_MISSING`, `DEP_MATURITY_NO_SCALE`; the split, for the taxon codes |
| none | — | the intrinsic codes (`CNT_ARITH`, `CNT_SMALL_SYM`, `CNT_C_SMALL`); properties obus already handles, or that are the format as documented (`CNT_C_SUBSAMPLE_HIDDEN`, `WGT_CAT_REPEAT_P`, `REC_DUR_NONPOS`, `REC_DATATYPE_INVALID`, `LNK_CA_NO_HAUL`); and, with no default, the unexplained codes (`CNT_LEN_HIGH`, `CNT_DIRECTIONAL`, `CNT_OTHER`, `CNT_SF_UNRECONCILED`), where nothing says which side is wrong |

How it works:

- **The submitted value stays; the corrected one sits beside it**, as
  `<column>_corrected`, with the codes applied in a column of their own. A
  correction can then be undone and redone, as the IBTSWG asked in 2024 (§4).
- **The check proposes; the user applies.** Where a correction can be
  computed, the check's result carries it: a factor, a route, a target taxon.
  `check_code.csv` gains a `correction` column naming the class, with its
  evidence. One verb, provisionally `dr_correct(data, checks, codes = )`,
  applies only the codes the caller names. It joins on the check's unit key,
  and returns the same lazily and in memory.
- **The order is fixed:** units, then duplicates, routes, taxa and lengths. A
  length tested before its unit is fixed fails for the wrong reason.
- **Inference is a second opt-in.** Imputing and splitting create values nobody
  measured. Like `coarse = "spread"`, they are asked for separately, and a
  summary of corrected data carries the share corrected, as it carries
  `share_spread`.
- **A reassignment is a judgment about someone else's data.** So it comes from
  a curated errata table (survey, country, years, from, to, evidence), never
  from the check alone. Pooling to the look-alike group is the safe default: it
  loses only a distinction the data did not reliably make.

---

## 7. Rules for every phase

- **No check edits or drops a row** (`PLAN-qc-checks.md` §1). A check reports;
  a correction is the user's, through its own verb (§6).
- **Report by `kind`.** The documented conventions in data-issues §D are
  `property` and stay out of a report's headline.
- **Once a function exists, the article calls it.** A check written twice is
  the drift this plan exists to remove.
- **Every check says which product it moves** (`affects`), so a report can be
  ordered by what matters rather than by how many records fail.

---

## 8. Open questions

1. **Where the report template lives:** obus `reports/`, the book, or the IMBUS
   repository. It is a demonstration for T4.1; the deliverable itself (D4.1)
   is DTU's.
2. **Where the checks go after IMBUS.** D5.3 names ICES's DATRAS R library,
   which today is an access package; D4.1 is DTU's exploration package, not
   named. Whether routine checks belong with access (ICES) or with analysis
   (DTU) is for WP4 and WP5 to settle, best before phase 3, because it decides
   the field names and whether the input is plain tables or a `datras_raw`
   object. It also decides whether the correction verb (§6) belongs in obus at
   all.
3. **Where a species' maximum length lives.** `length_weight` already reads
   FishBase and SeaLifeBase at one row per `Valid_Aphia`, so the maximum, its
   length type and its source fit there. The regional maximum is computed from
   the archive, and belongs with the check.
4. **The region** for `LEN_OVER_REGION`: an ICES ecoregion, a band of latitude,
   or the survey.
5. **Who curates the look-alike list and the errata.** Both are judgments
   about other people's identifications. The atlas's authors and the survey
   groups are where such judgments were made before.
