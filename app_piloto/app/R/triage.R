# Variables derivadas del libro y reglas de triage (ver hoja de especificación y obs. B-01)
PATOLOGIAS <- c("moho", "insectos_vivos", "otros_organismos")

derive_libro <- function(ctx) {
  ctx$tejuelo_codigo <- if (!is.null(ctx$caja_color) && !is.null(ctx$book_id)) paste(ctx$caja_color, ctx$book_id, sep = "_") else NULL
  pat <- ctx$patologias
  car <- ctx$caracteristicas_especiales
  tiene_pat <- if (is.null(pat)) NULL else any(pat %in% PATOLOGIAS)
  ctx$tiene_patologia <- tiene_pat
  ctx$es_fragil <- if (is.null(tiene_pat)) NULL else if (tiene_pat) NA else identical(ctx$fragil, "si")
  ctx$tiene_caracteristicas_especiales <- if (is.null(car)) NULL else !("ninguna" %in% car)
  listo <- !is.null(pat) && !is.null(car) && (isTRUE(tiene_pat) || !is.null(ctx$fragil))
  ctx$tipo_relevamiento <- if (!listo) NULL else if (isTRUE(tiene_pat)) "cuarentena"
                           else if (isTRUE(ctx$es_fragil) || isTRUE(ctx$tiene_caracteristicas_especiales)) "ampliado" else "regular"
  ctx
}

# Páginas visibles del formulario dado un contexto
paginas_visibles <- function(paginas, ctx) {
  paginas[vapply(paginas$show_if, eval_cond, logical(1), ctx = ctx), ]
}

# Dado lo que había seleccionado antes y lo que hay ahora, resuelve las opciones excluyentes ("Ninguna de las anteriores")
resolve_exclusive <- function(sel, prev, excl) {
  sel <- sel %||% character(0); prev <- prev %||% character(0)
  if (!length(excl) || !any(sel %in% excl) || length(sel) < 2) return(sel)
  nuevos <- setdiff(sel, prev)
  if (any(nuevos %in% excl)) return(intersect(nuevos, excl)[1])   # eligió una excluyente: quedan solo ella
  setdiff(sel, excl)                                              # eligió otra opción: se saca la excluyente
}
