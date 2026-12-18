## testeo de carga de datos ## 

## Setup ----


library(DBI)
library(dplyr)


readRenviron("D:/biblioteca-chos-malal/app_piloto/app/.Renviron")
con <- dbConnect(RPostgres::Postgres(), 
                 host = "localhost", 
                 port = 5433, 
                 dbname = "biblioteca",
                 user = "analista_ro", 
                 password = Sys.getenv("ANALISTA_PG_PASSWORD")
                 )

# Libros + relevamiento, una fila por libro
libros <- tbl(con, "libro") |> inner_join(tbl(con, "relevamiento"), by = "book_id") |> collect()
glimpse(libros)

# Respuestas de selección múltiple (una fila por opción marcada)
tbl(con, "respuesta_multiple") |> collect()

# Voluntarios: el usuario analista no puede leer el hash del PIN, así que hay que pedir solo las columnas permitidas
cols <- dbGetQuery(con, "select column_name from information_schema.column_privileges
                         where table_name = 'voluntario' and grantee = 'analista_ro'")$column_name

voluntarios <- dbGetQuery(con, paste0('select ', paste0('"', cols, '"', collapse = ", "), ' from voluntario')) |> as_tibble()
voluntarios
tbl(con, "voluntario") |> select(all_of(cols)) |> collect()

dbDisconnect(con)