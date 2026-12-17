# Record checks ---------------------------------------------------------------------
#
# The checks whose unit is a record, or a set of records within one haul, and
# which therefore take their own record table (HH, HL or CA) as `data` rather
# than the hauls. Each record table carries Survey, Year, Quarter and Country
# itself, so these checks need nothing from dr_con() beyond what they say.
#
#   dr_check_ranges()        record x field: a value against its declared range
#   dr_check_links()         record: every length and age record names a haul
#   dr_check_keys()          length class: written once, under one LengthType
#   dr_check_dependencies()  haul, category or record: one field against another
#
# The conventions are those of dr_check.R: one row per tested unit, every code
# documented in inst/check_code.csv, dplyr verbs only, lazy in and lazy out.

# Which record table `data` is, read from its columns: HL is the only table
# with SpeciesCategory, CA the only one with Age, and HH the only one with a
# haul duration and no species.
.dr_record_type <- function(data, allowed, fn, call = rlang::caller_env()) {
  cols <- colnames(data)
  type <- if ("SpeciesCategory" %in% cols) {
    "HL"
  } else if ("Age" %in% cols) {
    "CA"
  } else if ("HaulDuration" %in% cols && !"Valid_Aphia" %in% cols) {
    "HH"
  } else {
    NA_character_
  }
  if (is.na(type) || !type %in% allowed) {
    cli::cli_abort(c(
      "{.fn {fn}} checks {.or {allowed}} records.",
      "x" = if (is.na(type)) "{.arg data} is none of them: HH has {.field HaulDuration}, HL {.field SpeciesCategory}, CA {.field Age}."
            else "{.arg data} is {type}."
    ), call = call)
  }
  type
}

# The key a record check reports, beside the haul and its grouping columns.
.dr_record_key <- function(type) {
  if (type == "HH") ".id" else c(".id", "Valid_Aphia")
}

# Values that stand in for "not recorded": all nines, of two digits or more,
# with up to two decimals. Exact in binary as written: 999 / 10 is the double
# nearest 99.9, as the literal is.
.dr_nines <- sort(unique(c(10^(2:7) - 1, (10^(2:6) - 1) / 10, (10^(2:5) - 1) / 100)))

#' Check values against the range declared for their field
#'
#' Every numeric field of a record table that has a declared range, tested
#' value by value: whether the value lies inside the range, and whether it is a
#' placeholder, a number standing in for "not recorded". The ranges are opus's
#' ([opus::op_dict()]); obus declares none of its own.
#'
#' @details
#' Two codes, each one row per record and field:
#'
#' * `RNG_OUT`: `pass` is `FALSE` where the value lies outside the declared
#'   range.
#' * `RNG_PLACEHOLDER`: `pass` is `FALSE` where the value is 0 or -1 below the
#'   lower bound (a door spread or codend mesh of 0, an age of -1), or all
#'   nines (99, 999, 99.9, ...) at or above the upper bound (a direction of
#'   999, an age of 99 where 99 is the ceiling). The format writes "not
#'   recorded" as -9, which opus reads as missing; a placeholder arrives as an
#'   ordinary number and is averaged in as one. A placeholder past a bound fails
#'   both codes; one at the upper bound fails only this one.
#'
#' For both, `observed` is the value and `threshold` is `NA`, because the
#' bounds differ by field: group a summary by `field`. `pass` is `NA` where
#' the field is empty. A run on one survey is the same as the run on the
#' whole archive filtered to it.
#'
#' opus takes a range from ICES's field descriptions where they give one and
#' otherwise from the archive, leaving out isolated values it judged to be
#' entry errors, so a value outside a range is one of those or is new. The
#' codes are described in entry B8 of the data-issues register, an appendix of
#' the book that accompanies obus; A10 (`HaulDuration`) and B9 (`Age`) are
#' instances.
#'
#' @param data Records of one table, lazy or in memory: usually `dr_con("HH")`,
#'   `dr_con("HL")` or `dr_con("CA")`, optionally filtered. Which table it is
#'   is read from its columns. Needs `.id`, `Survey`, `Year`, `Quarter`,
#'   `Country`, `Valid_Aphia` for HL and CA, and the fields tested.
#' @param fields The fields to test, as a character vector. `NULL`, the
#'   default, tests every numeric field with a declared range that `data` has.
#'
#' @return A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia` (HL
#'   and CA), `field`, `Survey`, `Year`, `Quarter`, `Country`, `observed`,
#'   `threshold` and `pass`.
#' @seealso [dr_summarise_checks()].
#' @export
#'
#' @examples
#' \dontrun{
#' ranges <- dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS") |>
#'   dr_check_ranges()
#' dr_summarise_checks(ranges, field)
#' # the placeholders, field by field
#' ranges |>
#'   dplyr::filter(check == "RNG_PLACEHOLDER", !pass) |>
#'   dplyr::count(field, observed) |>
#'   dplyr::collect()
#' }
dr_check_ranges <- function(data, fields = NULL) {
  type <- .dr_record_type(data, c("HH", "HL", "CA"), "dr_check_ranges")
  key <- .dr_record_key(type)
  ranges <- .dr_declared_ranges(type)
  if (is.null(fields)) {
    ranges <- ranges[ranges$field %in% colnames(data), , drop = FALSE]
  } else {
    if (!is.character(fields) || anyNA(fields)) {
      cli::cli_abort("{.arg fields} must be a character vector of field names.")
    }
    unranged <- setdiff(fields, ranges$field)
    if (length(unranged)) {
      cli::cli_abort("opus declares no range for {type} field{?s} {.field {unranged}}.")
    }
    ranges <- ranges[match(fields, ranges$field), , drop = FALSE]
  }
  .dr_require_cols(data, c(key, "Survey", "Year", "Quarter", "Country", ranges$field),
                   "dr_check_ranges")
  if (!nrow(ranges)) {
    cli::cli_abort("{.arg data} has none of the fields with a declared range.")
  }
  .dr_check_return(.dr_check_ranges(data, key, ranges), data)
}

# The numeric fields of one table with both bounds declared, from opus.
.dr_declared_ranges <- function(type) {
  d <- opus::op_dict(type)
  d <- d[!is.na(d$range_min) & !is.na(d$range_max) &
           d$r_type %in% c("integer", "numeric"), , drop = FALSE]
  data.frame(field = d$name, lo = as.numeric(d$range_min),
             hi = as.numeric(d$range_max), stringsAsFactors = FALSE)
}

# The check, with its ranges injectable so that it is testable on any bounds.
.dr_check_ranges <- function(data, key, ranges) {
  .dr_check_known(c("RNG_OUT", "RNG_PLACEHOLDER"))
  cols <- c(key, "Survey", "Year", "Quarter", "Country")
  nines <- .dr_nines

  one_field <- function(f, lo, hi) {
    # a field can be a grouping column too (Year, Quarter), so it is read, not renamed
    v <- data |>
      dplyr::select(dplyr::all_of(unique(c(cols, f)))) |>
      dplyr::mutate(field = !!f, observed = as.numeric(!!rlang::sym(f)),
                    threshold = NA_real_)
    out <- v |>
      dplyr::mutate(check = "RNG_OUT", pass = observed >= !!lo & observed <= !!hi)
    # %in% is FALSE for NA in R and NULL in SQL, so an empty field is guarded
    placeholder <- v |>
      dplyr::mutate(check = "RNG_PLACEHOLDER",
                    pass = dplyr::if_else(
                      is.na(observed), NA,
                      !((observed %in% c(0, -1) & observed < !!lo) |
                          (observed %in% !!nines & observed >= !!hi))))
    dplyr::union_all(.dr_check_select(out, c(key, "field")),
                     .dr_check_select(placeholder, c(key, "field")))
  }

  parts <- Map(one_field, ranges$field, ranges$lo, ranges$hi)
  Reduce(dplyr::union_all, unname(parts))
}

#' Check links: every length and age record names a haul
#'
#' Whether each record of HL or CA names a haul that HH holds, through `.id`.
#' A record that names none cannot be placed in space or time beyond its own
#' header, and an [dplyr::inner_join()] to HH drops it without a word.
#'
#' @details
#' One code per table, one row per record:
#'
#' * `LNK_CA_NO_HAUL`: an age record that names no haul. Almost all carry
#'   neither a station name nor a haul number, so their `.id` ends `":NA:NA"`:
#'   age data sampled by area rather than by haul, with real ages and counts.
#'   opus records it as a known issue, and obus publishes the records intact.
#' * `LNK_HL_NO_HAUL`: a length record that names no haul.
#'
#' `observed` and `threshold` are `NA`. The hauls come from the whole release
#' through [dr_con()], so a run on one survey is the whole-archive run
#' filtered to it. The CA code is described in entry B9 of the data-issues
#' register, an appendix of the book that accompanies obus.
#'
#' @param data Length or age records, lazy or in memory: usually `dr_con("HL")`
#'   or `dr_con("CA")`, optionally filtered. Which table it is is read from its
#'   columns. Needs `.id`, `Valid_Aphia`, `Survey`, `Year`, `Quarter` and
#'   `Country`.
#'
#' @return A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia`,
#'   `Survey`, `Year`, `Quarter`, `Country`, `observed`, `threshold` and `pass`.
#' @seealso [dr_summarise_checks()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("CA") |>
#'   dr_check_links() |>
#'   dr_summarise_checks(Survey, Country)
#' }
dr_check_links <- function(data) {
  type <- .dr_record_type(data, c("HL", "CA"), "dr_check_links")
  .dr_require_cols(data, c(.dr_record_key(type), "Survey", "Year", "Quarter", "Country"),
                   "dr_check_links")
  out <- .dr_check_links(data, dr_con("HH"), paste0("LNK_", type, "_NO_HAUL"))
  .dr_check_return(out, data)
}

# The check, with the hauls injectable so that it is testable offline.
.dr_check_links <- function(data, hh, code) {
  .dr_check_known(code)
  ids <- hh |>
    dplyr::distinct(.id) |>
    dplyr::mutate(.linked = 1L)
  data |>
    dplyr::select(".id", "Valid_Aphia", "Survey", "Year", "Quarter", "Country") |>
    dplyr::left_join(ids, by = ".id", copy = TRUE) |>
    dplyr::mutate(check = !!code, observed = NA_real_, threshold = NA_real_,
                  pass = !is.na(.linked)) |>
    .dr_check_select(c(".id", "Valid_Aphia"))
}

# What identifies a length class in HL, LengthType aside: the format's record
# key (haul, species, sex, development stage and category; the field
# descriptions), with the record type, which separates samples, and the class.
.dr_hl_class_key <- c(".id", "Valid_Aphia", "SpeciesValidity", "SpeciesCategory",
                      "SpeciesSex", "DevelopmentStage", "LengthCode", "LengthClass")

#' Check keys: a length class written twice
#'
#' Whether each length class of HL is written once. The format allows one
#' length record per haul, species, sex, development stage, sampling category
#' and length class; a class written twice is a distribution submitted twice,
#' which doubles the length route to a haul total while the submitted total
#' stays right.
#'
#' @details
#' The unit is a length class under one `LengthType`: one row per haul,
#' `Valid_Aphia`, `SpeciesValidity`, `SpeciesCategory`, `SpeciesSex`,
#' `DevelopmentStage`, `LengthCode`, `LengthClass` and `LengthType`. Rows with
#' no length class are not length classes and are left out.
#'
#' * `KEY_HL_DUP`: `observed` is the number of rows at that key, and `pass` is
#'   `FALSE` where it is more than one (entry B4 of the data-issues register,
#'   an appendix of the book that accompanies obus).
#' * `KEY_HL_LENGTHTYPE`: `observed` is the number of other `LengthType` codes
#'   that carry the same `NumberAtLength` at the same class, and `pass` is
#'   `FALSE` where there is one. `LengthType` codes are different length
#'   definitions, so one fish measured both ways falls in different classes;
#'   the same count under two codes is one series written twice (entry A9).
#'   An empty `LengthType` counts as a code of its own.
#'
#' `hl_flag`'s `CNT_LEN_DUP` marks the haul and species whose duplicated rows
#' move its total; this check tests every length class, whether the total
#' moved or not.
#'
#' @param data Length records, lazy or in memory: usually `dr_con("HL")`,
#'   optionally filtered. Needs the key above, `NumberAtLength`, `Survey`,
#'   `Year`, `Quarter` and `Country`.
#'
#' @return A table, lazy if `data` is, with `check`, the key above, `Survey`,
#'   `Year`, `Quarter`, `Country`, `observed`, `threshold` and `pass`.
#' @seealso [dr_summarise_checks()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HL") |>
#'   dplyr::filter(Survey == "BITS") |>
#'   dr_check_keys() |>
#'   dr_summarise_checks(Year, Country)
#' }
dr_check_keys <- function(data) {
  .dr_record_type(data, "HL", "dr_check_keys")
  .dr_require_cols(data, c(.dr_hl_class_key, "LengthType", "NumberAtLength",
                           "Survey", "Year", "Quarter", "Country"), "dr_check_keys")
  .dr_check_return(.dr_check_keys(data), data)
}

.dr_check_keys <- function(data) {
  .dr_check_known(c("KEY_HL_DUP", "KEY_HL_LENGTHTYPE"))
  k <- .dr_hl_class_key
  grp <- c("Survey", "Year", "Quarter", "Country")
  classes <- data |>
    dplyr::filter(!is.na(LengthClass)) |>
    dplyr::group_by(dplyr::across(dplyr::all_of(c(k, "LengthType", "NumberAtLength", grp)))) |>
    dplyr::summarise(.rows = dplyr::n(), .groups = "drop") |>
    # the LengthType codes that carry this count at this class, this one included
    dplyr::group_by(dplyr::across(dplyr::all_of(c(k, "NumberAtLength")))) |>
    dplyr::mutate(.other = dplyr::n() - 1L) |>
    dplyr::ungroup() |>
    dplyr::group_by(dplyr::across(dplyr::all_of(c(k, "LengthType", grp)))) |>
    dplyr::summarise(.rows = sum(.rows, na.rm = TRUE), .other = max(.other, na.rm = TRUE),
                     .groups = "drop")

  key <- c(k, "LengthType")
  dup <- classes |>
    dplyr::mutate(check = "KEY_HL_DUP", observed = as.numeric(.rows), threshold = 1,
                  pass = observed <= threshold)
  lengthtype <- classes |>
    dplyr::mutate(check = "KEY_HL_LENGTHTYPE", observed = as.numeric(.other), threshold = 0,
                  pass = observed <= threshold)
  dplyr::union_all(.dr_check_select(dup, key), .dr_check_select(lengthtype, key))
}

#' Check dependencies between the fields of a record
#'
#' Rules that tie one field to another within a record, a different rule for
#' each table:
#'
#' * HH, `DEP_WING_DOOR`: the wing spread is no wider than the door spread.
#'   The wings are inside the doors, so a wider wing spread is wrong, and so is
#'   swept area computed from either. One row per haul; `observed` is wing over
#'   door spread, `threshold` 1, and `pass` is `NA` unless both spreads are
#'   positive (a spread of 0 is a placeholder, which [dr_check_ranges()]
#'   reports).
#' * HL, `DEP_FACTOR_BELOW_1`: the `SubsamplingFactor` is at least 1. The
#'   factor raises a measured sub-sample to the whole catch, so below 1 it says
#'   the catch was smaller than the sample drawn from it, and the published
#'   catch comes out smaller than the number of fish measured. One row per
#'   haul, species and category; `observed` is the smallest factor, `threshold`
#'   1, and `pass` is `NA` where no factor was submitted (entry B1 of the
#'   data-issues register, an appendix of the book that accompanies obus).
#' * CA, `DEP_MATURITY_NO_SCALE`: an `IndividualMaturity` code has its
#'   `MaturityScale`. Without it, which scale a code belongs to can only be
#'   inferred from the code's shape. One row per record; `observed` and
#'   `threshold` are `NA`, and `pass` is `NA` where no maturity was recorded
#'   (entry A11).
#'
#' @details
#' Whether a maturity code belongs to the scale it names is not tested: that
#' needs ICES's code list for each scale (the vocabulary `MaturityStage`),
#' which opus does not carry. The wing and door spread rule is
#' `{DATRASextra}`'s `check_outliers()`'s.
#'
#' @param data Records of one table, lazy or in memory: usually `dr_con("HH")`,
#'   `dr_con("HL")` or `dr_con("CA")`, optionally filtered. Which table it is is
#'   read from its columns. Needs `.id`, `Survey`, `Year`, `Quarter`, `Country`,
#'   `Valid_Aphia` (HL and CA), and the fields its rule reads.
#'
#' @return A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia` (HL
#'   and CA), `SpeciesCategory` (HL), `Survey`, `Year`, `Quarter`, `Country`,
#'   `observed`, `threshold` and `pass`.
#' @seealso [dr_check_ranges()], [dr_summarise_checks()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HL") |>
#'   dr_check_dependencies() |>
#'   dr_summarise_checks(Survey, Country) |>
#'   dplyr::filter(n_failed > 0)
#' }
dr_check_dependencies <- function(data) {
  type <- .dr_record_type(data, c("HH", "HL", "CA"), "dr_check_dependencies")
  fields <- switch(type,
                   HH = c("WingSpread", "DoorSpread"),
                   HL = c("Valid_Aphia", "SpeciesCategory", "SubsamplingFactor"),
                   CA = c("Valid_Aphia", "IndividualMaturity", "MaturityScale"))
  .dr_require_cols(data, c(.dr_haul_cols, fields), "dr_check_dependencies")
  .dr_check_return(.dr_check_dependencies(data, type), data)
}

.dr_check_dependencies <- function(data, type) {
  if (type == "HH") {
    .dr_check_known("DEP_WING_DOOR")
    out <- data |>
      dplyr::select(dplyr::all_of(.dr_haul_cols), "WingSpread", "DoorSpread") |>
      dplyr::mutate(check = "DEP_WING_DOOR",
                    observed = dplyr::if_else(WingSpread > 0 & DoorSpread > 0,
                                              WingSpread / DoorSpread, NA_real_),
                    threshold = 1,
                    pass = observed <= threshold)
    return(.dr_check_select(out, ".id"))
  }
  if (type == "HL") {
    .dr_check_known("DEP_FACTOR_BELOW_1")
    key <- c(".id", "Valid_Aphia", "SpeciesCategory")
    units <- dplyr::distinct(data, dplyr::across(dplyr::all_of(c(key, .dr_haul_cols[-1]))))
    # the smallest factor where there is one; a category with none is not tested
    smallest <- data |>
      dplyr::filter(!is.na(SubsamplingFactor)) |>
      dplyr::group_by(dplyr::across(dplyr::all_of(key))) |>
      dplyr::summarise(.sf = min(SubsamplingFactor, na.rm = TRUE), .groups = "drop")
    out <- units |>
      dplyr::left_join(smallest, by = key, na_matches = "na") |>
      dplyr::mutate(check = "DEP_FACTOR_BELOW_1", observed = as.numeric(.sf), threshold = 1,
                    pass = observed >= threshold)
    return(.dr_check_select(out, key))
  }
  .dr_check_known("DEP_MATURITY_NO_SCALE")
  out <- data |>
    dplyr::select(dplyr::all_of(.dr_haul_cols), "Valid_Aphia", "IndividualMaturity",
                  "MaturityScale") |>
    dplyr::mutate(check = "DEP_MATURITY_NO_SCALE", observed = NA_real_, threshold = NA_real_,
                  pass = dplyr::if_else(is.na(IndividualMaturity), NA, !is.na(MaturityScale)))
  .dr_check_select(out, c(".id", "Valid_Aphia"))
}
