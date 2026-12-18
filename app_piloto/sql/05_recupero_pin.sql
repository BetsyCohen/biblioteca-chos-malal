-- Registro de pedidos de "¿Olvidaste tu PIN?" (sirve para limitar a 3 pedidos por hora por mail).
-- Correr como superusuario, una sola vez:
--   psql -h localhost -p 5433 -U admin -d biblioteca -f sql/05_recupero_pin.sql
CREATE TABLE IF NOT EXISTS recupero_pin (
  recupero_id  bigserial PRIMARY KEY,
  mail_norm    text NOT NULL,                       -- mail en minúsculas, haya o no un voluntario con ese mail
  solicitado   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS recupero_pin_mail_idx ON recupero_pin (mail_norm, solicitado);
GRANT SELECT, INSERT ON recupero_pin TO shiny_app;
GRANT USAGE, SELECT ON SEQUENCE recupero_pin_recupero_id_seq TO shiny_app;
REVOKE ALL ON recupero_pin FROM analista_ro;        -- el analista no necesita ver esto
