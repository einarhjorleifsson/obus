# Probability of capture: the share of hauls that caught a species

For each group, the number of hauls, the number that caught the species,
and the share, `p`, with a confidence interval. Zeros are included: a
haul that did not catch the species counts in the denominator (see
[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)).

## Usage

``` r
dr_summarise_occurrence(data, species, ..., conf = 0.95)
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

A tibble with the grouping columns, `latin`, `n_hauls`, `n_present`,
`p`, `lower` and `upper`.

## Details

The interval is Wilson's, which behaves at shares near 0 and 1 and at
small numbers of hauls where the usual normal interval does not.

Whether a species was caught needs no haul duration, so every haul in
`data` counts, whatever its `HaulDuration`. BITS's no-oxygen stations
(`HaulValidity` N) are recorded as zero catches, towed or not, and count
as hauls without the species, as in ICES's BITS index. Filter `data` on
`HaulValidity` to leave them out.

## See also

[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
for the table underneath,
[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md).

## Examples

``` r
if (FALSE) { # \dontrun{
hh <- dr_con("HH")
dr_summarise_occurrence(hh, "Raja clavata", Year, Survey)

# drawn
dr_summarise_occurrence(hh, "Raja clavata", Year, Survey) |>
  ggplot2::autoplot()
} # }
```
