# SPEC — Subir sin pisar: lo viejo de una PC no le gana a lo nuevo de la nube

**Archivo:** `docs/SPEC_subir_sin_pisar_2026-12-08.md`
**Rama:** `feature/v4.6-cierre-por-sesiones` (hoy en `6.9.17+92`). Versión sugerida: la que siga (6.9.18).
**SQL:** ninguno obligatorio. Uno opcional, solo de agregar (sección 7); lo corre el usuario, no el programa.
**Migración local:** ninguna obligatoria (la cola ya guarda cuándo se encoló cada fila).
**Revisado contra el código** en `e3cc864` (6-dic, 12:19), solo lectura. No se corrió `flutter test`.
**La nube** se miró en solo lectura (tablas y registro de pedidos del 7 y 8-dic). Único cambio hecho a mano: el precio
de un producto de una fiesta, que se detalla abajo.

> **Este repo es público.** Acá no va ningún nombre de alumno, ni direcciones de red, ni identificadores de sesión.
> Las PCs se nombran A, B y C.

El usuario lo pidió el 8-dic: *"hay que resolver eso, porque si no siempre estaremos solucionando todo"* y, para el 12
(dos fiestas a la vez, con stock general repartido entre barras), *"hay que hacer algo con eso para evitar pisarse"*.

---

## 1. Qué pasó el 8-dic (reconstruido con el registro de pedidos de la nube)

| Hora | Qué |
|---|---|
| 6-dic 09:54 | La PC **B**, en modo jefe, arma sola la barra de ROTONDA con lo que quedó de TÉCNICA (`_guardarElArranque`). Suben 18 precios y **quedan 49 filas en su cola**: 13 precios, 25 precios de lista, 10 recetas y el recargo. *(Este renglón es deducción: las 49 son justo las que siguen a las 18 en el orden en que se guardan, todas con fecha de alta 09:54 y con los valores de TÉCNICA.)* |
| 6-dic, después | ROTONDA se corrige a mano: CORONA 710 pasa de $10.000 a $12.000 y se le pone su stock. La fiesta se vende así (43 renglones a $12.000). El 7-dic GÜEMES arranca con lo que quedó de ROTONDA. |
| 8-dic 16:38:52 | La PC **B** vuelve a entrar a la nube (sesión nueva; ahí siguió la caja del operador que se había abierto en la PC A). |
| 8-dic 16:39:32 → 16:41:03 | B sube las 49 filas de su cola **tal cual estaban el 6-dic**: 13 `barra_precios`, 25 `barra_costos`, 10 `barra_recetas`, 1 `barra_recargos`. Todas contestan 200. |

**El daño:** de las 49, 48 decían lo mismo que la nube. Una no: CORONA 710 de ROTONDA volvió a $10.000 y stock 0.
El precio se corrigió a mano el 8-dic 16:46 (las ventas guardan su propio precio: no se tocaron). **El stock inicial
no se pudo recuperar con certeza** (entre 118 y 123): la nube no guarda cómo estaba antes.

Es la misma enfermedad que el 19-oct (el pago borrado que volvió y el saldo pisado): una PC con algo viejo pisa la nube.

## 2. Por qué pasó (cuatro cosas del código, juntas)

1. **La cola guarda una foto de la fila del momento en que se encoló** (`SyncQueue.enqueue`, `payload`) y **no vence
   nunca** ("Nada se saca de la cola por fallar: la cola vive en la base de la PC y sobrevive a cerrar la app").
2. **La subida no mira qué tiene la nube**: `subirConfirmando` hace `upsert(fila)` (en el pedido:
   `resolution=merge-duplicates`). Lo que está en la cola pisa lo que haya, tenga la edad que tenga. "Confirmado" hoy
   quiere decir "la nube devolvió el id", no "la nube no tenía algo más nuevo".
3. **La bajada no toca las filas que tienen algo en la cola** (`_pullTable`: "No pisar registros con cambios locales
   pendientes de subir"). Está bien pensado, pero junto con 1 y 2 hace que la PC con la cola vieja **nunca se entere**
   de lo nuevo, y después lo pise.
4. **El catálogo de la barra tiene id fijo** (`UuidUtils.barraPrecioId(evento, producto)`, `barraCostoId`,
   `barraRecetaId`, `barraRecargoId`, `barraStockBarraId`): todos los equipos escriben **la misma fila**. Y hay
   código que **guarda solo, sin que nadie apriete nada**, decidiendo con lo que tiene *este* equipo:
   `_mirarElArranque` → `_guardarElArranque` (fiesta "sin ninguna fila de precios" *acá*) y `_guardarLoQueFalta`
   (precio de lista y recetas que "faltan" *acá*).

**Lo que viene el 12 y el 19** (dos fiestas el mismo día, una en el campo sin internet por días, varias PCs en modo
jefe, stock general que se reparte): hoy GREGORIA MORALES y BUENA VISTA no tienen nada cargado en la barra. La primera
PC que entre a BARRA en modo jefe las arma sola con lo que tenga ella de GÜEMES. Si entra una segunda PC que todavía
no bajó eso, lo arma de nuevo con lo suyo, y gana la que suba última.

## 3. La regla

> **En las tablas que se editan en el lugar, una fila sube solo si es más nueva que la que tiene la nube. Lo que la
> app arma sola nunca reemplaza una fila que la nube ya tiene. Y cuando algo no sube por eso, se dice.**

**Tablas de esta spec** (id fijo, se editan en el lugar): `barra_precios`, `barra_costos`, `barra_recetas`,
`barra_recargos`, `barra_productos`, `barra_stock_barras`.

**No entran** (y no se tocan): las que solo agregan filas (`barra_ventas`, `barra_vales`, `barra_anulaciones`,
`barra_cierres`, `barra_stock_movimientos`, `barra_caja_movimientos`: ahí no hay qué pisar), `barra_cajas` (ya tiene
su regla, `cajaParaSubir`), y todo lo de cobros (`contratos_alumnos`, `pagos_contrato_alumno`, `sesiones_caja`): la
enfermedad es la misma, pero ahí las subidas son parciales y hay plata; va en otra spec, con esta ya probada.

## 4. Qué se cambia

### 4.1 Subir comparando (reemplaza el `upsert` a ciegas, solo para las tablas de la sección 3)

Para cada entrada de la cola de esas tablas, antes de escribir:

1. **Leer la fila de la nube** (`id`, `updated_at` y las columnas de la tabla). De a tandas: un pedido por tabla con
   `inFilter('id', …)`, no uno por fila.
2. **La nube no la tiene** → alta con `upsert(…, ignoreDuplicates: true)` pidiendo el id. Si no vuelve (otro la subió
   en el medio), volver al paso 1.
3. **La nube la tiene igual** (misma comparación que `mismaFila`, sin mirar `updated_at`, `hecho_por` ni `device_id`)
   → **no se escribe nada**. Confirmada: sale de la cola. *(El 8-dic esto solo hubiera evitado 48 escrituras.)*
4. **La nube la tiene distinta:**
   - **Lo de acá es más nuevo** (cuándo se editó acá > `updated_at` de la nube) → se escribe con candado:
     `update(cambio).eq('id', id).eq('updated_at', <el que se leyó en el paso 1>).select('id')`. Si no vuelve ninguna
     fila, alguien escribió en el medio: volver al paso 1 (tres vueltas como mucho; después queda en la cola, contada).
   - **Lo de la nube es más nuevo** → **gana la nube** (4.3).

**"Cuándo se editó acá"** es el `updated_at` del `payload` (lo pone `sellado(ahora:)` al guardar); si una entrada no
lo trae, la fecha en que se encoló. En el candado, el `updated_at` se manda **tal cual lo devolvió la nube** (con sus
microsegundos), sin pasarlo por `DateTime`. **Ojo con el
reloj:** el `updated_at` de la nube lo pone el servidor (trigger `update_updated_at_column`) y el de acá, la PC. Antes
de comparar hay que corregir por la diferencia de relojes: se mide una vez por pasada (hora del servidor menos hora de
este equipo) y se le suma a lo de acá. Si la diferencia pasa de 2 minutos, se anota en el registro. Sin poder medirla
(no debería pasar: ya se le está hablando a la nube), se compara sin corregir.

### 4.2 Lo que la app arma sola no pisa

`_guardarElArranque` y `_guardarLoQueFalta` guardan filas que **no escribió una persona**. Esas entradas van marcadas
"solo si la nube no la tiene": en el paso 4 de arriba **siempre gana la nube**, sin mirar fechas (si no, una fila
armada recién le ganaría, por más nueva, a lo que el jefe cargó a mano en otra PC).

Además, **antes de decidir** si una fiesta "no tiene nada" o "le falta algo", con internet se bajan sus tablas de la
barra (`bajarParaLaBarra` más `barra_costos`). Sin internet se decide con lo que hay acá, como hoy: la marca de arriba
alcanza para que no pise.

`COPIAR DE OTRA FIESTA` y `GUARDAR CAMBIOS` los aprieta una persona: van por la regla común (4.1).

### 4.3 Cuando gana la nube

- La fila de la nube **se guarda en este equipo** (sin encolar) y la entrada **sale de la cola**. Así la bajada deja
  de saltearla y la pantalla muestra lo que vale.
- **Se anota** en un archivo al lado de `borrados_en_otra_pc.txt`: fecha, tabla, fiesta, producto, lo que tenía este
  equipo, lo que quedó, y de cuándo era cada uno.
- **Se dice en pantalla**, en BARRA (el mismo lugar del aviso del arranque): *"3 cambios de esta PC no subieron porque
  otro equipo los cambió después. Quedó lo del otro equipo."*, con el detalle al tocar. No es un error ni cuenta como
  "trabado".

### 4.4 Después de subir, la fila de acá queda con la fecha de la nube

Hoy, después de subir, este equipo se queda con su `updated_at` y la nube con el del servidor. Al confirmar (paso 2 o
4) hay que pedir de vuelta `id, updated_at` y guardar ese `updated_at` en la fila local, sin encolar. Si no, la
próxima comparación de esa fila arranca torcida.

## 5. Lo que tiene que seguir andando igual

- Sin internet: todo se encola como hoy. La comparación es al subir.
- La red del salón (`guardarDeOtroEquipo`, `guardarDelCatalogo`, la central que sube lo de las tablets): no cambia.
- El jefe que cambia un precio en la notebook del salón, sin internet, y sube al otro día: si nadie tocó esa fila
  después, sube (su edición es más nueva que la de la nube).
- "Subido es confirmado por la nube" (6-dic) sigue valiendo: nada sale de la cola por un error.
- Cuántos pedidos: una lectura por tabla y por tanda. No se agrega Realtime, ni un ciclo, ni nada en reposo.

## 6. Pruebas que tienen que existir

1. **La del 8-dic:** cola con una fila de `barra_precios` editada "hace dos días", nube con esa fila cambiada "ayer"
   → no se escribe en la nube, la fila local queda como la nube, la entrada sale, queda anotado y avisado.
2. Fila igual en la nube → cero escrituras, sale de la cola.
3. Fila que la nube no tiene → sube; si otro la sube en el medio, no la pisa.
4. Edición de acá más nueva → sube con candado; si la nube cambia entre la lectura y la escritura, no pisa y reintenta.
5. Arranque solo con la nube ya cargada a mano → no pisa ni una fila, aunque lo armado sea de "ahora".
6. Reloj de la PC atrasado 3 horas con edición real más nueva → sube (por la corrección de relojes).
7. Las tablas que solo agregan y `barra_cajas` → mismo camino que hoy (que una prueba lo fije).
8. Después de subir, la fila local tiene el `updated_at` que devolvió la nube.

## 7. Opcional, en la nube: que quede cómo estaba antes (solo de agregar)

Para no volver a quedar sin saber qué valor se pisó. Una tabla y un trigger por cada tabla de la sección 3. Son pocas
escrituras por día (el catálogo), no pesa en el disco.

```sql
create table if not exists public.barra_historial (
  id bigint generated always as identity primary key,
  tabla text not null,
  fila_id uuid not null,
  antes jsonb not null,
  cambiada_at timestamptz not null default now()
);
alter table public.barra_historial enable row level security;  -- sin políticas: solo se lee desde el panel
create index if not exists idx_barra_historial_fila on public.barra_historial (fila_id, cambiada_at desc);

create or replace function public.barra_guardar_como_estaba() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (to_jsonb(old) - 'updated_at') is distinct from (to_jsonb(new) - 'updated_at') then
    insert into public.barra_historial (tabla, fila_id, antes) values (tg_table_name, old.id, to_jsonb(old));
  end if;
  return new;
end $$;

-- repetir para barra_costos, barra_recetas, barra_recargos, barra_productos, barra_stock_barras
create trigger z_como_estaba_barra_precios after update on public.barra_precios
  for each row execute function public.barra_guardar_como_estaba();
```

## 8. Los equipos que todavía no tengan esta versión

Mientras quede una tablet o una PC con la versión vieja, puede pisar: esta spec arregla al que sube, no a la nube.
Hasta que esté instalada en todo, vale lo de "Para el 12" (lo acordado con el usuario, fuera de esta spec).

**Se puede poner una red en la nube** (un trigger que deje la fila como está si lo que llega se editó mucho antes que
lo que hay), pero **no es copiar y pegar**: estas tablas tienen `set_updated_at_ins_*` (BEFORE INSERT), que le pone
"ahora" a la fila *antes* de que el `upsert` resuelva el choque, así que al trigger de UPDATE la fecha del equipo ya
no le llega. Hay que guardarla antes (un trigger BEFORE INSERT que corra primero) y probarlo en una transacción con
`rollback`. No va en esta versión salvo que el usuario lo pida.

## 9. Lo que NO hay que hacer

- No "arreglarlo" vaciando o venciendo la cola por edad: una venta de hace tres días que no subió **tiene que subir**.
- No tocar la regla de la bajada ("no pisar lo pendiente"): con 4.3 deja de ser un problema.
- No meter esta comparación en cobros, pagos ni sesiones en esta versión.
- No agregar Realtime ni pedidos en reposo (`docs/PLAN_SYNC_EN_REPOSO_2026-11-06.md`; el plan de la nube es el gratuito).
- No cambiar los ids fijos.

## 10. Preguntas abiertas

1. Por qué a la PC B le quedaron 49 filas sin subir el 6-dic (¿se cerró la app en el medio?). No cambia el arreglo,
   pero conviene mirar su registro de ese día.
2. `GUARDAR CAMBIOS` con la pantalla abierta hace rato: si otro equipo cambió el precio mientras tanto y acá se cambia
   el stock de ese producto, se sube la fila entera con el precio viejo de la pantalla (es más nueva: gana). Queda
   anotado en el historial de la sección 7. Arreglarlo bien (recargar la pantalla con el pulso, o subir solo lo que
   cambió) es otra etapa: **no en esta versión**.
