# Guardado y lectura de respuestas. El mapeo pregunta -> tabla/columna sale de la especificación (columnas `tabla`, `columna`, `tipo_dato`).
TYPED_NA <- list(text = NA_character_, integer = NA_integer_, numeric = NA_real_, date = as.Date(NA), boolean = NA)
convert_value <- function(v, tipo) {
  if (is.null(v) || length(v) == 0 || is_empty(v)) return(TYPED_NA[[tipo]])
  switch(tipo, text = as.character(v[[1]]), integer = as.integer(v[[1]]), numeric = as.numeric(v[[1]]),
         date = as.Date(v[[1]]), boolean = as.logical(v[[1]]))
}
# Las respuestas de preguntas que quedaron ocultas por una condición se descartan
clean_answers <- function(spec, answers, ctx) {
  for (i in seq_len(nrow(spec))) {
    r <- spec[i, ]
    if (!eval_cond(r$show_if, ctx)) answers[[r$id_pregunta]] <- NULL
  }
  answers
}
is_derived <- function(rows) rows$input_type == "Derivado"
value_source <- function(r, answers, ctx) if (r$input_type == "Derivado") ctx[[r$id_pregunta]] else answers[[r$id_pregunta]]
table_values <- function(rows, answers, ctx) {
  vals <- list()
  for (i in seq_len(nrow(rows))) {
    r <- rows[i, ]
    vals[[r$columna]] <- convert_value(value_source(r, answers, ctx), r$tipo_dato)
  }
  vals
}

# ---------------- alta ----------------
mail_exists <- function(con, mail, except_id = NA_integer_) {
  n <- db_get(con, "SELECT count(*) AS n FROM voluntario WHERE lower(mail) = lower(?m) AND (?ex IS NULL OR volunteer_id <> ?ex)", m = trimws(mail), ex = except_id)$n
  n > 0
}
create_voluntario <- function(con, spec, opciones, answers, cfg) {
  ctx <- make_ctx(spec, answers)
  answers <- clean_answers(spec, answers, ctx)
  pin <- gen_pin()
  vals <- list(pin_hash = hash_pin(pin), es_piloto = identical(cfg$env, "piloto"))
  rows <- spec[spec$tabla == "voluntario", ]
  for (i in seq_len(nrow(rows))) {
    r <- rows[i, ]
    if (r$multi) {
      opts <- setdiff(opciones$value[opciones$list_id == r$options], "ninguna")
      sel <- answers[[r$id_pregunta]] %||% character(0)
      for (o in opts) vals[[paste0("salud_", o)]] <- o %in% sel
    } else {
      v <- answers[[r$id_pregunta]]
      if (is.character(v)) v <- trimws(v)
      vals[[r$columna]] <- convert_value(v, r$tipo_dato)
    }
  }
  sql <- paste0("INSERT INTO voluntario (", paste(qid(con, names(vals)), collapse = ", "), ") VALUES (",
                paste(vapply(vals, function(v) qlit(con, v), character(1)), collapse = ", "), ") RETURNING volunteer_id")
  id <- DBI::dbGetQuery(con, sql)$volunteer_id
  list(id = as.integer(id), pin = pin)
}

# ---------------- libro ----------------
parse_tejuelo <- function(x) {
  n <- suppressWarnings(as.integer(sub(".*?(\\d+)\\D*$", "\\1", x %||% "", perl = TRUE)))
  if (is.na(n)) NA_integer_ else n
}
reserve_book_id <- function(con) as.integer(DBI::dbGetQuery(con, "SELECT nextval(pg_get_serial_sequence('libro','book_id')) AS id")$id)

start_relevamiento <- function(con, book_id, volunteer_id, cfg) {
  db_upsert(con, "libro", list(book_id = book_id, creado_por = volunteer_id), "book_id")
  r <- DBI::dbGetQuery(con, paste0("INSERT INTO relevamiento (book_id, volunteer_id, es_piloto) VALUES (", book_id, ", ", volunteer_id, ", ",
                                   qlit(con, identical(cfg$env, "piloto")), ") RETURNING relevamiento_id"))
  as.integer(r$relevamiento_id)
}
descartar_libro <- function(con, book_id, volunteer_id, caja_color) {
  db_upsert(con, "libro", list(book_id = book_id, creado_por = volunteer_id, caja_color = caja_color, estado = "descartado"), "book_id")
}

# Pasa los archivos subidos a rutas guardadas. Devuelve `answers` con rutas (character) en lugar de data.frames
process_uploads <- function(cfg, rows, answers, book_id) {
  for (i in seq_len(nrow(rows))) {
    r <- rows[i, ]; id <- r$id_pregunta
    if (!grepl("^fileInput", r$input_type)) next
    v <- answers[[id]]
    if (is.data.frame(v)) {
      if (id == "fotos_adicionales") {
        # el slot k de la pantalla corresponde a la posición k de la lista; una subida nueva reemplaza a la de ese slot
        existentes <- attr(v, "existentes") %||% character(0)
        items <- rep(NA_character_, FOTOS_ADICIONALES_MAX); items[seq_along(existentes)] <- existentes
        token <- format(Sys.time(), "%H%M%S")
        for (k in seq_len(nrow(v))) {
          sl <- v$slot[k]
          nuevo <- store_photo(cfg, v[k, ], book_id, "adicional", orden = paste0(token, sl))
          if (is.null(nuevo)) next
          if (!is.na(items[sl])) unlink(file.path(cfg$fotos_dir, items[sl]))
          items[sl] <- nuevo
        }
        answers[[id]] <- items[!is.na(items)]
      } else {
        tipo <- sub("^foto_", "", id)
        answers[[id]] <- store_photo(cfg, v, book_id, tipo)
      }
    }
  }
  answers
}

save_libro_page <- function(con, rows, answers, ctx, book_id, relevamiento_id, volunteer_id, page_idx) {
  rows <- rows[rows$tabla != "", ]
  db_tx(con, function(cn) {
    for (tb in c("libro", "relevamiento", "relevamiento_regular", "relevamiento_ampliado")) {
      rr <- rows[rows$tabla == tb, ]
      vals <- if (nrow(rr)) table_values(rr, answers, ctx) else list()
      if (tb == "libro") db_upsert(cn, "libro", c(list(book_id = book_id, creado_por = volunteer_id), vals), "book_id")
      if (tb == "relevamiento") db_update(cn, "relevamiento", c(vals, list(ultima_pagina = as.integer(page_idx))), list(relevamiento_id = relevamiento_id))
      if (tb %in% c("relevamiento_regular", "relevamiento_ampliado") && length(vals))
        db_upsert(cn, tb, c(list(relevamiento_id = relevamiento_id), vals), "relevamiento_id")
    }
    for (i in which(rows$tabla == "respuesta_multiple")) {
      p <- rows$id_pregunta[i]; sel <- answers[[p]] %||% character(0)
      DBI::dbExecute(cn, paste0("DELETE FROM respuesta_multiple WHERE relevamiento_id = ", relevamiento_id, " AND pregunta = ", qlit(cn, p)))
      for (s in sel) DBI::dbExecute(cn, paste0("INSERT INTO respuesta_multiple (relevamiento_id, pregunta, valor) VALUES (", relevamiento_id, ", ", qlit(cn, p), ", ", qlit(cn, s), ")"))
    }
    for (i in which(rows$tabla == "foto_adicional")) {
      paths <- answers[[rows$id_pregunta[i]]] %||% character(0)
      DBI::dbExecute(cn, paste0("DELETE FROM foto_adicional WHERE relevamiento_id = ", relevamiento_id))
      for (k in seq_along(paths)) DBI::dbExecute(cn, paste0("INSERT INTO foto_adicional (relevamiento_id, orden, archivo_path) VALUES (", relevamiento_id, ", ", k, ", ", qlit(cn, paths[k]), ")"))
    }
  })
  invisible(TRUE)
}

finalizar_relevamiento <- function(con, book_id, relevamiento_id) {
  db_tx(con, function(cn) {
    DBI::dbExecute(cn, paste0("UPDATE relevamiento SET estado = 'enviado', date_eval_end = now() WHERE relevamiento_id = ", relevamiento_id))
    DBI::dbExecute(cn, paste0("UPDATE libro SET estado = 'relevado' WHERE book_id = ", book_id))
  })
}

# Retoma un libro en curso. Devuelve list(ok, msg, ...) y, si ok, las respuestas ya guardadas
load_libro_state <- function(con, spec, book_id, volunteer_id) {
  if (is.na(book_id)) return(list(ok = FALSE, msg = "No pudimos leer el número del tejuelo. Escribí el código completo (por ejemplo naranja_123) o solo el número."))
  lib <- DBI::dbGetQuery(con, paste0("SELECT * FROM libro WHERE book_id = ", book_id))
  if (nrow(lib) == 0) return(list(ok = FALSE, msg = "No encontramos un libro con ese número de tejuelo."))
  if (lib$estado == "descartado") return(list(ok = FALSE, msg = "Ese libro fue separado para donación y no se relevó."))
  rel <- DBI::dbGetQuery(con, paste0("SELECT * FROM relevamiento WHERE book_id = ", book_id, " ORDER BY relevamiento_id DESC LIMIT 1"))
  if (nrow(rel) == 0) return(list(ok = FALSE, msg = "Ese libro no tiene un relevamiento iniciado."))
  if (rel$volunteer_id != volunteer_id) return(list(ok = FALSE, msg = "Ese libro lo empezó otra persona. Hablá con tu coordinador/a."))
  if (rel$estado == "enviado") return(list(ok = FALSE, msg = "Ese libro ya fue enviado. No hace falta volver a cargarlo."))
  rid <- rel$relevamiento_id
  reg <- DBI::dbGetQuery(con, paste0("SELECT * FROM relevamiento_regular WHERE relevamiento_id = ", rid))
  amp <- DBI::dbGetQuery(con, paste0("SELECT * FROM relevamiento_ampliado WHERE relevamiento_id = ", rid))
  mult <- DBI::dbGetQuery(con, paste0("SELECT pregunta, valor FROM respuesta_multiple WHERE relevamiento_id = ", rid))
  adic <- DBI::dbGetQuery(con, paste0("SELECT archivo_path FROM foto_adicional WHERE relevamiento_id = ", rid, " ORDER BY orden"))
  src <- list(libro = lib, relevamiento = rel, relevamiento_regular = reg, relevamiento_ampliado = amp)
  answers <- list()
  for (i in seq_len(nrow(spec))) {
    r <- spec[i, ]
    if (r$tabla == "" || r$input_type == "Derivado") next
    if (r$tabla %in% names(src)) {
      d <- src[[r$tabla]]
      if (nrow(d) && r$columna %in% names(d) && !is.na(d[[r$columna]][1])) answers[[r$id_pregunta]] <- d[[r$columna]][1]
    } else if (r$tabla == "respuesta_multiple") {
      v <- mult$valor[mult$pregunta == r$id_pregunta]
      if (length(v)) answers[[r$id_pregunta]] <- v
    } else if (r$tabla == "foto_adicional" && nrow(adic)) answers[[r$id_pregunta]] <- adic$archivo_path
  }
  list(ok = TRUE, answers = answers, book_id = as.integer(book_id), relevamiento_id = as.integer(rid), ultima_pagina = rel$ultima_pagina)
}

# ---------------- mis datos ----------------
CONTACT_COLS <- c("nombre", "apellido", "celular", "mail")
get_voluntario <- function(con, id) {
  DBI::dbGetQuery(con, paste0("SELECT * FROM voluntario WHERE volunteer_id = ", as.integer(id)))
}
update_contact <- function(con, id, nombre, apellido, celular, mail) {
  db_update(con, "voluntario", list(nombre = trimws(nombre), apellido = trimws(apellido),
                                    celular = if (is_empty(celular)) NA_character_ else trimws(celular), mail = trimws(mail)),
            list(volunteer_id = as.integer(id)))
}

# Elimina una foto del disco y de la base (path relativo a FOTOS_DIR). `row` es la fila de la especificación de la foto.
delete_foto <- function(con, cfg, row, relevamiento_id, path) {
  if (is.null(path) || is.na(path) || !nzchar(path)) return(invisible(FALSE))
  unlink(file.path(cfg$fotos_dir, path))
  if (!is.null(relevamiento_id)) {
    if (row$tabla == "foto_adicional")
      DBI::dbExecute(con, paste0("DELETE FROM foto_adicional WHERE relevamiento_id = ", as.integer(relevamiento_id), " AND archivo_path = ", qlit(con, path)))
    else db_update(con, "relevamiento", setNames(list(NA_character_), row$columna), list(relevamiento_id = as.integer(relevamiento_id)))
  }
  invisible(TRUE)
}

# ---------------- mis libros ----------------
# Libros cargados por un voluntario: tejuelo, título, estado y fecha de fin (descartados: fecha en que se descartaron)
list_libros <- function(con, volunteer_id) {
  DBI::dbGetQuery(con, paste0("
    SELECT l.book_id, l.caja_color, l.tejuelo_codigo, l.titulo, l.estado AS estado_libro, l.creado,
           r.estado AS estado_rel, r.date_eval_start, r.date_eval_end
    FROM libro l
    LEFT JOIN LATERAL (SELECT estado, date_eval_start, date_eval_end FROM relevamiento r WHERE r.book_id = l.book_id AND r.volunteer_id = ", as.integer(volunteer_id), "
                       ORDER BY relevamiento_id DESC LIMIT 1) r ON TRUE
    WHERE l.creado_por = ", as.integer(volunteer_id), " ORDER BY l.book_id DESC")) |> tibble::as_tibble()
}
