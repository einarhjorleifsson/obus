# Collect a published table into memory

[`dr_con`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
plus [`collect`](https://dplyr.tidyverse.org/reference/compute.html),
with the three filters worth pushing down before the pull. It exists to
name the lazy/eager boundary rather than to hide it: a `tbl_lazy` from
[`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
is the right thing to keep passing around, and this is what you call
when you want a data frame.

## Usage

``` r
dr_get(
  table,
  survey = NULL,
  years = NULL,
  quarters = NULL,
  ...,
  type = lifecycle::deprecated()
)
```

## Arguments

- table:

  A published table name, as taken by
  [`dr_con`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md).

- survey, years, quarters:

  Optional filters, applied lazily before collecting. `NULL` (the
  default) means no filter. Supplying one for a table that has no such
  column is an error rather than a silent no-op – `species`, `hl_flag`,
  `hl_flag_code`, `length_weight` and `length_type_conversion` carry
  none of the three.

- ...:

  Passed to
  [`dr_con`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
  (`path`, `quiet`).

- type:

  Deprecated; use `table`.

## Value

A data frame (tibble) with the whole filtered table in memory.

## Details

**An unfiltered pull is fine.** DATRAS is not big data. Measured on the
published archive, one table at a time: `HL` 14,423,771 rows in 12.1 s
and 2.9 GB; `HL_length` 14,001,605 in 25.0 s and 1.8 GB; `CA` 5,968,027
in 5.5 s and 1.5 GB; `HL_summary` in 6.9 s; `HH` in 1.0 s; `species` in
0.6 s. Every published table, end to end, in under a minute. Leaving all
three filters `NULL` is a supported thing to do, not a mistake the
function needs to talk you out of.

The slow case is elsewhere, and `dr_get()` does not touch it: an
unfiltered [`head()`](https://rdrr.io/r/utils/head.html) on the *raw*
archive via
[`dr_con_raw`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md)
costs 7-8 s against 0.4 s for obus's own parquet, because a bare `LIMIT`
has no predicate to push down and the raw row groups are large.

## See also

[`dr_con`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
for the lazy view this collects, and
[`dr_get_datras`](https://einarhjorleifsson.github.io/obus/reference/dr_get_datras.md)
for the same idea returning a `DATRASraw`.

## Examples

``` r
if (FALSE) { # \dontrun{
hh  <- dr_get("HH", survey = "NS-IBTS", years = 2022, quarters = 1)
sp  <- dr_get("species")            # no filter columns, none needed
all <- dr_get("HL_summary")         # 2.3M rows, ~7 s -- this is fine
} # }
```
