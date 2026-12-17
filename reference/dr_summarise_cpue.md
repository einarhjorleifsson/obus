# Catch per hour: the mean number of fish per haul, zeros included

For each group, the number of hauls and the mean number caught per hour,
`cpue`, with an interval. Hauls that did not catch the species count as
zero.

## Usage

``` r
dr_summarise_cpue(
  data,
  species,
  ...,
  conf = 0.95,
  interval = c("normal", "bootstrap")
)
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

- interval:

  Which interval: `"normal"` or `"bootstrap"` (see Details).

## Value

A tibble with the grouping columns, `latin`, `n_hauls` (every haul in
the group, including those left out of the mean), `n_unknown` (hauls
that caught the species but gave no number), `cpue` (numbers per hour),
`lower` and `upper`.

## Details

**The interval.** `interval` chooses between two:

- `"normal"`, the default: `cpue +- z * se`, floored at zero, computed
  from counts and sums. Catch per haul is skewed, so at few hauls and
  for a rare species the interval is symmetric where the data are not,
  and its lower end is often set by the floor rather than by the data.

- `"bootstrap"`: the percentile interval of the mean over 2000 resamples
  of the hauls in the mean (those with a known rate). It follows the
  skew, and its lower end stays above zero where enough hauls caught the
  species. It needs each haul's rate in R, so the hauls that caught the
  species are collected from the database; those that did not need only
  to be counted. Every group is resampled from the same fixed seed, so a
  group's interval depends only on its own hauls: not on what else is in
  the call, nor on the session's random state, which is left as it was.

Both treat the hauls in a group as independent draws, not as the
survey's design (strata, rectangles), and neither is reliable at a
handful of hauls. With fewer than two hauls in the mean both are `NA`;
where none of them caught the species both are zero, unless it was
caught in hauls that gave no number (below), when they are `NA` with
`cpue`.

**Which hauls enter the mean.** A haul enters if its hourly rate is
defined, and that is decided by the haul, never by its catch: it needs a
positive `HaulDuration`, or `DataType` C, which reports the rate itself
(see
[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)).
Any other haul with a missing or non-positive duration is left out
whether or not it caught the species; `n_hauls` still counts it.

**A haul that caught the species but gave no number** (a record with no
`TotalNumber`, such as `SpeciesValidity` 5, presence or absence only) is
unknown, not zero, and is left out of the mean too. Unlike the hauls
above, it is left out because of its catch, so the mean over the rest is
too low, and `n_unknown` counts these hauls so that you can see where.
Where it holds every haul that caught the species, the mean would be
over hauls that did not catch it, which is zero by construction, so
`cpue` is `NA` instead: the species was caught, but not counted.

BITS's no-oxygen stations (`HaulValidity` N) are recorded as zero
catches, towed or not, and count as zeros, as in ICES's BITS index.
Filter `data` on `HaulValidity` to leave them out.

## See also

[`dr_summarise_occurrence()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_occurrence.md),
[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1L) |>
  dr_summarise_cpue("Gadus morhua", Year)

# an interval that follows the skew of catch per haul
dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1L) |>
  dr_summarise_cpue("Gadus morhua", Year, interval = "bootstrap")
} # }
```
