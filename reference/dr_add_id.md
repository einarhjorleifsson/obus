# Generate a unique haul id

Concatenates the eight join-key fields into a new `.id` column, e.g.
`"BITS:1991:1:DE:06S1:H20:33:28"`.

## Usage

``` r
dr_add_id(data, d = lifecycle::deprecated())
```

## Arguments

- data:

  A DATRAS table (HH, HL or CA) carrying all eight of `Survey`, `Year`,
  `Quarter`, `Country`, `Platform`, `Gear`, `StationName`, `HaulNumber`.
  Data frame or `tbl_lazy`.

- d:

  **\[deprecated\]** Use `data`.

## Value

`data` with an additional `.id` column.

## Details

`.id` is an obus construct – ICES/DATRAS has no such field. It is just
the fields ICES's own exchange tables use to key a haul, glued together
for obus's own convenience joining HH to HL and CA.

**It always has eight `":"`-separated fields.** A field that is `NA` –
in practice `StationName`, and in CA also `HaulNumber` – is written as
the literal string `"NA"`, so `.id` can be split back into the eight key
columns positionally and so it is byte-identical to the DATRAS R
package's `haul.id`. This changed on 2026-09-03: `NA` fields used to be
skipped, which made 4.59% of hauls produce a seven-field `.id`. See
[`.dr_concat_ws`](https://einarhjorleifsson.github.io/obus/reference/dot-dr_concat_ws.md)
for the measurements behind the change, for why the token is `"NA"` and
not `"-9"`, and for why this needs building by hand rather than leaving
to [`paste()`](https://rdrr.io/r/base/paste.html).

Only opus's current field names are accepted. The legacy ICES names
(`Ship`, `StNo`, `HaulNo`) are not handled – rename first with
[`opus::op_rename()`](https://rdrr.io/pkg/opus/man/op_rename.html) if
you have a legacy-named table.

## Examples

``` r
data.frame(
  Survey = "BITS", Year = 1991L, Quarter = 1L, Country = "DE",
  Platform = "06S1", Gear = "H20", StationName = "33", HaulNumber = 28L
) |> dr_add_id()
#>   Survey Year Quarter Country Platform Gear StationName HaulNumber
#> 1   BITS 1991       1      DE     06S1  H20          33         28
#>                             .id
#> 1 BITS:1991:1:DE:06S1:H20:33:28
```
