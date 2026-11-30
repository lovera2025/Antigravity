-- 2026-11-30 — Una tabla nueva: lo que cada familia tuvo cargado cuando se le
-- bajó una mesa adicional o una silla extra (`lugares_vistos`). Va con la v86 de
-- la base local.
--
-- La regla (el usuario, 30-nov-2026): lo que una familia tenía al sorteo tiene
-- el descuento de las entradas **mientras no se lo saquen**. Si después del
-- sorteo se le saca una silla (o una mesa adicional) y después se le vuelve a
-- poner, la que se vuelve a poner es nueva y va **sin descuento**. Caso: una
-- familia tenía 4 sillas al sorteo (12-nov), el 28-nov
-- quedó en 3 y el 30-nov se le volvió a poner la cuarta: el programa le daba el
-- descuento porque solo comparaba con lo anotado al sorteo.
--
-- Cómo funciona: la app anota una fila cada vez que, al guardar la ficha de un
-- alumno, le baja una mesa adicional o una silla extra (`guardarEdicionDeAlumno`,
-- con las cuentas de la app). La cuenta del descuento (`LugaresAlSorteo.vigente`)
-- toma lo más bajo que tuvo la familia desde el sorteo.
--
-- **No toca ninguna tabla existente.** `create table if not exists`, su índice, su
-- RLS, sus disparadores de `updated_at` y, en la sección 3, filas nuevas en esta
-- misma tabla. Una versión anterior no la conoce. **Tiene que estar corrido antes
-- de instalar la versión con la v86**: si no, lo que se anote queda trabado en la
-- cola y la bajada de esta tabla falla en las PCs nuevas (y con eso no corre la
-- revisión de la mora al arrancar).
--
-- **Sin CHECK, sin clave foránea y sin índice único, a propósito** (el motor de
-- sync toma cualquier "violates" como un padre que falta). **No va en Realtime.**
--
-- Cómo correrlo (SQL Editor o el conector, con el OK del usuario en el momento):
--   1. Correr la consulta "ANTES" de la sección 4 y anotar los números.
--   2. Correr las secciones 1 y 2.
--   3. Correr la consulta "QUÉ VA A CARGAR" de la sección 4 y mirarla con el usuario.
--   4. Con su OK, correr la sección 3.
--   5. Correr las consultas de la sección 4 y comparar.
-- **Cuando todas las PCs tengan la versión, volver a correr la sección 3** (con el
-- paso 3 antes): toma lo que hayan bajado mientras tanto las PCs con la versión
-- anterior. Correrla dos veces no duplica nada (ids fijos).

-- ── 1. lugares_vistos ───────────────────────────────────────────────────────
--
-- ROLLBACK: drop table if exists public.lugares_vistos;

create table if not exists public.lugares_vistos (
  id uuid primary key,
  evento_id uuid not null,
  contrato_alumno_id uuid not null,
  -- Las mesas con la del contrato (1 = solo la del contrato) y las sillas
  -- extra que cuentan, como las cuenta la app (`LugaresCargados`).
  mesas integer not null,
  sillas integer not null,
  -- Cuándo la familia quedó con esto.
  visto_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_lugares_vistos_evento
  on public.lugares_vistos(evento_id);

create index if not exists idx_lugares_vistos_updated
  on public.lugares_vistos(updated_at desc);

-- ── 2. RLS y disparadores ───────────────────────────────────────────────────
--
-- RLS: igual que `como_lo_nombran`, cualquier usuario logueado. Disparadores: los
-- de `20260908120000_updated_at_trigger.sql`; sin ellos una fila no cruza nunca a
-- la otra PC.
--
-- ROLLBACK (lo borra solo el `drop table` de arriba). Si se deshace solo esta
-- sección y la tabla queda:
--   drop policy if exists "lugares_vistos_all_authenticated" on public.lugares_vistos;
--   drop trigger if exists set_updated_at_ins_lugares_vistos on public.lugares_vistos;
--   drop trigger if exists set_updated_at_upd_lugares_vistos on public.lugares_vistos;
--   alter table public.lugares_vistos disable row level security;

do $$
declare
  t text;
begin
  foreach t in array array['lugares_vistos']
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

-- ── 3. Lo que ya quedó registrado (con el OK del usuario) ───────────────────
--
-- De `lugares_cambios` (el registro de cada cambio de mesas o sillas, desde el
-- 29-nov-2026): por cada cambio, cómo estaba la familia antes y cómo quedó, con
-- la hora del cambio. Lo de "antes" es lo que tenía hasta ese momento: así sale
-- que la familia del caso tuvo 3 sillas (el cambio del 30-nov fue de 3 a 4). La
-- app solo usa lo que quede **por debajo** de lo anotado al sorteo y **después**
-- del sorteo: el resto no cambia nada.
--
-- Las cuentas son las de la app con lo que guarda `lugares_cambios`: una silla
-- cuenta con precio (`SalonMesas.sillasExtra`) y las mesas son 1 más las
-- adicionales si tienen precio. **La app también mira la lista de mesas
-- adicionales de la ficha**, que `lugares_cambios` no guarda: por eso, antes de
-- correr esto se mira "QUÉ VA A CARGAR" (sección 4) con el usuario.
--
-- Ids fijos (de la fila de `lugares_cambios` y de "antes" / "despues"): correrlo
-- otra vez no duplica nada.
--
-- ROLLBACK de esta sección:
--   delete from public.lugares_vistos
--   where id in (select md5('lugares_cambios|' || c.id || '|' || p)::uuid
--                from public.lugares_cambios c, unnest(array['antes','despues']) p);

insert into public.lugares_vistos (id, evento_id, contrato_alumno_id, mesas, sillas, visto_at)
select md5('lugares_cambios|' || c.id || '|' || v.cual)::uuid,
       c.evento_id,
       c.contrato_alumno_id,
       v.mesas,
       v.sillas,
       c.cambiado_at
from public.lugares_cambios c
cross join lateral (
  values
    ('antes',
     case when coalesce(c.mesa_extra_precio_antes, 0) > 0.01
          then 1 + greatest(coalesce(c.mesa_extra_cantidad_antes, 0), 1) else 1 end,
     case when coalesce(c.sillas_extra_precio_total_antes, 0) > 0.01
          then greatest(coalesce(c.sillas_extra_cantidad_antes, 0), 0) else 0 end),
    ('despues',
     case when coalesce(c.mesa_extra_precio_despues, 0) > 0.01
          then 1 + greatest(coalesce(c.mesa_extra_cantidad_despues, 0), 1) else 1 end,
     case when coalesce(c.sillas_extra_precio_total_despues, 0) > 0.01
          then greatest(coalesce(c.sillas_extra_cantidad_despues, 0), 0) else 0 end)
) as v(cual, mesas, sillas)
where c.evento_id is not null
  -- Un alumno que se cargó de cero no tiene "antes".
  and not (c.operacion = 'insert' and v.cual = 'antes')
on conflict (id) do nothing;

-- ── 4. Verificación ─────────────────────────────────────────────────────────
--
-- ANTES y DESPUÉS de correr el archivo: estos conteos tienen que dar igual.
--
--   select
--     (select count(*) from public.contratos_alumnos)     as contratos,
--     (select count(*) from public.pagos_contrato_alumno) as pagos,
--     (select count(*) from public.sorteos_mesas)         as sorteos,
--     (select count(*) from public.lugares_cambios)       as lugares_cambios;
--
-- QUÉ VA A CARGAR (antes de la sección 3; también sirve después): las familias
-- a las que lo de `lugares_cambios` les baja lo anotado al sorteo (el último
-- renglón con lugares de su fiesta). Es lo que pasa a ir sin descuento.
--
--   with s as (
--     select evento_id, created_at, resultado::jsonb -> '_lugares' as lug,
--            row_number() over (partition by evento_id order by created_at desc) as rn
--     from public.sorteos_mesas where resultado::jsonb ? '_lugares'
--   ), a as (
--     select s.evento_id, s.created_at as sorteo, l.key::uuid as alumno,
--            split_part(l.value #>> '{}', ',', 1)::int as mesas_al_sorteo,
--            split_part(l.value #>> '{}', ',', 2)::int as sillas_al_sorteo
--     from s cross join lateral jsonb_each(s.lug) l where s.rn = 1
--   ), c as (
--     select c.contrato_alumno_id, c.cambiado_at, x.mesas, x.sillas
--     from public.lugares_cambios c
--     cross join lateral (values
--       ('antes',
--        case when coalesce(c.mesa_extra_precio_antes,0) > 0.01 then 1 + greatest(coalesce(c.mesa_extra_cantidad_antes,0),1) else 1 end,
--        case when coalesce(c.sillas_extra_precio_total_antes,0) > 0.01 then greatest(coalesce(c.sillas_extra_cantidad_antes,0),0) else 0 end),
--       ('despues',
--        case when coalesce(c.mesa_extra_precio_despues,0) > 0.01 then 1 + greatest(coalesce(c.mesa_extra_cantidad_despues,0),1) else 1 end,
--        case when coalesce(c.sillas_extra_precio_total_despues,0) > 0.01 then greatest(coalesce(c.sillas_extra_cantidad_despues,0),0) else 0 end)
--     ) x(cual, mesas, sillas)
--     where not (c.operacion = 'insert' and x.cual = 'antes')
--   )

--   select k.nombre_alumno, a.mesas_al_sorteo, a.sillas_al_sorteo,
--          min(c.mesas) as mesas_mas_bajo, min(c.sillas) as sillas_mas_bajo,
--          k.mesa_extra_cantidad, k.sillas_extra_cantidad
--   from a join c on c.contrato_alumno_id = a.alumno and c.cambiado_at > a.sorteo
--   join public.contratos_alumnos k on k.id = a.alumno
--   group by k.nombre_alumno, a.mesas_al_sorteo, a.sillas_al_sorteo,
--            k.mesa_extra_cantidad, k.sillas_extra_cantidad
--   having min(c.mesas) < a.mesas_al_sorteo or min(c.sillas) < a.sillas_al_sorteo;
--
-- DESPUÉS: la tabla con RLS prendida y un disparador de insert y uno de update
-- (una fila, rls = true, trg_insert = 1, trg_update = 1):
--
--   select c.relrowsecurity as rls,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_ins_%') as trg_insert,
--     (select count(*) from pg_trigger where tgrelid = c.oid and tgname like 'set_updated_at_upd_%') as trg_update
--   from pg_class c where c.relname = 'lugares_vistos';
--
-- Y lo cargado: una fila por "antes" y por "despues" de cada cambio.
--
--   select count(*) from public.lugares_vistos;
