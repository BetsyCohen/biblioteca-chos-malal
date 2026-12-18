# Validación de una página. Devuelve un tibble(id, msg) con los errores (vacío si todo está bien).
is_empty <- function(x) {
  if (is.null(x) || length(x) == 0) return(TRUE)
  if (is.data.frame(x)) return(nrow(x) == 0)
  if (all(is.na(x))) return(TRUE)
  is.character(x) && all(!nzchar(trimws(x)))
}
INPUTS_INFO <- c("texto", "texto (ayuda)", "texto (destacado)", "video", "Automático", "Derivado")

validate_page <- function(rows, values, ctx, opciones, hoy = Sys.Date()) {
  errs <- list()
  add <- function(id, msg) errs[[length(errs) + 1]] <<- tibble::tibble(id = id, msg = msg)
  for (i in seq_len(nrow(rows))) {
    r <- rows[i, ]; id <- r$id_pregunta
    if (r$input_type %in% INPUTS_INFO) next
    visible <- eval_cond(r$show_if, ctx)
    if (!visible) next
    if (r$input_type == "checkbox (matriz)") next   # casillas: sin tildar = no; la obligatoriedad se controla por grupo (abajo)
    v <- values[[id]]
    obligatoria <- r$mandatory_type %in% c("Obligatoria", "Obligatoria si se muestra")
    if (is_empty(v) || (is.logical(v) && r$input_type %in% c("checkbox", "checkbox (matriz)") && FALSE)) {
      if (obligatoria) add(id, "Esta pregunta es obligatoria.")
      next
    }
    if (is.data.frame(v)) next     # archivos: se validan al guardarlos
    if (!is.na(r$val_min) && is.numeric(v) && any(v < r$val_min)) add(id, paste0("Tiene que ser como mínimo ", r$val_min, "."))
    if (!is.na(r$val_max) && is.numeric(v) && any(v > r$val_max)) add(id, paste0("Tiene que ser como máximo ", r$val_max, "."))
    if (nzchar(r$val_regex) && is.character(v) && !grepl(r$val_regex, trimws(v), perl = TRUE)) {
      add(id, switch(id, mail = "Escribí un mail válido (ej. nombre@correo.com).", celular = "Escribí solo números (con código de área).",
                     autor_nombre = "Usá el formato Apellido, nombre.", isbn = "El ISBN tiene 10 o 13 dígitos.", "Formato no válido."))
    }
    if (!is.na(r$val_maxchar) && is.character(v) && nchar(v) > r$val_maxchar) add(id, paste0("Máximo ", r$val_maxchar, " caracteres."))
    if (inherits(v, "Date")) {
      if (id == "fecha_nacimiento" && (v > hoy || v < hoy - 365.25 * 110)) add(id, "Revisá la fecha de nacimiento.")
    }
    if (r$multi && nzchar(r$options)) {
      ex <- exclusive_values(opciones, r$options)
      if (length(v) > 1 && any(v %in% ex)) add(id, "No podés combinar esa opción con otras.")
    }
    if (id == "isbn" && !is.na(r$val_regex) && is.character(v) && !isbn_ok(v)) add(id, "El dígito de control del ISBN no coincide.")
  }
  # preguntas de casillas (L6): obligatoria = al menos una tildada
  cb <- rows[rows$input_type == "checkbox (matriz)" & nzchar(rows$grupo) & rows$mandatory_type %in% c("Obligatoria", "Obligatoria si se muestra"), ]
  for (g in unique(cb$grupo)) {
    gr <- cb[cb$grupo == g, ]
    if (!eval_cond(gr$show_if[1], ctx)) next
    marcadas <- gr$id_pregunta[vapply(gr$id_pregunta, function(i) isTRUE(values[[i]]), logical(1))]
    if (!length(marcadas)) add(gr$id_pregunta[1], "Marcá al menos una opción (o la opción \"ninguna\").")
    ning <- marcadas[grepl("_ninguna_", marcadas)]
    if (length(ning) && length(setdiff(marcadas, ning))) add(gr$id_pregunta[1], "No podés marcar \"ninguna\" junto con otras opciones.")
  }
  # reglas entre campos
  nl <- values$n_libros_u12m; na <- values$n_libros_autor_arg_u12m
  if (!is_empty(nl) && !is_empty(na) && is.numeric(nl) && is.numeric(na) && na > nl)
    errs[[length(errs) + 1]] <- tibble::tibble(id = "n_libros_autor_arg_u12m", msg = "No pueden ser más que los libros que leíste.")
  if (!is.null(values$aceptacion_voluntariado) && identical(values$aceptacion_voluntariado, "no") && "aceptacion_voluntariado" %in% rows$id_pregunta)
    errs[[length(errs) + 1]] <- tibble::tibble(id = "aceptacion_voluntariado", msg = "Para completar el alta tenés que aceptar. Si no querés continuar, podés cerrar esta ventana.")
  if (length(errs)) dplyr::bind_rows(errs) else tibble::tibble(id = character(), msg = character())
}

isbn_ok <- function(x) {
  x <- toupper(gsub("[- ]", "", x)); ch <- strsplit(x, "")[[1]]
  if (length(ch) == 10) {
    d <- ifelse(ch == "X", 10, suppressWarnings(as.numeric(ch)))
    return(!anyNA(d) && sum(d * 10:1) %% 11 == 0 && !any(ch[1:9] == "X"))
  }
  if (length(ch) == 13) {
    d <- suppressWarnings(as.numeric(ch)); return(!anyNA(d) && sum(d * rep(c(1, 3), length.out = 13)) %% 10 == 0)
  }
  FALSE
}
