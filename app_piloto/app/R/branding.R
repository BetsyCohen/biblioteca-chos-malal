# Logos del municipio. Cada logo se dibuja dos veces (color y blanco) y el CSS muestra uno u otro
# según el modo (claro/oscuro), así el cambio es instantáneo y no pasa por el servidor.
#   chml       : siglas "CHML" recortadas (barra de arriba y favicon)
#   sin-mastil : encabezado (sin uso por ahora)
#   con-mastil : portada / "acerca de"
logo_marca <- function(tipo = c("chml", "sin-mastil", "con-mastil"), clase = NULL,
                       alt = "Municipalidad de Chos Malal") {
  tipo <- match.arg(tipo)
  tags$span(class = paste(c("logo-marca", clase), collapse = " "),
    tags$img(src = paste0("logo-", tipo, "-color.png"), class = "logo-claro", alt = alt),
    tags$img(src = paste0("logo-", tipo, "-blanco.png"), class = "logo-oscuro", alt = "", `aria-hidden` = "true"))
}
