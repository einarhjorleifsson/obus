# Connect to a derived DATRAS parquet table

Opens a lazy DuckDB connection to one of the tables obus builds from the
raw archive and publishes alongside it. Nothing downloads until
[`collect`](https://dplyr.tidyverse.org/reference/compute.html);
`{dplyr}` verbs push down to SQL.

## Usage

``` r
dr_con(table, path = DR_WEB, quiet = TRUE, type = lifecycle::deprecated())
```

## Arguments

- table:

  One of:

  `"HH"`, `"HL"`, `"CA"`

  :   The raw exchange table with `.id` added and **nothing else
      changed** – same rows, same columns, opus's field names, sentinels
      untouched. Identical to
      [`dr_con_raw`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md)'s
      version but for that one column, so a join between any two of them
      needs no
      [`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
      call and no eight-field concatenation over 14.4M HL rows. `.id` is
      not a guarantee of a matching haul, though. Every HL row matches
      an HH haul (verified: 0 orphans), but **305,976 CA rows do not**,
      which is 5.13% of the table. 305,276 of those have both
      `StationName` and `HaulNumber` missing, so their `.id` ends
      `":NA:NA"` and identifies no haul. That is a property of the
      submissions, not of `.id`; an `inner_join` to HH silently drops
      them, so check with
      [`anti_join`](https://dplyr.tidyverse.org/reference/filter-joins.html)
      first if it matters. See
      [`dr_add_id`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md).

  `"species"`

  :   WoRMS lookup: `Valid_Aphia`, `latin`, `species` (English common
      name), `rank`, the higher classification, and WoRMS
      `status`/`worms_aphia`.

  `"HL_length"`

  :   One row per `.id` x `Valid_Aphia` x `length_mm` x `accuracy` x
      `LengthType` x `SpeciesSex` x `DevelopmentStage` x
      `SpeciesValidity` – all eight of them. Every shorter key fans out:
      all 15 subsets were measured (2026-09-09), and the four-field
      `.id` x `Valid_Aphia` x `length_mm` x `SpeciesSex` duplicates
      9,581 of 14,001,605 rows. The near misses are the real trap, since
      they survive a spot check and still double-count: dropping
      `SpeciesValidity` alone leaves 15 duplicated rows, and dropping
      `accuracy` alone leaves 15. See
      [`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md).

  `"HL_summary"`

  :   One row per `.id` x `Valid_Aphia` x `SpeciesValidity`. The third
      field is part of the key, not a carried attribute: HL deliberately
      allows more than one record type per species per haul, so 1,219 of
      the 2,290,235 `.id` x `Valid_Aphia` groups carry two or more
      (measured 2026-09-09). Aggregating over it needs a rule per
      column: the length-derived `n_haul` is summed, but a submitted
      total (`n_totalnumber`, `w_haul` and their per-hour forms) is
      almost always repeated on every record and is taken once, as
      [`dr_add_catch`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
      does. Filtering to `"1"` instead would discard 20.3\\ See
      [`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md).

  `"hl_flag"`

  :   One row per `.id` x `Valid_Aphia` x `code`, for records carrying a
      flag. Long, so a record with several flags has several rows. Joins
      onto `"HL_summary"` directly, and onto `"HL_length"` as a property
      of the haul x species group.

  `"hl_flag_code"`

  :   The flag lookup: `code`, `kind`, `affects`, `label`, `meaning`,
      `evidence`. `kind` is the one to filter on – `"intrinsic"` and
      `"property"` records are not defects.

  `"length_weight"`

  :   Length-weight coefficients, one row per `Valid_Aphia`: `a`, `b`,
      the `lw_source` provenance label, the `ca_fit` metadata (`n_ca`,
      `r2`, `sigma`) and `length_bearing`. Kept out of `"species"`
      despite the shared grain: it is obus's own modelled inference
      rather than WoRMS fact, and it rebuilds against different
      (FishBase/SeaLifeBase) remotes. See
      [`dr_add_predicted_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md).

  `"length_type_conversion"`

  :   Non-Total-Length landmark to Total Length, for the few species
      DATRAS measures otherwise: `Valid_Aphia`, `from_type`,
      `intercept`, `slope`, `source`. See
      [`dr_add_length_tl`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_tl.md).

- path:

  Location of the parquet directory, local or remote. Trailing slashes
  are stripped; `~` is expanded for local paths. Defaults to the
  `tables-v2026.12` release of
  <https://github.com/einarhjorleifsson/mimisbrunnur>.

- quiet:

  Logical. If `FALSE`, report what was connected to.

- type:

  Deprecated; use `table`.

## Value

A lazy `tbl`. Pipe `{dplyr}` verbs and call
[`collect`](https://dplyr.tidyverse.org/reference/compute.html).

## Details

**Two layers, and which one to reach for.** `HH`, `HL` and `CA` are the
*record* layer: the exchange tables exactly as opus staged them, plus
`.id`. Nothing is aggregated and nothing is dropped. `HL_length` and
`HL_summary` are the *analysis* layer, derived from HL. They are not
redundant with it, and the difference matters.

The analysis layer is **faithful**. Verified archive-wide (2026-09-03),
`HL_length`'s `n_haul` reproduces the DATRAS R package's own `Count`
across all species and surveys – 13,214,965 haul x species x length
cells, 0 disagreeing by half a fish or more, max gap 2.9e-11, and no
cell present in one and missing from the other. The single divergence is
23,856 cells (0.18 percent) where `SubsamplingFactor` was never
submitted: DATRAS assumes 1, obus returns `NA`. See
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md).

The analysis layer is **not lossless**. 13,957,390 of 14,001,605
`HL_length` rows (99.68 percent) come from exactly one raw HL row, but
44,215 aggregate several – and there `SubsamplingFactor` (42,089 rows)
and `SpeciesCategory` (43,989 rows) are collapsed away. Absent at this
grain too: `SubsampledNumber`, `SubsampleWeight`, `SpeciesCodeType`,
per-category `SpeciesCategoryWeight` (`w_haul` is summed to the
species), and sex-specific weight, which is not recoverable in general –
a property of the source data, not of the split. See
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md).

So: length spectra, numbers and biomass per haul, CPUE, stratified
indices, species composition – the analysis layer is a complete
substitute for raw HL, demonstrated by running the DATRAS/DATRASextra
downstream stack on it unmodified (`data-raw/CHECK_datras_adapter.R`).
Subsampling QC, anything keyed on `SpeciesCategory`, per-category
weights, provenance, or rebuilding an exchange file – use the record
layer.

## See also

[`dr_con_raw`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md)
for the raw exchange tables these are built from.

## Examples

``` r
if (FALSE) { # \dontrun{
  dr_con("HL_summary") |>
    dplyr::filter(Survey == "NS-IBTS", Year == 2022) |>
    dplyr::collect()

  # local build output
  dr_con("species", path = "data-raw/to_https")
} # }
```
