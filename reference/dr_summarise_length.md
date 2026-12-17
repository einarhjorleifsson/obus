# Numbers at length: the mean number per haul in each length class

For each group and length class, the mean number per hour among the
hauls in the group, with hauls that caught none at that length counted
as zero. This is the length-frequency figure, per haul.

## Usage

``` r
dr_summarise_length(data, species, ..., coarse = c("keep", "spread"))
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

- coarse:

  What to do with length classes wider than 1 cm: `"keep"` them at their
  lower boundary, or `"spread"` their numbers evenly over the 1 cm
  classes they cover (see Details).

## Value

A tibble with the grouping columns, `latin`, `length_cm`, `n_hauls` (the
hauls in the group, including any left out of the mean), `n_unknown`
(hauls that caught the species but have no rated lengths) and `n_hour`
(mean number per hour per haul); with `coarse = "spread"`, also
`share_spread`.

## Details

`length_cm` is the **lower boundary** of a length class in whole
centimetres (10 means 10 to 11 cm), as ICES defines `LengthClass`, so a
bar drawn at it starts where the class starts. Surveys that record finer
classes (half centimetres, millimetres) are merged to whole centimetres,
so they can be compared. Length classes with no fish in a group have no
row. Numbers come from
[`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)'s
published table, `HL_length`.

**Which hauls enter the mean.** A haul enters if a rate at length is
defined on it, and that is decided by the haul, never by its catch:
`DataType` C reports the rate itself, and R, P and S give one with a
positive `HaulDuration`. Any other haul is left out whether or not it
caught the species; `n_hauls` still counts it. A haul that caught the
species but has no rate at any of its lengths is unknown for that
species, not zero: it was counted but not measured (`SpeciesValidity` 4
to 7), or its `SubsamplingFactor` was never submitted. It is left out of
that species' mean, as a haul that gave no number is in
[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md),
and `n_unknown` counts these hauls: left out because of their catch,
they make the mean over the rest too low. Where they are every haul that
caught the species, there are no lengths, and so no rows. BITS's
no-oxygen stations (`HaulValidity` N) count as zeros, as in
[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md).

**Classes wider than a centimetre.** Some countries recorded some
species in 5 cm classes in some years. By default (`coarse = "keep"`)
such a class stays at its lower boundary, so where other countries in
the same group record 1 cm classes, every fifth class carries the coarse
totals: a comb that is the recording, not the fish. `coarse = "spread"`
divides each coarse class's numbers evenly over the 1 cm classes it
covers, which assumes the fish are spread evenly within it. That is an
assumption made for display, not a measurement, and the result says
where it was made: a column, `share_spread`, gives the share of each
row's `n_hour` that came from a spread class (0 where all of it was
measured at 1 cm or finer), and
[`ggplot2::autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
notes it in a caption. Totals per group do not change. Work that depends
on the lengths themselves, such as growth, should treat the coarse
classes on their own terms;
[`dr_hl_collapse()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_collapse.md)
refuses to merge classes of different widths.

## See also

[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1L, Year > 2015) |>
  dr_summarise_length("Gadus morhua", Year)

# the years when some countries measured cod in 5 cm classes
dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1L, Year %in% 1975:1980) |>
  dr_summarise_length("Gadus morhua", Year, coarse = "spread")
} # }
```
