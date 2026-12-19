# Biblioteca Olascoaga · piloto de relevamiento. Una sola app: login, alta, carga de libros, "Mis datos".
# R solo lee .Renviron al arrancar y desde la carpeta de trabajo; si se abrió RStudio desde la raíz del repo,
# no lo encuentra. Shiny corre la app con app/ como carpeta de trabajo, así que lo leemos acá (en el servidor no existe: usa las variables del contenedor).
if (file.exists(".Renviron")) readRenviron(".Renviron")

library(shiny)
library(shinyjs)
library(bslib)
library(dplyr)
# shinyWidgets, DBI, RPostgres, pool, sodium, blastula, magick, readr se usan con :: (instalados aparte)

# Cargar los módulos de R/ (por si Shiny no los cargó solo)
if (!exists("app_config")) for (f in sort(list.files("R", pattern = "\\.R$", full.names = TRUE))) source(f, local = FALSE)

options(shiny.maxRequestSize = 15 * 1024^2)   # fotos de hasta 15 MB

CFG        <- app_config()
SPEC_ALTA  <- read_spec("alta")
SPEC_LIBRO <- read_spec("libro")
PAG_ALTA   <- read_paginas("alta")
PAG_LIBRO  <- read_paginas("libro")
OPCIONES   <- read_opciones()

POOL <- db_pool(CFG)
onStop(function() pool::poolClose(POOL))

# Identidad visual del municipio: paleta, Poppins y logos salen de _brand.yml.
# brand.yml (paquete de R) no soporta colores distintos para claro/oscuro, así que el modo oscuro se ajusta acá:
# en oscuro el azul/verde se aclaran para mantener contraste (7,2 y 7,3 sobre #1A1D21).
TEMA <- bs_theme(version = 5, brand = "_brand.yml") |>
  bs_add_rules("
    [data-bs-theme='dark'] {
      --bs-body-bg: #1A1D21;          --bs-body-bg-rgb: 26, 29, 33;
      --bs-primary: #5BB4D6;          --bs-primary-rgb: 91, 180, 214;
      --bs-success: #3DBE97;          --bs-success-rgb: 61, 190, 151;
      --bs-link-color: #5BB4D6;       --bs-link-color-rgb: 91, 180, 214;
      --bs-link-hover-color: #7CC4DF; --bs-link-hover-color-rgb: 124, 196, 223;
    }")

ui <- bslib::page_fluid(
  theme = TEMA, title = "Relevamiento Biblioteca Olascoaga",
  shinyjs::useShinyjs(),
  tags$head(tags$link(rel = "stylesheet", href = "style.css"),
            tags$link(rel = "icon", type = "image/png", href = "favicon.png"),
            tags$meta(name = "viewport", content = "width=device-width, initial-scale=1")),
  # La barra es estática (el interruptor de modo no se puede redibujar sin perder el estado);
  # solo los botones de sesión se dibujan desde el servidor.
  tags$header(class = "topbar",
    tags$div(class = "brand", logo_marca("chml", "logo-topbar"), tags$span("Biblioteca Olascoaga · Relevamiento")),
    tags$div(class = "topbar-right",
      uiOutput("topbar_botones", container = function(...) tags$div(class = "topbar-botones", ...)),
      bslib::input_dark_mode(id = "modo", mode = "light"))),   # siempre arranca en claro
  tags$main(class = "container-main", uiOutput("vista"))
)

server <- function(input, output, session) {
  rv <- reactiveValues(view = "login", user = NULL)
  go <- function(v) { if (v != "libro") removeNotification("aviso_tejuelo"); rv$view <- v }

  # --- módulos (se crean una vez; la vista decide cuál se muestra)
  login <- mod_login_server("login", POOL, CFG)
  alta_login <- mod_alta_server("alta", POOL, CFG, SPEC_ALTA, PAG_ALTA, OPCIONES)
  user_r <- reactive(rv$user)
  home_cargar <- mod_home_server("home", user_r)
  menu <- mod_libro_menu_server("menu")
  libro <- mod_libro_server("libro", POOL, CFG, SPEC_LIBRO, PAG_LIBRO, OPCIONES, user_r)
  mod_mis_datos_server("misdatos", POOL, user_r, SPEC_ALTA, OPCIONES, visible = reactive(rv$view == "misdatos"))
  mod_mis_libros_server("mislibros", POOL, user_r, visible = reactive(rv$view == "mislibros"))

  # --- navegación
  observeEvent(login$user(), { rv$user <- login$user(); go("home") }, ignoreInit = TRUE)
  observeEvent(login$go_alta(), go("alta"), ignoreInit = TRUE)
  observeEvent(alta_login(), go("login"), ignoreInit = TRUE)
  observeEvent(home_cargar(), go("menu"), ignoreInit = TRUE)
  observeEvent(menu$nuevo(), { libro$start_new(); go("libro") }, ignoreInit = TRUE)
  observeEvent(menu$retomar(), {
    r <- menu$retomar(); req(r)
    if (is.na(r$book_id)) return(menu$show_error("No entendí ese código. Escribí el número del tejuelo (por ejemplo naranja_123)."))
    st <- libro$resume(r$book_id)
    if (!isTRUE(st$ok)) return(menu$show_error(st$msg %||% "No encontramos ese libro entre los que cargaste vos."))
    go("libro")
  }, ignoreInit = TRUE)
  observeEvent(libro$otro(), { libro$start_new(); go("libro") }, ignoreInit = TRUE)
  observeEvent(libro$inicio(), go("home"), ignoreInit = TRUE)
  observeEvent(input$btn_misdatos, go("misdatos"))
  observeEvent(input$btn_mislibros, go("mislibros"))
  observeEvent(input$btn_volver, go("home"))
  cerrar_sesion <- function() { removeModal(); rv$user <- NULL; go("login"); session$reload() }
  observeEvent(input$btn_salir, {
    if (rv$view == "libro") {
      showModal(modalDialog(title = "¿Cerrar sesión?", easyClose = FALSE, footer = tagList(
        shinyWidgets::actionBttn("salir_no", "Seguir cargando", style = "simple", size = "sm", color = "primary"),
        shinyWidgets::actionBttn("salir_si", "Cerrar sesión", style = "simple", size = "sm", color = "primary")),
        tags$p("Estás cargando un libro. Si todavía no pasaste a la página siguiente con \"Adelante\", lo que escribiste en la página actual se pierde."),
        tags$p("Las páginas anteriores quedan guardadas como borrador: podés retomarlo después con el código del tejuelo.")))
    } else cerrar_sesion()
  })
  observeEvent(input$salir_no, removeModal())
  observeEvent(input$salir_si, cerrar_sesion())

  output$topbar_botones <- renderUI({
    req(rv$user)
    tagList(
      if (rv$view != "home") shinyWidgets::actionBttn("btn_volver", "Inicio", icon = icon("house"), style = "simple", size = "sm", color = "primary"),
      shinyWidgets::actionBttn("btn_mislibros", "Mis libros", icon = icon("book"), style = "simple", size = "sm", color = "primary"),
      shinyWidgets::actionBttn("btn_misdatos", "Mis datos", icon = icon("user"), style = "simple", size = "sm", color = "primary"),
      shinyWidgets::actionBttn("btn_salir", "Cerrar sesión", icon = icon("right-from-bracket"), style = "simple", size = "sm", color = "primary"))
  })

  # Todos los módulos viven siempre en el DOM del árbol de salida; mostramos solo el de la vista actual.
  output$vista <- renderUI({
    switch(rv$view,
      login = mod_login_ui("login"), alta = mod_alta_ui("alta"), home = mod_home_ui("home"),
      menu = mod_libro_menu_ui("menu"), libro = mod_libro_ui("libro"), misdatos = mod_mis_datos_ui("misdatos"), mislibros = mod_mis_libros_ui("mislibros"))
  })
}

shinyApp(ui, server)
