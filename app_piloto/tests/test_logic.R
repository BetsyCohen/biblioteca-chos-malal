# Pruebas de lógica + base (usa RPostgreSQL contra el PG local de pruebas)
suppressMessages({library(dplyr); library(shiny)})
setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","auth","mail","photos","persist")) source(file.path("R", paste0(f, ".R")))
ok <- function(cond, msg) { cat(if (isTRUE(cond)) "PASS " else "FAIL ", msg, "\n"); if (!isTRUE(cond)) quit(status = 1) }
cfg <- app_config(); cfg$env <- "piloto"; cfg$fotos_dir <- tempfile()
SA <- read_spec("alta"); SL <- read_spec("libro"); PA <- read_paginas("alta"); PL <- read_paginas("libro"); OP <- read_opciones()
ok(nrow(SA) > 10 && nrow(SL) > 30, "specs cargan")
ok(parse_tejuelo("naranja_123") == 123L && is.na(parse_tejuelo("abc")), "parse_tejuelo")

# triage
base <- function(a) derive_libro(make_ctx(SL, a, list(book_id = 1L)))
c1 <- base(list(caja_color = "verde", patologias = "moho", caracteristicas_especiales = "ninguna"))
ok(c1$tipo_relevamiento == "cuarentena", "patología -> cuarentena")
c2 <- base(list(caja_color = "verde", patologias = "ninguna", fragil = "no", caracteristicas_especiales = "ninguna"))
ok(c2$tipo_relevamiento == "regular", "regular")
c3 <- base(list(caja_color = "verde", patologias = "ninguna", fragil = "si", caracteristicas_especiales = "ninguna"))
ok(c3$tipo_relevamiento == "ampliado", "frágil -> ampliado")
vp <- paginas_visibles(PL, c3); ok(sum(grepl("ampliado", vp$titulo, ignore.case = TRUE)) >= 5, "páginas ampliado visibles")

# DB
con <- DBI::dbConnect(RPostgreSQL::PostgreSQL(), host = "/tmp", port = 5440, dbname = "biblioteca", user = Sys.getenv("TEST_PG_USER", "postgres"))
ok(DBI::dbGetQuery(con, "select count(*) n from opcion")$n > 100, "opciones cargadas")
DBI::dbExecute(con, "delete from respuesta_multiple; delete from foto_adicional; delete from relevamiento_regular; delete from relevamiento_ampliado; delete from relevamiento; delete from libro; delete from voluntario")
ans <- list()
for (i in seq_len(nrow(SA))) { r <- SA[i, ]; if (r$input_type %in% INPUTS_INFO) next }
ans <- list(nombre = "Ana", apellido = "Pérez", mail = "ana@test.com", celular = "2948123456", aceptacion_voluntariado = "si")
rs <- tryCatch(create_voluntario(con, SA, OP, ans, cfg), error = function(e) e)
if (inherits(rs, "error")) { cat("create_voluntario error:", conditionMessage(rs), "\n"); quit(status = 1) }
ok(rs$id >= 1001 && nchar(rs$pin) == 6, "create_voluntario")
ok(mail_exists(con, "ANA@test.com") && !mail_exists(con, "ana@test.com", rs$id), "mail_exists")
l <- login_check(con, as.character(rs$id), rs$pin); ok(l$ok && l$user$nombre == "Ana", "login ok")
for (k in 1:5) l2 <- login_check(con, as.character(rs$id), "000000")
ok(!login_check(con, as.character(rs$id), rs$pin)$ok, "bloqueo tras 5 intentos")
DBI::dbExecute(con, paste0("update voluntario set bloqueado_hasta=NULL where volunteer_id=", rs$id))
ok(login_check(con, as.character(rs$id), rs$pin)$ok, "login tras desbloqueo")
update_contact(con, rs$id, "Ana María", "Pérez", "", "ana2@test.com"); ok(get_voluntario(con, rs$id)$nombre == "Ana María", "update_contact")

# libro: flujo con borrador
bid <- reserve_book_id(con); ok(bid >= 1, "reserve_book_id")
rid <- start_relevamiento(con, bid, rs$id, cfg); ok(!is.null(rid), "start_relevamiento")
pid1 <- PL$pagina_id[1]; rows1 <- SL[SL$pagina_id == pid1, ]
a1 <- list(caja_color = "verde", titulo = "Martín Fierro", autor_apellido = "Hernández")
a1 <- a1[names(a1) %in% rows1$id_pregunta]
ctx <- derive_libro(make_ctx(SL, a1, list(book_id = bid)))
r <- tryCatch(save_libro_page(con, rows1, a1, ctx, bid, rid, rs$id, 1), error = function(e) e)
if (inherits(r, "error")) { cat("save_libro_page error:", conditionMessage(r), "\n"); quit(status = 1) }
st <- load_libro_state(con, SL, bid, rs$id); ok(st$ok && st$answers$caja_color == "verde", "load_libro_state restaura")
ok(!isTRUE(load_libro_state(con, SL, bid, 999999)$ok), "otro usuario no retoma")
finalizar_relevamiento(con, bid, rid)
ok(DBI::dbGetQuery(con, paste0("select estado from relevamiento where relevamiento_id=", rid))$estado == "enviado", "finalizar")
b2 <- reserve_book_id(con); descartar_libro(con, b2, rs$id, "azul")
ok(DBI::dbGetQuery(con, paste0("select estado from libro where book_id=", b2))$estado == "descartado", "descartar")
DBI::dbDisconnect(con); cat("TODO OK\n")
