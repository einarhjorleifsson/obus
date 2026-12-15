# Convert a non-Total-Length landmark to Total Length

Length-weight coefficients are fitted against Total Length; applying one
to a length measured to a different landmark – Standard Length,
Pre-Anal-Fin Length – biases the prediction, and nothing else in the
pipeline flags it. This converts `length_cm` to its Total Length
equivalent for the species and `LengthType` combinations covered by the
`"length_type_conversion"` lookup, and leaves every other row
unconverted, recording which happened in `length_type_source` rather
than leaving the caller to guess.

## Usage

``` r
dr_add_length_tl(
  data,
  conv = NULL,
  length_col = "length_cm_mid",
  catch = lifecycle::deprecated()
)
```

## Arguments

- data:

  A catch table (data frame or lazy table) with at least `Valid_Aphia`,
  `LengthType` and the column named by `length_col` – as produced by
  [`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
  followed by
  [`dr_add_length_mid`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md).

- conv:

  Conversion lookup with columns `Valid_Aphia`, `from_type`,
  `intercept`, `slope`. Defaults to `dr_con("length_type_conversion")`,
  collected first when `data` is an eager data frame.

- length_col:

  Name of the length column to convert, in centimetres. Default
  `"length_cm_mid"` (see above).

- catch:

  **\[deprecated\]** Use `data`.

## Value

`data` with the joined lookup columns plus:

- `length_cm_tl`:

  `length_col` converted to Total Length where a factor applies, else
  `length_col` unchanged.

- `length_type_source`:

  `"measured_tl"` (`LengthType` is `"1"` or `NA` – already Total Length,
  or the assume-TL default), `"converted"` (a factor was applied), or
  `"unconverted"` (a non-TL landmark with no traced factor).

## Details

The lookup is deliberately narrow. It holds only factors traced to a
primary publication; the wider set in Marine Scotland Science's
`7_Species_QA`
(<https://github.com/MarineScotlandScience/MSFD-QA-GFSM-A-DP>) includes
Alepocephalidae (Standard Length) and Chimaeridae (Pre-Supra-Caudal-Fin
Length) factors that script does not cite to a paper, so those species
come back `"unconverted"` rather than converted with an untraceable
number.

The converted length lands in a NEW column, `length_cm_tl`; the input
column is never overwritten. To predict weight from the converted
length, pass it on explicitly:
`dr_add_predicted_weight(length_col = "length_cm_tl")`.

**Convert the bin MIDPOINT, not the bin's lower bound.** The conversion
is affine (\\TL = intercept + slope \cdot L\\), so it rescales the bin
width by `slope` as well as the length. Taking the midpoint afterwards
would add half of the *measured* bin width to an already-converted
length and land in the wrong place. Run
[`dr_add_length_mid`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md)
first and pass `length_col = "length_cm_mid"`, which is the default.

## See also

[`dr_add_predicted_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md),
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
