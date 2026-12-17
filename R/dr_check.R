# Checks ---------------------------------------------------------------------------
#
# The routine checks behind the data-issues register, as verbs. The register
# is an appendix of the book (datrasdoodle2, `data-issues.qmd`). Each check
# returns one row per tested unit, not per failure, so that a summary has its
# denominator: the register's first lesson for a routine report is to report
# practices (a share by country and year), not records.
#
#   dr_check_positions()   haul: end position missing, or copied from the shoot
#   dr_check_weights()     haul x species: reported catch weight against lengths
#   dr_check_units()       submission x species: lengths or weights in another unit
#   dr_check_coverage()    submission: no catch records, or no lengths, at all
#   dr_check_taxa()        haul x species: left unresolved, or not trawlable
#   dr_summarise_checks()  tested, failed and share, by whatever you group by
#
# The checks whose unit is a record, and which take their record table rather
# than the hauls, are in dr_check_records.R.
#
# Every check reads plain tables with ICES's field names and uses dplyr verbs
# only, so it runs lazily in DuckDB or on data frames with identical results,
# and the code can move to wherever the checks are hosted after IMBUS.
#
# The codes, their kind and what they affect are in inst/check_code.csv, which
# takes hl_flag_code.csv's columns and adds `family`, `unit` and `entry` (the
# entry in the book's register, as `data-issues.qmd#<anchor>`). A check that
# emits a code the table does not document is an error.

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
#' The codes are described in entry B7 of the data-issues register, an
#' appendix of the book that accompanies obus (datrasdoodle2).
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
#' (entry B6 of the data-issues register, an appendix of the book that
#' accompanies obus).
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

#' Check units: lengths and catch weights reported on another scale
#'
#' For each submission (survey, country, year and quarter) and species, whether
#' its lengths or its catch weights were reported in a unit other than the
#' format's: lengths in millimetres under the centimetre code, or weights a
#' power of ten off. A unit is a convention, so an error in one is shared by a
#' whole submission, and this check tests the submission, not the haul. It
#' reports the factor; nothing applies it.
#'
#' @details
#' Three codes, each one row per submission and species:
#'
#' * `LEN_UNIT_SCALE`: `observed` is the submission's typical length over the
#'   species' typical length in the other surveys. A haul's typical length is
#'   the geometric mean of its length-class midpoints, weighted by the raised
#'   numbers; a submission's and a survey's are the medians over their hauls.
#'   The reference is the median of the other surveys' typical lengths: each
#'   survey has one vote, and the submission's own survey none. It needs no
#'   weights.
#' * `LEN_UNIT_WEIGHT`: `observed` is the length factor the catch weights
#'   imply: the submission's median of predicted over reported weight (the
#'   comparison [dr_check_weights()] makes), to the power 1/b.
#' * `WGT_UNIT`: `observed` is that median itself, a weight factor. `pass` is
#'   `FALSE` only where the factor is a unit: within `tol` (in log10) of a power
#'   of ten other than 1, with at least `share` of the submission's hauls within
#'   `tol` of the same power. `threshold` is `tol`.
#'
#' The two length codes fail beyond `ratio` either way. Read together:
#'
#' * both length codes fail: a length unit (entry B11 of the data-issues
#'   register, an appendix of the book that accompanies obus),
#'   the lengths and the weights agreeing that the lengths are off by the
#'   same factor;
#' * `WGT_UNIT` fails: a weight unit (entry B6). Through the power 1/b a
#'   tenfold or hundredfold weight moves `LEN_UNIT_WEIGHT` by less than the
#'   default `ratio`, so it usually passes;
#' * `LEN_UNIT_SCALE` alone: lengths to another landmark (entry A12); a survey
#'   whose fish are of other sizes than everyone else's; a reference outvoted
#'   by surveys whose own lengths are wrong; or a relation fitted from age data
#'   in the same wrong unit as the lengths, which then agree with it;
#' * `LEN_UNIT_WEIGHT` alone: a weight a thousandfold off, or wrong but not by
#'   a unit.
#'
#' `pass` is `NA` where a code cannot judge:
#'
#' * all three, for a submission and species with fewer than `min_hauls` hauls;
#' * `LEN_UNIT_SCALE`, where no other survey records the species;
#' * the two weight codes, where the species' length-weight relation is not
#'   fitted from the archive's own age data (`lw_source` other than
#'   `"ca_fit"`): a borrowed relation is not biased, but it scatters too
#'   widely to judge a weight;
#' * `WGT_UNIT`, where the lengths fail `LEN_UNIT_SCALE` or cannot be judged:
#'   at b near 3, lengths ten times too long and a weight a thousand times too
#'   low give the same ratio, and only the lengths tell them apart.
#'
#' The reference comes from the whole release through [dr_con()], never from
#' `data`, so a check run on one survey is the whole-archive check filtered to
#' it. Its unit is wider than a haul, but it takes the hauls as `data`, like the
#' other checks: the submissions tested are those of the hauls passed in, and
#' only those hauls count towards them.
#'
#' @inheritParams dr_check_weights
#' @param ratio How far apart, as a factor either way, a submission's lengths
#'   may be from the reference, directly or as the weights imply them, before
#'   it fails. Larger than 1. The default sits between the differences surveys
#'   show by catching fish of other sizes (a survey of young fish reaches about
#'   a fifth of the others' lengths) and a factor of ten.
#' @param tol How close, in log10, a submission's median weight factor must be
#'   to a power of ten to count as a unit. Between 0 and 0.5.
#' @param share The share of a submission's hauls that must be within `tol` of
#'   the same power of ten. Between 0 and 1.
#' @param min_hauls The fewest hauls a submission and species needs to be
#'   judged. A positive whole number.
#'
#' @return A table, lazy if `data` is, with `check`, `Valid_Aphia`, `Survey`,
#'   `Year`, `Quarter`, `Country`, `observed`, `threshold` and `pass`.
#' @seealso [dr_check_weights()] for the haul-level comparison,
#'   [dr_summarise_checks()].
#' @export
#'
#' @examples
#' \dontrun{
#' units <- dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS") |>
#'   dr_check_units()
#' # the submissions that fail, with their factor
#' units |> dplyr::filter(!pass) |> dplyr::collect()
#' dr_summarise_checks(units, Year, Country)
#' }
dr_check_units <- function(data, ratio = 5, tol = 0.15, share = 0.5,
                           min_hauls = 3) {
  .dr_require_cols(data, .dr_haul_cols, "dr_check_units")
  .dr_check_units_args(ratio, tol, share, min_hauls)
  out <- .dr_check_units(data, dr_con("HL_length"), dr_con("HL_summary"),
                         dr_con("length_weight"), ratio, tol, share, min_hauls)
  .dr_check_return(out, data)
}

.dr_check_units_args <- function(ratio, tol, share, min_hauls,
                                 call = rlang::caller_env()) {
  one <- function(x) is.numeric(x) && length(x) == 1L && !is.na(x)
  if (!one(ratio) || ratio <= 1) {
    cli::cli_abort(c("{.arg ratio} must be a single number larger than 1.",
                     "x" = "Got {.val {ratio}}."), call = call)
  }
  if (!one(tol) || tol <= 0 || tol >= 0.5) {
    cli::cli_abort(c("{.arg tol} must be a single number between 0 and 0.5.",
                     "x" = "Got {.val {tol}}."), call = call)
  }
  if (!one(share) || share < 0 || share > 1) {
    cli::cli_abort(c("{.arg share} must be a single number between 0 and 1.",
                     "x" = "Got {.val {share}}."), call = call)
  }
  if (!one(min_hauls) || min_hauls < 1 || min_hauls != round(min_hauls)) {
    cli::cli_abort(c("{.arg min_hauls} must be a single positive whole number.",
                     "x" = "Got {.val {min_hauls}}."), call = call)
  }
  invisible(TRUE)
}

# The check, with its three tables injectable so that it is testable offline.
# `len` and `smry` are the whole release: the reference lengths come from all of
# `len`, the submissions from the hauls in `data`.
.dr_check_units <- function(data, len, smry, lw, ratio, tol, share, min_hauls) {
  .dr_check_known(c("LEN_UNIT_SCALE", "LEN_UNIT_WEIGHT", "WGT_UNIT"))
  hauls <- dplyr::select(data, dplyr::all_of(.dr_haul_cols))
  sub_key <- c("Survey", "Year", "Quarter", "Country", "Valid_Aphia")

  # a haul's typical length: the mean log10 midpoint, weighted by raised numbers
  haul_length <- function(x) {
    x |>
      dplyr::filter(n_haul > 0, length_cm > 0, !is.na(accuracy)) |>
      dplyr::group_by(.id, Survey, Valid_Aphia) |>
      dplyr::summarise(.L = sum(n_haul * log10(length_cm + accuracy / 2), na.rm = TRUE) /
                         sum(n_haul, na.rm = TRUE),
                       .groups = "drop")
  }

  # the reference: one vote per survey, the survey's own vote left out
  by_survey <- haul_length(len) |>
    dplyr::group_by(Survey, Valid_Aphia) |>
    dplyr::summarise(.Ls = stats::median(.L, na.rm = TRUE), .groups = "drop")
  reference <- by_survey |>
    dplyr::select(Survey, Valid_Aphia) |>
    dplyr::inner_join(dplyr::rename(by_survey, .Survey_o = Survey, .Ls_o = .Ls),
                      by = "Valid_Aphia", na_matches = "na",
                      relationship = "many-to-many") |>
    dplyr::filter(Survey != .Survey_o) |>
    dplyr::group_by(Survey, Valid_Aphia) |>
    dplyr::summarise(.Lref = stats::median(.Ls_o, na.rm = TRUE), .groups = "drop")

  lengths <- dplyr::semi_join(len, hauls, by = ".id", copy = TRUE) |>
    haul_length() |>
    dplyr::select(-Survey) |>
    dplyr::inner_join(hauls, by = ".id", copy = TRUE) |>
    dplyr::group_by(dplyr::across(dplyr::all_of(sub_key))) |>
    dplyr::summarise(.Lsub = stats::median(.L, na.rm = TRUE), .n = dplyr::n(),
                     .groups = "drop") |>
    dplyr::left_join(reference, by = c("Survey", "Valid_Aphia"), na_matches = "na") |>
    dplyr::mutate(check = "LEN_UNIT_SCALE",
                  observed = 10^(.Lsub - .Lref),
                  threshold = !!ratio,
                  pass = dplyr::if_else(.n >= !!min_hauls,
                                        observed <= threshold & observed >= 1 / threshold,
                                        NA))

  # the weights: dr_check_weights()'s comparison, aggregated to the submission
  w <- .dr_check_weights(data, len, smry, lw, ratio = 2) |>
    dplyr::mutate(.r = log10(observed)) |>
    dplyr::select(dplyr::all_of(sub_key), .r)
  w_sub <- w |>
    dplyr::group_by(dplyr::across(dplyr::all_of(sub_key))) |>
    dplyr::summarise(.m = stats::median(.r, na.rm = TRUE), .n = dplyr::n(),
                     .groups = "drop") |>
    dplyr::mutate(.k = round(.m))
  near <- w |>
    dplyr::inner_join(dplyr::select(w_sub, dplyr::all_of(sub_key), .k),
                      by = sub_key, na_matches = "na") |>
    dplyr::group_by(dplyr::across(dplyr::all_of(sub_key))) |>
    dplyr::summarise(.share = mean(dplyr::if_else(abs(.r - .k) < !!tol, 1, 0), na.rm = TRUE),
                     .groups = "drop")
  weights <- w_sub |>
    dplyr::left_join(near, by = sub_key, na_matches = "na") |>
    dplyr::left_join(dplyr::select(lw, Valid_Aphia, b, lw_source),
                     by = "Valid_Aphia", na_matches = "na") |>
    dplyr::left_join(dplyr::select(lengths, dplyr::all_of(sub_key), .len_pass = pass),
                     by = sub_key, na_matches = "na") |>
    dplyr::mutate(.judged = lw_source == "ca_fit" & .n >= !!min_hauls)

  len_weight <- weights |>
    dplyr::mutate(check = "LEN_UNIT_WEIGHT",
                  observed = 10^(.m / b),
                  threshold = !!ratio,
                  pass = dplyr::if_else(.judged,
                                        observed <= threshold & observed >= 1 / threshold,
                                        NA))
  wgt_unit <- weights |>
    dplyr::mutate(check = "WGT_UNIT",
                  observed = 10^.m,
                  threshold = !!tol,
                  pass = dplyr::if_else(.judged & .len_pass,
                                        !(.k != 0 & abs(.m - .k) < threshold &
                                            .share >= !!share),
                                        NA))

  dplyr::union_all(.dr_check_select(lengths, "Valid_Aphia"),
                   .dr_check_select(len_weight, "Valid_Aphia")) |>
    dplyr::union_all(.dr_check_select(wgt_unit, "Valid_Aphia"))
}

#' Check coverage: a whole submission with no catch records
#'
#' For each submission (survey, country, year and quarter), whether any of its
#' hauls has a catch record in HL, and whether any has a length measurement.
#' Hauls whose catches were never submitted enter an analysis as hauls that
#' caught nothing; a submission that lost its catch records turns into a run of
#' zeros that looks like a collapse.
#'
#' @details
#' Two codes, one row per submission:
#'
#' * `COV_NO_RECORDS`: `observed` is the share of the submission's hauls with
#'   any HL record, and `pass` is `FALSE` where it is 0.
#' * `COV_NO_LENGTHS`: `observed` is the share with a length row, and `pass` is
#'   `FALSE` where it is 0: totals only, so the submission's length
#'   distributions are unknown rather than empty. `NA` where the submission has
#'   no catch records at all.
#'
#' `threshold` is 0. The check is `{DATRASextra}`'s `clean_datras()`'s, which
#' lists survey-year-quarters with hauls and no length records. BITS's stations
#' with no oxygen (`HaulValidity` N) are zero catches by design, so a
#' submission of nothing else fails `COV_NO_RECORDS` correctly; filter on
#' `HaulValidity` first to leave them out. Only the hauls passed in count
#' towards a submission.
#'
#' @inheritParams dr_check_weights
#'
#' @return A table, lazy if `data` is, with `check`, `Survey`, `Year`,
#'   `Quarter`, `Country`, `observed`, `threshold` and `pass`.
#' @seealso [dr_summarise_checks()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HH") |>
#'   dplyr::filter(HaulValidity %in% c("V", "N")) |>
#'   dr_check_coverage() |>
#'   dplyr::filter(!pass) |>
#'   dplyr::collect()
#' }
dr_check_coverage <- function(data) {
  .dr_require_cols(data, .dr_haul_cols, "dr_check_coverage")
  .dr_check_return(.dr_check_coverage(data, dr_con("HL")), data)
}

# The check, with HL injectable so that it is testable offline.
.dr_check_coverage <- function(data, hl) {
  .dr_check_known(c("COV_NO_RECORDS", "COV_NO_LENGTHS"))
  hauls <- dplyr::select(data, dplyr::all_of(.dr_haul_cols))
  hl <- dplyr::semi_join(hl, hauls, by = ".id", copy = TRUE)
  records <- hl |> dplyr::distinct(.id) |> dplyr::mutate(.rec = 1L)
  lengths <- hl |>
    dplyr::filter(!is.na(LengthClass)) |>
    dplyr::distinct(.id) |>
    dplyr::mutate(.len = 1L)

  submissions <- hauls |>
    dplyr::left_join(records, by = ".id", copy = TRUE) |>
    dplyr::left_join(lengths, by = ".id", copy = TRUE) |>
    dplyr::group_by(Survey, Year, Quarter, Country) |>
    dplyr::summarise(.n = as.numeric(dplyr::n()),
                     .r = as.numeric(sum(dplyr::coalesce(.rec, 0L), na.rm = TRUE)),
                     .l = as.numeric(sum(dplyr::coalesce(.len, 0L), na.rm = TRUE)),
                     .groups = "drop")

  no_records <- submissions |>
    dplyr::mutate(check = "COV_NO_RECORDS", observed = .r / .n, threshold = 0,
                  pass = observed > threshold)
  no_lengths <- submissions |>
    dplyr::mutate(check = "COV_NO_LENGTHS",
                  observed = dplyr::if_else(.r > 0, .l / .n, NA_real_), threshold = 0,
                  pass = observed > threshold)
  dplyr::union_all(.dr_check_select(no_records, character()),
                   .dr_check_select(no_lengths, character()))
}

#' Check identifications: taxa left unresolved, and taxa a trawl does not catch
#'
#' For each haul and species, two questions a plausibility check asks of an
#' identification: whether a record left above species rank stands beside
#' other countries that resolve the same family to species, and whether an
#' air-breathing animal was recorded in numbers a trawl does not catch.
#'
#' @details
#' Two codes, one row per haul and species, with the taxonomy from
#' `dr_con("species")`:
#'
#' * `TAX_UNRESOLVED`: `observed` is the share of the family's records that the
#'   other countries in the same survey, year and quarter leave above species
#'   rank. `pass` is `FALSE` where this record is above species rank (a genus,
#'   a family) and that share is at most `share`: the neighbours resolve what
#'   this country does not, and a per-species series loses this country's
#'   catch. `NA` where no other country recorded the family, or the taxon has
#'   no family or rank. `threshold` is `share`.
#' * `TAX_IMPLAUSIBLE`: for a bird, mammal or reptile (WoRMS class `Aves`,
#'   `Mammalia` or `Reptilia`), `observed` is the number recorded (the largest
#'   of the haul and species' records, the submitted total where there is one,
#'   else the raised lengths), and `pass` is `FALSE` where it is more than
#'   `max_n`. A single drowned bird or seal is plausible; a flock is not. `NA`
#'   for every other taxon. `threshold` is `max_n`.
#'
#' The reference comes from the whole release through [dr_con()], so a run on
#' one country is the whole-archive run filtered to it. Summarised by country
#' and year with [dr_summarise_checks()], `TAX_UNRESOLVED` shows a recording
#' practice: one country, a block of years, one family. Both are described in
#' entry B10 of the data-issues register, an appendix of the book that
#' accompanies obus; a name submitted for its homonym, also there, is not
#' tested.
#'
#' @inheritParams dr_check_weights
#' @param share The largest share of a family's records the other countries
#'   may leave above species rank for a record above it to fail. Between 0
#'   and 1.
#' @param max_n The most individuals of an air-breathing taxon a haul may
#'   record. A non-negative number.
#'
#' @return A table, lazy if `data` is, with `check`, `.id`, `Valid_Aphia`,
#'   `Survey`, `Year`, `Quarter`, `Country`, `observed`, `threshold` and `pass`.
#' @seealso [dr_summarise_checks()].
#' @export
#'
#' @examples
#' \dontrun{
#' taxa <- dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS", Quarter == 1) |>
#'   dr_check_taxa()
#' dr_summarise_checks(taxa, Year, Country)
#' }
dr_check_taxa <- function(data, share = 0.1, max_n = 1) {
  .dr_require_cols(data, .dr_haul_cols, "dr_check_taxa")
  one <- function(x) is.numeric(x) && length(x) == 1L && !is.na(x)
  if (!one(share) || share < 0 || share > 1) {
    cli::cli_abort(c("{.arg share} must be a single number between 0 and 1.",
                     "x" = "Got {.val {share}}."))
  }
  if (!one(max_n) || max_n < 0) {
    cli::cli_abort(c("{.arg max_n} must be a single non-negative number.",
                     "x" = "Got {.val {max_n}}."))
  }
  out <- .dr_check_taxa(data, dr_con("HH"), dr_con("HL_summary"), dr_con("species"),
                        share, max_n)
  .dr_check_return(out, data)
}

.dr_air_breathing <- c("Aves", "Mammalia", "Reptilia")

# The check, with its three tables injectable so that it is testable offline.
# `hh` and `smry` are the whole release: the reference comes from all of them,
# the units from the hauls in `data`.
.dr_check_taxa <- function(data, hh, smry, sp, share, max_n) {
  .dr_check_known(c("TAX_UNRESOLVED", "TAX_IMPLAUSIBLE"))
  hauls <- dplyr::select(data, dplyr::all_of(.dr_haul_cols))
  sub_key <- c("Survey", "Year", "Quarter", "Country")
  sp <- sp |>
    dplyr::select("Valid_Aphia", .rank = "rank", .family = "family", .class = "class") |>
    dplyr::mutate(.above = dplyr::if_else(is.na(.rank), NA_real_,
                                          dplyr::if_else(.rank %in% c("Species", "Subspecies"),
                                                         0, 1)))

  # the reference: per survey, year, quarter and family, the share the other
  # countries leave above species rank
  cells <- smry |>
    dplyr::distinct(.id, Valid_Aphia) |>
    dplyr::inner_join(dplyr::select(hh, dplyr::all_of(c(".id", sub_key))), by = ".id") |>
    dplyr::inner_join(sp, by = "Valid_Aphia", na_matches = "na") |>
    dplyr::filter(!is.na(.family), !is.na(.above)) |>
    dplyr::group_by(dplyr::across(dplyr::all_of(c(sub_key, ".family")))) |>
    dplyr::summarise(.rec = as.numeric(dplyr::n()), .ab = sum(.above, na.rm = TRUE),
                     .groups = "drop")
  reference <- cells |>
    dplyr::group_by(Survey, Year, Quarter, .family) |>
    dplyr::mutate(.o_rec = sum(.rec, na.rm = TRUE) - .rec,
                  .o_ab = sum(.ab, na.rm = TRUE) - .ab) |>
    dplyr::ungroup() |>
    dplyr::mutate(.o_share = dplyr::if_else(.o_rec > 0, .o_ab / .o_rec, NA_real_)) |>
    dplyr::select(dplyr::all_of(c(sub_key, ".family")), ".o_share")

  mine <- dplyr::semi_join(smry, hauls, by = ".id", copy = TRUE)
  # the number recorded: the submitted total where there is one, else the
  # raised lengths; the largest over the record types, which often repeat a total
  numbers <- mine |>
    dplyr::mutate(.nn = dplyr::coalesce(n_totalnumber, n_haul)) |>
    dplyr::filter(!is.na(.nn)) |>
    dplyr::group_by(.id, Valid_Aphia) |>
    dplyr::summarise(.nn = max(.nn, na.rm = TRUE), .groups = "drop")
  units <- mine |>
    dplyr::distinct(.id, Valid_Aphia) |>
    dplyr::inner_join(hauls, by = ".id", copy = TRUE) |>
    dplyr::left_join(sp, by = "Valid_Aphia", na_matches = "na") |>
    dplyr::left_join(reference, by = c(sub_key, ".family"), na_matches = "na") |>
    dplyr::left_join(numbers, by = c(".id", "Valid_Aphia"), na_matches = "na")

  unresolved <- units |>
    dplyr::mutate(check = "TAX_UNRESOLVED", observed = .o_share, threshold = !!share,
                  pass = dplyr::if_else(is.na(observed) | is.na(.above), NA,
                                        !(.above == 1 & observed <= threshold)))
  air <- .dr_air_breathing
  implausible <- units |>
    dplyr::mutate(check = "TAX_IMPLAUSIBLE",
                  observed = dplyr::if_else(.class %in% !!air, as.numeric(.nn), NA_real_),
                  threshold = !!max_n,
                  pass = dplyr::if_else(.class %in% !!air, observed <= threshold, NA))
  dplyr::union_all(.dr_check_select(unresolved, c(".id", "Valid_Aphia")),
                   .dr_check_select(implausible, c(".id", "Valid_Aphia")))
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
