# Add the map cell a haul falls in

Grades each haul's shoot position to a regular grid and adds the cell's
centre as `cell_lon` and `cell_lat`. Any summary can then be grouped by
the two columns, which is all a map of it is;
[`ggplot2::autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
draws one when it sees them.

## Usage

``` r
dr_add_cell(data, size = c(1, 0.5))
```

## Arguments

- data:

  Hauls with `ShootLongitude` and `ShootLatitude`; lazy or in memory.

- size:

  Cell width in longitude and in latitude, in degrees: one number (used
  for both) or two.

## Value

`data` with added `cell_lon` and `cell_lat` columns.

## Details

The default `size = c(1, 0.5)` degrees is one ICES statistical
rectangle. The cell is `floor(position / size) * size + size / 2`, with
the quotient rounded first: a position that sits exactly on a cell edge
(`-5.9` with 0.1 degree cells) must not drop into the neighbouring cell
through floating-point error, which `x %/% size` does. Hauls with no
position get `NA` cells; obus does not impute one.

## See also

[`dr_summarise_occurrence()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_occurrence.md),
[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md)

## Examples

``` r
data.frame(ShootLongitude = c(-5.9, -5.85, 2.2), ShootLatitude = c(55.1, 55.2, 57.4)) |>
  dr_add_cell()
#>   ShootLongitude ShootLatitude cell_lon cell_lat
#> 1          -5.90          55.1     -5.5    55.25
#> 2          -5.85          55.2     -5.5    55.25
#> 3           2.20          57.4      2.5    57.25
```
