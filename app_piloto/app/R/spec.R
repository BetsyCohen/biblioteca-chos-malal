# Lectura de la especificación (generada desde draft_formularios.xlsx con tools/build_spec.py)
spec_dir <- function() if (dir.exists("spec")) "spec" else file.path("app", "spec")
read_spec <- function(form) {
  readr::read_csv(file.path(spec_dir(), paste0(form, "_spec.csv")), col_types = readr::cols(.default = "c"),
                  na = character(), progress = FALSE) |>
    dplyr::mutate(across(c(val_min, val_max, val_maxchar), ~ suppressWarnings(as.numeric(.x))),
                  multi = multi == "TRUE")
}
read_paginas <- function(form) {
  readr::read_csv(file.path(spec_dir(), "paginas.csv"), col_types = readr::cols(.default = "c"), na = character(), progress = FALSE) |>
    dplyr::filter(.data$form == !!form) |> dplyr::mutate(orden = as.integer(orden)) |> dplyr::arrange(orden)
}
read_opciones <- function() {
  readr::read_csv(file.path(spec_dir(), "opciones.csv"), col_types = readr::cols(.default = "c"), na = character(), progress = FALSE) |>
    dplyr::mutate(orden = as.integer(orden), exclusiva = exclusiva == "TRUE") |> dplyr::arrange(list_id, orden)
}
# choices para los widgets: vector con nombres = etiquetas, valores = códigos
choices_for <- function(opciones, list_id) {
  o <- opciones[opciones$list_id == list_id, ]
  stats::setNames(o$value, o$label)
}
exclusive_values <- function(opciones, list_id) opciones$value[opciones$list_id == list_id & opciones$exclusiva]

# ---- condiciones show_if (expresiones R de la planilla) ----
spec_ids <- function(spec) unique(spec$id_pregunta)
make_ctx <- function(spec, answers, extra = list()) {
  ids <- spec_ids(spec)
  base <- stats::setNames(vector("list", length(ids)), ids)
  bool_ids <- spec$id_pregunta[spec$input_type %in% c("checkbox", "checkbox (matriz)")]
  for (i in bool_ids) base[[i]] <- FALSE
  for (n in names(answers)) if (!is.null(answers[[n]])) base[[n]] <- answers[[n]]
  for (n in names(extra)) base[[n]] <- extra[[n]]
  base
}
eval_cond <- function(expr, ctx) {
  if (is.null(expr) || is.na(expr) || !nzchar(expr)) return(TRUE)
  isTRUE(tryCatch(eval(parse(text = expr), envir = list2env(ctx, parent = baseenv())), error = function(e) FALSE))
}
# Reemplaza {variable} en textos por su valor (versión HTML)
interpolate_html <- function(text, ctx) {
  parts <- regmatches(text, gregexpr("\\{[A-Za-z_0-9]+\\}", text))[[1]]
  if (!length(parts)) return(shiny::HTML(htmltools::htmlEscape(text)))
  out <- htmltools::htmlEscape(text)
  for (p in unique(parts)) {
    v <- ctx[[gsub("[{}]", "", p)]]
    out <- gsub(p, paste0("<strong>", htmltools::htmlEscape(as.character(v %||% "…")), "</strong>"), out, fixed = TRUE)
  }
  shiny::HTML(out)
}
