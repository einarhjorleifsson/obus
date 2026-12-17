# Check values against the range declared for their field

Every numeric field of a record table that has a declared range, tested
value by value: whether the value lies inside the range, and whether it
is a placeholder, a number standing in for "not recorded". The ranges
are opus's
([`opus::op_dict()`](https://rdrr.io/pkg/opus/man/op_dict.html)); obus
declares none of its own.

## Usage

``` r
dr_check_ranges(data, fields = NULL)
```

## Arguments

- data:

  Records of one table, lazy or in memory: usually `dr_con("HH")`,
  `dr_con("HL")` or `dr_con("CA")`, optionally filtered. Which table it
  is is read from its columns. Needs `.id`, `Survey`, `Year`, `Quarter`,
  `Country`, `Valid_Aphia` for HL and CA, and the fields tested.

- fields:

  The fields to test, as a character vector. `NULL`, the default, tests
  every numeric field with a declared range that `data` has.

## Value

A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia` (HL and
CA), `field`, `Survey`, `Year`, `Quarter`, `Country`, `observed`,
`threshold` and `pass`.

## Details

Two codes, each one row per record and field:

- `RNG_OUT`: `pass` is `FALSE` where the value lies outside the declared
  range.

- `RNG_PLACEHOLDER`: `pass` is `FALSE` where the value is 0 or -1 below
  the lower bound (a door spread or codend mesh of 0, an age of -1), or
  all nines (99, 999, 99.9, ...) at or above the upper bound (a
  direction of 999, an age of 99 where 99 is the ceiling). The format
  writes "not recorded" as -9, which opus reads as missing; a
  placeholder arrives as an ordinary number and is averaged in as one. A
  placeholder past a bound fails both codes; one at the upper bound
  fails only this one.

For both, `observed` is the value and `threshold` is `NA`, because the
bounds differ by field: group a summary by `field`. `pass` is `NA` where
the field is empty. A run on one survey is the same as the run on the
whole archive filtered to it.

opus takes a range from ICES's field descriptions where they give one
and otherwise from the archive, leaving out isolated values it judged to
be entry errors, so a value outside a range is one of those or is new.
The codes are described in entry B8 of the data-issues register, an
appendix of the book that accompanies obus; A10 (`HaulDuration`) and B9
(`Age`) are instances.

## See also

[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md).

## Examples

``` r
if (FALSE) { # \dontrun{
ranges <- dr_con("HH") |>
  dplyr::filter(Survey == "NS-IBTS") |>
  dr_check_ranges()
dr_summarise_checks(ranges, field)
# the placeholders, field by field
ranges |>
  dplyr::filter(check == "RNG_PLACEHOLDER", !pass) |>
  dplyr::count(field, observed) |>
  dplyr::collect()
} # }
```
