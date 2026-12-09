-- 2026-12-09 — Cuatro tablas nuevas de la barra: el stock dividido entre las fiestas de un
-- mismo día, los proveedores, el proveedor de cada producto y lo que se les pagó. Van con
-- la v90 de la base local (6.9.18; plan del 9-dic, pedido del usuario el 8-dic).
--
-- - `barra_stock_del_dia`: las fiestas del mismo día **comparten el stock mientras el jefe
--   no lo divida**. Una fila por día y producto, con id fijo, dice si se dividió
--   (`dividido`) y cuánto había para repartir (`total`). Sin fila, compartido. No se borra.
-- - `barra_proveedores`: cada proveedor con **sus marcas** (palabras con que un producto se
--   reconoce como suyo). Se da de baja con `activo` en false: no se borra.
-- - `barra_proveedor_de_producto`: el proveedor que el jefe le eligió a mano a un producto.
--   Una fila por producto, con id fijo. No se borra.
-- - `barra_pagos_proveedor`: lo que se le pagó a un proveedor, con sus renglones (en JSON)
--   y el egreso de Finanzas que se guardó con el pago. **Solo se agregan filas**: anular es
--   otra fila (`tipo` = 'anulacion', `anula_a`).
--
-- Las tres de los proveedores son **solo del jefe**, como `barra_costos`: la tablet no las
-- baja, no viajan por la red del salón y ningún vale ni papel de la cajera las nombra.
--
-- **No toca ninguna tabla existente.** Solo `create table if not exists`, sus índices, su
-- RLS y sus disparadores de `updated_at`. Las versiones anteriores no conocen estas
-- tablas, así que se puede correr a cualquier hora antes de instalar. **Tiene que estar
-- corrido antes de instalar la versión que lo usa**: si no, lo que se guarde queda trabado
-- en la cola de subida.
--
-- Correrlo dos veces es inocuo: todo es `if not exists` / `drop ... if exists`.
-- **No se agrega nada a la publicación de Realtime.**
--
-- **Sin CHECK, sin clave foránea y sin índice único, a propósito**: el motor de sync toma
-- cualquier "violates" como un padre que falta y la fila queda trabada para siempre. Lo
-- que vale lo controla la app.
--
-- Cómo correrlo (SQL Editor, con el OK del usuario en el momento):
--   1. Correr la consulta "ANTES" de la sección 3 y anotar los números.
--   2. Correr este archivo entero.
--   3. Correr las consultas de la sección 3 y comparar.

-- ── 1. Las tablas ───────────────────────────────────────────────────────────
--
-- ROLLBACK:
--   drop table if exists public.barra_stock_del_dia;
--   drop table if exists public.barra_proveedores;
--   drop table if exists public.barra_proveedor_de_producto;
--   drop table if exists public.barra_pagos_proveedor;

create table if not exists public.barra_stock_del_dia (
  id uuid primary key,
  dia text not null,
  producto_id uuid not null,
  dividido boolean not null default false,
  total integer,
  hecho_por text,
  device_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_barra_stock_del_dia_dia
  on public.barra_stock_del_dia(dia);

create index if not exists idx_barra_stock_del_dia_updated
  on public.barra_stock_del_dia(updated_at desc);

create table if not exists public.barra_proveedores (
  id uuid primary key,
  nombre text not null,
  marcas text,
  notas text,
  activo boolean not null default true,
  hecho_por text,
  device_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_barra_proveedores_updated
  on public.barra_proveedores(updated_at desc);

create table if not exists public.barra_proveedor_de_producto (
  id uuid primary key,
  producto_id uuid not null,
  proveedor_id uuid,
  hecho_por text,
  device_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_barra_proveedor_de_producto_updated
  on public.barra_proveedor_de_producto(updated_at desc);

create table if not exists public.barra_pagos_proveedor (
  id uuid primary key,
  tipo text not null default 'pago',
  numero integer,
  proveedor_id uuid not null,
  proveedor_nombre text,
  fecha timestamptz not null default now(),
  medio text,
  referencia text,
  total numeric not null default 0,
  egreso_id uuid,
  renglones text,
  anula_a uuid,
  motivo text,
  hecho_por text,
  device_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_barra_pagos_proveedor_proveedor
  on public.barra_pagos_proveedor(proveedor_id);

create index if not exists idx_barra_pagos_proveedor_updated
  on public.barra_pagos_proveedor(updated_at desc);

-- ── 2. RLS y disparadores ───────────────────────────────────────────────────
--
-- RLS: igual que las demás de la barra, cualquier usuario logueado.
--
-- Disparadores: los mismos de `20260908120000_updated_at_trigger.sql`. Sin ellos una fila
-- nueva no cruza nunca al otro equipo, porque el pull filtra por `updated_at` y el motor no
-- lo rellena. (La subida sin pisar de la 6.9.18 compara contra este `updated_at`.)
--
-- ROLLBACK (lo borra solo el `drop table` de arriba). Si se deshace solo esta sección y la
-- tabla queda, van las cuatro líneas: sin la última, la tabla queda con RLS prendida y sin
-- policy, y la app no puede subir nada.
--   drop policy if exists "barra_stock_del_dia_all_authenticated" on public.barra_stock_del_dia;
--   drop trigger if exists set_updated_at_ins_barra_stock_del_dia on public.barra_stock_del_dia;
--   drop trigger if exists set_updated_at_upd_barra_stock_del_dia on public.barra_stock_del_dia;
--   alter table public.barra_stock_del_dia disable row level security;
--   (y lo mismo con las otras tres)

do $$
declare
  t text;
begin
  foreach t in array array['barra_stock_del_dia', 'barra_proveedores', 'barra_proveedor_de_producto', 'barra_pagos_proveedor'] loop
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
-- ANTES y DESPUÉS de correr el archivo: estos conteos tienen que dar igual. Si cambia uno
-- solo, algo tocó datos que no debía.
--
--   select
--     (select count(*) from public.contratos_alumnos)         as contratos,
--     (select count(*) from public.pagos_contrato_alumno)     as pagos,
--     (select count(*) from public.egresos)                   as egresos,
--     (select count(*) from public.barra_precios)             as precios_barra,
--     (select count(*) from public.barra_costos)              as costos_barra,
--     (select count(*) from public.barra_ventas)              as ventas_barra,
--     (select count(*) from public.eventos)                   as eventos;
--
-- DESPUÉS: las cuatro tablas con RLS prendida, y exactamente un disparador de insert y uno
-- de update cada una. Tiene que devolver cuatro filas, con rls = true, trg_insert = 1 y
-- trg_update = 1:
--
--   select c.relname as tabla,
--          c.relrowsecurity as rls,
--          count(*) filter (where t.tgtype & 4  > 0) as trg_insert,
--          count(*) filter (where t.tgtype & 16 > 0) as trg_update
--   from pg_class c
--   left join pg_trigger t on t.tgrelid = c.oid and not t.tgisinternal
--   where c.relnamespace = 'public'::regnamespace
--     and c.relname in ('barra_stock_del_dia', 'barra_proveedores', 'barra_proveedor_de_producto', 'barra_pagos_proveedor')
--   group by c.relname, c.relrowsecurity;
--
-- Las policies (tiene que devolver cuatro filas):
--
--   select tablename, policyname from pg_policies
--   where schemaname = 'public'
--     and tablename in ('barra_stock_del_dia', 'barra_proveedores', 'barra_proveedor_de_producto', 'barra_pagos_proveedor');
--
-- Y que no entró a Realtime (tiene que devolver cero filas):
--
--   select tablename from pg_publication_tables
--   where pubname = 'supabase_realtime'
--     and tablename in ('barra_stock_del_dia', 'barra_proveedores', 'barra_proveedor_de_producto', 'barra_pagos_proveedor');
