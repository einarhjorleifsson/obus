# obus

{obus} is an experimental R package for the ICES DATRAS trawl-survey
data. Some of it may later move to a more official package.

## The data

The data are parquet files, published as two releases of
[mimisbrunnur](https://github.com/einarhjorleifsson/mimisbrunnur), built
from the same download:

- `raw-v2026.12`: the DATRAS exchange tables as
  [{opus}](https://github.com/einarhjorleifsson/opus) stores them, with
  ICES’s new field names and a data dictionary in each file.
- `tables-v2026.12`: what {obus} builds from them.

The tables release is under development: until the first stable release,
a file in it may be replaced in place, and each replacement is listed in
the release notes. The raw release is never replaced.

| Release | File | What it holds |
|----|----|----|
| raw | `HH`, `HL`, `CA`, `LT` | haul, length, age and litter records |
| raw | `datras-data-dict.html` | the data dictionary |
| tables | `HH`, `HL`, `CA` | the raw tables plus a haul key, `.id` |
| tables | `HL_length` | numbers at length, per haul and species |
| tables | `HL_summary` | totals per haul and species |
| tables | `species` | species names, from WoRMS |
| tables | `length_weight` | length–weight coefficients per species |
| tables | `length_type_conversion` | factors between length types |
| tables | `hl_flag`, `hl_flag_code` | HL records with issue codes, and what each code means |
| tables | `CPUEL`, `FL` | ICES’s CPUE-per-length and FlexFile products, as ICES serves them, plus `.id` |

A file’s address is the release address plus the file name, for example:

``` R
https://github.com/einarhjorleifsson/mimisbrunnur/releases/download/raw-v2026.12/HH.parquet
https://github.com/einarhjorleifsson/mimisbrunnur/releases/download/tables-v2026.12/HL_summary.parquet
```

A new build is a new pair of releases. A release is never changed, so an
analysis that names one can be repeated.

## Without {obus}

The files need no special software. Any tool that reads parquet can open
them.

In R, [arrow](https://github.com/apache/arrow/) reads a whole file into
memory:

``` r

tables <- "https://github.com/einarhjorleifsson/mimisbrunnur/releases/download/tables-v2026.12"
hh <- arrow::read_parquet(file.path(tables, "HH.parquet"))
dim(hh)
#> [1] 151426     70
```

[duckdbfs](https://github.com/cboettig/duckdbfs) queries a file where it
is, and
[`collect()`](https://dplyr.tidyverse.org/reference/compute.html) brings
only the rows you ask for into memory:

``` r

duckdbfs::open_dataset(file.path(tables, "HL_summary.parquet")) |>
  dplyr::filter(Survey == "NS-IBTS", Year == 2023) |>
  dplyr::collect() |>
  dplyr::glimpse()
#> Rows: 14,350
#> Columns: 16
#> $ .id                <chr> "NS-IBTS:2023:1:DK:26D4:GOV:89:20", "NS-IBTS:2023:1:GB-SCT:748S:GOV:40:…
#> $ Survey             <chr> "NS-IBTS", "NS-IBTS", "NS-IBTS", "NS-IBTS", "NS-IBTS", "NS-IBTS", "NS-I…
#> $ Year               <int> 2023, 2023, 2023, 2023, 2023, 2023, 2023, 2023, 2023, 2023, 2023, 2023,…
#> $ Quarter            <int> 1, 1, 3, 1, 3, 3, 1, 1, 3, 1, 1, 3, 3, 3, 3, 1, 3, 3, 1, 3, 1, 1, 3, 1,…
#> $ Valid_Aphia        <int> 126426, 127139, 127251, 126444, 150630, 127141, 126822, 127137, 127139,…
#> $ latin              <chr> "Engraulis encrasicolus", "Limanda limanda", "Helicolenus dactylopterus…
#> $ species            <chr> "anchovy", "common dab", "blackbelly rosefish", "Norway pout", "lesser …
#> $ rank               <chr> "Species", "Species", "Species", "Species", "Species", "Species", "Spec…
#> $ n_totalnumber      <dbl> 1.000000, 77.000000, 1.000000, 3.000000, 4.000000, 1.002333, 1.000000, …
#> $ n_totalnumber_hour <dbl> 2.000000, 154.000000, 2.000000, 7.200000, 9.230769, 1.940000, 2.000000,…
#> $ n_haul             <dbl> 1.000000, 77.000000, 1.000000, 3.000000, 4.000000, 1.002333, 1.000000, …
#> $ w_haul             <dbl> 14.00000, 5003.00000, 70.00000, 34.16667, 58.00000, 206.15000, 83.00000…
#> $ w_hour             <dbl> 28.0000, 10006.0000, 140.0000, 82.0000, 133.8462, 399.0000, 166.0000, 5…
#> $ n_measured         <dbl> 1, 77, 1, NA, 4, NA, 1, 6, 82, 2, 45, 10, 1, 244, 0, NA, 8, 4, NA, 58, …
#> $ p_females          <dbl> NA, NA, NA, NA, NA, NA, NA, NA, NA, 0.5000000, 0.4888889, NA, 1.0000000…
#> $ SpeciesValidity    <chr> "1", "1", "1", "1", "1", "1", "1", "1", "1", "1", "1", "0", "1", "1", "…
```

In Python, `pandas` (with `pyarrow`) reads a file from its address:

``` python
import pandas as pd

tables = "https://github.com/einarhjorleifsson/mimisbrunnur/releases/download/tables-v2026.12"
hh = pd.read_parquet(f"{tables}/HH.parquet")
ns_2023 = pd.read_parquet(f"{tables}/HL_summary.parquet",
                          filters=[("Survey", "==", "NS-IBTS"), ("Year", "==", 2023)])
```

`pandas` downloads the whole file; `filters` only limits what it keeps.

## With {obus}

``` r

# install.packages("remotes")
remotes::install_github("einarhjorleifsson/obus")
```

[`dr_get()`](https://einarhjorleifsson.github.io/obus/reference/dr_get.md)
reads a table into memory, optionally for some surveys, years and
quarters:

``` r

library(obus)
library(dplyr)

hh <- dr_get("HH", survey = "NS-IBTS", years = 2023)
dim(hh)
#> [1] 673  70
```

[`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
opens a file from the tables release, and
[`dr_con_raw()`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md)
from the raw release. Both give a table that stays on the server until
you [`collect()`](https://dplyr.tidyverse.org/reference/compute.html)
it:

``` r

dr_con("HL_summary") |>
  filter(Survey == "NS-IBTS", Year == 2023, Quarter == 1,
         latin == "Gadus morhua") |>
  select(.id, n_totalnumber, w_haul) |>
  collect()
#> # A tibble: 233 × 3
#>    .id                                  n_totalnumber w_haul
#>    <chr>                                        <dbl>  <dbl>
#>  1 NS-IBTS:2023:1:DK:26D4:GOV:10:2                 40   7530
#>  2 NS-IBTS:2023:1:GB-SCT:748S:GOV:33:33             4   6600
#>  3 NS-IBTS:2023:1:NL:64T2:GOV:40E919:19             2    482
#>  4 NS-IBTS:2023:1:NO:58G2:GOV:60014:14              1   1740
#>  5 NS-IBTS:2023:1:GB-SCT:748S:GOV:57:57            35  62700
#>  6 NS-IBTS:2023:1:SE:77SE:GOV:27:25                14   1260
#>  7 NS-IBTS:2023:1:NO:58G2:GOV:60023:23              5   1960
#>  8 NS-IBTS:2023:1:DK:26D4:GOV:152:35                1   1508
#>  9 NS-IBTS:2023:1:GB-SCT:748S:GOV:38:38             1   1200
#> 10 NS-IBTS:2023:1:GB-SCT:748S:GOV:25:25            14  68600
#> # ℹ 223 more rows
```

## Read more

- [Two catch tables for
  DATRAS](https://einarhjorleifsson.github.io/obus/articles/catch-tables.html):
  why HL needs reshaping, and what the two tables hold.
- [The tables, column by
  column](https://einarhjorleifsson.github.io/obus/articles/tables.html):
  every table obus derives, its columns and its codes.
- [How the catch tables are
  built](https://einarhjorleifsson.github.io/obus/articles/building-the-tables.html):
  every step, from the raw records.
- [Plots from the catch
  tables](https://einarhjorleifsson.github.io/obus/articles/plots.html):
  abundance, length and maps in a few lines.
