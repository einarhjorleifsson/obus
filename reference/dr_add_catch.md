# Add the catch of chosen species to hauls, zeros included

Crosses every haul in `data` with every species in `species` and
attaches what `dr_con("HL_summary")` records for that haul and species.
A species with no record in a haul gets **zero**, not a missing value:
it was not in the catch. This is the table that frequencies of
occurrence and means per haul are computed from, and the step that goes
wrong when it is done by hand with `na.rm = TRUE`.

## Usage

``` r
dr_add_catch(data, species, zeros = c("hauls", "reported"))
```

## Arguments

- data:

  Hauls: one row per haul, with `.id` (see
  [`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md));
  lazy or in memory. Usually `dr_con("HH")`, optionally filtered. The
  haul's `DataType` and `HaulDuration` are read from `dr_con("HH")` by
  `.id`, so `data` need not carry them.

- species:

  Latin names (`"Gadus morhua"`) or numeric `Valid_Aphia` codes, as in
  `dr_con("species")`.

- zeros:

  Which hauls get a zero for a species that was not caught: `"hauls"`
  (every haul in `data`, the default) or `"reported"` (only within
  survey, year and quarter combinations where the species was reported
  at all). See Details.

## Value

`data` with one row per haul and species, and added columns
`Valid_Aphia`, `latin`, the catch measures `n_totalnumber`,
`n_totalnumber_hour`, `n_haul`, `w_haul`, `w_hour` (as in
[`dr_hl_summary()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md);
zero where the species has no record, missing where the measure is not
defined on that haul), and `present`: `TRUE` where the species has a
record in the haul. Lazy if `data` was lazy, in memory otherwise.

## Details

**Which hauls count as a zero.** By default (`zeros = "hauls"`) every
haul in `data` is a haul where the species could have been caught, so
you decide the universe by filtering `data` first:
`dr_con("HH") |> dplyr::filter(Survey == "NS-IBTS")`.
`zeros = "reported"` follows ICES's own rule for its products: a zero is
added only in a survey, year and quarter in which the species was
reported in at least one haul. That reproduces the DATRAS products, but
it silently drops every year in which a species was caught nowhere,
which is exactly what a retreating species does, so it can hide the
decline it is meant to measure.

**A zero is a claim that the species was looked for.** `HH` carries
`BycatchSpeciesCode` and `StandardSpeciesCode`, which say what a haul's
recording sheet covered; they are kept in the result so that you can
drop hauls where the species could not have been written down. obus does
not decide this for you: which field applies depends on the species and
on the survey's own standard list.

**Several records per haul and species.** HL allows more than one
(`SpeciesValidity` is a record type, not a quality flag), and they are
combined in two ways. `n_haul` comes from the length rows, which are
never repeated across records, so it is summed. The submitted totals
(`n_totalnumber`, `n_totalnumber_hour`, `w_haul`, `w_hour`) almost
always repeat one species total on every record, so a value that is the
same on each record is taken once; values that differ are summed. A
total reported as missing in every record stays missing rather than
becoming zero.

**A zero only where a catch could have been measured.** A species with
no record gets zero in a measure wherever that measure is defined for a
species that was caught, and stays missing where it is not, by
`HL_summary`'s own rules. A rate per hour needs a positive
`HaulDuration` to divide by, except where `DataType` is C, which reports
the rate itself. A C haul's numbers and weight per haul need a positive
duration to multiply by. `n_haul`, from the length rows, is defined for
`DataType` R, P and S, and for C with a positive duration. So whether a
haul has a value never depends on whether the species was caught.
`present` needs no duration and is never missing.

## See also

[`dr_summarise_occurrence()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_occurrence.md)
and
[`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md),
which start from this table.

## Examples

``` r
if (FALSE) { # \dontrun{
hh <- dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS", Quarter == 1L)

hh |>
  dr_add_catch(c("Gadus morhua", "Raja clavata")) |>
  dplyr::group_by(Year, latin) |>
  dplyr::summarise(share_of_hauls = mean(present), .groups = "drop") |>
  dplyr::collect()
} # }
```
