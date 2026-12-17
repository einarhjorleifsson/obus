# The four summaries. Offline: the statistics are tested on the synthetic catch
# of helper-catch.R; an online block compares them with a hand-built route
# through the published tables.

catch <- function() .dr_catch(hauls(), species(), source = catch_source(), hh = hh_source())

# Alpha: 2000 -> h1, h2 caught of 3 hauls; 2001 -> h4 of 3.
# Beta : 2000 -> none of 3;                2001 -> h5 of 3.

test_that("occurrence counts hauls and hauls with the species, per group", {
  x <- .dr_occurrence(catch(), Year, conf = 0.95)
  a <- x[x$latin == "Alpha alpha", ]
  expect_equal(a$n_hauls, c(3, 3))
  expect_equal(a$n_present, c(2, 1))
  expect_equal(a$p, c(2 / 3, 1 / 3))
  b <- x[x$latin == "Beta beta", ]
  expect_equal(b$n_present, c(0, 1))
  expect_equal(b$p, c(0, 1 / 3))
})

test_that("a share of zero keeps a sensible interval", {
  x <- .dr_occurrence(catch(), Year, conf = 0.95)
  b <- x[x$latin == "Beta beta" & x$Year == 2000, ]
  expect_equal(b$lower, 0)
  expect_gt(b$upper, 0)
  expect_true(all(x$lower <= x$p & x$p <= x$upper))
})

test_that("the Wilson interval matches its textbook values", {
  w <- .dr_wilson(c(0, 5), c(10, 10), 0.95)
  expect_equal(w$lower, c(0, 0.2366), tolerance = 1e-3)
  expect_equal(w$upper, c(0.2775, 0.7634), tolerance = 1e-3)
  # a wider level gives a wider interval
  expect_gt(.dr_wilson(5, 10, 0.99)$upper, .dr_wilson(5, 10, 0.90)$upper)
})

test_that("cpue is the mean per haul, zeros included, over hauls with a known rate", {
  x <- .dr_cpue(catch(), Year, conf = 0.95)
  a <- x[x$latin == "Alpha alpha", ]
  # 2000: rates 10, NA, 0 -> the unknown haul is left out, not counted as zero,
  # and counted in n_unknown
  expect_equal(a$cpue[a$Year == 2000], 5)
  expect_equal(a$n_hauls[a$Year == 2000], 3)
  expect_equal(a$n_unknown, c(1, 0))
  expect_equal(names(x), c("Year", "latin", "n_hauls", "n_unknown", "cpue", "lower", "upper"))
  # 2001: 8, 0, 0
  expect_equal(a$cpue[a$Year == 2001], 8 / 3)
  expect_true(all(x$lower >= 0))
  expect_true(all(x$lower <= x$cpue & x$cpue <= x$upper, na.rm = TRUE))
})

test_that("whether a haul enters the cpue mean does not depend on its catch", {
  # d1 an ordinary haul; d2 and d3 have no duration, one with the species and
  # one without; d4 and d5 report rates (DataType C) with no duration
  hauls <- data.frame(.id = paste0("d", 1:5), Year = 2000L, stringsAsFactors = FALSE)
  hh <- data.frame(.id = hauls$.id, DataType = c("R", "R", "R", "C", "C"),
                   HaulDuration = c(30L, 0L, 0L, 0L, NA), stringsAsFactors = FALSE)
  src <- data.frame(.id = c("d1", "d2", "d5"), Valid_Aphia = 1L, SpeciesValidity = "1",
                    n_totalnumber = c(3, 2, NA), n_totalnumber_hour = c(6, NA, 4),
                    n_haul = c(3, 2, NA), w_haul = c(30, 20, NA), w_hour = c(60, NA, 40),
                    stringsAsFactors = FALSE)
  check <- function(ct) {
    x <- .dr_cpue(ct, Year, conf = 0.95)
    # d2 and d3 are both left out; d4 is a zero rate, as C reports one. d2
    # caught it but is left out by its own missing duration, not its catch, so
    # it is not one of n_unknown
    expect_equal(x$cpue, (6 + 0 + 4) / 3)
    expect_equal(x$n_hauls, 5)
    expect_equal(x$n_unknown, 0)
    o <- .dr_occurrence(ct, Year, conf = 0.95)
    expect_equal(c(o$n_hauls, o$n_present), c(5, 3))
  }
  sp <- species()[1, ]
  check(.dr_catch(hauls, sp, source = src, hh = hh))

  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  check(.dr_catch(dplyr::copy_to(con, hauls, "hauls"), dplyr::copy_to(con, sp, "species"),
                  source = dplyr::copy_to(con, src, "catch"),
                  hh = dplyr::copy_to(con, hh, "hh")))
})

test_that("a species never caught has cpue 0 and no spread", {
  x <- .dr_cpue(catch(), Year, conf = 0.95)
  b <- x[x$latin == "Beta beta" & x$Year == 2000, ]
  expect_equal(b$cpue, 0)
  expect_equal(c(b$lower, b$upper), c(0, 0))
})

test_that("a species caught only in hauls that gave no number has no cpue", {
  # g1 and g2 caught Alpha with no number (presence only); g3 and g4 caught
  # nothing. In 2001, g5 gave a number, g6 none, g7 caught nothing.
  hauls <- data.frame(.id = paste0("g", 1:7), Year = c(rep(2000L, 4), rep(2001L, 3)),
                      stringsAsFactors = FALSE)
  hh <- data.frame(.id = hauls$.id, DataType = "R", HaulDuration = 30L,
                   stringsAsFactors = FALSE)
  src <- data.frame(.id = c("g1", "g2", "g5", "g6"), Valid_Aphia = 1L, SpeciesValidity = "5",
                    n_totalnumber = c(NA, NA, 3, NA), n_totalnumber_hour = c(NA, NA, 6, NA),
                    n_haul = NA_real_, w_haul = NA_real_, w_hour = NA_real_,
                    stringsAsFactors = FALSE)
  sp <- species()[1, ]
  check <- function(ct) {
    for (iv in c("normal", "bootstrap")) {
      x <- as.data.frame(.dr_cpue(ct, Year, conf = 0.95, interval = iv))
      # 2000: the mean over g3 and g4 would be 0 by construction: NA instead
      expect_equal(x$n_hauls, c(4, 3))
      expect_equal(x$n_unknown, c(2, 1))
      expect_true(is.na(x$cpue[1]) && is.na(x$lower[1]) && is.na(x$upper[1]), info = iv)
      # 2001: g6 leaves the mean, which is over g5 and g7
      expect_equal(x$cpue[2], 3, info = iv)
    }
    # occurrence still counts them
    o <- .dr_occurrence(ct, Year, conf = 0.95)
    expect_equal(o$n_present, c(2, 2))
  }
  check(.dr_catch(hauls, sp, source = src, hh = hh))

  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  check(.dr_catch(dplyr::copy_to(con, hauls, "hauls"), dplyr::copy_to(con, sp, "species"),
                  source = dplyr::copy_to(con, src, "catch"),
                  hh = dplyr::copy_to(con, hh, "hh")))
})

test_that("the grouping columns come back in the order they were written", {
  x <- .dr_occurrence(catch(), Survey, Year, conf = 0.95)
  expect_equal(attr(x, "by"), c("Survey", "Year"))
  expect_equal(names(x)[1:2], c("Survey", "Year"))
  expect_equal(names(x), c("Survey", "Year", "latin", "n_hauls", "n_present", "p",
                           "lower", "upper"))
})

test_that("a grouping expression works, as in dplyr::count()", {
  x <- .dr_occurrence(catch(), period = Year >= 2001, conf = 0.95)
  expect_equal(attr(x, "by"), "period")
  expect_equal(sort(unique(x$period)), c(FALSE, TRUE))
})

test_that("no grouping column gives one row per species", {
  x <- .dr_occurrence(catch(), conf = 0.95)
  expect_equal(nrow(x), 2)
  expect_equal(attr(x, "by"), character())
})

test_that("a summary carries its class, statistic and grouping", {
  x <- .dr_occurrence(catch(), Year, conf = 0.95)
  expect_s3_class(x, c("dr_summary_occurrence", "dr_summary", "tbl_df"))
  expect_equal(attr(x, "statistic"), "occurrence")
  expect_equal(attr(.dr_cpue(catch(), Year, conf = 0.95), "statistic"), "cpue")
})

test_that("hauls are counted once each, whatever the table has rows for", {
  x <- dr_summarise_hauls(hauls(), Year)
  expect_equal(x$n_hauls, c(3, 3))
  # a hauls x species table must not double the count
  y <- dr_summarise_hauls(catch(), Year)
  expect_equal(y$n_hauls, c(3, 3))
  expect_equal(attr(x, "statistic"), "hauls")
})

test_that("conf is checked", {
  expect_error(dr_summarise_occurrence(hauls(), "Alpha alpha", conf = 1.5), "conf")
  expect_error(dr_summarise_cpue(hauls(), "Alpha alpha", conf = 0), "conf")
  expect_error(dr_summarise_hauls(data.frame(x = 1)), "\\.id")
})

hl_length <- function() {
  data.frame(
    .id = c("h1", "h1", "h4", "h5"), latin = c("Alpha alpha", "Alpha alpha", "Alpha alpha", "Beta beta"),
    Valid_Aphia = c(1L, 1L, 1L, 2L),
    length_cm = c(10.0, 10.5, 10.0, 20.0), n_hour = c(4, 2, 6, 9),
    stringsAsFactors = FALSE
  )
}

test_that("numbers at length merge fine classes to whole centimetres and divide by hauls", {
  sp <- species()[species()$latin == "Alpha alpha", ]
  x <- .dr_length(hauls(), sp, hl_length(), Year, hh = hh_source(),
                  hl_summary = catch_source())
  # 2000: 10.0 and 10.5 both fall in the 10 cm class. h2 caught Alpha but has
  # no lengths, so it leaves the mean: (4 + 2) / 2 hauls. 2001: 6 / 3.
  expect_equal(x$length_cm, c(10, 10))
  expect_equal(x$n_hour, c(3, 2))
  expect_equal(x$n_hauls, c(3, 3))
  expect_equal(x$n_unknown, c(1, 0))
  expect_equal(attr(x, "statistic"), "length")
})

test_that("whether a haul enters numbers at length does not depend on its catch", {
  # d1 an ordinary haul; d2 and d3 have no duration, one with the species and
  # one without; d4 and d5 report rates (DataType C) with no duration; d6 has a
  # duration but no DataType to say how its lengths were recorded
  hauls <- data.frame(.id = paste0("d", 1:6), Year = 2000L, stringsAsFactors = FALSE)
  hh <- data.frame(.id = hauls$.id, DataType = c("R", "R", "R", "C", "C", "-9"),
                   HaulDuration = c(30L, 0L, 0L, 0L, NA, 30L), stringsAsFactors = FALSE)
  hl <- data.frame(.id = c("d1", "d2", "d5"), latin = "Alpha alpha", Valid_Aphia = 1L,
                   length_cm = 10, n_hour = c(6, NA, 4), stringsAsFactors = FALSE)
  sp <- species()[1, ]
  check <- function(x) {
    # d2, d3 and d6 are left out; d4 is a zero
    expect_equal(x$n_hour, (6 + 0 + 4) / 3)
    expect_equal(x$n_hauls, 6)
  }
  check(.dr_length(hauls, sp, hl, Year, hh = hh, hl_summary = summary_of(hl)))

  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  check(.dr_length(dplyr::copy_to(con, hauls, "hauls"), sp, dplyr::copy_to(con, hl, "hl"),
                   Year, hh = dplyr::copy_to(con, hh, "hh"),
                   hl_summary = dplyr::copy_to(con, summary_of(hl), "smry")))
})

test_that("a species caught with no rate at any length leaves that species' mean", {
  # e2 caught Alpha but has no rate at any length (no SubsamplingFactor); e1
  # has one rated and one unrated class; Beta is caught in e3 only
  hauls <- data.frame(.id = paste0("e", 1:4), Year = 2000L, stringsAsFactors = FALSE)
  hh <- data.frame(.id = hauls$.id, DataType = "R", HaulDuration = 30L,
                   stringsAsFactors = FALSE)
  hl <- data.frame(.id = c("e1", "e1", "e2", "e2", "e3"),
                   latin = c(rep("Alpha alpha", 4), "Beta beta"),
                   Valid_Aphia = c(1L, 1L, 1L, 1L, 2L),
                   length_cm = c(10, 11, 10, 12, 10), n_hour = c(6, NA, NA, NA, 3),
                   stringsAsFactors = FALSE)
  check <- function(x) {
    x <- as.data.frame(x)
    a <- x[x$latin == "Alpha alpha", ]
    # e2 leaves Alpha's mean: 6 / 3 hauls; e1 still counts; the 11 and 12 cm
    # classes have no rated fish and no row
    expect_equal(a$length_cm, 10)
    expect_equal(a$n_hour, 6 / 3)
    b <- x[x$latin == "Beta beta", ]
    # e2 is a zero for Beta, which it did not catch
    expect_equal(b$n_hour, 3 / 4)
    expect_equal(x$n_hauls, c(4, 4))
    expect_equal(x$n_unknown, c(1, 0))
  }
  check(.dr_length(hauls, species(), hl, Year, hh = hh, hl_summary = summary_of(hl)))

  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  check(.dr_length(dplyr::copy_to(con, hauls, "hauls"), species(), dplyr::copy_to(con, hl, "hl"),
                   Year, hh = dplyr::copy_to(con, hh, "hh"),
                   hl_summary = dplyr::copy_to(con, summary_of(hl), "smry")))
})

test_that("a haul that caught the species but has no lengths leaves the length mean", {
  # f1 measured Alpha; f2 counted it but has no length rows (a record in
  # HL_summary only); f3 caught nothing; f4 has no duration, so it is left out
  # by itself whether or not it caught anything
  hauls <- data.frame(.id = paste0("f", 1:4), Year = 2000L, stringsAsFactors = FALSE)
  hh <- data.frame(.id = hauls$.id, DataType = "R", HaulDuration = c(30L, 30L, 30L, 0L),
                   stringsAsFactors = FALSE)
  hl <- data.frame(.id = "f1", latin = "Alpha alpha", Valid_Aphia = 1L,
                   length_cm = 10, n_hour = 6, stringsAsFactors = FALSE)
  smry <- data.frame(.id = c("f1", "f2", "f4"), Valid_Aphia = 1L, stringsAsFactors = FALSE)
  sp <- species()[1, ]
  check <- function(x) {
    # f2 leaves the mean and is counted; f4 leaves it and is not
    expect_equal(x$n_hour, 6 / 2)
    expect_equal(x$n_hauls, 4)
    expect_equal(x$n_unknown, 1)
  }
  check(.dr_length(hauls, sp, hl, Year, hh = hh, hl_summary = smry))

  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  check(.dr_length(dplyr::copy_to(con, hauls, "hauls"), sp, dplyr::copy_to(con, hl, "hl"),
                   Year, hh = dplyr::copy_to(con, hh, "hh"),
                   hl_summary = dplyr::copy_to(con, smry, "smry")))
})

test_that("lazy and in-memory hauls give the same numbers at length", {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  sp <- species()[species()$latin == "Alpha alpha", ]
  lz <- .dr_length(dplyr::copy_to(con, hauls(), "hauls"), sp,
                   dplyr::copy_to(con, hl_length(), "hl"), Year,
                   hh = dplyr::copy_to(con, hh_source(), "hh"),
                   hl_summary = dplyr::copy_to(con, catch_source(), "smry"))
  eg <- .dr_length(hauls(), sp, hl_length(), Year, hh = hh_source(),
                   hl_summary = catch_source())
  expect_equal(as.data.frame(lz), as.data.frame(eg), ignore_attr = TRUE)
})

test_that("lazy and in-memory catch give the same occurrence and cpue", {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  lz_catch <- .dr_catch(dplyr::copy_to(con, hauls(), "hauls"),
                        dplyr::copy_to(con, species(), "species"),
                        source = dplyr::copy_to(con, catch_source(), "catch"),
                        hh = dplyr::copy_to(con, hh_source(), "hh"))
  expect_equal(as.data.frame(.dr_occurrence(lz_catch, Year, conf = 0.95)),
               as.data.frame(.dr_occurrence(catch(), Year, conf = 0.95)),
               ignore_attr = TRUE)
  expect_equal(as.data.frame(.dr_cpue(lz_catch, Year, conf = 0.95)),
               as.data.frame(.dr_cpue(catch(), Year, conf = 0.95)),
               ignore_attr = TRUE)
})

# ---- against the published tables ------------------------------------------------------
test_that("occurrence and cpue agree with a hand-built route through HL_summary", {
  skip_on_cran()
  skip_if_offline()

  hh <- dr_con("HH") |>
    dplyr::filter(Survey == "NS-IBTS", Quarter == 1L, Year %in% 2018:2020,
                  HaulValidity != "I")
  aphia <- dplyr::pull(dplyr::filter(dr_con("species"), latin == "Raja clavata"), Valid_Aphia)

  # by hand: hauls with a record, and the hourly rate summed over a haul's records
  per_haul <- dr_con("HL_summary") |>
    dplyr::filter(Valid_Aphia == !!aphia) |>
    dplyr::group_by(.id) |>
    dplyr::summarise(rate = sum(n_totalnumber_hour, na.rm = TRUE), .groups = "drop")
  by_hand <- hh |>
    dplyr::left_join(per_haul, by = ".id") |>
    dplyr::group_by(Year) |>
    dplyr::summarise(n_hauls = dplyr::n(),
                     n_present = sum(as.integer(!is.na(rate)), na.rm = TRUE),
                     mean_rate = mean(dplyr::coalesce(rate, 0), na.rm = TRUE)) |>
    dplyr::collect() |>
    dplyr::arrange(Year)

  occ <- dr_summarise_occurrence(hh, "Raja clavata", Year)
  expect_equal(occ$n_hauls, by_hand$n_hauls)
  expect_equal(occ$n_present, by_hand$n_present)

  cpue <- dr_summarise_cpue(hh, "Raja clavata", Year)
  expect_equal(cpue$cpue, by_hand$mean_rate, tolerance = 1e-8)

  # the same call on hauls already in memory gives the same numbers
  occ_e <- dr_summarise_occurrence(dplyr::collect(hh), "Raja clavata", Year)
  expect_equal(as.data.frame(occ_e), as.data.frame(occ), ignore_attr = TRUE)
})

# ---- the bootstrap interval ------------------------------------------------------------

# A catch table as .dr_cpue() reads it: one row per haul and species.
rates <- function(year, rate, id = paste0(year, "-", seq_along(rate))) {
  data.frame(.id = id, Year = year, latin = "Alpha alpha",
             n_totalnumber_hour = rate, present = !is.na(rate) & rate != 0,
             .rate_ok = TRUE, stringsAsFactors = FALSE)
}

test_that("the bootstrap resamples every haul in the mean, zeros included", {
  # two hauls, 0 and 10: resampled means 0, 5 and 10, a quarter at each end
  x <- .dr_cpue(rates(1L, c(0, 10)), Year, conf = 0.95, interval = "bootstrap")
  expect_equal(c(x$lower, x$upper), c(0, 10))
  # three hauls, 0, 0 and 9: a mean of 9 has chance 1/27, beyond the 97.5% point
  y <- .dr_cpue(rates(1L, c(0, 0, 9)), Year, conf = 0.95, interval = "bootstrap")
  expect_equal(c(y$lower, y$upper), c(0, 9))
  expect_equal(y$cpue, 3)
})

test_that("the bootstrap gives NA below two hauls and zero where none caught it", {
  x <- .dr_cpue(rbind(rates(1L, 7), rates(2L, c(0, 0, 0))), Year,
                conf = 0.95, interval = "bootstrap")
  expect_equal(x$lower, c(NA, 0))
  expect_equal(x$upper, c(NA, 0))
  # the normal interval says the same
  n <- .dr_cpue(rbind(rates(1L, 7), rates(2L, c(0, 0, 0))), Year, conf = 0.95)
  expect_equal(n$lower, x$lower)
  expect_equal(n$upper, x$upper)
})

test_that("the bootstrap is the same every time and leaves the random state alone", {
  ct <- rbind(rates(1L, c(0, 3, 0, 12, 1, 0, 40)), rates(2L, c(5, 0, 0, 2)))
  set.seed(42)
  before <- stats::runif(1)
  set.seed(42)
  kinds <- RNGkind()
  a <- .dr_cpue(ct, Year, conf = 0.95, interval = "bootstrap")
  expect_identical(stats::runif(1), before)
  expect_identical(RNGkind(), kinds)
  b <- .dr_cpue(ct, Year, conf = 0.95, interval = "bootstrap")
  expect_identical(a, b)
  expect_true(all(a$lower >= 0))
  expect_true(all(a$lower <= a$cpue & a$cpue <= a$upper))
})

test_that("a group's bootstrap interval does not depend on the other groups", {
  y1 <- rates(1L, c(0, 3, 0, 12, 1, 0, 40))
  both  <- .dr_cpue(rbind(y1, rates(2L, c(5, 0, 0, 2))), Year, conf = 0.95,
                    interval = "bootstrap")
  alone <- .dr_cpue(y1, Year, conf = 0.95, interval = "bootstrap")
  # rows in another order give the same interval: the rates are sorted first
  shuffled <- .dr_cpue(y1[c(7, 2, 5, 1, 3, 6, 4), ], Year, conf = 0.95,
                       interval = "bootstrap")
  expect_equal(both[both$Year == 1L, c("lower", "upper")], alone[c("lower", "upper")])
  expect_equal(shuffled[c("lower", "upper")], alone[c("lower", "upper")])
})

test_that("the bootstrap gives the same interval lazy and in memory", {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  lz_catch <- .dr_catch(dplyr::copy_to(con, hauls(), "hauls"),
                        dplyr::copy_to(con, species(), "species"),
                        source = dplyr::copy_to(con, catch_source(), "catch"),
                        hh = dplyr::copy_to(con, hh_source(), "hh"))
  expect_equal(as.data.frame(.dr_cpue(lz_catch, Year, conf = 0.95, interval = "bootstrap")),
               as.data.frame(.dr_cpue(catch(), Year, conf = 0.95, interval = "bootstrap")),
               ignore_attr = TRUE)
})

test_that("interval is checked", {
  expect_error(dr_summarise_cpue(hauls(), "Alpha alpha", interval = "jackknife"),
               "interval")
})

# ---- classes wider than 1 cm -----------------------------------------------------------

# h1 has a 5 cm class at 10 (10 fish an hour) and a 1 cm class at 12 (3); h2 a
# 1 cm class at 10 (4); h4, in 2001, a 1 cm class at 15 (6).
hl_coarse <- function() {
  data.frame(.id = c("h1", "h1", "h2", "h4"), latin = "Alpha alpha", Valid_Aphia = 1L,
             length_cm = c(10, 12, 10, 15), accuracy = c(5, 1, 1, 1),
             n_hour = c(10, 3, 4, 6), stringsAsFactors = FALSE)
}

test_that("coarse = 'keep' leaves a 5 cm class at its lower boundary", {
  sp <- species()[species()$latin == "Alpha alpha", ]
  x <- .dr_length(hauls(), sp, hl_coarse(), Year, hh = hh_source(),
                  hl_summary = summary_of(hl_coarse()))
  expect_equal(x$length_cm[x$Year == 2000L], c(10, 12))
  expect_equal(x$n_hour[x$Year == 2000L], c(14, 3) / 3)
  expect_false("share_spread" %in% names(x))
})

test_that("coarse = 'spread' spreads a 5 cm class evenly and says how much it spread", {
  sp <- species()[species()$latin == "Alpha alpha", ]
  keep   <- .dr_length(hauls(), sp, hl_coarse(), Year, hh = hh_source(),
                       hl_summary = summary_of(hl_coarse()))
  spread <- .dr_length(hauls(), sp, hl_coarse(), Year, hh = hh_source(),
                       hl_summary = summary_of(hl_coarse()), coarse = "spread")
  y <- spread[spread$Year == 2000L, ]
  expect_equal(y$length_cm, 10:14)
  expect_equal(y$n_hour, c(6, 2, 5, 2, 2) / 3)
  expect_equal(y$share_spread, c(1 / 3, 1, 2 / 5, 1, 1))
  expect_equal(spread$share_spread[spread$Year == 2001L], 0)
  # the totals per group do not move
  expect_equal(tapply(spread$n_hour, spread$Year, sum), tapply(keep$n_hour, keep$Year, sum))
  expect_equal(unique(spread$n_hauls), 3)
})

test_that("spreading gives the same numbers lazy and in memory", {
  skip_if_not_installed("duckdb")
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  sp <- species()[species()$latin == "Alpha alpha", ]
  lz <- .dr_length(dplyr::copy_to(con, hauls(), "hauls"), sp,
                   dplyr::copy_to(con, hl_coarse(), "hl"), Year,
                   hh = dplyr::copy_to(con, hh_source(), "hh"),
                   hl_summary = dplyr::copy_to(con, summary_of(hl_coarse()), "smry"),
                   coarse = "spread")
  eg <- .dr_length(hauls(), sp, hl_coarse(), Year, hh = hh_source(),
                   hl_summary = summary_of(hl_coarse()), coarse = "spread")
  expect_equal(as.data.frame(lz), as.data.frame(eg), ignore_attr = TRUE)
})

test_that("coarse is checked", {
  expect_error(dr_summarise_length(hauls(), "Alpha alpha", coarse = "smooth"), "coarse")
})
