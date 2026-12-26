# The tables, column by column

[`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
opens ten tables. Three of them, `HH`, `HL` and `CA`, are the DATRAS
exchange tables as [{opus}](https://einarhjorleifsson.github.io/opus/)
stages them, with one column added: `.id`, which identifies the haul.
Their fields are described in [opus’s
dictionary](https://einarhjorleifsson.github.io/opus/articles/dictionary.html).
The other seven are obus’s own, and this page describes them.

| Table | What it holds |
|----|----|
| [`HL_length`](#hl_length) | Numbers at length, for species that were measured |
| [`HL_summary`](#hl_summary) | Numbers and weight per haul and species, measured or not |
| [`species`](#species) | Names and classification |
| [`length_weight`](#length_weight) | Coefficients for predicting weight from length |
| [`length_type_conversion`](#length_type_conversion) | Conversions to total length |
| [`hl_flag`](#hl_flag) | Flags on catch records |
| [`hl_flag_code`](#hl_flag_code) | What the flags mean |

In the tables below, `*` marks the columns that together identify a row.
A join on fewer of them repeats rows. *Missing* is `NA` in R: a value
that is not known is never written as 0. Where a column is carried
unchanged from DATRAS, the link leads to ICES’s definition in opus.

[Two catch tables for
DATRAS](https://einarhjorleifsson.github.io/obus/articles/catch-tables.md)
explains why the catch tables look as they do, and [How the catch tables
are
built](https://einarhjorleifsson.github.io/obus/articles/building-the-tables.md)
shows each step.

The text on this page comes from one file, which can also be read in R:

``` r

yaml::read_yaml(system.file("obus-tables.yaml", package = "obus"))
```

## The haul identifier

`.id` is obus’s own and not a DATRAS field. It joins the eight fields
that identify a haul in DATRAS with `:`, in this order: `Survey`,
`Year`, `Quarter`, `Country`, `Platform`, `Gear`, `StationName` and
`HaulNumber`.

``` r

dr_con("HH") |>
  filter(Survey == "BITS", Year == 1991, Quarter == 1) |>
  select(.id, Country, Platform, Gear, StationName, HaulNumber) |>
  arrange(.id) |>
  head(3) |>
  collect()
#> # A tibble: 3 × 6
#>   .id                             Country Platform Gear  StationName HaulNumber
#>   <chr>                           <chr>   <chr>    <chr> <chr>            <int>
#> 1 BITS:1991:1:DE:06S1:CHP:2404:27 DE      06S1     CHP   2404                27
#> 2 BITS:1991:1:DE:06S1:CHP:2405:28 DE      06S1     CHP   2405                28
#> 3 BITS:1991:1:DE:06S1:CHP:2406:29 DE      06S1     CHP   2406                29
```

A field that is missing is written as `NA` within the identifier, so it
always has eight parts. It is unique in `HH`. Some `CA` records do not
say which haul they come from; their `.id` matches no haul, and a join
to `HH` drops them.

## `HL_length`

One row per species and length class in a haul, for species that were
measured. A species that was only counted or weighed has no row here.

| Column | Type | Unit | Key | Meaning |
|:---|:---|:---|:---|:---|
| `.id` | text |  | \* | Haul identifier: the eight fields ICES uses to identify a haul, joined with `:`. Joins to `HH`, `HL` and `CA`. |
| `Survey` | text |  |  | Survey code, e.g. `NS-IBTS` ([`Survey` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hh.html#survey)) |
| `Year` | number |  |  | Year of the haul ([`Year` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hh.html#year)) |
| `Quarter` | number |  |  | Quarter of the haul ([`Quarter` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hh.html#quarter)) |
| `Valid_Aphia` | number |  | \* | WoRMS AphiaID of the taxon ([`Valid_Aphia` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#valid_aphia)) |
| `latin` | text |  |  | Scientific name in WoRMS |
| `species` | text |  |  | English common name in WoRMS; missing where it has none |
| `rank` | text |  |  | Taxonomic rank of the identification (`Species`, `Genus`, `Family`, …) |
| `length_mm` | number | mm | \* | Lower bound of the length class, in millimetres |
| `length_cm` | number | cm |  | `length_mm / 10` |
| `accuracy` | number | cm | \* | Width of the length class, from ICES `LngtCode`. The middle of the class is `length_cm + accuracy / 2` |
| `LengthType` | text |  | \* | Which length was measured (total, standard, …); missing where it was not reported ([`LengthType` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#lengthtype)) |
| `SpeciesSex` | text |  | \* | Sex as reported; missing where it was not examined ([`SpeciesSex` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#speciessex)) |
| `DevelopmentStage` | text |  | \* | Development stage as reported; missing for nearly all records ([`DevelopmentStage` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#developmentstage)) |
| `n_haul` | number |  |  | Number at this length in the whole haul: `NumberAtLength` x `SubsamplingFactor`. Under `DataType` C, which reports numbers per hour, it is scaled back to the haul. Missing where the factor was not submitted, or under `DataType` C where the haul has no positive duration |
| `n_hour` | number |  |  | `n_haul` per hour fished. Missing where the haul has no positive duration, except under `DataType` C, which reports it directly |
| `n_measured` | number |  |  | `NumberAtLength` as submitted, before raising; missing under `DataType` C, which reports a rate and not a count |
| `SpeciesValidity` | text |  | \* | The record type: which data are present for the species ([`SpeciesValidity` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#speciesvalidity)) |

## `HL_summary`

One row per species and record type in a haul, for every species
recorded, measured or not. Where a species has more than one record type
in a haul, a submitted total is usually repeated on each, so it must not
be summed across them.

| Column | Type | Unit | Key | Meaning |
|:---|:---|:---|:---|:---|
| `.id` | text |  | \* | Haul identifier: the eight fields ICES uses to identify a haul, joined with `:`. Joins to `HH`, `HL` and `CA`. |
| `Survey` | text |  |  | Survey code, e.g. `NS-IBTS` ([`Survey` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hh.html#survey)) |
| `Year` | number |  |  | Year of the haul ([`Year` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hh.html#year)) |
| `Quarter` | number |  |  | Quarter of the haul ([`Quarter` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hh.html#quarter)) |
| `Valid_Aphia` | number |  | \* | WoRMS AphiaID of the taxon ([`Valid_Aphia` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#valid_aphia)) |
| `latin` | text |  |  | Scientific name in WoRMS |
| `species` | text |  |  | English common name in WoRMS; missing where it has none |
| `rank` | text |  |  | Taxonomic rank of the identification (`Species`, `Genus`, `Family`, …) |
| `n_totalnumber` | number |  |  | Number in the whole haul from the submitted `TotalNumber`, whether or not anything was measured. Under `DataType` C, scaled from an hour to the haul |
| `n_totalnumber_hour` | number |  |  | `n_totalnumber` per hour fished |
| `n_haul` | number |  |  | The same total rebuilt from the raised length frequencies; missing where the species was not measured, or where any of its lengths cannot be raised |
| `w_haul` | number | g |  | Weight in the whole haul from the submitted `SpeciesCategoryWeight`, summed over categories; missing where no weight was reported. Some French NS-IBTS records of 1988-1998 were submitted with a negative weight, and are kept |
| `w_hour` | number | g |  | `w_haul` per hour fished |
| `n_measured` | number |  |  | Number measured, before raising: `0` for a species with no length data, missing for lengths under `DataType` C |
| `p_females` | number |  |  | Proportion female among the sexed individuals, from the raised numbers at length. Berried counts as female; missing where none were sexed |
| `SpeciesValidity` | text |  | \* | The record type: which data are present for the species ([`SpeciesValidity` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#speciesvalidity)) |

`n_totalnumber` and `n_haul` are two routes to the same number, and they
do not always agree. For fish they are close. For invertebrates, which
are often counted and not measured, `n_haul` sees only part of the
catch.

### Codes in the catch tables

These are ICES’s codes, and only those that occur in `HL`.

**`SpeciesValidity`** says which data were recorded for the species in
the haul. Keeping only `1` removes real records, not only poor ones.
ICES’s own sources differ on which codes enter its products; the notes
here are from its vocabulary.

| Code | Meaning |
|:---|:---|
| `0` | Invalid information. Use in data products: no. |
| `1` | Representative length information (length measurements, numbers and category catch weights). Use in data products: yes. |
| `2` | Representative length information only for commercial/assessed species. Full set of species to be completed next year after a two-years ban to allow national data use. Use in data products: yes, only for commercial/assessed species. |
| `4` | Total number only. No length measurements or category catch weight. Use in data products: yes. |
| `5` | Presence/absence only. No length measurements, numbers or category catch weights. Use in DATRAS products: yes. |
| `6` | Category catch weight only. No length measurements or numbers. Use in DATRAS products: yes. |
| `7` | Numbers and category catch weights only. No length measurements. Use in DATRAS products: yes. |
| `10` | Length measurements and numbers only. No category catch weights. Use in data products: yes. |

**`LengthType`**

| Code | Meaning                     |
|:-----|:----------------------------|
| `1`  | Total Length, linear        |
| `2`  | Standard Length             |
| `3`  | Pre Supra-Caudal Fin Length |
| `4`  | Pre Anal-Fin Length         |
| `5`  | Mantle Length               |
| `6`  | Carapace Length             |
| `7`  | Carapace Width              |
| `8`  | Second Dorsal Fin Length    |
| `9`  | Shell Height                |
| `10` | Shell Width                 |

**`SpeciesSex`**

| Code | Meaning      |
|:-----|:-------------|
| `B`  | Berried      |
| `F`  | Female       |
| `M`  | Male         |
| `U`  | Unidentified |

**`DevelopmentStage`**

| Code | Meaning  |
|:-----|:---------|
| `B`  | Berried  |
| `E`  | Egg      |
| `J`  | Juvenile |

## `species`

One row per taxon code that occurs in `HL` or `CA`, with its name and
classification from WoRMS.

| Column | Type | Unit | Key | Meaning |
|:---|:---|:---|:---|:---|
| `Valid_Aphia` | number |  | \* | WoRMS AphiaID, as in the DATRAS records. Never replaced by a newer code |
| `latin` | text |  |  | Scientific name in WoRMS |
| `species` | text |  |  | English common name; the first WoRMS lists, and missing where it has none |
| `rank` | text |  |  | Taxonomic rank of the code (`Species`, `Genus`, `Family`, …) |
| `kingdom` | text |  |  | Kingdom |
| `phylum` | text |  |  | Phylum |
| `class` | text |  |  | Class; missing for a code above that rank |
| `order` | text |  |  | Order; missing for a code above that rank, or where WoRMS assigns none |
| `family` | text |  |  | Family; missing for a code above that rank, or where WoRMS assigns none |
| `genus` | text |  |  | Genus; missing for a code above that rank |
| `worms_status` | text |  |  | What WoRMS says of the code: `accepted` for nearly all, otherwise why it is not (`unaccepted`, `superseded combination`, …) |
| `worms_aphia` | number |  |  | The code WoRMS uses for the taxon today. Differs from `Valid_Aphia` where the name has been replaced |
| `worms_name` | text |  |  | The name that goes with `worms_aphia` |

## `length_weight`

One row per taxon in `species`: the coefficients of weight = a x
length^b, with length in centimetres and weight in grams, and where they
come from. These are estimates obus makes or borrows, not DATRAS data.

| Column | Type | Unit | Key | Meaning |
|:---|:---|:---|:---|:---|
| `Valid_Aphia` | number |  | \* | WoRMS AphiaID, as in `species` |
| `a` | number |  |  | Coefficient a, for the middle of the length class and not its lower bound; missing where there is no estimate |
| `b` | number |  |  | Exponent b; missing where there is no estimate |
| `lw_source` | code |  |  | Where `a` and `b` come from, or why there are none |
| `n_ca` | number |  |  | Number of individuals in the fit; only for `ca_fit` |
| `r2` | number |  |  | R-squared of the fit, on the log scale; only for `ca_fit` |
| `sigma` | number |  |  | Residual standard deviation of the fit, on the log scale; only for `ca_fit` |
| `length_bearing` | yes/no |  |  | Whether the taxon has any length measurement in `HL` |

**`lw_source`**, from the best evidence to none. The first that applies
is used.

| Code | Meaning |
|:---|:---|
| `ca_fit` | Fitted by obus to the individual weights in CA |
| `fishbase_bayes` | FishBase’s estimate for the species |
| `fishbase_genus` | FishBase’s estimates pooled over the genus |
| `fishbase_family` | FishBase’s estimates pooled over the family |
| `sealifebase_species` | SeaLifeBase’s studies of the species, for invertebrates |
| `sealifebase_genus` | SeaLifeBase’s studies pooled over the genus |
| `sealifebase_family` | SeaLifeBase’s studies pooled over the family |
| `default_constant` | a = 0.01 and b = 3, a fish of ordinary shape; used where nothing better was found |
| `unresolved` | No estimate found, though one would make sense |
| `not_applicable` | Weight does not follow from a length in this group (jellyfish, sponges, starfish, …) |

[`dr_add_predicted_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md)
uses this table, and keeps `lw_source` beside each predicted weight.

## `length_type_conversion`

One row per species and length type that can be converted to total
length: total length = intercept + slope x length, both in centimetres.
Only conversions traced to a publication are included.

| Column | Type | Unit | Key | Meaning |
|:---|:---|:---|:---|:---|
| `Valid_Aphia` | number |  | \* | WoRMS AphiaID, as in `species` |
| `from_type` | text |  | \* | The length type converted from ([`LengthType` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#lengthtype)) |
| `intercept` | number | cm |  | Intercept of the conversion |
| `slope` | number |  |  | Slope of the conversion |
| `source` | text |  |  | The publication the conversion comes from |

The whole table:

| Valid_Aphia | latin                    | from_type | intercept |  slope | source        |
|------------:|:-------------------------|:----------|----------:|-------:|:--------------|
|      126472 | Macrourus berglax        | 4         |    5.2320 | 2.3455 | Atkinson 1991 |
|      158960 | Coryphaenoides rupestris | 4         |   -1.6368 | 4.7399 | Atkinson 1981 |

## `hl_flag`

One row per flag on a species in a haul; a species with several flags
has several rows, and one with none has no row. The flags describe the
records and nothing is corrected. Most mark a property of the data, not
an error.

| Column | Type | Unit | Key | Meaning |
|:---|:---|:---|:---|:---|
| `.id` | text |  | \* | Haul identifier, as in `HL_summary` |
| `Valid_Aphia` | number |  | \* | WoRMS AphiaID of the taxon ([`Valid_Aphia` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-hl.html#valid_aphia)) |
| `code` | text |  | \* | The flag; `hl_flag_code` says what it means |

## `hl_flag_code`

One row per flag used in `hl_flag`.

| Column | Type | Unit | Key | Meaning |
|:---|:---|:---|:---|:---|
| `code` | text |  | \* | The flag, as in `hl_flag` |
| `kind` | code |  |  | What sort of thing the flag records; not how serious it is |
| `affects` | code |  |  | Which columns the flag concerns |
| `label` | text |  |  | The flag in a few words |
| `meaning` | text |  |  | What the flag means and how the record came to have it |
| `evidence` | text |  |  | The ICES document behind it, or `derived` where it rests on the data alone |

**`kind`**

| Code          | Meaning                                               |
|:--------------|:------------------------------------------------------|
| `property`    | The format behaving as documented; not a defect       |
| `intrinsic`   | A difference that cannot come out exact; not a defect |
| `suspect`     | A recognisable defect in the submission               |
| `unexplained` | A real pattern whose cause is not established         |

**`affects`**

| Code     | Meaning             |
|:---------|:--------------------|
| `count`  | The numbers         |
| `weight` | The weights         |
| `rate`   | The values per hour |
| `both`   | Numbers and weights |

### The flags

A long explanation opens with a click.

[TABLE]

## ICES’s own products

The release also holds `CPUEL.parquet` and `FL.parquet`: ICES’s catch
per unit effort at length and its FlexFile, with ICES’s own column names
and every row, plus `.id` where a row can be matched to one haul.
[`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
does not open them. CPUEL can hold more than one calculation for the
same haul, told apart by `Cal_DateID`, so summing without choosing one
can count a haul twice.
