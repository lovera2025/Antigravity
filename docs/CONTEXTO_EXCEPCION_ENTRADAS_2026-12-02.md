# Entregar entradas por excepción, con el PIN del jefe (2-dic-2026)

**PUBLICADA EN LA 6.9.11 (2-dic-2026, a la mañana), junto con lo de la venta de entradas del 1 y 2-dic**
(`docs/CONTEXTO_ENTRADAS_2026-12-01.md`). El plan aprobado está en `docs/PLAN_ENTREGA_POR_EXCEPCION_2026-12-02.md`, y la
maqueta que aprobó ("Sí, programala") en `docs/maqueta_entrega_por_excepcion_2026-12-02.html`.

## Para retomar en otro chat

**Cómo se publicó** (el usuario: "probá todo antes de publicar, porque lo haremos apenas termines"; "ya sabés que
tenés mi ok"):
- La suite entera: **7.513 en verde**; las 26 roturas de `tool/roturas_excepcion.txt`: **26 atrapadas**; el recorrido
  con el mouse en `tool/venta_entradas_prueba.dart` (PIN mal puesto, PIN bueno, la entrega con la marca ámbar en la
  tablet y en la PC del jefe, LA CAJA COBRA y la marca en verde sola), **huella de la base IGUAL**.
- La migración **v86 → v88 sobre una copia** de la base de la PC de la casa: solo las dos tablas nuevas, vacías; lo
  demás igual (123 tablas, índices y triggers); la vuelta a la 86 y de a un paso, igual. Ningún nombre real en lo
  agregado desde `v6.9.10` (633 revisados).
- Foto de la mora "antes de 6.9.11": `f85284b3…` (656). Contra "antes de 6.9.10": 2 moras que subieron, las dos por un
  cobro del 30-nov y del 1-dic con el resto congelado. Nada revivió.
- Los dos SQL: `20261201120000_entradas_correcciones.sql` y `20261202120000_entregas_por_excepcion.sql`, con los
  conteos iguales (63 ventas, 241 entregas, 107 retiros, 656 contratos, 6.245 pagos); las dos tablas con RLS, su policy
  y sus dos disparadores, fuera de Realtime; probadas con una escritura que se deshace sola (con usuario escribe, la
  hora se pone sola, un anónimo no ve nada).
- El armado de cero (el primero salió con `kernel_blob.bin` del `flutter run` del recorrido: 68,6 MB; ver CLAUDE.md):
  `ISCC` con 431 archivos, las dos páginas con 146 cada una y sus letras; `Setup Junior Eventos v6.9.11.exe`
  (42.754.921), los dos APK firmados (88.338.286 y 87.805.182). Registro en `build/armado_6911/`.
- Commit de la versión `04c5874`, tag `v6.9.11`, release "Junior Eventos 6.9.11" (el último) con
  `Setup.Junior.Eventos.v6.9.11.exe`, `Junior.Eventos.v6.9.11.apk` y `Junior.Eventos.v6.9.11.32.bits.apk`; novedades
  "Entradas: entregar por excepción con el PIN del jefe, corregir números repetidos y cerrar caja por sesión".
- La web: `build\web` (151) a `.vercel\output\static`, `npx vercel deploy --prebuilt --prod`; `version.json` dice 6.9.11 / 86.

**Instalada (2-dic, lo dijo el usuario):** en **la PC del jefe** (donde ahora trabaja la vendedora de entradas) y en
**una notebook de la oficina** que usa ahora Maxi como operario (no es la PC habitual del operario). Control
sin foto contra `f85284b3…` después de abrirlas: 0 sospechosos (2 fichas tocadas). **Primer uso de verdad, 2-dic
08:27:** Agos entregó por excepción las pulseras (2) y las generales (6) de una familia que debía $ 74.800, con el PIN
del jefe; las dos filas en la nube, cada una atada a su renglón de la entrega.

**Lo que falta, en orden:** que la instale en lo que queda (la PC habitual del operario, la PC de la casa, las
notebooks de la barra y de la puerta, las tablets y las teles) y avise; la foto de la mora "después de
6.9.11" contra `f85284b3…`; con todos en la versión, el jefe corrige con REVISAR Y CORREGIR los números mal cargados de
verdad (ver `docs/CONTEXTO_ENTRADAS_2026-12-01.md`). El usuario dijo que hay más cambios que vienen después.

**Dónde estaba antes de publicar (2-dic-2026):** programado y probado.

| Paso | Qué | Estado |
|---|---|---|
| 0 | La maqueta | Aprobada ("Sí, programala") |
| 1 | Los datos: tabla `entregas_por_excepcion` (v88), modelo, repositorio, sync y SQL | Hecho (SQL **sin correr**) |
| 2 | La regla, pura (`EntregarPorExcepcion`) | Hecha |
| 3 | `EntregarParte` con la autorización, en la misma transacción | Hecho |
| 4 | VENDER: el botón, la ventana del PIN, la entrega y la marca | Hecho |
| 5 | La grilla del evento masivo | Hecha |
| 6 | La marca pasa sola a verde (y la fila "saldada" después del cobro) | Hecho |
| 7 | Pruebas, roturas, suite, capturas, recorrido | Ver "Cómo se probó" |

**Lo que falta, en orden:**
1. **Que el usuario mire las capturas** (`build/capturas_excepcion/`, fuera de git; se rehacen con
   `flutter test tool/excepcion_muestra_test.dart --dart-define=salida=<carpeta>`).
2. **Antes de publicar** (cuando él diga, junto con lo del 1-dic):
   - la migración **v87 y v88 sobre una copia de la base real** (`tool/verificar_migracion_v88_test.dart`, no
     existe: copiar el de la v86 y sumar la 87 y la 88);
   - **correr los dos SQL** con su OK: `20261201120000_entradas_correcciones.sql` y
     `20261202120000_entregas_por_excepcion.sql` (solo agregan; sus conteos al final);
   - la foto de la mora antes y después;
   - número de versión y novedades.
3. Con la versión instalada en todos los equipos: recién ahí usar ENTREGAR POR EXCEPCIÓN (una 6.9.10 ve la
   entrega como una más, sin marca).

## Qué hace

- **En VENDER, a la familia que debe** (la tarjeta dice "Debe $ X… Primero pasa por caja"), al lado de MANDAR
  A CAJA aparece **ENTREGAR POR EXCEPCIÓN** ("requiere el PIN del jefe"). **Solo si lo único que frena es la
  deuda** (`EntregarPorExcepcion.sePuede`: `RetiroEntradas.bloqueo` da `debe` y `bloqueoDeLaVenta` da
  `ninguno`). Si además no tiene mesa, sus mesas no coinciden, la ficha y los pagos no coinciden o no entran,
  no hay botón y lo dice en gris ("Por excepción tampoco: …").
- **La ventana** (`entradas/widgets/autorizar_excepcion_dialog.dart`): "X debe $ Y de su contrato", el **PIN
  del jefe** (el PIN maestro de ese equipo, el del modo jefe: `adminAuthProvider.notifier.esPinMaestro`; anda
  sin internet) y una observación opcional (hasta 160 letras). PIN mal puesto: "PIN incorrecto." y no avanza.
  **En modo jefe no pide el PIN.** No guarda nada: devuelve la `AutorizacionDeExcepcion`.
- **La autorización vale para esa visita** (decisión del usuario): vive en la memoria de VENDER
  (`_autorizacion`), atada a la familia y a lo que debía. Cambiar de familia, o que cambie lo que debe (pagó
  algo, le subió la mora), la borra. Otro día, con la otra parte, se pide de nuevo.
- **Autorizado**: el bloque dice **GRATIS · POR EXCEPCIÓN** en ámbar, "Autorizó el jefe a las HH:MM · debía
  $ X · "obs"", y las dos partes tienen su **ENTREGAR de siempre, en naranja**. Se entrega por el `_entregar` de
  siempre: **no hay otra llamada a `.entregar(`** (`test/entrega_por_excepcion_test.dart` lo vigila).
- **`EntregarParte.entregar(excepcion:)`** vuelve a mirar todo con lo recién leído: la deuda, y nada más que la
  deuda, deja de frenar si sigue siendo la que vio el jefe (`sigueValiendo`, al centavo). **La fila
  `autorizada` va en la misma transacción que el renglón de la entrega** (`PuertosDeLaEntrega.guardar(…,
  excepcion:)`), con lo que debía recién leído. Si al guardar ya pagó todo, es una entrega común y no se anota.
- **La marca** (`eventos/widgets/marca_de_excepcion.dart`, `MarcaDeExcepcion`): **ámbar "Excepción · debe $ X"**
  mientras debe, **verde "Excepción saldada"** cuando ya no, cada una con su ícono aparte (la letra de la app no trae
  el "⚠": salía un cuadradito). En la lista de VENDER y en la tarjeta va
  **en lugar del chip** cuando dice lo mismo y más (`AlumnoDeVender.marcaEnLugarDelChip`). Tocándola, el
  detalle (`renglonesDelDetalle`): quién autorizó, cuándo, quién entregó, qué se llevó, cuánto debía, cuánto
  debe hoy o quién cobró, y la observación.
- **En la grilla del evento masivo**, la misma marca (compacta) debajo de la división
  (`_excepcionesPorContrato`, que se carga con `_cargarPagosExtras` y relee cuando bajan pagos o la tabla).
- **Saldada es que hoy no debe nada** (`EntregarPorExcepcion.estadoDe`, con `DeudaAlumno.pagoTodo`, la misma
  cuenta que el freno). Si después se anula un pago, vuelve sola a ámbar. Después de un cobro en la grilla, un
  paso de `DespuesDeGuardarCobro` (**antes de la subida**) anota la fila `saldada` con quién cobró
  (`ExcepcionesDeLaApp.anotarSiSeSaldo`, `eventos/repositories/entrega_por_excepcion_de_la_app.dart`). Si la
  familia pagó en otro equipo con una versión anterior, la marca igual pasa a verde (sin "quién cobró").

## Los datos

- **Tabla `entregas_por_excepcion` (v88)**: `id, contrato_alumno_id, evento_id, accion ('autorizada' |
  'saldada'), entrega_id, parte, deuda_centavos, autorizo ('PIN del jefe' | 'Modo jefe'), observacion,
  hecho_por, device_id, created_at, updated_at`. **Solo se agregan filas.** Modelo `ExcepcionDeEntrega`
  (`lib/models/excepcion_de_entrega.dart`), repositorio `EntregasPorExcepcionRepository`.
- **Aparte de `entradas_entregas`**: la entrega es un renglón común; así la 6.9.x, el cierre, la caja de
  entregas y la planilla la leen como siempre.
- **La escriben solo dos lugares**: `entregar_parte_de_la_app.dart` (la autorización, con la entrega) y
  `entrega_por_excepcion_de_la_app.dart` (la "saldada"). `test/entrega_por_excepcion_test.dart` falla si
  aparece otro.
- En el motor: baja con lo del cobro y en la bajada general, en `tablasDeLaPuerta` (la tablet que entrega sin
  internet), prioridad 5 (después de su renglón, que es 4), en `_tablasSinRevisarBorrados`; no en
  `_tablasAReconciliar`, `_hijasEnCascada` ni la cola. "Todo subido" de VENDER la cuenta con la familia
  (`familiasSinSubir`).
- **SQL `supabase/migrations/20261202120000_entregas_por_excepcion.sql`, sin correr.** Sin CHECK, sin clave
  foránea, con RLS y los dos disparadores.
- **La base del equipo va por la v88: no correr la app desde esta carpeta contra la base de verdad.**

## Lo que no se tocó

El flujo normal de la entrega, los permisos de cada rol, quién cobra (Cobros y el jefe en modo jefe), la
entrega desde ENTRADAS de la oficina, la venta, el cierre, la caja de entregas y el salón.

## Cómo se probó

- `test/entrega_por_excepcion_test.dart` (21): la regla, `EntregarParte` con la autorización, la "saldada", el
  detalle y quién escribe la tabla.
- `test/vender_por_excepcion_test.dart` (9): VENDER de verdad (el botón, VOLVER, PIN incorrecto, la entrega con
  la fila y la marca ámbar, la marca que pasa a verde cuando la otra PC cobra, modo jefe sin PIN, la visita,
  la deuda que cambia, sin mesa, y a 360 de ancho).
- `test/sync_tablas_v88_test.dart` (11) y `test/entregar_parte_en_la_base_test.dart` (la fila y el renglón en
  SQLite de verdad, y **todo o nada**).
- `test/arneses_sin_base_test.dart`: una ventana que pone la entrega en memoria pone también esta tabla.
- Roturas a propósito: `tool/roturas_excepcion.txt` (26).
