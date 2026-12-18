suppressMessages({library(shiny); library(shinyjs); library(dplyr)})
setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","persist","widgets","mod_form")) source(file.path("R", paste0(f, ".R")))
S <- read_spec("alta"); P <- read_paginas("alta"); OP <- read_opciones()
log <- character()
testServer(function(input, output, session) { fm <<- mod_form_server("f", S, P, OP,
    on_leave = function(page_id, ...) { log <<- c(log, page_id); list(ok = TRUE) }) },
  {
    session$setInputs(`f-next_btn` = 1)   # página de bienvenida: sin obligatorias
    cat("página tras 1er Adelante:", fm$page(), "\n")
    session$setInputs(`f-next_btn` = 2)   # informacion_general vacía -> debe fallar validación
    cat("sigue en:", fm$page(), "(esperado informacion_general)\n")
    session$setInputs(`f-back_btn` = 1)
    cat("tras Atrás:", fm$page(), "\n")
  })
cat("hooks llamados:", paste(log, collapse = ","), "\n")
