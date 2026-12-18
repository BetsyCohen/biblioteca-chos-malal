# App piloto · Relevamiento Biblioteca Olascoaga (Chos Malal)

Una sola app Shiny: ingreso con ID + PIN, alta de voluntarios/as, carga de libros (con borrador), "Mis datos".
Los formularios salen de `tools/draft_formularios.xlsx` (fuente única de verdad).

## Estructura
- `sql/01_schema.sql`, `02_opciones.sql`, `03_roles.sql`: base de datos.
- `app/`: la app (`app.R`, `global.R`, `R/` módulos, `spec/` formularios generados, `www/` estilos y logo).
- `tools/build_spec.py` + `draft_formularios.xlsx`: regenera `app/spec/*.csv` y `sql/01-02` cuando cambia la planilla.
- `tests/`: pruebas.

## Paso a paso (primera vez)

### 1. Levantar Postgres
En `D:\biblioteca-chos-malal` (ya lo tenés): `docker compose up -d`. Verificá con `docker ps` que `biblioteca_postgres` esté "Up" (puerto 5433).

### 2. Crear las tablas (DBeaver o psql)
Conectate a `localhost:5433`, base `biblioteca`, con tu usuario administrador. Abrí y ejecutá **en este orden**:
1. `sql/01_schema.sql` (crea las tablas)
2. `sql/02_opciones.sql` (carga las listas de opciones)
3. `sql/03_roles.sql` (crea los usuarios `shiny_app` y `analista_ro`). Este archivo necesita dos claves nuevas que elegís vos (largas, sin comillas simples). Desde una terminal:
   `docker exec -i biblioteca_postgres psql -U <tu_admin> -d biblioteca -v pw_app="'CLAVE_APP'" -v pw_analista="'CLAVE_ANALISTA'" < sql/03_roles.sql`
   Anotá las claves en tu gestor de contraseñas; **no las pegues en chats ni en el código**.

### 3. Paquetes de R
```r
install.packages(c("shiny","shinyWidgets","shinyjs","bslib","tidyverse","DBI","RPostgres","pool","sodium","blastula","magick","readr"))
```

### 4. Variables de entorno
Copiá `.Renviron.example` como `app/.Renviron` y completá `APP_PG_PASSWORD` (la CLAVE_APP) y `SMTP_PASSWORD`.
Reiniciá R (Session > Restart R).

**Mail del piloto (chosmalalb@gmail.com):** Gmail no deja usar la clave normal. Hay que (a) activar la verificación en dos pasos de esa cuenta y (b) crear una "contraseña de aplicación" (myaccount.google.com > Seguridad > Contraseñas de aplicaciones): son 16 letras. Esa va en `SMTP_PASSWORD`. No la compartas con nadie.

### 5. Correr la app
En RStudio abrí `app/app.R` y tocá "Run App". Primero hacé un alta (botón "Quiero ser voluntario/a"); con `MOSTRAR_PIN_EN_PANTALLA=TRUE` el ID y el PIN aparecen también en pantalla, útil para pruebas.

### 6. Mirar los datos desde R
```r
library(DBI); library(dplyr)
con <- dbConnect(RPostgres::Postgres(), host="localhost", port=5433, dbname="biblioteca",
                 user="analista_ro", password=Sys.getenv("ANALISTA_PG_PASSWORD"))
tbl(con, "libro") |> collect()
tbl(con, "relevamiento") |> count(tipo_relevamiento, estado)
```
`analista_ro` solo lee y no ve los PIN.

## Actualizar una base ya creada
Si ya corriste `01`, `02` y `03` con una versión anterior, corré **una sola vez** `sql/04_cambios_23nov.sql` (no borra datos):
`docker exec -i biblioteca_postgres psql -U admin -d biblioteca < sql\04_cambios_23nov.sql`
Si empezás de una base nueva, alcanza con `01`, `02` y `03`; el `04` no hace falta.

## Versión del 8/12 (v4)
No cambia la estructura de las tablas: no hace falta el `04` de nuevo. Conviene volver a correr `sql\02_opciones.sql` (actualiza los nombres de las temáticas sin los números; la app funciona igual sin hacerlo).

## Versión del 9/12 (v5)
**Hay que correr un SQL nuevo, una sola vez** (crea la tabla que cuenta los pedidos de "¿Olvidaste tu PIN?"; no toca ni borra datos). En cmd, desde la carpeta del proyecto:
`docker exec -i biblioteca_postgres psql -U admin -d biblioteca < sql\05_recupero_pin.sql`
Cambios: "Cerrar sesión" (con aviso si estás en medio de un libro), recuperación de PIN por mail (3 pedidos por hora por mail), "Mis libros" con fecha de inicio, listas largas del alta en dos columnas en pantallas anchas, sin texto del tejuelo dentro del formulario (queda el aviso) y, en Encuadernación, el estado de las tapas se oculta si el libro no tiene tapa.
No reemplaces tu `app/.Renviron`.

## Datos de prueba
`APP_ENV=piloto` marca todo con `es_piloto = TRUE` para poder separarlo después de los datos reales.

## Cambiar formularios
Editá `tools/draft_formularios.xlsx` y corré `python3 tools/build_spec.py`. Si cambió la estructura de tablas, hay que re-aplicar `01_schema.sql` (en el piloto se puede recrear la base vacía).

## Logo y colores
Poné el logo en `app/www/logo.png` y ajustá `--marca` en `app/www/style.css` y `primary` en `app.R` (objeto `TEMA`).

## Fotos
Se guardan en `FOTOS_DIR` (por defecto `app/fotos/AAAA-MM/`); la base solo guarda la ruta. Hacer backup de esa carpeta junto con la base.
