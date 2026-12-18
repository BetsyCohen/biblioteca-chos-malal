# Envío SMTP común (devuelve list(ok, error))
smtp_enviar <- function(cfg, to, subject, md_body) {
  if (!requireNamespace("blastula", quietly = TRUE) || !nzchar(cfg$smtp$user) || !nzchar(Sys.getenv("SMTP_PASSWORD")))
    return(list(ok = FALSE, error = "El envío de mails no está configurado (SMTP_USER / SMTP_PASSWORD)."))
  tryCatch({
    blastula::smtp_send(blastula::compose_email(body = blastula::md(md_body)), from = cfg$smtp$user, to = to, subject = subject,
                        credentials = blastula::creds_envvar(user = cfg$smtp$user, pass_envvar = "SMTP_PASSWORD",
                                                             host = cfg$smtp$host, port = cfg$smtp$port, use_ssl = cfg$smtp$port == 465))
    list(ok = TRUE)
  }, error = function(e) list(ok = FALSE, error = conditionMessage(e)))
}

# Mail de recuperación de PIN (el PIN nuevo solo viaja por mail)
send_pin_mail <- function(cfg, to, nombre, id, pin)
  smtp_enviar(cfg, to, "Tu nuevo PIN — Biblioteca Olascoaga", paste0(
    "Hola ", nombre, ",\n\nPediste un PIN nuevo para ingresar a la app de relevamiento de la Biblioteca Olascoaga.\n\n",
    "- **ID:** ", id, "\n- **PIN nuevo:** ", pin, "\n\nIngresá en: ", cfg$app_url,
    "\n\nEl PIN anterior ya no funciona. Si no lo pediste vos, avisanos."))

# Envío del mail con ID y PIN. La clave SMTP se lee de la variable de entorno SMTP_PASSWORD.
send_alta_mail <- function(cfg, to, nombre, id, pin) {
  if (!requireNamespace("blastula", quietly = TRUE) || !nzchar(cfg$smtp$user) || !nzchar(Sys.getenv("SMTP_PASSWORD")))
    return(list(ok = FALSE, error = "El envío de mails no está configurado (SMTP_USER / SMTP_PASSWORD)."))
  cuerpo <- blastula::compose_email(body = blastula::md(paste0(
    "Hola ", nombre, ",\n\n¡Gracias por sumarte al voluntariado de la Biblioteca Pública Municipal Manuel José Olascoaga!\n\n",
    "Tus datos para ingresar:\n\n- **ID:** ", id, "\n- **PIN:** ", pin, "\n\nIngresá desde cualquier computadora o tablet en: ", cfg$app_url,
    "\n\nGuardá este mail: el PIN es personal y no lo compartas.\n")))
  tryCatch({
    blastula::smtp_send(cuerpo, from = cfg$smtp$user, to = to, subject = "Tu alta como voluntario/a — Biblioteca Olascoaga",
                        credentials = blastula::creds_envvar(user = cfg$smtp$user, pass_envvar = "SMTP_PASSWORD",
                                                             host = cfg$smtp$host, port = cfg$smtp$port, use_ssl = cfg$smtp$port == 465))
    list(ok = TRUE)
  }, error = function(e) list(ok = FALSE, error = conditionMessage(e)))
}
