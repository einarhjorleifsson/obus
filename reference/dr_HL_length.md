# Length-frequency catch table from HH and HL

One row per `.id` \\\times\\ `Valid_Aphia` \\\times\\ `length_mm`
\\\times\\ `accuracy` \\\times\\ `LengthType` \\\times\\ `SpeciesSex`
\\\times\\ `DevelopmentStage` \\\times\\ `SpeciesValidity` – only for
species that were actually run through calipers (records with
`LengthClass` present). A haul's bulk-counted or bulk-weighed species
have no row here at all, not a zero-length placeholder, since "count at
length" is not a meaningful description of a record that was never
length-measured. See
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
for the full per-haul species roster, including those species.

## Usage

``` r
dr_hl_length(hh, hl, species = NULL, haulval = NULL)
```

## Arguments

- hh:

  DATRAS HH table with `.id` present (see
  [`dr_add_id`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)).
  Required: `.id`, `Survey`, `Year`, `Quarter`, `DataType`,
  `HaulDuration`. Optional: `HaulValidity`, used when `haulval` is set.

- hl:

  DATRAS HL table with `.id` present. Required: `.id`, `Valid_Aphia`,
  `NumberAtLength`, `LengthClass`, `LengthCode`, `LengthType`,
  `SubsamplingFactor`, `SpeciesSex`, `SpeciesValidity`.

- species:

  Species lookup with `Valid_Aphia`, `latin`, `species`, `rank`.
  Defaults to `dr_con("species")`.

- haulval:

  Character vector of `HaulValidity` codes to retain. `NULL` keeps all
  hauls.

## Value

A lazy table, one row per `.id` \\\times\\ `Valid_Aphia` \\\times\\
`length_mm` \\\times\\ `accuracy` \\\times\\ `LengthType` \\\times\\
`SpeciesSex` \\\times\\ `DevelopmentStage` \\\times\\ `SpeciesValidity`
(see Details): `.id`, `Survey`, `Year`, `Quarter`, `Valid_Aphia`,
`latin`, `species`, `rank`, `length_mm`, `length_cm`, `accuracy`,
`LengthType`, `SpeciesSex`, `DevelopmentStage`, `n_haul`, `n_hour`,
`n_measured`, `SpeciesValidity`.

Where `HaulDuration` is 0 or negative (219 hauls archive-wide), `n_hour`
is `NA` rather than `Inf` – an hourly rate is undefined with no time
fished. `DataType == "C"` is the exception: it reports a rate directly,
so there `n_hour` survives and `n_haul` is `NA` instead.

## Details

`SpeciesSex` is carried as its own column rather than collapsed to a
`p_females` ratio. That is safe here and not in
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md):
`NumberAtLength` is a genuine per-sex-per-length count, and – verified
full-archive – unlike `TotalNumber` it never repeats a placeholder value
across sex sub-rows. The raw code is kept as reported (`"F"`, `"M"`,
`"U"`, `"B"`, or `NA`): `"B"` (berried, egg-bearing) is not pre-merged
into `"F"`, and `"U"` (assessed, undetermined) stays distinct from `NA`
(never assessed). The female proportion that
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
publishes as `p_females` is one aggregation away, by grouping
`SpeciesSex` out, e.g.
`summarise(p_females = sum(n_haul[SpeciesSex %in% c("F","B")]) /`
`sum(n_haul[SpeciesSex %in% c("F","M","B")]))`.

`LengthType`, `DevelopmentStage`, `accuracy` and `SpeciesValidity` are
part of the grain, not carried attributes. ICES's own field descriptions
define an HL record by the combination *haul, species, sex, devstage and
subsampling category*, so one haul can measure the same species and
length under two measurement conventions, or as both egg-bearing and
unstaged, and each is its own real count that must not be summed away;
`accuracy` follows `LengthCode`, and a 1-cm and a 5-cm series for one
species in one haul are different observations.

At the key above the table is exactly unique – verified over all
14,001,605 rows, 0 duplicated groups – and dropping any one dimension
breaks that, so sum `n_haul` rather than assuming one row. Measured
archive-wide (2026-09-08), duplicated groups introduced by leaving one
dimension out:

|                       |                       |
|-----------------------|-----------------------|
| **Dimension dropped** | **Duplicated groups** |
| `SpeciesSex`          | 741,219               |
| `DevelopmentStage`    | 5,476                 |
| `LengthType`          | 3,909                 |
| `accuracy`            | 15                    |
| `SpeciesValidity`     | 15                    |

`length_cm` is `length_mm / 10` throughout, so it is carried for
convenience and adds nothing to the key.

**Both the raised and the un-raised count are carried.** `n_haul` is the
raised whole-haul count (`NumberAtLength` \\\times\\
`SubsamplingFactor`); `n_measured` is \\\Sigma\\`NumberAtLength` exactly
as submitted, before any raising – how many fish actually went through
the calipers at this length. It is the same quantity
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
carries under the same name, one grain finer, and summing it to that
table's grain reproduces that column.

**It is not recoverable from `n_haul`**, which is why it is a column
rather than a note. `SubsamplingFactor` is not part of this table's
grain, so one output row can aggregate several raw HL rows raised by
*different* factors – measured archive-wide (2026-09-03), 44,215 rows
are built from more than one raw row and 42,089 of those span more than
one distinct `SubsamplingFactor`. On those rows no single divisor
recovers the submitted count. Where both are known, the two differ on
2,044,217 of 9,325,606 rows (21.9%), which is simply how much of the
archive was subsampled.

`n_measured` is `NA` – not `0` – where `DataType == "C"`, following
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md):
ICES instructs a `"C"` submission to report `HLNoAtLngt` "adjusted to
one hour of catching", with `TotalNo = Sum(HLNoAtLngt)` (DATRAS FAQ,
*DataType C* block), so the summed column is a rate and no measured
count exists *at this grain*. That is 4,651,701 of 14,001,605 rows
(33.2%), verified to be exactly the `"C"` rows and no others. Unlike in
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
there is no `0` case here: a species with no length data has no row in
this table at all.

**That is a statement about this grain, not about the archive.** A
category-grain trace often survives in HL's own `SubsampledNumber`
(ICES's `NoMeas`), which the same FAQ block makes optional for `"C"`
("or report -9"). It is absent on 31.8 percent of `"C"` rows; where
present, 104,019 of 421,813 haul x species x sex x category groups (24.7
percent) report fewer measured fish than the back-computed catch –
on-board subsampling that the submitter raised away, with `SubFactor`
reported as the mandated 1. Those records carry
`"CNT_C_SUBSAMPLE_HIDDEN"` in `dr_con("hl_flag")`.

## See also

[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md),
[`dr_add_id`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
