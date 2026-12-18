# Módulo genérico de formulario paginado (Atrás / Adelante / Enviar). Se alimenta de la especificación;
# los hooks on_leave (al avanzar de página) y on_submit (al enviar) los define cada formulario.
mod_form_ui <- function(id) {
  ns <- NS(id)
  tagList(uiOutput(ns("progress")), uiOutput(ns("page")), uiOutput(ns("nav")))
}

mod_form_server <- function(id, spec, paginas, opciones, base_ctx = reactive(list()), derive = identity,
                            on_leave = NULL, on_submit = NULL, on_photo_delete = NULL, submit_label = "Enviar", submit_when = NULL) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    rv <- reactiveValues(answers = list(), page = paginas$pagina_id[1], final = NULL, nonce = 0)
    seed <- sample.int(1e5, 1)   # semilla del orden aleatorio de opciones (fija durante la sesión)
    prev_sel <- new.env()
    ignored <- reactiveValues()   # subidas ya guardadas o descartadas (por slot): se ignoran aunque el input siga con ese archivo
    rows_of <- function(pid) spec[spec$pagina_id == pid, ]

    # Archivo seleccionado (según la fuente elegida) y todavía no guardado ni descartado
    pending_upload <- function(slot) {
      src <- input[[paste0(slot, "__src")]]
      if (is.null(src) || !nzchar(src)) return(NULL)
      up <- input[[paste0(slot, "__", if (src == "camara") "cam" else "file")]]
      if (!is.data.frame(up) || nrow(up) == 0) return(NULL)
      if (identical(ignored[[slot]], up$datapath[1])) return(NULL)
      up[1, , drop = FALSE]
    }
    consume_uploads <- function(rows) for (id in rows$id_pregunta[grepl("^fileInput", rows$input_type)]) for (sl in photo_slots(id)) {
      up <- pending_upload(sl); if (!is.null(up)) ignored[[sl]] <- up$datapath[1]
    }

    # Valores actuales de los inputs de una página (NULL si están vacíos)
    read_inputs <- function(rows) {
      vals <- list()
      for (i in seq_len(nrow(rows))) {
        r <- rows[i, ]; id <- r$id_pregunta
        if (r$input_type %in% INPUTS_INFO) next
        if (grepl("^fileInput", r$input_type)) {
          prev <- isolate(rv$answers[[id]])
          if (id == "fotos_adicionales") {
            ups <- lapply(seq_len(FOTOS_ADICIONALES_MAX), function(k) { u <- pending_upload(paste0(id, "__", k)); if (is.null(u)) NULL else cbind(u, slot = k) })
            ups <- do.call(rbind, ups)
            if (!is.null(ups)) { attr(ups, "existentes") <- if (is.character(prev)) prev else character(0); vals[[id]] <- ups } else vals[[id]] <- prev
          } else {
            up <- pending_upload(id)
            vals[[id]] <- if (!is.null(up)) up else prev
          }
          next
        }
        v <- input[[id]]
        if (is.null(v) || length(v) == 0 || (length(v) == 1 && is.na(v)) || (is.character(v) && all(!nzchar(v)))) next
        vals[[id]] <- v
      }
      vals
    }
    ctx_all <- reactive({
      rows <- rows_of(rv$page)
      ans <- utils::modifyList(rv$answers, read_inputs(rows))
      derive(make_ctx(spec, ans, base_ctx()))
    })
    vis_pages <- reactive(paginas_visibles(paginas, ctx_all()))
    page_title <- function(pid) paginas$titulo[paginas$pagina_id == pid]

    # ---- dibujo ----
    output$progress <- renderUI({
      vp <- vis_pages(); n <- nrow(vp); i <- match(rv$page, vp$pagina_id)
      if (!is.null(rv$final) || is.na(i)) return(NULL)
      shinyWidgets::progressBar(ns("pb"), value = i, total = n, status = "primary", size = "sm",
                                title = paste0("Paso ", i, " de ", n, ": ", page_title(rv$page)))
    })
    output$page <- renderUI({
      rv$nonce
      if (!is.null(rv$final)) return(rv$final)
      pid <- rv$page; rows <- rows_of(pid)
      rm(list = ls(prev_sel), envir = prev_sel)
      tagList(tags$h3(class = "page-title", page_title(pid)),
              render_page_items(ns, rows, isolate(rv$answers), opciones, isolate(ctx_all()), seed))
    })
    output$nav <- renderUI({
      if (!is.null(rv$final)) return(NULL)
      vp <- vis_pages(); i <- match(rv$page, vp$pagina_id)
      ultima <- !is.na(i) && i == nrow(vp)
      tags$div(class = "form-nav",
        if (!is.na(i) && i > 1) shinyWidgets::actionBttn(ns("back_btn"), "Atrás", icon = icon("arrow-left"), style = "gradient", color = "primary", size = "md") else tags$span(),
        if (ultima && !eval_cond(submit_when %||% "", ctx_all())) tags$span(class = "submit-hint", "Para enviar, completá la declaración final.")
        else shinyWidgets::actionBttn(ns("next_btn"), if (ultima) submit_label else "Adelante",
                                 icon = icon(if (ultima) "paper-plane" else "arrow-right"), style = "gradient", color = if (ultima) "success" else "primary", size = "md"))
    })
    # textos con {variables}
    walk_txt <- spec[spec$input_type == "texto" & grepl("\\{", spec$label), ]
    for (k in seq_len(nrow(walk_txt))) local({
      r <- walk_txt[k, ]
      output[[paste0("txt_", r$id_pregunta)]] <- renderUI(tags$div(class = "form-text", interpolate_html(r$label, ctx_all())))
    })
    # mostrar / ocultar según show_if
    observe({
      ctx <- ctx_all(); rows <- rows_of(rv$page)
      for (i in seq_len(nrow(rows))) {
        r <- rows[i, ]
        if (r$input_type %in% c("Automático", "Derivado")) next
        shinyjs::toggle(id = paste0("row_", r$id_pregunta), condition = eval_cond(r$show_if, ctx), anim = FALSE)
      }
    })
    # casillas con opción excluyente "ninguna" (actividades culturales): tildar "ninguna" destilda el resto y viceversa
    ning <- spec$id_pregunta[grepl("_ninguna_", spec$id_pregunta) & spec$input_type == "checkbox (matriz)"]
    for (nid in ning) local({
      nid <- nid; g <- spec$grupo[spec$id_pregunta == nid]; otros <- setdiff(spec$id_pregunta[spec$grupo == g], nid)
      observeEvent(input[[nid]], { if (isTRUE(input[[nid]])) for (o in otros) if (isTRUE(input[[o]])) shinyWidgets::updatePrettyCheckbox(session, o, value = FALSE) },
                   ignoreInit = TRUE, ignoreNULL = TRUE)
      for (o in otros) local({ o <- o
        observeEvent(input[[o]], { if (isTRUE(input[[o]]) && isTRUE(input[[nid]])) shinyWidgets::updatePrettyCheckbox(session, nid, value = FALSE) },
                     ignoreInit = TRUE, ignoreNULL = TRUE) })
    })
    # opciones excluyentes ("Ninguna de las anteriores")
    excl_rows <- spec[spec$multi & nzchar(spec$options), ]
    for (k in seq_len(nrow(excl_rows))) local({
      id <- excl_rows$id_pregunta[k]; ex <- exclusive_values(opciones, excl_rows$options[k])
      if (length(ex)) observeEvent(input[[id]], {
        sel <- input[[id]] %||% character(0)
        nuevo <- resolve_exclusive(sel, prev_sel[[id]], ex)
        prev_sel[[id]] <- nuevo
        if (!setequal(nuevo, sel)) shinyWidgets::updatePrettyCheckboxGroup(session, id, selected = nuevo)
      }, ignoreNULL = FALSE, ignoreInit = TRUE)
    })

    # ---- fotos: estado de cada slot (cargada / seleccionada) y "Eliminar imagen" ----
    foto_rows <- spec[grepl("^fileInput", spec$input_type), ]
    for (k in seq_len(nrow(foto_rows))) local({
      r <- foto_rows[k, ]; id <- r$id_pregunta; slots <- photo_slots(id)
      for (j in seq_along(slots)) local({
        sl <- slots[j]; idx <- j
        path_actual <- function() { a <- rv$answers[[id]]; if (!is.character(a)) NULL else if (id == "fotos_adicionales") a[idx][!is.na(a[idx])] else a[1] }
        output[[paste0(sl, "__estado")]] <- renderUI({
          p <- path_actual(); sel <- pending_upload(sl)
          if (!is.null(sel)) tagList(tags$div(class = "photo-ok", "Foto seleccionada: se guarda al apretar «Adelante»."),
                                     shinyWidgets::actionBttn(ns(paste0(sl, "__del")), "Eliminar imagen", icon = icon("trash"), style = "simple", color = "danger", size = "xs"))
          else if (length(p)) tagList(tags$div(class = "photo-ok", icon("circle-check"), " Foto cargada: ", tags$code(basename(p))),
                                      shinyWidgets::actionBttn(ns(paste0(sl, "__del")), "Eliminar imagen", icon = icon("trash"), style = "simple", color = "danger", size = "xs"))
        })
        observeEvent(input[[paste0(sl, "__del")]], {
          sel <- pending_upload(sl)
          if (!is.null(sel)) {                       # descartar una selección todavía no guardada
            ignored[[sl]] <- sel$datapath[1]
            shinyjs::reset(paste0(sl, "__file")); shinyjs::reset(paste0(sl, "__cam"))
            return()
          }
          p <- path_actual(); if (!length(p)) return()
          if (!is.null(on_photo_delete)) on_photo_delete(r, p)
          a <- rv$answers[[id]]
          rv$answers[[id]] <- if (id == "fotos_adicionales") { a <- a[-idx]; if (length(a)) a else NULL } else NULL
          showNotification("Imagen eliminada.", type = "message", duration = 3)
        }, ignoreInit = TRUE)
      })
    })

    # ---- navegación ----
    clear_errors <- function(rows) for (id in rows$id_pregunta) { shinyjs::html(paste0("err_", id), ""); shinyjs::removeClass(paste0("row_", id), "has-error") }
    merge_answers <- function(ans, rows, vals) {
      for (id in rows$id_pregunta[!rows$input_type %in% INPUTS_INFO]) ans[[id]] <- vals[[id]]
      ans
    }
    visible_vals <- function(rows, vals, ctx) {
      for (i in seq_len(nrow(rows))) if (!eval_cond(rows$show_if[i], ctx)) vals[[rows$id_pregunta[i]]] <- NULL
      vals
    }
    # Falla de un hook: error junto al campo (res$field_errors = list(id = "mensaje")) o aviso general
    show_failure <- function(res, rows) {
      fe <- res$field_errors
      if (length(fe) && all(names(fe) %in% rows$id_pregunta)) {
        for (id in names(fe)) { shinyjs::html(paste0("err_", id), fe[[id]]); shinyjs::addClass(paste0("row_", id), "has-error") }
        showNotification(res$msg %||% fe[[1]], type = "error", duration = 8)
        shinyjs::runjs(sprintf("var e=document.getElementById('%s'); if(e){e.scrollIntoView({behavior:'smooth',block:'center'});}", ns(paste0("row_", names(fe)[1]))))
      } else showNotification(res$msg %||% "No pudimos guardar. Probá de nuevo.", type = "error", duration = 8)
    }
    scroll_top <- function() shinyjs::runjs("window.scrollTo({top: 0, behavior: 'smooth'});")

    observeEvent(input$back_btn, {
      pid <- rv$page; rows <- rows_of(pid); ctx <- ctx_all()
      rv$answers <- merge_answers(rv$answers, rows, visible_vals(rows, read_inputs(rows), ctx))
      vp <- vis_pages(); i <- match(pid, vp$pagina_id)
      if (i > 1) { rv$page <- vp$pagina_id[i - 1]; scroll_top() }
    })
    observeEvent(input$next_btn, {
      pid <- rv$page; rows <- rows_of(pid); ctx <- ctx_all()
      clear_errors(rows)
      vals <- visible_vals(rows, read_inputs(rows), ctx)
      errs <- validate_page(rows, vals, ctx, opciones)
      if (nrow(errs)) {
        for (k in seq_len(nrow(errs))) {
          shinyjs::html(paste0("err_", errs$id[k]), errs$msg[k]); shinyjs::addClass(paste0("row_", errs$id[k]), "has-error")
        }
        showNotification("Revisá las preguntas marcadas en rojo.", type = "error", duration = 5)
        shinyjs::runjs(sprintf("var e=document.getElementById('%s'); if(e){e.scrollIntoView({behavior:'smooth',block:'center'});}", ns(paste0("row_", errs$id[1]))))
        return()
      }
      ans <- merge_answers(rv$answers, rows, vals)
      ctx2 <- derive(make_ctx(spec, ans, base_ctx()))
      vp <- paginas_visibles(paginas, ctx2); i <- match(pid, vp$pagina_id); ultima <- i == nrow(vp)
      res <- list(ok = TRUE)
      if (!is.null(on_leave)) {
        res <- on_leave(page_id = pid, page_idx = match(pid, paginas$pagina_id), rows = rows, answers = ans, ctx = ctx2)
        if (!isTRUE(res$ok)) { show_failure(res, rows); return() }
        if (!is.null(res$answers)) ans <- res$answers
        ctx2 <- derive(make_ctx(spec, ans, base_ctx()))
      }
      consume_uploads(rows)
      rv$answers <- ans
      if (isTRUE(res$finish)) { rv$final <- res$ui; scroll_top(); return() }
      if (ultima) {
        r2 <- if (is.null(on_submit)) list(ok = TRUE, ui = tags$p("Listo.")) else on_submit(answers = ans, ctx = ctx2)
        if (!isTRUE(r2$ok)) { show_failure(r2, rows); return() }
        rv$final <- r2$ui
      } else rv$page <- vp$pagina_id[i + 1]
      scroll_top()
    })

    list(
      load  = function(answers = list(), page = paginas$pagina_id[1]) { rv$answers <- answers; rv$page <- page; rv$final <- NULL; rv$nonce <- rv$nonce + 1 },
      answers = reactive(rv$answers), page = reactive(rv$page), ctx = ctx_all
    )
  })
}
