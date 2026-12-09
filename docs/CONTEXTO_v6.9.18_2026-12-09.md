# CONTEXTO 6.9.18 — Subir sin pisar, stock general y pagos a proveedores (9-dic-2026)

## Para retomar en otro chat

**Plan aprobado el 9-dic** (`C:\Users\lover\.claude\plans\c-users-lover-desktop-plan-sp-immutable-widget-of-d865e6ff-a39a-43d1-b768-8bd67184e9ef.md`).
Las tres partes van juntas en la 6.9.18, **instalada en todo antes del 12-dic** (dos fiestas ese día; Buena Vista tiene
Starlink). Maqueta aprobada: `build/maqueta_stock_general_y_proveedores_2026-12-09.html` (fuera de git, con los nombres
reales de los proveedores). El usuario: "elegí lo que mejor digas, que sea profesional, intuitivo y prolijo".

### Hecho y guardado

- **Etapa 1, subir sin pisar** (`9f09ebb`; spec `docs/SPEC_subir_sin_pisar_2026-12-08.md`):
  - El código: `lib/core/services/subir_sin_pisar.dart` y `cambios_que_gano_la_nube.dart`, conectados en
    `SyncEngine._flushQueue` (`_vaSinPisar`, `_subirSinPisar`, `_medirElReloj`, `_quedaLoDeLaNube`,
    `_quedaConLaHoraDeLaNube`, `bajarParaElArranque`).
  - La marca `_solo_si_no_esta` va en el payload (`BarraLocal._guardar`). El arranque guarda con `soloSiNoEsta: true`.
  - `bajarAntesDelArranqueProvider` es null salvo en la app (`main.dart`).
  - Pruebas: `test/subir_sin_pisar_test.dart` (13) y `tool/roturas_subir_sin_pisar.txt` (13 de 13).
- **Etapa 2, stock general** (`839dea8`):
  - **Regla.** Las fiestas del mismo día comparten el stock mientras el jefe no lo divida. Las dos guardan el mismo
    `stock_inicial`, y `StockPorBarra.compartiendo` suma lo de las otras.
  - **La cuenta.** `lib/features/barra/cuentas/stock_general.dart`; `LasHermanasDelDia` y `DatosDelStock` en
    `repositor/stock_de_la_fiesta.dart`. La usan STOCK, PRECIOS, VENDER y CAJAS.
  - **Pantalla STOCK GENERAL.** `jefe/stock_general_screen.dart`, con DIVIDIR y VOLVER A COMPARTIR. Lo sin repartir
    se calcula con `barra_stock_del_dia.total`.
  - **El recordatorio.** En PRECIOS (recuadro arriba y pregunta al guardar) y en BARRA (`_LineaDeCompartido`).
  - **El arranque.** La segunda fiesta del día arranca con el mismo total. El día siguiente cuenta lo compartido una
    vez y suma lo que quedó sin repartir.
  - **Base v90.** Cuatro tablas: `barra_stock_del_dia` y las tres de los proveedores. SQL
    `supabase/migrations/20261209120000_barra_stock_del_dia_y_proveedores.sql`, **sin correr**.
  - **Pruebas.** `test/stock_general_test.dart`, `test/stock_general_pantalla_test.dart` y `test/sync_tablas_v90_test.dart`.
    Roturas: `tool/roturas_stock_general.txt` (12 de 12).
  - **De paso:** se arreglaron `barra_home_test` y `barra_cerrar_test`, que fallaban desde el 9-dic por usar la fecha
    real contra un reloj fijo.

### Lo que falta, en orden

1. **Etapa 3, proveedores y pagos.** Los modelos y las tablas ya están (`datos/proveedores_barra.dart`, v90). Hay
   borradores en el scratchpad de la sesión del 9-dic; si se perdieron, rehacerlos con el plan:
   - `cuentas/proveedor_del_producto.dart`: por la marca, o elegido a mano.
   - `cuentas/deuda_con_proveedores.dart`: por fiesta y producto, menos lo pagado.
   - `jefe/pagos_a_proveedores.dart`: el pago y el egreso en una transacción. Para el egreso hacen falta
     `EgresosRepository.filaSinEvento`, `guardarEgresoEn` y `eliminarEgresoEn` con executor, que todavía no
     existen. Ningún `.delete(` puede ir en `lib/features/barra`.
   - `jefe/comprobante_pago_proveedor_pdf.dart` (A4 con firma).
   - Las pantallas: `pagar_a_proveedor_screen.dart`, LOS PROVEEDORES e HISTORIAL DE PAGOS.
   - En GANANCIA, "Le debo" separado por proveedor.
   - `bajarParaPagarProvider` (solo en la app) y `SyncEngine.bajarParaPagar`.
   - En `test/solo_modo_jefe_test.dart`, sumar `.pagar(` a la expresión y las funciones nuevas al conjunto.
2. **Etapa 4.**
   - La ventana de prueba con STOCK GENERAL y el pago, y las capturas en celular, tablet, PC y tele.
   - La suite entera (`bash tool/suite_por_tandas.sh`), las roturas y una revisión independiente.
3. **Etapa 5, publicar con él.**
   - La migración v90 sobre una copia de la base real y la foto de la mora "antes de 6.9.18".
   - El SQL de la v90 y, si lo quiere, el de `barra_historial` (sección 7 de la spec).
   - Versión `6.9.18+93`, release con el Setup y los dos APK, y la web. **Instalar en todo antes del 12.**
   - Después, cargar los proveedores en la nube con su OK: el de las gaseosas (coca, sprite, fanta, cepita), Rumbo al
     Norte (miller, sidra, imperial), Franco (budweiser, corona, heineken, fernet) y Hnos. Pedro (skyy, agua, mumm,
     chandon, speed). Los Placer quedan sin proveedor.

### Lo que no se hizo, a propósito

- **No se subió la versión en `pubspec.yaml`**: se sube al publicar.
- **VENDER frena igual que antes** (solo lo repartido en la barra de la caja). Lo compartido cambia solo el
  "Quedan".
- **El egreso del pago va sin caja de cobros**: no cambia el cierre de COBROS.
