suppressMessages({library(shiny); library(shinyjs); library(dplyr)}); setwd("/home/claude/app_piloto/app")
for (f in c("config","db","spec","triage","validate","persist","widgets","mod_form")) source(file.path("R", paste0(f, ".R")))
ok <- function(c, m) { cat(if (isTRUE(c)) "PASS " else "FAIL ", m, "\n"); if (!isTRUE(c)) quit(status = 1) }
S <- read_spec("alta"); OP <- read_opciones(); R <- S[S$pagina_id == "otros_habitos_culturales", ]
ids_u <- R$id_pregunta[grepl("_u12m$", R$id_pregunta)]; ids_b <- R$id_pregunta[grepl("_biblio$", R$id_pregunta)]
ok(length(ids_u) == 14 && length(ids_b) == 14, "13 actividades + ninguna en cada pregunta")
h <- as.character(htmltools::tagList(render_page_items(NS("x"), R, list(), OP, list(), seed = 4)))
ok(!grepl("tipo no soportado", h), "se dibuja sin tipos no soportados")
ok(sum(grepl("group-label", strsplit(h, "<label")[[1]])) == 2, "dos preguntas con título")
pos <- function(id) regexpr(paste0('id="x-', id, '"'), h)[1]
ok(pos("act_ninguna_u12m") > max(vapply(setdiff(ids_u, "act_ninguna_u12m"), pos, numeric(1))), "'ninguna' queda al final (pregunta 1)")
ok(pos("act_ninguna_biblio") > max(vapply(setdiff(ids_b, "act_ninguna_biblio"), pos, numeric(1))), "'ninguna' queda al final (pregunta 2)")
v0 <- list(); e <- validate_page(R, v0, list(), OP); ok(nrow(e) == 2, "vacío: obligatorias las dos preguntas")
v1 <- as.list(setNames(rep(FALSE, 28), c(ids_u, ids_b))); v1$act_ninguna_u12m <- TRUE; v1$act_teatro_biblio <- TRUE
ok(nrow(validate_page(R, v1, list(), OP)) == 0, "ninguna (1) + una actividad (2) válido")
v1$act_teatro_u12m <- TRUE; ok(nrow(validate_page(R, v1, list(), OP)) == 1, "ninguna + otra en la misma pregunta: error")
cat("TODO OK\n")
