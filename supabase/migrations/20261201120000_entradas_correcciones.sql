-- 2026-12-01 — Una tabla nueva: las correcciones de los números de una venta de
-- entradas (`entradas_correcciones`). Va con la v87 de la base local.
--
-- El caso (1-dic-2026): una venta a una familia sin descuento quedó anotada con
-- el número propuesto de las anticipadas y el papel había salido del talonario de
-- bonificados; al otro día ese número no se podía vender a nadie. Desde esta
-- versión un número repetido avisa y no frena, y **el jefe corrige** en VENTAS →
-- REVISAR Y CORREGIR: dice qué números tiene de verdad la venta y de qué talonario
-- salió el papel.
--
-- Cómo funciona: **la venta no se toca** (`entradas_ventas` nunca se edita). Cada
-- corrección es una fila acá, con un renglón por cada renglón de la venta
-- (`renglones`, JSON en texto: talonario y números). Vale la última de cada venta;
-- una fila sin renglones vuelve a lo que se anotó al vender. **Solo se agregan
-- filas.** No toca la plata ni la caja.
--
-- **No toca ninguna tabla existente.** `create table if not exists`, sus índices,
-- su RLS y sus disparadores de `updated_at`. Una versión anterior no la conoce:
-- sigue leyendo los números que se anotaron al vender. **Tiene que estar corrido
-- antes de instalar la versión con la v87**: si no, lo que se corrija queda
-- trabado en la cola y la bajada de esta tabla falla en los equipos nuevos.
--
-- **Sin CHECK, sin clave foránea y sin índice único, a propósito** (el motor de
-- sync toma cualquier "violates" como un padre que falta). **No va en Realtime.**
--
-- Cómo correrlo (SQL Editor o el conector, con el OK del usuario en el momento):
--   1. Correr la consulta "ANTES" de la sección 3 y anotar los números.
--   2. Correr las secciones 1 y 2.
--   3. Correr las consultas de la sección 3 y comparar.

-- ── 1. entradas_correcciones ────────────────────────────────────────────────
--
-- ROLLBACK: drop table if exists public.entradas_correcciones;

create table if not exists public.entradas_correcciones (
  id uuid primary key,
  venta_id uuid not null,
  evento_id uuid not null,
  -- JSON en texto, como `entradas_ventas.renglones`: por cada renglón de la venta
  -- y en su orden, {"talonario": "anticipadas" | "bonificada", "numeros": "114-122"}.
  -- Vacío ("[]"): vuelve a lo que se anotó al vender.
  renglones text not null,
  motivo text not null,
  hecho_por text,
  device_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_entradas_correcciones_evento
  on public.entradas_correcciones(evento_id);

create index if not exists idx_entradas_correcciones_venta
  on public.entradas_correcciones(venta_id);

create index if not exists idx_entradas_correcciones_updated
  on public.entradas_correcciones(updated_at desc);

-- ── 2. RLS y disparadores ───────────────────────────────────────────────────
--
-- RLS: igual que las demás de la venta de entradas, cualquier usuario logueado.
-- Disparadores: los de `20260908120000_updated_at_trigger.sql`; sin ellos una
-- fila no cruza nunca al otro equipo.
--
-- ROLLBACK (lo borra solo el `drop table` de arriba). Si se deshace solo esta
-- sección y la tabla queda:
--   drop policy if exists "entradas_correcciones_all_authenticated" on public.entradas_correcciones;
--   drop trigger if exists set_updated_at_ins_entradas_correcciones on public.entradas_correcciones;
--   drop trigger if exists set_updated_at_upd_entradas_correcciones on public.entradas_correcciones;
--   alter table public.entradas_correcciones disable row level security;

do $$
declare
  t text;
begin
  foreach t in array array['entradas_correcciones']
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
--     (select count(*) from public.entradas_ventas)       as ventas,
--     (select count(*) from public.entradas_anulaciones)  as anulaciones,
--     (select count(*) from public.entradas_cajas)        as cajas,
--     (select count(*) from public.contratos_alumnos)     as contratos,
--     (select count(*) from public.pagos_contrato_alumno) as pagos;
--
-- DESPUÉS: la tabla con RLS prendida y un disparador de insert y uno de update
-- (una fila, rls = true, trg_insert = 1, trg_update = 1), y vacía:
--
--   select c.relrowsecurity as rls,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_ins_%') as trg_insert,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_upd_%') as trg_update
--   from pg_class c where c.relname = 'entradas_correcciones';
--
--   select count(*) from public.entradas_correcciones;
