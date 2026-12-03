-- 2026-12-03 — Una tabla nueva: las devoluciones (`devoluciones`). Va con la v89
-- de la base local (6.9.13).
--
-- El pedido (3-dic-2026): lo que más le preguntan las familias es sacar una mesa
-- adicional o sillas extra que ya pagaron. Desde esta versión, en Editar alumno →
-- "Mesas y sillas del contrato" (solo en modo jefe), SACAR Y DEVOLVER saca lo
-- pedido del contrato y **devuelve lo pagado de más, desde la caja donde entró,
-- cada caja lo suyo**. Una caja ya cerrada queda como cerró, con una línea más:
-- "Devuelto el dd/mm: $X".
--
-- Cómo funciona: la plata es un renglón en negativo de `pagos_contrato_alumno`
-- por cada cobro que se devuelve, con la caja (`sesion_caja_id`) y la fecha
-- (`fecha_pago`) de ese cobro. **Ese renglón es una fila nueva como cualquier
-- pago: no hace falta tocar la tabla de los pagos** (no tiene CHECK que frene un
-- monto negativo: mirado el 3-dic-2026). Esta tabla guarda lo que el renglón no
-- puede decir: el motivo, quién, cómo se devolvió y de qué cobro salió. **Solo se
-- agregan filas.**
--
-- **No toca ninguna tabla existente.** `create table if not exists`, sus índices,
-- su RLS y sus disparadores de `updated_at`. Una versión anterior no la conoce, y
-- ve el renglón en negativo como un cobro raro: **no usar SACAR ni devolver hasta
-- que todas las PCs tengan la 6.9.13. Tiene que estar corrido antes de instalar
-- la versión con la v89**: si no, lo que se anote queda trabado en la cola y la
-- bajada de esta tabla falla en los equipos nuevos.
--
-- **Sin CHECK, sin clave foránea y sin índice único, a propósito** (el motor de
-- sync toma cualquier "violates" como un padre que falta). **No va en Realtime.**
--
-- Cómo correrlo (SQL Editor o el conector, con el OK del usuario en el momento):
--   1. Correr la consulta "ANTES" de la sección 3 y anotar los números.
--   2. Correr las secciones 1 y 2.
--   3. Correr las consultas de la sección 3 y comparar.

-- ── 1. devoluciones ─────────────────────────────────────────────────────────
--
-- ROLLBACK: drop table if exists public.devoluciones;

create table if not exists public.devoluciones (
  id uuid primary key,
  -- El SACAR Y DEVOLVER del que es parte: todas sus filas lo comparten.
  acto uuid not null,
  evento_id uuid,
  contrato_alumno_id uuid not null,
  -- "mesa" o "sillas".
  que text not null,
  -- El número de mesa que salió con ella, si tenía.
  mesa integer,
  -- 1 mesa, o cuántas sillas.
  cantidad integer not null default 1,
  -- La plata que se devolvió de este cobro (lo que había entrado a la caja).
  monto numeric not null,
  -- Lo que bajó de lo pagado (como monto_gross del cobro).
  monto_gross numeric not null,
  -- "Efectivo" o "Transferencia".
  medio_pago text,
  -- La caja del cobro: de ahí sale la plata. Vacío: un cobro viejo, sin caja.
  -- Texto, como sesiones_caja.id y pagos_contrato_alumno.sesion_caja_id.
  sesion_caja_id text,
  -- El cobro que se devuelve.
  pago_id uuid,
  -- El renglón en negativo de pagos_contrato_alumno.
  renglon_id uuid,
  -- La fecha del cobro que se devuelve.
  fecha_cobro timestamptz,
  motivo text,
  hecho_por text,
  device_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_devoluciones_contrato
  on public.devoluciones(contrato_alumno_id);

create index if not exists idx_devoluciones_sesion
  on public.devoluciones(sesion_caja_id);

create index if not exists idx_devoluciones_acto
  on public.devoluciones(acto);

create index if not exists idx_devoluciones_updated
  on public.devoluciones(updated_at desc);

-- ── 2. RLS y disparadores ───────────────────────────────────────────────────
--
-- RLS: igual que los pagos, cualquier usuario logueado.
-- Disparadores: los de `20260908120000_updated_at_trigger.sql`; sin ellos una
-- fila no cruza nunca a la otra PC.
--
-- ROLLBACK (lo borra solo el `drop table` de arriba). Si se deshace solo esta
-- sección y la tabla queda:
--   drop policy if exists "devoluciones_all_authenticated" on public.devoluciones;
--   drop trigger if exists set_updated_at_ins_devoluciones on public.devoluciones;
--   drop trigger if exists set_updated_at_upd_devoluciones on public.devoluciones;
--   alter table public.devoluciones disable row level security;

do $$
declare
  t text;
begin
  foreach t in array array['devoluciones']
  loop
    execute format('alter table public.%I enable row level security', t);

    if not exists (
      select 1 from pg_policies
      where schemaname = 'public'
        and tablename = t
        and policyname = t || '_all_authenticated'
    ) then
      execute format(
        'create policy %I on public.%I for all '
        'using (auth.role() = ''authenticated'') '
        'with check (auth.role() = ''authenticated'')',
        t || '_all_authenticated', t);
    end if;

    execute format(
      'drop trigger if exists set_updated_at_ins_%1$I on public.%1$I', t);
    execute format(
      'create trigger set_updated_at_ins_%1$I before insert on public.%1$I '
      'for each row execute function public.update_updated_at_column()', t);

    execute format(
      'drop trigger if exists set_updated_at_upd_%1$I on public.%1$I', t);
    execute format(
      'create trigger set_updated_at_upd_%1$I before update on public.%1$I '
      'for each row execute function public.update_updated_at_column()', t);
  end loop;
end $$;

-- ── 3. Verificación ─────────────────────────────────────────────────────────
--
-- ANTES y DESPUÉS de correr el archivo: estos conteos tienen que dar igual.
--
--   select
--     (select count(*) from public.pagos_contrato_alumno) as pagos,
--     (select count(*) from public.contratos_alumnos)     as contratos,
--     (select count(*) from public.sesiones_caja)         as cajas,
--     (select count(*) from public.mesas_movimientos)     as movimientos;
--
-- DESPUÉS: la tabla con RLS prendida y un disparador de insert y uno de update
-- (una fila, rls = true, trg_insert = 1, trg_update = 1), y vacía:
--
--   select c.relrowsecurity as rls,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_ins_%') as trg_insert,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_upd_%') as trg_update
--   from pg_class c where c.relname = 'devoluciones';
--
--   select count(*) from public.devoluciones;
