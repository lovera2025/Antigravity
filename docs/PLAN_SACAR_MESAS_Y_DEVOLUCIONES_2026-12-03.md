# Sacar mesas y sillas, prolijo, con la devolución de lo pagado (y después la 6.9.13)

Plan acordado con el usuario el 3-dic-2026. **Sin programar**: lo primero es la maqueta y su OK. La entrada para retomar es "Para retomar en otro chat" de `docs/CONTEXTO_PLANO_EN_PAPEL_2026-12-03.md`.

## Contexto

El 3-dic a la mañana el usuario fue ajustando cómo sacar mesas sin dejar el salón desprolijo. A la tarde sumó lo que
más le preguntan las familias: **sacar una mesa adicional o sillas extra que ya pagaron**. Lo que decidió:
- **la plata se devuelve**;
- **sale de la caja donde entró, cada caja lo suyo**, no de la de hoy;
- **una caja ya cerrada queda como cerró**, con una línea más que dice lo devuelto.

Hoy no se puede hacer nada de esto:
- **Una familia de baja conserva su mesa** y ningún botón se la saca: todas las funciones de `CambiosDeMesa` la
  rechazan. En la nube hay 1 caso, en la fiesta del 7-dic.
- **Una adicional o un número de más** se sacan escribiendo a mano en "N° de mesa". Eso no deja renglón en HISTORIAL
  ("Cambios sin registro"), y el **−** de Mesa Extra baja una adicional aunque tenga número.
- **Lo pagado no se saca** (`puedeReducirCantidad`, `BajaDeAdicional`). Si se forzara, esa plata quedaría acreditada a
  lo demás: el saldo baja, las cuotas no avanzan y la mora sigue.
- **No existe la devolución.** Anular un cobro viejo lo saca de su caja y rehace la cuenta de la caja cerrada, que es
  lo que él no quiere.

El plano en papel (`c85e121`) ya está guardado y **sale junto con esto en la 6.9.13**.

## Parte A: LIBERAR SUS MESAS, para una familia de baja (en el PLANO)

- **La cuenta:** `CambiosDeMesa.liberarDeBaja` en `plano/services/cambios_de_mesa.dart`, porque `CambioDeMesas._`
  es privado.
  - Solo para una familia de baja que tiene mesas. Devuelve un `mover` con `despues = null`.
  - El `config` queda sin sus fijadas.
  - `motivoBaja = 'Dado de baja: se liberaron sus mesas'`.
- `CambiosDeMesa.deshacer` rechaza ese renglón con "si vuelve, se le da mesa con DAR MESA".
- **La pantalla:** `_liberarDeBaja` en `plano/plano_evento_screen.dart`.
  - Empieza con `_frenaSinModoJefe()` y va por `_cambiarMesas`. Lleva `motivoFijo`, `textoConfirmar: 'LIBERAR'`,
    `sinInternetNoSeHace` y `antesDeLeer: bajarParaLosLugares`.
  - `_cambiarMesas` suma el parámetro `conDeshacer = true`; acá va `false`.
- **El botón:** LIBERAR SUS MESAS, en la tarjeta de la familia de baja (`plano_evento_cuerpo.dart`, `_elegido()`).
  - Se arma como `_aConfirmarEnLaTarjeta`: sin modo jefe se ve apagado, con `kSoloEnModoJefe`.
  - `AccionesPlano` suma `onLiberarDeBaja`.
  - "sacásela en Editar alumno" pasa a "liberá sus mesas desde su tarjeta".

## Parte B: "Mesas y sillas del contrato", en Editar alumno

**Todo se hace en el momento, con su cartel**, como ANULAR del plano. Nada espera a GUARDAR, y después la ficha se
vuelve a abrir con lo nuevo. El cartel avisa: "lo otro que cambiaste y no guardaste se pierde: guardalo primero". Así
`_numeroMesaCtrl.text` sigue apareciendo una sola vez.

**La sección** (`eventos/widgets/modal_alumno_premium.dart`, solo al editar):
- Un renglón por mesa:
  - "Principal · mesa 10": no se saca;
  - "Adicional 1 · mesa 12 · pagada $70.000", con **SACAR Y DEVOLVER**;
  - "Adicional 2 · sin número · sin pagos", con **SACAR**;
  - "Número de más · 15", con **SACAR**.
- Un renglón para las sillas extra: "Sillas extra: 2 · pagadas $X", con **SACAR SILLAS** (cuántas) y la devolución
  si hay algo pagado.
- Sin modo jefe, los botones se ven apagados con `kSoloEnModoJefe`.
- **No se saca, y el renglón dice por qué:**
  - una mesa **fijada en el plano** ("se suelta desde el PLANO");
  - lo que **ya tiene compradas sus entradas con descuento**: las 8 de la mesa o las 2 de cada silla ("primero anulá
    esa venta en VENTAS"). Se mira con `LugaresDeLaFamilia`, sobre la ficha como quedaría, en `eventos/services`
    (la venta de entradas no puede leer pagos);
  - una mesa sin la que **no entrarían las sillas extra**;
  - si no se pudieron leer los pagos.
- **El −** de Mesa Extra y el de Sillas, si lo que bajan tiene número o pagos, mandan a esta sección ("sacala con
  SACAR…").

**Cuánto se devuelve y de qué caja** (cuenta pura, `SacarMesas`, en `eventos/services/sacar_mesas.dart`):
- **Lo que se devuelve es lo pagado de más.**
  - De la mesa: lo pagado de la última adicional, que es la que baja del contrato. Sale de la misma cuenta que
    reparte lo pagado entre las mesas.
  - De las sillas: lo pagado que pasa lo que cuestan las sillas que quedan.
  - Si se saca una mesa paga y queda otra sin pagar, esa plata ya paga la que queda y no se devuelve nada. El cartel lo
    explica.
- **De qué caja:** se recorren los cobros de esa clase (mesa o sillas), del más nuevo al más viejo, hasta juntar el
  monto. Cada pedazo va a **la caja de su cobro** (`sesion_caja_id`); un cobro viejo sin caja va "sin caja".
  - Ejemplo: entraron $35.000 el 10/10 y $35.000 el 10/11, y se devuelven $70.000. Sale un pedazo de $35.000 de
    cada caja.

**El cartel de SACAR Y DEVOLVER:**
- "Sacar la mesa 12 y devolver $70.000".
- La lista de cajas: "$35.000 de la caja del 10/10 (Maxi) · $35.000 de la del 10/11 (jefe)".
- Cómo se devuelve: **Efectivo · Transferencia**.
- El motivo, obligatorio, de 8 letras o más.

**Al confirmar** (adaptador `eventos/services/sacar_mesas_de_la_app.dart`; solo en modo jefe y con internet):
1. **Baja lo último de la otra PC:** `mesasDeOtraPcSinBajar` tiene que dar 0, y corre `bajarParaLosLugares()`.
   Vuelve a leer la ficha, los pagos, las fijadas y las ventas de entradas, y repite la cuenta. Si algo cambió, no
   guarda: "La ficha cambió en la otra PC: mirala de nuevo".
2. **Una sola transacción, todo o nada,** con un método nuevo, `ContratosRepository.sacarDelContrato(...)`:
   - si es una mesa con número: el N° de mesa sin ese número, con la principal primera, y su renglón en
     `mesas_movimientos` para el HISTORIAL;
   - **un renglón de pago en negativo por cada pedazo**, en **la caja de su cobro**:
     - `concepto` = `'Devolución Mesa Extra N'` o `'Devolución Sillas extra'`;
     - `fecha_pago` = la del cobro que devuelve: así Finanzas lo resta de aquel día y **la de hoy no cambia**;
     - `created_at` = ahora: con eso se sabe que vino después del cierre.
     - Los cobros viejos no se tocan;
   - **`devoluciones`**, una tabla nueva (v89; solo se agregan filas). Una fila por pedazo, con el mismo `acto`:
     quién, cuándo, la familia, qué (mesa o sillas), el número o la cantidad, el monto, el medio, la caja, el motivo,
     el id del cobro que devuelve y el id del renglón negativo. Ahí queda el motivo, y con eso se arman el papel y la
     línea de la caja;
   - la ficha con una adicional menos (la cuenta de `BajaDeAdicional`) o con las sillas de menos.
3. **Después:**
   - `recalcularProgresoContrato`;
   - `trasLosAlumnos`, para la puerta;
   - `lugaresVistos`: si después vuelve a agregarlo, va sin descuento;
   - con sillas, el reparto de sillas al día;
   - subir lo guardado;
   - el botón **IMPRIMIR EL COMPROBANTE**: nada se imprime solo.

**La caja de aquel momento** (pantalla, ticket y hoja A4 del cierre de cobros; `datos_cierre_sesion.dart`):
- **Si estaba cerrada** cuando se devolvió (el `created_at` del renglón es posterior a `cerrada_at`):
  - **lo que tenía que haber, lo contado y la diferencia quedan como cerró;**
  - suma la línea **"Devuelto el 03/12: $35.000 · Mesa adicional de APELLIDO · efectivo"**, también en el papel
    reimpreso.
  - Es el mismo camino que "Anulado después del cierre", pero sin rehacer la cuenta.
- **Si sigue abierta** (se cobró hoy y se devuelve hoy): va en un bloque **DEVOLUCIONES**, en rojo, y resta de lo que
  tiene que haber, porque la plata sale de ese cajón.
- "Lo cobrado" sigue siendo lo que entró. `esDelMismoCobro` nunca junta una devolución con un cobro.

**El papel:** "COMPROBANTE DE DEVOLUCIÓN", media A4, con la forma del recibo.
- Dice la familia, qué se sacó, el monto, de qué caja sale cada pedazo, el medio, el motivo, la fecha y quién lo
  hizo.
- Se vuelve a imprimir desde el Estado de cuenta.

**Que la devolución se lea bien en todos lados** (lo encontró la revisión del código). Un renglón negativo de esa
clase ya baja lo pagado, el saldo y la caja. Falta ajustar:
- `mesas_extra_utils.dart`:
  - `reconciliarDesdePagos` resta la devolución de su mesa N (hoy ignora lo negativo);
  - `maxMesaNumeradaEnPagos` no cuenta una mesa que quedó en cero. Si no, la cantidad vuelve a subir sola.
- **Estado de cuenta:**
  - el historial muestra el renglón "Devolución Mesa Extra 2 · −$35.000 · devuelto el 03/12", con REIMPRIMIR;
  - `enriquecerPagosHistorial` lo atiende antes de mirar si es de mesa o de la base.
- **La mora:** el concepto no lleva "cuota", "abono", "entrega" ni "completada", así la mora no lo toma por un pago
  de la base. `PagoAlumno.ultimo` no cuenta lo negativo.
- El recibo de un cobro no muestra devoluciones. El cumplimiento de cuotas se mira con un test.
- **La subida:** `devoluciones` va en la cola de subida y en `_tablasSinRevisarBorrados`, con el motivo (nunca se
  borra).
  - Su SQL, `supabase/migrations/<fecha>_devoluciones.sql`, lleva el disparador de `updated_at` y no lleva CHECK.
  - Antes de programar, se mira en la nube (solo lectura) que `pagos_contrato_alumno` no tenga un CHECK que frene lo
    negativo.

## Las reglas que vigilan esto (se cambian a propósito)

- `test/solo_modo_jefe_test.dart`:
  - `ContratosRepository.sacarDelContrato(` solo en el adaptador;
  - `sacarMesasProvider` solo en el diálogo y en el adaptador, y el diálogo lee `esRolJefeProvider` antes;
  - `BajaDeAdicional` se puede usar también desde `SacarMesas`;
  - las de LIBERAR: `_frenaSinModoJefe` antes del primer `await`, `conDeshacer: false` y solo en la pantalla del
    plano;
  - `_numeroMesaCtrl.text` sigue apareciendo una sola vez.
- Reglas nuevas:
  - el cierre de una caja cerrada no resta lo devuelto después;
  - ninguna suma de la caja lee una devolución como cobro.
- `test/mesas_extra_utils_test.dart` (640-647): "la cantidad no baja de lo numerado, salvo lo devuelto".
- Los textos de la baja en `test/plano_evento_cuerpo_test.dart` y `test/plano_de_la_fiesta_test.dart`.

## Orden de trabajo

1. **La maqueta antes de programar** (HTML interactivo, con varias pantallas). Espero su OK. Muestra:
   - la tarjeta de la familia de baja con LIBERAR;
   - Mesas y sillas del contrato;
   - el cartel de SACAR Y DEVOLVER con sus cajas;
   - el comprobante;
   - la caja cerrada con "Devuelto el…";
   - el Estado de cuenta.
2. En la nube, solo lectura: los CHECK de `pagos_contrato_alumno`.
3. Parte A: la cuenta, la pantalla, la tarjeta y sus tests.
4. Parte B, en este orden:
   - `SacarMesas` (mesas, sillas, los pedazos por caja) y sus tests;
   - `sacarDelContrato` contra SQLite de verdad;
   - los arreglos de lectura: mesas, cierre de caja, Estado de cuenta y mora;
   - la migración v89, probada sobre una copia de la base real (de la 88 a la 89);
   - el adaptador, el diálogo y el papel.
5. Las reglas de los tests guardianes y las roturas a propósito (`tool/roturas_sacar_mesas.txt`).
6. Las ventanas de prueba: `tool/plano_prueba.dart` con una familia de baja, más una muestra de Editar alumno, una del
   cierre de una caja cerrada y una del papel.
7. **Simulacro sobre una copia de la base** (`tool/simulacro_sacar_mesas_test.dart`; lleva nombres, así que va a
   `build/`):
   - por cada familia con adicional o sillas: cuánto se le devolvería, de qué cajas y si algo la frena;
   - devolviendo en la copia: **ninguna mora cambia** (con el comparador de la mora), el saldo da igual que los pagos,
     **ninguna caja cerrada cambia lo que tenía que haber** y la de hoy no se mueve.

## Verificación

- La suite entera por tandas y las roturas.
- Una revisión independiente: esto toca la caja, Finanzas y la cuenta de cada familia.
- El recorrido con el mouse, con la huella de la base antes y después.
- Le mando las capturas antes de publicar.

## Después: publicar la 6.9.13, con él

- Va todo junto: el plano en papel, LIBERAR, SACAR y las devoluciones.
- **Lleva SQL** (`devoluciones`): se corre antes de instalar, con su OK y los conteos iguales.
- Las PCs van de la v88 a la v89.
- La foto de la mora "antes" y "después".
- **No usar SACAR, las devoluciones ni LIBERAR hasta que todas las PCs tengan la 6.9.13**: una 6.9.12 leería la
  devolución como un cobro raro.

## Para preguntarle en el camino (no frena el plan)

- En una familia de Rotonda la ficha pasó de "26, 41" a "41": se fue la principal. ¿Fue a propósito?
- La familia de baja con mesa en la fiesta del 7-dic: con la versión instalada, ¿LIBERAR?

---

## Lo que ya se sabe del código (3-dic, para no buscarlo de nuevo)

Los números de línea son del commit `c85e121`; pueden correrse.

**El plano (Parte A)**
- `CambioDeMesas._` (`plano/services/cambios_de_mesa.dart:56`) es privado: el renglón de un cambio solo lo arman las
  funciones de `CambiosDeMesa` (`soltarUna` en 945, `deshacer` en 1104, …). Por eso `liberarDeBaja` va ahí adentro.
- `plano/widgets/plano_evento_cuerpo.dart`:
  - **línea 1374**: `if (alumno.esBajaTemporal) return const [];`: a una familia de baja no se le arma ningún botón
    (ni Cambiar ni Mover). Ahí va LIBERAR SUS MESAS;
  - `_elegido()` (2358) arma la tarjeta de la familia. Con la baja dice "Está de baja y conserva su mesa… Si no
    vuelve, sacásela en Editar alumno." (2378);
  - `_aConfirmarEnLaTarjeta` (2496) es el modelo del botón: apagado con `kSoloEnModoJefe` sin modo jefe;
  - `class AccionesPlano` (49): ahí se suma `onLiberarDeBaja`.
- El mismo texto de la baja está en `plano/services/plano_de_la_fiesta.dart:388` (el aviso del plano: "si no vuelve,
  sacásela en Editar alumno").
- `plano/plano_evento_screen.dart`:
  - `_frenaSinModoJefe()` en 353;
  - `_cambiarMesas` en 1163, con `motivoFijo`, `textoConfirmar`, `sinInternetNoSeHace` y `antesDeLeer`; empieza con
    la llave (1190) y es el único guardado de mesas del plano;
  - `_anularAConfirmar` en 1440 es el modelo de LIBERAR: llave antes del primer `await`, `_cambiarMesas` con
    `motivoFijo`, `textoConfirmar: 'ANULAR'`, `sinInternetNoSeHace` y
    `antesDeLeer: () async { if (!await motor.bajarParaLosLugares()) return sinInternet; … }`.

**Editar alumno (Parte B)**
- El diálogo es `ModalAlumnoPremium` (`eventos/widgets/modal_alumno_premium.dart:155`). Guarda en `_submit` (417),
  que lee el casillero del número una sola vez (472: `escrito: _numeroMesaCtrl.text`, por `numeroMesaParaGuardar`)
  y frena con `puedeReducirCantidad` (500).
- El **−** de Mesa Extra (≈1050-1090): primero mira si entran las sillas extra con una mesa menos, después
  `puedeReducirCantidad(prev, next)` ("Esa mesa ya tiene pagos — no se puede quitar."), y baja `_mesasExtraCant`
  **aunque esa adicional tenga número de mesa**.
- `MesasExtraUtils.puedeReducirCantidad` (`eventos/services/mesas_extra_utils.dart:987`): no deja bajar si alguna
  mesa con `n` mayor a la cantidad nueva tiene `pagado > 0.01`.
- `BajaDeAdicional` (`eventos/services/edicion_de_alumno.dart:146`): baja **la última** adicional (lo pagado se
  reparte de la primera a la última), recalcula `mesaExtraPrecio`, el total pactado y el saldo; frena con pagos, con
  sillas que no entrarían y si el saldo quedaría negativo. Hoy la usa solo `_anularAConfirmar`.
- `AdicionalesDeLaFamilia` (`eventos/services/adicional_a_confirmar.dart:65`): reparte lo pagado de las mesas de la
  primera adicional a la última, desde los pagos (sin pagos, null: no marca nada). Es la cuenta para saber cuánto
  tiene pagado cada adicional.
- `guardarEdicionDeAlumno` es el único camino para escribir la ficha (lo usan Editar alumno y ANULAR); recalcula el
  progreso y reconcilia las mesas.

**La caja**
- `cargarDatosCierreSesion` (`cierre_caja/services/datos_cierre_sesion.dart:68`) carga los movimientos de las
  sesiones; lo llaman la pantalla del cierre, el diálogo de cerrar caja, el provider del cierre y los papeles.
- `anuladoDespuesDelCierre` (`cierre_caja/services/aviso_cambios_caja.dart:80`): suma lo anulado después de que la
  sesión cerró (`fecha_anulacion` posterior al cierre) para explicar la diferencia sin tocar el arqueo. La línea
  "Anulado después del cierre" está en `cierre_caja_screen.dart:1168`. "Devuelto el…" va por el mismo camino.
- `anularPagosConMotivo` (`mi_empresa/repositories/finanzas_repository.dart:924`): marca `anulado`, motivo y fecha
  (nada se borra) y recalcula la mora; el cobro sale de su caja. **No sirve para devolver**: él no quiere que una caja
  cerrada cambie.
- `esDelMismoCobro` (`cierre_caja/services/cobro_agrupado.dart:25`) junta los renglones de un mismo cobro (recibo
  reimpreso, Finanzas): una devolución nunca tiene que caer ahí.

**Los pagos**
- **`line_kind` no viaja a la nube**: `_cleanForRemote` lo saca (`core/services/sync_engine.dart:3229`). No sirve
  para marcar una devolución: la marca va en el `concepto` y en la tabla `devoluciones`.
- **Lo que rompe hoy un renglón negativo** de mesa o de sillas:
  - `reconciliarDesdePagos` (`mesas_extra_utils.dart:787`) salta todo lo que tenga `gross <= 0.001`: la devolución
    no le resta nada a su mesa;
  - `maxMesaNumeradaEnPagos` (336) cuenta el número de la mesa aunque haya quedado en cero: la cantidad de mesas
    vuelve a subir sola;
  - `PagoAlumno.desdePagos` (`eventos/services/pago_para_sorteo.dart:32`) toma como `ultimo` cualquier renglón de
    base, mesa o sillas por su `created_at`: una devolución de hoy contaría como "pagó después del sorteo" (y la
    mesa nueva sola mira eso). Tiene que saltear lo negativo;
  - `enriquecerPagosHistorial` (`eventos/services/concepto_pago_display.dart:263`) lo leería como un pago de mesa;
  - la mora y el cobro miran palabras del concepto (`cobro_abono_acumulado.dart`, `mora_tracked_origen.dart`,
    `mora_tracked_recovery.dart`, `cobro_agrupado.dart`, `finanzas_provider.dart`): el concepto de la devolución no
    lleva "cuota", "abono", "entrega" ni "completada".

**Las reglas de los tests guardianes (como están hoy)**
- `test/solo_modo_jefe_test.dart`:
  - "Editar alumno: el número de mesa escrito a mano pasa por la llave" (254): `_numeroMesaCtrl.text` aparece **una
    sola vez**, dentro de `numeroMesaParaGuardar(esJefe: ref.read(esRolJefeProvider), …)`;
  - "el plano: …" (70): las funciones del plano que guardan son exactamente `_guardar`, `_cambiarConfig` y
    `_cambiarMesas`;
  - "nadie más guarda el salón" (278): `asignarNumerosMesa(` solo en la fiesta, el plano, `contratos_repository.dart`
    y la mesa nueva sola; `MesasMovimientosRepository.registrarEn(` solo en `contratos_repository.dart`;
  - "la mesa adicional a confirmar" (968): `_cobrarAConfirmar` y `_anularAConfirmar` con la llave antes del primer
    `await`; `CambiosDeMesa.soltarUna(` y `BajaDeAdicional.de(` **solo en la pantalla del plano**;
    `guardarEdicionDeAlumno(` solo en `edicion_de_alumno.dart`, el diálogo (una vez) y el plano (una vez); el diálogo
    no llama a `repo.actualizarContrato(`; en `lib/features/recepcion` no aparecen `AConfirmar(alumnoId`,
    `BajaDeAdicional` ni `soltarUna(`.
  - Lo que cambia a propósito: `BajaDeAdicional` también desde `SacarMesas`; `sacarDelContrato(` solo en el
    adaptador; `sacarMesasProvider` solo en el diálogo y el adaptador; las reglas de LIBERAR.
- `test/puerta_sigue_al_salon_test.dart`: toda función que llame a `asignarNumerosMesa(` tiene que llamar después a
  `ref.read(puertaAlDiaProvider).trasElSalon(` dentro de la misma función. En el plano, la única es `_cambiarMesas`;
  en la fiesta, `_ejecutarSorteo`, `_ejecutarSorteoConPlano`, `_deshacerSorteoMesas`, `_restaurarSorteoAnterior` y
  `_darMesa`. **Si `sacarDelContrato` escribe el número de mesa, la puerta tiene que quedar al día en el adaptador**
  (con `trasLosAlumnos`, que no vacía la lista) y la regla se ajusta a propósito.
