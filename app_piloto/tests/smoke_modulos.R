suppressMessages({library(shiny); library(shinyjs); library(dplyr)}); setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","auth","mail","photos","persist","widgets","mod_form","mod_libro","mod_mis_datos","mod_mis_libros")) source(file.path("R", paste0(f, ".R")))
ok <- function(c, m) { cat(if (isTRUE(c)) "PASS " else "FAIL ", m, "\n"); if (!isTRUE(c)) quit(status = 1) }
cfg <- app_config(); cfg$env <- "piloto"; cfg$fotos_dir <- tempfile(); dir.create(cfg$fotos_dir)
SA <- read_spec("alta"); SL <- read_spec("libro"); PL <- read_paginas("libro"); OP <- read_opciones()
con <- DBI::dbConnect(RPostgreSQL::PostgreSQL(), host = "/tmp", port = 5440, dbname = "biblioteca", user = "postgres")
vid <- DBI::dbGetQuery(con, "select volunteer_id from voluntario limit 1")$volunteer_id
update_contact(con, vid, "Ana", "P", "2948123456", "a@t.com")
us <- list(id = vid, nombre = "Ana")
# ---- Mis datos: carga al entrar y guarda
vis <- reactiveVal(FALSE)
testServer(mod_mis_datos_server, args = list(con = con, user = reactive(us), spec = SA, opciones = OP, visible = vis), {
  vis(TRUE); session$flushReact()
  h <- as.character(output$contacto$html); ok(grepl('value="Ana"', h), "Mis datos: campos de contacto con el valor actual")
  session$setInputs(nombre = "Ana María", apellido = "P", celular = "2948123456", mail = "ana3@test.com", guardar = 1)
  ok(DBI::dbGetQuery(con, paste0("select nombre from voluntario where volunteer_id=", vid))$nombre == "Ana María", "Mis datos: guardar cambios")
  session$setInputs(nombre = "Ana", apellido = "P", celular = "2948123456", mail = "mal", guardar = 2)
  ok(DBI::dbGetQuery(con, paste0("select mail from voluntario where volunteer_id=", vid))$mail == "ana3@test.com", "Mis datos: mail inválido no guarda")
})
# ---- Mis libros
vis2 <- reactiveVal(FALSE)
testServer(mod_mis_libros_server, args = list(con = con, user = reactive(us), visible = vis2), {
  vis2(TRUE); session$flushReact(); h <- as.character(output$tabla$html)
  ok(grepl("Sin cargar|Martín Fierro|Fecha de fin", h), "Mis libros: tabla con columnas")
})
# ---- Libro: nuevo, aviso de tejuelo y flujo hasta guardar la primera página
testServer(mod_libro_server, args = list(con = con, cfg = cfg, spec = SL, paginas = PL, opciones = OP, user = reactive(us)), {
  res <- session$returned; res$start_new()
  session$setInputs(`form-caja_color` = "verde", `form-titulo` = "Rayuela", `form-autor_nombre` = "Cortázar, Julio", `form-paginas` = 600,
                    `form-coleccion` = "no", `form-tematica_dewey` = "800", `form-pais_impresion` = "AR")
  session$setInputs(`form-autor_varios` = TRUE)
  session$setInputs(`form-next_btn` = 1)
  n <- DBI::dbGetQuery(con, "select count(*) n from libro where titulo = 'Rayuela'")$n
  ok(n == 1, "Libro: primera página se guarda y crea el libro")
})
cat("TODO OK\n")
