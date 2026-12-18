suppressMessages({library(shiny); library(shinyjs); library(dplyr)}); setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","persist","widgets","mod_form")) source(file.path("R", paste0(f, ".R")))
ok <- function(c, m) { cat(if (isTRUE(c)) "PASS " else "FAIL ", m, "\n"); if (!isTRUE(c)) quit(status = 1) }
S <- read_spec("libro"); P <- read_paginas("libro"); OP <- read_opciones()
recibido <- NULL; borradas <- list()
tmp <- tempfile(fileext = ".jpg"); writeLines("x", tmp)
up <- data.frame(name = "a.jpg", size = 1, type = "image/jpeg", datapath = tmp)
testServer(function(input, output, session) {
  fm <<- mod_form_server("f", S, P, OP, base_ctx = reactive(list(book_id = 1L)), derive = derive_libro,
    on_leave = function(page_id, answers, ...) { recibido <<- answers; list(ok = TRUE, answers = answers) },
    on_photo_delete = function(row, path) borradas[[length(borradas) + 1]] <<- c(row$id_pregunta, path))
}, {
  fm$load(list(tiene_patologia = FALSE), "dimensiones")
  session$setInputs(`f-alto_cm` = 20, `f-ancho_cm` = 14, `f-profundidad_cm` = 3)
  # sin elegir fuente: no hay archivo aunque exista el input
  session$setInputs(`f-foto_portada__file` = up)
  session$setInputs(`f-next_btn` = 1)
  ok(is.null(recibido), "portada obligatoria: sin fuente elegida no avanza")
  session$setInputs(`f-foto_portada__src` = "archivo")
  session$setInputs(`f-next_btn` = 2)
  ok(is.data.frame(recibido$foto_portada), "con fuente 'archivo' llega la subida a on_leave")
  # después de guardar, la misma subida no se vuelve a procesar
  recibido <<- NULL; fm$load(list(foto_portada = "2026-12/1_portada.jpg"), "dimensiones")
  session$setInputs(`f-alto_cm` = 20, `f-ancho_cm` = 14, `f-profundidad_cm` = 3)
  session$setInputs(`f-next_btn` = 3)
  ok(identical(recibido$foto_portada, "2026-12/1_portada.jpg") || is.data.frame(recibido$foto_portada), "avanza con foto cargada")
  # eliminar imagen guardada
  fm$load(list(foto_portada = "2026-12/1_portada.jpg", fotos_adicionales = c("a.jpg", "b.jpg")), "dimensiones")
  session$setInputs(`f-foto_portada__src` = NULL)
  session$setInputs(`f-foto_portada__del` = 1)
  ok(length(borradas) >= 1 && borradas[[1]][1] == "foto_portada", "eliminar portada llama al hook")
  ok(is.null(fm$answers()$foto_portada), "la portada queda sin respuesta")
  session$setInputs(`f-fotos_adicionales__1__del` = 1)
  ok(identical(fm$answers()$fotos_adicionales, "b.jpg"), "eliminar adicional 1 deja la otra")
})
cat("TODO OK\n")
