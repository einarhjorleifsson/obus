# Summaries of hauls ----------------------------------------------------------------
#
# Four questions the book and its sister projects ask over and over, each as one
# call that returns a plain tibble:
#
#   dr_summarise_hauls()       how many hauls are there?
#   dr_summarise_occurrence()  what share of hauls caught the species?
#   dr_summarise_cpue()        how much per hour, on average?
#   dr_summarise_length()      how many at each length?
#
# The haul table is the denominator in every one: `data` is the hauls you mean,
# and each statistic is "of these hauls". The grouping columns come after the
# species, as in dplyr::count(), and by convention the first is the x-axis, the
# second the y-axis or colour, and the species the panels when it is drawn.
#
# The database does only counts and sums with plain group_by()/summarise();
# intervals and ratios are computed in R on what comes back, so lazy and
# in-memory input give identical numbers by construction.

# Wrap a summary so that autoplot() knows what it is looking at.
.dr_new_summary <- function(x, statistic, by) {
  x <- dplyr::as_tibble(x)
  structure(x,
            class = c(paste0("dr_summary_", statistic), "dr_summary", class(x)),
            statistic = statistic, by = by)
}

# The group columns a `...` produced, in the order the caller wrote them.
.dr_group_names <- function(grouped) setdiff(dplyr::group_vars(grouped), "latin")

.dr_check_conf <- function(conf) {
  if (!is.numeric(conf) || length(conf) != 1L || is.na(conf) || conf <= 0 || conf >= 1) {
    cli::cli_abort(c("{.arg conf} must be a single number between 0 and 1.",
                     "x" = "Got {.val {conf}}."), call = rlang::caller_env())
  }
  invisible(conf)
}

#' Count the hauls
#'
#' How many hauls are there, by whatever you group by? With two grouping
#' columns, `Year` and `Survey`, it is the picture of what data exist.
#'
#' @param data Hauls: one row per haul, with `.id` (see [dr_add_id()]); lazy or
#'   in memory. Usually `dr_con("HH")`, optionally filtered.
#' @param ... Columns (or expressions of columns, as in [dplyr::count()]) to
#'   group by. By convention the first is the x-axis when the result is drawn
#'   with [ggplot2::autoplot()] and the second the y-axis.
#'
#' @return A tibble with the grouping columns and `n_hauls`.
#' @seealso [dr_summarise_occurrence()], [dr_summarise_cpue()]
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HH") |> dr_summarise_hauls(Year, Survey)
#' }
dr_summarise_hauls <- function(data, ...) {
  .dr_require_cols(data, ".id", "dr_summarise_hauls")
  grouped <- dplyr::group_by(data, ...)
  by <- .dr_group_names(grouped)

  out <- grouped |>
    dplyr::summarise(n_hauls = dplyr::n_distinct(.id), .groups = "drop") |>
    dplyr::collect() |>
    dplyr::arrange(dplyr::across(dplyr::all_of(by)))

  .dr_new_summary(out, "hauls", by)
}

#' Probability of capture: the share of hauls that caught a species
#'
#' For each group, the number of hauls, the number that caught the species, and
#' the share, `p`, with a confidence interval. Zeros are included: a haul that
#' did not catch the species counts in the denominator (see
#' [dr_add_catch()]).
#'
#' @details
#' The interval is Wilson's, which behaves at shares near 0 and 1 and at small
#' numbers of hauls where the usual normal interval does not.
#'
#' Whether a species was caught needs no haul duration, so every haul in
#' `data` counts, whatever its `HaulDuration`. BITS's no-oxygen stations
#' (`HaulValidity` N) are recorded as zero catches, towed or not, and count as
#' hauls without the species, as in ICES's BITS index. Filter `data` on
#' `HaulValidity` to leave them out.
#'
#' @inheritParams dr_summarise_hauls
#' @param species Latin names or numeric `Valid_Aphia` codes, as in
#'   `dr_con("species")`. One or several; each is a panel when drawn.
#' @param ... Columns to group by, as in [dr_summarise_hauls()].
#' @param conf Confidence level of the interval.
#'
#' @return A tibble with the grouping columns, `latin`, `n_hauls`,
#'   `n_present`, `p`, `lower` and `upper`.
#' @seealso [dr_add_catch()] for the table underneath, [dr_summarise_cpue()].
#' @export
#'
#' @examples
#' \dontrun{
#' hh <- dr_con("HH")
#' dr_summarise_occurrence(hh, "Raja clavata", Year, Survey)
#'
#' # drawn
#' dr_summarise_occurrence(hh, "Raja clavata", Year, Survey) |>
#'   ggplot2::autoplot()
#' }
dr_summarise_occurrence <- function(data, species, ..., conf = 0.95) {
  .dr_check_conf(conf)
  .dr_require_cols(data, ".id", "dr_summarise_occurrence")
  .dr_occurrence(.dr_catch(data, .dr_species(species)), ..., conf = conf)
}

# The statistics, on the zero-filled catch table: counts from the data source,
# shares and intervals in R.
.dr_occurrence <- function(catch, ..., conf) {
  grouped <- dplyr::group_by(catch, ..., latin)
  by      <- .dr_group_names(grouped)

  out <- grouped |>
    dplyr::summarise(n_hauls   = dplyr::n_distinct(.id),
                     n_present = sum(as.integer(present), na.rm = TRUE),
                     .groups = "drop") |>
    dplyr::collect() |>
    dplyr::mutate(
      n_hauls   = as.numeric(n_hauls),
      n_present = as.numeric(n_present),
      p         = n_present / n_hauls,
      .wilson   = .dr_wilson(n_present, n_hauls, conf),
      lower     = .wilson$lower,
      upper     = .wilson$upper,
      .wilson   = NULL
    ) |>
    dplyr::arrange(dplyr::across(dplyr::all_of(c(by, "latin"))))

  .dr_new_summary(out, "occurrence", by)
}

# Wilson score interval for k successes in n trials.
.dr_wilson <- function(k, n, conf) {
  z   <- stats::qnorm(1 - (1 - conf) / 2)
  p   <- k / n
  den <- 1 + z^2 / n
  mid <- (p + z^2 / (2 * n)) / den
  hw  <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / den
  data.frame(lower = pmax(mid - hw, 0), upper = pmin(mid + hw, 1))
}

#' Catch per hour: the mean number of fish per haul, zeros included
#'
#' For each group, the number of hauls and the mean number caught per hour,
#' `cpue`, with an interval. Hauls that did not catch the species count as zero.
#'
#' @details
#' **The interval.** `interval` chooses between two:
#'
#' * `"normal"`, the default: `cpue +- z * se`, floored at zero, computed from
#'   counts and sums. Catch per haul is skewed, so at few hauls and for a rare
#'   species the interval is symmetric where the data are not, and its lower
#'   end is often set by the floor rather than by the data.
#' * `"bootstrap"`: the percentile interval of the mean over 2000 resamples of
#'   the hauls in the mean (those with a known rate). It follows the skew, and
#'   its lower end stays above zero where enough hauls caught the species. It
#'   needs each haul's rate in R, so the hauls that caught the species are
#'   collected from the database; those that did not need only to be counted.
#'   Every group is resampled from the same fixed seed, so a group's interval
#'   depends only on its own hauls: not on what else is in the call, nor on
#'   the session's random state, which is left as it was.
#'
#' Both treat the hauls in a group as independent draws, not as the survey's
#' design (strata, rectangles), and neither is reliable at a handful of hauls.
#' With fewer than two hauls in the mean both are `NA`; where none of them
#' caught the species both are zero, unless it was caught in hauls that gave
#' no number (below), when they are `NA` with `cpue`.
#'
#' **Which hauls enter the mean.** A haul enters if its hourly rate is
#' defined, and that is decided by the haul, never by its catch: it needs a
#' positive `HaulDuration`, or `DataType` C, which reports the rate itself
#' (see [dr_add_catch()]). Any other haul with a missing or non-positive
#' duration is left out whether or not it caught the species; `n_hauls` still
#' counts it.
#'
#' **A haul that caught the species but gave no number** (a record with no
#' `TotalNumber`, such as `SpeciesValidity` 5, presence or absence only) is
#' unknown, not zero, and is left out of the mean too. Unlike the hauls above,
#' it is left out because of its catch, so the mean over the rest is too low,
#' and `n_unknown` counts these hauls so that you can see where. Where it holds
#' every haul that caught the species, the mean would be over hauls that did
#' not catch it, which is zero by construction, so `cpue` is `NA` instead: the
#' species was caught, but not counted.
#'
#' BITS's no-oxygen stations (`HaulValidity` N) are recorded as zero catches,
#' towed or not, and count as zeros, as in ICES's BITS index. Filter `data` on
#' `HaulValidity` to leave them out.
#'
#' @inheritParams dr_summarise_occurrence
#' @param interval Which interval: `"normal"` or `"bootstrap"` (see Details).
#'
#' @return A tibble with the grouping columns, `latin`, `n_hauls` (every haul
#'   in the group, including those left out of the mean), `n_unknown` (hauls
#'   that caught the species but gave no number), `cpue` (numbers per hour),
#'   `lower` and `upper`.
#' @seealso [dr_summarise_occurrence()], [dr_add_catch()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS", Quarter == 1L) |>
#'   dr_summarise_cpue("Gadus morhua", Year)
#'
#' # an interval that follows the skew of catch per haul
#' dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS", Quarter == 1L) |>
#'   dr_summarise_cpue("Gadus morhua", Year, interval = "bootstrap")
#' }
dr_summarise_cpue <- function(data, species, ..., conf = 0.95,
                              interval = c("normal", "bootstrap")) {
  .dr_check_conf(conf)
  interval <- rlang::arg_match(interval)
  .dr_require_cols(data, ".id", "dr_summarise_cpue")
  .dr_cpue(.dr_catch(data, .dr_species(species)), ..., conf = conf, interval = interval)
}

.dr_cpue <- function(catch, ..., conf, interval = "normal") {
  grouped <- dplyr::group_by(catch, ..., latin)
  by      <- .dr_group_names(grouped)

  # A haul that caught the species but gave no number (`present`, no rate, on
  # a haul where a rate is defined) is left out of the mean because of its
  # catch. n_unknown counts them; where they are every haul that caught it,
  # the mean over the rest is zero by construction, and is NA instead.
  out <- grouped |>
    dplyr::summarise(n_hauls   = dplyr::n_distinct(.id),
                     n_known   = sum(as.integer(!is.na(n_totalnumber_hour)), na.rm = TRUE),
                     n_unknown = sum(as.integer(present & .rate_ok & is.na(n_totalnumber_hour)),
                                     na.rm = TRUE),
                     n_counted = sum(as.integer(present & !is.na(n_totalnumber_hour)),
                                     na.rm = TRUE),
                     total     = sum(n_totalnumber_hour, na.rm = TRUE),
                     total2    = sum(n_totalnumber_hour^2, na.rm = TRUE),
                     .groups = "drop") |>
    dplyr::collect() |>
    dplyr::mutate(
      n_hauls   = as.numeric(n_hauls),
      n_known   = as.numeric(n_known),
      n_unknown = dplyr::coalesce(as.numeric(n_unknown), 0),
      .uncounted = n_unknown > 0 & dplyr::coalesce(as.numeric(n_counted), 0) == 0,
      total   = dplyr::coalesce(as.numeric(total), 0),
      total2  = dplyr::coalesce(as.numeric(total2), 0),
      cpue    = dplyr::if_else(n_known > 0 & !.uncounted, total / n_known, NA_real_),
      .var    = dplyr::if_else(n_known > 1,
                               pmax(total2 - n_known * cpue^2, 0) / (n_known - 1),
                               NA_real_),
      .z      = stats::qnorm(1 - (1 - conf) / 2),
      .half   = .z * sqrt(.var / n_known),
      lower   = pmax(cpue - .half, 0),
      upper   = cpue + .half,
      n_counted = NULL, total = NULL, total2 = NULL, .var = NULL, .z = NULL, .half = NULL
    )

  if (interval == "bootstrap") {
    # Only the hauls that caught the species are collected: a haul with a known
    # rate of zero is one of the n_known - k zeros the resampling draws.
    nonzero <- grouped |>
      dplyr::ungroup() |>
      dplyr::filter(!is.na(n_totalnumber_hour), n_totalnumber_hour != 0) |>
      dplyr::select(dplyr::all_of(c(by, "latin")), .rate = "n_totalnumber_hour") |>
      dplyr::collect()
    ci <- .dr_boot_cpue(out[c(by, "latin", "n_known")], nonzero, c(by, "latin"), conf)
    out$lower <- dplyr::if_else(out$.uncounted, NA_real_, ci$lower)
    out$upper <- dplyr::if_else(out$.uncounted, NA_real_, ci$upper)
  }

  out <- out |>
    dplyr::mutate(n_known = NULL, .uncounted = NULL) |>
    dplyr::relocate(n_unknown, .after = n_hauls) |>
    dplyr::arrange(dplyr::across(dplyr::all_of(c(by, "latin"))))

  .dr_new_summary(out, "cpue", by)
}

# The percentile bootstrap of each group's mean rate, from its n_known hauls of
# which only the non-zero rates are passed. A resample of n hauls from n with k
# non-zero draws its number of non-zero hauls from Binomial(n, k/n) and that
# many rates from the k, which is the plain bootstrap exactly, at a cost of
# reps x k rather than reps x n. Each group is resampled from the same fixed
# seed, after sorting its rates, so its interval depends only on its own hauls;
# the session's random state is restored afterwards.
.dr_boot_cpue <- function(keys, nonzero, cols, conf, reps = 2000L, seed = 1L) {
  rates <- nonzero |>
    dplyr::group_by(dplyr::across(dplyr::all_of(cols))) |>
    dplyr::summarise(.rates = list(sort(.rate)), .groups = "drop")
  keys <- dplyr::left_join(keys, rates, by = cols, na_matches = "na")

  ci <- withr::with_preserve_seed(
    vapply(seq_len(nrow(keys)), function(i) {
      .dr_boot_mean(keys$.rates[[i]], keys$n_known[[i]], conf, reps, seed)
    }, numeric(2))
  )
  data.frame(lower = ci[1, ], upper = ci[2, ])
}

.dr_boot_mean <- function(rates, n, conf, reps, seed) {
  if (is.na(n) || n < 2) return(c(NA_real_, NA_real_))
  k <- length(rates)
  if (k == 0L) return(c(0, 0))
  set.seed(seed, kind = "Mersenne-Twister", normal.kind = "Inversion",
           sample.kind = "Rejection")
  m   <- stats::rbinom(reps, n, min(k / n, 1))
  cs  <- c(0, cumsum(rates[sample.int(k, sum(m), replace = TRUE)]))
  end <- cumsum(m)
  sums <- cs[end + 1L] - cs[c(0L, end[-reps]) + 1L]
  stats::quantile(sums / n, c((1 - conf) / 2, (1 + conf) / 2), names = FALSE)
}

#' Numbers at length: the mean number per haul in each length class
#'
#' For each group and length class, the mean number per hour among the hauls
#' in the group, with hauls that caught none at that length counted as zero.
#' This is the length-frequency figure, per haul.
#'
#' @details
#' `length_cm` is the **lower boundary** of a length class in whole
#' centimetres (10 means 10 to 11 cm), as ICES defines `LengthClass`, so a
#' bar drawn at it starts where the class starts. Surveys that record finer
#' classes (half centimetres, millimetres) are merged to whole centimetres, so
#' they can be compared. Length classes with no fish in a group have no
#' row. Numbers come from [dr_hl_length()]'s published table, `HL_length`.
#'
#' **Which hauls enter the mean.** A haul enters if a rate at length is
#' defined on it, and that is decided by the haul, never by its catch:
#' `DataType` C reports the rate itself, and R, P and S give one with a
#' positive `HaulDuration`. Any other haul is left out whether or not it
#' caught the species; `n_hauls` still counts it. A haul that caught the
#' species but has no rate at any of its lengths is unknown for that species,
#' not zero: it was counted but not measured (`SpeciesValidity` 4 to 7), or
#' its `SubsamplingFactor` was never submitted. It is left out of that
#' species' mean, as a haul that gave no number is in [dr_summarise_cpue()],
#' and `n_unknown` counts these hauls: left out because of their catch, they
#' make the mean over the rest too low. Where they are every haul that caught
#' the species, there are no lengths, and so no rows.
#' BITS's no-oxygen stations (`HaulValidity` N) count as zeros, as in
#' [dr_summarise_cpue()].
#'
#' **Classes wider than a centimetre.** Some countries recorded some species in
#' 5 cm classes in some years. By default (`coarse = "keep"`) such a class stays
#' at its lower boundary, so where other countries in the same group record
#' 1 cm classes, every fifth class carries the coarse totals: a comb that is
#' the recording, not the fish. `coarse = "spread"` divides each coarse class's
#' numbers evenly over the 1 cm classes it covers, which assumes the fish are
#' spread evenly within it. That is an assumption made for display, not a
#' measurement, and the result says where it was made: a column,
#' `share_spread`, gives the share of each row's `n_hour` that came from a
#' spread class (0 where all of it was measured at 1 cm or finer), and
#' [ggplot2::autoplot()] notes it in a caption. Totals per group do not change.
#' Work that depends on the lengths themselves, such as growth, should treat
#' the coarse classes on their own terms; [dr_hl_collapse()] refuses to merge
#' classes of different widths.
#'
#' @inheritParams dr_summarise_occurrence
#' @param coarse What to do with length classes wider than 1 cm: `"keep"`
#'   them at their lower boundary, or `"spread"` their numbers evenly over the
#'   1 cm classes they cover (see Details).
#'
#' @return A tibble with the grouping columns, `latin`, `length_cm`, `n_hauls`
#'   (the hauls in the group, including any left out of the mean),
#'   `n_unknown` (hauls that caught the species but have no rated lengths) and
#'   `n_hour` (mean number per hour per haul); with `coarse = "spread"`, also
#'   `share_spread`.
#' @seealso [dr_summarise_cpue()].
#' @export
#'
#' @examples
#' \dontrun{
#' dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS", Quarter == 1L, Year > 2015) |>
#'   dr_summarise_length("Gadus morhua", Year)
#'
#' # the years when some countries measured cod in 5 cm classes
#' dr_con("HH") |>
#'   dplyr::filter(Survey == "NS-IBTS", Quarter == 1L, Year %in% 1975:1980) |>
#'   dr_summarise_length("Gadus morhua", Year, coarse = "spread")
#' }
dr_summarise_length <- function(data, species, ..., coarse = c("keep", "spread")) {
  coarse <- rlang::arg_match(coarse)
  .dr_require_cols(data, ".id", "dr_summarise_length")
  .dr_length(data, .dr_species(species), dr_con("HL_length"), ..., coarse = coarse)
}

.dr_length <- function(data, species_tbl, hl_length, ..., hh = dr_con("HH"),
                       hl_summary = dr_con("HL_summary"), coarse = "keep") {
  lazy   <- inherits(data, "tbl_lazy")
  spread <- coarse == "spread"

  # the grouping columns, worked out once per haul
  keys <- dplyr::transmute(data, .id, ...)
  by   <- setdiff(colnames(keys), ".id")

  # Whether a rate at length is defined on a haul, by HL_length's own rule:
  # DataType C reports one; R, P and S give one with a positive duration to
  # divide by. Read from HH by .id, as .dr_catch() does. Decided by the haul,
  # never by its catch: a haul that cannot have a rate is left out of the mean
  # whether or not it caught the species, instead of counting as zero where it
  # did. n_hauls still counts it, as in dr_summarise_cpue().
  haul_type <- hh |>
    dplyr::select(".id", .DataType = "DataType", .HaulDuration = "HaulDuration")
  if (!lazy) {
    haul_type <- haul_type |>
      dplyr::semi_join(dplyr::select(keys, ".id"), by = ".id", copy = TRUE) |>
      dplyr::collect()
  }
  keys <- keys |>
    dplyr::left_join(haul_type, by = ".id") |>
    dplyr::mutate(.rate_ok = dplyr::coalesce(.DataType == "C", FALSE) |
                    (dplyr::coalesce(.DataType %in% c("R", "P", "S"), FALSE) &
                       dplyr::coalesce(.HaulDuration > 0, FALSE))) |>
    dplyr::select(-dplyr::all_of(c(".DataType", ".HaulDuration")))

  hauls <- keys |>
    dplyr::group_by(dplyr::across(dplyr::all_of(by))) |>
    dplyr::summarise(n_hauls = dplyr::n_distinct(.id),
                     n_known = sum(as.integer(.rate_ok), na.rm = TRUE),
                     .groups = "drop") |>
    dplyr::collect()
  keys <- keys |>
    dplyr::filter(.rate_ok) |>
    dplyr::select(-".rate_ok")

  measured <- hl_length |>
    dplyr::semi_join(species_tbl, by = "Valid_Aphia", copy = TRUE) |>
    # only what is needed: HL_length has its own Year, Survey and Quarter,
    # which would collide with the grouping columns taken from the hauls
    dplyr::select(dplyr::all_of(c(".id", "latin", "length_cm", "n_hour",
                                  if (spread) "accuracy"))) |>
    # whole centimetres: a survey that records half-centimetre or millimetre
    # classes would otherwise draw a comb next to one that records 1 cm
    dplyr::mutate(length_cm = floor(length_cm)) |>
    dplyr::inner_join(keys, by = ".id", copy = TRUE)
  if (spread) {
    # the width of a class wider than 1 cm; finer classes are merged above
    measured <- measured |>
      dplyr::mutate(.width = dplyr::if_else(dplyr::coalesce(accuracy, 1) > 1,
                                            accuracy, 1)) |>
      dplyr::select(-"accuracy")
  }

  # A haul that caught the species but has no rate at any of its lengths is
  # unknown for that species, not zero: counted but never measured (it has a
  # record in HL_summary and no length rows), or measured with no
  # SubsamplingFactor (length rows, none rated). It leaves that species' mean,
  # as a haul that gave no number leaves dr_summarise_cpue()'s.
  caught <- hl_summary |>
    dplyr::semi_join(species_tbl, by = "Valid_Aphia", copy = TRUE) |>
    dplyr::distinct(.id, Valid_Aphia) |>
    dplyr::inner_join(dplyr::select(species_tbl, "Valid_Aphia", "latin"),
                      by = "Valid_Aphia", copy = TRUE) |>
    dplyr::select(".id", "latin") |>
    dplyr::inner_join(keys, by = ".id", copy = TRUE)
  rated <- measured |>
    dplyr::filter(!is.na(n_hour)) |>
    dplyr::distinct(.id, latin)
  cols <- c(".id", "latin", by)
  unknown <- dplyr::union(dplyr::select(caught, dplyr::all_of(cols)),
                          dplyr::select(measured, dplyr::all_of(cols))) |>
    dplyr::anti_join(rated, by = c(".id", "latin")) |>
    dplyr::group_by(dplyr::across(dplyr::all_of(by)), latin) |>
    dplyr::summarise(n_unknown = dplyr::n(), .groups = "drop") |>
    dplyr::collect()

  # Only rated lengths: a length class seen only where the rate is unknown has
  # no known fish, and so no row.
  lengths <- measured |>
    dplyr::filter(!is.na(n_hour)) |>
    dplyr::group_by(dplyr::across(dplyr::all_of(by)), latin, length_cm,
                    dplyr::across(dplyr::any_of(".width"))) |>
    dplyr::summarise(total = sum(n_hour, na.rm = TRUE), .groups = "drop") |>
    dplyr::collect()
  if (spread) lengths <- .dr_spread_classes(lengths, c(by, "latin"))

  out <- lengths |>
    dplyr::inner_join(hauls, by = by) |>
    dplyr::left_join(unknown, by = c(by, "latin")) |>
    dplyr::mutate(n_hauls   = as.numeric(n_hauls),
                  n_unknown = dplyr::coalesce(as.numeric(n_unknown), 0),
                  n_hour  = dplyr::coalesce(as.numeric(total), 0) /
                    (as.numeric(n_known) - n_unknown),
                  share_spread = if (spread) {
                    dplyr::if_else(total > 0, .spread / total, NA_real_)
                  },
                  total   = NULL, n_known = NULL, .spread = NULL) |>
    dplyr::relocate(n_hauls, n_unknown, .before = n_hour) |>
    dplyr::arrange(dplyr::across(dplyr::all_of(c(by, "latin", "length_cm"))))

  .dr_new_summary(out, "length", by)
}

# Spread each class wider than 1 cm evenly over the 1 cm classes it covers, on
# the collected sums: spreading is linear, so doing it after summing per class
# and width gives what spreading every record would, and the database still
# does nothing but sum. `.spread` keeps the part of each 1 cm class that came
# from a spread class.
.dr_spread_classes <- function(lengths, cols) {
  w   <- as.integer(round(lengths$.width))
  x   <- lengths[rep(seq_len(nrow(lengths)), w), , drop = FALSE]
  w_x <- rep(w, w)
  x$length_cm <- x$length_cm + (sequence(w) - 1)
  x$total     <- x$total / w_x
  x$.spread   <- ifelse(w_x > 1L, x$total, 0)
  x |>
    dplyr::group_by(dplyr::across(dplyr::all_of(c(cols, "length_cm")))) |>
    dplyr::summarise(total = sum(total), .spread = sum(.spread), .groups = "drop")
}
