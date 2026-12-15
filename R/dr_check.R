# Checks ---------------------------------------------------------------------------
#
# The routine checks behind the data-issues article, as verbs. Each returns one
# row per tested unit, not per failure, so that a summary has its denominator:
# the article's first lesson for a routine report is to report practices (a
# share by country and year), not records.
#
#   dr_check_positions()   haul: end position missing, or copied from the shoot
#   dr_check_weights()     haul x species: reported catch weight against lengths
#   dr_summarise_checks()  tested, failed and share, by whatever you group by
#
# Every check reads plain tables with ICES's field names and uses dplyr verbs
# only, so it runs lazily in DuckDB or on data frames with identical results,
# and the code can move to wherever the checks are hosted after IMBUS.
#
# The codes, their kind and what they affect are in inst/check_code.csv, which
# takes hl_flag_code.csv's columns and adds `family`, `unit` and `entry` (the
# data-issues anchor). A check that emits a code the table does not document is
# an error.

.dr_check_codes <- function() {
  path <- system.file("check_code.csv", package = "obus", mustWork = TRUE)
  utils::read.csv(path, stringsAsFactors = FALSE, na.strings = "")
}

.dr_check_known <- function(codes) {
  unknown <- setdiff(codes, .dr_check_codes()$code)
  if (length(unknown)) {
    cli::cli_abort("Check code{?s} {.val {unknown}} {?is/are} not documented in {.file check_code.csv}.",
                   call = rlang::caller_env())
  }
  invisible(codes)
}

# The columns every check returns, in order, around the unit's own key.
.dr_check_select <- function(x, key) {
  dplyr::select(x, "check", dplyr::all_of(key), "Survey", "Year", "Quarter",
                "Country", "observed", "threshold", "pass")
}

# Lazy in, lazy out; in memory in, in memory out. A check whose second table
# comes from dr_con() is lazy even when the hauls were not.
.dr_check_return <- function(out, data) {
  if (inherits(data, "tbl_lazy")) out else dplyr::as_tibble(dplyr::collect(out))
}

.dr_haul_cols <- c(".id", "Survey", "Year", "Quarter", "Country")

#' Check haul positions: missing, or copied from the shoot position
#'
#' Two checks of each haul's end position (`HaulLatitude`, `HaulLongitude`):
#' whether it is there, and where it is, whether it is identical to the shoot
#' position. A missing end position is the format behaving as documented (the
#' field is optional); a copied one gives a plausible zero-distance tow where
#' the honest value is a gap. Both matter for towed distance and swept area.
#'
#' @details
#' The result has one row per haul and check, failed or not, so that
#' [dr_summarise_checks()] can give the share of hauls by country and year: a
#' share near all for one country-year is a recording practice, not chance.
#'
#' * `POS_END_MISSING`: `pass` is `FALSE` where either end coordinate is
#'   missing; `observed` is `NA`.
#' * `POS_END_COPIED`: `observed` is the distance between the shoot and end
#'   positions in nautical miles, `pass` is `FALSE` where it is zero, and both
#'   are `NA` where there is no end position to compare.
#'
#' The codes are described in the data-issues article, entry B7.
#'
#' @param data Hauls, lazy or in memory: usually `dr_con("HH")`, optionally
#'   filtered. Needs `.id`, `Survey`, `Year`, `Quarter`, `Country` and the four
#'   position fields.
#'
#' @return A table, lazy if `data` is, with `check`, `.id`, `Survey`, `Year`,
#'   `Quarter`, `Country`, `observed`, `threshold` and `pass`.
#' @seealso [dr_summarise_checks()], [dr_check_weights()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HH") |>
#'   dplyr::filter(Survey == "BITS") |>
#'   dr_check_positions() |>
#'   dr_summarise_checks(Year, Country)
#' }
dr_check_positions <- function(data) {
  .dr_require_cols(data, c(.dr_haul_cols, "ShootLatitude", "ShootLongitude",
                           "HaulLatitude", "HaulLongitude"), "dr_check_positions")
  .dr_check_known(c("POS_END_MISSING", "POS_END_COPIED"))

  hauls <- data |>
    dplyr::select(dplyr::all_of(.dr_haul_cols), "ShootLatitude", "ShootLongitude",
                  "HaulLatitude", "HaulLongitude") |>
    dplyr::mutate(.has_end = !is.na(HaulLatitude) & !is.na(HaulLongitude))

  missing_end <- hauls |>
    dplyr::mutate(check = "POS_END_MISSING", observed = NA_real_,
                  threshold = NA_real_, pass = .has_end)

  # nautical miles on a flat earth: a minute of latitude is one mile, a minute of
  # longitude is cos(latitude) of one; exact enough to tell zero from not zero
  copied_end <- hauls |>
    dplyr::mutate(
      check = "POS_END_COPIED",
      observed = dplyr::if_else(
        .has_end,
        sqrt(((HaulLatitude - ShootLatitude) * 60)^2 +
               ((HaulLongitude - ShootLongitude) * 60 * cos(ShootLatitude * pi / 180))^2),
        NA_real_),
      threshold = 0,
      pass = observed > threshold)

  out <- dplyr::union_all(.dr_check_select(missing_end, ".id"),
                          .dr_check_select(copied_end, ".id"))
  .dr_check_return(out, data)
}

#' Check catch weights against the weight their lengths predict
#'
#' For each haul and species, the catch weight reported in `HL_summary` against
#' the weight its own length measurements in `HL_length` predict through the
#' species' length-weight relation. The two come from different fields by
#' different routes, so where they agree neither is likely to be wrong, and the
#' reference comes from outside the reported weights, so it cannot side with an
#' error that is the majority in a survey and quarter.
#'
#' @details
#' `observed` is predicted over reported weight, so a weight reported a
#' hundredfold too low shows as 100. `pass` is `FALSE` where it is more than
#' `ratio` either way. Summarised by survey, country, quarter and year with
#' [dr_summarise_checks()], a median near 10, 100 or 1000 names a unit error
#' (data-issues, entry B6).
#'
#' The comparison is the one [dr_compare_length_weight()] makes, on length-class
#' midpoints: a haul and species is tested only where both weights are positive,
#' and not where `HL_summary` splits it across `SpeciesValidity` codes, whose
#' totals often repeat rather than partition.
#'
#' @param data Hauls, lazy or in memory: usually `dr_con("HH")`, optionally
#'   filtered. Needs `.id`, `Survey`, `Year`, `Quarter` and `Country`.
#' @param ratio How far apart, as a factor either way, the two weights may be
#'   before a haul and species fails. Larger than 1.
#'
#' @return A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia`,
#'   `Survey`, `Year`, `Quarter`, `Country`, `observed`, `threshold` (the
#'   `ratio`) and `pass`.
#' @seealso [dr_summarise_checks()], [dr_compare_length_weight()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS") |>
#'   dr_check_weights() |>
#'   dr_summarise_checks(Year, Country)
#' }
dr_check_weights <- function(data, ratio = 3) {
  .dr_require_cols(data, .dr_haul_cols, "dr_check_weights")
  if (!is.numeric(ratio) || length(ratio) != 1L || is.na(ratio) || ratio <= 1) {
    cli::cli_abort(c("{.arg ratio} must be a single number larger than 1.",
                     "x" = "Got {.val {ratio}}."))
  }
  out <- .dr_check_weights(data, dr_con("HL_length"), dr_con("HL_summary"),
                           dr_con("length_weight"), ratio)
  .dr_check_return(out, data)
}

# The check, with its three tables injectable so that it is testable offline.
.dr_check_weights <- function(data, len, smry, lw, ratio) {
  .dr_check_known("WGT_VS_LENGTH")
  hauls <- dplyr::select(data, dplyr::all_of(.dr_haul_cols))
  len  <- dplyr::semi_join(len, hauls, by = ".id", copy = TRUE)
  smry <- dplyr::semi_join(smry, hauls, by = ".id", copy = TRUE)

  .dr_lw_compare(len, smry, lw) |>
    dplyr::filter(n_rows == 1L) |>
    dplyr::inner_join(hauls, by = ".id", copy = TRUE) |>
    dplyr::mutate(check = "WGT_VS_LENGTH",
                  observed = w_modelled / w_measured,
                  threshold = !!ratio,
                  pass = observed <= threshold & observed >= 1 / threshold) |>
    .dr_check_select(c(".id", "Valid_Aphia"))
}

#' Summarise checks: how many tested, how many failed, and the share
#'
#' For each check and group, the number of units tested, the number that
#' failed, the share that failed, and the median of what was measured, with
#' each check's kind, what it affects and its label. This is the table a
#' routine report shows: a practice, by country and year, rather than a list of
#' records.
#'
#' @details
#' A unit whose `pass` is `NA` was not tested (the check does not apply to it)
#' and is in neither count. A group where nothing was tested has a `share` of
#' `NA`, not zero. Checks run with different thresholds are kept apart.
#'
#' To summarise several checks at once, bind their results first: with
#' [dplyr::bind_rows()] in memory, or [dplyr::union_all()] on lazy tables,
#' which fills the key columns one check has and another lacks.
#'
#' `kind` says what sort of thing a failure records, not how bad it is:
#' `property` is the format behaving as documented, `intrinsic` arithmetic that
#' cannot come out exact, `suspect` a recognisable defect, and `unexplained` a
#' disagreement with no established cause.
#'
#' @param data The result of a `dr_check_*()` function, lazy or in memory.
#' @param ... Columns to group by, as in [dplyr::count()]: by convention the
#'   first is the x-axis when drawn with [ggplot2::autoplot()] and the second
#'   the y-axis. With none, one row per check.
#'
#' @return A tibble with `check`, the grouping columns, `n_tested`, `n_failed`,
#'   `share`, `median_observed`, `threshold`, `kind`, `affects` and `label`.
#' @seealso [dr_check_positions()], [dr_check_weights()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HH") |>
#'   dplyr::filter(Survey == "BITS") |>
#'   dr_check_positions() |>
#'   dr_summarise_checks(Year, Country) |>
#'   autoplot()
#' }
dr_summarise_checks <- function(data, ...) {
  .dr_require_cols(data, c("check", "observed", "threshold", "pass"),
                   "dr_summarise_checks")
  grouped <- dplyr::group_by(data, check, threshold, ...)
  by <- setdiff(dplyr::group_vars(grouped), c("check", "threshold"))

  codes <- .dr_check_codes()
  out <- grouped |>
    dplyr::summarise(n_tested = sum(as.integer(!is.na(pass)), na.rm = TRUE),
                     n_failed = sum(as.integer(!pass), na.rm = TRUE),
                     median_observed = stats::median(observed, na.rm = TRUE),
                     .groups = "drop") |>
    dplyr::collect() |>
    dplyr::mutate(
      n_tested = as.numeric(n_tested),
      # an all-NA group sums to 0 in R and to NULL in SQL; nothing failed either way
      n_failed = dplyr::coalesce(as.numeric(n_failed), 0),
      share    = dplyr::if_else(n_tested > 0, n_failed / n_tested, NA_real_),
      median_observed = as.numeric(median_observed)
    ) |>
    dplyr::left_join(codes[c("code", "kind", "affects", "label")],
                     by = c(check = "code")) |>
    dplyr::select("check", dplyr::all_of(by), "n_tested", "n_failed", "share",
                  "median_observed", "threshold", "kind", "affects", "label") |>
    dplyr::arrange(dplyr::across(dplyr::all_of(c("check", by, "threshold"))))

  .dr_new_summary(out, "checks", by)
}
