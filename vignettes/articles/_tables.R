# Reads inst/obus-tables.yaml, and opus's dictionary for the columns carried
# from the exchange tables, for tables.qmd and catch-tables.qmd. Needs obus,
# opus and yaml, and no network.

.read_tables <- function(file, package) {
  d <- yaml::read_yaml(system.file(file, package = package, mustWork = TRUE))
  named <- function(x) stats::setNames(x, vapply(x, `[[`, "", "name"))
  lapply(named(d$tables), function(t) {
    t$columns <- named(t$columns)
    t
  })
}
OBUS <- .read_tables("obus-tables.yaml", "obus")
OPUS <- .read_tables("DATRAS-imbus.yaml", "opus")

squash <- function(x) trimws(gsub("[[:space:]]+", " ", paste(x, collapse = " ")))

# The columns that identify a row: the table's "Key:" line, else primary_key
key_of <- function(table) {
  t <- OBUS[[table]]
  d <- squash(t$details)
  if (grepl("^Key: ", d)) return(strsplit(sub("^Key: (.*)\\.$", "\\1", d), ", ")[[1]])
  names(Filter(function(x) "primary_key" %in% unlist(x$constraints), t$columns))
}

# The opus field a column is carried from, as c(table, field), or NULL
datras_field <- function(col) {
  d <- squash(col$details)
  if (!grepl("^DATRAS field: ", d)) return(NULL)
  strsplit(sub("^DATRAS field: (.*)\\.$", "\\1", d), ".", fixed = TRUE)[[1]]
}
opus_link <- function(ref) {
  sprintf("[`%s` in opus](https://einarhjorleifsson.github.io/opus/articles/dictionary-%s.html#%s)",
          ref[2], tolower(ref[1]), tolower(ref[2]))
}

.type_words <- c(string = "text", enum = "code", boolean = "yes/no",
                 "number(quantity)" = "number", "number(ordinal)" = "number",
                 "number(id)" = "number")

meaning_of <- function(col) if (is.null(col)) "**undocumented**" else squash(col$description)

# One table's columns, for knitr::kable()
column_table <- function(table) {
  cols <- OBUS[[table]]$columns
  key  <- key_of(table)
  data.frame(
    Column  = sprintf("`%s`", names(cols)),
    Type    = unname(.type_words[vapply(cols, `[[`, "", "type")]),
    Unit    = vapply(cols, function(x) if (is.null(x$units)) "" else x$units, ""),
    Key     = ifelse(names(cols) %in% key, "*", ""),
    Meaning = vapply(cols, function(x) {
      ref <- datras_field(x)
      paste0(meaning_of(x), if (!is.null(ref)) paste0(" (", opus_link(ref), ")"))
    }, ""),
    row.names = NULL, check.names = FALSE)
}

# A column's codes: from obus's YAML, or opus's where the column is DATRAS's own
code_table <- function(table, column) {
  col <- OBUS[[table]]$columns[[column]]
  ref <- datras_field(col)
  v <- if (is.null(ref)) col$values else OPUS[[ref[1]]]$columns[[ref[2]]]$values
  stopifnot(length(v) > 0, !is.null(names(v)))
  n <- suppressWarnings(as.numeric(names(v)))
  o <- if (is.null(ref)) seq_along(v) else order(is.na(n), n, names(v))
  data.frame(Code = sprintf("`%s`", names(v)), Meaning = vapply(v, squash, ""),
             row.names = NULL)[o, ]
}
