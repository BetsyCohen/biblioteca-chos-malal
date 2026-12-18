#!/usr/bin/env python3
"""Genera app/spec/*.csv y sql/01_schema.sql + sql/02_opciones.sql a partir de draft_formularios.xlsx.
Uso: python3 tools/build_spec.py ruta/a/draft_formularios.xlsx
La planilla es la única fuente de verdad: si cambia una pregunta u opción, se vuelve a correr este script."""
import sys, csv, json, pathlib, re
import openpyxl
from babel import Locale

ROOT = pathlib.Path(__file__).resolve().parent.parent
xlsx = sys.argv[1] if len(sys.argv) > 1 else str(ROOT / 'tools' / 'draft_formularios.xlsx')
wb = openpyxl.load_workbook(xlsx, data_only=True)

def rows(sheet):
    ws = wb[sheet]
    it = ws.iter_rows(values_only=True)
    head = [h for h in next(it)]
    for r in it:
        if any(v is not None for v in r):
            yield {h: ('' if v is None else str(v)) for h, v in zip(head, r)}

# ---------------- catálogos ----------------
PROVINCIAS = ["Buenos Aires","Ciudad Autónoma de Buenos Aires","Catamarca","Chaco","Chubut","Córdoba","Corrientes","Entre Ríos","Formosa","Jujuy","La Pampa","La Rioja","Mendoza","Misiones","Neuquén","Río Negro","Salta","San Juan","San Luis","Santa Cruz","Santa Fe","Santiago del Estero","Tierra del Fuego, Antártida e Islas del Atlántico Sur","Tucumán"]
iso = {c['alpha_2'] for c in json.load(open('/usr/share/iso-codes/json/iso_3166-1.json'))['3166-1']}
es = Locale('es').territories
PAISES = sorted(((k, es[k]) for k in iso if k in es), key=lambda x: x[1].lower().replace('á','a').replace('é','e').replace('í','i').replace('ó','o').replace('ú','u'))
opc = []
for r in rows('opciones'):
    if r['list_id'] == 'paises':
        for i, (k, n) in enumerate(PAISES, 1): opc.append(('paises', k, n, i, 'FALSE'))
    elif r['list_id'] == 'provincias_ar':
        for i, n in enumerate(PROVINCIAS, 1): opc.append(('provincias_ar', n, n, i, 'FALSE'))
    else:
        opc.append((r['list_id'], r['value'], r['label'], int(r['orden']), r['exclusiva'].upper()))
with open(ROOT/'app/spec/opciones.csv', 'w', newline='', encoding='utf-8') as f:
    w = csv.writer(f); w.writerow(['list_id','value','label','orden','exclusiva']); w.writerows(opc)
LISTS = {}
for l, v, lab, o, ex in opc: LISTS.setdefault(l, []).append(v)

def q(s): return "'" + s.replace("'", "''") + "'"
with open(ROOT/'sql/02_opciones.sql', 'w', encoding='utf-8') as f:
    f.write("-- Generado por tools/build_spec.py. Catálogo de opciones de los formularios.\nBEGIN;\nTRUNCATE opcion;\n")
    for l, v, lab, o, ex in opc:
        f.write(f"INSERT INTO opcion(list_id,value,label,orden,exclusiva) VALUES ({q(l)},{q(v)},{q(lab)},{o},{ex});\n")
    f.write("COMMIT;\n")

# ---------------- reglas de mapeo ----------------
PAG_ALTA = {'consentimiento':'bienvenida','informacion_general':'informacion_general','habitos_lectura':'habitos_lectura','otros_habitos_culturales':'otros_habitos_culturales','condiciones_salud':'condiciones_salud','aceptacion':'condiciones_salud'}
PAGINAS_ALTA = [('bienvenida','Bienvenida'),('informacion_general','Información general'),('habitos_lectura','Hábitos de lectura'),('otros_habitos_culturales','Otros hábitos culturales'),('condiciones_salud','Condiciones de salud')]
PAG_LIBRO = {'identificacion':'identificacion','triage':'triage','dimensiones_fotos':'dimensiones','limpieza':'limpieza','relevamiento_regular':'relevamiento','ra_estado_general':'ra_estado','ra_encuadernacion':'ra_encuad','ra_bloque_hojas':'ra_hojas','ra_guardas':'ra_hojas','ra_papel':'ra_hojas','ra_intervenciones':'ra_interv','ra_patrimonial':'ra_patrim'}
RA = 'Relevamiento ampliado · '
PAGINAS_LIBRO = [('identificacion','Identificación bibliográfica',''),('triage','Triage',''),('dimensiones','Registro de dimensiones y fotográfico',''),('limpieza','Limpieza / Cuarentena',''),
 ('relevamiento','Relevamiento','tipo_relevamiento == "regular"'),
 ('ra_estado',RA+'Estado general','tipo_relevamiento == "ampliado"'),('ra_encuad',RA+'Encuadernación','tipo_relevamiento == "ampliado"'),('ra_hojas',RA+'Bloque de hojas, guardas, capitel y estado del papel','tipo_relevamiento == "ampliado"'),('ra_interv',RA+'Intervenciones anteriores','tipo_relevamiento == "ampliado"'),('ra_patrim',RA+'Información patrimonial','tipo_relevamiento == "ampliado"')]
REGLAS = { # id -> (min, max, regex)
 'n_libros_u12m':(1,None,''),'n_libros_autor_arg_u12m':(0,None,''),'n_libros_hogar':(1,None,''),
 'paginas':(1,None,''),'anio_impresion':(1450,2026,''),'alto_cm':(0.1,99.9,''),'ancho_cm':(0.1,99.9,''),'profundidad_cm':(0.1,49.9,''),
 'mail':(None,None,r'^[^@\s]+@[^@\s]+\.[^@\s]+$'),'celular':(None,None,r'^[0-9+() -]{8,20}$'),
 'autor_nombre':(None,None,r'^[^,]+,\s*[^,]+$'),'isbn':(None,None,r'^(97[89])?[0-9]{9}[0-9Xx]$')}
MAXCHAR = {'titulo':500,'subtitulo':500,'nombre':100,'apellido':100,'profesion':100,'salud_otra_condicion':500,'procedencia_descripcion':2000}
CAMPOS_ALTA_TEXT_NUM = {'n_libros_u12m','n_libros_autor_arg_u12m','n_libros_hogar'}
def tipo_dato(r, lib):
    t, i = r['input_type'], r['id_pregunta']
    if t.startswith('numericInput'): return 'numeric' if i in ('alto_cm','ancho_cm','profundidad_cm') else 'integer'
    if t.startswith('dateInput'): return 'date'
    if t.startswith('checkbox (matriz)') or t == 'checkbox': return 'boolean'
    return 'text'

alta, libro = [], []
for r in rows('form_volunt_id'):
    sec = r['seccion']
    out = dict(r); out['pagina_id'] = PAG_ALTA.get(sec, '')
    t = r['input_type']; info = t in ('texto','texto (ayuda)','texto (destacado)')
    auto = r['mandatory_type'] in ('Automático','Derivado')
    out['tabla'] = '' if (info or auto) else 'voluntario'
    out['columna'] = '' if out['tabla'] == '' else r['id_pregunta']
    out['tipo_dato'] = '' if out['tabla'] == '' else tipo_dato(r, 'alta')
    out['multi'] = 'TRUE' if t == 'checkboxGroupInput' else 'FALSE'
    alta.append(out)
for r in rows('form_book_evaluation'):
    sec, i, t = r['seccion'], r['id_pregunta'], r['input_type']
    out = dict(r); out['pagina_id'] = PAG_LIBRO.get(sec, '')
    info = t in ('texto','texto (ayuda)','texto (destacado)','video')
    multi = t == 'checkboxGroupInput'
    tabla = ''
    if sec == 'metadatos' or info: tabla = ''
    elif sec == 'identificacion': tabla = 'libro'
    elif sec == 'dimensiones_fotos': tabla = 'libro' if i in ('alto_cm','ancho_cm','profundidad_cm') else 'relevamiento'
    elif sec == 'triage': tabla = 'relevamiento'
    elif sec == 'relevamiento_regular': tabla = 'relevamiento_regular'
    elif sec.startswith('ra_'): tabla = 'relevamiento_ampliado'
    columna = i
    if multi and tabla: tabla, columna = 'respuesta_multiple', i
    if i.startswith('foto_') and i != 'foto_adicionales': columna = i + '_path'
    if i == 'fotos_adicionales': tabla, columna = 'foto_adicional', 'archivo_path'
    if i == 'tejuelo_codigo': tabla, columna = 'libro', 'tejuelo_codigo'
    out['tabla'], out['columna'] = tabla, (columna if tabla else '')
    out['tipo_dato'] = ('text' if i.startswith('foto') else tipo_dato(r, 'libro')) if tabla and tabla not in ('respuesta_multiple',) else ''
    if i in ('tiene_patologia','es_fragil','tiene_caracteristicas_especiales'): out['tipo_dato'] = 'boolean'
    out['multi'] = 'TRUE' if multi else 'FALSE'
    libro.append(out)
# ajustes de etiqueta
for r in libro:
    if r['id_pregunta'] == 'texto_tejuelo': r['label'] = r['label'] + '  {tejuelo_codigo}'
    if r['id_pregunta'] == 'texto_bienvenida': r['label'] = 'Bienvenido/a {nombre_voluntario}, vamos a completar primero algunos datos generales del libro'
    if r['id_pregunta'] == 'sin_autor': r['show_if'] = '!autor_varios'
    if r['id_pregunta'] == 'tejuelo_codigo': r['show_if'] = ''
    # Los datos del libro aparecen recién después de elegir una caja de color relevable (verde / naranja / amarillo)
    if r['pagina_id'] == 'identificacion' and r['id_pregunta'] not in ('texto_bienvenida','caja_color','texto_caja_donacion','tejuelo_codigo') and r['seccion'] != 'metadatos':
        cond = 'caja_color %in% c("verde","naranja","amarillo")'
        r['show_if'] = f"({r['show_if']}) & {cond}" if r['show_if'] else cond
# grupos de matriz
GEN = 'L6. ¿Cuáles de los siguientes géneros o tipos de libros leíste en el último año?'
for r in alta:
    r['grupo'], r['label_fila'] = '', ''
    i = r['id_pregunta']
    if i.startswith('genero_'):
        r['grupo'], r['label_fila'] = GEN, r['label'].split(' — ')[-1]
    elif i.startswith('lectura_por_'):
        r['grupo'] = 'L4. Pensando en los libros que leíste en el último año, ¿leíste por trabajo, estudio o por ocio / entretenimiento?'
        r['label_fila'] = {'lectura_por_trabajo':'Por trabajo','lectura_por_estudio':'Por estudio','lectura_por_ocio':'Ocio / entretenimiento'}[i]
    elif i.startswith('act_'):
        # dos preguntas con la misma lista de actividades (+ opción excluyente "ninguna" al final de cada una)
        r['grupo'] = ('¿Cuáles de estas actividades hiciste en los últimos 12 meses?' if i.endswith('_u12m')
                      else '¿Cuáles de estas actividades te gustaría hacer en la biblioteca? (hayas o no participado en los últimos 12 meses)')
        r['label_fila'] = r['label'].split(' — ')[0]
for r in libro: r['grupo'] = r['label_fila'] = ''

# --- ajustes tras la prueba del 23/11 (formulario de alta) ---
import re
CODIGO = re.compile(r'^[A-Z]\d+\.\s*')
for r in alta:
    r['aleatorio'] = 'FALSE'
    if r['pagina_id'] == 'habitos_lectura':               # sin numeración "L1.", "L2."... en lo que ve la persona
        r['label'] = CODIGO.sub('', r['label']); r['grupo'] = CODIGO.sub('', r['grupo'])
    if r['id_pregunta'].startswith('genero_'):             # L6: se tildan los géneros leídos (en vez de Sí/No por género)
        r['input_type'], r['tipo_dato'], r['options'] = 'checkbox (matriz)', 'boolean', ''
        r['aleatorio'] = 'TRUE'
    if r['id_pregunta'] == 'motivo_eleccion_ult_libro': r['aleatorio'] = 'TRUE'
    if r['id_pregunta'].startswith('act_'): r['aleatorio'] = 'TRUE'
for r in libro: r['aleatorio'] = 'FALSE'

# reglas de validación estructuradas
def put_rules(lst, maxchar):
    for r in lst:
        mn, mx, rx = REGLAS.get(r['id_pregunta'], (None, None, ''))
        r['val_min'], r['val_max'], r['val_regex'] = ('' if mn is None else mn), ('' if mx is None else mx), rx
        r['val_maxchar'] = maxchar.get(r['id_pregunta'], '')
put_rules(alta, MAXCHAR); put_rules(libro, MAXCHAR)

COLS = ['pagina_id','seccion','id_pregunta','label','input_type','mandatory_type','show_if','options','val_min','val_max','val_regex','val_maxchar','tabla','columna','tipo_dato','multi','grupo','label_fila','aleatorio','notes']
def dump(path, lst):
    with open(path, 'w', newline='', encoding='utf-8') as f:
        w = csv.DictWriter(f, fieldnames=COLS, extrasaction='ignore'); w.writeheader()
        for r in lst:
            if r['seccion'] != 'metadatos': w.writerow(r)
dump(ROOT/'app/spec/alta_spec.csv', alta); dump(ROOT/'app/spec/libro_spec.csv', libro)
with open(ROOT/'app/spec/paginas.csv', 'w', newline='', encoding='utf-8') as f:
    w = csv.writer(f); w.writerow(['form','pagina_id','titulo','orden','show_if'])
    for n, (p, t) in enumerate(PAGINAS_ALTA, 1): w.writerow(['alta', p, t, n, ''])
    for n, (p, t, s) in enumerate(PAGINAS_LIBRO, 1): w.writerow(['libro', p, t, n, s])

# ---------------- esquema SQL ----------------
SQLT = {'text':'text','integer':'integer','numeric':'numeric(6,2)','date':'date','boolean':'boolean'}
def cols_for(lst, tabla, extra_skip=()):
    seen, out = set(), []
    for r in lst:
        if r['tabla'] == tabla and r['columna'] not in seen and r['columna'] not in extra_skip and r['seccion'] != 'metadatos':
            seen.add(r['columna']); out.append(f"    {r['columna']} {SQLT[r['tipo_dato']]}")
    return out
vol_cols = []
for r in alta:
    if r['tabla'] != 'voluntario' or r['seccion'] == 'metadatos': continue
    if r['multi'] == 'TRUE':
        for v in LISTS[r['options']]:
            if v != 'ninguna': vol_cols.append(f"    salud_{v} boolean")
    else: vol_cols.append(f"    {r['columna']} {SQLT[r['tipo_dato']]}")
ddl = f"""-- Generado por tools/build_spec.py (no editar a mano: editar draft_formularios.xlsx y volver a generar).
-- PostgreSQL 16. Correr conectado a la base 'biblioteca'.
BEGIN;

CREATE TABLE IF NOT EXISTS opcion (
    list_id   text NOT NULL,
    value     text NOT NULL,
    label     text NOT NULL,
    orden     integer NOT NULL,
    exclusiva boolean NOT NULL DEFAULT FALSE,
    PRIMARY KEY (list_id, value)
);

CREATE TABLE IF NOT EXISTS voluntario (
    volunteer_id        integer GENERATED BY DEFAULT AS IDENTITY (START WITH 1001) PRIMARY KEY,
    pin_hash            text NOT NULL,
    rol                 text NOT NULL DEFAULT 'voluntario' CHECK (rol IN ('voluntario','coordinador')),
{(',' + chr(10)).join(vol_cols)},
    alta_estado         text NOT NULL DEFAULT 'otorgada' CHECK (alta_estado IN ('otorgada','denegada')),
    intentos_fallidos   integer NOT NULL DEFAULT 0,
    bloqueado_hasta     timestamptz,
    es_piloto           boolean NOT NULL DEFAULT FALSE,
    fecha_alta          timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS voluntario_mail_uq ON voluntario (lower(mail));

CREATE TABLE IF NOT EXISTS libro (
    book_id        integer GENERATED BY DEFAULT AS IDENTITY (START WITH 1) PRIMARY KEY,
    estado         text NOT NULL DEFAULT 'en_curso' CHECK (estado IN ('en_curso','relevado','descartado')),
    creado_por     integer NOT NULL REFERENCES voluntario(volunteer_id),
    creado         timestamptz NOT NULL DEFAULT now(),
{(',' + chr(10)).join(cols_for(libro, 'libro'))}
);

CREATE TABLE IF NOT EXISTS relevamiento (
    relevamiento_id  integer GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    book_id          integer NOT NULL REFERENCES libro(book_id),
    volunteer_id     integer NOT NULL REFERENCES voluntario(volunteer_id),
    date_eval_start  timestamptz NOT NULL DEFAULT now(),
    date_eval_end    timestamptz,
    estado           text NOT NULL DEFAULT 'borrador' CHECK (estado IN ('borrador','enviado')),
    ultima_pagina    integer NOT NULL DEFAULT 1,
    tipo_relevamiento text CHECK (tipo_relevamiento IN ('regular','ampliado','cuarentena')),
{(',' + chr(10)).join(cols_for(libro, 'relevamiento', ('tipo_relevamiento',)))},
    es_piloto        boolean NOT NULL DEFAULT FALSE
);
CREATE INDEX IF NOT EXISTS relevamiento_book_idx ON relevamiento(book_id);
CREATE INDEX IF NOT EXISTS relevamiento_vol_idx  ON relevamiento(volunteer_id);

CREATE TABLE IF NOT EXISTS relevamiento_regular (
    relevamiento_id integer PRIMARY KEY REFERENCES relevamiento(relevamiento_id) ON DELETE CASCADE,
{(',' + chr(10)).join(cols_for(libro, 'relevamiento_regular'))}
);

CREATE TABLE IF NOT EXISTS relevamiento_ampliado (
    relevamiento_id integer PRIMARY KEY REFERENCES relevamiento(relevamiento_id) ON DELETE CASCADE,
{(',' + chr(10)).join(cols_for(libro, 'relevamiento_ampliado'))}
);

-- Todas las respuestas de casillas múltiples (T1, T3, tapas, deterioros...) en formato largo
CREATE TABLE IF NOT EXISTS respuesta_multiple (
    relevamiento_id integer NOT NULL REFERENCES relevamiento(relevamiento_id) ON DELETE CASCADE,
    pregunta        text NOT NULL,
    valor           text NOT NULL,
    PRIMARY KEY (relevamiento_id, pregunta, valor)
);

CREATE TABLE IF NOT EXISTS foto_adicional (
    relevamiento_id integer NOT NULL REFERENCES relevamiento(relevamiento_id) ON DELETE CASCADE,
    orden           integer NOT NULL,
    archivo_path    text NOT NULL,
    PRIMARY KEY (relevamiento_id, orden)
);

COMMIT;
"""
open(ROOT/'sql/01_schema.sql', 'w', encoding='utf-8').write(ddl)
print('alta', len(alta), 'libro', len(libro), 'opciones', len(opc))
