# Check dependencies between the fields of a record

Rules that tie one field to another within a record, a different rule
for each table:

## Usage

``` r
dr_check_dependencies(data)
```

## Arguments

- data:

  Records of one table, lazy or in memory: usually `dr_con("HH")`,
  `dr_con("HL")` or `dr_con("CA")`, optionally filtered. Which table it
  is is read from its columns. Needs `.id`, `Survey`, `Year`, `Quarter`,
  `Country`, `Valid_Aphia` (HL and CA), and the fields its rule reads.

## Value

A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia` (HL and
CA), `SpeciesCategory` (HL), `Survey`, `Year`, `Quarter`, `Country`,
`observed`, `threshold` and `pass`.

## Details

- HH, `DEP_WING_DOOR`: the wing spread is no wider than the door spread.
  The wings are inside the doors, so a wider wing spread is wrong, and
  so is swept area computed from either. One row per haul; `observed` is
  wing over door spread, `threshold` 1, and `pass` is `NA` unless both
  spreads are positive (a spread of 0 is a placeholder, which
  [`dr_check_ranges()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_ranges.md)
  reports).

- HL, `DEP_FACTOR_BELOW_1`: the `SubsamplingFactor` is at least 1. The
  factor raises a measured sub-sample to the whole catch, so below 1 it
  says the catch was smaller than the sample drawn from it, and the
  published catch comes out smaller than the number of fish measured.
  One row per haul, species and category; `observed` is the smallest
  factor, `threshold` 1, and `pass` is `NA` where no factor was
  submitted (entry B1 of the data-issues register, an appendix of the
  book that accompanies obus).

- CA, `DEP_MATURITY_NO_SCALE`: an `IndividualMaturity` code has its
  `MaturityScale`. Without it, which scale a code belongs to can only be
  inferred from the code's shape. One row per record; `observed` and
  `threshold` are `NA`, and `pass` is `NA` where no maturity was
  recorded (entry A11).

Whether a maturity code belongs to the scale it names is not tested:
that needs ICES's code list for each scale (the vocabulary
`MaturityStage`), which opus does not carry. The wing and door spread
rule is `{DATRASextra}`'s `check_outliers()`'s.

## See also

[`dr_check_ranges()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_ranges.md),
[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HL") |>
  dr_check_dependencies() |>
  dr_summarise_checks(Survey, Country) |>
  dplyr::filter(n_failed > 0)
} # }
```
