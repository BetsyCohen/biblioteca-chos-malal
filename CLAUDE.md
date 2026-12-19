# CLAUDE.md — App piloto · Relevamiento Biblioteca Olascoaga (Chos Malal)

Contexto para Claude Code. Leelo antes de tocar el repo. Idioma de trabajo: **español rioplatense** (voseo) en comentarios, mensajes de la app y respuestas.

## Qué es esto
Piloto de una app **R + Shiny** para el proyecto participativo de relevamiento del fondo bibliográfico histórico de la Biblioteca Pública Municipal Manuel José Olascoaga (Chos Malal, Neuquén), de la FEN (directora: Carina). Voluntarios/as se dan de alta, cargan libros (identificación, triage de conservación, fotos) y consultan "Mis datos" y "Mis libros". Los datos van a **Postgres 16 en Docker** para armar luego indicadores y tableros.

- Usuaria/desarrolladora: Betsabé Cohen (consultora NIS para la FEN). R es su lenguaje nativo; **SQL y Docker son su punto débil**: dar instrucciones paso a paso, en Windows, y preguntar antes de aplicar cambios de UX ambiguos (prefiere propuesta previa).
- Corre la app **localmente en Windows** (`D:\biblioteca-chos-malal\app_piloto`). Base en `localhost:5433`, db `biblioteca`, usuario admin `admin`. Pasar a un servidor (con HTTPS) es una etapa posterior.
- El piloto usa **datos de prueba** (`APP_ENV=piloto` marca `es_piloto = TRUE`) hasta que ella avise.
- Mail de prueba: chosmalalb@gmail.com (SMTP Gmail, puerto 465, contraseña de aplicación).

## Estilo de código (importante)
- **tidyverse**: `dplyr`, `tibble`, `readr`, pipe nativo `|>`; `tibble::as_tibble()` en resultados de consultas; `purrr`/`vapply` antes que bucles manuales cuando aclara.
- **Modular**: un módulo Shiny por pantalla (`mod_*_ui` / `mod_*_server` con `moduleServer`), lógica pura en funciones sin Shiny (`triage.R`, `validate.R`, `persist.R`, `spec.R`) para poder testearla.
- **shinyWidgets** para los controles: `actionBttn`, `prettyRadioButtons`, `prettyCheckbox(Group)`, `pickerInput`, `radioGroupButtons`, `progressBar`. Los botones nuevos deben verse igual que "Mis libros"/"Mis datos"/"Adelante" (`style = "simple"`, `color = "primary"`; nunca `color = "default"`, queda invisible).
- **Formularios paginados** con "Adelante" / "Atrás"; se guarda al avanzar.
- Código y comentarios en español, funciones en `snake_case`, sin claves en el código.
- Preferir `Write`/`Edit` para archivos; Bash solo para correr cosas.

## Decisiones de diseño principales
- **Formularios guiados por especificación.** Fuente única de verdad: `tools/draft_formularios.xlsx` → `python3 tools/build_spec.py` genera `app/spec/*.csv` y `sql/01_schema.sql` + `sql/02_opciones.sql`. No editar los CSV/SQL generados a mano: cambiar el Excel (o `build_spec.py` para overrides) y regenerar. Columnas del spec: `pagina_id, seccion, id_pregunta, label, input_type, mandatory_type, show_if, options, val_min, val_max, val_regex, val_maxchar, tabla, columna, tipo_dato, multi, grupo, label_fila, aleatorio, notes`.
- **Condicionales** (`show_if`) son expresiones de R evaluadas por `eval_cond()` sobre el contexto de respuestas (`make_ctx`). Una condición que falla o referencia algo inexistente cuenta como FALSE. Las respuestas de preguntas ocultas se descartan al guardar (`clean_answers`).
- **Módulo genérico** `mod_form_server(id, spec, paginas, opciones, base_ctx, derive, on_leave, on_submit, on_photo_delete, submit_label, submit_when)` devuelve `list(load, answers, page, ctx)`. Los hooks pueden devolver `ok`, `msg`, `field_errors` (error en línea), `finish`, `ui`, `answers`.
- **Grupos** (columna `grupo`): filas con el mismo grupo se dibujan como una sola pregunta con título y filas (casillas booleanas tipo matriz); listas de ≥8 filas van en dos columnas en pantallas anchas (`.matriz-cols`). Filas `_ninguna_` son excluyentes. `aleatorio = TRUE` da orden aleatorio fijo por sesión (otro/ninguna al final).
- **Triage de libros**: patología → `cuarentena`; frágil o características especiales → `ampliado`; resto → `regular`. Caja de color: verde/naranja/amarillo relevables; azul/negra → libro `descartado`. `book_id` sale de una secuencia; **tejuelo = `<caja_color>_<book_id>`**. Los borradores se retoman con `load_libro_state` desde el tejuelo.
- **Fotos**: selector por slot (`radioGroupButtons` archivo/cámara, sin selección inicial), hasta 3 adicionales, "Eliminar imagen" borra archivo y ruta en DB, redimensionado con `magick` (`FOTOS_MAX_PX`). La base guarda solo la ruta; carpeta `FOTOS_DIR` se respalda junto con la base.
- **Acceso a la DB**: `pool` + `DBI` + `RPostgres`; helpers `db_get/db_exec/db_upsert/db_update/db_tx`; literales con `DBI::ANSI()` (independiente del driver). Roles: `shiny_app` (lee/escribe, sin borrar estructura) y `analista_ro` (solo lectura; en `voluntario` solo columnas permitidas, nunca `pin_hash`; por eso en R se arma el `SELECT` con columnas explícitas y no se usa `tbl()` sobre `voluntario`).
- **Auth**: ID + PIN de 6 dígitos (hash con `sodium`/argon2), bloqueo 15 min tras 5 intentos. **Recuperación de PIN** por mail (nunca en pantalla), 3 pedidos/hora por mail registrados en `recupero_pin`, respuesta genérica que no revela si el mail existe.
- **Legal/seguridad**: Ley 25.326; solo agregados para publicar; el titular legal de la base es el municipio. Secretos únicamente en `app/.Renviron` (no versionar): `APP_ENV, APP_URL, PGHOST, PGPORT, PGDATABASE, APP_PG_USER, APP_PG_PASSWORD, ANALISTA_PG_PASSWORD, FOTOS_DIR, FOTOS_MAX_PX, MOSTRAR_PIN_EN_PANTALLA, SMTP_USER, SMTP_HOST, SMTP_PORT, SMTP_PASSWORD`. No pegar claves en chats ni código.
- **Fechas** en `America/Argentina/Buenos_Aires`, formato `dd/mm/aaaa HH:MM`.
- **Identidad visual** (colores, Poppins y logos autorizados y provistos por el municipio): `app/_brand.yml` → `bs_theme(brand = "_brand.yml")` en `app.R` (requiere el paquete `brand.yml`). Modo claro/oscuro con `bslib::input_dark_mode(id = "modo", mode = "light")` (arranca siempre en claro), ubicado en la barra estática fuera de `renderUI` para no perder el estado. El paquete de R no soporta colores claro/oscuro en brand.yml: los ajustes de oscuro están en `bs_add_rules()` de `app.R` y en las variables `--btn-*`, `--ok`, `--error`, etc. de `style.css`. Nada de colores fijos en el CSS: usar `var(--bs-*)` o esas variables. Logos: `chml` (siglas) en la barra y favicon, `con-mastil` en la portada del login, `sin-mastil` sin uso por ahora (encabezado). Contraste (WCAG AA): el verde `#068D64` no da con texto blanco, por eso `success` es `#05795A`; naranja, amarillo y verde claro solo con texto oscuro; en oscuro el azul pasa a `#5BB4D6` y el verde a `#3DBE97`. shinyWidgets (`actionBttn`, `pretty*`) trae colores fijos: se sobrescriben en `style.css` (los `pretty*` con el prefijo `[data-bs-theme]` para ganar en especificidad).

## Estructura de carpetas
```
biblioteca-chos-malal/                    # raíz del repo (Git)
├── CLAUDE.md                 # este archivo (contexto para Claude Code; sin versionar aún)
├── docker-compose.yml        # servicio Postgres 16 (contenedor biblioteca_postgres, puerto 5433)
├── .env                      # variables de entorno de Docker; ignorado por git
├── .Rhistory                 # historial de R; ignorado por git, no es código
├── .Rproj.user/              # estado local de RStudio; ignorado por git, no es código
├── biblioteca-chos-malal.Rproj  # proyecto de RStudio (abrir desde acá)
├── testeo datos de app piloto.R # TEMPORAL: prueba para verificar que los datos cargados en la app se guarden bien (rol analista_ro); borrar más adelante
├── app_piloto_v4.zip         # TEMPORAL: respaldo del piloto v4 (ignorado por git); borrar más adelante
├── app_piloto_v5.zip         # TEMPORAL: respaldo del piloto v5 (ignorado por git); borrar más adelante
└── app_piloto/
    ├── README.md             # pasos de instalación y notas por versión
    ├── .Renviron.example     # plantilla de secretos; copiar a app/.Renviron (no versionar el real)
    ├── app/
    │   ├── app.R             # global + UI + server; ruteo por rv$view (login, alta, home, menu, libro, misdatos, mislibros)
    │   ├── _brand.yml        # identidad visual del municipio: paleta, Poppins y logos (lo lee bs_theme(brand = ))
    │   ├── .Renviron         # secretos locales (ignorado por git)
    │   ├── .Rhistory         # historial de R (ignorado por git, no es código)
    │   ├── R/                # lógica y módulos Shiny, uno por archivo
    │   │   ├── config.R      # app_config() desde variables de entorno
    │   │   ├── db.R          # pool y helpers SQL
    │   │   ├── spec.R        # lectura de specs, make_ctx, eval_cond
    │   │   ├── triage.R      # derive_libro, paginas_visibles, exclusivos
    │   │   ├── validate.R    # validate_page, isbn_ok
    │   │   ├── persist.R     # guardado/lectura (voluntario, libro, relevamiento, fotos, list_libros)
    │   │   ├── photos.R      # store_photo (redimensionado)
    │   │   ├── auth.R        # PIN, login_check, recuperar_pin
    │   │   ├── mail.R        # smtp_enviar, send_alta_mail, send_pin_mail
    │   │   ├── branding.R    # logo_marca(): dibuja el logo en color y en blanco; el CSS muestra el que toca según el modo
    │   │   ├── widgets.R     # render_item / render_page_items, fotos, orden aleatorio
    │   │   ├── mod_form.R    # módulo genérico de formulario paginado
    │   │   ├── mod_login.R, mod_alta.R, mod_home.R, mod_libro.R
    │   │   └── mod_mis_datos.R, mod_mis_libros.R
    │   ├── spec/             # GENERADO (no editar a mano): alta_spec.csv, libro_spec.csv, paginas.csv, opciones.csv
    │   ├── www/              # style.css, logos del municipio (*-color / *-blanco; "chml" = siglas recortadas, hechas con magick), favicon.png, paleta-colores.jpg
    │   └── fotos/            # fotos subidas, en subcarpetas por mes (p. ej. 2026-12); no versionar
    ├── sql/
    │   ├── 01_schema.sql     # GENERADO: tablas
    │   ├── 02_opciones.sql   # GENERADO: listas de opciones
    │   ├── 03_roles.sql      # roles shiny_app / analista_ro (claves por variable psql)
    │   ├── 04_cambios_23nov.sql  # migración única (ya aplicada)
    │   └── 05_recupero_pin.sql   # tabla recupero_pin (correr una vez)
    ├── tools/
    │   ├── draft_formularios.xlsx  # fuente de verdad de los formularios
    │   └── build_spec.py     # genera spec CSV + SQL a partir del Excel
    └── tests/                # tests de lógica/módulos (test_*.R) y smoke tests que solo renderizan (smoke_*.R)
```
Tablas principales: `voluntario`, `libro`, `relevamiento` (+ `relevamiento_regular`, `relevamiento_ampliado`), `respuesta_multiple`, `foto_adicional`, `opcion`, `recupero_pin`.

## Cómo correr y probar
- App: abrir `app/app.R` en RStudio → Run App (necesita Docker con Postgres arriba y `app/.Renviron`).
- Tests: `LC_ALL=C.UTF-8 Rscript tests/<archivo>.R` contra un Postgres de prueba (los tests actuales usan socket `/tmp`, puerto 5440, `RPostgreSQL`); `smoke_*` solo renderizan. Los tests de módulos usan `shiny::testServer`.
- Regenerar formularios: `python3 tools/build_spec.py` y revisar el `diff` de `app/spec` y `sql/01_schema.sql`; si cambió el esquema hay que avisarle a Betsabé qué SQL correr.
- Windows: ejecutar SQL desde **cmd** con `<` (PowerShell no lo permite), p. ej. `docker exec -i biblioteca_postgres psql -U admin -d biblioteca < sql\05_recupero_pin.sql`.

## Trampas conocidas de Shiny/R en este proyecto
- `global.R` no se ejecuta al lanzar `app.R`: todo el global vive en `app.R`.
- No leer reactivos dentro de `session$onFlushed` fuera de un contexto reactivo (cuelga la sesión: pantalla gris).
- `htmltools::tagQuery()$find("input[type=file]")` no funciona; usar `find("input")$filter(...)`.
- `RPostgres` devuelve `integer64` en conteos (convertir con `as.integer`).
- `fileInput` con `capture = "environment"` abre la cámara solo en celulares/tablets.
- pretty-checkbox (shinyWidgets) no corta renglones (`white-space: nowrap`) y posiciona la casilla con porcentajes: un texto largo se pisaba con la columna 2. `style.css` lo corrige para `.pretty.p-curve` (casillas) con sangría y la casilla arriba; los radios (`p-round`) siguen en línea.
- En los grupos (`matriz-fila`), solo las filas 2..n traen el contenedor `.item-error`; vacío, se oculta con CSS para que el espacio entre filas sea parejo.
- Los avisos (`showNotification`) tienen un color por tipo en `style.css` (`warning` = naranja de la marca); el prefijo `[data-bs-theme]` es necesario para ganarle a Shiny/bslib.
- `R` solo lee `.Renviron` al arrancar y desde la carpeta de trabajo; `app.R` lo lee con `readRenviron(".Renviron")` por si se abrió RStudio desde la raíz del repo.

## Estado y pendientes
- Hecho (v5, 9/12): cerrar sesión con confirmación, recuperación de PIN, "Mis libros" con fecha de inicio, listas largas en dos columnas, sin texto de tejuelo en el formulario, tapas ocultas si "Sin tapa".
- Hecho (18/12): **identidad visual** aplicada (paleta, Poppins, logos, modo claro/oscuro); el municipio autorizó el uso. Falta revisarla con la app completa y la base arriba (formularios largos, alta, fotos, selector de fechas en oscuro).
- Hecho (18/12, correcciones V6): espaciado parejo en "Hábitos de lectura", textos largos de las actividades en dos renglones, aviso del tejuelo en naranja `warning`. Verificado solo en una vista previa sin base de datos.
- Pendiente: segunda revisión variable por variable de cómo ambos formularios caen en la DB; prueba de cámara en celular (la mini app no conectaba por red local); pasar a datos reales cuando Betsabé avise; despliegue en servidor con HTTPS; diseño de tablero por usuario/KPIs.
