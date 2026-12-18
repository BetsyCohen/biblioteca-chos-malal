-- Usuarios de la base. Correr como superusuario (el de tu docker-compose), pasando las claves por variable:
--   psql -h localhost -p 5433 -U <superusuario> -d biblioteca -v pw_app="'clave_app'" -v pw_analista="'clave_analista'" -f sql/03_roles.sql
-- (las claves van entre comillas simples dentro de las dobles, como arriba)
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'shiny_app') THEN CREATE ROLE shiny_app LOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'analista_ro') THEN CREATE ROLE analista_ro LOGIN; END IF;
END $$;
ALTER ROLE shiny_app    PASSWORD :pw_app;
ALTER ROLE analista_ro  PASSWORD :pw_analista;

GRANT USAGE ON SCHEMA public TO shiny_app, analista_ro;
-- La app lee y escribe, pero no borra ni cambia la estructura
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO shiny_app;
GRANT DELETE ON respuesta_multiple, foto_adicional TO shiny_app;   -- para reescribir casillas múltiples al volver atrás
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO shiny_app;
-- R (análisis): solo lectura
GRANT SELECT ON ALL TABLES IN SCHEMA public TO analista_ro;
-- Vale para tablas futuras
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO analista_ro;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE ON TABLES TO shiny_app;
-- El analista no necesita ver el hash del PIN
REVOKE SELECT ON voluntario FROM analista_ro;
GRANT SELECT (volunteer_id, rol, nombre, apellido, celular, mail, sexo_dni, identidad_genero, fecha_nacimiento, ocupacion, ocupacion_otro, profesion,
  nacimiento_pais, nacimiento_provincia, nacimiento_ciudad, residencia_pais, residencia_provincia, residencia_ciudad, nivel_educativo, nivel_completo,
  leyo_libro_u12m, n_libros_u12m, n_libros_autor_arg_u12m, lectura_por_trabajo, lectura_por_estudio, lectura_por_ocio, motivo_eleccion_ult_libro,
  motivo_no_lectura, motivo_no_lectura_otro, libros_en_hogar, n_libros_hogar, compro_libros_u12m, visito_esta_biblioteca, visito_otra_biblioteca,
  genero_narrativa_u12m, genero_historia_u12m, genero_poesia_u12m, genero_biografias_u12m, genero_politica_u12m, genero_ensayos_u12m, genero_teatro_u12m, genero_cientificos_u12m, genero_escolares_u12m, genero_comic_u12m, genero_arte_u12m, genero_autoayuda_u12m, genero_religion_u12m, genero_salud_u12m, act_series_pelis_arg_u12m, act_series_pelis_arg_biblio, act_series_pelis_ext_u12m, act_series_pelis_ext_biblio, act_leer_noticias_u12m, act_leer_noticias_biblio, act_musica_vivo_u12m, act_musica_vivo_biblio, act_videojuegos_u12m, act_videojuegos_biblio, act_teatro_u12m, act_teatro_biblio, act_danza_u12m, act_danza_biblio, act_museo_u12m, act_museo_biblio, act_ferias_artesanales_u12m, act_ferias_artesanales_biblio, act_ferias_gastronomia_u12m, act_ferias_gastronomia_biblio, act_penias_carnavales_u12m, act_penias_carnavales_biblio, act_freestyle_trap_u12m, act_freestyle_trap_biblio, act_talleres_u12m, act_talleres_biblio,
  salud_alergia, salud_respiratoria, salud_vision_parcial, salud_celiaquia, salud_otra_condicion, alta_estado, es_piloto, fecha_alta) ON voluntario TO analista_ro;
