# Compare modelled catch weight against the measured catch weight

Cross-checks the length-weight prediction against the independent
*measured* weight obus already carries. For each haul \\\times\\ species
the modelled total – \\\sum\_{\mathrm{lengths}} n\\haul \cdot a \cdot
L^{b}\\, summed over
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)'s
rows – is compared with `w_haul` from
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md),
which derives from the reported `SpeciesCategoryWeight`. The two are
computed from different fields by different routes, so their agreement
is a genuine test rather than a restatement.

## Usage

``` r
dr_compare_length_weight(len, smry, lw = NULL, tol = 0.25, flag = FALSE)
```

## Arguments

- len:

  A length table from
  [`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
  or `dr_con("HL_length")`. Pre-filter (to one survey, year or species)
  before calling for a scoped comparison.

- smry:

  The matching haul summary from
  [`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
  or `dr_con("HL_summary")`, filtered the same way.

- lw:

  Coefficient lookup, as for
  [`dr_add_predicted_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md).

- tol:

  Tolerance band on the modelled/measured ratio. Default `0.25`, i.e.
  \\\pm\\25%.

- flag:

  Logical. `FALSE` (default) returns a one-row summary; `TRUE` returns
  the per-haul \\\times\\ species comparison (`.id`, `Valid_Aphia`,
  `w_modelled`, `w_measured`, `ratio`, `lw_source`, `.within_tol`),
  which is the form to group by `lw_source` when grading the tiers.

## Value

A one-row data frame – `n_compared`, `n_outside`, `pct_outside`,
`median_ratio`, `tol`, `n_ambiguous_excluded` – or, with `flag = TRUE`,
the per-group comparison.

## Details

**A mismatch is surfaced, never resolved.** A discrepancy can mean the
coefficients are wrong *or* that the reported weight is wrong – some
surveys' reported weight barely correlates with the length-reconstructed
weight – and there is no principled way to pick a winner between two
independent measurements. This function reports; it never edits either
quantity.

**Ambiguous groups are excluded, not summed.**
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
is grained by `.id` \\\times\\ `Valid_Aphia` \\\times\\
`SpeciesValidity`, and where a group splits across record types the
reported weight is often the same species-level total repeated rather
than a real partition – summing it would double-count. Unlike
`TotalNumber`, `SpeciesCategoryWeight` has no per-row arithmetic check
that can tell the two apart, so those groups are dropped from the
comparison and counted in the result instead. Archive-wide this is about
0.05% of groups.

## See also

[`dr_add_predicted_weight`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md),
[`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md),
[`dr_hl_summary`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
