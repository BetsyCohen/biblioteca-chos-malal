mod_mis_datos_ui <- function(id) {
  ns <- NS(id)
  tags$div(class = "card-box",
    tags$h2("Mis datos"),
    tags$h4("Datos de contacto (podés editarlos)"),
    uiOutput(ns("contacto")),
    tags$div(id = ns("msg"), class = "item-error"),
    shinyWidgets::actionBttn(ns("guardar"), "Guardar cambios", style = "gradient", color = "success"),
    tags$hr(),
    tags$h4("Información general (la cargaste en el alta)"),
    uiOutput(ns("info")),
    tags$p(class = "muted", "Para corregir otros datos, escribile a tu coordinador/a."))
}

# visible: reactive(TRUE/FALSE) que indica si esta vista está en pantalla; los datos se leen al entrar.
mod_mis_datos_server <- function(id, con, user, spec, opciones, visible) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    rows_contact <- spec[spec$id_pregunta %in% CONTACT_COLS, ]
    rows_info <- spec[spec$pagina_id == "informacion_general" & spec$tabla == "voluntario" & !spec$id_pregunta %in% CONTACT_COLS, ]
    datos <- reactiveVal(NULL)
    cargar <- function() { u <- user(); if (!is.null(u)) datos(get_voluntario(con, u$id)) }
    observeEvent(visible(), if (isTRUE(visible())) cargar(), ignoreInit = FALSE)
    txt <- function(x) if (is.null(x) || length(x) == 0 || is.na(x[1])) "" else as.character(x[1])

    # los campos de contacto se dibujan ya con el valor actual (sin updateTextInput)
    output$contacto <- renderUI({
      d <- datos(); req(d)
      tagList(shiny::textInput(ns("nombre"), "Nombre", value = txt(d$nombre), width = "100%"),
              shiny::textInput(ns("apellido"), "Apellido", value = txt(d$apellido), width = "100%"),
              shiny::textInput(ns("celular"), "Celular", value = txt(d$celular), width = "100%"),
              shiny::textInput(ns("mail"), "Mail", value = txt(d$mail), width = "100%"))
    })
    output$info <- renderUI({
      d <- datos(); req(d)
      filas <- lapply(seq_len(nrow(rows_info)), function(i) {
        r <- rows_info[i, ]; v <- d[[r$columna]][1]
        if (is.null(v) || is.na(v)) return(NULL)
        valor <- if (inherits(v, "Date")) format(v, "%d/%m/%Y") else as.character(v)
        if (nzchar(r$options) && r$options %in% opciones$list_id) {
          ch <- choices_for(opciones, r$options); lab <- names(ch)[match(valor, ch)]
          if (!is.na(lab)) valor <- lab
        }
        tags$tr(tags$td(class = "k", r$label), tags$td(valor))
      })
      tags$table(class = "datos-table", filas)
    })
    observeEvent(input$guardar, {
      vals <- list(nombre = input$nombre, apellido = input$apellido, celular = input$celular, mail = input$mail)
      vals <- lapply(vals, function(x) if (is_empty(x)) NULL else trimws(x))
      errs <- validate_page(rows_contact, vals, list(), opciones)
      if (nrow(errs)) return(shinyjs::html("msg", paste(errs$msg, collapse = " ")))
      if (mail_exists(con, vals$mail, user()$id)) return(shinyjs::html("msg", "Ese mail ya está registrado en otra cuenta."))
      update_contact(con, user()$id, vals$nombre, vals$apellido, vals$celular %||% "", vals$mail)
      shinyjs::html("msg", ""); showNotification("Datos actualizados.", type = "message"); cargar()
    })
  })
}
