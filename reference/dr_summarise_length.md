# Numbers at length: the mean number per haul in each length class

For each group and length class, the mean number per hour among the
hauls in the group, with hauls that caught none at that length counted
as zero. This is the length-frequency figure, per haul.

## Usage

``` r
dr_summarise_length(data, species, ...)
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

## Value

A tibble with the grouping columns, `latin`, `length_cm`, `n_hauls` (the
hauls in the group) and `n_hour` (mean number per hour per haul).

## Details

`length_cm` is the **lower boundary** of a length class in whole
centimetres (10 means 10 to 11 cm), as ICES defines `LengthClass`, so a
bar drawn at it starts where the class starts. Surveys that record finer
classes (half centimetres, millimetres) are merged to whole centimetres,
so they can be compared. Length classes with no fish in a group have no
row. Numbers come from
[`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)'s
published table, `HL_length`.

## See also

[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1L, Year > 2015) |>
  dr_summarise_length("Gadus morhua", Year)
} # }
```
