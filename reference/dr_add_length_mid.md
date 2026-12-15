# Add `length_cm_mid`, the midpoint of the length bin

`LengthClass` – and therefore
[`dr_add_length_cm`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_cm.md)'s
`length_cm` – is the **lower boundary** of a length bin, not the length
of the fish in it. ICES's field descriptions are explicit for both HL
and CA: *"Lower length boundary of the Length class. In cm or mm
depending on the LngtCode. E.g. 10-11 cm=10"*. This adds the bin
midpoint, `length_cm + accuracy / 2`, which is the unbiased point
estimate of the length of a fish reported in that bin.

## Usage

``` r
dr_add_length_mid(data, d = lifecycle::deprecated())
```

## Arguments

- data:

  A data frame or lazy table with `length_cm` and `accuracy`, as
  produced by
  [`dr_add_length_cm`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_cm.md)
  and as carried by
  [`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md).

- d:

  **\[deprecated\]** Use `data`.

## Value

`data` with an added `length_cm_mid` column.

## Details

**This matters for weight and not much else.** A length-frequency
distribution is fine on lower bounds – that is what a bin label is. But
\\W = a L^b\\ is convex, so predicting weight from the lower bound
systematically *under*-estimates it, worst for small fish and wide bins:
with the 1 cm bins that carry 59% of the archive's length rows, the
shortfall is 15.8% at 10 cm and 5.1% at 30 cm. It does not average out
over a haul.
[`dr_add_predicted_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md)
therefore takes this column by default.

`accuracy` is `NA` where `LengthCode` is the `"-9"` sentinel, and
`length_cm_mid` is then `NA` too: with no bin width there is no
midpoint, and falling back to the lower bound would reintroduce the bias
silently. No row in the published `HL_length` is affected.

## See also

[`dr_add_length_cm`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_cm.md),
[`dr_add_predicted_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md)
