# Count the hauls

How many hauls are there, by whatever you group by? With two grouping
columns, `Year` and `Survey`, it is the picture of what data exist.

## Usage

``` r
dr_summarise_hauls(data, ...)
```

## Arguments

- data:

  Hauls: one row per haul, with `.id` (see
  [`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md));
  lazy or in memory. Usually `dr_con("HH")`, optionally filtered.

- ...:

  Columns (or expressions of columns, as in
  [`dplyr::count()`](https://dplyr.tidyverse.org/reference/count.html))
  to group by. By convention the first is the x-axis when the result is
  drawn with
  [`ggplot2::autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
  and the second the y-axis.

## Value

A tibble with the grouping columns and `n_hauls`.

## See also

[`dr_summarise_occurrence()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_occurrence.md),
[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md)

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |> dr_summarise_hauls(Year, Survey)
} # }
```
