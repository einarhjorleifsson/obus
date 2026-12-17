# The checks and their summary, on synthetic tables, eager and lazy. Offline:
# dr_check_weights()'s and dr_check_units()'s three tables are injected through
# .dr_check_weights() and .dr_check_units().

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
  key <- intersect(c("check", ".id", "Valid_Aphia", "Survey", "Year", "Quarter", "Country"), names(d))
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

# units -----------------------------------------------------------------------------

# Five surveys, one submission each (country XX, 2000, quarter 1). Species 1 has a
# relation fitted from CA; species 2 a borrowed one; species 3 has none and is
# recorded in survey A alone.
#   A  three hauls, all right
#   B  three hauls, catch weights a hundredfold too low
#   C  three hauls, lengths ten times too long (weights right)
#   D  two hauls, all right: too few to judge
#   E  four hauls, two a hundredfold too low and two right: the median is a
#      tenth, but no haul is
# Species 2: A's weights a hundredfold too low, B's right. Species 3: A only.
cu_hauls <- function() {
  ids <- c(paste0("a", 1:3), paste0("b", 1:3), paste0("c", 1:3), paste0("d", 1:2),
           paste0("e", 1:4))
  data.frame(.id = ids, Survey = toupper(substr(ids, 1, 1)), Year = 2000L,
             Quarter = 1L, Country = "XX", stringsAsFactors = FALSE)
}

cu_lw <- function() {
  data.frame(Valid_Aphia = c(1L, 2L), a = 0.01, b = 3,
             lw_source = c("ca_fit", "fishbase_bayes"))
}

cu_units <- function() {
  h <- cu_hauls()
  rbind(data.frame(.id = h$.id, Survey = h$Survey, Valid_Aphia = 1L),
        data.frame(.id = c(paste0("a", 1:3), paste0("b", 1:3)),
                   Survey = rep(c("A", "B"), each = 3), Valid_Aphia = 2L),
        data.frame(.id = paste0("a", 1:3), Survey = "A", Valid_Aphia = 3L))
}

# two length classes per unit; survey C's are ten times too long, class width
# included, so every midpoint is exactly ten times too
cu_len <- function() {
  u <- cu_units()
  ten <- u$Survey == "C"
  data.frame(.id = rep(u$.id, each = 2), Survey = rep(u$Survey, each = 2),
             Valid_Aphia = rep(u$Valid_Aphia, each = 2),
             length_cm = c(10, 20) * rep(ifelse(ten, 10, 1), each = 2),
             accuracy = rep(ifelse(ten, 10, 1), each = 2),
             n_haul = c(2, 1))
}

cu_smry <- function() {
  u <- cu_units()
  factor <- dplyr::case_when(
    u$Survey == "B" & u$Valid_Aphia == 1L ~ 0.01,
    u$.id %in% c("e1", "e2") ~ 0.01,
    u$Survey == "A" & u$Valid_Aphia == 2L ~ 0.01,
    .default = 1)
  # species 1 and 2 share one relation, so one predicted weight serves both
  data.frame(.id = u$.id, Valid_Aphia = u$Valid_Aphia, SpeciesValidity = "1",
             w_haul = chk_predicted * factor)
}

cu_run <- function(data = cu_hauls(), ...) {
  args <- utils::modifyList(list(ratio = 5, tol = 0.15, share = 0.5, min_hauls = 3),
                            list(...))
  chk_order(.dr_check_units(data, cu_len(), cu_smry(), cu_lw(), args$ratio,
                            args$tol, args$share, args$min_hauls))
}

cu_get <- function(out, check, survey, species = 1L) {
  out[out$check %in% check & out$Survey %in% survey & out$Valid_Aphia %in% species, ]
}

test_that("dr_check_units() returns one row per submission, species and code", {
  out <- cu_run()
  expect_named(out, c("check", "Valid_Aphia", "Survey", "Year", "Quarter", "Country",
                      "observed", "threshold", "pass"))
  scale <- out[out$check == "LEN_UNIT_SCALE", ]
  # species 1 in five surveys, species 2 in two, species 3 in one
  expect_equal(nrow(scale), 8)
  # species 3 has no relation, so no weight comparison
  expect_false(any(out$Valid_Aphia == 3L & out$check != "LEN_UNIT_SCALE"))
  expect_equal(nrow(out), 8 + 7 + 7)
})

test_that("lengths ten times too long fail both length codes, and leave the weight unjudged", {
  out <- cu_run()
  expect_equal(cu_get(out, "LEN_UNIT_SCALE", "C")$observed, 10)
  expect_false(cu_get(out, "LEN_UNIT_SCALE", "C")$pass)
  expect_equal(cu_get(out, "LEN_UNIT_WEIGHT", "C")$observed, 10)
  expect_false(cu_get(out, "LEN_UNIT_WEIGHT", "C")$pass)
  # the weight ratio is a thousand, as a weight unit would give: only the
  # lengths tell them apart
  expect_equal(cu_get(out, "WGT_UNIT", "C")$observed, 1000)
  expect_true(is.na(cu_get(out, "WGT_UNIT", "C")$pass))
  # the other surveys outvote C, so A's reference is right
  expect_equal(cu_get(out, "LEN_UNIT_SCALE", "A")$observed, 1)
  expect_true(cu_get(out, "LEN_UNIT_SCALE", "A")$pass)
})

test_that("weights a hundredfold too low fail WGT_UNIT only", {
  out <- cu_run()
  expect_equal(cu_get(out, "WGT_UNIT", "B")$observed, 100)
  expect_false(cu_get(out, "WGT_UNIT", "B")$pass)
  expect_equal(cu_get(out, "WGT_UNIT", "B")$threshold, 0.15)
  expect_equal(cu_get(out, "LEN_UNIT_WEIGHT", "B")$observed, 100^(1 / 3))
  expect_true(cu_get(out, "LEN_UNIT_WEIGHT", "B")$pass)
  expect_true(cu_get(out, "LEN_UNIT_SCALE", "B")$pass)
  expect_true(all(cu_get(out, c("WGT_UNIT", "LEN_UNIT_WEIGHT"), "A")$pass))
})

test_that("a median at a power of ten that no haul shares is not a unit", {
  out <- cu_run()
  expect_equal(cu_get(out, "WGT_UNIT", "E")$observed, 10)
  expect_true(cu_get(out, "WGT_UNIT", "E")$pass)
  # with no share required, it is
  expect_false(cu_get(cu_run(share = 0), "WGT_UNIT", "E")$pass)
})

test_that("a code that cannot judge gives NA", {
  out <- cu_run()
  # too few hauls: every code
  expect_true(all(is.na(out$pass[out$Survey == "D"])))
  expect_equal(cu_get(out, "LEN_UNIT_SCALE", "D")$observed, 1)
  two <- cu_run(min_hauls = 2)
  expect_false(anyNA(two$pass[two$Survey == "D"]))
  # a borrowed relation: the weight codes, though the factor is reported
  sp2 <- out[out$Valid_Aphia == 2L & out$check != "LEN_UNIT_SCALE", ]
  expect_true(all(is.na(sp2$pass)))
  expect_equal(cu_get(out, "WGT_UNIT", "A", 2L)$observed, 100)
  expect_true(all(cu_get(out, "LEN_UNIT_SCALE", c("A", "B"), 2L)$pass))
  # no other survey records the species
  only <- cu_get(out, "LEN_UNIT_SCALE", "A", 3L)
  expect_true(is.na(only$observed))
  expect_true(is.na(only$pass))
})

test_that("ratio moves the length threshold", {
  out <- cu_run(ratio = 11)
  expect_true(cu_get(out, "LEN_UNIT_SCALE", "C")$pass)
  expect_true(cu_get(out, "LEN_UNIT_WEIGHT", "C")$pass)
  expect_equal(unique(out$threshold[out$check != "WGT_UNIT"]), 11)
  # lengths that pass let the weight be judged, and a thousand is a unit
  expect_false(cu_get(out, "WGT_UNIT", "C")$pass)
})

test_that("the reference is the whole release, whichever hauls are passed in", {
  all <- cu_run()
  one <- cu_run(data = cu_hauls()[cu_hauls()$Survey == "C", ])
  expect_equal(one, chk_order(all[all$Survey == "C", ]))
})

test_that("dr_check_units() gives the same result lazy and in memory", {
  con <- chk_duck()
  eager <- cu_run()
  lazy <- .dr_check_units(dplyr::copy_to(con, cu_hauls(), "hh"),
                          dplyr::copy_to(con, cu_len(), "len"),
                          dplyr::copy_to(con, cu_smry(), "smry"),
                          dplyr::copy_to(con, cu_lw(), "lw"), 5, 0.15, 0.5, 3)
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(chk_order(lazy), eager)
})

test_that("dr_check_units() refuses arguments out of range", {
  h <- cu_hauls()
  expect_error(dr_check_units(h, ratio = 1), "larger than 1")
  expect_error(dr_check_units(h, tol = 0.5), "between 0 and 0.5")
  expect_error(dr_check_units(h, share = 2), "between 0 and 1")
  expect_error(dr_check_units(h, min_hauls = 1.5), "positive whole number")
  expect_error(dr_check_units(h[, -1]), "missing required columns: .id")
})

# coverage --------------------------------------------------------------------------

# Three submissions. A: a1 with lengths, a2 with nothing. B: totals only. C: c1 with
# nothing; c2, not passed in, has lengths.
cv_hauls <- function() {
  data.frame(.id = c("a1", "a2", "b1", "b2", "c1", "c2"), Survey = "S",
             Year = 2000L, Quarter = 1L, Country = c("A", "A", "B", "B", "C", "C"),
             stringsAsFactors = FALSE)
}

cv_hl <- function() {
  data.frame(.id = c("a1", "a1", "b1", "b2", "c2"), LengthClass = c(10, 11, NA, NA, 20))
}

cv_run <- function(hauls = cv_hauls()[cv_hauls()$.id != "c2", ]) {
  chk_order(.dr_check_coverage(hauls, cv_hl()))
}

test_that("dr_check_coverage() returns one row per submission and code", {
  out <- cv_run()
  expect_named(out, c("check", "Survey", "Year", "Quarter", "Country", "observed",
                      "threshold", "pass"))
  rec <- out[out$check == "COV_NO_RECORDS", ]
  len <- out[out$check == "COV_NO_LENGTHS", ]
  expect_equal(rec$Country, c("A", "B", "C"))
  expect_equal(rec$observed, c(0.5, 1, 0))
  expect_equal(rec$pass, c(TRUE, TRUE, FALSE))
  # no records at all: the lengths are not tested
  expect_equal(len$observed, c(0.5, 0, NA))
  expect_equal(len$pass, c(TRUE, FALSE, NA))
  # only the hauls passed in count towards a submission
  all <- cv_run(cv_hauls())
  expect_equal(all$pass[all$check == "COV_NO_RECORDS" & all$Country == "C"], TRUE)
})

test_that("dr_check_coverage() gives the same result lazy and in memory", {
  con <- chk_duck()
  hauls <- cv_hauls()[cv_hauls()$.id != "c2", ]
  lazy <- .dr_check_coverage(dplyr::copy_to(con, hauls, "hh"), dplyr::copy_to(con, cv_hl(), "hl"))
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(chk_order(lazy), cv_run())
  # hauls in memory, HL in the database
  expect_equal(chk_order(.dr_check_coverage(hauls, dplyr::copy_to(con, cv_hl(), "hl2"))), cv_run())
})

# taxa ------------------------------------------------------------------------------

# One survey, year and quarter; countries A (h1, h2), B (h3) and C (h4).
tx_hh <- function() {
  data.frame(.id = paste0("h", 1:4), Survey = "S", Year = 2000L, Quarter = 1L,
             Country = c("A", "A", "B", "C"), stringsAsFactors = FALSE)
}

tx_sp <- function() {
  data.frame(Valid_Aphia = 1:7,
             rank   = c("Species", "Genus", "Species", "Genus", "Species", "Species", "Class"),
             family = c("F1", "F1", "F2", "F2", "Anatidae", "Phocidae", NA),
             class  = c("Teleostei", "Teleostei", "Teleostei", "Teleostei", "Aves",
                        "Mammalia", "Ascidiacea"),
             stringsAsFactors = FALSE)
}

# A leaves F1 at genus once (h1) where B resolves it; B and C leave F2 at genus
# where the other does too. The bird is recorded three times over two record
# types that repeat the total; the seal once.
tx_smry <- function() {
  data.frame(.id = c("h1", "h1", "h1", "h1", "h2", "h2", "h3", "h3", "h4", "h4"),
             Valid_Aphia = c(2L, 5L, 5L, 7L, 1L, 6L, 1L, 4L, 4L, 3L),
             SpeciesValidity = c("1", "1", "4", "1", "1", "1", "1", "1", "1", "1"),
             n_totalnumber = c(5, 3, 3, 1, 8, 1, 4, NA, 2, 6),
             n_haul = c(5, 3, NA, 1, 8, 1, 4, 2, 2, 6))
}

tx_run <- function(hauls = tx_hh(), share = 0.1, max_n = 1) {
  chk_order(.dr_check_taxa(hauls, tx_hh(), tx_smry(), tx_sp(), share, max_n))
}

test_that("dr_check_taxa() returns one row per haul, species and code", {
  out <- tx_run()
  expect_named(out, c("check", ".id", "Valid_Aphia", "Survey", "Year", "Quarter", "Country",
                      "observed", "threshold", "pass"))
  expect_equal(nrow(out), 9 * 2)
})

test_that("a record above species fails where the neighbours resolve its family", {
  out <- tx_run()
  u <- out[out$check == "TAX_UNRESOLVED", ]
  get <- function(id, sp) u[u$.id == id & u$Valid_Aphia == sp, ]
  expect_equal(get("h1", 2L)$observed, 0)
  expect_false(get("h1", 2L)$pass)
  expect_true(get("h2", 1L)$pass)
  # B's species record beside A's half-unresolved F1
  expect_equal(get("h3", 1L)$observed, 0.5)
  expect_true(get("h3", 1L)$pass)
  # F2 is left at genus by the neighbours too
  expect_true(get("h3", 4L)$pass)
  expect_true(get("h4", 4L)$pass)
  # no other country records the family, or there is no family
  expect_true(is.na(get("h1", 5L)$pass))
  expect_true(is.na(get("h1", 7L)$pass))
  expect_equal(unique(u$threshold), 0.1)
  # with a looser share, B's genus record fails too
  loose <- tx_run(share = 0.5)
  expect_false(loose$pass[loose$check == "TAX_UNRESOLVED" & loose$.id == "h3" &
                            loose$Valid_Aphia == 4L])
})

test_that("an air-breathing taxon fails in numbers a trawl does not catch", {
  out <- tx_run()
  i <- out[out$check == "TAX_IMPLAUSIBLE", ]
  bird <- i[i$Valid_Aphia == 5L, ]
  seal <- i[i$Valid_Aphia == 6L, ]
  # a total repeated across record types is counted once
  expect_equal(bird$observed, 3)
  expect_false(bird$pass)
  expect_true(seal$pass)
  expect_equal(sum(!is.na(i$pass)), 2)
  expect_true(tx_run(max_n = 3)$pass[tx_run(max_n = 3)$check == "TAX_IMPLAUSIBLE" &
                                       tx_run(max_n = 3)$Valid_Aphia == 5L])
})

test_that("the taxa reference is the whole release, whichever hauls are passed in", {
  all <- tx_run()
  a <- tx_run(hauls = tx_hh()[tx_hh()$Country == "A", ])
  expect_equal(a, chk_order(all[all$Country == "A", ]))
})

test_that("dr_check_taxa() gives the same result lazy and in memory", {
  con <- chk_duck()
  lazy <- .dr_check_taxa(dplyr::copy_to(con, tx_hh(), "hh"), dplyr::copy_to(con, tx_hh(), "hh_all"),
                         dplyr::copy_to(con, tx_smry(), "smry"), dplyr::copy_to(con, tx_sp(), "sp"),
                         0.1, 1)
  expect_s3_class(lazy, "tbl_lazy")
  expect_equal(chk_order(lazy), tx_run())
})

test_that("dr_check_taxa() refuses arguments out of range", {
  expect_error(dr_check_taxa(tx_hh(), share = 2), "between 0 and 1")
  expect_error(dr_check_taxa(tx_hh(), max_n = -1), "non-negative")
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
               .dr_check_weights(chk_hauls(), chk_len(), chk_smry(), chk_lw(), 3)$check,
               cu_run()$check, cv_run()$check, tx_run()$check)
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
