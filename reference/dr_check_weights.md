# Check catch weights against the weight their lengths predict

For each haul and species, the catch weight reported in `HL_summary`
against the weight its own length measurements in `HL_length` predict
through the species' length-weight relation. The two come from different
fields by different routes, so where they agree neither is likely to be
wrong, and the reference comes from outside the reported weights, so it
cannot side with an error that is the majority in a survey and quarter.

## Usage

``` r
dr_check_weights(data, ratio = 3)
```

## Arguments

- data:

  Hauls, lazy or in memory: usually `dr_con("HH")`, optionally filtered.
  Needs `.id`, `Survey`, `Year`, `Quarter` and `Country`.

- ratio:

  How far apart, as a factor either way, the two weights may be before a
  haul and species fails. Larger than 1.

## Value

A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia`,
`Survey`, `Year`, `Quarter`, `Country`, `observed`, `threshold` (the
`ratio`) and `pass`.

## Details

`observed` is predicted over reported weight, so a weight reported a
hundredfold too low shows as 100. `pass` is `FALSE` where it is more
than `ratio` either way. Summarised by survey, country, quarter and year
with
[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md),
a median near 10, 100 or 1000 names a unit error (entry B6 of the
data-issues register, an appendix of the book that accompanies obus).

The comparison is the one
[`dr_compare_length_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_compare_length_weight.md)
makes, on length-class midpoints: a haul and species is tested only
where both weights are positive, and not where `HL_summary` splits it
across `SpeciesValidity` codes, whose totals often repeat rather than
partition.

## See also

[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md),
[`dr_compare_length_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_compare_length_weight.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS") |>
  dr_check_weights() |>
  dr_summarise_checks(Year, Country)
} # }
```
