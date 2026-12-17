# How the catch tables are built

This article describes how
[obus](https://einarhjorleifsson.github.io/obus/) builds its two catch
tables from the DATRAS exchange records. It is for anyone who wants to
check the method or build the same tables elsewhere.

Two functions do the work,
[`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
and
[`dr_hl_summary()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md).
The script `data-raw/DATASET_products.R` runs them on the whole archive.
Every step is a [dplyr](https://dplyr.tidyverse.org) verb that runs
inside DuckDB, and nothing is loaded into R until the result is written
to a file.
[`dplyr::show_query()`](https://dplyr.tidyverse.org/reference/explain.html)
prints the database query behind any step.

``` r

library(obus)
library(dplyr)
```

## Inputs

The inputs are the HH and HL records of the raw archive, which
[opus](https://github.com/einarhjorleifsson/opus) downloads from DATRAS
and stores with ICES’s field names.
[`dr_con_raw()`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md)
reads them. Both tables are built from the same two inputs:

``` r

hh <- dr_con_raw("HH") |> dr_add_id()
hl <- dr_con_raw("HL") |> dr_add_id()

HL_length  <- dr_hl_length(hh, hl)
HL_summary <- dr_hl_summary(hh, hl)
```

Nothing is filtered out. Every haul is kept whatever its `HaulValidity`,
and every record whatever its `SpeciesValidity`. The user chooses.

## Step 1. A key for each haul

[`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
gives each haul a key, `.id`: eight fields joined with `:`.

    Survey:Year:Quarter:Country:Platform:Gear:StationName:HaulNumber
    NS-IBTS:2017:3:DK:26D4:GOV:68:33

A missing field is written `NA`, so every key has eight fields and
splits back into them. `NA` is used, not `-9`, because the archive holds
the field as missing. The key is
[obus](https://einarhjorleifsson.github.io/obus/)’s, not ICES’s, and it
matches `{DATRAS}`’s `haul.id` character for character. The build checks
that `.id` is unique in HH before anything else is done.

[`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
needs the current field names. Rename a table with the old names with
[`opus::op_rename()`](https://rdrr.io/pkg/opus/man/op_rename.html)
first.

## Step 2. Haul fields on each HL record

Each HL record gets five fields from its haul in HH, joined on `.id`:
`Survey`, `Year`, `Quarter`, `DataType` and `HaulDuration`. The last two
are needed to raise the counts. A record whose haul is missing from HH
is left out; the build script reports how many there are.

## Step 3. Length

`LengthClass` is the lower edge of a length class. `LengthCode` gives
its unit and its width:

| `LengthCode` | Unit of `LengthClass` | `length_mm`        | `accuracy` (cm) |
|--------------|-----------------------|--------------------|-----------------|
| `.`          | mm                    | `LengthClass`      | 0.1             |
| `0`          | mm                    | `LengthClass`      | 0.5             |
| `1`          | cm                    | `LengthClass` × 10 | 1               |
| `2`          | cm                    | `LengthClass` × 10 | 2               |
| `5`          | cm                    | `LengthClass` × 10 | 5               |

`length_cm` is `length_mm` / 10. Any other code gives `NA`.

## Step 4. Raising the counts

`NumberAtLength` counts the fish measured. It is raised to the whole
haul with `SubsamplingFactor`, and the rule depends on `DataType`:

| `DataType` | `n_haul`, fish in the haul | `n_hour`, fish per hour |
|----|----|----|
| R, S, P | `NumberAtLength` × `SubsamplingFactor` | `n_haul` / `HaulDuration` × 60 |
| C | `NumberAtLength` × `SubsamplingFactor` × `HaulDuration` / 60 | `NumberAtLength` × `SubsamplingFactor` |
| anything else | `NA` | `NA` |

Under C, `NumberAtLength` is already a number per hour, so the haul
count is worked back from the rate.

- A missing `SubsamplingFactor` gives `NA`, not 1. ICES makes the field
  mandatory, so its absence is not taken to mean “no sub-sampling”.
- A `HaulDuration` of zero or less gives `NA` for whichever value would
  need it.

## HL_length

`HL_length` takes the HL records that have a `LengthClass` and a
`NumberAtLength` other than zero, raised as in Step 4. It then sums them
to one row per:

    .id × Valid_Aphia × length_mm × accuracy × LengthType × SpeciesSex ×
    DevelopmentStage × SpeciesValidity

| Column | How it is made |
|----|----|
| `n_haul`, `n_hour` | sum of the raised values; `NA` if every value in the row is `NA` |
| `n_measured` | sum of `NumberAtLength` as submitted; `NA` under `DataType` C, where it is a rate |
| `length_mm`, `length_cm`, `accuracy` | Step 3 |
| `latin`, `species`, `rank` | joined from the `species` table on `Valid_Aphia` |

The sum removes `SpeciesCategory` and `SubsamplingFactor`. A row can
therefore combine records from different sub-sampling categories, raised
by different factors.

## HL_summary

`HL_summary` has one row per `.id` × `Valid_Aphia` × `SpeciesValidity`,
for every species recorded in the haul, measured or not. Its columns
come from three places.

### Numbers, from `TotalNumber`

`TotalNumber` is meant to be one total per category, where a category is
a haul, species, sex, development stage and sub-sampling category. Some
submissions instead repeat one species total on every sex row or every
category. Summing those would count the same fish several times. So:

1.  Take one `TotalNumber` for each haul, species, record type,
    category, sex and development stage.
2.  Raise that group’s length records (Step 4) and add them up. If the
    total matches to within half a fish, it is the group’s own total and
    is kept.
3.  A total that does not match is taken once for each distinct value
    within the haul, species and record type, unless a kept total has
    the same value.
4.  Add up what is kept. This is `n_totalnumber`.

Under C, `TotalNumber` is a number per hour: `n_totalnumber_hour` is
`TotalNumber`, and `n_totalnumber` is `TotalNumber` × `HaulDuration` /
60. Otherwise `n_totalnumber_hour` is `n_totalnumber` / `HaulDuration` ×
60.

### Weight, from `SpeciesCategoryWeight`

Take each distinct `SpeciesCategoryWeight` within a haul, species,
record type and category, and add them up. This is `w_haul`, in grams.
`w_hour` follows the same `DataType` rule as the numbers.

- Sex and development stage are left out of this step, because
  submissions repeat one weight on all of those rows.
- Under `DataType` P, the category is the main category: the first digit
  of `SpeciesCategory`. Sub-categories `11`, `12` and `13` share the
  weight of category `1`.

### From the length records

| Column | How it is made |
|----|----|
| `n_haul` | sum of the raised length records; `NA` if any of them cannot be raised |
| `n_measured` | sum of `NumberAtLength`; `0` if the species has no length records; `NA` under `DataType` C |
| `p_females` | raised females (`F` and berried `B`) over raised females and males; `NA` if no fish was sexed |

`n_totalnumber` and `n_haul` are two routes to the same number: the
total as submitted, and the total rebuilt from the lengths. They are
kept side by side and not reconciled. For most fish they agree.

## Checks

Two checks run when this page is built.

`n_haul` in `HL_length`, added up to `HL_summary`’s rows, gives
`HL_summary`’s `n_haul`, over the whole archive:

``` r

dr_con("HL_length") |>
  group_by(.id, Valid_Aphia, SpeciesValidity) |>
  summarise(n_from_lengths = sum(n_haul, na.rm = TRUE),
            n_ok = sum(as.integer(!is.na(n_haul)), na.rm = TRUE),
            n_rows = n(), .groups = "drop") |>
  mutate(n_from_lengths = if_else(n_ok < n_rows, NA_real_, n_from_lengths)) |>
  inner_join(dr_con("HL_summary") |> select(.id, Valid_Aphia, SpeciesValidity, n_haul),
             by = c(".id", "Valid_Aphia", "SpeciesValidity"), na_matches = "na") |>
  summarise(groups = n(),
            differ = sum(as.integer(abs(n_from_lengths - n_haul) > 1e-6), na.rm = TRUE),
            one_missing = sum(as.integer(is.na(n_from_lengths) != is.na(n_haul)))) |>
  collect()
#> # A tibble: 1 × 3
#>    groups differ one_missing
#>     <dbl>  <dbl>       <dbl>
#> 1 1944594      0           0
```

Rebuilding one survey-year from the raw records gives the published
tables exactly. For BITS 2020:

``` r

hh <- dr_con_raw("HH") |> filter(Survey == "BITS", Year == 2020) |> dr_add_id()
hl <- dr_con_raw("HL") |> filter(Survey == "BITS", Year == 2020) |> dr_add_id()

rebuilt <- dr_hl_summary(hh, hl) |>
  collect() |>
  arrange(.id, Valid_Aphia, SpeciesValidity)
published <- dr_con("HL_summary") |>
  filter(Survey == "BITS", Year == 2020) |>
  collect() |>
  arrange(.id, Valid_Aphia, SpeciesValidity)

all.equal(rebuilt[names(published)], published, check.attributes = FALSE)
#> [1] TRUE
```

The package tests check the rest:

- no key occurs twice in either table, on test data and on the published
  files;
- the code gives the same answer in memory and in DuckDB.

The second matters because R and DuckDB differ in four places, and each
once gave a wrong number:

- **Joins.** SQL never matches `NA` to `NA`, so a join on a field that
  can be missing drops those rows. `SpeciesSex` is missing in 55% of HL.
  Such joins use `na_matches = "na"`.
- **Sums.** `sum(x, na.rm = TRUE)` over nothing but `NA` is `0` in R and
  `NULL` in SQL. Every sum counts its non-missing values and returns
  `NA` when there are none.
- **A name reused in
  [`summarise()`](https://dplyr.tidyverse.org/reference/summarise.html).**
  In R, a later line sees a column changed earlier in the same
  [`summarise()`](https://dplyr.tidyverse.org/reference/summarise.html);
  in SQL it sees the original. The builders rename a column before they
  sum it.
- **[`paste()`](https://rdrr.io/r/base/paste.html) with `NA`.** R writes
  `"NA"`; DuckDB leaves the field out. `.id` is built by a helper that
  writes `"NA"` first, so it comes out the same in both.
