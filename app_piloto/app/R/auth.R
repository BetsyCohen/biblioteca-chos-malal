# PIN e ingreso
gen_pin <- function() {
  b <- as.integer(sodium::random(4))
  sprintf("%06d", as.integer(sum(b * 256^(0:3)) %% 1e6))
}
hash_pin   <- function(pin) sodium::password_store(pin)
verify_pin <- function(hash, pin) isTRUE(tryCatch(sodium::password_verify(hash, pin), error = function(e) FALSE))

MAX_INTENTOS <- 5L; BLOQUEO_MIN <- 15

# Devuelve list(ok, user, msg)
login_check <- function(con, id, pin, ahora = Sys.time()) {
  id <- suppressWarnings(as.integer(gsub("\\D", "", id %||% "")))
  if (is.na(id) || !nzchar(pin %||% "")) return(list(ok = FALSE, msg = "Ingresá tu ID y tu PIN."))
  u <- db_get(con, "SELECT volunteer_id, nombre, apellido, rol, pin_hash, alta_estado, intentos_fallidos, bloqueado_hasta FROM voluntario WHERE volunteer_id = ?id", id = id)
  gen <- list(ok = FALSE, msg = "ID o PIN incorrectos.")
  if (nrow(u) == 0 || u$alta_estado != "otorgada") return(gen)
  if (!is.na(u$bloqueado_hasta) && u$bloqueado_hasta > ahora)
    return(list(ok = FALSE, msg = "Demasiados intentos. Esperá unos minutos y volvé a probar."))
  if (verify_pin(u$pin_hash, pin)) {
    db_exec(con, "UPDATE voluntario SET intentos_fallidos = 0, bloqueado_hasta = NULL WHERE volunteer_id = ?id", id = id)
    return(list(ok = TRUE, user = list(id = u$volunteer_id, nombre = u$nombre, apellido = u$apellido, rol = u$rol)))
  }
  n <- u$intentos_fallidos + 1L
  if (n >= MAX_INTENTOS) {
    db_exec(con, "UPDATE voluntario SET intentos_fallidos = 0, bloqueado_hasta = now() + interval '15 minutes' WHERE volunteer_id = ?id", id = id)
  } else db_exec(con, "UPDATE voluntario SET intentos_fallidos = ?n WHERE volunteer_id = ?id", n = n, id = id)
  gen
}

# ---- Recuperación de PIN
RECUPERO_MAX <- 3L   # pedidos por mail y por hora
MSG_RECUPERO <- "Si ese mail está registrado, te enviamos un PIN nuevo. Revisá tu bandeja de entrada (y el spam)."

# Devuelve list(ok, msg). Nunca revela si el mail existe; el PIN nuevo solo sale por mail.
# `enviar` se puede reemplazar en las pruebas.
recuperar_pin <- function(con, cfg, mail, enviar = send_pin_mail) {
  mail <- tolower(trimws(mail %||% ""))
  if (!grepl("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", mail, perl = TRUE)) return(list(ok = FALSE, msg = "Escribí un mail válido."))
  n <- db_get(con, "SELECT count(*) AS n FROM recupero_pin WHERE mail_norm = ?m AND solicitado > now() - interval '1 hour'", m = mail)$n
  if (as.integer(n) >= RECUPERO_MAX)
    return(list(ok = FALSE, msg = "Pediste el PIN demasiadas veces. Probá de nuevo en una hora."))
  db_exec(con, "INSERT INTO recupero_pin (mail_norm) VALUES (?m)", m = mail)   # se cuenta exista o no el mail
  u <- db_get(con, "SELECT volunteer_id, nombre FROM voluntario WHERE lower(mail) = ?m AND alta_estado = 'otorgada'", m = mail)
  if (nrow(u) == 1) {
    pin <- gen_pin()
    r <- enviar(cfg, mail, u$nombre, u$volunteer_id, pin)
    if (isTRUE(r$ok)) {
      db_exec(con, "UPDATE voluntario SET pin_hash = ?h, intentos_fallidos = 0, bloqueado_hasta = NULL WHERE volunteer_id = ?id",
              h = hash_pin(pin), id = u$volunteer_id)
    } else message("[recupero de PIN] no se pudo enviar el mail: ", r$error)   # el PIN anterior sigue vigente
  }
  list(ok = TRUE, msg = MSG_RECUPERO)
}
