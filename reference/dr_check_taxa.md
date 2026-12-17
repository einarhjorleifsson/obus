# Check identifications: taxa left unresolved, and taxa a trawl does not catch

For each haul and species, two questions a plausibility check asks of an
identification: whether a record left above species rank stands beside
other countries that resolve the same family to species, and whether an
air-breathing animal was recorded in numbers a trawl does not catch.

## Usage

``` r
dr_check_taxa(data, share = 0.1, max_n = 1)
```

## Arguments

- data:

  Hauls, lazy or in memory: usually `dr_con("HH")`, optionally filtered.
  Needs `.id`, `Survey`, `Year`, `Quarter` and `Country`.

- share:

  The largest share of a family's records the other countries may leave
  above species rank for a record above it to fail. Between 0 and 1.

- max_n:

  The most individuals of an air-breathing taxon a haul may record. A
  non-negative number.

## Value

A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia`,
`Survey`, `Year`, `Quarter`, `Country`, `observed`, `threshold` and
`pass`.

## Details

Two codes, one row per haul and species, with the taxonomy from
`dr_con("species")`:

- `TAX_UNRESOLVED`: `observed` is the share of the family's records that
  the other countries in the same survey, year and quarter leave above
  species rank. `pass` is `FALSE` where this record is above species
  rank (a genus, a family) and that share is at most `share`: the
  neighbours resolve what this country does not, and a per-species
  series loses this country's catch. `NA` where no other country
  recorded the family, or the taxon has no family or rank. `threshold`
  is `share`.

- `TAX_IMPLAUSIBLE`: for a bird, mammal or reptile (WoRMS class `Aves`,
  `Mammalia` or `Reptilia`), `observed` is the number recorded (the
  largest of the haul and species' records, the submitted total where
  there is one, else the raised lengths), and `pass` is `FALSE` where it
  is more than `max_n`. A single drowned bird or seal is plausible; a
  flock is not. `NA` for every other taxon. `threshold` is `max_n`.

The reference comes from the whole release through
[`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md),
so a run on one country is the whole-archive run filtered to it.
Summarised by country and year with
[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md),
`TAX_UNRESOLVED` shows a recording practice: one country, a block of
years, one family. Both are described in entry B10 of the data-issues
register, an appendix of the book that accompanies obus; a name
submitted for its homonym, also there, is not tested.

## See also

[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md).

## Examples

``` r
if (FALSE) { # \dontrun{
taxa <- dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1) |>
  dr_check_taxa()
dr_summarise_checks(taxa, Year, Country)
} # }
```
