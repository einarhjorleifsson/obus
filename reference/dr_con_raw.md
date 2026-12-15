# Connect to a raw DATRAS exchange table

Opens a lazy DuckDB connection to one of the four Tier-1 exchange tables
in the raw opus archive. These carry opus's current field names exactly
as staged, with no obus-side additions – in particular no `.id` (see
[`dr_add_id`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md))
and no `Valid_Aphia`/`SpeciesSex` rename.

## Usage

``` r
dr_con_raw(table, path = opus::op_archive(), quiet = TRUE)
```

## Arguments

- table:

  One of `"HH"`, `"HL"`, `"CA"`, `"LT"`.

- path:

  Archive root – a directory named `raw`, or a `raw-v<version>` release
  of it, local or remote. Defaults to
  [`opus::op_archive()`](https://rdrr.io/pkg/opus/man/op_archive.html),
  which honours `getOption("opus.archive")` and falls back to the
  published archive.

- quiet:

  Logical. If `FALSE`, report what was connected to.

## Value

A lazy `tbl`. Pipe `{dplyr}` verbs and call
[`collect`](https://dplyr.tidyverse.org/reference/compute.html).

## See also

[`dr_con`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
for the tables obus derives from these.

## Examples

``` r
if (FALSE) { # \dontrun{
  dr_con_raw("HH") |>
    dplyr::filter(Survey == "NS-IBTS", Year == 2022) |>
    dplyr::collect()
} # }
```
