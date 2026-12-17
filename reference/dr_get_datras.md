# Build a DATRASraw object from obus's published tables

Assembles the three-table `DATRASraw` object that DATRAS and DATRASextra
consume, reading from the parquet archive rather than from a DATRAS
exchange file. The result is accepted by
`DATRASextra:::.check_class_datras()` and runs DATRASextra's downstream
pipeline unmodified.

## Usage

``` r
dr_get_datras(
  survey,
  years = NULL,
  quarters = NULL,
  species = NULL,
  ca = TRUE,
  haulval = NULL,
  stdspec = NULL,
  aphia = lifecycle::deprecated()
)
```

## Arguments

- survey:

  Character vector of `Survey` codes, e.g. `"NS-IBTS"`. `NULL` takes
  every survey, which is rarely what you want.

- years:

  Integer vector of years. `NULL` takes all.

- quarters:

  Integer vector of quarters. `NULL` takes all.

- species:

  Latin names (`"Gadus morhua"`) or numeric `Valid_Aphia` codes, as in
  `dr_con("species")`. `NULL` takes every species, which is right for
  species composition and richness and wrong for anything downstream of
  [`add_numbers_at_length()`](https://tokami.github.io/DATRASextra/reference/add_numbers_at_length.html).

- ca:

  Include the CA (age and individual biology) table? Needed for
  age-length keys; `FALSE` skips the read.

- haulval:

  Character vector of `HaulValidity` codes to retain, e.g. `"V"`. `NULL`
  (default) retains every haul, matching
  [`dr_hl_length`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md);
  obus does not filter unless asked.

- stdspec:

  Character vector of `StandardSpeciesCode` values to retain. `NULL`
  (default) retains every haul.

- aphia:

  **\[deprecated\]** Use `species`.

## Value

A list of three data frames – `CA` (or `NULL`), `HH`, `HL`, in that
order, because DATRAS indexes them positionally – with class
`c("datras_raw", "DATRASraw")`.

## Details

**Why obus builds this rather than calling DATRAS.** DATRAS publishes no
constructor.
[`readExchange()`](https://rdrr.io/pkg/DATRAS/man/readExchange.html),
[`readExchangeDir()`](https://rdrr.io/pkg/DATRAS/man/readExchangeDir.html),
[`readICES()`](https://rdrr.io/pkg/DATRAS/man/DATRAS-internal.html),
[`getDatrasExchange()`](https://rdrr.io/pkg/DATRAS/man/getDatrasExchange.html),
[`downloadExchange()`](https://rdrr.io/pkg/DATRAS/man/downloadExchange.html)
and
[`DATRASextra::read_datras()`](https://tokami.github.io/DATRASextra/reference/read_datras.html)
all parse a DATRAS exchange file, and
[`write_datras()`](https://tokami.github.io/DATRASextra/reference/write_datras.html)
writes one back rather than serialising the object, so there is no route
in that does not go through the CSV parser. The function that derives
everything a `DATRASraw` carries beyond the submitted columns,
`addExtraVariables()`, is unexported. obus therefore reproduces that
derivation. Constructing the object needs no DATRAS code – it is a
three-element list with a class attribute – so DATRAS is `Suggests`,
used only for the optional `Roundfish` column.

**HL comes from the two published catch tables, never from raw HL.**
`HL_length` supplies the measured length classes and `HL_summary` the
species that were counted or weighed but never measured – which DATRAS
carries as HL rows with a missing length, and which species richness
needs. `data-raw/CHECK_datras_adapter.R` is the demonstration that
nothing DATRAS reads is lost in the split: 11/11 checks, every one max
gap 0, including an identical stratified index.

**One species at a time, from
[`add_numbers_at_length()`](https://tokami.github.io/DATRASextra/reference/add_numbers_at_length.html)
onward.** That is DATRAS's constraint, not obus's. Its derived
quantities live as `haul` \\\times\\ `length` matrices on HH with no
species dimension, so
[`addSpectrum()`](https://rdrr.io/pkg/DATRAS/man/DATRAS-internal.html)
pools whatever species are present (it warns) and
[`rawALK()`](https://rdrr.io/pkg/DATRAS/man/rawALK.html)/[`fitALK()`](https://rdrr.io/pkg/DATRAS/man/fitALK.html)/[`addNage()`](https://rdrr.io/pkg/DATRAS/man/addNage.html)
pool them silently.

Nothing is *removed* by those functions – HL keeps `Species` and
`Valid_Aphia` untouched. What is added is an unlabelled sum, and no
later step can label it or undo it. That makes the ordering load-bearing
rather than stylistic: subset first, *then* derive. Subsetting
afterwards looks like it worked and does not, because
`subset.DATRASraw()` filters whichever component holds the column, and
`Species` is not in HH – so CA and HL shrink to one species while `N`
and `HaulN`, which live on HH, keep their pooled values. On
DATRASextra's own `mini` that leaves `HaulN` 19x too high for the single
species HL now claims to hold, with no warning and nothing inconsistent
for a check to catch. Pass a single `species` here, or
[`subset()`](https://rdrr.io/r/base/subset.html) before the first
`add_*()` call.

**`$` on the result depends on whether DATRAS's namespace is loaded.**
DATRAS registers an S3 method `$.DATRASraw` that is
`x[[2]][[name, exact = FALSE]]`, redirecting `x$foo` into the HH table.
R registers it on *load*, not on attach, so `loadNamespace("DATRAS")` is
enough and [`library()`](https://rdrr.io/r/base/library.html) is not
needed – and this function's own
[`requireNamespace()`](https://rdrr.io/r/base/ns-load.html) call
triggers it. With the method live `x$HaulDur` works and `x$HH` is
`NULL`; without it, the reverse. Use `x[["HH"]]` to reach a table either
way.

**Haul-level dimensions survive; record-level ones do not.** After
[`add_numbers_at_length()`](https://tokami.github.io/DATRASextra/reference/add_numbers_at_length.html)
the `N` matrix is `haul` \\\times\\ `length`, but each row is still a
haul, so anything HH carries – `Year`, `Quarter`, `Gear`, `StatRec`,
`Depth` – can be split back out with `calc_stratified_index(by = ...)`.
Nothing does it for you: leaving `quarters = NULL` and then taking
`by = "Year"` pools the quarters into one number without warning
(NS-IBTS 2022 cod: 28.8 pooled, against 10.5 in Q1 and 39.5 in Q3).
[`rawALK()`](https://rdrr.io/pkg/DATRAS/man/rawALK.html) pools them too,
and it has no `Quarter` guard at all – fish grow between quarters, so
build age-length keys within one. `getAccuracyCM()` likewise takes the
coarsest `LngtCode` across everything in the object.

**Getting back out.** There is no inverse in either package: no
`as.list` method, nothing named `as*` in DATRAS, and DATRASextra's
[`as_table()`](https://tokami.github.io/DATRASextra/reference/as_table.html)/[`as_long_format()`](https://tokami.github.io/DATRASextra/reference/as_long_format.html)/
[`as_wide_format()`](https://tokami.github.io/DATRASextra/reference/as_wide_format.html)/[`as_fishglob()`](https://tokami.github.io/DATRASextra/reference/as_fishglob.html)
are all HH-only projections. Three routes, depending on what you want
back:

- **The three tables:** `unclass(x)` – it is already a plain list, so
  this is the whole of it.

- **What DATRAS added** (`N`, `Nage`, `HaulN`, `HaulWgt`, `SweptArea`):
  `as.data.frame(x, response = "Nage")` or
  `DATRASextra::as_long_format(x)`. Rejoining to obus is one line,
  because `.id` and `haul.id` paste the same eight fields in the same
  order: `dplyr::mutate(out, .id = as.character(haul.id))`.

- **obus's names and parquet types:**
  [`dr_con`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md).
  Do not round-trip for this. Measured on NS-IBTS 2022 Q1, the return
  leg preserves the parquet type on 46 of 70 HH columns and 7 of 33 CA
  columns – `character` becomes `factor` throughout, and
  `Year`/`Quarter` become factors – and every column that survives comes
  back under its legacy ICES name (`Platform` as `Ship`, `StartTime` as
  `TimeShot`). That is DATRAS's own convention, imposed by
  [`readExchange()`](https://rdrr.io/pkg/DATRAS/man/readExchange.html)
  too, and `subset.DATRASraw()` depends on it. The parquet is not lost,
  so read it again rather than rebuilding it.

## See also

[`dr_con`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
for the tables this reads.

## Examples

``` r
if (FALSE) { # \dontrun{
d <- dr_get_datras("NS-IBTS", years = 2020:2023, quarters = c(1L, 3L),
                  species = 127139L, haulval = "V")

library(DATRASextra)
d <- add_numbers_at_length(d)
d <- add_total_numbers_by_haul(d)
d <- add_swept_area(d)
calc_stratified_index(d, cpue_method = "per_swept_area", by = "Year")
} # }
```
