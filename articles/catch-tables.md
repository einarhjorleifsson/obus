# Two catch tables for DATRAS

This article is about two tables — `HL_length` and `HL_summary` — that
[obus](https://einarhjorleifsson.github.io/obus/) derives from the
DATRAS HL record, and about why the record makes them necessary. It
describes what the package does now; it does not propose changes to it.

**What it argues for is the tables, not the package.** They are the
calculation nearly every DATRAS analysis performs before it does
anything else, and the right home for them is ICES’s own product suite,
next to CPUEL — computed once, centrally, and served to everyone, rather
than re-implemented once per institute, once per language and once per
working group.

This is not a proposal in the abstract. Built from these two tables and
nothing else, [obus](https://einarhjorleifsson.github.io/obus/) computes
ICES’s own CPUEL product for every survey in the archive, where ICES
computes it for a few, and agrees with it on most counts where the two
overlap, the exceptions named below; and the `{DATRAS}` and
[DATRASextra](https://tokami.github.io/DATRASextra/) packages run on
them **unmodified**, reproducing numbers at length, totals per haul,
swept area and a stratified abundance index with no difference at all —
the index a working group would report comes out the same to every
digit. Both demonstrations are below, with the places they fall short
named rather than glossed. If ICES served these two tables,
[`{obus}`](https://github.com/einarhjorleifsson/obus) would not need to
exist, and that would be the better outcome.

``` r

library(obus)
library(dplyr)
library(ggplot2)
```

Every claim below is either a quotation from an ICES document or a
measurement of the archive, given as code you can run. [How this article
was made](#how-this-article-was-made), in the appendices, says what
counts as evidence and how the figures are kept from drifting as the
archive grows.

## Part I. What is wrong with the HL table

### A good record, and a poor table

HL does the job it was designed for — capturing, faithfully and
completely, what a country submitted for a haul. That is not the same
job as being the table you analyse from, and this part is about the
difference. Nothing below is an argument that the format is broken; it
is an argument that the record and the analysis want different shapes,
and that the conversion between them is being done separately by
everyone who needs it.

What a country sends ICES for one haul is a set of length rows: a length
class, a number, a raising factor relating a measured sub-sample to the
whole catch, and — repeated on every row — the totals for that species
category in number and weight.

**What that number means depends on how the country chose to submit.**
Under most conventions it is fish *measured*, and the raising factor is
what relates it to fish caught. Under `DataType` C it is neither: the
submitter has already raised it *and* already scaled it to one hour of
towing, so the row carries a catch rate and the factor is 1. Note which
way that scaling goes: 88% of `C` hauls are shorter than an hour, most
of them half-hour tows, so the number written on the row is usually
**larger** than the number of fish actually caught, not smaller. This is
not a corner case. `C` covers 33% of all the hauls in the archive, and
32% of its length rows.

Given the `DataType`, any one row is unambiguous. **It is the column
that is ambiguous**, across submissions — and the `DataType` is not in
HL at all. It is in the haul record, which is why no amount of reading
an HL row tells you what its numbers are.

Getting from a submission to a catch is the same short list of steps for
every survey in the archive:

- raise the measured numbers by the sub-sampling factor — except where
  the convention has already done it;
- turn the length class into a length, in known units;
- decide what to do when the raising factor is missing, or the haul
  lasted no time at all;
- avoid adding up a total the submitter repeated across sex rows,
  sampling categories or record types.

Nearly every DATRAS analysis begins there, and they are the same steps
every time.

### Three tallies in one table

The steps above are bookkeeping. The reason they are *easy to get wrong*
is structural, and it is worth naming before the tables that fix it.

**HL is one table doing three jobs.** Its columns are three different
tallies of three different things:

| Tally | Columns | What it counts |
|----|----|----|
| **by length** | `LengthClass`, `NumberAtLength` | fish in each length class |
| **of the sub-sample** | `SubsampledNumber`, `SubsamplingFactor`, `SubsampleWeight` | what was examined, and how it scales to the catch |
| **of the catch** | `TotalNumber`, `SpeciesCategoryWeight` | what came aboard |

Only the first has a row of its own. The other two are one value each,
and because the file offers only one kind of row they are **written onto
every length row of that category**. [One haul, from submission to catch
at length](#one-haul-from-submission-to-catch-at-length) below shows
exactly this in a sprat record.

That is not a DATRAS eccentricity. It is the textbook case of what
Wickham ([Wickham 2014](#ref-wickham2014tidy)) describes as storing
*multiple observational units* — several different things being counted
— in one table, and the consequence is exactly the one the format’s
users keep meeting: **a column you must not add up.** Add `TotalNumber`
down a species’ length rows and you count the same catch once for every
length class it happened to be measured in. Every repeated-value trap in
DATRAS comes back to this one thing.

**The three tallies are not merely stacked — they can come apart.**
Under pseudo-category sampling the sub-sample really is finer than the
catch: the raising factor belongs to the sub-category, while the total
and the weight belong to the main category above it. Take every `P` main
category that was split into more than one sub-category, and ask which
of the three fields move together:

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

In almost every one of them the raising factor changes from sub-category
to sub-category while the total and the weight stay put. Three levels of
description, and one kind of row to write them all on.

That is why ICES’s own sum
`TotalNumber = SubsampledNumber × SubsamplingFactor` cannot hold under
`P`: its three terms do not all describe the same thing.

Two further properties compound it:

- **`LengthClass` is a number whose unit *and resolution* are in another
  column.** `LengthCode` says whether the value is millimetres or
  centimetres, so the number alone does not say what it measures — but
  it also says how wide the length class is, and that is the harder
  half.
- **`NumberAtLength` is a quantity whose identity is in another
  *table*.** As above, it is a measured count or an hourly rate
  depending on `DataType`, which lives in HH. You cannot tell from the
  HL row in front of you.

**The resolution is the harder half because the unit does not imply
it.** Two codes report millimetres and two of the three centimetre codes
are not 1 cm: `.` is 1 mm classes and `0` is 5 mm; `1`, `2` and `5` are
1, 2 and 5 cm (though the archive holds no `2`). So a `LengthClass` of
150 is the same 15 cm fish under `.` and under `0`, but in one case it
stands for a class 1 mm wide and in the other 5 mm. Across the archive
the classes run from 1 mm to 5 cm — a fiftyfold range — and
`LengthClass` is the class’s **lower edge**, not the fish, so without
the code you know neither where the class starts nor how far it extends.

**Most of that variation is good practice, not sloppiness.** Resolution
is chosen to suit the fish: within one country, platform and year, the
code is constant for a given species in 96% of cases — and the choices
are the ones a biologist would make, herring and sprat measured in 5 mm
classes, cod, plaice, haddock and whiting in 1 cm.

``` r

dr_con("HL") |>
  filter(!is.na(LengthCode), LengthCode != "-9") |>
  group_by(Country, Platform, Year, Valid_Aphia) |>
  summarise(codes = n_distinct(LengthCode), .groups = "drop") |>
  summarise(platform_year_species = n(),
            one_code_throughout   = sum(as.integer(codes == 1)),
            more_than_one         = sum(as.integer(codes > 1))) |>
  collect()
#> # A tibble: 1 × 3
#>   platform_year_species one_code_throughout more_than_one
#>                   <dbl>               <dbl>         <dbl>
#> 1                 75786               72658          3128
```

**What bites is that the choice is the submitter’s, not the species’.**
The same fish is measured at different resolutions by different
programmes:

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

Cod arrives in all four widths — mostly 1 cm, but 122,394 length rows at
1 mm and a few thousand at 5 cm, a fiftyfold spread for one species.
Herring is mostly 5 mm and substantially 1 mm. So the moment you pool a
species across surveys — which is what a stratified index does — you are
pooling classes of different widths.

Why that matters is arithmetic, not bookkeeping. A count in a 5 cm class
and a count in a 1 mm class are not the same measurement, and no unit
conversion makes them so: at equal abundance the wider class simply
collects more fish. Add them together and the result is not a length
distribution that is wrong by some correctable factor — it is not a
length distribution. [obus](https://einarhjorleifsson.github.io/obus/)
therefore resolves `LengthCode` once, on reading, into `length_mm`,
`length_cm` and `accuracy`, so the class width travels with every row
instead of being recoverable only by going back to HL.

**Why this is easy to miss.** The conventions vary far more between
surveys than they do inside any one of them. Most surveys have submitted
under a single convention for their whole history, and it is always
either `R` throughout or `C` throughout:

``` r

dr_con("HH") |>
  filter(DataType != "-9") |>
  distinct(Survey, DataType) |>
  group_by(Survey) |>
  summarise(conventions = n(),
            submits = ifelse(n() == 1, min(DataType, na.rm = TRUE), "mixed"),
            .groups = "drop") |>
  count(conventions, submits) |>
  collect()
#> # A tibble: 4 × 3
#>   conventions submits     n
#>         <dbl> <chr>   <dbl>
#> 1           2 mixed       5
#> 2           1 C           6
#> 3           1 R          14
#> 4           3 mixed       4
```

Neither `S` nor `P` ever defines a survey on its own: every `S` haul in
the archive sits inside a survey that also submits `R`, and `P` appears
only in surveys that also use `R` and `C`. So the two conventions that
stand alone are exactly the two that disagree about what
`NumberAtLength` counts.

The practical effect is that within one survey `NumberAtLength` usually
means one stable thing, and nothing in the record warns you that it
means something else in the next survey along. The column is clear
locally and ambiguous only archive-wide, which is the kind of problem
that survives a long time, because every individual dataset is
self-consistent. The mixed surveys are where it becomes visible without
leaving home — NS-IBTS carries `R`, `C` and `P` together, BITS `R` and
`C`. Even there it tends to nest: 8 of the 17 national programmes inside
those two surveys have only ever used one convention, so a single
country’s series can still look perfectly uniform.

**And no one who submits ever uses the whole format.** The archive as a
whole draws on 4 `DataType` conventions, 4 `LengthCode` values and 13
`SpeciesCategory` codes. The unit that actually samples and uploads is
nearer a platform than a country — `Platform` stands in for the
institutes within a country, and Germany runs 19 of them, the
Netherlands 13, Norway 12 — so count what each country and platform
between them ever uses:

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

81 of the 98 record their catch one way only, and no single platform
ever uses more than 3 of the 4 conventions. The closer you look at the
unit that does the work, the smaller its corner of the format gets: at
country level 13 of 22 never vary, at platform level 81 of 98. Adding
time tightens it again — in 1,233 of 1,355 platform-years the catch is
reported one way throughout.

That is the position someone is in when they upload. They sample in a
single, settled way, and must then express it in a format built wide
enough to hold everybody else’s way of working too — most of which is
irrelevant to them, and therefore most of which they have little reason
to understand well. The parts they never use are the parts they are most
likely to fill in wrongly.

This is worth stating plainly, because a list of DATRAS’s data issues
could otherwise read as a list of other people’s mistakes. It is better
read as the cost of one row shape serving every sampling practice in the
community at once.

Length units run the other way and are worse for it: **20 of the 29
surveys use more than one `LengthCode`**, so there the variation is
inside the series rather than between them.

The remedy for the first problem — several different things being
counted in one table — is to give each of them a table of its own, and
that is what `HL_length` and `HL_summary` are: not a packaging decision,
but the splitting apart that the record has been asking for. Each holds
one row per observation of one kind, and each column means one thing in
one unit: `length_mm` is always millimetres, `n_haul` is always a
whole-haul count, `n_hour` is always a rate per hour. The branching on
`DataType` and `LengthCode` is worked out once, when the tables are
built, instead of in every analysis that reads them.

**Two tables, three tallies.** `HL_length` is the length tally and
`HL_summary` the catch tally. The sub-sample tally gets no table of its
own: `SubsamplingFactor`, `SubsampledNumber` and `SubsampleWeight`
appear in neither file. What survives of it is `n_measured`, the count
of fish actually put through the calipers, carried alongside the lengths
in both tables; the raising factor is applied and then discarded.

**Is a third table warranted? Probably not, and the reason is what it
would be used for.** The sub-sample tally answers questions about
*method* — how much of the catch was examined, whether a raising factor
is plausible, how a provider’s sampling changed over time. Those are
quality-control and methodological questions, and they are asked at the
record level by people who want the records: HH and HL themselves, which
ICES already serves and which
[obus](https://einarhjorleifsson.github.io/obus/) exposes unchanged
through
[`dr_con_raw()`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md).
A derived table would be a second copy of something nobody was
struggling to obtain. The catch tables exist because the catch questions
need arithmetic that is easy to get wrong; the sampling questions need
the raw fields undisturbed, which is a different service.

One piece of the sub-sample tally does earn a place in both tables, and
it is carried: `n_measured`. How much of a length distribution was
measured rather than raised is a question asked *about a catch*, at the
level of the catch, which is why it belongs here and the factor does
not. What genuinely disappears is `SubsampleWeight`, and with it the
only candidate cross-check the weight path has — that is a real loss
rather than a tidy-up, and an open question rather than a settled one.

## Part II. The two tables

### The two tables, formally

So much for why they have the shape they do. This is what they actually
contain. Both are one flat parquet file, read on demand.

**`HL_length`** — one row per species at one length class in one haul,
for species that were actually measured. `*` marks the fields that
together identify a row.

| Column | Type | Key | Meaning |
|:---|:---|:---|:---|
| `.id` | character | \* | Haul identifier, built by obus from the eight fields ICES uses to identify a haul |
| `Survey` | character |  | Survey code, e.g. `NS-IBTS` |
| `Year` | integer |  | Year of the haul |
| `Quarter` | integer |  | Quarter of the haul |
| `Valid_Aphia` | integer | \* | WoRMS AphiaID of the accepted taxon |
| `latin` | character |  | Accepted scientific name |
| `species` | character |  | Common name |
| `rank` | character |  | Taxonomic rank of the identification (`Species`, `Genus`, `Family`, …) |
| `length_mm` | integer | \* | Lower bound of the length bin, in millimetres |
| `length_cm` | numeric |  | `length_mm / 10`, carried because the two user communities count in different units |
| `accuracy` | numeric | \* | Bin width in centimetres, from ICES `LngtCode` |
| `LengthType` | character | \* | ICES `LenMeasType` – which landmark was measured (total, standard, pre-anal-fin, …) |
| `SpeciesSex` | character | \* | ICES `Sex`, as reported: `F`, `M`, `U`, `B` (berried) or `NA` (never assessed) |
| `DevelopmentStage` | character | \* | ICES `DevStage`, as reported |
| `n_haul` | numeric |  | Number at this length in the whole haul: `NumberAtLength` x `SubsamplingFactor` |
| `n_hour` | numeric |  | `n_haul` standardised to one hour fished |
| `n_measured` | numeric |  | `NumberAtLength` as submitted, before raising – how many fish went through the calipers. `NA` where `DataType == "C"`, which reports a rate |
| `SpeciesValidity` | character | \* | ICES `SpecVal` – the *record type*, i.e. what data is present; not a quality flag |

**`HL_summary`** — one row per species in one haul, for *every* species
recorded, measured or not.

| Column | Type | Key | Meaning |
|:---|:---|:---|:---|
| `.id` | character | \* | Haul identifier, built by obus from the eight fields ICES uses to identify a haul |
| `Survey` | character |  | Survey code, e.g. `NS-IBTS` |
| `Year` | integer |  | Year of the haul |
| `Quarter` | integer |  | Quarter of the haul |
| `Valid_Aphia` | integer | \* | WoRMS AphiaID of the accepted taxon |
| `latin` | character |  | Accepted scientific name |
| `species` | character |  | Common name |
| `rank` | character |  | Taxonomic rank of the identification (`Species`, `Genus`, `Family`, …) |
| `n_totalnumber` | numeric |  | The submitted `TotalNo` – the one per-species haul total present whether or not anything was measured |
| `n_totalnumber_hour` | numeric |  | `n_totalnumber` standardised to one hour fished |
| `n_haul` | numeric |  | The same quantity reached the other way, by raising the length frequencies. The two do not always agree, and that gap is a finding |
| `w_haul` | numeric |  | Submitted `CatCatchWgt` for the species in the haul |
| `w_hour` | numeric |  | `w_haul` standardised to one hour fished |
| `n_measured` | numeric |  | Fish actually measured, before raising. `0` for a species with no length data; `NA` where `DataType == "C"` |
| `p_females` | numeric |  | Proportion female, derived from the per-sex counts |
| `SpeciesValidity` | character | \* | ICES `SpecVal` – the *record type*, i.e. what data is present; not a quality flag |

Three things are worth saying about those keys before Part III takes
them apart. `HL_length` is identified by eight fields because ICES’s own
record identity puts them there, and dropping one silently merges counts
that were separate observations — [what makes a row
unique](#what-makes-a-row-unique) measures how often. If you want the
numbers added up more coarsely,
[`dr_hl_collapse()`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_collapse.md)
is the route to use; it carries guards that a hand-rolled
[`group_by()`](https://dplyr.tidyverse.org/reference/group_by.html)
loses; it is described under [what makes a row
unique](#what-makes-a-row-unique). And `SpeciesValidity` is in both keys
because it is a record type rather than a quality flag — filtering it
away discards real records. Adding across it needs one rule per column:
where a species has several record types in a haul, `HL_summary` almost
always carries the same submitted total and weight on each, so those are
taken once, while the length-derived `n_haul` is summed.
[`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
does exactly that.

**You never need an AphiaID.** Both tables carry `latin`, `species` and
`rank` alongside `Valid_Aphia`, so a species is selected by name:

``` r

dr_con("HL_length") |> filter(species == "Atlantic herring")
dr_con("HL_length") |> filter(latin == "Sprattus sprattus")
```

That is not cosmetic. `Valid_Aphia == 126425` is unreadable,
unverifiable on sight, and a typo in it returns an empty table rather
than an error — which is the same failure mode as a wrong survey code,
and just as quiet.

### The same calculation as CPUEL, and where the numbers differ

ICES already publishes this table. It is called **CPUEL** — catch per
unit effort at length: numbers per hour by haul, species and length
class, ([ICES Data Centre – DATRAS 2021](#ref-ices2021units)) — and it
is the natural starting point for length-based work, computed centrally
so that nobody has to raise a sub-sample again.

It covers **8 of the archive’s 29 surveys**:

``` r

cpuel <- duckdbfs::open_dataset(paste0(
  "https://github.com/einarhjorleifsson/mimisbrunnur/releases/download/",
  "tables-v2026.12/CPUEL.parquet"))
cpuel |> distinct(Survey) |> count() |> collect()
#> # A tibble: 1 × 1
#>       n
#>   <dbl>
#> 1     8

dr_con("HH") |> distinct(Survey) |> count() |> collect()
#> # A tibble: 1 × 1
#>       n
#>   <dbl>
#> 1    29
```

**`HL_length` computes the same quantity for all 29.** That is a claim
about definition and coverage: raised numbers at length, per haul,
species and length class, by the same arithmetic, for every survey in
the archive rather than for 8 of them.

Whether the two also agree *number for number* where they overlap is a
separate question, and it deserves a straight answer rather than a match
rate. Take every CPUEL record with a real catch and ask whether
`HL_length` has the same haul, species and length, and if so whether the
count agrees. CPUEL identifies a haul by six fields, not eight, so hauls
whose six fields are ambiguous are left out, as are hauls HH marks
non-valid and years after the last one CPUEL computed for each survey.
CPUEL also keeps ICES’s column names (`AphiaID`, `LngtClas` in
millimetres, `CPUE_number_per_hour`), and can hold more than one
calculation batch (`Cal_DateID`) for a haul; each batch’s record is
compared on its own, so none is dropped and none is added to another:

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

Across 6,645,577 comparable records, **1.4% of CPUEL’s rows have no
`HL_length` partner and 5.1% of its counts differ** — 91,508 rows and
335,085 counts. For two tables that should be the same calculation, that
is not a rounding residual.

Some of it is understood. The two are separate products with their own
calculation dates, so a haul recalculated for one and not the other will
differ, and the comparison cannot separate that from a real
disagreement. A haul’s calculation batches overlap only on BITS;
elsewhere each batch adds species or lengths the others lack, and where
two batches give one record different values, at most one of them can
agree. On BITS, CPUEL converts cod, and only cod, to the survey’s
standard trawl ([ICES Data Centre – DATRAS
2014](#ref-ices2014bitsconversion)): every other species agrees, and cod
agrees on TVL and on no other gear — a choice a generalised product
would have to make deliberately rather than inherit. Set BITS aside and
counts agree on 97.5% for the remaining 7 surveys. One batch accounts
for most of SWC-IBTS’s residual and part of EVHOE’s: a recalculation of
hake alone, dated December 2018, which keeps each haul’s total but
spreads it over different lengths. Both are taken apart in entry C1 of
the *DATRAS data issues* register, an appendix of the datrasdoodle2
book.

So: the same calculation, demonstrably; the same numbers, not yet.
Closing that gap is work neither this article nor the package has
finished, and a reader deciding whether to use one table in place of the
other should know which of the two claims they are relying on. [Building
CPUEL from `HL_length`](#building-cpuel-from-hl_length) in the
appendices shows what the comparison looks like on a single
survey-quarter.

**Two further differences are by design, not residual.**

- **Sex.** CPUEL’s `IndividualSex` is empty on every survey but EVHOE.
  `HL_length` keeps `SpeciesSex` wherever it was recorded, and some
  surveys sex much of what they measure — 69% of Can-Mar’s length
  records are female, male or berried, 62% of SP-ARSA’s and 57% of
  SP-PORC’s.
- **Zero rows.** 47% of CPUEL’s rows are explicit zeros; `HL_length`
  adds none. That is not an oversight but the reason it generalises. A
  zero only means *none caught* if you know the species was in scope for
  that haul, and settling that universe is a survey-by-survey judgement.
  Leaving it out is what lets the same function work identically on all
  29 surveys instead of stopping at 8 — and it leaves the choice of
  universe with you.

None of that is a complaint about CPUEL. ICES’s Data Centre builds and
maintains real, working products — CPUE by length, by age, catch weight,
abundance indices — computed centrally so that the tools that use them
can read them straight off. That is the right shape, and it is the shape
this article is asking for more of. The argument is narrower than it may
sound: the length-frequency half of that suite does not need the
zero-fill question answered first, so it can be built for every survey.

### What this saves you later

`HL_length` and `HL_summary` exist so that those four steps — raise the
measured numbers, resolve the length units, decide what to do when the
factor or the duration is missing, and avoid adding up a total the
submitter repeated — are done once, the same way for the whole archive,
following ICES’s own written procedure. And so that the hauls where they
cannot be done cleanly are visible rather than quietly absorbed.

Done by hand, none of the four is hard, exactly. They are a lot of
bookkeeping to get right every time, and easy to get subtly wrong once —
and a species silently missing from a haul reads exactly like a species
nobody ever looked for. Everything that follows starts from the same
table: length spectra, abundance and biomass per haul, CPUE, stratified
indices, species composition, age–length keys. Getting the first step
wrong once is getting it wrong everywhere.

### One haul, from submission to catch at length

A single sprat record shows the whole shape of it — five length rows,
exactly as the country submitted them:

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

Four things have to happen before that is a catch at length:

- **The units have to be resolved.** `LengthCode` `.` says the
  `LengthClass` values are millimetres, so 115 means 11.5 cm and each
  class is 1 mm wide.
- **The numbers have to be raised.** Only part of the catch was
  measured. The 11 sprat measured at 11.5 cm stand for 11 × 4.177 = 45.9
  fish in the catch.
- **The sub-sample is not the catch.** The 112 in `SubsampledNumber` is
  how many fish went through the calipers, not how many came aboard.
- **The total is written once but repeated everywhere.** `TotalNumber`
  467.82 is a single figure for the whole species in this haul, and it
  stands on all five rows. Add that column up and you get the catch five
  times over. This is the problem named [above](#what-is-wrong-with-hl),
  in one record: a figure that belongs to the species has nowhere of its
  own to live, so it is copied onto every length row.

`HL_length` carries the raised numbers at length, in resolved units:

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

and `HL_summary` carries one row for the species in the haul, with the
reported total beside the one rebuilt from the lengths:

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

467.82 against 467.824. The reported total and the raised length
frequencies agree here to four thousandths of a fish, which is simply
what happens when a raising factor that is not a whole number is applied
to whole fish. They do not always agree, and where they part, the gap is
a finding about the data.

### Which table for which job

The columns are listed in [The two tables,
formally](#the-two-tables-formally). What a column list cannot show is
which table to reach for, and the one difference between them that
catches people out:

|  | `HL_length` | `HL_summary` |
|----|----|----|
| Which species | only those actually measured | every species recorded, measured or not |
| Rows | 14,116,632 | 2,321,101 |

| What you want to know | Where to get it |
|----|----|
| length spectra, size-based indices, inputs to age–length keys, length–weight work | `HL_length` |
| numbers or weighed biomass per haul, CPUE, species composition, stratified indices | `HL_summary`, through [`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md), which puts the zeros back and takes a total repeated across record types once |
| where a species occurs — distribution, occupancy, range | `HL_summary`, because it lists every species recorded and not only the measured ones |
| species richness or diversity per haul | `HL_summary`. Counting species in `HL_length` instead loses at least one species in 35% of hauls |
| biomass of a length-measured species, **estimated** rather than weighed | `HL_length`, via [`dr_add_length_mid()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md) then [`dr_add_predicted_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md) |
| how much of a catch was sub-sampled, anything per `SpeciesCategory`, per-category weights, or rebuilding an exchange file | `dr_con("HL")` — the submitted records, unchanged apart from `.id` |
| age, individual weight, maturity, age–length keys | `dr_con("CA")` — [obus](https://einarhjorleifsson.github.io/obus/) derives no CA table |

**Biomass comes two ways, and they are different quantities.**
`HL_summary`’s `w_haul` is what the catch actually weighed, as reported.
For any species that was length-measured you can also *estimate* biomass
from the lengths, applying a length–weight relationship class by class —
which also gives you biomass *at length*, which no weighed figure does:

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

It is an estimate, and it rests on coefficients from outside the
submission, so it will not match the weighed figure exactly — here it
comes to about four fifths of it.
[`dr_compare_length_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_compare_length_weight.md)
sets the two against each other across a whole survey.

**Which species is the difference that catches people out.** A haul’s
record routinely includes species that were only counted in bulk, only
weighed, or only noted as present. Those have no `HL_length` row at all
— not a zero, no row. A species list taken from `HL_length` is therefore
a list of what was *measured*, not of what was *caught*. [Why two tables
and not one](#why-two-tables-and-not-one) measures how much that
matters.

Both tables are published as parquet files and read on demand: ask for
one survey, year or species and only those rows are fetched, so you can
look at a single haul without downloading the archive.

### A CPUE index in a handful of lines

The point of doing the bookkeeping once is that what comes after it is
short. Four decades of first-quarter catch rates in the North Sea, for
four species, with an interval on every year, is a filter on the hauls,
one join and a plot:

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

![](catch-tables_files/figure-html/unnamed-chunk-20-1.png)

What each step contributes:

- **The hauls decide what counts as a zero.** Every haul passed to
  [`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
  counts, including those that caught none of the four: it reads
  `HL_summary`, crosses the hauls with the species asked for, writes a
  zero where there is no record, and takes a total repeated across
  record types once. Only the result comes into memory, one row per haul
  and species.
- **[`stat_summary()`](https://ggplot2.tidyverse.org/reference/stat_summary.html)
  is the index.** For each year it takes the mean over hauls and a
  bootstrap interval around it (`mean_cl_boot`, which needs
  [Hmisc](https://hbiostat.org/R/Hmisc/)). A bootstrap, because catch
  per haul is mostly zeros and a few very large hauls, and the bootstrap
  asks the data how variable the mean is instead of assuming a shape. A
  haul whose rate is unknown is left out, with a warning, rather than
  counted as nothing.
- **Nothing in the chunk knows the format.** No raising factor, no
  `LengthCode`, no `DataType`: those were settled when the tables were
  built, the same way for every survey, so the same lines run on any
  survey by changing the filter.

`n_totalnumber_hour` is the submitted total per hour. The same rate from
the length frequencies is `n_haul` divided by the haul’s duration in
hours; for fish the two barely differ, for invertebrates they can differ
a lot, which is why both are carried. The package also has the
calculation as a verb,
`dr_summarise_cpue(hauls, species, Year) |> autoplot()`, which averages
in the database and gives a normal-approximation interval. Either way
this is a mean over hauls, not a stratified index; a stratified index
computed by `{DATRAS}` on these tables is in [existing analyses run on
them unchanged](#existing-analyses-run-on-them-unchanged).

### Why two tables and not one

The structural answer is [above](#what-is-wrong-with-hl): HL holds two
different things at once, so separating them gives two tables and not
one. But that argument would be academic if the split did not also fall
along a seam the data actually has. It does, in two places, and both
come from the data rather than from convenience.

**Part of a haul’s species roster is never length-measured.** A haul’s
record routinely includes species that were only counted in bulk, only
weighed, or only noted as present. 376,507 of `HL_summary`’s 2,321,101
rows — **16.2%** — have no length rows behind them at all. That is a
minority of records, but it is not a rare corner of the archive: those
records fall in 51,448 of 146,748 hauls, **35%** of them, so a length
table alone would quietly drop at least one species from a third of the
hauls it covers:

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

Those species cannot appear in a length table, and giving them a
placeholder length row would invent a measurement that was never made.
`HL_length` is therefore, by definition, only the species that were
measured, while `HL_summary` is the full list of what was caught.

**Numbers and weights survive being split by sex differently.**
`HL_length` carries `SpeciesSex` as reported, because `NumberAtLength`
is a genuine per-sex count. `SpeciesCategoryWeight` is not reliably
per-sex — DATRAS repeats one weight across a species’ sex rows — so a
table split by sex would state a weight that was never weighed. Keeping
the two quantities in tables of different shape is what lets each be
right. This is worked through in [what makes a row
unique](#what-makes-a-row-unique) below.

### Why these columns, and which of them could go

These two tables are a **proposal**, not a settled product, and the
column set is deliberately generous. Several columns can be worked out
from others, and that is a choice rather than an oversight — while the
shape of the tables is still open, adding a column later is disruptive
and removing one is not.

Three of the redundancies are worth naming, because a reader will spot
them:

- **`length_cm` is exactly `length_mm / 10`** — every row, no
  exceptions. It is carried because the two communities that would use
  these tables count in different units. The exchange format and CPUEL
  are millimetre; `{DATRAS}`,
  [DATRASextra](https://tokami.github.io/DATRASextra/) and the
  length–weight relationship *W = aL^b* are centimetre, as is
  `accuracy`. Carrying both means neither side converts.
- **The per-hour columns are unit conversions.** No row in either table
  carries an hourly value whose per-haul counterpart is missing —
  measured as zero for `n_hour`, `n_totalnumber_hour` and `w_hour` alike
  — and the reconstruction `n_haul / HaulDuration × 60` is exact to
  machine precision. They are carried because per hour is what CPUEL
  publishes and what most later work asks for. The alternative is to
  publish `HaulDuration` instead and let the user standardise to an
  hour, a half hour or a swept area — which is arguably the better
  table, and the one that stops presuming what the next analysis needs.
- **`latin` and `species` are one join away** from `Valid_Aphia` and
  `dr_con("species")`. They are carried so that someone can filter on a
  common name without first knowing an AphiaID.

`n_measured` is the one you could *not* work back to, because some rows
add up raw rows that were raised by different factors, so no single
divisor recovers it. It is also the one the analysis tools never read:
`{DATRAS}` uses `NumberAtLength` once, when it reads the file, to
produce `Count`, and never looks at it again. It is kept for two
reasons. It is the only number left on the rows where the raising factor
is missing, and how much of a length distribution was actually measured
rather than raised is a question worth being able to ask.

`.id` is the largest single column in the table, and it is not
redundant: five of the eight haul fields it concatenates — `Country`,
`Platform`, `Gear`, `StationName`, `HaulNumber` — appear nowhere else.

**Which of these survive is not a package author’s decision** — and not
any one group’s either. The survey working groups know what their data
can support; the Data Centre knows what it can build, serve and keep
correct; and the assessment and ecosystem groups are who the columns are
actually for. If ICES adopts tables of this shape, what they carry is a
decision for those three together, and the sensible direction of travel
is to trim. The cost that matters is not storage — the whole of
`HL_length` is under 200 MB and no column in it is expensive — but
**interface**: every column is one more thing a user has to understand
and a maintainer has to keep true. This section says what each one
duplicates and why it is there, so that conversation starts from the
design rather than from taste.

### What makes a row unique

ICES states the record’s identity in the field descriptions, four times
over — once each under `TotalNumber`, `SubsampledNumber`,
`NumberAtLength` and `SpeciesCategoryWeight` — and all four name the
same five components, the

> unique combination of cruise haul, species, sex, devstage and
> subsampling category identifier

(the phrasing varies slightly between the four cells; the components do
not). So an HL record is identified by **haul × species × sex ×
`DevelopmentStage` × `SpeciesCategory`**, and the length rows add
`LengthClass` and `LengthType`. The two
[obus](https://einarhjorleifsson.github.io/obus/) tables follow that,
with the sub-sampling category summed away — which is safe because a
category is a sampling stratum and not a biological one: the North Sea
IBTS manual ([ICES 2020](#ref-ices2020sisp10)) has one created when a
catch holds two or more distinct length groups so that each can be
sub-sampled at its own rate, so the categories partition a single catch
and adding them back returns it.

| Table | One row per |
|----|----|
| `HL_length` | `.id` × `Valid_Aphia` × `length_mm` × `length_cm` × `accuracy` × `LengthType` × `SpeciesSex` × `DevelopmentStage` × `SpeciesValidity` |
| `HL_summary` | `.id` × `Valid_Aphia` × `SpeciesValidity` |

Each is exactly unique there — no repeated combinations at all, over
14,116,632 rows — and at anything coarser it is not, so **add `n_haul`
up rather than assuming one row**:

``` r

dr_con("HL_length") |>
  count(.id, Valid_Aphia, length_mm, length_cm, accuracy,
        LengthType, SpeciesSex, DevelopmentStage, SpeciesValidity) |>
  filter(n > 1) |>
  count() |>
  collect()
#> # A tibble: 1 × 1
#>       n
#>   <dbl>
#> 1     0
```

`LengthType` and `DevelopmentStage` are part of what makes a row unique,
not labels carried along, because ICES’s record identity puts them
there: one haul can measure the same species at the same length under
two measurement conventions, or as both egg-bearing and unstaged, and
each is its own count. Over the 14,106,964 combinations at the coarser
`.id` × `Valid_Aphia` × `length_mm` × `SpeciesSex` level, 5,698 split on
`DevelopmentStage`, 4,093 on `LengthType`, 15 on `SpeciesValidity` and
15 on `accuracy`. Rare — but each split is a separate count, and
collapsing one is silent. `DevelopmentStage` is the easiest to overlook,
being `NA` for 99.8% of rows, and dropping it would add a berried record
to an unstaged one.

**If you want the numbers added up more coarsely, ask for that — do not
do it by hand.** Everyone else’s table is one of these with something
added away, so wanting that is entirely normal.
[`dr_hl_collapse()`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_collapse.md)
does it, whether the table is still on disk or already pulled into
memory:

``` r

dr_con("HL_length") |>
  dr_hl_collapse(c("SpeciesSex", "DevelopmentStage", "SpeciesValidity"))
```

It exists for what a
[`group_by()`](https://dplyr.tidyverse.org/reference/group_by.html)
silently loses rather than for the grouping itself: the all-`NA` case,
where `sum(x, na.rm = TRUE)` over a group with nothing in it is `0` in R
and `NULL` in SQL, so an unknown raising comes back as a confident zero;
and the `DataType == "C"` rule, which keeps a rate from being reported
as a count. It also refuses what cannot be summed — `accuracy` and
`LengthType` where a group actually mixes them, since two records at one
`length_mm` measured to 1 cm and to 5 cm are different bins.
`{DATRAS}`’s
[`addSpectrum()`](https://rdrr.io/pkg/DATRAS/man/DATRAS-internal.html)
collapses a mixed `LengthCode` to the coarsest with only a warning; this
errors and names the group. It does not reproduce `HL_summary`: that
table’s totals come from the submitted `TotalNumber`, which is a
different quantity.

That choice has one measurable cost: a length series submitted twice
under two `LengthType` codes is kept as two counts.

### Why `HL_summary` is not split by sex

`HL_length` carries `SpeciesSex`; `HL_summary` does not. That difference
is deliberate, and it comes from what the submissions contain rather
than from any limitation of the package.

`NumberAtLength` is a genuine per-sex, per-length count, and — checked
over the whole archive — never repeats one placeholder value across a
species’ sex rows. `TotalNumber` does. Where a haul’s record splits a
species by sex, 63% of the time the total genuinely varies from sex to
sex, and 35% of the time one species-level figure has simply been
written onto every sex row. Per-sex arithmetic can tell those two apart,
and [obus](https://einarhjorleifsson.github.io/obus/) does exactly that.

`SpeciesCategoryWeight` has no comparable check, and its
repeats-versus-varies pattern tracks `TotalNumber`’s only about half the
time. Splitting `HL_summary` by sex would therefore misstate `w_haul`
for an unknown share of species with no way to flag which. Sex-specific
*numbers* stay available by adding up `HL_length`; sex-specific *weight*
is not recoverable in general. That is a property of the source data,
not a gap in [obus](https://einarhjorleifsson.github.io/obus/).

Sex codes are kept as reported — `"F"`, `"M"`, `"U"`, `"B"` or `NA`.
`"B"` (berried, egg-bearing) is not folded into `"F"`, and `"U"`
(examined, undetermined) stays distinct from `NA` (never examined). The
female proportion `HL_summary` publishes as `p_females` is one step away
from `HL_length`:

``` r

dr_con("HL_length") |>
  group_by(.id, Valid_Aphia) |>
  summarise(
    p_females = sum(n_haul[SpeciesSex %in% c("F", "B")]) /
                sum(n_haul[SpeciesSex %in% c("F", "M", "B")]),
    .groups = "drop"
  )
```

### Do the derived tables still say what the submissions said?

Yes, and this is checked rather than argued. `HL_length` has been
compared cell by cell against the `{DATRAS}` package’s own `Count`
([Kristensen and Berg 2023](#ref-kristensen2023datraspkg)), over every
species and survey in the archive. **No cell differed by as much as half
a fish**, the largest difference anywhere being floating-point dust, and
no row appeared in `HL_length` that was not in the submitted record. The
field-by-field harness,
[`data-raw/CHECK_datras_interop.R`](https://github.com/einarhjorleifsson/obus/blob/main/data-raw/CHECK_datras_interop.R),
repeats the comparison on
[DATRASextra](https://tokami.github.io/DATRASextra/)’s NS-IBTS dab
fixture; it needs the `{DATRAS}` package, so it is not re-run when this
page is built (last run 2026-10-06: 25 checks, no differences).

The differences run one way only. A few rows are in the submitted record
and not in `HL_length`, and they are all the same case: the raising
factor is missing, so there is no honest number to publish and
[obus](https://einarhjorleifsson.github.io/obus/) returns `NA` rather
than assuming the catch was fully measured.

``` r

dr_con("HL_length") |>
  summarise(rows = n(), no_raised_number = sum(as.integer(is.na(n_haul)))) |>
  collect()
#> # A tibble: 1 × 2
#>       rows no_raised_number
#>      <dbl>            <dbl>
#> 1 14116632            24303
```

`{DATRAS}` assumes 1 in exactly these rows and so reports a number;
[obus](https://einarhjorleifsson.github.io/obus/) does not, because ICES
makes the field mandatory. That is a choice, not an error.

The tables are faithful, but they are **not lossless**. Nearly every row
in `HL_length` comes from exactly one submitted HL row. About one row in
320 combines several, and where that happens the raising factor and the
sub-sampling category are added away and cannot be recovered from the
published table. Also gone at this level: `SubsampledNumber`,
`SubsampleWeight`, per-category `SpeciesCategoryWeight` (`w_haul` is
added up to the species) and any weight split by sex.

### The haul identifier, `.id`

`.id` is an [obus](https://einarhjorleifsson.github.io/obus/) construct;
ICES has no such field. It is the eight fields ICES’s own exchange
tables use to key a haul, concatenated with `:` —

`Survey : Year : Quarter : Country : Platform : Gear : StationName : HaulNumber`

— for example `"BITS:1991:1:DE:06S1:H20:33:28"`. It always has eight
fields: a missing one (most often `StationName`) is written as the
literal string `"NA"`, so `.id` splits back into its eight columns, two
hauls cannot collide by having different fields missing, and the result
is byte-identical to the `{DATRAS}` package’s own `haul.id`. The token
is `"NA"` and not `-9`, because the archive stores the field as missing
and writing `-9` back would invent a value it does not contain. No
`StationName` in the archive is itself `"NA"`, so the token is
unambiguous. When every field is `NA` the result is `NA`.

[`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
accepts only the current names. A legacy-named table must be renamed
first
([`opus::op_rename()`](https://rdrr.io/pkg/opus/man/op_rename.html));
`Ship`, `StNo` and `HaulNo` are not handled.

## Part III. Where the data is ambiguous

Part II is arithmetic the format specifies. What remains is a small set
of constructs a single record cannot settle on its own: places where two
submissions write the same shape and mean different things, or write a
value the format does not allow. They touch 2.6% of `HL_summary`’s
records, and each has a rule in the code that builds the two tables.
They are written up separately, one entry each, with a real record, its
reach, what the tables do with it, and the question that would settle
it, in the *DATRAS data issues* register, an appendix of the
datrasdoodle2 book, because the people who can act on them are the
institutes that submit and the ICES Data Centre rather than the analysts
who use the tables.

What belongs here are the conventions that are not ambiguous at all, but
that a consumer reading HL flat will get wrong.

### Conventions the code resolves once

These are not ambiguous. They are settled in the format, and are listed
only because a consumer reading HL flat will get them wrong.

| Convention | What a flat read does | What [obus](https://einarhjorleifsson.github.io/obus/) does |
|----|----|----|
| `LengthClass` holds millimetres and centimetres in one column, per `LengthCode` | a tenfold error on a length | resolved on reading into `length_mm`, `length_cm` and `accuracy` |
| `LengthClass` is a bin **lower bound**, not a midpoint | biases any weight predicted from it, since is convex | carried as the bound it is; [`dr_add_length_mid()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md) where a midpoint is wanted |
| `-9` marks an absent value | a sentinel enters the arithmetic | nulled once, upstream, per field; never written back |
| One species can appear under several `SpeciesValidity` record types, usually with the same total and weight repeated on each | the same fish counted twice | `SpeciesValidity` is part of what makes an `HL_summary` row unique; [`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md) takes a repeated total once and sums `n_haul` |
| `DataType` `C` reports `NumberAtLength` as an hourly rate | a rate summed as a count | `n_measured` is `NA` under `C`, never `0` |
| Invalid hauls are present unless excluded | silent inclusion | `haulval` has no default — the survey’s call, not the package’s |

## Appendices

Reference and evidence material, moved out of the reading path. Nothing
here is required to follow the argument; all of it is cited from the
text where it matters.

### Building CPUEL from `HL_length`

The clearest way to see that these are the same table is to build one
from the other. CPUEL’s payload is numbers per hour by haul, species and
length class — `.id`, `AphiaID`, `LngtClas` and `CPUE_number_per_hour`,
under ICES’s names — with `IndividualSex` empty on almost every survey.
`HL_length` is finer than that in three ways it keeps on purpose (sex,
development stage and length measurement type), so CPUEL is one
aggregation away:

``` r

cpuel_like <- dr_con("HL_length") |>
  filter(Survey == "NS-IBTS", Year == 2023, Quarter == 1) |>
  group_by(.id, Valid_Aphia, length_mm) |>
  summarise(n_hour = sum(n_hour, na.rm = TRUE), .groups = "drop")
```

Set that against ICES’s own file for the same hauls:

``` r

cpuel_q <- cpuel |>
  filter(Survey == "NS-IBTS", Year == 2023, Quarter == 1, CPUE_number_per_hour > 0) |>
  select(.id, Valid_Aphia = AphiaID, length_mm = LngtClas, cpuel = CPUE_number_per_hour)
cpuel_cells <- cpuel_q |> count() |> pull(n)

cmp <- cpuel_like |>
  inner_join(cpuel_q, by = c(".id", "Valid_Aphia", "length_mm")) |>
  summarise(hauls = n_distinct(.id),
            cells = n(),
            agree = sum(ifelse(abs(n_hour - cpuel) < 0.001, 1, 0))) |>
  collect()
cmp
#> # A tibble: 1 × 3
#>   hauls cells agree
#>   <dbl> <dbl> <dbl>
#> 1   317 40027 38607
```

Over the 317 hauls both sides cover, the rebuild matches **96.6% of
CPUEL’s non-zero cells** and agrees with **96.5%** of those to a
thousandth of a fish per hour. A worked haul, three cod:

``` r

cpuel_like |>
  inner_join(cpuel_q, by = c(".id", "Valid_Aphia", "length_mm")) |>
  filter(.id == "NS-IBTS:2023:1:DE:06NI:GOV:104:22", Valid_Aphia == 126436) |>
  arrange(length_mm) |>
  collect()
#> # A tibble: 3 × 5
#>   .id                               Valid_Aphia length_mm n_hour cpuel
#>   <chr>                                   <int>     <int>  <dbl> <dbl>
#> 1 NS-IBTS:2023:1:DE:06NI:GOV:104:22      126436       410      2     2
#> 2 NS-IBTS:2023:1:DE:06NI:GOV:104:22      126436       470      2     2
#> 3 NS-IBTS:2023:1:DE:06NI:GOV:104:22      126436       580      2     2
```

The causes of the residual are named, though not quantified: nothing in
it has been traced to the arithmetic. The two are separate products with
their own calculation dates, so a haul recalculated for one and not the
other differs, and this comparison cannot tell that apart from a genuine
disagreement. On BITS, CPUEL also converts cod to the standard trawl,
which a generalised product would have to decide about explicitly rather
than inherit.

**The zero rows are the part that is not one aggregation away**, and
deliberately so. 47% of CPUEL is explicit zeros — 6,422,591 of
13,545,816 rows — and they encode a judgement about which species were
in scope for a haul. Add them yourself and the judgement stays yours:

``` r

hauls   <- cpuel_like |> distinct(.id) |> collect()
species <- cpuel_like |> distinct(Valid_Aphia) |> collect()    # your universe, not ours

filled <- tidyr::crossing(hauls, species) |>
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

On this one survey-quarter that turns 318 hauls and 141 species into
81,557 rows, 38,513 of them explicit zeros — a proportion like CPUEL’s,
arrived at from a universe you chose rather than one you inherited.

That is the whole distance between `HL_length` and a CPUEL product
covering 29 surveys rather than 8: one
[`group_by()`](https://dplyr.tidyverse.org/reference/group_by.html),
plus a species universe that only a survey group can properly set.

### Existing analyses run on them unchanged

A product also has to leave standing what is already built on the
exchange tables. So: starting from these two tables instead of the raw
HL record, can the usual chain still be run — numbers at length raised
to the haul, summed to total numbers and weight per haul, divided by
swept area and carried through to a stratified abundance index?

[`data-raw/CHECK_datras_adapter.R`](https://github.com/einarhjorleifsson/obus/blob/main/data-raw/CHECK_datras_adapter.R)
answers that against real numbers. It assembles an object whose HL comes
**only** from `HL_length` and `HL_summary`, never from raw HL, runs
[`{DATRAS}`](https://github.com/DTUAqua/DATRAS) and
[DATRASextra](https://tokami.github.io/DATRASextra/) on it unmodified,
and compares with the same steps run on their own bundled fixture —
NS-IBTS 2020–2023, quarters 1 and 3, dab (*Limanda limanda*), 2,651
valid hauls. The adapter is about 60 lines: rename to the legacy field
names, add the five HH quantities the packages derive for themselves,
and reshape the two catch tables into the single HL frame they expect.
**No arithmetic on any number** — the raised number at length is
`n_haul` exactly as published.

| Step | Quantity | Difference |
|----|----|----|
| numbers at length, by length class | `N`, 41 classes | same classes, **max gap 0** over 108,691 cells |
| total numbers per haul | `HaulN` | **max gap 0** over 2,651 hauls |
| total weight per haul, from the length–weight lookup | `HaulWgt` | **max gap 0** |
| swept area | `SweptArea` | **max gap 0** |
| stratified abundance index, per hour, by statistical rectangle | index and CV | **identical** |

Thirteen checks, no differences (last run 2026-10-06). The stratified
index is the figure a survey working group would report, and it comes
out the same to every digit:

      Year    index         cv
      2020 771.7314 0.07114170
      2021 712.8609 0.09926699
      2022 823.4249 0.06559173
      2023 739.3506 0.05788805

Two caveats. Species recorded in a haul but never measured enter through
`HL_summary`, carrying no length — which is how the exchange format
carries them, and what a species-richness count needs; a length table
alone would lose them. And **CA is out of scope**:
[obus](https://einarhjorleifsson.github.io/obus/) derives no age table,
so nothing age-, maturity- or individual-weight-based is exercised.

Underneath sits the field-by-field comparison,
[`data-raw/CHECK_datras_interop.R`](https://github.com/einarhjorleifsson/obus/blob/main/data-raw/CHECK_datras_interop.R)
— 25 checks, no differences (last run 2026-10-06), including the raised
number at length (max gap 2.3 × 10⁻¹³ over 24,960 cells) and the
measured number at length, `NumberAtLength`, against `n_measured` (max
gap 0 over 16,196 cells).

### Field names: two layers, both ICES’s

Field names in this codebase come from two places — **both of them
ICES’s** — and there is deliberately no third.

| Layer | What it is | Example |
|----|----|----|
| **1. ICES legacy exchange names** | The names the exchange file still carries, and the ones the older ICES documents quoted here use. | `HLNoAtLngt`, `SubFactor`, `CatIdentifier` |
| **2. ICES current names** | ICES’s replacement names, published in the current field descriptions. What the raw parquet archive carries, and what every [obus](https://einarhjorleifsson.github.io/obus/) table carries too. | `NumberAtLength`, `SubsamplingFactor`, `SpeciesCategory` |

**The translation between the two layers is ICES’s own, not this
package’s.** ICES is renaming DATRAS’s fields table by table, and
publishes the old-to-new pairs itself in two places: the
`getDatrasFieldList` operation on the DATRAS web service, which returns
each current `FieldName` alongside the `FieldNameOld` it was renamed
from, and the *DATRAS New Headers Lookup* spreadsheet of December 2024
([ICES Data Centre – DATRAS 2024](#ref-ices2024newheaders)), which
carries the same pairs in one sheet per record type. Layer 2 is
therefore not a scheme [opus](https://github.com/einarhjorleifsson/opus)
invented and [obus](https://einarhjorleifsson.github.io/obus/) adopted —
it is ICES’s own target naming, taken up ahead of the migration’s
completion. The migration’s progress is visible in the service: HL has
flipped, and `getHLdataNewHeaders` returns all 29 of its fields under
the current names, while HH, CA and LT are still served under legacy
names only.

The documentation has already moved ahead of the service: the current
field descriptions name every field in layer 2, so a reader working from
ICES’s workbook and a reader working from the
[obus](https://einarhjorleifsson.github.io/obus/) tables see the same
column names. Legacy names survive in four places:

- the exchange files themselves;
- the web-service operations that have not yet flipped;
- the older ICES documents quoted later in this article;
- and, in a handful of cells, the current descriptions’ own prose —
  where formulas still read `TotalNo=SUM(HLNoAtLngt)` and *“If DataType
  is C, CatIdentifier is always 1”* beneath fields now called
  `TotalNumber` and `SpeciesCategory`.

Quotations below keep whatever names the quoted document uses.

**[obus](https://einarhjorleifsson.github.io/obus/) invents no field
names.** `dr_con_raw("HL")` and `dr_con("HL_length")` both carry
`Valid_Aphia` and `SpeciesSex`, so a join between the raw archive and a
derived table needs no name mapping, and the crosswalk below describes
every column in every table.

A shorter `sex` column is a tempting simplification, and it is the wrong
one. ICES’s legacy `Sex` maps to `SpeciesSex` in HL but to
`IndividualSex` in CA — two genuinely different measurements, one a
property of a length-frequency record and the other of an individual
fish. A single `sex` column flattens them.

#### The legacy-to-current crosswalk

The mapping is neither hand-authored here nor taken from ICES’s
published lists on trust.
[opus](https://github.com/einarhjorleifsson/opus) checks every pair ICES
publishes against the field names the corresponding operation actually
returns, keeps what survives
([`opus::op_datras_field_list()`](https://rdrr.io/pkg/opus/man/op_datras_field_list.html)),
reduces that to a collision-checked 1:1 map
([`opus::op_datras_rename_crosswalk()`](https://rdrr.io/pkg/opus/man/op_datras_rename_crosswalk.html)),
and embeds the result in the raw parquet footer.
[obus](https://einarhjorleifsson.github.io/obus/) reads it back from the
same file as the data, so it cannot describe a different vintage than
the data it accompanies:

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

29 rows — two more than either ICES list. Neither `getDatrasFieldList`
nor the December 2024 lookup documents HL’s `DateofCalculation` or
`Valid_Aphia` under any name, though both are real fields that
`getHLdata` and `getHLdataNewHeaders` alike return; they appear here
unrenamed, which is what those two operations show them to be.

Check names against this output rather than from memory. Most pairs are
guessable; at least one is not — **`LenMeasType` maps to `LengthType`**,
which is easy to mistake for a length *unit* field when it is a
measurement *convention* field. `Sex` → `SpeciesSex` is the pair worth
memorising, because ICES’s one legacy `Sex` splits across two current
names — `SpeciesSex` in HL and `IndividualSex` in CA — so it is the
clearest case of why the crosswalk is per table rather than global.

### An engineering note: R and SQL disagree about `NA`

Not a DATRAS matter, but the single largest source of silent defects in
this code. [obus](https://einarhjorleifsson.github.io/obus/) runs the
same functions eagerly (data frames, in the tests) and lazily (DuckDB,
in the build), and the two backends differ in four ways. Anyone
extending these functions needs all four.

**1. Joining.** SQL treats `NULL = NULL` as unknown, so a lazy join
drops every row with an `NA` key — and `SpeciesSex` is `NA` in 55% of
HL, with `SpeciesCategory`, `SpeciesValidity` and `TotalNumber` able to
be `NA` too. Every join in
[`dr_hl_summary()`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_summary.md)
whose key can hold `NA` carries `na_matches = "na"`, which dbplyr
renders as `IS NOT DISTINCT FROM` and DuckDB supports natively. Without
it, every `NA`-sex row fails to find its own length-derived expectation,
never reconciles, falls to the fallback, and undercounts. Confirmed on a
real case (`BITS:1999:1:DK:26HI:TVS:017492:22`, aphia 127143): true
total 4, and 3 without the flag.

**2. Aggregating over an all-`NA` group.** `sum(x, na.rm = TRUE)` is `0`
in R and `NULL` in SQL. Every aggregation here carries an explicit
non-`NA` counter (`.n_ok`, `.h_ok`, `.w_ok`, `.wh_ok`) and forces `NA`
when the counter is zero, so both backends agree. Without it the eager
path silently converts a deliberate `NA` — a missing
`SubsamplingFactor`, a non-positive `HaulDuration`, a species that was
never weighed — straight back into the confident `0` it was meant to
prevent.

**3. Self-reference inside
[`summarise()`](https://dplyr.tidyverse.org/reference/summarise.html).**
dplyr evaluates expressions in order, so `n_ok = sum(!is.na(n_haul))`
written *after* `n_haul = sum(n_haul)` sees the new scalar; SQL resolves
every aggregate against the source column.
[`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_HL_length.md)
renames to `.n_raw`/`.h_raw` before aggregating, so the two agree by
construction rather than by luck.

**4. String concatenation with `NA`.** On a plain data frame R’s
`paste(sep =)` renders an `NA` field as the literal two-character string
`"NA"`; on a `tbl_lazy`, dbplyr translates the same call to DuckDB’s
`CONCAT_WS()`, which drops `NA` fields instead. `.id` is the join key
between HH, HL and CA, so it must come out identical whichever backend
built it.
[`.dr_concat_ws()`](https://einarhjorleifsson.github.io/obus/reference/dot-dr_concat_ws.md)
substitutes the token `"NA"` for a missing field before concatenating,
using [`is.na()`](https://rdrr.io/r/base/NA.html),
[`case_when()`](https://dplyr.tidyverse.org/reference/case-and-replace-when.html)
and [`paste0()`](https://rdrr.io/r/base/paste.html), which translate the
same way on both, so every `.id` keeps its eight fields on either
backend. When every field is `NA` it returns `NA` rather than a string
of separators.

Each of these produced a real, silent, wrong number at some point.
Keeping both an eager test suite and a lazy build is what catches them;
neither does alone.

### How this article was made

**What counts as evidence.** Every claim is either a quotation from an
ICES document or a measurement of the archive, and the measurements are
given as code that reads the published tables directly, so they need
nothing but the package.

**A note on the numbers, because DATRAS grows.** Every number in the
text is **measured when this article is rendered**, not typed in, so it
cannot drift from the code printed beside it or from the archive. The
one exception is the pair of `{DATRAS}` harnesses, which need packages
this page does not load; their results carry the date of their last run.
Claims that should survive the archive growing are written in that form
— *only*, *exactly one*, *never* — so that if one ever stops being true,
that is a finding rather than a stale number.

**Use of AI.** The text and code of this article were written with an AI
assistant (Claude, by Anthropic) under the direction of the author, who
is responsible for its content. Every number in it is computed by the
code shown, from the published archive.

**On the package.**
[`{obus}`](https://github.com/einarhjorleifsson/obus) is a reference
implementation of the proposal and a demonstration that it holds for the
whole archive rather than part of it. Every rule it applies is quoted
from an ICES document; every figure is reproducible from the published
archive with the code shown. The nearest thing to a proof of the
proposal is that [CPUEL itself can be rebuilt from
`HL_length`](#building-cpuel-from-hl_length), worked through above.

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
