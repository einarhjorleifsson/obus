# Assemble a DATRASraw from already-fetched tables

The pure half of
[`dr_get_datras`](https://einarhjorleifsson.github.io/obus/reference/dr_get_datras.md):
it does the renaming, derivation and reshaping, and touches no
connection. Exposed as an internal so the transformation can be tested
offline against synthetic frames.

## Usage

``` r
.dr_as_datras_build(hh, hl_length, hl_summary, ca = NULL, species = NULL)
```

## Arguments

- hh, ca:

  Collected `HH` and `CA` in opus's current field names, already
  filtered. `ca` may be `NULL`.

- hl_length, hl_summary:

  Collected `HL_length` and `HL_summary`, already filtered.

- species:

  Two-column lookup with `Valid_Aphia` and `latin`, used for CA's
  `Species`. Only needed when `ca` is given.

## Value

A `c("datras_raw", "DATRASraw")` object.
