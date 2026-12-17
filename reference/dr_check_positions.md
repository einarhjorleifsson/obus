# Check haul positions: missing, or copied from the shoot position

Two checks of each haul's end position (`HaulLatitude`,
`HaulLongitude`): whether it is there, and where it is, whether it is
identical to the shoot position. A missing end position is the format
behaving as documented (the field is optional); a copied one gives a
plausible zero-distance tow where the honest value is a gap. Both matter
for towed distance and swept area.

## Usage

``` r
dr_check_positions(data)
```

## Arguments

- data:

  Hauls, lazy or in memory: usually `dr_con("HH")`, optionally filtered.
  Needs `.id`, `Survey`, `Year`, `Quarter`, `Country` and the four
  position fields.

## Value

A table, lazy if `data` is, with `check`, `.id`, `Survey`, `Year`,
`Quarter`, `Country`, `observed`, `threshold` and `pass`.

## Details

The result has one row per haul and check, failed or not, so that
[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md)
can give the share of hauls by country and year: a share near all for
one country-year is a recording practice, not chance.

- `POS_END_MISSING`: `pass` is `FALSE` where either end coordinate is
  missing; `observed` is `NA`.

- `POS_END_COPIED`: `observed` is the distance between the shoot and end
  positions in nautical miles, `pass` is `FALSE` where it is zero, and
  both are `NA` where there is no end position to compare.

The codes are described in entry B7 of the data-issues register, an
appendix of the book that accompanies obus (datrasdoodle2).

## See also

[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md),
[`dr_check_weights()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_weights.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(Survey == "BITS") |>
  dr_check_positions() |>
  dr_summarise_checks(Year, Country)
} # }
```
