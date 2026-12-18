# "Mis libros": listado de solo lectura de los libros cargados por la persona.
mod_mis_libros_ui <- function(id) {
  ns <- NS(id)
  tags$div(class = "card-box",
    tags$h2("Mis libros"),
    tags$p(class = "muted", "Listado de los libros que cargaste. Es solo para consultar."),
    uiOutput(ns("tabla")))
}

fmt_fecha <- function(x) if (is.null(x) || is.na(x)) "—" else format(as.POSIXct(x, tz = "UTC"), "%d/%m/%Y %H:%M", tz = "America/Argentina/Buenos_Aires")

# Estado en texto + fecha de fin según el caso (puro, para poder probarlo)
resumen_libros <- function(df) {
  if (!nrow(df)) return(tibble::tibble(Tejuelo = character(), `Título` = character(), Estado = character(), `Fecha de inicio de carga` = character(), `Fecha de fin de carga` = character()))
  estado <- ifelse(df$estado_libro == "descartado", "Descartado", ifelse(!is.na(df$estado_rel) & df$estado_rel == "enviado", "Enviado", "Borrador"))
  fin <- vapply(seq_len(nrow(df)), function(i) switch(estado[i], Enviado = fmt_fecha(df$date_eval_end[i]), Descartado = fmt_fecha(df$creado[i]), "—"), character(1))
  ini <- vapply(seq_len(nrow(df)), function(i) if (estado[i] == "Descartado") fmt_fecha(df$creado[i]) else fmt_fecha(df$date_eval_start[i]), character(1))
  tej <- ifelse(is.na(df$tejuelo_codigo) | !nzchar(df$tejuelo_codigo), ifelse(is.na(df$caja_color), as.character(df$book_id), paste0(df$caja_color, "_", df$book_id)), df$tejuelo_codigo)
  tit <- ifelse(is.na(df$titulo) | !nzchar(trimws(df$titulo)), "Sin cargar", df$titulo)
  tibble::tibble(Tejuelo = tej, `Título` = tit, Estado = estado, `Fecha de inicio de carga` = ini, `Fecha de fin de carga` = fin)
}

mod_mis_libros_server <- function(id, con, user, visible) {
  moduleServer(id, function(input, output, session) {
    libros <- reactiveVal(NULL)
    observeEvent(visible(), if (isTRUE(visible()) && !is.null(user())) libros(list_libros(con, user()$id)), ignoreInit = FALSE)
    output$tabla <- renderUI({
      df <- libros(); req(df)
      if (!nrow(df)) return(tags$p("Todavía no cargaste ningún libro."))
      r <- resumen_libros(df)
      tags$div(class = "tabla-scroll", tags$table(class = "datos-table libros-table",
        tags$thead(tags$tr(lapply(names(r), tags$th))),
        tags$tbody(lapply(seq_len(nrow(r)), function(i) tags$tr(lapply(r[i, ], function(x) tags$td(as.character(x))))))))
    })
  })
}
