# Check coverage: a whole submission with no catch records

For each submission (survey, country, year and quarter), whether any of
its hauls has a catch record in HL, and whether any has a length
measurement. Hauls whose catches were never submitted enter an analysis
as hauls that caught nothing; a submission that lost its catch records
turns into a run of zeros that looks like a collapse.

## Usage

``` r
dr_check_coverage(data)
```

## Arguments

- data:

  Hauls, lazy or in memory: usually `dr_con("HH")`, optionally filtered.
  Needs `.id`, `Survey`, `Year`, `Quarter` and `Country`.

## Value

A table, lazy if `data` is, with `check`, `Survey`, `Year`, `Quarter`,
`Country`, `observed`, `threshold` and `pass`.

## Details

Two codes, one row per submission:

- `COV_NO_RECORDS`: `observed` is the share of the submission's hauls
  with any HL record, and `pass` is `FALSE` where it is 0.

- `COV_NO_LENGTHS`: `observed` is the share with a length row, and
  `pass` is `FALSE` where it is 0: totals only, so the submission's
  length distributions are unknown rather than empty. `NA` where the
  submission has no catch records at all.

`threshold` is 0. The check is `{DATRASextra}`'s `clean_datras()`'s,
which lists survey-year-quarters with hauls and no length records.
BITS's stations with no oxygen (`HaulValidity` N) are zero catches by
design, so a submission of nothing else fails `COV_NO_RECORDS`
correctly; filter on `HaulValidity` first to leave them out. Only the
hauls passed in count towards a submission.

## See also

[`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md).

## Examples

``` r
if (FALSE) { # \dontrun{
dr_con("HH") |>
  dplyr::filter(HaulValidity %in% c("V", "N")) |>
  dr_check_coverage() |>
  dplyr::filter(!pass) |>
  dplyr::collect()
} # }
```
