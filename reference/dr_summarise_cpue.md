# Catch per hour: the mean number of fish per haul, zeros included

For each group, the number of hauls and the mean number caught per hour,
`cpue`, with an interval. Hauls that did not catch the species count as
zero.

## Usage

``` r
dr_summarise_cpue(data, species, ..., conf = 0.95)
```

## Arguments

- data:

  Hauls: one row per haul, with `.id` (see
  [`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md));
  lazy or in memory. Usually `dr_con("HH")`, optionally filtered.

- species:

  Latin names or numeric `Valid_Aphia` codes, as in `dr_con("species")`.
  One or several; each is a panel when drawn.

- ...:

  Columns to group by, as in
  [`dr_summarise_hauls()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_hauls.md).

- conf:

  Confidence level of the interval.

## Value

A tibble with the grouping columns, `latin`, `n_hauls`, `cpue` (numbers
per hour), `lower` and `upper`.

## Details

The interval is the normal approximation, `cpue +- z * se`, floored at
zero. Catch per haul is skewed, so it is a rough guide at few hauls and
for a rare species, where it is wide and its lower end is often zero; it
is computed from counts and sums so that lazy and in-memory input agree
exactly. A haul whose hourly rate is unknown (a missing or non-positive
haul duration) is left out of the mean, not counted as zero.

## See also

[`dr_summarise_occurrence()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_occurrence.md),
[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1L) |>
  dr_summarise_cpue("Gadus morhua", Year)
} # }
```
