mod_alta_ui <- function(id) {
  ns <- NS(id)
  tags$div(class = "card-box",
    tags$h2("Alta de voluntarios/as"),
    mod_form_ui(ns("form")))
}
mod_alta_server <- function(id, con, cfg, spec, paginas, opciones) {
  moduleServer(id, function(input, output, session) {
    ns <- session$ns
    go_login <- reactive(input$ir_login)
    on_leave <- function(page_id, page_idx, rows, answers, ctx) {
      if (page_id == "informacion_general" && !is.null(answers$mail) && mail_exists(con, answers$mail))
        return(list(ok = FALSE, msg = "Ese mail ya está registrado.",
                    field_errors = list(mail = "Este mail ya está registrado. Si ya hiciste el alta, ingresá con tu ID y PIN; si perdiste el PIN, escribile a tu coordinador/a.")))
      list(ok = TRUE)
    }
    on_submit <- function(answers, ctx) {
      alta <- tryCatch(create_voluntario(con, spec, opciones, answers, cfg), error = function(e) e)
      if (inherits(alta, "error")) {
        message("[alta] ERROR al guardar: ", conditionMessage(alta))   # queda en la consola de R
        if (!is.null(answers$mail) && isTRUE(tryCatch(mail_exists(con, answers$mail), error = function(e) FALSE)))
          return(list(ok = FALSE, msg = "Ese mail ya está registrado. Volvé a la primera página y revisalo."))
        return(list(ok = FALSE, msg = "No pudimos guardar tu alta. Probá de nuevo en unos minutos."))
      }
      mail <- send_alta_mail(cfg, answers$mail, answers$nombre, alta$id, alta$pin)
      if (!isTRUE(mail$ok)) message("[alta] mail no enviado: ", mail$error)
      mostrar <- cfg$mostrar_pin || !isTRUE(mail$ok)
      list(ok = TRUE, ui = tags$div(class = "center",
        tags$h2("¡Listo, ya sos voluntario/a!"),
        if (isTRUE(mail$ok)) tags$p("Te enviamos un mail con tu ID y tu PIN para ingresar.")
        else tags$p(class = "warn", "No pudimos enviar el mail. Anotá estos datos ahora:"),
        if (mostrar) tags$div(class = "id-pin", tags$p("ID: ", tags$strong(alta$id)), tags$p("PIN: ", tags$strong(alta$pin))),
        shinyWidgets::actionBttn(ns("ir_login"), "Ir a ingresar", style = "gradient", color = "primary")))
    }
    mod_form_server("form", spec, paginas, opciones, on_leave = on_leave, on_submit = on_submit,
                    submit_when = 'aceptacion_voluntariado == "si"')
    go_login
  })
}
