# Configuración: todo sale de variables de entorno (.Renviron en tu PC, variables del contenedor en el servidor).
# Nunca poner claves en el código.
app_config <- function() {
  list(
    env          = Sys.getenv("APP_ENV", "piloto"),               # "piloto" | "produccion"
    app_url      = Sys.getenv("APP_URL", "http://localhost:3838"),
    db = list(
      host     = Sys.getenv("PGHOST", "localhost"),
      port     = as.integer(Sys.getenv("PGPORT", "5433")),
      dbname   = Sys.getenv("PGDATABASE", "biblioteca"),
      user     = Sys.getenv("APP_PG_USER", "shiny_app"),
      password = Sys.getenv("APP_PG_PASSWORD", "")
    ),
    fotos_dir    = Sys.getenv("FOTOS_DIR", "fotos"),
    fotos_max_px = as.integer(Sys.getenv("FOTOS_MAX_PX", "1600")),
    mostrar_pin  = identical(toupper(Sys.getenv("MOSTRAR_PIN_EN_PANTALLA", "FALSE")), "TRUE"),  # solo para pruebas
    smtp = list(
      user = Sys.getenv("SMTP_USER", ""),
      host = Sys.getenv("SMTP_HOST", "smtp.gmail.com"),
      port = as.integer(Sys.getenv("SMTP_PORT", "465"))
      # la clave se lee de SMTP_PASSWORD
    )
  )
}
`%||%` <- function(a, b) if (is.null(a) || length(a) == 0 || (length(a) == 1 && is.na(a))) b else a
