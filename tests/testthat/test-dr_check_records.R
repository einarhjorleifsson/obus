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

# the code table --------------------------------------------------------------------

test_that("every code the record checks emit is documented", {
  emitted <- unique(c(.dr_check_ranges(rr_hh(), ".id", rr_ranges())$check,
                      .dr_check_links(rl_ca(), rl_hh(), "LNK_CA_NO_HAUL")$check,
                      .dr_check_links(rl_ca(), rl_hh(), "LNK_HL_NO_HAUL")$check))
  expect_true(all(emitted %in% .dr_check_codes()$code))
})
