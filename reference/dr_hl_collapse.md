# Collapse dimensions out of the length-frequency catch table

[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
publishes at the finest grain DATRAS supports: one row per `.id`
\\\times\\ `Valid_Aphia` \\\times\\ `length_mm` \\\times\\ `accuracy`
\\\times\\ `LengthType` \\\times\\ `SpeciesSex` \\\times\\
`DevelopmentStage` \\\times\\ `SpeciesValidity`. Every comparable
project sums at least two of those away – ICES's own CPUEL drops sex,
development stage and record type; Marine Scotland's `9_Baseline_Bio_DP`
drops sex and stage; FishGlob drops those plus length – so anyone
arriving from one of them needs the reduction. You can collapse down and
never back up, which is why obus publishes fine and reduces on request
rather than the other way round.

## Usage

``` r
dr_hl_collapse(data, collapse, check = TRUE, x = lifecycle::deprecated())
```

## Arguments

- data:

  A
  [`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
  table – lazy (e.g. `dr_con("HL_length")`) or collected. Any column
  that is neither named in `collapse` nor a measure becomes part of the
  output grain, so columns added upstream are retained rather than
  silently summed over.

- collapse:

  Character vector of dimensions to sum away. Allowed: `"SpeciesSex"`,
  `"DevelopmentStage"`, `"SpeciesValidity"`, and – subject to the mixing
  check – `"accuracy"`, `"LengthType"`.

- check:

  Run the mixing check for `accuracy`/`LengthType`. Ignored when neither
  is being collapsed.

- x:

  Deprecated; use `data`.

## Value

`data` with the named dimensions removed and
`n_haul`/`n_hour`/`n_measured` summed over them, lazy if `data` was
lazy. Column order is preserved.

## Details

This is a verb on the table rather than an argument on the builder
because the builder is the minority path: `dr_con("HL_length")` returns
the same 18 columns as
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
and is how the table is actually read. It takes either a lazy table or a
collected data frame, and on the lazy path the aggregation pushes to the
server.

**What it is actually for is the guards**, which a hand-rolled
`group_by() |> summarise(sum())` silently loses:

- **The all-`NA` divergence.** `sum(x, na.rm = TRUE)` over a group with
  nothing in it is `0` in R and `NULL` in SQL, so a group whose raising
  is genuinely unknown comes back as a confident zero on the eager path.
  Each measure carries its own non-`NA` counter and is restored to `NA`
  where that counter is zero.

- **The `DataType == "C"` rule for `n_measured`.** That convention
  reports an hourly rate rather than a count, so
  [`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
  sets `n_measured` to `NA` on those rows. `HL_length` does not carry
  `DataType`, but it does not need to: `DataType` is haul-level and
  `.id` is never collapsed, so every row of a group shares it and the
  all-`NA` guard above reproduces the rule exactly. A group is all-`NA`
  or none.

**`accuracy` and `LengthType` are collapsed only where the data does not
mix them.** Two records at `length_mm == 150` measured to 1 cm and to 5
cm are different bins, and `LengthType` mixes total against standard
length; summing across either invents a count for a bin nobody measured.
`{DATRAS}`'s
[`addSpectrum()`](https://rdrr.io/pkg/DATRAS/man/DATRAS-internal.html)
collapses a mixed `LngtCode` to the coarsest with only a warning – obus
errors instead, and names the groups. This is rare rather than
theoretical: over the full archive, collapsing to `.id` \\\times\\
`Valid_Aphia` \\\times\\ `length_mm` yields 13,214,965 groups of which
18 mix `accuracy` and 4,051 mix `LengthType` (0.031\\ 2026-09-17). The
check costs a full scan and runs only when one of these two is named in
`collapse`; set `check = FALSE` to skip it, which is a claim that you
have established homogeneity some other way.

**`SpeciesValidity` collapses, but say so deliberately.** It is tempting
to read it as a quality flag and filter to `1`; it is not one. It is a
*record type*, and DATRAS allows several per species per haul – lengths
on one row, a total-only count on another – so filtering discards real
records rather than bad ones. Summing across it is the right operation
for a total; naming it in `collapse` is what makes that deliberate
rather than accidental. It is also very nearly free: dropping it merges
only 15 groups archive-wide. One caveat to carry: Can-Mar puts real
length data on validity-`5` rows where every other survey does not.

**It does not reproduce
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md).**
That table's totals come from the submitted `TotalNumber`; summing
length rows is a different quantity arrived at the other way, and the
gap between the two is a finding rather than an error. `length_mm` is
therefore not collapsible here.

## See also

[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md),
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md)

## Examples

``` r
if (FALSE) { # \dontrun{
# obus's eight identifying fields reduced to CPUEL's three
# (.id x Valid_Aphia x length_mm). Scoped to one survey, because the
# archive as a whole mixes LengthType on 4,051 groups and the check --
# correctly -- refuses it.
dr_con("HL_length") |>
  dplyr::filter(Survey == "NS-IBTS", Year == 2022, Quarter == 1L) |>
  dr_hl_collapse(c("SpeciesSex", "DevelopmentStage", "SpeciesValidity",
                   "accuracy", "LengthType"))
} # }
```
