suppressMessages({library(shiny); library(shinyjs); library(dplyr)})
setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","auth","persist","photos","widgets","mod_form","mod_mis_libros")) source(file.path("R", paste0(f, ".R")))
ok <- function(c, m) { cat(if (isTRUE(c)) "PASS " else "FAIL ", m, "\n"); if (!isTRUE(c)) quit(status = 1) }
SL <- read_spec("libro"); PL <- read_paginas("libro"); OP <- read_opciones()
# --- cambios de spec ---
g <- function(id) SL[SL$id_pregunta == id, ]
ok(g("paginas")$mandatory_type == "Obligatoria" && g("coleccion")$mandatory_type == "Obligatoria", "páginas y colección obligatorias")
ok(g("pais_impresion")$label == "País de impresión (si lo hubiera)", "label país de impresión")
ok(!any(grepl("^[0-9]{3} ", OP$label[OP$list_id == "dewey"])), "temáticas sin números")
ok(grepl("guardas, capitel y estado del papel", PL$titulo[PL$pagina_id == "ra_hojas"]), "título del bloque de hojas")
ok(all(g("texto_guardas")$input_type == "texto (destacado)", g("texto_capitel")$input_type == "texto (destacado)"), "textos destacados")
ok(grepl('!("ninguna" %in% procedencia)', g("procedencia_descripcion")$show_if, fixed = TRUE), "descripción se oculta con 'ninguna'")
ctx <- derive_libro(make_ctx(SL, list(tipo = 1, procedencia = "ninguna"), list(book_id = 1L)))
ctx$tipo_relevamiento <- "ampliado"
ok(!eval_cond(g("procedencia_descripcion")$show_if, ctx), "oculta si 'No observo ninguna'")
ctx$procedencia <- c("dedicatoria"); ok(eval_cond(g("procedencia_descripcion")$show_if, ctx), "visible con otra opción")
# --- dibujo de fotos ---
D <- SL[SL$pagina_id == "dimensiones", ]
h <- as.character(htmltools::tagList(render_page_items(NS("x"), D, list(), OP, list(tiene_patologia = TRUE))))
ok(grepl("x-foto_portada__src", h) && grepl("x-fotos_adicionales__3__src", h) && !grepl("x-fotos_adicionales__4__src", h), "selectores de fuente: portada y 3 adicionales")
ok(grepl("máximo de 3 fotos", h), "aclaración del máximo de 3")
ok(sum(gregexpr('capture="environment"', h, fixed = TRUE)[[1]] > 0) == 7, "cámara con capture en las 7 fotos (portada, memorabilia, inscripción, patología, 3 adicionales)")
# --- Mis libros: resumen y consulta ---
df <- tibble::tibble(book_id = 1:4, caja_color = c("verde","verde","azul","naranja"), tejuelo_codigo = c("verde_1","verde_2",NA,"naranja_4"),
  titulo = c("Martín Fierro", NA, NA, "Rayuela"), estado_libro = c("relevado","en_curso","descartado","relevado"),
  creado = as.POSIXct("2026-12-01 15:00:00", tz = "UTC"), estado_rel = c("enviado","borrador",NA,"borrador"), date_eval_end = as.POSIXct(c("2026-12-02 15:30:00", NA, NA, NA), tz = "UTC"))
r <- resumen_libros(df)
ok(identical(r$`Título`, c("Martín Fierro", "Sin cargar", "Sin cargar", "Rayuela")), "'Sin cargar' si no hay título")
ok(identical(r$Estado, c("Enviado", "Borrador", "Descartado", "Borrador")), "estados")
ok(r$`Fecha de fin de carga`[1] == "02/12/2026 12:30" && r$`Fecha de fin de carga`[2] == "—" && r$`Fecha de fin de carga`[3] == "01/12/2026 12:00", "fechas (hora de Argentina; borrador sin fecha)")
ok(r$Tejuelo[3] == "azul_3", "tejuelo de descartado")
# --- consulta real ---
cfg <- app_config(); cfg$env <- "piloto"; cfg$fotos_dir <- tempfile(); dir.create(cfg$fotos_dir)
con <- DBI::dbConnect(RPostgreSQL::PostgreSQL(), host = "/tmp", port = 5440, dbname = "biblioteca", user = "postgres")
DBI::dbExecute(con, "delete from foto_adicional; delete from respuesta_multiple; delete from relevamiento_regular; delete from relevamiento_ampliado; delete from relevamiento; delete from libro; delete from voluntario")
vid <- create_voluntario(con, read_spec("alta"), OP, list(nombre = "Ana", apellido = "P", mail = "a@t.com", aceptacion_voluntariado = "si"), cfg)$id
b1 <- reserve_book_id(con); rid <- start_relevamiento(con, b1, vid, cfg)
db_update(con, "libro", list(titulo = "Martín Fierro", caja_color = "verde", tejuelo_codigo = paste0("verde_", b1)), list(book_id = b1)); finalizar_relevamiento(con, b1, rid)
b2 <- reserve_book_id(con); start_relevamiento(con, b2, vid, cfg)
b3 <- reserve_book_id(con); descartar_libro(con, b3, vid, "azul")
l <- resumen_libros(list_libros(con, vid))
ok(nrow(l) == 3 && setequal(l$Estado, c("Enviado", "Borrador", "Descartado")), "list_libros + resumen con la base")
ok(nrow(list_libros(con, vid + 1)) == 0, "no se ven libros de otras personas")
# --- borrar fotos ---
fr <- SL[SL$id_pregunta == "foto_portada", ]; ar <- SL[SL$id_pregunta == "fotos_adicionales", ]
f1 <- file.path(cfg$fotos_dir, "2026-12", "1_portada.jpg"); dir.create(dirname(f1), recursive = TRUE); writeLines("x", f1)
db_update(con, "relevamiento", list(foto_portada_path = "2026-12/1_portada.jpg"), list(relevamiento_id = rid))
delete_foto(con, cfg, fr, rid, "2026-12/1_portada.jpg")
ok(!file.exists(f1) && is.na(DBI::dbGetQuery(con, paste0("select foto_portada_path p from relevamiento where relevamiento_id=", rid))$p), "eliminar foto: borra archivo y ruta en la base")
f2 <- file.path(cfg$fotos_dir, "2026-12", "1_adicional_1.jpg"); writeLines("x", f2)
DBI::dbExecute(con, paste0("insert into foto_adicional(relevamiento_id,orden,archivo_path) values (", rid, ",1,'2026-12/1_adicional_1.jpg')"))
delete_foto(con, cfg, ar, rid, "2026-12/1_adicional_1.jpg")
ok(!file.exists(f2) && DBI::dbGetQuery(con, paste0("select count(*) n from foto_adicional where relevamiento_id=", rid))$n == 0, "eliminar foto adicional")
# --- process_uploads: adicionales por slot ---
tmp <- tempfile(fileext = ".jpg"); writeLines("img", tmp)
up <- data.frame(name = "a.jpg", size = 3, type = "image/jpeg", datapath = tmp, slot = 3L)
attr(up, "existentes") <- c("2026-12/prev1.jpg")
file.create(file.path(cfg$fotos_dir, "2026-12", "prev1.jpg"))
res <- process_uploads(cfg, ar, list(fotos_adicionales = up), 99L)
ok(length(res$fotos_adicionales) == 2 && res$fotos_adicionales[1] == "2026-12/prev1.jpg" && grepl("adicional_", res$fotos_adicionales[2]), "adicionales: existente + nueva en slot 3 (sin huecos)")
DBI::dbDisconnect(con); cat("TODO OK\n")
