-- 2026-12-02 — Una tabla nueva: la entrega por excepción, con el PIN del jefe
-- (`entregas_por_excepcion`). Va con la v88 de la base local.
--
-- El pedido (2-dic-2026): hoy VENDER no le entrega lo sin cargo (las pulseras VIP
-- y las generales) a una familia que debe algo de su contrato. Desde esta versión,
-- con el PIN del jefe se le entrega igual, y queda anotado quién autorizó, cuándo,
-- cuánto debía y una observación. La familia queda marcada (ámbar) en VENDER y en
-- la grilla del evento, y la marca pasa sola a verde cuando termina de pagar.
--
-- Cómo funciona: **la entrega en sí no cambia**: es un renglón de
-- `entradas_entregas` como cualquier otro. Esta tabla dice que ese renglón fue por
-- excepción (`entrega_id`), y cuando la familia termina de pagar se agrega otra fila
-- ("saldada") con quién cobró. **Solo se agregan filas.** No toca la plata, la caja
-- ni el contrato.
--
-- **No toca ninguna tabla existente.** `create table if not exists`, sus índices,
-- su RLS y sus disparadores de `updated_at`. Una versión anterior no la conoce: ve
-- la entrega como una más, sin la marca. **Tiene que estar corrido antes de
-- instalar la versión con la v88**: si no, lo que se anote queda trabado en la cola
-- y la bajada de esta tabla falla en los equipos nuevos.
--
-- **Sin CHECK, sin clave foránea y sin índice único, a propósito** (el motor de
-- sync toma cualquier "violates" como un padre que falta). **No va en Realtime.**
--
-- Cómo correrlo (SQL Editor o el conector, con el OK del usuario en el momento):
--   1. Correr la consulta "ANTES" de la sección 3 y anotar los números.
--   2. Correr las secciones 1 y 2.
--   3. Correr las consultas de la sección 3 y comparar.

-- ── 1. entregas_por_excepcion ───────────────────────────────────────────────
--
-- ROLLBACK: drop table if exists public.entregas_por_excepcion;

create table if not exists public.entregas_por_excepcion (
  id uuid primary key,
  contrato_alumno_id uuid not null,
  evento_id uuid,
  -- "autorizada" (se entregó una parte debiendo) o "saldada" (terminó de pagar).
  accion text not null,
  -- El renglón de `entradas_entregas` que se entregó por excepción. En "saldada",
  -- vacío.
  entrega_id uuid,
  -- "pulseras" o "generales". En "saldada", vacío.
  parte text,
  -- Lo que debía de su contrato al entregar, en centavos enteros.
  deuda_centavos bigint not null default 0,
  -- "PIN del jefe" o "Modo jefe". En "saldada", vacío.
  autorizo text,
  observacion text,
  hecho_por text,
  device_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_entregas_por_excepcion_contrato
  on public.entregas_por_excepcion(contrato_alumno_id);

create index if not exists idx_entregas_por_excepcion_evento
  on public.entregas_por_excepcion(evento_id);

create index if not exists idx_entregas_por_excepcion_updated
  on public.entregas_por_excepcion(updated_at desc);

-- ── 2. RLS y disparadores ───────────────────────────────────────────────────
--
-- RLS: igual que las demás de la entrega, cualquier usuario logueado.
-- Disparadores: los de `20260908120000_updated_at_trigger.sql`; sin ellos una
-- fila no cruza nunca al otro equipo.
--
-- ROLLBACK (lo borra solo el `drop table` de arriba). Si se deshace solo esta
-- sección y la tabla queda:
--   drop policy if exists "entregas_por_excepcion_all_authenticated" on public.entregas_por_excepcion;
--   drop trigger if exists set_updated_at_ins_entregas_por_excepcion on public.entregas_por_excepcion;
--   drop trigger if exists set_updated_at_upd_entregas_por_excepcion on public.entregas_por_excepcion;
--   alter table public.entregas_por_excepcion disable row level security;

do $$
declare
  t text;
begin
  foreach t in array array['entregas_por_excepcion']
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
--     (select count(*) from public.entradas_entregas)     as entregas,
--     (select count(*) from public.entradas_retiro)       as retiros,
--     (select count(*) from public.contratos_alumnos)     as contratos,
--     (select count(*) from public.pagos_contrato_alumno) as pagos;
--
-- DESPUÉS: la tabla con RLS prendida y un disparador de insert y uno de update
-- (una fila, rls = true, trg_insert = 1, trg_update = 1), y vacía:
--
--   select c.relrowsecurity as rls,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_ins_%') as trg_insert,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_upd_%') as trg_update
--   from pg_class c where c.relname = 'entregas_por_excepcion';
--
--   select count(*) from public.entregas_por_excepcion;
