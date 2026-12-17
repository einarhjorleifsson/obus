# Check keys: a length class written twice

Whether each length class of HL is written once. The format allows one
length record per haul, species, sex, development stage, sampling
category and length class; a class written twice is a distribution
submitted twice, which doubles the length route to a haul total while
the submitted total stays right.

## Usage

``` r
dr_check_keys(data)
```

## Arguments

- data:

  Length records, lazy or in memory: usually `dr_con("HL")`, optionally
  filtered. Needs the key above, `NumberAtLength`, `Survey`, `Year`,
  `Quarter` and `Country`.

## Value

A table, lazy if `data` is, with `check`, the key above, `Survey`,
`Year`, `Quarter`, `Country`, `observed`, `threshold` and `pass`.

## Details

The unit is a length class under one `LengthType`: one row per haul,
`Valid_Aphia`, `SpeciesValidity`, `SpeciesCategory`, `SpeciesSex`,
`DevelopmentStage`, `LengthCode`, `LengthClass` and `LengthType`. Rows
with no length class are not length classes and are left out.

- `KEY_HL_DUP`: `observed` is the number of rows at that key, and `pass`
  is `FALSE` where it is more than one (entry B4 of the data-issues
  register, an appendix of the book that accompanies obus).

- `KEY_HL_LENGTHTYPE`: `observed` is the number of other `LengthType`
  codes that carry the same `NumberAtLength` at the same class, and
  `pass` is `FALSE` where there is one. `LengthType` codes are different
  length definitions, so one fish measured both ways falls in different
  classes; the same count under two codes is one series written twice
  (entry A9). An empty `LengthType` counts as a code of its own.

`hl_flag`'s `CNT_LEN_DUP` marks the haul and species whose duplicated
rows move its total; this check tests every length class, whether the
total moved or not.

## See also

[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HL") |>
  dplyr::filter(Survey == "BITS") |>
  dr_check_keys() |>
  dr_summarise_checks(Year, Country)
} # }
```
