# The record checks, on synthetic tables, eager and lazy. Offline: the ranges
# are injected through .dr_check_ranges(), or read from the installed opus.
# chk_order() and chk_duck() are in test-dr_check.R's helpers below.

rc_order <- function(d) {
  d <- dplyr::as_tibble(dplyr::collect(d))
  key <- intersect(c("check", ".id", "Valid_Aphia", "SpeciesCategory", "LengthType",
                     "LengthClass", "field", "Survey", "Year", "Quarter", "Country"), names(d))
  dplyr::arrange(d, dplyr::across(dplyr::all_of(key)))
}

rc_duck <- function(env = parent.frame()) {
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE), envir = env)
  con
}

# ranges ----------------------------------------------------------------------------

rr_hh <- function() {
  data.frame(
    .id = paste0("h", 1:5), Survey = "S", Year = 2000L, Quarter = 1L, Country = "XX",
    # in range; 0 below a lower bound of 1; past the upper bound; empty; at the bound
    HaulDuration  = c(30, 0, 150, NA, 120),
    # in range; 999 past the bound; at the bound; -1 at a lower bound of -1;
    # 99, all nines but inside the range
    WindDirection = c(90, 999, 360, -1, 99),
    stringsAsFactors = FALSE
  )
}

rr_ranges <- function() {
  data.frame(field = c("HaulDuration", "WindDirection"), lo = c(1, -1), hi = c(120, 360),
             stringsAsFactors = FALSE)
}

rr_get <- function(out, check, field) {
  out[out$check == check & out$field == field, ]
}

test_that("dr_check_ranges() returns every record and field for each code", {
  out <- rc_order(.dr_check_ranges(rr_hh(), ".id", rr_ranges()))
  expect_named(out, c("check", ".id", "field", "Survey", "Year", "Quarter", "Country",
                      "observed", "threshold", "pass"))
  expect_equal(nrow(out), 5 * 2 * 2)
  expect_true(all(is.na(out$threshold)))
  expect_equal(rr_get(out, "RNG_OUT", "HaulDuration")$pass, c(TRUE, FALSE, FALSE, NA, TRUE))
  expect_equal(rr_get(out, "RNG_PLACEHOLDER", "HaulDuration")$pass, c(TRUE, FALSE, TRUE, NA, TRUE))
  expect_equal(rr_get(out, "RNG_OUT", "WindDirection")$pass, c(TRUE, FALSE, TRUE, TRUE, TRUE))
  expect_equal(rr_get(out, "RNG_PLACEHOLDER", "WindDirection")$pass, c(TRUE, FALSE, TRUE, TRUE, TRUE))
  expect_equal(rr_get(out, "RNG_OUT", "WindDirection")$observed, c(90, 999, 360, -1, 99))
})

test_that("a placeholder at the upper bound fails only RNG_PLACEHOLDER", {
  ca <- data.frame(.id = "h1", Valid_Aphia = 1L, Survey = "S", Year = 2000L, Quarter = 1L,
                   Country = "XX", Age = c(3, 99, -1, 99.9))
  out <- rc_order(.dr_check_ranges(ca, c(".id", "Valid_Aphia"),
                                   data.frame(field = "Age", lo = 0, hi = 99)))
  # rows sort by observed within check here: -1, 3, 99, 99.9
  o <- out[out$check == "RNG_OUT", ]
  p <- out[out$check == "RNG_PLACEHOLDER", ]
  expect_equal(o$pass[order(o$observed)], c(FALSE, TRUE, TRUE, FALSE))
  expect_equal(p$pass[order(p$observed)], c(FALSE, TRUE, FALSE, FALSE))
})

test_that("dr_check_ranges() gives the same result lazy and in memory", {
  con <- rc_duck()
  lazy <- .dr_check_ranges(dplyr::copy_to(con, rr_hh(), "hh"), ".id", rr_ranges())
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(rc_order(lazy), rc_order(.dr_check_ranges(rr_hh(), ".id", rr_ranges())))
})

test_that("dr_check_ranges() takes its ranges from opus", {
  hh <- rr_hh()
  hh$CodendMesh <- c(20, 0, 20, NA, 20)
  declared <- .dr_declared_ranges("HH")
  expect_true(all(c("HaulDuration", "CodendMesh") %in% declared$field))
  out <- rc_order(dr_check_ranges(hh, fields = c("HaulDuration", "CodendMesh")))
  expect_setequal(unique(out$field), c("HaulDuration", "CodendMesh"))
  mesh <- rr_get(out, "RNG_PLACEHOLDER", "CodendMesh")
  expect_equal(mesh$pass, c(TRUE, FALSE, TRUE, NA, TRUE))
  # with no fields named, every ranged field the table has
  expect_setequal(unique(dr_check_ranges(hh)$field),
                  intersect(declared$field, names(hh)))
})

test_that("dr_check_ranges() knows which table it has, and refuses what it cannot test", {
  hh <- rr_hh()
  expect_error(dr_check_ranges(hh, fields = "Gear"), "no range for HH")
  expect_error(dr_check_ranges(hh[, c(".id", "Survey")]), "HH, HL, or CA")
  expect_error(dr_check_ranges(hh[, -1]), "missing required columns: .id")
  ca <- data.frame(.id = "h1", Survey = "S", Year = 2000L, Quarter = 1L, Country = "XX",
                   Age = 99)
  expect_error(dr_check_ranges(ca), "missing required columns: Valid_Aphia")
})

# links -----------------------------------------------------------------------------

rl_hh <- function() data.frame(.id = c("h1", "h2"), Survey = "S", Year = 2000L,
                               Quarter = 1L, Country = "XX")

# h3 is no haul; a record with no station or haul number names none either
rl_ca <- function() {
  data.frame(.id = c("h1", "h1", "h2", "h3", "S:2000:1:XX:P:G:NA:NA"),
             Valid_Aphia = c(1L, 2L, 1L, 1L, 1L), Survey = "S", Year = 2000L,
             Quarter = 1L, Country = "XX", Age = 3, stringsAsFactors = FALSE)
}

test_that("dr_check_links() tests every record once", {
  out <- rc_order(.dr_check_links(rl_ca(), rl_hh(), "LNK_CA_NO_HAUL"))
  expect_named(out, c("check", ".id", "Valid_Aphia", "Survey", "Year", "Quarter",
                      "Country", "observed", "threshold", "pass"))
  expect_equal(out$.id, sort(rl_ca()$.id))
  expect_equal(out$pass, out$.id %in% c("h1", "h2"))
  expect_equal(sum(!out$pass), 2)
  expect_true(all(is.na(out$observed)))
  expect_equal(unique(out$check), "LNK_CA_NO_HAUL")
})

test_that("dr_check_links() gives the same result lazy and in memory", {
  con <- rc_duck()
  lazy <- .dr_check_links(dplyr::copy_to(con, rl_ca(), "ca"), dplyr::copy_to(con, rl_hh(), "hh"),
                          "LNK_CA_NO_HAUL")
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(rc_order(lazy), rc_order(.dr_check_links(rl_ca(), rl_hh(), "LNK_CA_NO_HAUL")))
  # records in memory, hauls in the database
  expect_equal(rc_order(.dr_check_links(rl_ca(), dplyr::copy_to(con, rl_hh(), "hh2"),
                                        "LNK_CA_NO_HAUL")),
               rc_order(lazy))
})

test_that("dr_check_links() takes HL or CA only", {
  expect_error(dr_check_links(rr_hh()), "HL or CA")
})

# keys ------------------------------------------------------------------------------

# One haul and species. Category 1: classes 10-12 under LengthType 1, with class 11
# written twice; the same series again under LengthType 2. Category 2: class 10
# under LengthType 1 and, with another count, under an empty LengthType. A row
# with no length class (a total-only record) is no length class.
rk_hl <- function() {
  data.frame(
    .id = "h1", Valid_Aphia = 1L, SpeciesValidity = "1",
    SpeciesCategory = c(1L, 1L, 1L, 1L, 1L, 1L, 1L, 2L, 2L, 2L),
    SpeciesSex = NA_character_, DevelopmentStage = NA_character_, LengthCode = "1",
    LengthClass = c(10, 11, 11, 12, 10, 11, 12, 10, 10, NA),
    LengthType = c("1", "1", "1", "1", "2", "2", "2", "1", NA, NA),
    NumberAtLength = c(3, 4, 4, 5, 3, 4, 5, 2, 7, NA),
    Survey = "S", Year = 2000L, Quarter = 1L, Country = "XX",
    stringsAsFactors = FALSE
  )
}

test_that("dr_check_keys() returns one row per length class and LengthType", {
  out <- rc_order(.dr_check_keys(rk_hl()))
  expect_named(out, c("check", .dr_hl_class_key, "LengthType", "Survey", "Year", "Quarter",
                      "Country", "observed", "threshold", "pass"))
  dup <- out[out$check == "KEY_HL_DUP", ]
  lt  <- out[out$check == "KEY_HL_LENGTHTYPE", ]
  # 3 classes under type 1 and 3 under type 2 in category 1; 2 in category 2
  expect_equal(nrow(dup), 8)
  expect_equal(nrow(lt), 8)
  expect_equal(dup$observed[dup$SpeciesCategory == 1L & dup$LengthType == "1"], c(1, 2, 1))
  expect_equal(sum(!dup$pass), 1)
  # every category-1 class is repeated under the other code; category 2 differs
  expect_true(all(!lt$pass[lt$SpeciesCategory == 1L]))
  expect_true(all(lt$pass[lt$SpeciesCategory == 2L]))
  expect_equal(unique(lt$threshold), 0)
})

test_that("dr_check_keys() gives the same result lazy and in memory", {
  con <- rc_duck()
  lazy <- .dr_check_keys(dplyr::copy_to(con, rk_hl(), "hl"))
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(rc_order(lazy), rc_order(.dr_check_keys(rk_hl())))
})

test_that("dr_check_keys() takes HL only", {
  expect_error(dr_check_keys(rl_ca()), "HL records")
  expect_error(dr_check_keys(rk_hl()[, names(rk_hl()) != "LengthType"]),
               "missing required columns: LengthType")
})

# dependencies ----------------------------------------------------------------------

rd_hh <- function() {
  data.frame(.id = paste0("h", 1:4), Survey = "S", Year = 2000L, Quarter = 1L, Country = "XX",
             HaulDuration = 30,
             # narrower; wider; a door spread of 0; none
             WingSpread = c(20, 30, 20, NA), DoorSpread = c(80, 25, 0, 80))
}

# category 1: one factor below 1; category 2: no factor; species 2: factor 1 and 4
rd_hl <- function() {
  data.frame(.id = "h1", Valid_Aphia = c(1L, 1L, 1L, 2L, 2L), SpeciesCategory = c(1L, 1L, 2L, 1L, 1L),
             SubsamplingFactor = c(0.6, 1, NA, 1, 4), Survey = "S", Year = 2000L,
             Quarter = 1L, Country = "XX")
}

rd_ca <- function() {
  data.frame(.id = "h1", Valid_Aphia = 1L, Survey = "S", Year = 2000L, Quarter = 1L,
             Country = "XX", Age = 3, IndividualMaturity = c("61", "2", NA),
             MaturityScale = c("M6", NA, NA), stringsAsFactors = FALSE)
}

test_that("dr_check_dependencies() applies each table's rule", {
  hh <- rc_order(.dr_check_dependencies(rd_hh(), "HH"))
  expect_equal(unique(hh$check), "DEP_WING_DOOR")
  expect_equal(hh$observed, c(0.25, 1.2, NA, NA))
  expect_equal(hh$pass, c(TRUE, FALSE, NA, NA))

  hl <- rc_order(.dr_check_dependencies(rd_hl(), "HL"))
  expect_named(hl, c("check", ".id", "Valid_Aphia", "SpeciesCategory", "Survey", "Year",
                     "Quarter", "Country", "observed", "threshold", "pass"))
  expect_equal(hl$observed, c(0.6, NA, 1))
  expect_equal(hl$pass, c(FALSE, NA, TRUE))

  ca <- .dr_check_dependencies(rd_ca(), "CA")
  expect_equal(ca$pass, c(TRUE, FALSE, NA))
  expect_equal(unique(ca$check), "DEP_MATURITY_NO_SCALE")
})

test_that("dr_check_dependencies() gives the same result lazy and in memory", {
  con <- rc_duck()
  for (x in list(list(rd_hh(), "HH"), list(rd_hl(), "HL"), list(rd_ca(), "CA"))) {
    lazy <- .dr_check_dependencies(dplyr::copy_to(con, x[[1]], paste0("t", x[[2]])), x[[2]])
    expect_s3_class(lazy, "tbl_lazy")
    expect_equal(rc_order(lazy), rc_order(.dr_check_dependencies(x[[1]], x[[2]])), info = x[[2]])
  }
})

test_that("dr_check_dependencies() names what its rule needs", {
  expect_error(dr_check_dependencies(rd_hh()[, names(rd_hh()) != "DoorSpread"]),
               "missing required columns: DoorSpread")
  expect_error(dr_check_dependencies(rd_ca()[, names(rd_ca()) != "MaturityScale"]),
               "missing required columns: MaturityScale")
})

# the code table --------------------------------------------------------------------

test_that("every code the record checks emit is documented", {
  emitted <- unique(c(.dr_check_ranges(rr_hh(), ".id", rr_ranges())$check,
                      .dr_check_links(rl_ca(), rl_hh(), "LNK_CA_NO_HAUL")$check,
                      .dr_check_links(rl_ca(), rl_hh(), "LNK_HL_NO_HAUL")$check,
                      .dr_check_keys(rk_hl())$check,
                      .dr_check_dependencies(rd_hh(), "HH")$check,
                      .dr_check_dependencies(rd_hl(), "HL")$check,
                      .dr_check_dependencies(rd_ca(), "CA")$check))
  expect_true(all(emitted %in% .dr_check_codes()$code))
})
