# Draw a summary

Draws the result of
[`dr_summarise_hauls()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_hauls.md),
[`dr_summarise_occurrence()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_occurrence.md),
[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md),
[`dr_summarise_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_length.md)
or
[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md)
as a ggplot, which you can add to as usual.

## Usage

``` r
# S3 method for class 'dr_summary'
autoplot(object, ..., top = function(y) stats::quantile(y, 0.95, na.rm = TRUE))
```

## Arguments

- object:

  A summary from one of the `dr_summarise_*()` functions.

- ...:

  Not used.

- top:

  For the point-in-rectangle map only: a function that takes the plotted
  values and returns where the shared height scale ends. The default is
  the 95th percentile, so one extreme rectangle does not flatten the
  rest; values above it are drawn at the top. Use `max` to see
  everything. Probability of capture always ends at 1.

## Value

A ggplot object.

## Details

The summary remembers the columns it was grouped by, in the order you
wrote them, and they decide the figure:

- **one** grouping column is the x-axis: a line with its interval when
  it is numeric (a year), a point with an interval otherwise (a survey),
  bars for
  [`dr_summarise_hauls()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_hauls.md);

- **two** are x and y: tiles coloured by the statistic, with a
  combination that has no hauls left blank (not zero) and the y-axis
  ordered by the first x each category appears at, so surveys read as a
  staircase;

- **`cell_lon` and `cell_lat`** (from
  [`dr_add_cell()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_cell.md))
  are a map: tiles on a coastline, and any other grouping columns become
  panels;

- a numeric column beside the cell, usually the year, turns the map into
  a small time series inside each rectangle, drawn as points on one
  shared scale with the latest value in red. The numeric column can be
  anything ordered (a year, a length class, a depth band) and the
  statistic any of the four;

- more columns become panels, and so does the species when there are
  several.

For probability of capture the colour scale is fixed from 0 to 1, so
figures compare. A tile rests on however many hauls it holds, which the
summary reports in `n_hauls` if you want to filter on it. For
[`dr_summarise_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_length.md)
the x-axis is the length class and the first grouping column is the
colour. For
[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md)
the statistic is the share that failed, each check is a panel, and a
group where nothing was tested is left blank.

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |> dr_summarise_hauls(Year, Survey) |> autoplot()

dr_con("HH") |>
  dr_summarise_occurrence("Raja clavata", Year, Survey) |>
  autoplot()

dr_con("HH") |>
  dr_add_cell() |>
  dr_summarise_occurrence("Raja clavata", cell_lon, cell_lat) |>
  autoplot()
} # }
```
