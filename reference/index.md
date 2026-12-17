# Package index

## Get the data

- [`dr_con()`](https://einarhjorleifsson.github.io/obus/reference/dr_con.md)
  : Connect to a derived DATRAS parquet table
- [`dr_con_raw()`](https://einarhjorleifsson.github.io/obus/reference/dr_con_raw.md)
  : Connect to a raw DATRAS exchange table
- [`dr_get()`](https://einarhjorleifsson.github.io/obus/reference/dr_get.md)
  : Collect a published table into memory

## Add columns

- [`dr_add_id()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_id.md)
  : Generate a unique haul id

- [`dr_add_length_cm()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_cm.md)
  :

  Add `length_cm` and `accuracy`

- [`dr_add_length_mid()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_mid.md)
  :

  Add `length_cm_mid`, the midpoint of the length bin

- [`dr_add_catch()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_catch.md)
  : Add the catch of chosen species to hauls, zeros included

- [`dr_add_cell()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_cell.md)
  : Add the map cell a haul falls in

## Build the catch tables

- [`dr_hl_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_length.md)
  : Length-frequency catch table from HH and HL
- [`dr_hl_summary()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_summary.md)
  : Haul x species catch summary from HH and HL
- [`dr_hl_collapse()`](https://einarhjorleifsson.github.io/obus/reference/dr_hl_collapse.md)
  : Collapse dimensions out of the length-frequency catch table

## Summarise and draw

- [`dr_summarise_hauls()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_hauls.md)
  : Count the hauls
- [`dr_summarise_occurrence()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_occurrence.md)
  : Probability of capture: the share of hauls that caught a species
- [`dr_summarise_cpue()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_cpue.md)
  : Catch per hour: the mean number of fish per haul, zeros included
- [`dr_summarise_length()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_length.md)
  : Numbers at length: the mean number per haul in each length class
- [`autoplot(`*`<dr_summary>`*`)`](https://einarhjorleifsson.github.io/obus/reference/autoplot.dr_summary.md)
  : Draw a summary

## Weight from length

- [`dr_add_length_tl()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_length_tl.md)
  : Convert a non-Total-Length landmark to Total Length
- [`dr_add_predicted_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_add_predicted_weight.md)
  : Predict individual and catch weight from length
- [`dr_compare_length_weight()`](https://einarhjorleifsson.github.io/obus/reference/dr_compare_length_weight.md)
  : Compare modelled catch weight against the measured catch weight

## Check the data

- [`dr_check_coverage()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_coverage.md)
  : Check coverage: a whole submission with no catch records
- [`dr_check_dependencies()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_dependencies.md)
  : Check dependencies between the fields of a record
- [`dr_check_keys()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_keys.md)
  : Check keys: a length class written twice
- [`dr_check_links()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_links.md)
  : Check links: every length and age record names a haul
- [`dr_check_positions()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_positions.md)
  : Check haul positions: missing, or copied from the shoot position
- [`dr_check_ranges()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_ranges.md)
  : Check values against the range declared for their field
- [`dr_check_taxa()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_taxa.md)
  : Check identifications: taxa left unresolved, and taxa a trawl does
  not catch
- [`dr_check_units()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_units.md)
  : Check units: lengths and catch weights reported on another scale
- [`dr_check_weights()`](https://einarhjorleifsson.github.io/obus/reference/dr_check_weights.md)
  : Check catch weights against the weight their lengths predict
- [`dr_summarise_checks()`](https://einarhjorleifsson.github.io/obus/reference/dr_summarise_checks.md)
  : Summarise checks: how many tested, how many failed, and the share

## Interoperate with DATRAS

- [`dr_get_datras()`](https://einarhjorleifsson.github.io/obus/reference/dr_get_datras.md)
  : Build a DATRASraw object from obus's published tables

## Deprecated

- [`dr_HL_length()`](https://einarhjorleifsson.github.io/obus/reference/obus-deprecated.md)
  [`dr_HL_summary()`](https://einarhjorleifsson.github.io/obus/reference/obus-deprecated.md)
  [`dr_HL_collapse()`](https://einarhjorleifsson.github.io/obus/reference/obus-deprecated.md)
  [`dr_add_length_mm()`](https://einarhjorleifsson.github.io/obus/reference/obus-deprecated.md)
  [`dr_add_n_and_cpue()`](https://einarhjorleifsson.github.io/obus/reference/obus-deprecated.md)
  [`dr_join_species()`](https://einarhjorleifsson.github.io/obus/reference/obus-deprecated.md)
  **\[deprecated\]** : Deprecated functions
