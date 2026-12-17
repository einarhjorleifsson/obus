# Deprecated functions

**\[deprecated\]**

## Usage

``` r
dr_HL_length(hh, hl, species = NULL, haulval = NULL)

dr_HL_summary(hh, hl, species = NULL, haulval = NULL)

dr_HL_collapse(data, collapse, check = TRUE)

dr_add_length_mm(d)

dr_add_n_and_cpue(d)

dr_join_species(x, species = NULL)
```

## Arguments

- hh, hl, species, haulval, data, collapse, check, d, x:

  See the replacement.

## Details

These were renamed to follow the tidyverse naming rules (`snake_case`)
or removed from the exported surface because the book and its sister
projects barely used them.

- `dr_HL_length()`, `dr_HL_summary()`, `dr_HL_collapse()` are now
  [`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md),
  [`dr_hl_summary()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md)
  and
  [`dr_hl_collapse()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_collapse.md).

- `dr_add_length_mm()`: use
  [`dr_add_length_cm()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_cm.md)
  and multiply by 10, or take `length_mm` from
  [`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md).

- `dr_add_n_and_cpue()`:
  [`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
  and
  [`dr_hl_summary()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md)
  return `n_haul` and `n_hour`.

- `dr_join_species()`:
  [`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
  and
  [`dr_hl_summary()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md)
  attach the names; otherwise
  [`dplyr::left_join()`](https://dplyr.tidyverse.org/reference/mutate-joins.html)
  on `dr_con("species")`.
