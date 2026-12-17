# Summarise checks: how many tested, how many failed, and the share

For each check and group, the number of units tested, the number that
failed, the share that failed, and the median of what was measured, with
each check's kind, what it affects and its label. This is the table a
routine report shows: a practice, by country and year, rather than a
list of records.

## Usage

``` r
dr_summarise_checks(data, ...)
```

## Arguments

- data:

  The result of a `dr_check_*()` function, lazy or in memory.

- ...:

  Columns to group by, as in
  [`dplyr::count()`](https://dplyr.tidyverse.org/reference/count.html):
  by convention the first is the x-axis when drawn with
  [`ggplot2::autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
  and the second the y-axis. With none, one row per check.

## Value

A tibble with `check`, the grouping columns, `n_tested`, `n_failed`,
`share`, `median_observed`, `threshold`, `kind`, `affects` and `label`.

## Details

A unit whose `pass` is `NA` was not tested (the check does not apply to
it) and is in neither count. A group where nothing was tested has a
`share` of `NA`, not zero. Checks run with different thresholds are kept
apart.

To summarise several checks at once, bind their results first: with
[`dplyr::bind_rows()`](https://dplyr.tidyverse.org/reference/bind_rows.html)
in memory, or
[`dplyr::union_all()`](https://dplyr.tidyverse.org/reference/setops.html)
on lazy tables, which fills the key columns one check has and another
lacks.

`kind` says what sort of thing a failure records, not how bad it is:
`property` is the format behaving as documented, `intrinsic` arithmetic
that cannot come out exact, `suspect` a recognisable defect, and
`unexplained` a disagreement with no established cause.

## See also

[`dr_check_positions()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_positions.md),
[`dr_check_weights()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_weights.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(Survey == "BITS") |>
  dr_check_positions() |>
  dr_summarise_checks(Year, Country) |>
  autoplot()
} # }
```
