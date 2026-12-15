# Haul x species catch summary from HH and HL

One row per `.id` \\\times\\ `Valid_Aphia` \\\times\\ `SpeciesValidity`
– every species recorded in `hl` for that haul, whether or not it was
individually measured (unlike
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md),
which covers only the length-measured subset).
`n_totalnumber`/`n_totalnumber_hour` come from the recorded
`TotalNumber`, present regardless of length data and so the one
universal per-species haul total, rather than being reconstructed by
summing
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)'s
length classes. The name says so on purpose:
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)'s
`n_haul` is the same conceptual quantity arrived at the other way –
raising the measured length frequencies – and the two do not always
agree (see below). Calling both `n_haul` invited exactly that confusion.
`w_haul`/`w_hour` keep their names because `SpeciesCategoryWeight` is
their only possible source; there is no length-derived weight in obus to
confuse them with.

## Usage

``` r
dr_hl_summary(hh, hl, species = NULL, haulval = NULL)
```

## Arguments

- hh:

  DATRAS HH table with `.id` present (see
  [`dr_add_id`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)).
  Required: `.id`, `Survey`, `Year`, `Quarter`, `DataType`,
  `HaulDuration`. Optional: `HaulValidity`, used when `haulval` is set.

- hl:

  DATRAS HL table with `.id` present. Required: `.id`, `Valid_Aphia`,
  `SpeciesSex`, `SpeciesCategory`, `SpeciesValidity`, `TotalNumber`,
  `SpeciesCategoryWeight`, `NumberAtLength`, `LengthClass` (the last two
  only for `n_measured`).

- species:

  Species lookup with `Valid_Aphia`, `latin`, `species`, `rank`.
  Defaults to `dr_con("species")`.

- haulval:

  Character vector of `HaulValidity` codes to retain. `NULL` keeps all
  hauls.

## Value

A lazy table, one row per `.id` \\\times\\ `Valid_Aphia` \\\times\\
`SpeciesValidity` (see Details): `.id`, `Survey`, `Year`, `Quarter`,
`Valid_Aphia`, `latin`, `species`, `rank`, `n_totalnumber`,
`n_totalnumber_hour`, `n_haul`, `w_haul`, `w_hour`, `n_measured`,
`p_females`, `SpeciesValidity`.

## Details

`n_measured` is the raw, un-raised count of individuals actually run
through calipers (\\\Sigma\\`NumberAtLength` before any
`DataType`/`SubsamplingFactor` raising), and `0` for a species with no
length data at all. It is a genuinely different quantity from
`n_totalnumber`: for a subsampled catch the two diverge on purpose –
`n_totalnumber` is the reported whole-haul total, `n_measured` is how
many fish were actually put through calipers. It is `NA`, not `0`, when
`DataType == "C"`: ICES instructs that convention to report `HLNoAtLngt`
already adjusted to one hour (DATRAS FAQ, *DataType C* block), so
summing it yields a rate and not a count, and `0` is reserved for
species genuinely never measured. The information is not necessarily
gone – see
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
for the subsampling trace that often survives in HL's
`SubsampledNumber`.

**Both routes are carried here.** `n_totalnumber` is the reported total;
`n_haul` is the same quantity reconstructed by raising the length
frequencies – identical to summing
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)'s
own `n_haul` to this grain, and `NA` where the species has no length
data or its raising factor is unknown. Their difference is the
disagreement described below, available as a subtraction rather than a
grouped join (a naive
[`left_join()`](https://dplyr.tidyverse.org/reference/mutate-joins.html)
to
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
fans out and silently multiplies).

`n_totalnumber` here and the length-class sum from
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
describe the same underlying count *when the source submission is
internally consistent* – a cross-check worth running, not a guarantee.
Measured archive-wide on the retired implementation of this table
(1,920,932 groups), 3.5% still disagreed meaningfully, concentrated in
particular surveys rather than spread evenly. Most of the rest is either
intrinsic to `DataType == "C"` (an independently reported catch rate
need not match a raised length-frequency sum exactly) or rounding noise
from a non-integer `SubsamplingFactor`.

Unlike
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md),
this table does *not* carry `SpeciesSex` as a grain dimension. That
asymmetry is deliberate and empirically grounded. Verified full-archive
across 212,497 haul x species groups reporting more than one sex,
`TotalNumber` genuinely varies by sex for 66% of them and is a
species-level placeholder repeated identically across every sex sub-row
for the other 34% – and per-sex arithmetic reconciliation can tell those
apart. `SpeciesCategoryWeight` has no analogous check, and its
repeats-vs-varies pattern tracks `TotalNumber`'s only about half the
time. Splitting this table by `SpeciesSex` would therefore silently
misrepresent `w_haul`/`w_hour` for an unknown share of species with no
per-row way to flag which. Sex-specific *counts* stay recoverable by
aggregating
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md);
sex-specific *weight* is not recoverable in general – a property of the
source data, not a gap in obus.

**The grain is `.id` \\\times\\ `Valid_Aphia` \\\times\\
`SpeciesValidity`, and that is correct, not a defect.**
`SpeciesValidity` is a *record type* field – it says what kind of data
is present for a species in a haul, not whether the haul is valid – and
the HL format deliberately allows more than one record type per species
per haul. ICES's own documentation is explicit that this is intentional,
and that "if you aggregate over `.id` x `Valid_Aphia` without also
grouping on `SpeciesValidity`, rows from different record types will be
silently mixed together." The typical case is a full length-frequency
series (`"1"`) alongside a supplementary presence marker (`"5"`) or a
count-only row (`"4"`) carrying the same `TotalNumber` again.

Measured over the whole archive (2026-09-09): 1,219 of 2,290,235 groups
(0.05%) carry more than one record type, the commonest pairs being
`{1,5}` (539 groups) and `{4,7}` (276) – matching ICES's own reported
pattern independently. Filtering to a single `SpeciesValidity` makes
`.id` \\\times\\ `Valid_Aphia` exactly unique, and that holds within
*every* one of the eight codes the table carries, not merely the common
ones (verified: 0 duplicates at `"0"`, `"1"`, `"2"`, `"4"`, `"5"`,
`"6"`, `"7"` and `"10"`). Reducing to `.id` \\\times\\ `Valid_Aphia`
therefore takes a rule per column. `n_haul` and `n_measured` come from
the length rows, which are never repeated between records, so they are
summed. The submitted totals (`n_totalnumber`, `n_totalnumber_hour`,
`w_haul`, `w_hour`) almost always repeat one species total on every
record, so summing them double-counts: a repeated total is taken once,
which is what
[`dr_add_catch`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
does. **Do not filter to `"1"` instead** – it is a record type rather
than a quality flag, so filtering discards real records: 464,858 of
2,291,457 `HL_summary` records (20.3\\ 691,163 of 14,001,605 rows
covering 37,302,307 fish (measured 2026-09-17). Can-Mar is the only
survey putting real length data on validity-`5` rows, so a blanket
filter deletes one survey's measurements outright.

Where `HaulDuration` is 0 or negative, `n_totalnumber_hour`/`w_hour` are
`NA` rather than `Inf`; and for `DataType == "C"` – which reports rates
directly, and is 200 of the 217 zero-duration hauls – it is
`n_totalnumber`/`w_haul` that go `NA` instead of a misleading `0`.

**Can-Mar is the documented exception**: it puts real
`LengthClass`/`NumberAtLength` data on `"5"` rows, so filtering to `"1"`
there discards genuine length data for a substantial share of its
groups. Treat Can-Mar separately.

## See also

[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md),
[`dr_add_id`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
