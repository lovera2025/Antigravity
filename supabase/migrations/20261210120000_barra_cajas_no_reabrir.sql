-- 2026-12-10 — Una caja de la barra cerrada en la nube no se vuelve a abrir.
--
-- Lo que pasó en Güemes (7→8-dic): una tablet tenía en su cola la caja **abierta** (la
-- había cerrado otro, o la cerró ella después sin que la cola se enterara) y, al
-- encontrar internet el 10-dic, la subió entera encima de la cerrada. La subida es un
-- `upsert` de la fila entera y la nube no impedía pasar de cerrada a abierta.
--
-- La app nueva (6.9.21) ya no lo hace (la tablet se queda con la cerrada que le manda la
-- central). Esto **protege también a los equipos con una versión anterior**: si a una caja
-- cerrada le llega una versión abierta, la nube se queda con la fila como estaba (el
-- cierre, el arqueo y todo lo demás). **Nada en la app vuelve a abrir una caja**: no se
-- pierde ningún camino de verdad.
--
-- Lo que sigue andando igual:
-- - abrir una caja, venderle, ponerle el cambio, cerrarla;
-- - cambiar algo de una caja ya cerrada que sigue cerrada (la nota del cierre, el jefe
--   que corrige el cambio): pasa tal cual.
--
-- **No toca ninguna fila existente ni otra tabla.** Solo una función y un disparador
-- `before update` en `barra_cajas` (el `upsert` que choca pasa por ahí). Correrlo dos veces
-- es inocuo: `create or replace` y `drop trigger if exists`.
--
-- Cómo correrlo (SQL Editor, con el OK del usuario en el momento):
--   1. Correr la prueba de la sección 3 (se deshace sola) y mirar que diga "bien".
--   2. Correr las secciones 1 y 2.
--   3. Correr las consultas de la sección 4.

-- ── 1. La función ───────────────────────────────────────────────────────────
--
-- ROLLBACK:
--   drop trigger if exists barra_cajas_no_reabrir on public.barra_cajas;
--   drop function if exists public.barra_cajas_no_reabrir();

create or replace function public.barra_cajas_no_reabrir()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Cerrada en la nube y llega abierta: es una versión vieja. Queda la de la nube.
  if old.cerrada_at is not null and new.cerrada_at is null then
    return old;
  end if;
  return new;
end
$$;

-- ── 2. El disparador ────────────────────────────────────────────────────────

drop trigger if exists barra_cajas_no_reabrir on public.barra_cajas;
create trigger barra_cajas_no_reabrir
  before update on public.barra_cajas
  for each row execute function public.barra_cajas_no_reabrir();

-- ── 3. La prueba, antes de correrlo (se deshace sola) ───────────────────────
--
-- Arma la función y el disparador dentro del bloque, escribe una caja de prueba, la
-- cierra, intenta reabrirla con un upsert (como la app) y termina con `raise exception`:
-- Postgres deshace todo y no queda ni una fila ni el disparador. El mensaje dice "bien" o
-- lo que salió mal.
--
--   do $prueba$
--   declare
--     v_id uuid := 'c0000000-0000-4000-8000-0000000000aa';
--     v_ev uuid := 'e0000000-0000-4000-8000-0000000000aa';
--     r record;
--     v_mal text := '';
--   begin
--     execute $f$
--       create or replace function public.barra_cajas_no_reabrir() returns trigger
--       language plpgsql set search_path = '' as $b$
--       begin
--         if old.cerrada_at is not null and new.cerrada_at is null then return old; end if;
--         return new;
--       end $b$ $f$;
--     drop trigger if exists barra_cajas_no_reabrir on public.barra_cajas;
--     create trigger barra_cajas_no_reabrir before update on public.barra_cajas
--       for each row execute function public.barra_cajas_no_reabrir();
--
--     insert into public.barra_cajas (id, evento_id, numero_caja, cambio_inicial, abierta_at, created_at, updated_at)
--     values (v_id, v_ev, 1, 0, now(), now(), now());
--     -- Se cierra con arqueo: pasa.
--     update public.barra_cajas set cerrada_at = now(), efectivo_contado = 21000, diferencia = 0, nota_cierre = 'ok'
--      where id = v_id;
--     -- Una tablet vieja la sube abierta (upsert de la fila entera): no la reabre.
--     insert into public.barra_cajas (id, evento_id, numero_caja, cambio_inicial, abierta_at, created_at, updated_at)
--     values (v_id, v_ev, 1, 5000, now(), now(), now())
--     on conflict (id) do update set cerrada_at = excluded.cerrada_at, efectivo_contado = excluded.efectivo_contado,
--       diferencia = excluded.diferencia, nota_cierre = excluded.nota_cierre, cambio_inicial = excluded.cambio_inicial;
--     select * into r from public.barra_cajas where id = v_id;
--     if r.cerrada_at is null then v_mal := v_mal || ' se reabrió;'; end if;
--     if r.efectivo_contado is distinct from 21000 then v_mal := v_mal || ' perdió el contado;'; end if;
--     if r.cambio_inicial is distinct from 0 then v_mal := v_mal || ' le pisaron el cambio;'; end if;
--     -- Cerrada sobre cerrada, con otra nota: pasa.
--     update public.barra_cajas set nota_cierre = 'nota nueva' where id = v_id;
--     select * into r from public.barra_cajas where id = v_id;
--     if r.nota_cierre is distinct from 'nota nueva' then v_mal := v_mal || ' no dejó cambiar la nota;'; end if;
--     raise exception 'PRUEBA: %', case when v_mal = '' then 'bien' else v_mal end;
--   end
--   $prueba$;

-- ── 4. Después de correrlo ──────────────────────────────────────────────────
--
-- Los disparadores de `barra_cajas` (tienen que ser tres: los dos de `updated_at` y este):
--
--   select t.tgname from pg_trigger t join pg_class c on c.oid = t.tgrelid
--   where c.relname = 'barra_cajas' and not t.tgisinternal order by 1;
--
-- Ninguna caja cambió (el número de cajas y de cerradas, igual que antes de correrlo):
--
--   select count(*) as cajas, count(cerrada_at) as cerradas from public.barra_cajas;
