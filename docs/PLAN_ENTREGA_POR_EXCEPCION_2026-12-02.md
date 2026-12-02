# Entregar entradas por excepción (con el PIN del jefe)

## Para retomar en otro chat (2-dic-2026)

**Dónde estamos:** plan aprobado por el usuario el 2-dic ("la idea es que hagas lo de excepción, mostrándome primero la
maqueta"). **Las firmas ya salieron** (abajo, hecho, con las muestras mandadas) y el plan está en el repo. **Lo que sigue: la
maqueta (paso 0) y esperar su OK**; nada de la excepción programado todavía. Rama `feature/v4.6-cierre-por-sesiones`.
**No se publica hasta que él lo diga.**

**Hecho el 2-dic: sacar las firmas del cierre de entradas** (pedido del usuario, mirando la hoja de PUERTO VIEJO de la
ventana de prueba: "no es necesario las firmas").
- Sacar el renglón "Firma de quien cerró / Firma del jefe" (con su `SizedBox(height: 26)`) de las dos hojas del cierre:
  - `lib/features/entradas/pdf/cierre_caja_entradas_pdf.dart:458-465`, la hoja de cada fiesta;
  - `lib/features/entradas/pdf/cierre_sesion_entradas_pdf.dart:343-350`, el papel único de la sesión, que tiene el mismo pie.
- La nota queda como está.
- **La constancia de PARA RENDIR también sale sin firma** (el usuario: "también en la constancia para rendir"). En
  `lib/features/entradas/pdf/para_rendir_pdf.dart:295-315` sale el bloque "Firma de quien se las lleva / Aclaración", con su
  `SizedBox` y su `Spacer`. Cada copia sigue en su media hoja, y la línea de corte no cambia.
  - Se corrigen los textos que dicen "para firmar": el comentario de la clase (l.47-50), el de `kLargoDeLaNota` (l.78) y el
    tooltip de CONSTANCIA en `para_rendir_screen.dart:717`, que pasa a "La constancia, con cómo está ahora".
- En los tests:
  - `test/cierre_sesion_entradas_pdf_test.dart:235` deja de esperar `'Firma'` y pasa a exigir que no esté;
  - `test/cerrar_caja_entradas_test.dart` (grupo del PDF, ~l.540) suma lo mismo para la hoja de cada fiesta;
  - `test/constancia_para_rendir_test.dart` saca `'Firma'` y `'Aclaración'` de la lista de las dos copias (l.158), cambia
    l.170 para que no esté, y `_cadaCopiaEnSuMediaHoja` sigue pasando.
- Correr esos tres tests, `test/para_rendir_pantalla_test.dart` y `tool/entradas_dic_muestra_test.dart`. Mandarle las tres
  hojas (la de una fiesta, la de la sesión y la constancia), pasadas a imagen con `tool/pdf_a_png.ps1` y la ruta entera.
- Guardar en la memoria un archivo de feedback ("los papeles de la venta de entradas, sin firmas": los cierres y la
  constancia) y su renglón en `MEMORY.md`. En `CLAUDE.md`, "la constancia para firmar" pasa a "la constancia".
- Hacer commit y push.

**Después, en este orden:**
1. ~~Guardar el plan en el repo~~ (hecho: este archivo).
2. ~~El renglón en `CLAUDE.md` y la memoria~~ (hecho).
3. ~~Commit y push del plan~~ (hecho, junto con las firmas).
4. **Paso 0: la maqueta** (`docs/maqueta_entrega_por_excepcion_2026-12-02.html`). Se le abre en el navegador y se espera su OK
   antes de programar lo visual.

**Lo de antes, ya cerrado (1 y 2-dic, sin publicar):** la venta de entradas del 1-dic está programada, probada y subida (suite
7.469 en verde, roturas 46 de 46), y su entrada es `docs/CONTEXTO_ENTRADAS_2026-12-01.md`. Falta que opine de las capturas y, el
día que diga de publicar, la v87 sobre una copia, el SQL `20261201120000_entradas_correcciones.sql` con su OK y la foto de la
mora. **Este trabajo nuevo va encima de eso: la base pasa a la v88.**

**Decisiones del usuario (2-dic):**
- Quién cobra se **deja así**: Cobros y el jefe en modo jefe. No se toca ningún permiso.
- La autorización del PIN vale **para esa visita**. Si vuelve otro día por la otra parte, se pide de nuevo.
- El pedido original es suyo (texto largo del 2-dic): validar al entregar, PIN del jefe y registro de quién autorizó, marca
  ámbar o verde en VENDER y en la grilla que pasa a verde sola con el cobro, sin tocar el flujo normal ni otros permisos.

## Contexto

Hoy VENDER no le entrega las entradas sin cargo (pulseras VIP y generales) a una familia que debe algo de su contrato:
`RetiroEntradas.bloqueo` da `debe`, y la tarjeta dice "Debe $X… Primero pasa por caja" con MANDAR A CAJA / PASAR A CAJA. No hay
forma de entregar igual, ni siquiera para el jefe.

El usuario pide cuatro cosas:
- que con el PIN del jefe se pueda entregar igual;
- que quede anotado quién autorizó, cuándo, cuánto debía y una observación;
- una marca ámbar ("pendiente") en VENDER y al lado del nombre en la grilla del evento masivo;
- que esa marca pase sola a verde ("resuelto") cuando la familia termine de pagar.

**Sin publicar** hasta que él diga, y el SQL de la nube con su OK.

**Lo que ya existe y no se rehace:**
- El freno y el monto exacto: `RetiroEntradas.deudaDe` / `bloqueo` (`lib/features/eventos/services/retiro_entradas.dart:309-344`).
  "Pagó todo" quiere decir ficha, pagos y mora en 0. VENDER ya muestra "Debe $X" en el chip de la lista y en la tarjeta.
- Quién cobra: solo los operadores con Cobros (rol caja) y el jefe en modo jefe (caja "Modo jefe"). Entradas y Barra no pueden
  (`onCobrar` null). **No se cambia.**

## Diseño

### 0. Maqueta primero
Una maqueta HTML con cuatro cosas: el botón nuevo en la tarjeta de quien debe, la ventana del PIN, la marca ámbar y verde en
VENDER (lista y tarjeta) y la marca en la grilla del evento masivo. Lo visual se programa con su OK.

### 1. Los datos: tabla nueva `entregas_por_excepcion` (v88), solo se agregan filas
- Columnas: `id`, `contrato_alumno_id`, `evento_id`, `accion` (`autorizada` o `saldada`), `entregas` (ids de
  `entradas_entregas`), `deuda_centavos` (lo que debía al autorizar), `autorizo`, `observacion`, `hecho_por`, `pagos` (ids del
  cobro que saldó), `device_id`, `created_at` y `updated_at`.
- **Va aparte, no en `entradas_entregas`.** Así la 6.9.x, el cierre y la caja de entregas siguen leyendo la entrega como siempre
  (un renglón `entrega` normal) y nada de lo que existe cambia de forma.
- El modelo va en `lib/features/eventos/models/entrega_por_excepcion.dart`. El repositorio,
  `lib/features/eventos/repositories/entregas_por_excepcion_repository.dart`, copia `entradas_entregas_repository.dart`:
  `agregarEn(txn, …)` inserta y encola, y lee por evento y por contratos.
- En `local_database.dart`: `_version = 88` y `crearTablasV88` en los tres lugares (onCreate, onUpgrade y la red de seguridad).
- En `sync_engine.dart` entra en `_incrementalColumns`, `_tablasDelCobro`, `getPriority`, `_pullFromCloud`, `tablasDeLaPuerta`
  (para la tablet sin internet), `_cleanForSqlite` y `_tablasSinRevisarBorrados`. **No** entra en `_tablasAReconciliar`,
  `_hijasEnCascada` ni `sync_queue.dart`.
- El SQL, `supabase/migrations/20261202120000_entregas_por_excepcion.sql`, sigue la forma de
  `20261201120000_entradas_correcciones.sql`: sin CHECK ni FK, con RLS y su policy, los dos triggers de `updated_at` y la
  verificación al final. **Sin correr.**

### 2. La regla, pura: `lib/features/eventos/services/entrega_por_excepcion.dart`
- `sePuede(bloqueo)` vale **solo con `BloqueoRetiro.debe`**. Si la ficha y los pagos no coinciden, si no tiene mesa o si las
  mesas no coinciden, sigue sin botón ("pedile al jefe que lo revise"), como hoy.
- `estadoDe(filas, deuda)` da ninguno, **pendiente** o **resuelto**, con quién autorizó, cuándo, cuánto debía y la observación.
  - **Resuelto quiere decir que la deuda de hoy está en 0** (`deuda.pagoTodo`, la misma cuenta que el freno).
  - Quién y cuándo salen de la fila `saldada` posterior a la última `autorizada`. Sin esa fila (por ejemplo, un perdón del jefe)
    dice "saldada", sin nombre.
  - Si después se anula un pago, vuelve sola a ámbar. Las filas quedan.

### 3. Guardar la entrega con la excepción
- `EntregarParte.entregar(…, excepcion: AutorizacionDeExcepcion?)` (`entregar_parte.dart:277`).
  - Con la excepción, el freno de la línea 333 deja pasar **solo** `debe`.
  - Lo que debía se toma de la cuenta recién leída al guardar, el monto exacto de ese momento.
  - Si al guardar ya pagó todo, se entrega normal y no se anota excepción.
- La fila `autorizada` va **en la misma transacción** que la entrega (`_PuertosDeLaApp.guardar`, en
  `entregar_parte_de_la_app.dart`) y sube con ella.
- Sin excepción, todo queda igual que hoy (`entregar_parte_test.dart:903`).

### 4. VENDER
- En `BloqueGratis._porQueNo` (`lib/features/entradas/widgets/vender_gratis.dart:168`), caso `debe`, va un tercer botón:
  **ENTREGAR POR EXCEPCIÓN (requiere jefe)**.
- **La ventana nueva** es `lib/features/entradas/widgets/autorizar_excepcion_dialog.dart`. Muestra "Debe $X", pide el **PIN del
  jefe** (campo oculto) y deja una observación opcional corta.
  - El PIN es **el PIN maestro de ese equipo**, el del modo jefe (`adminAuthProvider.notifier.esPinMaestro`, como `_pinDelJefe`
    de la tele). Anda sin internet.
  - Con un PIN incorrecto dice "PIN incorrecto" y no avanza.
  - Si el equipo ya está en modo jefe, no lo pide: el jefe está ahí.
- **La autorización vale para esa visita.**
  - Queda en memoria, atada a la familia y al monto, como `_repetidosAceptados`.
  - Las partes muestran ENTREGAR (en naranja, "por excepción") y van por el `_entregar` de siempre con la autorización: no hay
    una función nueva que llame a `.entregar(`.
  - Si se cambia de familia o cambia la deuda, la autorización se borra.
- **La marca** es un widget compartido, `lib/features/eventos/widgets/marca_de_excepcion.dart`.
  - Dice "EXCEPCIÓN · debe $X" en ámbar o "EXCEPCIÓN SALDADA" en verde.
  - Al tocarla muestra quién autorizó, la fecha y la hora, cuánto debía, la observación y, si está saldada, quién cobró y cuándo.
  - Va en `RenglonDeVender`, al lado del nombre (`vender_lista.dart:239`), y en la tarjeta (`_tarjeta`,
    `vender_entradas_screen.dart:1927`).
  - VENDER relee cuando baja la tabla nueva (`_tablasQueMiro`).

### 5. La grilla del evento masivo
- En `detalle_evento_masivo_screen.dart`, un mapa `_excepcionesPorContrato` cargado en la cadena de `_cargarPagosExtras`
  (DEMS:583) con una consulta en bloque. El estado sale de `RetiroEntradas.deudaDe` sobre los pagos que ya se leen ahí.
- `MarcaDeExcepcion` va en la celda del nombre (DEMS:1954-2110), solo para quien tiene una.
- Se refresca con `cambiosBajadosStream` (DEMS:258: la tabla nueva o los pagos) y con `contratosMutationTickProvider`.

### 6. Pasa a verde sola, con el cobro
- Un paso nuevo en `DespuesDeGuardarCobro` (la lista "esperando", DEMS:8641-8738). Si la familia tiene una excepción pendiente y
  después del cobro `pagoTodo`, agrega la fila `saldada`.
  - `hecho_por` es el operador de la sesión de caja (`appRole.sesionActiva.operadorNombre`) o "Modo jefe", y lleva los ids del
    cobro.
  - Los `ref.read` van antes de esperar (`test/cobro_cierra_al_guardar_test.dart`).
  - Anda sin internet: queda en la cola.
- La lógica va en `lib/features/eventos/services/entrega_por_excepcion_de_la_app.dart`, y el paso solo la llama.

### 7. Cobros
No hay nada que programar: ya cobran solo Cobros y el jefe.

## Lo que no se toca
El flujo normal de la entrega, los permisos de cada rol, quién cobra, la entrega desde ENTRADAS de la oficina, la venta, el
cierre, la caja de entregas y el salón.

## Pruebas
- **La regla y `EntregarParte` con excepción.** `debe` pasa; `cuentaNoCoincide` y los casos de las mesas no. Si pagó mientras
  tanto, no se anota fila. La fila y la entrega van en la misma transacción. Sin excepción, todo igual que hoy.
- **La v88.** `test/sync_tablas_v88_test.dart` (copia del de la v87), la migración, y `tool/verificar_migracion_v88_test.dart`
  (copia del de la v86, con la 87 y la 88) para correrlo sobre una copia de la base antes de publicar.
- **VENDER.** El botón sale solo con `debe`. Un PIN incorrecto no avanza. Uno correcto entrega y anota, y aparece la marca
  ámbar. Un cobro la pasa a verde. La marca y el paso del cobro tienen sus propios tests. Todo también a 360 de ancho.
- **Las pruebas de reglas siguen en verde:** `solo_modo_jefe_test`, `venta_entradas_no_toca_test`, `arneses_sin_base_test` y
  `borrados_de_otra_pc_test`. `tool/venta_entradas_prueba.dart` lleva la tabla nueva en memoria y una familia que debe.
- **Antes de cerrar:** roturas a propósito (`tool/roturas_excepcion.txt`), la suite por tandas, las capturas y el recorrido con
  el mouse en `tool/venta_entradas_prueba.dart`, con la huella de la base IGUAL antes y después.
- **Al cerrar:**
  - `docs/CONTEXTO_EXCEPCION_ENTRADAS_2026-12-02.md` con su "Para retomar en otro chat", `CLAUDE.md` y la memoria;
  - commit y push;
  - **no publicar**: el SQL va con su OK, cuando él diga;
  - hasta que todos los equipos la tengan, no usarla (una 6.9.10 ve la entrega normal, sin marca).
