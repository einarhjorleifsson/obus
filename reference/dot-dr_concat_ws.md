# Concatenate columns with a separator, writing a token for `NA` fields

Internal replacement for `paste(..., sep = sep)` inside `.id`'s
[`mutate()`](https://dplyr.tidyverse.org/reference/mutate.html) – not a
general utility, specific to this one need.
[`paste()`](https://rdrr.io/r/base/paste.html) cannot be trusted here
because `dplyr` resolves it differently per backend: on a plain data
frame R's own [`paste()`](https://rdrr.io/r/base/paste.html) renders an
`NA` field as the literal two-character string `"NA"`, while on a
`tbl_lazy` `dbplyr` translates `paste(sep = x)` to DuckDB's
`CONCAT_WS()`, which drops `NA` fields instead. `.id` is the join key
between HH, HL and CA, so it must come out identical whichever backend
computed it. This substitutes `na_token` for every `NA` field *before*
concatenating, so no `NA` ever reaches
[`paste0()`](https://rdrr.io/r/base/paste.html) and the two backends
cannot disagree about what it does with one.

## Usage

``` r
.dr_concat_ws(d, cols, sep = ":", na_token = "NA")
```

## Arguments

- d:

  A data frame or `tbl_lazy`.

- cols:

  Character vector of column names to concatenate, in order.

- sep:

  Separator string.

- na_token:

  String written in place of an `NA` field.

## Value

`d` with an added (or overwritten) `.id` column.

## Details

**The field count is fixed, and that is the point** (changed 2026-09-03;
it used to skip `NA` fields, producing a shorter string). Three things
the skipping cost, all measured on the full archive:

- `.id` was not splittable. 6,899 of 150,217 HH hauls (4.59%) produced a
  7-field `.id`, so a positional
  [`tidyr::separate()`](https://tidyr.tidyverse.org/reference/separate.html)
  into the eight key names silently shifted `HaulNumber` into the
  `StationName` slot.

- It was self-consistent for HL only by luck. HH and HL carry
  `NA StationName` on the *same* hauls, so both sides skipped the same
  field and still matched (0 orphan HL rows). CA does not: 305,276 CA
  rows have `HaulNumber` missing too – a field never `NA` in HH – giving
  280 six-field `.id`s that can match no haul.

- With two nullable fields it could collide two different hauls:
  `StationName = NA, HaulNumber = k` and
  `StationName = k, HaulNumber = NA` skip down to the same string. Not
  yet realised (0 collisions across HH, HL and CA), but live.

`"NA"` rather than `"-9"` deliberately. opus has already nulled `-9` as
a sentinel, so writing it back would manufacture a value the archive
does not contain and would be indistinguishable from a genuine
`StationName` of `-9`; Working Principle 3's direction of travel is
never to re-manufacture a sentinel. `"NA"` also makes `.id`
byte-identical to the DATRAS R package's `haul.id`, which pastes the
same eight fields in the same order and lets `NA` render as `"NA"` for
exactly this reason. Verified unambiguous: no `StationName` in HH, HL or
CA is `"NA"`, `"-9"`, `""`, or contains a `":"`.

One case still returns `NA` rather than a string: when *every* field is
`NA`. `"NA:NA:NA:NA:NA:NA:NA:NA"` would collide every such row onto one
`.id`, which is worse than reporting honestly that no key could be
built. It cannot arise in the current archive – the first six fields are
never `NA` in any of the three tables – and is kept as a guard, not a
live branch.
