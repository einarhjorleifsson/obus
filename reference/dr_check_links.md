# Check links: every length and age record names a haul

Whether each record of HL or CA names a haul that HH holds, through
`.id`. A record that names none cannot be placed in space or time beyond
its own header, and an
[`dplyr::inner_join()`](https://dplyr.tidyverse.org/reference/mutate-joins.html)
to HH drops it without a word.

## Usage

``` r
dr_check_links(data)
```

## Arguments

- data:

  Length or age records, lazy or in memory: usually `dr_con("HL")` or
  `dr_con("CA")`, optionally filtered. Which table it is is read from
  its columns. Needs `.id`, `Valid_Aphia`, `Survey`, `Year`, `Quarter`
  and `Country`.

## Value

A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia`,
`Survey`, `Year`, `Quarter`, `Country`, `observed`, `threshold` and
`pass`.

## Details

One code per table, one row per record:

- `LNK_CA_NO_HAUL`: an age record that names no haul. Almost all carry
  neither a station name nor a haul number, so their `.id` ends
  `":NA:NA"`: age data sampled by area rather than by haul, with real
  ages and counts. opus records it as a known issue, and obus publishes
  the records intact.

- `LNK_HL_NO_HAUL`: a length record that names no haul.

`observed` and `threshold` are `NA`. The hauls come from the whole
release through
[`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md),
so a run on one survey is the whole-archive run filtered to it. The CA
code is described in entry B9 of the data-issues register, an appendix
of the book that accompanies obus.

## See also

[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("CA") |>
  dr_check_links() |>
  dr_summarise_checks(Survey, Country)
} # }
```
