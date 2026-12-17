# Predict individual and catch weight from length

Attaches length-weight coefficients \\(a, b)\\ to a length-resolved
catch table and computes \\W = a \cdot L^b\\. The coefficients come from
the `"length_weight"` lookup, whose `lw_source` column records, per
species, which tier of the resolution cascade supplied them – a fit on
obus's own CA data, a FishBase or SeaLifeBase estimate, or the generic
finfish constant. That label is carried through onto every predicted
weight, so a prediction always states how it was arrived at.

## Usage

``` r
dr_add_predicted_weight(
  data,
  lw = NULL,
  length_col = "length_cm_mid",
  bias_correct = FALSE,
  exclude_tiers = NULL,
  catch = lifecycle::deprecated()
)
```

## Arguments

- data:

  A length-resolved catch table (data frame or lazy table) with at least
  `Valid_Aphia` and the column named by `length_col`. `n_haul` and
  `n_hour` are used when present.

- lw:

  Coefficient lookup with columns `Valid_Aphia`, `a`, `b` (and, carried
  through, `lw_source` and the fit metadata). Defaults to
  `dr_con("length_weight")`, collected first when `data` is an eager
  data frame.

- length_col:

  Name of the length column, in centimetres, holding a bin MIDPOINT.
  Default `"length_cm_mid"` (from
  [`dr_add_length_mid`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md));
  use `"length_cm_tl"` after
  [`dr_add_length_tl`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_tl.md).
  Passing `"length_cm"` reinstates the lower-bound bias and is almost
  never what you want.

- bias_correct:

  Logical. If `TRUE`, scale `a` by the lognormal retransformation
  correction \\\exp(\sigma^2 / 2)\\ wherever `lw_source == "ca_fit"` and
  a `sigma` is present – the log-log fit otherwise estimates the median,
  not the mean, weight. No other tier carries a `sigma`, so mixing tiers
  under `TRUE` gives mean predictions for some species and median for
  others; the default `FALSE` keeps one consistent scale everywhere.

- exclude_tiers:

  Character vector of `lw_source` values to exclude, or `NULL` (default)
  to use every tier. Matching rows get `NA` coefficients, and therefore
  `NA` predictions, instead of silently using a tier the caller has
  reason to distrust – the coarse `sealifebase_genus`/`_family` tiers
  systematically over-predict, as
  [`dr_compare_length_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_compare_length_weight.md)
  shows.

- catch:

  **\[deprecated\]** Use `data`.

## Value

`data` with the joined coefficient columns plus `w_ind` (predicted
individual weight, grams) and – where the input carries the counts –
`w_haul_pred` (`n_haul * w_ind`) and `w_hour_pred` (`n_hour * w_ind`).

## Details

Predicted weight is in GRAMS, following the FishBase convention
\\W(\mathrm{g}) = a \cdot L(\mathrm{cm})^b\\, so the length column must
be in centimetres. Where a per-length count is present (`n_haul` and/or
`n_hour`, as on
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md))
the corresponding predicted catch weights are added by multiplication.

Species with no resolved coefficient keep `NA` and therefore predict
`NA`. The function never substitutes a constant of its own: the lookup
already carries the constant tier explicitly for the taxa where one is
defensible, and labels the rest `"unresolved"` or `"not_applicable"`.

**Length must be a bin MIDPOINT, and the default insists on it.**
`length_cm` is the lower boundary of a length bin, not a fish's length
(see
[`dr_add_length_mid`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md)).
Because \\W = a L^b\\ is convex, feeding it the lower bound
under-predicts weight systematically – 5.1% at 30 cm with 1 cm bins,
15.8% at 10 cm – and the error does not cancel when summed over a haul.
`length_col` therefore defaults to `"length_cm_mid"`, so a pipeline that
skipped
[`dr_add_length_mid`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md)
errors instead of quietly returning low weights. The coefficients are
fitted on midpoints too, so both sides of the prediction use the same
convention.

**Length landmark.** `length_col` is assumed to be Total Length. About
6.5% of HL rows are measured to a different landmark and would get a
TL-fitted coefficient applied to a non-TL length. Run
[`dr_add_length_tl`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_tl.md)
between the two steps and pass `length_col = "length_cm_tl"` to convert
the species where a traced factor exists. The full pipeline is
`dr_add_length_mid() |> dr_add_length_tl() |> dr_add_predicted_weight(length_col = "length_cm_tl")`.

## See also

[`dr_compare_length_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_compare_length_weight.md),
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md),
[`dr_add_length_tl`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_tl.md)
