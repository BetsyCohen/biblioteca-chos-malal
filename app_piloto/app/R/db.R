# Acceso a la base. Todo con DBI genérico (sqlInterpolate / dbQuoteLiteral) para no armar SQL con paste de valores.
db_pool <- function(cfg) {
  pool::dbPool(RPostgres::Postgres(), host = cfg$db$host, port = cfg$db$port, dbname = cfg$db$dbname,
               user = cfg$db$user, password = cfg$db$password, minSize = 1, maxSize = 5)
}
db_get  <- function(con, sql, ...) DBI::dbGetQuery(con, DBI::sqlInterpolate(DBI::ANSI(), sql, ...)) |> tibble::as_tibble()
db_exec <- function(con, sql, ...) DBI::dbExecute(con, DBI::sqlInterpolate(DBI::ANSI(), sql, ...))
db_tx <- function(con, fn) {
  if (inherits(con, "Pool")) pool::poolWithTransaction(con, fn) else DBI::dbWithTransaction(con, fn(con))
}
qid  <- function(con, x) as.character(DBI::dbQuoteIdentifier(DBI::ANSI(), x))
qlit <- function(con, x) {
  # lógicos explícitos (independiente del driver); NA -> NULL; fechas como texto ISO
  if (length(x) != 1 || is.na(x)) return("NULL")
  if (is.logical(x)) return(if (x) "TRUE" else "FALSE")
  if (inherits(x, "Date")) return(as.character(DBI::dbQuoteString(DBI::ANSI(), format(x, "%Y-%m-%d"))))
  if (is.numeric(x)) return(format(x, scientific = FALSE, trim = TRUE))
  as.character(DBI::dbQuoteString(DBI::ANSI(), as.character(x)))
}

# INSERT ... ON CONFLICT DO UPDATE a partir de una lista nombrada de valores ya tipados (NA -> NULL)
db_upsert <- function(con, table, values, conflict) {
  cols <- names(values)
  vals <- vapply(values, function(v) qlit(con, v), character(1))
  upd  <- setdiff(cols, conflict)
  sql <- paste0("INSERT INTO ", qid(con, table), " (", paste(qid(con, cols), collapse = ", "), ") VALUES (",
                paste(vals, collapse = ", "), ") ON CONFLICT (", paste(qid(con, conflict), collapse = ", "), ") ",
                if (length(upd)) paste0("DO UPDATE SET ", paste(paste0(qid(con, upd), " = EXCLUDED.", qid(con, upd)), collapse = ", "))
                else "DO NOTHING")
  DBI::dbExecute(con, sql)
}
db_update <- function(con, table, values, key) {
  if (!length(values)) return(invisible(0L))
  sets <- paste(paste0(qid(con, names(values)), " = ", vapply(values, function(v) qlit(con, v), character(1))), collapse = ", ")
  where <- paste(paste0(qid(con, names(key)), " = ", vapply(key, function(v) qlit(con, v), character(1))), collapse = " AND ")
  DBI::dbExecute(con, paste0("UPDATE ", qid(con, table), " SET ", sets, " WHERE ", where))
}
