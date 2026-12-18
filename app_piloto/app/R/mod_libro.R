mod_libro_ui <- function(id) {
  ns <- NS(id)
  tags$div(class = "card-box", mod_form_ui(ns("form")))
}

# user: reactive(list(id, nombre, ...)). Devuelve list(start_new, resume, otro, inicio)
mod_libro_server <- function(id, con, cfg, spec, paginas, opciones, user) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    rv <- reactiveValues(book_id = NA_integer_, relevamiento_id = NULL)
    base_ctx <- reactive(list(book_id = rv$book_id, nombre_voluntario = user()$nombre))

    final_buttons <- tags$div(class = "final-buttons",
      shinyWidgets::actionBttn(ns("otro"), "Cargar otro libro", icon = icon("plus"), style = "gradient", color = "primary"),
      shinyWidgets::actionBttn(ns("inicio"), "Volver al inicio", style = "simple", color = "primary"))

    on_leave <- function(page_id, page_idx, rows, answers, ctx) {
      tryCatch({
        if (page_id == "identificacion" && isTRUE(ctx$caja_color %in% c("azul", "negra"))) {
          descartar_libro(con, rv$book_id, user()$id, ctx$caja_color)
          return(list(ok = TRUE, finish = TRUE, ui = tags$div(class = "center",
            tags$h3("Libro separado para donación"), tags$p("No hace falta relevarlo. Avisale a tu coordinador/a."), final_buttons)))
        }
        if (is.null(rv$relevamiento_id)) rv$relevamiento_id <- start_relevamiento(con, rv$book_id, user()$id, cfg)
        answers <- process_uploads(cfg, rows, answers, rv$book_id)
        ctx <- derive_libro(make_ctx(spec, answers, base_ctx()))
        save_libro_page(con, rows, answers, ctx, rv$book_id, rv$relevamiento_id, user()$id, page_idx)
        list(ok = TRUE, answers = answers)
      }, error = function(e) {
        message("[mod_libro] ", conditionMessage(e))
        list(ok = FALSE, msg = "No pudimos guardar esta página. Revisá tu conexión y probá de nuevo.")
      })
    }
    on_submit <- function(answers, ctx) {
      tryCatch({
        finalizar_relevamiento(con, rv$book_id, rv$relevamiento_id)
        list(ok = TRUE, ui = tags$div(class = "center",
          tags$h2("¡Libro enviado!"),
          tags$p("Código del tejuelo: ", tags$strong(ctx$tejuelo_codigo)),
          if (identical(ctx$tipo_relevamiento, "cuarentena")) tags$p(class = "warn", "Recordá avisarle a tu coordinador/a que este libro va a cuarentena."),
          final_buttons))
      }, error = function(e) list(ok = FALSE, msg = "No pudimos enviar el relevamiento. Probá de nuevo."))
    }
    on_photo_delete <- function(row, path) {
      tryCatch(delete_foto(con, cfg, row, rv$relevamiento_id, path), error = function(e) message("[mod_libro] no se pudo borrar la foto: ", conditionMessage(e)))
    }
    form <- mod_form_server("form", spec, paginas, opciones, base_ctx = base_ctx, derive = derive_libro, on_leave = on_leave, on_submit = on_submit,
                            on_photo_delete = on_photo_delete)

    # --- avisos (showNotification) ---
    # Tejuelo: queda fijo hasta que la persona lo cierre o apriete "Adelante"
    shown_tejuelo <- reactiveVal(NA_integer_)
    observe({
      ctx <- form$ctx(); pg <- form$page()
      if (identical(pg, "identificacion") && isTRUE(ctx$caja_color %in% c("verde", "naranja", "amarillo")) && !is.na(rv$book_id) && !identical(shown_tejuelo(), rv$book_id)) {
        shown_tejuelo(rv$book_id)
        showNotification(id = "aviso_tejuelo", duration = NULL, closeButton = TRUE, type = "warning",
          ui = tags$div(class = "aviso-tejuelo", "Completá el tejuelo de este libro con el siguiente identificador: ", tags$strong(ctx$tejuelo_codigo),
                        tags$br(), "Te recomendamos pegarlo ahora."))
      }
      if (!identical(pg, "identificacion")) { removeNotification("aviso_tejuelo"); shown_tejuelo(NA_integer_) }
    })
    # Varios autores
    observeEvent(form$ctx()$autor_varios, {
      if (isTRUE(form$ctx()$autor_varios) && identical(form$page(), "identificacion"))
        showNotification("Escribí el apellido y nombre del primer autor/a", type = "message", duration = 6)
    }, ignoreInit = TRUE, ignoreNULL = TRUE)

    list(
      start_new = function() {
        shown_tejuelo(NA_integer_); removeNotification("aviso_tejuelo")
        rv$book_id <- reserve_book_id(con); rv$relevamiento_id <- NULL
        form$load(list(), paginas$pagina_id[1])
      },
      resume = function(book_id) {
        st <- load_libro_state(con, spec, book_id, user()$id)
        if (!isTRUE(st$ok)) return(st)
        shown_tejuelo(NA_integer_); removeNotification("aviso_tejuelo")
        rv$book_id <- st$book_id; rv$relevamiento_id <- st$relevamiento_id
        ctx <- derive_libro(make_ctx(spec, st$answers, list(book_id = st$book_id)))
        vp <- paginas_visibles(paginas, ctx)
        last <- paginas$pagina_id[min(st$ultima_pagina, nrow(paginas))]
        k <- match(last, vp$pagina_id)
        target <- if (is.na(k) || k == nrow(vp)) last else vp$pagina_id[k + 1]
        form$load(st$answers, target)
        st
      },
      otro = reactive(input$otro), inicio = reactive(input$inicio)
    )
  })
}
