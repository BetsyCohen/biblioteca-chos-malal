# Dibujo de cada pregunta según input_type de la especificación. Usa shinyWidgets para un look más moderno.
SIN_RESPUESTA <- c("Elegí una opción" = "")
req_mark <- function(r) if (r$mandatory_type %in% c("Obligatoria", "Obligatoria si se muestra")) tags$span(class = "req", " *") else NULL
lbl <- function(r, text = r$label) tagList(text, req_mark(r))

# --- Fotos ---------------------------------------------------------------------------------------------
# Cada "slot" (una foto) tiene: selector de fuente (sin opción elegida al inicio), el input que corresponda
# ("Subir desde este equipo" o "Usar cámara", esta última con capture= para abrir la cámara en celulares y tablets)
# y un estado dinámico (foto cargada / seleccionada + "Eliminar imagen") que dibuja el servidor.
FOTOS_ADICIONALES_MAX <- 3L
photo_slots <- function(id) if (id == "fotos_adicionales") paste0(id, "__", seq_len(FOTOS_ADICIONALES_MAX)) else id

photo_slot <- function(ns, slot, label) {
  src <- paste0(slot, "__src")
  subir <- shiny::fileInput(ns(paste0(slot, "__file")), NULL, accept = "image/*", buttonLabel = "Elegir archivo", placeholder = "Ningún archivo")
  cam <- shiny::fileInput(ns(paste0(slot, "__cam")), NULL, accept = "image/*", buttonLabel = "Sacar foto", placeholder = "")
  cam <- htmltools::tagQuery(cam)$find("input")$filter(function(x, i) identical(x$attribs$type, "file"))$addAttrs(capture = "environment")$allTags()
  tags$div(class = "photo-slot",
    shinyWidgets::radioGroupButtons(ns(src), label = label, selected = character(0), justified = TRUE,
      choices = c("Subir desde este equipo" = "archivo", "Usar cámara" = "camara")),
    shiny::conditionalPanel(sprintf("input['%s'] == 'archivo'", ns(src)), subir),
    shiny::conditionalPanel(sprintf("input['%s'] == 'camara'", ns(src)), cam,
      tags$div(class = "muted", "En celulares y tablets se abre la cámara; en una computadora se abre el selector de archivos.")),
    shiny::uiOutput(ns(paste0(slot, "__estado"))))
}

photo_input <- function(ns, r, existente = NULL, multiple = FALSE) {
  id <- r$id_pregunta
  if (!multiple) return(tags$div(class = "photo-input", photo_slot(ns, id, lbl(r))))
  tags$div(class = "photo-input",
    tags$label(class = "control-label", lbl(r)),
    tags$div(class = "muted", paste0("Podés agregar un máximo de ", FOTOS_ADICIONALES_MAX, " fotos.")),
    lapply(seq_len(FOTOS_ADICIONALES_MAX), function(k) photo_slot(ns, paste0(id, "__", k), paste0("Foto adicional ", k))))
}

# Orden aleatorio (fijo dentro de una sesión) para evitar sesgo de orden; "Otro/Ninguna" quedan siempre al final
orden_aleatorio <- function(n, seed, key, fijo = rep(FALSE, n)) {
  old <- if (exists(".Random.seed", envir = globalenv())) get(".Random.seed", envir = globalenv()) else NULL
  on.exit(if (!is.null(old)) assign(".Random.seed", old, envir = globalenv()), add = TRUE)
  set.seed(as.integer(seed) * 7L + sum(utf8ToInt(key)) %% 100000L)
  o <- sample.int(n)
  o[order(fijo[o])]
}
FIJOS_AL_FINAL <- c("otro", "otros", "ninguna", "ns_nc")

render_item <- function(ns, r, value, opciones, ctx = list(), seed = 1) {
  id <- r$id_pregunta; t <- r$input_type
  ch <- if (nzchar(r$options)) choices_for(opciones, r$options) else NULL
  if (!is.null(ch) && identical(r$aleatorio, "TRUE")) ch <- ch[orden_aleatorio(length(ch), seed, id, unname(ch) %in% FIJOS_AL_FINAL)]
  switch(t,
    "texto"        = if (grepl("\\{", r$label)) shiny::uiOutput(ns(paste0("txt_", id))) else tags$div(class = "form-text", r$label),
    "texto (ayuda)" = tags$div(class = "form-text form-help", r$label),
    "texto (destacado)" = tags$div(class = "form-text form-destacado", r$label),
    "video"        = tags$div(class = "video-placeholder", tags$strong("Instructivo de limpieza"), tags$br(), "[Video / animación próximamente]"),
    "textInput"    = shiny::textInput(ns(id), lbl(r), value = value %||% "", width = "100%"),
    "textAreaInput" = shiny::textAreaInput(ns(id), lbl(r), value = value %||% "", rows = 3, width = "100%"),
    "numericInput" = shiny::numericInput(ns(id), lbl(r), value = if (is.null(value)) NA else value, min = if (is.na(r$val_min)) NA else r$val_min,
                                         max = if (is.na(r$val_max)) NA else r$val_max, width = "100%"),
    "dateInput (dd/mm/yyyy)" = suppressWarnings(shiny::dateInput(ns(id), lbl(r), value = if (is.null(value)) as.Date(NA) else as.Date(value), format = "dd/mm/yyyy",
                                         language = "es", startview = "decade", weekstart = 1, autoclose = TRUE,
                                         min = Sys.Date() - 365.25 * 110, max = Sys.Date(), width = "100%")),
    "radioButtons" = , "radioButtons (matriz)" = shinyWidgets::prettyRadioButtons(ns(id),
                          label = if (t == "radioButtons") lbl(r) else r$label_fila, choices = ch, selected = value %||% character(0),
                          status = "primary", shape = "round", fill = TRUE, inline = t == "radioButtons (matriz)" || length(ch) <= 2, width = "100%"),
    "selectizeInput" = , "selectInput" = shinyWidgets::pickerInput(ns(id), lbl(r), choices = c(SIN_RESPUESTA, ch), selected = value %||% "",
                          options = shinyWidgets::pickerOptions(liveSearch = length(ch) > 12, noneSelectedText = "Elegí una opción",
                                                                liveSearchPlaceholder = "Buscar...", size = 8), width = "100%"),
    "checkboxGroupInput" = shinyWidgets::prettyCheckboxGroup(ns(id), lbl(r), choices = ch, selected = value %||% character(0),
                          status = "primary", shape = "curve", fill = TRUE, width = "100%"),
    "checkbox (matriz)" = shinyWidgets::prettyCheckbox(ns(id), if (nzchar(r$label_fila)) r$label_fila else r$label, value = isTRUE(value),
                          status = "primary", shape = "curve", fill = TRUE, width = "100%"),
    "checkbox" = shinyWidgets::prettyCheckbox(ns(id), r$label, value = isTRUE(value), status = "primary", shape = "curve", fill = TRUE),
    "fileInput (imagen) + cámara" = photo_input(ns, r, value),
    "fileInput múltiple + cámara" = photo_input(ns, r, value, multiple = TRUE),
    tags$div(class = "form-text", paste("[tipo no soportado:", t, "]"))
  )
}

# Página completa: devuelve la lista de filas ya envueltas (con id para mostrar/ocultar y lugar para el error)
render_page_items <- function(ns, rows, answers, opciones, ctx, seed = 1) {
  out <- list(); prev_group <- ""; skip <- character(0)
  wrap <- function(id, inner, visible, extra = NULL)
    tags$div(id = ns(paste0("row_", id)), class = "form-item", style = if (!visible) "display:none" else NULL,
             inner, extra, tags$div(id = ns(paste0("err_", id)), class = "item-error"))
  for (i in seq_len(nrow(rows))) {
    r <- rows[i, ]; id <- r$id_pregunta
    if (id %in% skip || r$input_type %in% c("Automático", "Derivado")) next
    visible <- eval_cond(r$show_if, ctx)
    es_act <- grepl("^act_", id)
    # Pregunta con varias filas (L4 y L6): título de pregunta + filas, todo en un bloque que se oculta junto
    if (nzchar(r$grupo)) {
      g <- rows[rows$grupo == r$grupo, ]; skip <- c(skip, g$id_pregunta[-1])
      items <- lapply(seq_len(nrow(g)), function(k) {
        gk <- g[k, ]
        tags$div(class = "matriz-fila", render_item(ns, gk, answers[[gk$id_pregunta]], opciones, ctx, seed),
                 if (k > 1) tags$div(id = ns(paste0("err_", gk$id_pregunta)), class = "item-error"))
      })
      if (identical(r$aleatorio, "TRUE")) items <- items[orden_aleatorio(length(items), seed, r$grupo, tolower(g$label_fila) %in% FIJOS_AL_FINAL | grepl("_ninguna_", g$id_pregunta))]
      out[[length(out) + 1]] <- wrap(id, tagList(tags$label(class = "control-label group-label", lbl(r, r$grupo)), tags$div(class = if (length(items) >= 8) "matriz-cols" else NULL, items)), visible)
      next
    }
    if (nzchar(r$grupo) && r$grupo != prev_group) out[[length(out) + 1]] <- tags$h5(class = "group-title", r$grupo)
    prev_group <- r$grupo
    inner <- render_item(ns, r, answers[[id]], opciones, ctx, seed)
    out[[length(out) + 1]] <- wrap(id, inner, visible)
  }
  out
}
# ids de inputs de una fila (las fotos tienen varios por foto)
input_ids <- function(r) {
  if (grepl("^fileInput", r$input_type)) as.vector(outer(photo_slots(r$id_pregunta), c("__src", "__file", "__cam"), paste0)) else r$id_pregunta
}
