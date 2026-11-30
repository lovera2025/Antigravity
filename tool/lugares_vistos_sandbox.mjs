// El SQL de `lugares_vistos` (v86, 30-nov-2026), probado contra el archivo de
// verdad en un Postgres de prueba en memoria (el mismo paquete que el link del
// delegado). No toca la nube ni la base.
//
//   cd tool/delegado_sandbox && npm install   (una vez)
//   node tool/lugares_vistos_sandbox.mjs
//
// Corre primero `supabase/lugares_cambios.sql` (el registro de cada cambio de
// mesas o sillas, que en la nube ya está), arma el caso del 30-nov (4 sillas al
// sorteo, 3 el 28-nov, 4 otra vez) y comprueba que la sección 3 carga lo que
// tuvo la familia, sin duplicar nada si se corre dos veces.
import { readFileSync } from 'node:fs';
import { PGlite } from './delegado_sandbox/node_modules/@electric-sql/pglite/dist/index.js';

const leer = (f) => readFileSync(new URL(f, import.meta.url), 'utf8');
const SQL_CAMBIOS = leer('../supabase/lugares_cambios.sql');
const SQL_VISTOS = leer(process.env.SQL_DE_VISTOS ?? '../supabase/migrations/20261130120000_lugares_vistos.sql');

const FIESTA = 'aaaaaaaa-0000-4000-8000-000000000001';
const TALA = 'a0000000-0000-4000-8000-000000000001';
const OTRA = 'a0000000-0000-4000-8000-000000000002';

const ENTORNO = `
  create schema auth;
  create function auth.jwt() returns jsonb language sql stable
    as $$ select nullif(current_setting('request.jwt.claims', true), '')::jsonb $$;
  create function auth.role() returns text language sql stable
    as $$ select coalesce(auth.jwt() ->> 'role', 'anon') $$;
  create function public.update_updated_at_column() returns trigger language plpgsql
    as $$ begin new.updated_at = now(); return new; end $$;
  create table public.contratos_alumnos (
    id                        uuid primary key,
    evento_id                 uuid not null,
    nombre_alumno             text not null,
    numero_mesa               text,
    mesa_extra_cantidad       integer,
    mesa_extra_precio         real,
    sillas_extra_cantidad     integer,
    sillas_extra_precio_total real,
    saldo_deudor              numeric,
    updated_at                timestamptz default now()
  );
`;

let bien = 0;
let mal = 0;
function ver(nombre, ok, detalle = '') {
  if (ok) bien++;
  else mal++;
  console.log(`${ok ? 'OK  ' : 'MAL '} ${nombre}${ok ? '' : `  ${detalle}`}`);
}

const db = new PGlite();
await db.exec(ENTORNO);
await db.exec(SQL_CAMBIOS);

// La familia del caso: 1 mesa adicional y 4 sillas; el 28-nov queda en 3; el
// 30-nov vuelve a 4. Otra familia sube de 0 a 2 sillas (no baja nada).
await db.exec(`
  insert into public.contratos_alumnos values
    ('${TALA}', '${FIESTA}', 'TALA, ROSA', '20, 59', 1, 70000, 4, 32000, 0, now()),
    ('${OTRA}',    '${FIESTA}', 'OTRA, FAMILIA',     '21',     0, 0,     0, 0,     0, now());
  update public.contratos_alumnos set sillas_extra_cantidad = 3, sillas_extra_precio_total = 24000 where id = '${TALA}';
  update public.contratos_alumnos set sillas_extra_cantidad = 4, sillas_extra_precio_total = 32000 where id = '${TALA}';
  update public.contratos_alumnos set sillas_extra_cantidad = 2, sillas_extra_precio_total = 16000 where id = '${OTRA}';
`);
const cambios = (await db.query('select count(*)::int as n from public.lugares_cambios')).rows[0].n;
ver('el registro de cambios anotó el alta y los tres cambios', cambios === 4, `cambios=${cambios}`);

const antes = (await db.query('select count(*)::int as n from public.contratos_alumnos')).rows[0].n;
await db.exec(SQL_VISTOS);
const despues = (await db.query('select count(*)::int as n from public.contratos_alumnos')).rows[0].n;
ver('no toca la ficha de nadie', antes === despues);

const filas = (await db.query(`select contrato_alumno_id as a, mesas, sillas from public.lugares_vistos order by visto_at, sillas`)).rows;
// Alta de TALA (solo "despues"), 4→3, 3→4 (antes y despues cada uno), y OTRA 0→2.
ver('una fila por "antes" y por "despues" de cada cambio (el alta, sin "antes")', filas.length === 7, `filas=${filas.length}`);
const deSanchez = filas.filter((f) => f.a === TALA);
const minSillas = Math.min(...deSanchez.map((f) => f.sillas));
const minMesas = Math.min(...deSanchez.map((f) => f.mesas));
ver('de la familia del caso sale lo más bajo: 2 mesas y 3 sillas', minMesas === 2 && minSillas === 3, `mesas=${minMesas} sillas=${minSillas}`);
const deOtra = filas.filter((f) => f.a === OTRA);
ver('a quien no bajó nada no le sale nada por debajo de lo de hoy', Math.min(...deOtra.map((f) => f.sillas)) === 0 && Math.max(...deOtra.map((f) => f.sillas)) === 2);

// Las sillas sin precio no cuentan (como en la app).
await db.exec(`update public.contratos_alumnos set sillas_extra_precio_total = 0 where id = '${OTRA}';`);
await db.exec(SQL_VISTOS);
const sinPrecio = (await db.query(`select min(sillas)::int as s from public.lugares_vistos where contrato_alumno_id = '${OTRA}'`)).rows[0].s;
ver('una silla sin precio no cuenta', sinPrecio === 0);

// Correrlo dos veces no duplica.
const n1 = (await db.query('select count(*)::int as n from public.lugares_vistos')).rows[0].n;
await db.exec(SQL_VISTOS);
const n2 = (await db.query('select count(*)::int as n from public.lugares_vistos')).rows[0].n;
ver('correrlo otra vez no duplica nada', n1 === n2, `${n1} y ${n2}`);

// RLS prendida, con su policy y sus dos disparadores.
const rls = (await db.query(`select relrowsecurity as r from pg_class where relname = 'lugares_vistos'`)).rows[0].r;
ver('RLS prendida', rls === true);
const trg = (await db.query(`select count(*)::int as n from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relname = 'lugares_vistos' and tgname like 'set_updated_at_%'`)).rows[0].n;
ver('los dos disparadores de updated_at', trg === 2, `trg=${trg}`);
const pol = (await db.query(`select count(*)::int as n from pg_policies where tablename = 'lugares_vistos'`)).rows[0].n;
ver('su policy', pol === 1, `pol=${pol}`);

console.log(`\n${bien} bien, ${mal} mal`);
process.exit(mal === 0 ? 0 : 1);
