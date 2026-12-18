-- Cambios del 23/11 sobre una base ya creada con 01_schema.sql (no borra datos).
-- L6 (géneros leídos): pasa de "si/no" por género a casillas (verdadero/falso).
-- Actividades culturales: se agregan las opciones "ninguna" de cada pregunta.
-- Si preferís empezar de cero en el piloto, alcanza con recrear la base con el 01_schema.sql nuevo.
BEGIN;
ALTER TABLE voluntario
  ALTER COLUMN genero_narrativa_u12m  TYPE boolean USING (genero_narrativa_u12m  = 'si'),
  ALTER COLUMN genero_historia_u12m   TYPE boolean USING (genero_historia_u12m   = 'si'),
  ALTER COLUMN genero_poesia_u12m     TYPE boolean USING (genero_poesia_u12m     = 'si'),
  ALTER COLUMN genero_biografias_u12m TYPE boolean USING (genero_biografias_u12m = 'si'),
  ALTER COLUMN genero_politica_u12m   TYPE boolean USING (genero_politica_u12m   = 'si'),
  ALTER COLUMN genero_ensayos_u12m    TYPE boolean USING (genero_ensayos_u12m    = 'si'),
  ALTER COLUMN genero_teatro_u12m     TYPE boolean USING (genero_teatro_u12m     = 'si'),
  ALTER COLUMN genero_cientificos_u12m TYPE boolean USING (genero_cientificos_u12m = 'si'),
  ALTER COLUMN genero_escolares_u12m  TYPE boolean USING (genero_escolares_u12m  = 'si'),
  ALTER COLUMN genero_comic_u12m      TYPE boolean USING (genero_comic_u12m      = 'si'),
  ALTER COLUMN genero_arte_u12m       TYPE boolean USING (genero_arte_u12m       = 'si'),
  ALTER COLUMN genero_autoayuda_u12m  TYPE boolean USING (genero_autoayuda_u12m  = 'si'),
  ALTER COLUMN genero_religion_u12m   TYPE boolean USING (genero_religion_u12m   = 'si'),
  ALTER COLUMN genero_salud_u12m      TYPE boolean USING (genero_salud_u12m      = 'si');
ALTER TABLE voluntario
  ADD COLUMN IF NOT EXISTS act_ninguna_u12m boolean,
  ADD COLUMN IF NOT EXISTS act_ninguna_biblio boolean;
COMMIT;
