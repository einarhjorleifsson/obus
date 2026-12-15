# Two catch tables for DATRAS

``` r

library(obus)
library(dplyr)
library(ggplot2)
```

`HL_length` and `HL_summary` are two tables that
[obus](https://einarhjorleifsson.github.io/obus/) derives from the
DATRAS HL record. `HL_length` holds raised numbers at length, per haul
and species. `HL_summary` holds one row per species in each haul, with
the submitted totals beside the totals rebuilt from the lengths.

Nearly every DATRAS analysis builds something like them first, in its
own code, and HL’s layout makes that easy to get wrong. Published code,
some of it from ICES’s own working groups, sums totals that are repeated
on every row, takes the measured sub-sample for the catch, and counts
rows as fish ([below](#what-is-wrong-with-hl)). This article argues that
ICES should build the two tables once and serve them next to CPUEL, so
that nobody has to. Two results show the tables can carry that. Built
from them alone, [obus](https://einarhjorleifsson.github.io/obus/)
computes CPUEL’s quantity for all 29 surveys, where ICES serves it for
8, and agrees with it on most counts where both exist. And `{DATRAS}`
and [DATRASextra](https://tokami.github.io/DATRASextra/) run on the
tables unmodified and give the same stratified index to every digit. If
ICES served these tables,
[`{obus}`](https://github.com/einarhjorleifsson/obus) would not need to
exist.

## Why HL needs reshaping

HL is a faithful record of what a country submitted for a haul. It is an
awkward table to analyse from, and every analysis reshapes it first.
Each feature below comes with published code that misreads it, and with
how much the misreading matters in the archive. The links go to the
line, at the commit that was read.

### Three tallies on one row

HL records three tallies on one row:

| Tally | Columns | What it counts |
|----|----|----|
| by length | `LengthClass`, `NumberAtLength` | fish in each length class |
| of the sub-sample | `SubsampledNumber`, `SubsamplingFactor`, `SubsampleWeight` | what was examined, and how it scales to the catch |
| of the catch | `TotalNumber`, `SpeciesCategoryWeight` | what came aboard |

Only the length tally has a row per value. The sub-sample and catch
tallies are one value per category, repeated on every length row of that
category. Wickham ([Wickham 2014](#ref-wickham2014tidy)) calls this
storing several observational units in one table. The practical rule:
**never sum `TotalNumber` or `SpeciesCategoryWeight` down the length
rows.** A species in a haul has a median of 4 length rows, so a total
summed down them is counted about that many times.

Code that sums a repeated total:

- `NeAtlIBTS64` reports the number caught per species as the sum of
  `TotalNumber` over every length row it downloaded
  ([`SpeciesHLperYear.R`](https://github.com/Franvgls/NeAtlIBTS64/blob/4643bf5871ab8bcdbd89bb3e32f7cf49209eb8ae/R/SpeciesHLperYear.R#L113)).
- ICES WKBPLAICE 2024 takes the weight per fish,
  `CatCatchWgt / TotalNo`, on each length row and sums it down the rows
  as the haul’s catch weight
  ([`data_surveys.R`](https://github.com/shfischer/WKBPLAICE2024_ple.27.7e_data/blob/92a959a4902fa0484cf6d351046243caed529e4f/data_surveys.R#L69-L71)).
  That equals the catch weight only where every length row holds one
  fish. In the series it reads, that is 46% of hauls; in 33% the weight
  is off by more than a quarter.
- ICES WGCEPH takes a haul’s `TotalNo` once where all its rows agree,
  but where they differ it sums `TotalNo` over every row, so each sex’s
  total is counted once per length row
  ([`Octopodidae_SurveyScript_WGCEPH_DATRAS.R`](https://github.com/ices-eg/wg_WGCEPH/blob/616d8fdac2a70ebc2c01959df41547004d6e2292/DATRAS/Code/Octopodidae_SurveyScript_WGCEPH_DATRAS.R#L239-L248)).

The three can also describe different things. Under pseudo-category
sampling (`DataType` P) the raising factor belongs to the sub-category,
and the total and weight to the main category above it. Across every P
main category that was split into several sub-categories:

``` r

dr_con("HL") |>
  inner_join(dr_con("HH") |> select(.id, DataType), by = ".id") |>
  filter(DataType == "P", !is.na(SpeciesCategory)) |>
  mutate(main_category = substr(SpeciesCategory, 1, 1)) |>
  distinct(.id, Valid_Aphia, SpeciesValidity, main_category, SpeciesCategory,
           SubsamplingFactor, TotalNumber, SpeciesCategoryWeight) |>
  group_by(.id, Valid_Aphia, SpeciesValidity, main_category) |>
  summarise(sub_categories = n_distinct(SpeciesCategory),
            factors = n_distinct(SubsamplingFactor),
            totals  = n_distinct(TotalNumber),
            weights = n_distinct(SpeciesCategoryWeight), .groups = "drop") |>
  filter(sub_categories > 1) |>
  summarise(main_categories = n(),
            factor_varies   = sum(as.integer(factors > 1)),
            total_constant  = sum(as.integer(totals == 1)),
            weight_constant = sum(as.integer(weights == 1))) |>
  collect()
#> # A tibble: 1 × 4
#>   main_categories factor_varies total_constant weight_constant
#>             <dbl>         <dbl>          <dbl>           <dbl>
#> 1            1577          1576           1561            1565
```

In almost all of them the factor changes between sub-categories while
the total and the weight stay the same. ICES’s identity
`TotalNumber = SubsampledNumber × SubsamplingFactor` cannot hold there.

### A count of the sub-sample, on a row per length class

`NumberAtLength` counts the fish measured. Where only part of the catch
was measured, it stands for the catch only after it is multiplied by
`SubsamplingFactor`, which is above 1 on 15% of length rows. And a row
is a length class, not a fish.

Code that reads the sub-sample as the catch, or a row as a fish:

- ICES WKFISHDISH, and the analysis behind its manuscript, keep
  `NumberAtLength` and drop the factor, then predict the weight per haul
  from the unraised counts
  ([`02_organise_into_database.R`](https://github.com/ices-eg/wk_WKFISHDISH/blob/d170b6848814e5c3617b8a658f22c42088e5a577/scripts/02_organise_into_database.R#L64-L66),
  [`utilities.R`](https://github.com/ices-eg/wk_WKFISHDISH/blob/d170b6848814e5c3617b8a658f22c42088e5a577/scripts/utilities.R#L189);
  [`datras-db.R`](https://github.com/ices-eg/wkfishdish-manuscript-analysis/blob/1ce4971f946362d49947e8d461d298499f881849/bootstrap/datras-db.R#L68)).
  Every sub-sampled catch in the surveys they read is under-counted by
  its factor.
- ICES’s web-services demo sums `NumberAtLength` per haul without the
  factor
  ([`a_bit_of_fun.R`](https://github.com/ices-tools-dev/webservicesDemo/blob/664199f4c5a6c19004bd4e61a9d3876660c5e356/examples/a_bit_of_fun.R#L28)).
- WKBPLAICE 2024’s numbers per haul are unraised too
  ([`data_surveys.R`](https://github.com/shfischer/WKBPLAICE2024_ple.27.7e_data/blob/92a959a4902fa0484cf6d351046243caed529e4f/data_surveys.R#L70)).
  There it does no harm: no factor in the series it reads is above 1.
- `martinpastoors/datras` builds numbers at length per haul and species
  by counting rows,
  [`n()`](https://dplyr.tidyverse.org/reference/context.html), instead
  of summing the counts on them
  ([`datras index.r`](https://github.com/martinpastoors/datras/blob/b644c98ff87f76d3cedee28117f8149d47f74047/R/datras%20index.r#L58-L59)),
  so a length class holding forty fish counts as one.

### Numbers whose meaning is in another column

- **`NumberAtLength`** is a count of fish measured under most
  conventions. Under `DataType` C it is already raised and scaled to one
  hour of towing, so it is a catch rate. `DataType` is in HH, not HL. C
  covers 33% of hauls, and 88% of C hauls are shorter than an hour, so
  the rate is usually larger than the number caught. Most surveys use
  one convention throughout, so the difference shows only between
  surveys.
- **`LengthClass`** is the lower edge of a length class. `LengthCode`
  gives both its unit and its width: `.` is 1 mm, `0` is 5 mm, and `1`,
  `2` and `5` are 1, 2 and 5 cm (the archive holds no `2`). The choice
  belongs to the programme, so one species arrives at several widths:

``` r

widths <- dr_con("HL") |>
  filter(Valid_Aphia %in% c(126436, 126417), !is.na(LengthCode), LengthCode != "-9") |>
  left_join(dr_con("species") |> select(Valid_Aphia, species), by = "Valid_Aphia") |>
  count(species, LengthCode) |>
  mutate(class_width = case_when(LengthCode == "." ~ "1 mm", LengthCode == "0" ~ "5 mm",
                                 LengthCode == "1" ~ "1 cm", LengthCode == "2" ~ "2 cm",
                                 LengthCode == "5" ~ "5 cm")) |>
  arrange(species, desc(n)) |>
  collect()
widths
#> # A tibble: 7 × 4
#>   species          LengthCode      n class_width
#>   <chr>            <chr>       <dbl> <chr>      
#> 1 Atlantic cod     1          606571 1 cm       
#> 2 Atlantic cod     .          122394 1 mm       
#> 3 Atlantic cod     0            5308 5 mm       
#> 4 Atlantic cod     5            3381 5 cm       
#> 5 Atlantic herring 0          669478 5 mm       
#> 6 Atlantic herring .          191758 1 mm       
#> 7 Atlantic herring 1           12257 1 cm
```

At equal abundance a 5 cm class collects more fish than a 1 mm class, so
pooling a species across surveys, as a stratified index does, pools
counts that are not comparable. In 20 surveys the code also changes
within the series.

Code that reads one of these from the wrong column:

- WKFISHDISH and the web-services demo convert lengths to millimetres by
  multiplying by 10 when `LengthCode` is `1` and by 1 otherwise
  ([`02_organise_into_database.R`](https://github.com/ices-eg/wk_WKFISHDISH/blob/d170b6848814e5c3617b8a658f22c42088e5a577/scripts/02_organise_into_database.R#L59),
  [`a_bit_of_fun.R`](https://github.com/ices-tools-dev/webservicesDemo/blob/664199f4c5a6c19004bd4e61a9d3876660c5e356/examples/a_bit_of_fun.R#L10)),
  so a 5 cm class is read as millimetres and the fish is a tenth of its
  length. Code `5` is rare: 5,079 rows, all from NS-IBTS, 67% of them
  cod.
- ICES’s R version of the CPUEL procedure keeps a C record as a rate for
  numbers per hour, but computes numbers per km² for every record as
  `NumberAtLength` × factor divided by the haul’s swept area
  ([`CPUE_per_length_per_hour_and_swept_area.R`](https://github.com/ices-tools-prod/DATRAS/blob/7bcc030b34d72d450a6d245c06521c22f38ebfbf/CPUE_per_length_per_hour_and_swept_area.R#L75-L87)).
  For a C record that divides a rate per hour by an area. The script is
  written for beam-trawl surveys, and no beam-trawl haul in the archive
  is recorded under C, so the error never fires.

### Each submitter uses a corner of the format

The format is wide enough to hold every sampling practice in the
community. Each platform uses a small part of it. Among platforms with
at least 5,000 length rows:

``` r

pl <- dr_con("HL") |>
  inner_join(dr_con("HH") |> select(.id, DataType), by = ".id") |>
  group_by(Country, Platform) |>
  summarise(rows           = n(),
            data_types     = n_distinct(DataType),
            length_codes   = n_distinct(LengthCode),
            category_codes = n_distinct(SpeciesCategory), .groups = "drop") |>
  filter(rows >= 5000) |>
  summarise(platforms                  = n(),
            recording_one_way_only     = sum(as.integer(data_types == 1)),
            most_data_types_by_any_one = max(data_types),
            most_category_codes_by_any_one = max(category_codes)) |>
  collect()
pl
#> # A tibble: 1 × 4
#>   platforms recording_one_way_only most_data_types_by_any_one most_category_codes_by_any_one
#>       <dbl>                  <dbl>                      <dbl>                          <dbl>
#> 1        98                     81                          3                             10
```

81 of the 98 record their catch under one `DataType` only, and none uses
more than 3 of the 4 conventions. A submitter has little reason to learn
the parts of the format they never use, and those are the parts most
likely to be filled in wrongly.

### Everyone does it again

The code above is part of a wider pattern. These are the codebases that
build the same table, numbers per haul and species, in a sample of
DATRAS-related repositories on GitHub, mostly from ICES’s own
organisations:

| Codebase | Raising by the factor | `DataType` C | Missing factor | Sums to |
|----|----|----|----|----|
| `{DATRAS}` (DTU Aqua) ([Kristensen and Berg 2023](#ref-kristensen2023datraspkg)) | [`read_datras.R`](https://github.com/DTUAqua/DATRAS/blob/ec6d405f21dd5da1a1f5dd8e6d1efdbeb4d985a7/DATRAS/R/read_datras.R#L590-L592) | × `HaulDur`/60 | 1 | haul × length, one species at a time ([`addSpectrum()`](https://github.com/DTUAqua/DATRAS/blob/ec6d405f21dd5da1a1f5dd8e6d1efdbeb4d985a7/DATRAS/R/read_datras.R#L746)) |
| [DATRASextra](https://tokami.github.io/DATRASextra/) (DTU Aqua) | `{DATRAS}`’s ([`read_write.R`](https://github.com/tokami/DATRASextra/blob/1a6a65dcba92c3167c6abce6566f61b335dee3c4/R/read_write.R#L255)) | as `{DATRAS}` | as `{DATRAS}` | haul × species × length ([`formatting.R`](https://github.com/tokami/DATRASextra/blob/1a6a65dcba92c3167c6abce6566f61b335dee3c4/R/formatting.R#L508-L518)) |
| `{surveyIndex}` | `{DATRAS}`’s | as `{DATRAS}` | as `{DATRAS}` | haul × length, one species at a time ([`fixAgeGroup.R`](https://github.com/casperwberg/surveyIndex/blob/ff0a520e92aa1073ac2d9e5997e5a791653d74b1/surveyIndex/R/fixAgeGroup.R#L33)) |
| ICES WKNSCS 2022 | `{DATRAS}`’s, checked against its own product ([`functions_survey_indices.R`](https://github.com/ices-eg/wk_WKNSCS-2022/blob/8283f099303926186e4c4738e0f3d7809f8d718a/Plaice27_420/00_Survey_indices/functions_survey_indices.R#L105)) | as `{DATRAS}` | as `{DATRAS}` | haul, one species ([`functions_survey_indices.R`](https://github.com/ices-eg/wk_WKNSCS-2022/blob/8283f099303926186e4c4738e0f3d7809f8d718a/Plaice27_420/00_Survey_indices/functions_survey_indices.R#L114)) |
| ICES’s R version of the CPUEL procedure | [`CPUE_per_length_per_hour_and_swept_area.R`](https://github.com/ices-tools-prod/DATRAS/blob/7bcc030b34d72d450a6d245c06521c22f38ebfbf/CPUE_per_length_per_hour_and_swept_area.R#L72-L84) | kept as a rate | 1 | not summed; one row per HL record |
| Marine Scotland’s groundfish QA pipeline | [`7_Species_QA`](https://github.com/ices-tools-dev/MSFD-QA-GFSM-A-DP/blob/7b07aa44e7dfbf1a4551c3e6fd21100303c7c670/2017_moriarty_version/7_Species_QA#L940-L942) | × `HaulDur`/60, no factor | `NA` | haul × species × length × record status ([`9_Baseline_Bio_DP`](https://github.com/ices-tools-dev/MSFD-QA-GFSM-A-DP/blob/7b07aa44e7dfbf1a4551c3e6fd21100303c7c670/2017_moriarty_version/9_Baseline_Bio_DP#L355-L359)) |
| FishGlob | [`get_datras.R`](https://github.com/fishglob/FishGlob_data/blob/972e7a5e80d4caddd4557d877e2435916abd66b3/cleaning_codes/get_datras.R#L373-L374) | × `HaulDur`/60 | `NA` | haul × taxon ([`get_datras.R`](https://github.com/fishglob/FishGlob_data/blob/972e7a5e80d4caddd4557d877e2435916abd66b3/cleaning_codes/get_datras.R#L812-L816)) |
| ICES WGBEAM | [`compute_age_index.R`](https://github.com/ices-eg/wg_WGBEAM/blob/c0db9d44866d62ec1a6d055aa887fd6fd20fbfaa/aged_data_analysis/2023_comparison_age_based_index/R/process_data/compute_age_index.R#L24-L25) | not handled | `NA` | haul × length, one species |
| `{FishData}` | [`download_datras.R`](https://github.com/James-Thorson/FishData/blob/fc54a1cd4e71dc2d46de4bff5569e439307a6c58/R/download_datras.R#L105-L111) | × `HaulDur`/60, no factor | `NA` | haul × species |
| `NeAtlIBTS64` | [`IBTSGetSpeciesCPUE.R`](https://github.com/Franvgls/NeAtlIBTS64/blob/4643bf5871ab8bcdbd89bb3e32f7cf49209eb8ae/R/IBTSGetSpeciesCPUE.R#L339-L342) | kept as a rate | not handled | haul, one species at a time ([`IBTSGetSpeciesCPUE.R`](https://github.com/Franvgls/NeAtlIBTS64/blob/4643bf5871ab8bcdbd89bb3e32f7cf49209eb8ae/R/IBTSGetSpeciesCPUE.R#L396-L398)) |
| `martinpastoors/datras` | [`tidy_hl.R`](https://github.com/martinpastoors/datras/blob/b644c98ff87f76d3cedee28117f8149d47f74047/R/tidy_hl.R#L50-L60) | per hour for `R` only | `NA` | haul × species × length, counting rows |
| ICES WGCEPH | none; uses `TotalNo` | – | – | haul, one species at a time |
| ICES WKBPLAICE 2024 | none | not handled | – | haul, one species |
| ICES WKFISHDISH | none | not handled | – | haul, one species at a time |
| ICES web-services demo | none | not handled | – | haul, one species |

They differ on `DataType` C, on a missing factor, on repeated totals and
on what they sum over, and each difference changes the numbers. The rest
of the sample that touches DATRAS catch data builds no such table: it
downloads, checks or reformats the records, uses only CA or haul
positions, or reads ICES’s CPUEL instead.

### What the build settles once

The two tables resolve these conventions once, the same way for every
survey, following ICES’s written procedure:

| Convention | A flat read of HL | The two tables |
|----|----|----|
| `NumberAtLength` counts a sub-sample | the sub-sample taken for the catch | `n_haul` is raised by `SubsamplingFactor`; `n_measured` keeps the count measured |
| `DataType` C reports an hourly rate | a rate summed as a count | `n_haul` and `n_hour` account for C; `n_measured` is `NA` under C |
| `SubsamplingFactor` is missing | assumed to be 1, as `{DATRAS}` does | `n_haul` is `NA`, because ICES makes the field mandatory |
| `LengthClass` is in mm or cm, per `LengthCode` | a tenfold error | `length_mm`, `length_cm` and `accuracy` |
| `LengthClass` is a lower bound | weights predicted from it are biased low, since (W = aL^b) is convex | kept as the bound; [`dr_add_length_mid()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md) adds the midpoint |
| totals repeat across length rows, sex rows and sub-sampling categories | the same fish counted several times | one total per species and record type, in `HL_summary` |
| totals repeat across record types (`SpeciesValidity`) | the same fish counted twice | [`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md) takes the total once and sums `n_haul` |
| `-9` marks an absent value | a sentinel in the arithmetic | nulled once, per field, in [opus](https://github.com/einarhjorleifsson/opus) |
| invalid hauls are in the archive | silently included | kept; the caller filters on `HaulValidity` |

## The two tables

Each table is one parquet file, read on demand: a query for one survey,
year or species fetches only those rows.

**`HL_length`**: one row per species and length class in a haul, for
species that were measured. `*` marks the fields that identify a row.

| Column | Type | Key | Meaning |
|:---|:---|:---|:---|
| `.id` | character | \* | Haul identifier: the eight fields ICES uses to identify a haul, joined with `:` |
| `Survey` | character |  | Survey code, e.g. `NS-IBTS` |
| `Year` | integer |  | Year of the haul |
| `Quarter` | integer |  | Quarter of the haul |
| `Valid_Aphia` | integer | \* | WoRMS AphiaID of the accepted taxon |
| `latin` | character |  | Accepted scientific name |
| `species` | character |  | Common name |
| `rank` | character |  | Taxonomic rank of the identification (`Species`, `Genus`, `Family`, …) |
| `length_mm` | integer | \* | Lower bound of the length class, in millimetres |
| `length_cm` | numeric |  | `length_mm / 10` |
| `accuracy` | numeric | \* | Class width in centimetres, from ICES `LngtCode` |
| `LengthType` | character | \* | ICES `LenMeasType`: which length was measured (total, standard, …) |
| `SpeciesSex` | character | \* | ICES `Sex` as reported: `F`, `M`, `U`, `B` (berried) or `NA` (not examined) |
| `DevelopmentStage` | character | \* | ICES `DevStage` as reported |
| `n_haul` | numeric |  | Number at this length in the whole haul: `NumberAtLength` × `SubsamplingFactor` |
| `n_hour` | numeric |  | `n_haul` per hour fished |
| `n_measured` | numeric |  | `NumberAtLength` as submitted, before raising; `NA` under `DataType` C |
| `SpeciesValidity` | character | \* | ICES `SpecVal`: the record type, i.e. which data are present |

**`HL_summary`**: one row per species and record type in a haul, for
every species recorded, measured or not.

| Column | Type | Key | Meaning |
|:---|:---|:---|:---|
| `.id` | character | \* | Haul identifier: the eight fields ICES uses to identify a haul, joined with `:` |
| `Survey` | character |  | Survey code, e.g. `NS-IBTS` |
| `Year` | integer |  | Year of the haul |
| `Quarter` | integer |  | Quarter of the haul |
| `Valid_Aphia` | integer | \* | WoRMS AphiaID of the accepted taxon |
| `latin` | character |  | Accepted scientific name |
| `species` | character |  | Common name |
| `rank` | character |  | Taxonomic rank of the identification (`Species`, `Genus`, `Family`, …) |
| `n_totalnumber` | numeric |  | The submitted `TotalNo`, present whether or not anything was measured |
| `n_totalnumber_hour` | numeric |  | `n_totalnumber` per hour fished |
| `n_haul` | numeric |  | The same total rebuilt from the raised length frequencies |
| `w_haul` | numeric |  | Submitted `CatCatchWgt` for the species in the haul |
| `w_hour` | numeric |  | `w_haul` per hour fished |
| `n_measured` | numeric |  | Fish measured, before raising; `0` with no length data, `NA` under `DataType` C |
| `p_females` | numeric |  | Proportion female, from the counts per sex |
| `SpeciesValidity` | character | \* | ICES `SpecVal`: the record type, i.e. which data are present |

Both tables carry `latin`, `species` and `rank`, so a species can be
selected by name:

``` r

dr_con("HL_length") |> filter(latin == "Sprattus sprattus")
```

### One haul, from submission to catch

A sprat record from one NS-IBTS haul, as submitted:

``` r

dr_con("HL") |>
  filter(.id == "NS-IBTS:2017:3:DK:26D4:GOV:68:33", Valid_Aphia == 126425) |>
  select(LengthCode, LengthClass, NumberAtLength, SubsamplingFactor,
         SubsampledNumber, TotalNumber, SpeciesCategoryWeight) |>
  arrange(LengthClass) |>
  collect()
#> # A tibble: 5 × 7
#>   LengthCode LengthClass NumberAtLength SubsamplingFactor SubsampledNumber TotalNumber SpeciesCategoryWeight
#>   <chr>            <int>          <dbl>             <dbl>            <int>       <dbl>                 <int>
#> 1 .                  115             11             4.177              112      467.82                  7377
#> 2 .                  120             35             4.177              112      467.82                  7377
#> 3 .                  125             47             4.177              112      467.82                  7377
#> 4 .                  130             17             4.177              112      467.82                  7377
#> 5 .                  135              2             4.177              112      467.82                  7377
```

- `LengthCode` `.` means `LengthClass` is in millimetres: 115 is 11.5
  cm, in a class 1 mm wide.
- Only part of the catch was measured. The 11 sprat at 11.5 cm stand for
  11 × 4.177 = 45.9 fish.
- `SubsampledNumber`, 112, is the number of fish measured.
- `TotalNumber`, 467.82, is one figure for the species in the haul,
  written on all five rows.

`HL_length` has the raised numbers at length:

``` r

dr_con("HL_length") |>
  filter(.id == "NS-IBTS:2017:3:DK:26D4:GOV:68:33", Valid_Aphia == 126425) |>
  select(length_cm, accuracy, n_haul, n_hour, n_measured) |>
  arrange(length_cm) |>
  collect()
#> # A tibble: 5 × 5
#>   length_cm accuracy  n_haul    n_hour n_measured
#>       <dbl>    <dbl>   <dbl>     <dbl>      <dbl>
#> 1      11.5      0.1  45.947  88.92968         11
#> 2      12        0.1 146.195 282.9581          35
#> 3      12.5      0.1 196.319 379.9723          47
#> 4      13        0.1  71.009 137.4368          17
#> 5      13.5      0.1   8.354  16.16903          2
```

`HL_summary` has one row for the species, with the reported total beside
the total rebuilt from the lengths:

``` r

dr_con("HL_summary") |>
  filter(.id == "NS-IBTS:2017:3:DK:26D4:GOV:68:33", Valid_Aphia == 126425) |>
  select(species, n_totalnumber, n_haul, n_measured, w_haul) |>
  collect()
#> # A tibble: 1 × 5
#>   species        n_totalnumber  n_haul n_measured w_haul
#>   <chr>                  <dbl>   <dbl>      <dbl>  <dbl>
#> 1 European sprat        467.82 467.824        112   7377
```

The two totals, 467.82 and 467.824, differ by the rounding a non-integer
raising factor produces. Where they differ by more, the gap says
something about the submission.

### What makes a row unique

ICES’s field descriptions identify an HL record by haul, species, sex,
`DevelopmentStage` and sub-sampling category; length rows add
`LengthClass` and `LengthType`. `HL_length` keeps all of these except
the sub-sampling category, which is a sampling stratum whose counts add
back to the catch ([ICES 2020](#ref-ices2020sisp10)). It adds
`SpeciesValidity`.

| Table | One row per |
|----|----|
| `HL_length` | `.id` × `Valid_Aphia` × `length_mm` × `accuracy` × `LengthType` × `SpeciesSex` × `DevelopmentStage` × `SpeciesValidity` |
| `HL_summary` | `.id` × `Valid_Aphia` × `SpeciesValidity` |

No combination occurs twice:

``` r

dr_con("HL_length") |>
  count(.id, Valid_Aphia, length_mm, accuracy,
        LengthType, SpeciesSex, DevelopmentStage, SpeciesValidity) |>
  filter(n > 1) |>
  count() |>
  collect()
#> # A tibble: 1 × 1
#>       n
#>   <dbl>
#> 1     0
```

Each of the eight fields separates real counts somewhere: one haul can
measure a species under two `LengthType`s, or hold berried and unstaged
records at the same length. Any coarser question therefore sums
`n_haul`. Keeping `LengthType` has one cost: a length series submitted
twice under two `LengthType` codes stays as two counts.

[`dr_hl_collapse()`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_collapse.md)
sums fields away on request, on disk or in memory:

``` r

dr_con("HL_length") |>
  dr_hl_collapse(c("SpeciesSex", "DevelopmentStage", "SpeciesValidity"))
```

It keeps two guards that a plain
[`group_by()`](https://dplyr.tidyverse.org/reference/group_by.html)
loses. A group whose raised counts are all `NA` stays `NA`, where R
would give `0` and SQL `NULL`. And `n_measured` stays `NA` under
`DataType` C. It refuses to sum across `accuracy` or `LengthType` where
a group mixes them, and names the group; `{DATRAS}`’s
[`addSpectrum()`](https://rdrr.io/pkg/DATRAS/man/DATRAS-internal.html)
collapses a mixed `LengthCode` to the coarsest with a warning.

### Which table for which job

| What you want | Where |
|----|----|
| length spectra, size-based indices, inputs to age–length keys | `HL_length` |
| numbers or weight per haul, CPUE, species composition, stratified indices | `HL_summary`, through [`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md) |
| where a species occurs; species richness | `HL_summary` |
| biomass estimated from lengths | `HL_length`, with [`dr_add_length_mid()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md) and [`dr_add_predicted_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md) |
| sub-sampling, anything per `SpeciesCategory`, per-category weights | `dr_con("HL")`: the submitted records plus `.id` |
| age, individual weight, maturity | `dr_con("CA")` |

**`HL_length` holds only measured species.** A species that was only
counted, weighed or noted as present has no length rows. 16.2% of
`HL_summary`’s records have no length rows behind them, spread over 35%
of hauls, so a species list taken from `HL_length` misses at least one
species in those hauls:

``` r

dr_con("HL_summary") |>
  anti_join(dr_con("HL_length") |> distinct(.id, Valid_Aphia, SpeciesValidity),
            by = c(".id", "Valid_Aphia", "SpeciesValidity")) |>
  count() |>
  collect()
#> # A tibble: 1 × 1
#>        n
#>    <dbl>
#> 1 376507
```

That is why there are two tables. A length table cannot hold a species
that was never measured without inventing a measurement.

## Using them

### A CPUE index

Four decades of first-quarter catch rates in the North Sea, for four
species, with an interval for every year:

``` r

hauls <- dr_con("HH") |>
  filter(Survey == "NS-IBTS", Quarter == 1, Gear == "GOV",
         Year >= 1984, HaulValidity == "V")

catch <- hauls |>
  dr_add_catch(c("Gadus morhua", "Melanogrammus aeglefinus",
                 "Merlangius merlangus", "Clupea harengus")) |>
  collect()

catch |>
  ggplot(aes(Year, n_totalnumber_hour)) +
  stat_summary(fun.data = mean_cl_boot, size = 0.2) +
  expand_limits(y = 0) +
  facet_wrap(~ latin, scales = "free_y") +
  labs(x = NULL, y = "Numbers per hour")
```

![](catch-tables_files/figure-html/unnamed-chunk-17-1.png)

- [`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
  reads `HL_summary` for the hauls passed in, writes a zero for each
  haul with no record of a species, and takes a total repeated across
  record types once. Only the result comes into memory: one row per haul
  and species.
- [`stat_summary()`](https://ggplot2.tidyverse.org/reference/stat_summary.html)
  computes the index: the mean over hauls in each year, with a bootstrap
  interval (`mean_cl_boot`, which needs
  [Hmisc](https://hbiostat.org/R/Hmisc/)). Catch per haul is mostly
  zeros and a few large hauls, and a bootstrap makes no assumption about
  that shape. Hauls with no known rate are dropped, with a warning.
- Nothing in the code deals with raising factors, `LengthCode` or
  `DataType`.

`n_totalnumber_hour` is the submitted total per hour. The length-based
equivalent is `n_haul` divided by the haul duration in hours. For fish
the two barely differ; for invertebrates they can differ a lot.
`dr_summarise_cpue(hauls, species, Year) |> autoplot()` does the same
calculation in the database, with a normal-approximation interval.
Either way, this is a mean over hauls, not a stratified index.

### Biomass from lengths

`w_haul` is the weight as reported. For a measured species, biomass can
also be estimated from the lengths, class by class, which also gives
biomass at length:

``` r

dr_con("HL_length") |>
  filter(.id == "NS-IBTS:2017:3:DK:26D4:GOV:68:33", Valid_Aphia == 126425) |>
  collect() |>
  dr_add_length_mid() |>
  dr_add_predicted_weight() |>
  summarise(fish = sum(n_haul), estimated_grams = sum(w_haul_pred))
#> # A tibble: 1 × 2
#>      fish estimated_grams
#>     <dbl>           <dbl>
#> 1 467.824        5885.034
```

The estimate uses length–weight coefficients from outside the
submission, so it differs from the weighed figure; here it is about four
fifths of it.
[`dr_compare_length_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_compare_length_weight.md)
compares the two across a survey.

### Proportion female

`HL_summary`’s `p_females` comes from `HL_length`:

``` r

dr_con("HL_length") |>
  group_by(.id, Valid_Aphia) |>
  summarise(
    p_females = sum(n_haul[SpeciesSex %in% c("F", "B")]) /
                sum(n_haul[SpeciesSex %in% c("F", "M", "B")]),
    .groups = "drop"
  )
```

Sex codes are kept as reported. `B` (berried) is not merged into `F`,
and `U` (examined, undetermined) stays separate from `NA` (not
examined).

## Checked against CPUEL and {DATRAS}

### CPUEL

CPUEL, ICES’s catch per unit effort at length ([ICES Data Centre –
DATRAS 2021](#ref-ices2021units)), gives numbers per hour by haul,
species and length class. ICES serves it for 8 surveys:

``` r

cpuel <- duckdbfs::open_dataset(paste0(
  "https://github.com/einarhjorleifsson/mimisbrunnur/releases/download/",
  "tables-v2026.12/CPUEL.parquet"))
cpuel |> distinct(Survey) |> count() |> collect()
#> # A tibble: 1 × 1
#>       n
#>   <dbl>
#> 1     8
```

CPUEL’s content is one
[`group_by()`](https://dplyr.tidyverse.org/reference/group_by.html) away
from `HL_length`, for any survey:

``` r

cpuel_like <- dr_con("HL_length") |>
  filter(Survey == "NS-IBTS", Year == 2023, Quarter == 1) |>
  group_by(.id, Valid_Aphia, length_mm) |>
  summarise(n_hour = sum(n_hour, na.rm = TRUE), .groups = "drop")
cpuel_like |> head(3) |> collect()
#> # A tibble: 3 × 4
#>   .id                                 Valid_Aphia length_mm    n_hour
#>   <chr>                                     <int>     <int>     <dbl>
#> 1 NS-IBTS:2023:1:NO:58G2:GOV:60048:48      126437       330 63.444   
#> 2 NS-IBTS:2023:1:NO:58G2:GOV:60049:49      140270        95  3.411158
#> 3 NS-IBTS:2023:1:NO:58G2:GOV:60049:49      126426       150  9.473684
```

The comparison below takes every non-zero CPUEL record and looks for the
same haul, species and length in `HL_length`. It uses valid hauls whose
six-field CPUEL key names exactly one haul, and years up to the last one
CPUEL covers for each survey. Each calculation batch (`Cal_DateID`) is
compared on its own.

The comparison, all surveys at once

``` r

cutoff <- cpuel |> filter(CPUE_number_per_hour > 0) |> group_by(Survey) |>
  summarise(cutoff = max(Year, na.rm = TRUE), .groups = "drop")
comparable <- dr_con("HH") |>
  filter(HaulValidity == "V") |>
  inner_join(cutoff, by = "Survey") |> filter(Year <= cutoff) |>
  mutate(short_key = paste(Survey, Year, Quarter, Platform, Gear, HaulNumber, sep = ":")) |>
  group_by(short_key) |> filter(n() == 1) |> ungroup() |>
  select(Survey, .id, short_key)
ours <- dr_con("HL_length") |>
  select(.id, Valid_Aphia, length_mm, n_hour) |>
  inner_join(comparable, by = ".id") |>
  group_by(Survey, short_key, Valid_Aphia, length_mm) |>
  summarise(n_obus = sum(n_hour, na.rm = TRUE), .groups = "drop")
agreement <- cpuel |>
  filter(CPUE_number_per_hour > 0) |>
  mutate(short_key = paste(Survey, Year, Quarter, Platform, Gear, HaulNumber, sep = ":")) |>
  semi_join(comparable, by = "short_key") |>
  group_by(Survey, short_key, Cal_DateID, Valid_Aphia = AphiaID, length_mm = LngtClas) |>
  summarise(n_cpuel = sum(CPUE_number_per_hour, na.rm = TRUE), .groups = "drop") |>
  left_join(ours, by = c("Survey", "short_key", "Valid_Aphia", "length_mm")) |>
  group_by(Survey) |>
  summarise(cpuel_rows = n(),
            matched    = sum(as.integer(!is.na(n_obus)), na.rm = TRUE),
            agree      = sum(as.integer(!is.na(n_obus) & abs(n_obus - n_cpuel) < 0.01),
                             na.rm = TRUE),
            .groups = "drop") |>
  collect() |>
  mutate(rows_matched_pct = round(100 * matched / cpuel_rows, 1),
         counts_agree_pct = round(100 * agree / matched, 1)) |>
  arrange(desc(cpuel_rows))
agreement
#> # A tibble: 8 × 6
#>   Survey   cpuel_rows matched   agree rows_matched_pct counts_agree_pct
#>   <chr>         <dbl>   <dbl>   <dbl>            <dbl>            <dbl>
#> 1 NS-IBTS     3741621 3677287 3584680             98.3             97.5
#> 2 BITS        1228407 1225585 1024396             99.8             83.6
#> 3 EVHOE        536861  524849  504438             97.8             96.1
#> 4 IE-IGFS      451687  450035  448861             99.6             99.7
#> 5 SWC-IBTS     364156  358687  347455             98.5             96.9
#> 6 SCOWCGFS     237754  233023  225137             98               96.6
#> 7 SCOROC        45076   44669   44207             99.1             99  
#> 8 ROCKALL       40015   39934   39810             99.8             99.7
```

1.4% of CPUEL’s records have no partner in `HL_length`, and 5.1% of the
matched counts differ. The known causes:

- The two products have separate calculation dates, so a haul
  recalculated for one and not the other differs.
- On BITS, two batches of one haul hold the same cell with different
  values, and at most one can agree.
- On BITS, CPUEL converts cod, and only cod, to the survey’s standard
  trawl ([ICES Data Centre – DATRAS 2014](#ref-ices2014bitsconversion)).
  Every other BITS species agrees, and cod agrees only on TVL. Without
  BITS, counts agree on 97.5% for the other 7 surveys.
- A recalculation of hake alone, dated December 2018, keeps each haul’s
  total but spreads it over different lengths. It accounts for most of
  SWC-IBTS’s residual and part of EVHOE’s.

So the calculation is the same, and the numbers are not yet. Two further
differences are deliberate:

- **Sex.** CPUEL’s `IndividualSex` is empty except on EVHOE. `HL_length`
  keeps `SpeciesSex` wherever it was recorded.
- **Zeros.** 47% of CPUEL’s rows are zeros. A zero requires a decision
  about which species were looked for in a haul, and that is the
  survey’s decision. `HL_length` adds no zeros, which is what lets it
  cover every survey. Adding them takes a few lines, with a species list
  you choose:

``` r

hauls_q <- cpuel_like |> distinct(.id) |> collect()
species <- cpuel_like |> distinct(Valid_Aphia) |> collect()    # your choice

filled <- tidyr::crossing(hauls_q, species) |>
  left_join(collect(cpuel_like), by = c(".id", "Valid_Aphia")) |>
  tidyr::replace_na(list(n_hour = 0, length_mm = 0))
filled
#> # A tibble: 81,557 × 4
#>    .id                               Valid_Aphia length_mm n_hour
#>    <chr>                                   <int>     <int>  <dbl>
#>  1 NS-IBTS:2023:1:DE:06NI:GOV:104:22       11734         0      0
#>  2 NS-IBTS:2023:1:DE:06NI:GOV:104:22      101170         0      0
#>  3 NS-IBTS:2023:1:DE:06NI:GOV:104:22      101174         0      0
#>  4 NS-IBTS:2023:1:DE:06NI:GOV:104:22      105732         0      0
#>  5 NS-IBTS:2023:1:DE:06NI:GOV:104:22      105812         0      0
#>  6 NS-IBTS:2023:1:DE:06NI:GOV:104:22      105814       310      2
#>  7 NS-IBTS:2023:1:DE:06NI:GOV:104:22      105815         0      0
#>  8 NS-IBTS:2023:1:DE:06NI:GOV:104:22      105820         0      0
#>  9 NS-IBTS:2023:1:DE:06NI:GOV:104:22      105821         0      0
#> 10 NS-IBTS:2023:1:DE:06NI:GOV:104:22      105824         0      0
#> # ℹ 81,547 more rows
```

### {DATRAS} and {DATRASextra}

`HL_length` reproduces the `{DATRAS}` package’s own `Count` ([Kristensen
and Berg 2023](#ref-kristensen2023datraspkg)) for every species and
survey in the archive; no cell differs by as much as half a fish. One
difference is deliberate. Where `SubsamplingFactor` is missing,
`{DATRAS}` assumes 1 and
[obus](https://einarhjorleifsson.github.io/obus/) returns `NA`, because
ICES makes the field mandatory:

``` r

dr_con("HL_length") |>
  summarise(rows = n(), no_raised_number = sum(as.integer(is.na(n_haul)))) |>
  collect()
#> # A tibble: 1 × 2
#>       rows no_raised_number
#>      <dbl>            <dbl>
#> 1 14116632            24303
```

The rest of the usual chain runs as well.
[`data-raw/CHECK_datras_adapter.R`](https://github.com/einarhjorleifsson/obus/blob/main/data-raw/CHECK_datras_adapter.R)
builds a `{DATRAS}` object whose HL comes only from `HL_length` and
`HL_summary`. It renames to the legacy field names, adds five HH
quantities and reshapes, and changes no number. `{DATRAS}` and
[DATRASextra](https://tokami.github.io/DATRASextra/) then run on it
unmodified, and the results are compared with the same steps on their
own fixture: NS-IBTS 2020–2023, quarters 1 and 3, dab, 2,651 valid
hauls.

| Step | Quantity | Difference |
|----|----|----|
| numbers at length | `N`, 41 classes | max gap 0 over 108,691 cells |
| total numbers per haul | `HaulN` | max gap 0 over 2,651 hauls |
| total weight per haul, from length–weight | `HaulWgt` | max gap 0 |
| swept area | `SweptArea` | max gap 0 |
| stratified abundance index per hour, by statistical rectangle | index and CV | identical |

The stratified index, as a survey working group would report it:

      Year    index         cv
      2020 771.7314 0.07114170
      2021 712.8609 0.09926699
      2022 823.4249 0.06559173
      2023 739.3506 0.05788805

The adapter and the field-by-field comparison
([`CHECK_datras_interop.R`](https://github.com/einarhjorleifsson/obus/blob/main/data-raw/CHECK_datras_interop.R))
need `{DATRAS}`, so they are not re-run on render. Their last run, on
2026-10-06, found no differences in 13 and 25 checks. Species recorded
but never measured enter through `HL_summary` with no length, as in the
exchange format. CA is not covered, because
[obus](https://einarhjorleifsson.github.io/obus/) derives no age table.

The tables are faithful, but not lossless. Nearly every `HL_length` row
comes from one HL row; about one in 320 combines several, and then the
raising factor and the sub-sampling category are summed away.
`SubsampledNumber`, `SubsampleWeight`, per-category
`SpeciesCategoryWeight` and any weight by sex are not in either table.

## Design choices

### `HL_summary` is not split by sex

`NumberAtLength` is a genuine count per sex and length. `TotalNumber`
often is not. Where a species is split by sex, the total differs between
the sexes in 63% of cases, and in 35% one species total is repeated on
every sex row. The build tells these apart. `SpeciesCategoryWeight`
repeats in a different pattern and has no such check, so a weight per
sex cannot be trusted. Numbers by sex come from `HL_length`; weight by
sex is not available.

### No table for the sub-sample

The sub-sample tally answers questions about method: how much of the
catch was examined, whether a raising factor is plausible, how a
provider’s sampling changed. Those questions need the records
themselves, and
[`dr_con_raw()`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md)
serves HH and HL unchanged. The catch tables keep one piece of the
tally, `n_measured`. `SubsampleWeight` is lost, and with it the only
cross-check on the weight path; that remains open.

### Columns that could go

Several columns can be derived from others. They are carried while the
shape of the tables is still open, because adding a column later is
harder than removing one.

| Column | Derivable from | Carried because |
|----|----|----|
| `length_cm` | `length_mm / 10` | the exchange format and CPUEL use mm; `{DATRAS}`, [DATRASextra](https://tokami.github.io/DATRASextra/) and length–weight work use cm |
| `n_hour`, `n_totalnumber_hour`, `w_hour` | the per-haul value / `HaulDuration` × 60, exactly | CPUEL and most analyses work per hour. Publishing `HaulDuration` instead would leave the unit to the user |
| `latin`, `species` | `Valid_Aphia` joined to `dr_con("species")` | selecting a species by name |
| `n_measured` | not derivable once rows with different factors are combined | the only count left where the factor is missing |
| `.id` | not derivable | five of its eight fields appear nowhere else in the tables |

If ICES adopts tables of this shape, which columns stay is for the
survey working groups, the Data Centre and the assessment groups to
settle together. Each column costs interface rather than storage: all of
`HL_length` is under 200 MB.

### The haul identifier `.id`

`.id` is [obus](https://einarhjorleifsson.github.io/obus/)’s, not
ICES’s. It joins the eight fields ICES uses to identify a haul with `:`,
for example `BITS:1991:1:DE:06S1:H20:33:28`
(`Survey:Year:Quarter:Country:Platform:Gear:StationName:HaulNumber`). A
missing field is written `"NA"`, so `.id` always splits back into eight
fields and matches `{DATRAS}`’s `haul.id` byte for byte. It is `"NA"`
and not `-9` because the archive holds the field as missing.
[`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
accepts current field names only; rename a legacy table with
[`opus::op_rename()`](https://rdrr.io/pkg/opus/man/op_rename.html)
first.

### Records that cannot be read one way

Some records allow two readings: a total that may belong to the species
or to one sex, a raising factor below 1, a length distribution submitted
twice. Records with a suspect or unexplained flag make up 2.6% of
`HL_summary`. Each case has a rule in the build and a code in
[obus](https://einarhjorleifsson.github.io/obus/)’s `hl_flag` table;
`hl_flag_code` says what each code means and what kind of thing it
records (`property`, `intrinsic`, `suspect` or `unexplained`).

## Appendices

### Field names

Every field name in [obus](https://einarhjorleifsson.github.io/obus/) is
ICES’s. ICES is renaming DATRAS’s fields table by table, and publishes
the old-to-new pairs in two places: the `getDatrasFieldList` web-service
operation, and the December 2024 *DATRAS New Headers Lookup* ([ICES Data
Centre – DATRAS 2024](#ref-ices2024newheaders)). HL is served under the
new names; HH, CA and LT are still served under the old ones. The raw
archive and every [obus](https://einarhjorleifsson.github.io/obus/)
table use the new names.

[opus](https://github.com/einarhjorleifsson/opus) checks ICES’s pairs
against the names each operation returns, and stores the result in every
parquet file, so the crosswalk always describes the data it ships with:

``` r

xw <- opus::op_crosswalk("HL")
xw
#>             old_name              new_name
#> 1         RecordType          RecordHeader
#> 2             Survey                Survey
#> 3            Quarter               Quarter
#> 4            Country               Country
#> 5               Ship              Platform
#> 6               Gear                  Gear
#> 7          SweepLngt           SweepLength
#> 8             GearEx        GearExceptions
#> 9           DoorType              DoorType
#> 10              StNo           StationName
#> 11            HaulNo            HaulNumber
#> 12              Year                  Year
#> 13      SpecCodeType       SpeciesCodeType
#> 14          SpecCode           SpeciesCode
#> 15           SpecVal       SpeciesValidity
#> 16               Sex            SpeciesSex
#> 17           TotalNo           TotalNumber
#> 18     CatIdentifier       SpeciesCategory
#> 19            NoMeas      SubsampledNumber
#> 20         SubFactor     SubsamplingFactor
#> 21            SubWgt       SubsampleWeight
#> 22       CatCatchWgt SpeciesCategoryWeight
#> 23          LngtCode            LengthCode
#> 24         LngtClass           LengthClass
#> 25        HLNoAtLngt        NumberAtLength
#> 26          DevStage      DevelopmentStage
#> 27       LenMeasType            LengthType
#> 28 DateofCalculation     DateofCalculation
#> 29       Valid_Aphia           Valid_Aphia
```

`DateofCalculation` and `Valid_Aphia` appear unrenamed, because neither
ICES list documents them. Two pairs need care. `LenMeasType` becomes
`LengthType`, which records the measurement convention, not a unit.
Legacy `Sex` becomes `SpeciesSex` in HL and `IndividualSex` in CA, two
different measurements, which is why
[obus](https://einarhjorleifsson.github.io/obus/) has no single `sex`
column.

### R and SQL disagree about `NA`

[obus](https://einarhjorleifsson.github.io/obus/) runs the same code on
data frames (the tests) and in DuckDB (the build). The two differ in
four places, and each once produced a wrong number:

- **Joins.** SQL never matches `NULL` to `NULL`, so a lazy join drops
  rows with an `NA` key. `SpeciesSex` is `NA` in 55% of HL. Joins on
  such keys use `na_matches = "na"`.
- **Sums over an all-`NA` group.** `sum(x, na.rm = TRUE)` is `0` in R
  and `NULL` in SQL. Every aggregation counts its non-`NA` values and
  returns `NA` when there are none.
- **Self-reference in
  [`summarise()`](https://dplyr.tidyverse.org/reference/summarise.html).**
  dplyr lets a later expression see a column replaced earlier in the
  same
  [`summarise()`](https://dplyr.tidyverse.org/reference/summarise.html);
  SQL always sees the source column.
  [`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
  renames before aggregating.
- **[`paste()`](https://rdrr.io/r/base/paste.html) with `NA`.** R writes
  `"NA"`; DuckDB’s `CONCAT_WS()` drops the field.
  [`.dr_concat_ws()`](https://einarhjorleifsson.github.io/obus/reference/dot-dr_concat_ws.md)
  substitutes `"NA"` first, so `.id` comes out the same on both.

The eager tests and the lazy build catch these together; neither does
alone.

### How this article was made

Every number in the text is computed from the published tables when the
page is rendered, by the code shown. The two `{DATRAS}` harnesses are
the exception, and their results carry the date of their last run.
Claims meant to outlast a growing archive are written as *only*, *never*
or *exactly one*, so a claim that stops being true is a finding.

**Use of AI.** The text and code of this article were written with an AI
assistant (Claude, by Anthropic) under the direction of the author, who
is responsible for its content. Every number in it is computed by the
code shown, from the published archive.

### References

ICES. 2020. *Manual for the North Sea International Bottom Trawl
Surveys*. SISP 10-IBTS 10, Revision 11. Series of ICES Survey Protocols.
International Council for the Exploration of the Sea.
<https://doi.org/10.17895/ices.pub.7562>.

ICES Data Centre – DATRAS. 2014. *BITS Conversion Factor to TVL*. Csv.
<https://www.ices.dk/data/Documents/DATRAS/BITS_ConversionFactor_to_TVL.csv>.

ICES Data Centre – DATRAS. 2021. *Units in DATRAS Products*. DATRAS
Specification Document. ICES.
<https://www.ices.dk/data/Documents/DATRAS/3.1.DATRAS_dataproducts_units.pdf>.

ICES Data Centre – DATRAS. 2024. *DATRAS New Headers Lookup (December
2024)*. Xlsx.
<https://www.ices.dk/data/Documents/DATRAS/DATRAS_NewHeaders_Lookup_Dec2024.xlsx>.

Kristensen, Kasper, and Casper W. Berg. 2023. *DATRAS: Read and Convert
Raw Data Obtained from DATRAS*. <https://github.com/DTUAqua/DATRAS>.

Wickham, Hadley. 2014. “Tidy Data.” *Journal of Statistical Software* 59
(10): 1–23. <https://doi.org/10.18637/jss.v059.i10>.
