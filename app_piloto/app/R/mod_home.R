mod_home_ui <- function(id) {
  ns <- NS(id)
  tags$div(class = "card-box narrow center",
    uiOutput(ns("hola")),
    tags$p("Cuando tengas un libro para relevar, tocá el botón."),
    shinyWidgets::actionBttn(ns("cargar"), "Cargar libro", icon = icon("book"), style = "gradient", color = "success", size = "lg", block = TRUE))
}
mod_home_server <- function(id, user) {
  moduleServer(id, function(input, output, session) {
    output$hola <- renderUI(tags$h2(paste0("Bienvenido/a ", user()$nombre)))
    reactive(input$cargar)
  })
}

# Menú previo al formulario del libro: nuevo o continuar
mod_libro_menu_ui <- function(id) {
  ns <- NS(id)
  tags$div(class = "card-box narrow center",
    tags$h2("Cargar libro"),
    shinyWidgets::actionBttn(ns("nuevo"), "Agregar un nuevo libro", icon = icon("plus"), style = "gradient", color = "primary", size = "lg", block = TRUE),
    tags$div(style = "height:14px"),
    shinyWidgets::actionBttn(ns("continuar"), "Continuar con un libro que ya venía cargando", icon = icon("rotate-right"), style = "simple", color = "primary", size = "lg", block = TRUE),
    shinyjs::hidden(tags$div(id = ns("box_tejuelo"), class = "tejuelo-box",
      shiny::textInput(ns("tejuelo"), "Ingresá el ID del tejuelo del libro", width = "100%", placeholder = "Ej. naranja_123 o 123"),
      tags$div(id = ns("msg"), class = "item-error"),
      shinyWidgets::actionBttn(ns("retomar"), "Continuar", style = "gradient", color = "success", block = TRUE))))
}
# Devuelve list(nuevo = reactive, retomar = reactive(book_id)) ; msg_error(texto) permite mostrar un error desde afuera
mod_libro_menu_server <- function(id) {
  moduleServer(id, function(input, output, session) {
    observeEvent(input$continuar, shinyjs::toggle("box_tejuelo", anim = TRUE))
    retomar <- reactiveVal(NULL)
    observeEvent(input$retomar, { shinyjs::html("msg", ""); retomar(list(book_id = parse_tejuelo(input$tejuelo), t = Sys.time())) })
    list(nuevo = reactive(input$nuevo), retomar = retomar, show_error = function(m) shinyjs::html("msg", m))
  })
}
