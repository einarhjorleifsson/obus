# The checks and their summary, on synthetic tables, eager and lazy. Offline:
# dr_check_weights()'s three tables are injected through .dr_check_weights().

chk_hauls <- function() {
  data.frame(
    .id     = c("h1", "h2", "h3", "h4"),
    Survey  = "S",
    Year    = c(2000L, 2000L, 2001L, 2001L),
    Quarter = 1L,
    Country = "XX",
    # h1 no end position; h2 end copied from the shoot; h3 a degree north;
    # h4 no shoot position, so nothing to compare its end with
    ShootLatitude  = c(55, 55, 55, NA),
    ShootLongitude = c(1, 1, 1, 1),
    HaulLatitude   = c(NA, 55, 56, 56),
    HaulLongitude  = c(NA, 1, 1, 1),
    stringsAsFactors = FALSE
  )
}

chk_order <- function(d) {
  d <- dplyr::as_tibble(dplyr::collect(d))
  key <- intersect(c("check", ".id", "Valid_Aphia"), names(d))
  dplyr::arrange(d, dplyr::across(dplyr::all_of(key)))
}

chk_duck <- function() {
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), envir = parent.frame())
  con
}

# positions -------------------------------------------------------------------------

test_that("dr_check_positions() returns every haul for each check", {
  out <- chk_order(dr_check_positions(chk_hauls()))
  expect_named(out, c("check", ".id", "Survey", "Year", "Quarter", "Country",
                      "observed", "threshold", "pass"))
  missing <- out[out$check == "POS_END_MISSING", ]
  copied  <- out[out$check == "POS_END_COPIED", ]
  expect_equal(missing$pass, c(FALSE, TRUE, TRUE, TRUE))
  expect_true(all(is.na(missing$observed)))
  # no end position, or no shoot position: not tested
  expect_equal(copied$pass, c(NA, FALSE, TRUE, NA))
  expect_equal(copied$observed, c(NA, 0, 60, NA))
})

test_that("dr_check_positions() gives the same result lazy and in memory", {
  con <- chk_duck()
  lazy <- dr_check_positions(dplyr::copy_to(con, chk_hauls(), "hh"))
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(chk_order(lazy), chk_order(dr_check_positions(chk_hauls())))
})

test_that("dr_check_positions() names what is missing", {
  expect_error(dr_check_positions(chk_hauls()[, -1]), "missing required columns: .id")
})

# weights ---------------------------------------------------------------------------

chk_lw <- function() {
  data.frame(Valid_Aphia = c(1L, 2L), a = 0.01, b = 3, lw_source = "ca_fit")
}

# every haul and species has the same two length classes, so the same
# predicted weight
chk_predicted <- sum(c(2, 1) * 0.01 * c(10.5, 20.5)^3)

chk_len <- function() {
  units <- data.frame(.id = c("h1", "h1", "h2", "h2", "h3", "h4"),
                      Valid_Aphia = c(1L, 2L, 1L, 2L, 1L, 1L))
  data.frame(.id = rep(units$.id, each = 2), Valid_Aphia = rep(units$Valid_Aphia, each = 2),
             length_cm = c(10, 20), accuracy = 1, n_haul = c(2, 1))
}

chk_smry <- function() {
  data.frame(
    .id             = c("h1", "h1", "h2", "h2", "h2", "h3", "h4"),
    Valid_Aphia     = c(1L, 2L, 1L, 2L, 2L, 1L, 1L),
    SpeciesValidity = c("1", "1", "1", "1", "4", "1", "1"),
    # h1/1 agrees; h1/2 a hundredfold too low; h2/1 five times too high;
    # h2/2 split across validity codes; h3/1 not among the hauls; h4/1 weighs 0
    w_haul = chk_predicted * c(1, 0.01, 5, 1, 1, 1, 0)
  )
}

test_that("dr_check_weights() tests each haul and species once, either way", {
  hauls <- chk_hauls()[chk_hauls()$.id != "h3", ]
  out <- chk_order(.dr_check_weights(hauls, chk_len(), chk_smry(), chk_lw(), ratio = 3))
  expect_named(out, c("check", ".id", "Valid_Aphia", "Survey", "Year", "Quarter",
                      "Country", "observed", "threshold", "pass"))
  # the split group, the haul not passed in, and the zero weight are not tested
  expect_equal(paste(out$.id, out$Valid_Aphia), c("h1 1", "h1 2", "h2 1"))
  expect_equal(out$observed, c(1, 100, 0.2))
  expect_equal(out$pass, c(TRUE, FALSE, FALSE))
  expect_equal(unique(out$threshold), 3)
  expect_equal(unique(out$check), "WGT_VS_LENGTH")
})

test_that("ratio moves the threshold and is carried in the result", {
  hauls <- chk_hauls()
  out <- chk_order(.dr_check_weights(hauls, chk_len(), chk_smry(), chk_lw(), ratio = 200))
  expect_true(all(out$pass))
  expect_equal(unique(out$threshold), 200)
  expect_error(dr_check_weights(hauls, ratio = 1), "larger than 1")
  expect_error(dr_check_weights(hauls, ratio = c(2, 3)), "larger than 1")
})

test_that("dr_check_weights() gives the same result lazy and in memory", {
  con <- chk_duck()
  eager <- .dr_check_weights(chk_hauls(), chk_len(), chk_smry(), chk_lw(), ratio = 3)
  lazy  <- .dr_check_weights(dplyr::copy_to(con, chk_hauls(), "hh"),
                             dplyr::copy_to(con, chk_len(), "len"),
                             dplyr::copy_to(con, chk_smry(), "smry"),
                             dplyr::copy_to(con, chk_lw(), "lw"), ratio = 3)
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(chk_order(lazy), chk_order(eager))
})

test_that("dr_compare_length_weight() is unchanged by sharing the comparison", {
  flagged <- dr_compare_length_weight(chk_len(), chk_smry(), chk_lw(), flag = TRUE)
  expect_equal(sort(flagged$ratio), sort(c(1, 100, 0.2, 1)))
  expect_equal(dr_compare_length_weight(chk_len(), chk_smry(), chk_lw())$n_ambiguous_excluded, 1L)
})

# the code table --------------------------------------------------------------------

test_that("the code table documents every code, once, with a known kind", {
  codes <- .dr_check_codes()
  expect_named(codes, c("code", "kind", "affects", "label", "meaning", "evidence",
                        "family", "unit", "entry"))
  expect_false(anyDuplicated(codes$code) > 0)
  expect_true(all(codes$kind %in% c("property", "intrinsic", "suspect", "unexplained")))
  for (col in c("code", "kind", "affects", "label", "meaning", "evidence", "family", "unit")) {
    expect_false(anyNA(codes[[col]]) || any(codes[[col]] == ""), info = col)
  }
  emitted <- c(dr_check_positions(chk_hauls())$check,
               .dr_check_weights(chk_hauls(), chk_len(), chk_smry(), chk_lw(), 3)$check)
  expect_true(all(emitted %in% codes$code))
})

test_that("a code the table does not document is an error", {
  expect_error(.dr_check_known("NOT_A_CODE"), "not documented")
})

# the summary -----------------------------------------------------------------------

test_that("dr_summarise_checks() counts tested and failed units, NA untested", {
  s <- dr_summarise_checks(dr_check_positions(chk_hauls()))
  expect_s3_class(s, "dr_summary_checks")
  expect_named(s, c("check", "n_tested", "n_failed", "share", "median_observed",
                    "threshold", "kind", "affects", "label"))
  copied  <- s[s$check == "POS_END_COPIED", ]
  missing <- s[s$check == "POS_END_MISSING", ]
  expect_equal(c(copied$n_tested, copied$n_failed, copied$share), c(2, 1, 0.5))
  expect_equal(copied$median_observed, 30)
  expect_equal(c(missing$n_tested, missing$n_failed, missing$share), c(4, 1, 0.25))
  expect_true(is.na(missing$median_observed))
  expect_equal(missing$kind, "property")
})

test_that("a group where nothing was tested has no share, and nothing failed", {
  hh <- chk_hauls()
  hh$HaulLatitude[hh$Year == 2001L] <- NA
  s <- dr_summarise_checks(dr_check_positions(hh), Year)
  none <- s[s$check == "POS_END_COPIED" & s$Year == 2001L, ]
  expect_equal(none$n_tested, 0)
  expect_equal(none$n_failed, 0)
  expect_true(is.na(none$share))
})

test_that("dr_summarise_checks() gives the same result lazy and in memory", {
  hh <- chk_hauls()
  hh$HaulLatitude[hh$Year == 2001L] <- NA
  con <- chk_duck()
  lazy  <- dr_summarise_checks(dr_check_positions(dplyr::copy_to(con, hh, "hh")), Year)
  eager <- dr_summarise_checks(dr_check_positions(hh), Year)
  expect_equal(lazy, eager)
})

test_that("checks with different thresholds are kept apart, and checks combine", {
  hauls <- chk_hauls()
  w3   <- .dr_check_weights(hauls, chk_len(), chk_smry(), chk_lw(), 3)
  w200 <- .dr_check_weights(hauls, chk_len(), chk_smry(), chk_lw(), 200)
  s <- dr_summarise_checks(dplyr::bind_rows(w3, w200))
  expect_equal(s$threshold, c(3, 200))
  expect_equal(s$n_failed, c(2, 0))

  both <- dr_summarise_checks(dplyr::bind_rows(dr_check_positions(hauls), w3), Year)
  expect_setequal(unique(both$check), c("POS_END_MISSING", "POS_END_COPIED", "WGT_VS_LENGTH"))
})

test_that("autoplot() draws a checks summary with none, one or two groups", {
  res <- dr_check_positions(chk_hauls())
  for (s in list(dr_summarise_checks(res), dr_summarise_checks(res, Year),
                 dr_summarise_checks(res, Year, Country))) {
    p <- ggplot2::autoplot(s)
    expect_s3_class(p, "ggplot")
    expect_no_error(ggplot2::ggplot_build(p))
  }
})
