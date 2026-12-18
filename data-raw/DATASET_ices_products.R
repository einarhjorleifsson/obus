# ICES's own DATRAS products: CPUE per length per haul (CPUEL) and the
# FlexFile (FL), fetched from the DATRAS web service as ICES serves them.
#
# They are not built from the exchange tables, and obus does not serve them
# through dr_con(); they are published beside obus's tables in the
# tables-v<version> release because the articles and the book compare against
# them directly. This script owns those two files.
#
# Stage 1, FETCH: one call per product, survey, year and quarter, into
# data-raw/ices/<product>/, with a manifest. Resumable: a cell already fetched
# is skipped, a cell that threw an error is tried again. Delete
# data-raw/ices/ to fetch from scratch.
#
# Stage 2, WRITE: each product to DR_OUT as ICES serves it -- its own column
# names, every row, the calculation date as served -- with three additions:
#   - `.id`, where the product's haul key names exactly one haul in HH, else
#     NA. CPUEL carries six of the eight .id fields (no Country, no
#     StationName), FL seven (no StationName); where those are not enough to
#     tell two hauls apart, no .id is guessed.
#   - `Year` as an integer, as in HH; icesDatras returns it as text.
#   - one type per column across cells. icesDatras types each cell on its own,
#     so a code column (Area, SubArea) arrives as an integer in some cells and
#     as text in others; it is written as text.
# One repair is made at FETCH, and logged: a column whose name carries the XML
# nil attribute gets its own name back (see repair_xsi_nil() below).
# Nothing is dropped. CPUEL in particular can carry more than one calculation
# batch for a haul (`Cal_DateID`); choosing one is the reader's decision.
#
# Needs HH.parquet from DATASET_products.R in DR_OUT. Run by hand from the
# package root. Nothing here uploads.

suppressMessages(library(icesDatras))

ICES_DIR <- "data-raw/ices"
ICES_MANIFEST <- file.path(ICES_DIR, "manifest.tsv")
PRODUCTS <- c("CPUEL", "FL")

# icesDatras downloads with wget where it is installed, whose defaults wait
# 15 minutes on a stalled connection and retry 20 times. A stall is cut short
# here; icesDatras then retries once through url(), and a second failure is an
# error that the next run retries.
options(download.file.extra = "--timeout=120 --tries=2")

log_msg <- function(fmt, ...) {
  message(format(Sys.time(), "%Y-%m-%d %H:%M:%S  "), sprintf(fmt, ...))
}

# The web service writes an empty field as <HaulDur xsi:nil="true" />, and
# icesDatras (CRAN 1.4.1 and 1.5.4 on GitHub alike; its issue #48) takes the
# column names from the response's first record, attribute included. So when
# that record is empty in a field, the column comes back as
# `HaulDur xsi:nil="true"`: it misses icesDatras's own type and name step, its
# empty values are the text "NA", and across cells it would sit beside the
# real `HaulDuration` as a column of its own. Such a column is put back as
# icesDatras would have returned it with the right name: the attribute
# dropped, the text "NA" made missing, the columns simplified and then given
# icesDatras's types and names. The two internals called are the ones
# icesDatras itself applies to every response.
XSI_NIL <- " xsi:nil=\"true\""

repair_xsi_nil <- function(d, cell) {
  if (!is.data.frame(d)) return(d)
  hit <- which(endsWith(names(d), XSI_NIL))
  if (length(hit) == 0) return(d)
  fixed <- d[hit]
  names(fixed) <- sub(XSI_NIL, "", names(fixed), fixed = TRUE)
  fixed[] <- lapply(fixed, function(v) replace(v, v %in% "NA", NA))
  # parseDatras() leaves these three unsimplified, so "45E6" stays a code.
  simplify_cols <- !names(fixed) %in% c("StatRec", "AreaCode", "Ship")
  fixed[simplify_cols] <- icesDatras:::simplify(fixed[simplify_cols])
  fixed <- icesDatras:::formatDatras(fixed, fix_types = TRUE, new_names = TRUE)
  log_msg("[%s] restored %s", cell,
          paste(sprintf("`%s` -> %s", names(d)[hit], names(fixed)), collapse = ", "))
  d[hit] <- fixed
  names(d)[hit] <- names(fixed)
  d
}

fetch_cell <- function(product, survey, year, quarter) {
  d <- suppressMessages(switch(product,
    CPUEL = getCPUELength(survey, year, quarter, fix_types = TRUE, new_names = TRUE),
    FL    = getFlexFile(survey, year, quarter, fix_types = TRUE, new_names = TRUE)
  ))
  repair_xsi_nil(d, sprintf("%s %s %d Q%d", product, survey, year, quarter))
}

# Stops WRITE if any cached cell still has a name that cannot be an XML element
# name (a space, `=` or a quote: an attribute that leaked in), such as a cell
# fetched before repair_xsi_nil() existed, and names the cells to fetch again.
check_cell_names <- function(product) {
  files <- list.files(file.path(ICES_DIR, product), pattern = "\\.parquet$",
                      full.names = TRUE)
  bad <- Filter(function(f) {
    any(grepl("[ =\"]", nanoparquet::read_parquet_schema(f)$name))
  }, files)
  if (length(bad)) {
    stop(product, ": ", length(bad), " cached cell(s) carry a column name with an ",
         "XML attribute in it: ", paste(basename(bad), collapse = ", "),
         ". Delete them and their manifest rows, and run this script again.",
         call. = FALSE)
  }
  invisible(TRUE)
}

dir.create(ICES_DIR, showWarnings = FALSE, recursive = TRUE)

# ---- The universe: every survey, year and quarter ICES lists ---------------
catalog_path <- file.path(ICES_DIR, "catalog.tsv")
if (file.exists(catalog_path)) {
  catalog <- utils::read.delim(catalog_path, colClasses = c("character", "integer", "integer"))
  log_msg("Catalog read from %s: %d cells", catalog_path, nrow(catalog))
} else {
  log_msg("Building the survey x year x quarter catalog from ICES")
  catalog <- lapply(getSurveyList(), function(s) {
    years <- as.integer(getSurveyYearList(s))
    do.call(rbind, lapply(years, function(y) {
      q <- as.integer(getSurveyYearQuarterList(s, y))
      if (length(q)) data.frame(survey = s, year = y, quarter = q)
    }))
  })
  catalog <- do.call(rbind, catalog)
  utils::write.table(catalog, catalog_path, sep = "\t", quote = FALSE, row.names = FALSE)
  log_msg("Catalog: %d surveys, %d cells", length(unique(catalog$survey)), nrow(catalog))
}

# ---- FETCH -------------------------------------------------------------------
manifest <- if (file.exists(ICES_MANIFEST)) {
  utils::read.delim(ICES_MANIFEST, colClasses = "character")
} else {
  data.frame(product = character(), survey = character(), year = character(),
             quarter = character(), status = character(), n_rows = character(),
             fetched_utc = character(), seconds = character(), error = character())
}
cell_key <- function(p, s, y, q) paste(p, s, y, q, sep = "|")
done <- cell_key(manifest$product, manifest$survey, manifest$year,
                 manifest$quarter)[manifest$status %in% c("ok", "none")]

for (product in PRODUCTS) {
  out_dir <- file.path(ICES_DIR, product)
  dir.create(out_dir, showWarnings = FALSE)
  for (i in seq_len(nrow(catalog))) {
    s <- catalog$survey[i]; y <- catalog$year[i]; q <- catalog$quarter[i]
    if (cell_key(product, s, y, q) %in% done) next
    t0 <- Sys.time()
    d <- tryCatch(fetch_cell(product, s, y, q),
                  error = function(e) structure(list(), error = conditionMessage(e)))
    secs <- round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1)
    err <- attr(d, "error")
    if (!is.null(err)) {
      status <- "error"; n <- 0L
    } else if (is.data.frame(d) && nrow(d) > 0) {
      status <- "ok"; n <- nrow(d)
      nanoparquet::write_parquet(d, file.path(out_dir, sprintf("%s_%s_%d_Q%d.parquet",
                                                              product, s, y, q)))
    } else {
      # icesDatras returns NULL (CPUEL) or FALSE (FL) for a cell with no data.
      status <- "none"; n <- 0L
    }
    manifest <- manifest[cell_key(manifest$product, manifest$survey, manifest$year,
                                  manifest$quarter) != cell_key(product, s, y, q), ]
    manifest <- rbind(manifest, data.frame(
      product = product, survey = s, year = as.character(y), quarter = as.character(q),
      status = status, n_rows = as.character(n),
      fetched_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
      seconds = as.character(secs),
      error = if (is.null(err)) NA_character_ else gsub("[\t\r\n]+", " ", err)))
    utils::write.table(manifest, ICES_MANIFEST, sep = "\t", quote = FALSE,
                       row.names = FALSE, na = "NA")
    log_msg("[%-5s %-10s %d Q%d] %-5s %8d rows %6.1fs", product, s, y, q, status, n, secs)
  }
}

log_msg("FETCH complete")
print(table(manifest$product, manifest$status))

# ---- WRITE -------------------------------------------------------------------
if (any(manifest$status == "error")) {
  stop("Some cells failed to fetch; run this script again to retry them before ",
       "writing anything.", call. = FALSE)
}

source("data-raw/build_helpers.R")

hh_path <- file.path(DR_OUT, "HH.parquet")
if (!file.exists(hh_path)) {
  stop("No ", hh_path, ": run DATASET_products.R first; .id is resolved against it.",
       call. = FALSE)
}

ID_KEY <- list(
  CPUEL = c("Survey", "Year", "Quarter", "Platform", "Gear", "HaulNumber"),
  FL    = c("Survey", "Year", "Quarter", "Country", "Platform", "Gear", "HaulNumber")
)
# Codes that icesDatras types as integers in some cells and as text in others.
AS_TEXT <- c("Area", "SubArea")

hh <- duckdbfs::open_dataset(hh_path)

for (product in PRODUCTS) {
  check_cell_names(product)
  key <- ID_KEY[[product]]
  x <- duckdbfs::open_dataset(file.path(ICES_DIR, product), unify_schemas = TRUE) |>
    mutate(Year = as.integer(Year),
           across(any_of(AS_TEXT), as.character))

  # A short key resolves to an .id only where it names one haul in HH.
  crosswalk <- hh |>
    select(all_of(c(key, ".id"))) |>
    add_count(across(all_of(key)), name = ".n_hauls") |>
    filter(.n_hauls == 1L) |>
    select(-.n_hauls)

  out <- x |> left_join(crosswalk, by = key)
  dr_write(out, product)

  written <- duckdbfs::open_dataset(file.path(DR_OUT, paste0(product, ".parquet")))
  stopifnot(dr_n(written) == dr_n(x))
  s <- written |>
    summarise(rows = n(), with_id = sum(as.integer(!is.na(.id)), na.rm = TRUE),
              surveys = n_distinct(Survey), first = min(Year, na.rm = TRUE),
              last = max(Year, na.rm = TRUE)) |>
    collect()
  message(sprintf("  %s: %s rows, %d surveys, %d-%d; .id resolved on %.1f%% of rows",
                  product, format(s$rows, big.mark = ","), s$surveys, s$first, s$last,
                  100 * s$with_id / s$rows))
}

message("\nPublish with:")
dr_publish_hint(PRODUCTS)
