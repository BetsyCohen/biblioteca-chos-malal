suppressMessages({library(shiny); library(shinyjs); library(dplyr)})
setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","auth","mail","photos","persist","widgets","mod_form","mod_alta","mod_libro","mod_home","mod_login","mod_mis_datos")) source(file.path("R", paste0(f, ".R")))
SA <- read_spec("alta"); PA <- read_paginas("alta"); OP <- read_opciones()
# render de todas las páginas de alta y libro
for (form in c("alta","libro")) {
  S <- read_spec(form); P <- read_paginas(form)
  for (pid in P$pagina_id) {
    rows <- S[S$pagina_id == pid, ]
    h <- tryCatch(paste(as.character(render_page_items(NS("x"), rows, list(), OP, list(nombre_voluntario = "Ana", tejuelo_codigo = "verde_1"))), collapse = ""), error = function(e) paste("ERROR", conditionMessage(e)))
    cat(form, pid, nchar(h), if (grepl("^ERROR", h)) h else "", "\n")
  }
}
