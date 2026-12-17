# Check units: lengths and catch weights reported on another scale

For each submission (survey, country, year and quarter) and species,
whether its lengths or its catch weights were reported in a unit other
than the format's: lengths in millimetres under the centimetre code, or
weights a power of ten off. A unit is a convention, so an error in one
is shared by a whole submission, and this check tests the submission,
not the haul. It reports the factor; nothing applies it.

## Usage

``` r
dr_check_units(data, ratio = 5, tol = 0.15, share = 0.5, min_hauls = 3)
```

## Arguments

- data:

  Hauls, lazy or in memory: usually `dr_con("HH")`, optionally filtered.
  Needs `.id`, `Survey`, `Year`, `Quarter` and `Country`.

- ratio:

  How far apart, as a factor either way, a submission's lengths may be
  from the reference, directly or as the weights imply them, before it
  fails. Larger than 1. The default sits between the differences surveys
  show by catching fish of other sizes (a survey of young fish reaches
  about a fifth of the others' lengths) and a factor of ten.

- tol:

  How close, in log10, a submission's median weight factor must be to a
  power of ten to count as a unit. Between 0 and 0.5.

- share:

  The share of a submission's hauls that must be within `tol` of the
  same power of ten. Between 0 and 1.

- min_hauls:

  The fewest hauls a submission and species needs to be judged. A
  positive whole number.

## Value

A table, lazy if `data` is, with `check`, `Valid_Aphia`, `Survey`,
`Year`, `Quarter`, `Country`, `observed`, `threshold` and `pass`.

## Details

Three codes, each one row per submission and species:

- `LEN_UNIT_SCALE`: `observed` is the submission's typical length over
  the species' typical length in the other surveys. A haul's typical
  length is the geometric mean of its length-class midpoints, weighted
  by the raised numbers; a submission's and a survey's are the medians
  over their hauls. The reference is the median of the other surveys'
  typical lengths: each survey has one vote, and the submission's own
  survey none. It needs no weights.

- `LEN_UNIT_WEIGHT`: `observed` is the length factor the catch weights
  imply: the submission's median of predicted over reported weight (the
  comparison
  [`dr_check_weights()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_weights.md)
  makes), to the power 1/b.

- `WGT_UNIT`: `observed` is that median itself, a weight factor. `pass`
  is `FALSE` only where the factor is a unit: within `tol` (in log10) of
  a power of ten other than 1, with at least `share` of the submission's
  hauls within `tol` of the same power. `threshold` is `tol`.

The two length codes fail beyond `ratio` either way. Read together:

- both length codes fail: a length unit (entry B11 of the data-issues
  register, an appendix of the book that accompanies obus), the lengths
  and the weights agreeing that the lengths are off by the same factor;

- `WGT_UNIT` fails: a weight unit (entry B6). Through the power 1/b a
  tenfold or hundredfold weight moves `LEN_UNIT_WEIGHT` by less than the
  default `ratio`, so it usually passes;

- `LEN_UNIT_SCALE` alone: lengths to another landmark (entry A12); a
  survey whose fish are of other sizes than everyone else's; a reference
  outvoted by surveys whose own lengths are wrong; or a relation fitted
  from age data in the same wrong unit as the lengths, which then agree
  with it;

- `LEN_UNIT_WEIGHT` alone: a weight a thousandfold off, or wrong but not
  by a unit.

`pass` is `NA` where a code cannot judge:

- all three, for a submission and species with fewer than `min_hauls`
  hauls;

- `LEN_UNIT_SCALE`, where no other survey records the species;

- the two weight codes, where the species' length-weight relation is not
  fitted from the archive's own age data (`lw_source` other than
  `"ca_fit"`): a borrowed relation is not biased, but it scatters too
  widely to judge a weight;

- `WGT_UNIT`, where the lengths fail `LEN_UNIT_SCALE` or cannot be
  judged: at b near 3, lengths ten times too long and a weight a
  thousand times too low give the same ratio, and only the lengths tell
  them apart.

The reference comes from the whole release through
[`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md),
never from `data`, so a check run on one survey is the whole-archive
check filtered to it. Its unit is wider than a haul, but it takes the
hauls as `data`, like the other checks: the submissions tested are those
of the hauls passed in, and only those hauls count towards them.

## See also

[`dr_check_weights()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_weights.md)
for the haul-level comparison,
[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md).

## Examples

``` r
if (FALSE) { # \dontrun{
units <- dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS") |>
  dr_check_units()
# the submissions that fail, with their factor
units |> dplyr::filter(!pass) |> dplyr::collect()
dr_summarise_checks(units, Year, Country)
} # }
```
