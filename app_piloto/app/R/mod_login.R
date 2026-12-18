mod_login_ui <- function(id) {
  ns <- NS(id)
  tags$div(class = "card-box narrow",
    tags$div(class = "portada", logo_marca("con-mastil", "logo-portada")),
    tags$h2("Ingresar"),
    tags$p("Usá el ID y el PIN que te llegaron por mail al completar el alta."),
    shiny::textInput(ns("id"), "ID", width = "100%", placeholder = "Ej. 1001"),
    shiny::passwordInput(ns("pin"), "PIN", width = "100%"),
    tags$div(id = ns("msg"), class = "item-error"),
    shinyWidgets::actionBttn(ns("login_btn"), "Ingresar", style = "gradient", color = "primary", block = TRUE),
    tags$div(class = "olvido", actionLink(ns("olvido"), "¿Olvidaste tu PIN?")),
    shinyjs::hidden(tags$div(id = ns("recupero"), class = "recupero-box",
      tags$p("Escribí el mail con el que te registraste y te enviamos un PIN nuevo. El PIN solo se envía por mail."),
      shiny::textInput(ns("mail_rec"), "Mail", width = "100%"),
      tags$div(id = ns("msg_rec"), class = "item-error"),
      shinyWidgets::actionBttn(ns("enviar_rec"), "Enviarme un PIN nuevo", style = "simple", color = "primary", size = "sm"))),
    tags$hr(),
    tags$p("¿Todavía no sos voluntario/a?"),
    shinyWidgets::actionBttn(ns("go_alta"), "Quiero ser voluntario/a", style = "simple", color = "primary", block = TRUE))
}

# Devuelve list(user = reactiveVal, go_alta = reactive)
mod_login_server <- function(id, con, cfg) {
  moduleServer(id, function(input, output, session) {
    user <- reactiveVal(NULL)
    observeEvent(input$login_btn, {
      res <- login_check(con, input$id, input$pin)
      if (isTRUE(res$ok)) { shinyjs::html("msg", ""); user(res$user) } else shinyjs::html("msg", res$msg)
    })
    observeEvent(input$olvido, shinyjs::toggle("recupero"))
    observeEvent(input$enviar_rec, {
      r <- tryCatch(recuperar_pin(con, cfg, input$mail_rec),
                    error = function(e) { message("[recupero de PIN] ", conditionMessage(e)); list(ok = FALSE, msg = "No pudimos procesar el pedido. Probá de nuevo en unos minutos.") })
      shinyjs::removeClass("msg_rec", "item-error"); shinyjs::removeClass("msg_rec", "item-ok")
      shinyjs::addClass("msg_rec", if (isTRUE(r$ok)) "item-ok" else "item-error")
      shinyjs::html("msg_rec", r$msg)
    })
    list(user = user, go_alta = reactive(input$go_alta))
  })
}
