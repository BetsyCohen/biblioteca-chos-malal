# Pruebas de los cambios V4/v5: recuperación de PIN, Mis libros, tapas, login UI, columnas
suppressMessages({library(dplyr); library(shiny); library(shinyjs)})
setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","auth","mail","photos","persist","widgets","mod_form","mod_login","mod_mis_libros")) source(file.path("R", paste0(f, ".R")))
ok <- function(cond, msg) { cat(if (isTRUE(cond)) "PASS " else "FAIL ", msg, "\n"); if (!isTRUE(cond)) quit(status = 1) }
cfg <- app_config(); cfg$env <- "piloto"
con <- DBI::dbConnect(RPostgreSQL::PostgreSQL(), host = "/tmp", port = 5440, dbname = "biblioteca", user = "postgres")
SA <- read_spec("alta"); SL <- read_spec("libro"); OP <- read_opciones()

# ---- recuperación de PIN
DBI::dbExecute(con, "delete from recupero_pin")
ans <- list(nombre = "Rita", apellido = "Gómez", mail = "rita@test.com", celular = "2948000000", aceptacion_voluntariado = "si")
DBI::dbExecute(con, "delete from voluntario where lower(mail) = 'rita@test.com'")
rs <- create_voluntario(con, SA, OP, ans, cfg)
enviados <- list(); fake <- function(cfg, to, nombre, id, pin) { enviados[[length(enviados) + 1]] <<- list(to = to, pin = pin, id = id); list(ok = TRUE) }
ok(!recuperar_pin(con, cfg, "no-es-mail", fake)$ok, "recupero: mail inválido")
r1 <- recuperar_pin(con, cfg, "RITA@test.com ", fake)
ok(r1$ok && length(enviados) == 1 && enviados[[1]]$to == "rita@test.com", "recupero: manda mail (mayúsculas y espacios normalizados)")
ok(!grepl(enviados[[1]]$pin, r1$msg), "recupero: el PIN no aparece en la respuesta de pantalla")
ok(!login_check(con, as.character(rs$id), rs$pin)$ok, "recupero: el PIN viejo deja de funcionar")
ok(login_check(con, as.character(rs$id), enviados[[1]]$pin)$ok, "recupero: el PIN nuevo funciona")
# mail inexistente: misma respuesta, no se envía nada
r2 <- recuperar_pin(con, cfg, "nadie@test.com", fake)
ok(r2$ok && identical(r2$msg, r1$msg) && length(enviados) == 1, "recupero: mail inexistente da la misma respuesta y no envía")
# desbloquea al recuperar
for (k in 1:5) login_check(con, as.character(rs$id), "000000")
ok(!login_check(con, as.character(rs$id), enviados[[1]]$pin)$ok, "recupero: cuenta bloqueada")
recuperar_pin(con, cfg, "rita@test.com", fake)
ok(login_check(con, as.character(rs$id), enviados[[2]]$pin)$ok, "recupero: resetea el bloqueo")
# límite: 3 por hora (ya hubo 2 pedidos a rita)
recuperar_pin(con, cfg, "rita@test.com", fake)
r4 <- recuperar_pin(con, cfg, "rita@test.com", fake)
ok(!r4$ok && length(enviados) == 3, "recupero: el 4.º pedido en una hora se rechaza y no envía")
DBI::dbExecute(con, "update recupero_pin set solicitado = now() - interval '2 hours'")
ok(recuperar_pin(con, cfg, "rita@test.com", fake)$ok && length(enviados) == 4, "recupero: pasada la hora se puede volver a pedir")
# si el mail falla, el PIN anterior sigue vigente
pin_ok <- enviados[[4]]$pin; fallo <- function(...) list(ok = FALSE, error = "smtp caído")
DBI::dbExecute(con, "delete from recupero_pin")
suppressMessages(recuperar_pin(con, cfg, "rita@test.com", fallo))
ok(login_check(con, as.character(rs$id), pin_ok)$ok, "recupero: si falla el mail no se cambia el PIN")

# ---- login UI
h <- as.character(mod_login_ui("login"))
ok(grepl("¿Olvidaste tu PIN?", h) && grepl("Enviarme un PIN nuevo", h) && grepl('id="login-recupero"', h), "login: enlace y panel de recupero")
ok(regexpr("Ingresar", h)[1] < regexpr("Olvidaste", h)[1], "login: el enlace va debajo de Ingresar")

# ---- Mis libros: fecha de inicio
df <- tibble::tibble(book_id = c(1L, 2L, 3L), caja_color = c("verde", "azul", "naranja"), tejuelo_codigo = c("verde_1", NA, "naranja_3"),
  titulo = c("A", NA, "C"), estado_libro = c("cargado", "descartado", "cargado"), estado_rel = c("enviado", NA, "borrador"),
  creado = as.POSIXct(c("2026-12-01 12:00", "2026-12-02 15:00", "2026-12-03 12:00"), tz = "UTC"),
  date_eval_start = as.POSIXct(c("2026-12-01 13:00", NA, "2026-12-03 13:00"), tz = "UTC"),
  date_eval_end = as.POSIXct(c("2026-12-01 14:00", NA, NA), tz = "UTC"))
r <- resumen_libros(df)
ok(identical(names(r)[4:5], c("Fecha de inicio de carga", "Fecha de fin de carga")), "mis libros: columna inicio antes de fin")
ok(r[[4]][1] == "01/12/2026 10:00" && r[[5]][1] == "01/12/2026 11:00", "mis libros: enviado muestra inicio y fin (hora Argentina)")
ok(r[[4]][2] == r[[5]][2] && r[[4]][2] == "02/12/2026 12:00", "mis libros: descartado repite la fecha de descarte")
ok(r[[4]][3] == "03/12/2026 10:00" && r[[5]][3] == "—", "mis libros: borrador con inicio y sin fin")
ok(nrow(list_libros(con, 999999L)) == 0, "mis libros: la consulta con date_eval_start corre")

# ---- Encuadernación: tapas_estado se oculta con 'sin tapa'
ctx <- list(tipo_relevamiento = "ampliado", tapas_material = "tela")
fila <- SL[SL$id_pregunta == "tapas_estado", ]
ok(eval_cond(fila$show_if, ctx), "tapas_estado visible con tapa de tela")
ok(!eval_cond(fila$show_if, list(tipo_relevamiento = "ampliado", tapas_material = "sin_tapa")), "tapas_estado oculto con 'Sin tapa'")
ok(!("texto_tejuelo" %in% SL$id_pregunta) && "tejuelo_codigo" %in% SL$id_pregunta, "tejuelo: sin texto en el formulario, el código sigue derivándose")

# ---- Alta: dos columnas solo en las listas largas
pa <- read_paginas("alta")
tf <- unlist(lapply(unique(SA$pagina_id), function(p) as.character(render_page_items(function(x) x, SA[SA$pagina_id == p, ], list(), OP, list(), 1))))
todo <- paste(tf, collapse = "")
n_cols <- lengths(regmatches(todo, gregexpr("matriz-cols", todo))); cat("n_cols", n_cols, "\n"); ok(n_cols == 3, "alta: 3 listas largas en dos columnas (géneros, actividades x2)")
cat("TODO OK\n")
