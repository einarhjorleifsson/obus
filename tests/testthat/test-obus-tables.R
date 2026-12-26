# inst/obus-tables.yaml is the only description of the derived tables that the
# articles read. These tests keep it to the published columns and keys.
#
# PUBLISHED_SCHEMA and PUBLISHED_GRAIN live in test-published-schema.R; that file
# is parsed, not sourced, so its tests do not run twice.

published <- local({
  env <- new.env()
  for (e in parse(test_path("test-published-schema.R"))) {
    if (is.call(e) && identical(e[[1]], as.name("<-")) &&
        as.character(e[[2]])[1] %in% c("PUBLISHED_SCHEMA", "PUBLISHED_GRAIN")) eval(e, env)
  }
  env
})

read_dict <- function(file, package) {
  skip_if_not_installed("yaml")
  d <- yaml::read_yaml(system.file(file, package = package, mustWork = TRUE))
  names(d$tables) <- vapply(d$tables, `[[`, "", "name")
  lapply(d$tables, function(t) {
    names(t$columns) <- vapply(t$columns, `[[`, "", "name")
    t
  })
}
details <- function(x) trimws(gsub("[[:space:]]+", " ", paste(x$details, collapse = " ")))

test_that("every derived table and column is described, in the published order", {
  dict <- read_dict("obus-tables.yaml", "obus")
  expect_setequal(names(dict), names(published$PUBLISHED_SCHEMA))
  for (tbl in names(published$PUBLISHED_SCHEMA)) {
    expect_identical(names(dict[[tbl]]$columns), published$PUBLISHED_SCHEMA[[tbl]], info = tbl)
    expect_true(nzchar(dict[[tbl]]$description), info = tbl)
    for (col in dict[[tbl]]$columns) {
      expect_true(!is.null(col$description) && nzchar(col$description),
                  info = paste(tbl, col$name))
    }
  }
})

test_that("the dictionary is plain ASCII", {
  # Outside a UTF-8 session yaml::read_yaml() stops, with only a warning, at the
  # first character it cannot read, and the rest of the tables go missing.
  f <- system.file("obus-tables.yaml", package = "obus", mustWork = TRUE)
  expect_false(any(readBin(f, "raw", file.size(f)) > as.raw(127)))
})

test_that("the keys in the dictionary are the published ones", {
  dict <- read_dict("obus-tables.yaml", "obus")
  for (tbl in names(dict)) {
    d <- details(dict[[tbl]])
    key <- if (grepl("^Key: ", d)) {
      strsplit(sub("^Key: (.*)\\.$", "\\1", d), ", ")[[1]]
    } else {
      names(Filter(function(x) "primary_key" %in% unlist(x$constraints), dict[[tbl]]$columns))
    }
    expect_setequal(key, published$PUBLISHED_GRAIN[[tbl]])
  }
})

test_that("a column carried from DATRAS names a field opus has", {
  dict <- read_dict("obus-tables.yaml", "obus")
  opus <- read_dict("DATRAS-imbus.yaml", "opus")
  refs <- unlist(lapply(dict, function(t) lapply(t$columns, details)))
  refs <- refs[nzchar(refs)]
  expect_gt(length(refs), 0)
  expect_match(refs, "^DATRAS field: [A-Z]{2}\\.\\w+\\.$")
  for (r in strsplit(sub("^DATRAS field: (.*)\\.$", "\\1", refs), ".", fixed = TRUE)) {
    expect_true(r[2] %in% names(opus[[r[1]]]$columns), info = paste(r, collapse = "."))
  }
})

test_that("the published codes are the documented ones", {
  skip_on_cran()
  skip_if_offline()
  dict <- read_dict("obus-tables.yaml", "obus")
  for (tbl in names(dict)) for (col in dict[[tbl]]$columns) {
    if (is.null(col$values)) next
    got <- tryCatch(dr_con(tbl) |> dplyr::distinct(.data[[col$name]]) |> dplyr::pull(1),
                    error = function(e) NULL)
    skip_if(is.null(got), paste("could not reach the published", tbl))
    expect_in(got, names(col$values))
  }
})
