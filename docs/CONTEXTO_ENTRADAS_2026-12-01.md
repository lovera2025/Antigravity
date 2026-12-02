# Venta de entradas: el número repetido no frena, REVISAR Y CORREGIR, el aviso una vez y cerrar caja por sesión (1-dic-2026)

**SIN PUBLICAR.** El usuario dijo: "no publiques hasta que yo diga; hay muchos cambios que realizar después de
este, los iremos juntando para publicar todo junto". La versión no tiene número todavía (la publicada es la 6.9.10).

## Para retomar en otro chat

**LO ÚLTIMO (2-dic, 0:10 hs; el chat se cortó por el tope de uso):** de "Lo que falta", **hechos los puntos 1, 2, 4
y 5** (commits `1a12afa` y `01a7f91`):
- **1. El editor en el celular, arreglado:** cada opción de los dos desplegables en dos renglones (`_opcion`: arriba
  la venta o "Bonificados"/"Anticipadas" con "← sugerida", abajo chico la fecha y cuántas, o "Uno solo, para todas las
  fiestas"/"De <fiesta>"; `itemHeight: null` **e `isDense: false`**, sin eso el botón mide un renglón y se desborda),
  el motivo hasta 3 renglones y la ventana casi de borde a borde en un celular. `nombreDelTalonario` ya no existe:
  `tituloDelTalonario` y `detalleDelTalonario`. Prueba nueva a 360 y 400 de ancho; roturas 37 a 40 (40 de 40).
- **2. Las 15 capturas, rehechas y MANDADAS al usuario** (2-dic, 0:00). **No contestó todavía.**
- **4. El recorrido con el mouse, HECHO** en `tool/venta_entradas_prueba.dart`, que ahora trae **el caso de
  diciembre** (`conElCasoDeDiciembre`; está explicado en su cabecera): dos fiestas para Carla (PUERTO VIEJO y ROTONDA),
  CHAJÁ con "13 al 20" mal anotado y el hueco 114 al 121 de bonificados entre dos ventas de ROTONDA. Recorrido: el 13
  avisa en rojo, TENGO EL PAPEL: VENDER IGUAL, el jefe ve "1 número para revisar", la sugerencia, GUARDAR, EDITAR,
  VOLVER A LO ANOTADO; ROTONDA abre la caja sola; CERRAR CAJA desde el inicio con las dos fiestas ($ 33.000, faltan
  $ 500); el jefe las ve cerradas en Cierre de caja → ENTRADAS; y el aviso no vuelve a salir. **Todo anduvo.** La
  huella de la base, antes y después: IGUAL. El mismo recorrido está en 4 pruebas
  (`test/venta_entradas_prueba_test.dart`, grupo "el caso de diciembre").
- **5. Las tres roturas viejas, al día** (23, 64 y 66 de `roturas_6.9.3.txt`). La 23 mostró un hueco: nadie vigilaba
  que ENTRADAS del cierre mostrara la caja de entregas; ahora `test/cierre_por_sector_test.dart` lo mira.

**Lo que quedó sin hacer el 2-dic:** **la suite entera no se volvió a correr** después de estos cambios (sí las
pruebas de cada archivo tocado y `flutter analyze`); **no se subió a GitHub** (falta `git push`); y la hoja del cierre
que salió en el recorrido (`build/venta_entradas_prueba/000708_carla_Cierre_entradas_…pdf`) no se llegó a mirar
(`tool/pdf_a_png.ps1` falló con ruta relativa: pasarle la ruta entera). Visto y sin tocar: en Cierre de caja, el
título "CIERRE DE CAJA" queda encima de lo que se desliza. **Siguen los puntos 3 (preguntarle por el papel único de
la sesión y por los bloques en cero), 6 y 7.**

**Dónde estamos (1-dic, a la noche):** **las 4 etapas de código están hechas, probadas y guardadas en la rama**
(subidas). La suite entera pasó (**7.452 pruebas, 0 fallas**) y las roturas a propósito también (**36 de 36** de lo
nuevo, y las 17 de los talonarios). Las capturas están sacadas pero **el usuario todavía no las vio**: al mirarlas
apareció un defecto en el celular (el punto 1 de abajo), y ahí se cortó el chat.

| Etapa | Qué | Estado | Commit |
|---|---|---|---|
| 1 | Un número que figura en otra venta **no frena** la venta | Hecha y probada | `e70c6ab` |
| 2 | **REVISAR Y CORREGIR**, del jefe (tabla nueva v87) | Hecha y probada | `8f6795c` |
| 3 | **CERRAR CAJA afuera de las fiestas, por sesión** (solo quien vende) | Hecha y probada | `578410b`, `e6b4ce5` |
| 4 | El aviso de "agregaron después" **una sola vez** | Hecha y probada | `64849cc` |
| 5 | Suite entera y roturas | Hechas | — |
| 6 | Capturas para el usuario, y el recorrido con el mouse | **Falta** | — |

**El plan aprobado** está en
`C:\Users\lover\.claude\plans\en-ventas-de-entradas-tender-moore-of-883dc6d9-adb2-421c-8384-a903555a31a5.md`
(la etapa 3 salió más chica que en el plan: ver "Etapa 3", abajo).

**Lo que falta, en orden:**
1. **Arreglar el editor en el celular** (lo único que quedó a medio hacer; no se tocó código todavía). En
   `widgets/corregir_numeros_dialog.dart`, a 360-400 px de ancho los dos desplegables se cortan ("CEIBO, MARCOS ·
   30/11/2…", "Bonificados (uno solo, par…": no se llega a leer "← sugerida") y el motivo también. Arreglo pensado:
   cada opción en **dos renglones** (arriba el nombre y "← sugerida"; abajo, chico, la fecha y cuántas entradas; para
   el talonario, arriba "Bonificados" / "Anticipadas" y abajo "Uno solo, para todas las fiestas" / "De <fiesta>"), con
   `itemHeight: null` en el `DropdownButtonFormField`, y el motivo con `maxLines: 3`. **Cambian dos textos que mira
   `test/numeros_para_revisar_test.dart`** ("Bonificados (uno solo, para todas las fiestas)" y "← sugerida").
2. **Volver a sacar las capturas y mandárselas**: `flutter test tool/entradas_dic_muestra_test.dart
   --dart-define=salida=<carpeta>` (15 imágenes, PC y celular; hoy están en `build/capturas_entradas_dic/`, fuera de
   git). Las demás se ven bien: VENDER con el aviso rojo y la ventana "TENGO EL PAPEL", VENTAS con "3 números para
   revisar", REVISAR Y CORREGIR, el inicio con CERRAR CAJA, el cierre de la sesión y el aviso con NUEVO. Un detalle para
   pensar: en el cierre de la sesión cada fiesta muestra sus cuatro bloques aunque estén en cero (es el
   `ResumenDelCierre` de siempre) y con varias fiestas queda largo.
3. **Preguntarle por el papel de la sesión**: hoy, cerrada la sesión de varias fiestas, **cada fiesta tiene su hoja
   del cierre** (la de siempre, con su botón) y la pantalla dice el total. El plan decía "un solo papel A4 con el total
   y un bloque por fiesta": no se hizo (hay que rehacer `CierreCajaEntradasPdf.armar`, que es por caja). Y en **Cierre
   de caja → ENTRADAS** (el del jefe) las cajas de una sesión se siguen viendo **una por fiesta**, sin agrupar.
4. **El recorrido con el mouse** en la ventana de prueba (`tool/venta_entradas_prueba.dart`): precargar el caso del
   13 y una bonificada vendida en otra fiesta, y recorrer: vender con VENDER IGUAL, REVISAR Y CORREGIR desde el jefe,
   EDITAR, Carla vende en dos fiestas y cierra desde el inicio, el aviso una vez. `python -I
   tool/huella_de_la_base.py` antes y después. **La ventana de prueba no se tocó para esto** (solo se le sumaron las
   correcciones y el cierre de la sesión a `EntradasDeUnEquipo`).
5. **Tres roturas viejas de `tool/roturas_6.9.3.txt` ya no encuentran su renglón** (los casos 23, 64 y 66: vienen de
   la 6.9.10, no de esto). Se ve con el chequeo de los renglones; conviene actualizarlas.
6. **Antes de publicar** (cuando él diga): la migración **v87 sobre una copia de la base real**
   (`tool/verificar_migracion_v87_test.dart`, no existe: copiar el de la v86), **correr el SQL**
   `supabase/migrations/20261201120000_entradas_correcciones.sql` con su OK, la foto de la mora antes y después.
7. Con la versión instalada: **el jefe corrige con REVISAR Y CORREGIR lo mal cargado de verdad** (ver "El caso").
   **Hasta entonces, en las PCs (6.9.10) el 13 de esa fiesta sigue frenado.**

**No se hizo y estaba en el plan:** el renglón "N números para revisar" en ENTRADAS de la fiesta
(`RetiroEntradasScreen`): hoy el aviso está solo en VENTAS; y el CERRAR CAJA del jefe, que **él no quiso** (ver
"Etapa 3").

## El caso (lo que pasó de verdad)

El 1-dic no se pudo vender la anticipada **13** de una fiesta a alguien de afuera: VENDER decía que ya se le había dado
a una familia. Mirando la nube (solo lectura):
- el 30-nov una familia compró **9 entradas sin descuento** y quedó anotado "13 al 21" de las anticipadas, que era **el
  número propuesto**. En el talonario de bonificados **faltan justo 9 números (114 al 122) a esa hora**: el papel salió
  de ahí;
- lo mismo con otra familia sin descuento el 1-dic: 6 entradas anotadas 38 al 43, y en bonificados faltan 275 al 280;
- en otra fiesta, 14 bonificadas quedaron anotadas 227 al 240 (el propuesto por su caja) cuando el talonario iba por
  el 237: **el de bonificados es un solo talonario para todas las fiestas** y el programa lo controlaba fiesta por
  fiesta.

**Los nombres de esas ventas no van al repositorio.** El usuario no estaba vendiendo y no sabe qué papel se entregó:
por eso el programa **sugiere y no corrige solo**.

**Los talonarios, confirmados por el usuario (1-dic):**
- **anticipadas: un talonario por fiesta** (son 9 fiestas), para la gente de afuera, lo dado para rendir **y lo sin
  descuento de una familia** ("cuando una familia compra sin descuento son las anticipadas mismas, de esa
  institución");
- **bonificados: uno solo para todas las fiestas**, solo para lo con descuento (lo que la familia tenía antes del
  sorteo);
- las pulseras (egresado y acompañantes), sin número; las generales de la mesa principal (botón ENTREGAR), aparte.

## Etapa 1 — el número repetido no frena (hecha)

- En VENDER, un número que figura en **otra venta** del mismo talonario **avisa en rojo** (`vender_repetido`,
  `vender_bon_repetido`) y, al cobrar, pregunta: **"TENGO EL PAPEL: VENDER IGUAL" · "CAMBIAR EL NÚMERO"**
  (`widgets/numero_repetido_dialog.dart`). Aceptado, se guarda y los dos quedan para revisar.
- **Sigue frenando**: número vacío, cantidad que no coincide y lo que alguien tiene **para rendir**.
- `PedidoDeEntradas`: `ocupados` y `ocupadosBonificada` **avisan**; `reservados` (para rendir) **frena**;
  `repetidos`, `firmaDeLosRepetidos`, `repetidosSinAceptar`, `conRepetidosAceptados`. **Segunda llave:** `venta()` y
  `guardarEn` tiran si hay un repetido sin aceptar. La aceptación va por firma: cambiar un número la deja sin efecto.
- **`NumerosDeEntradas.error`, `ocupadosAlVender` y `RetiroEntradas.errorTramos` no se tocaron**: los usan PARA RENDIR
  y la entrega sin cargo, con sus palabras de siempre ("ya se le dio a").
- **Bonificados entre todas las fiestas:** VENDER lee `ventasDeTodasLasFiestas` / `anulacionesDeTodasLasFiestas`
  (nuevos en el repositorio) de la temporada (`TemporadaDeEntradas`: el año calendario de Argentina), y
  `nombresDeLasFiestasProvider` para decir "…, en ROTONDA". El número propuesto de la bonificada es
  `siguienteDeLaBonificada`: **el que sigue a la venta más nueva, de cualquier fiesta** (no el número más alto: uno
  mal escrito arruinaría la propuesta). El de las anticipadas sigue por caja.
- **Los títulos nombran el talonario de papel:** "Talonario de ANTICIPADAS de <fiesta>" y "Talonario de BONIFICADOS
  (uno solo, para todas las fiestas)"; y con una familia sin descuento, la línea `vender_sin_descuento_talonario`.
- **Toda prueba que monte una pantalla de entradas tiene reemplazado `nombresDeLasFiestasProvider`** (lo hace
  `EntradasEnMemoria.reemplazos`): si no, abriría la base.

## Etapa 2 — REVISAR Y CORREGIR (hecha)

Maqueta aprobada: `docs/maqueta_revisar_y_corregir_2026-12-01.html` ("me gusta, pero que pueda seguir cambiando con
editar por las dudas": por eso EDITAR y VOLVER A LO ANOTADO).

- **Cómo se llega:** VENTAS de la fiesta → el aviso rojo "N números para revisar · REVISAR Y CORREGIR"
  (`ventas_para_revisar`), y en cada venta **CORREGIR NÚMEROS** (o **EDITAR NÚMEROS** si ya se corrigió). Solo en modo
  jefe; sin él se ve apagado, con el motivo.
- **La pantalla** (`widgets/numeros_para_revisar_screen.dart`): un caso por número que está en dos ventas, con la
  sugerencia; las ventas "para mirar" (ESTÁ BIEN ASÍ · VER Y CORREGIR); "Ya revisadas", con EDITAR; y **los números que
  nadie tiene anotados**, por talonario.
- **El editor** (`widgets/corregir_numeros_dialog.dart`, `pedirCorreccionDeNumeros`): el desplegable **¿Cuál
  corrijo?**, el de **¿De qué talonario salió el papel?**, los números (viene escrita la sugerencia, con su porqué), el
  motivo, y VOLVER A LO ANOTADO AL VENDER si ya estaba corregida. **La ventana no guarda**: devuelve lo elegido y guarda
  la pantalla, con `_frenaSinModoJefe()` antes y después.
- **La sugerencia** (`cuentas/sugerencia_de_numeros.dart`, `RevisionDeNumeros`, pura): el **hueco justo** (en un
  talonario faltan exactamente las que lleva esa venta, y lo de los dos lados es de antes y de después de su hora), la
  **corrida** (pisa a una venta anterior y, empezando en el que sigue, cierra justo con la siguiente), "está bien como
  está" si no está repetida, y "sin pista: mirá el talón". De las dos del caso, la de la pista más firme; a igualdad, la
  más vieja. `test/sugerencia_de_numeros_test.dart` tiene los tres casos reales, con nombres inventados.
- **Los datos:** tabla nueva **`entradas_correcciones` (v87)**. **La venta no se toca** (`entradas_ventas` nunca se
  edita): la corrección es otra fila (`CorreccionEntradas`), con un renglón por cada renglón de la venta (talonario y
  números) y motivo; **vale la última**; una fila sin renglones (`CorreccionEntradas.vuelta`) vuelve a lo anotado al
  vender. **Solo se agregan filas.** No toca la plata ni la caja.
- **El repositorio pone la corrección en cada venta al leerla** (`VentaEntradas.correccion`, que `toMap` no escribe), y
  **`NumerosDeEntradas.deLaVenta` sigue siendo la única cuenta**: con corrección, valen sus números **y su talonario**
  (el papel de una suelta pudo salir del de bonificados). Para lo demás: `todosDeLaVenta`, `delRenglon`,
  `talonarioDelRenglon`, `anotadosAlVender`, `estaCorregida`. **Nada lee `venta.numeros` a mano.**
- Una corrección que deja todo igual es un "revisado: está bien" (`estaCorregida` da false): la venta se lee y se
  imprime como siempre, sin "(corregido)".
- **El SQL de la nube, SIN CORRER:** `supabase/migrations/20261201120000_entradas_correcciones.sql` (tabla, índices,
  RLS y disparadores; solo agrega). **Va antes de instalar la versión.** La tabla está en `tablasDeLaPuerta`: sin el
  SQL, "Lista para trabajar sin internet" no queda lista.
- **La base del equipo va por la v87: no correr la app desde esta carpeta contra la base de verdad.**
- Un equipo con la 6.9.10 no conoce la tabla: sigue leyendo los números de antes (y frenando el repetido).

## Etapa 4 — el aviso una sola vez (hecha)

- Al entrar a VENDER, el aviso de quienes agregaron después del sorteo **sale solo si hay algo que esa persona no vio
  todavía en ese equipo**. ENTENDIDO lo anota (`entradas/services/agregaron_vistos.dart`, `AgregaronVistos`, en las
  preferencias del equipo; clave por **fiesta y persona**; nunca tira).
- Vuelve a salir con una familia nueva, una ya avisada que agregó **más** mesas o sillas, o un sorteo nuevo
  (`AgregaronDespues.nuevasContra`; **no mira las entradas**, que cambian sin que la familia agregue nada). Las nuevas
  van primero y marcadas **NUEVO** (si son todas, sin marca).
- **VER lo abre siempre.** Si se cierra el programa sin poner ENTENDIDO, a la próxima vuelve a salir.

## Etapa 3 — CERRAR CAJA afuera de las fiestas, por sesión (hecha)

Pedido: "un botón afuera de las fiestas que englobe todo lo vendido en esa sesión; abre a la mañana, vende y cierra al
mediodía, después abre a la tarde y cierra a la noche, como pasa en cobros".

**Es solo para quien vende. La caja del jefe queda como estaba** (decisión del usuario, 1-dic, al preguntarle si le
ponía el botón en Cierre de caja → ENTRADAS: "solo para quien vende; el jefe… se cierra a las 00:00 automático, ese me
gusta como está actualmente"): una caja por fiesta, VENDER le pregunta el cambio en cada una, su candado cierra la de
esa fiesta, y se cierra sola a la medianoche.

- **La sesión** = todas las cajas **abiertas** de esa persona en **este equipo**, de cualquier fiesta
  (`EntradasDeLaCaja.cajasAbiertasDeEsteEquipo`, `sesionAbiertaDeEntradasProvider`). Por debajo siguen las filas por
  fiesta de `entradas_cajas`: **sin columnas ni tablas nuevas**, y una 6.9.10 las sigue leyendo, cada una coherente.
- **El botón:** arriba de la lista de fiestas (`EntradasHomeScreen`, tarjeta `entradas_sesion`): "Caja abierta desde
  las HH:MM", en cuántas fiestas, y **CERRAR CAJA**. El candado de VENDER abre el mismo cierre.
- **`cerrarLaCajaDeEntradas`** (`widgets/cerrar_sesion_entradas_screen.dart`) decide: con la caja en **una sola
  fiesta**, el cierre de siempre (`CerrarCajaEntradasScreen`, idéntico, con su hoja que se abre sola); con **varias**,
  `CerrarSesionEntradasScreen`: lo de cada fiesta y el total, **un** "en el cajón tiene que haber", lo contado opcional
  una sola vez y la nota. Cerrada, **cada fiesta tiene su hoja** (IMPRIMIR EL CIERRE; ninguna se abre sola).
- **`cerrarSesion`** cierra todas en **una transacción y con la misma hora** (así se reconoce la sesión), y reparte lo
  contado (`SesionDeEntradas.repartir`): a cada caja lo suyo, **lo que sobra entero a la primera, lo que falta en
  cascada** (ninguna con lo contado en negativo). Siempre: suma de contado = lo contado; contado − diferencia = lo
  esperado de cada caja (`CierreDeEntradas.esperadoAlCerrar` sigue bien). La nota va en todas. **Solo cajas de este
  equipo** (filtra por `deviceId`, no alcanza con que la fila esté en la base).
- **El cambio, una vez por sesión:** con una caja abierta **hoy** en otra fiesta, al entrar a VENDER la de esta se abre
  sola con cambio 0 (`SesionDeEntradas.hayUnaDeHoy`, en `_pedirCaja`; avisa con un cartelito). **La caja de la noche de
  una fiesta de ayer no cuenta**: a la mañana siguiente pregunta el cambio.
- `avisarQueCambioLaVenta` invalida también la sesión; al cerrar se llama una vez por cada fiesta.
- **Cuidados que siguen valiendo:** `entradas_home_screen.dart` no puede tener la cadena `cierre_caja`
  (`test/modo_entradas_cerrado_test.dart` lo lee crudo); `test/solo_modo_jefe_test.dart` ya tiene sumados `cerrarSesion`
  y `_pedirCaja` a la regla del permiso de vender; el equipo de la ventana de prueba (`EntradasDeUnEquipo`) sube una
  fila por caja.

## Lo probado

Corridos y en verde, juntos: `talonarios_de_entradas`, `entradas_numeros`, `para_rendir`, `para_rendir_pantalla`,
`para_rendir_en_los_dobles`, `entradas_cuentas`, `lugares_pagos`, `entradas_repositorio`,
`vender_entradas_pantalla`, `venta_entradas_prueba`, `ventas_de_entradas`, `historial_de_entradas`,
`cierre_por_bloques`, `cierre_de_entradas`, `retiro_entradas_screen`, `entrada_operador`, `solo_modo_jefe`,
`arneses_sin_base`, `venta_entradas_no_toca`, `borrados_de_otra_pc`, `sync_tablas_v80/v82/v86`, y los nuevos
`sugerencia_de_numeros`, `entradas_correcciones`, `sync_tablas_v87`, `numeros_para_revisar`, `agregaron_vistos`,
`sesiones_de_entradas` (el reparto y los tres repositorios) y `cerrar_sesion_entradas` (la pantalla, el inicio, VENDER
y el jefe). Con la etapa 3: `cerrar_caja_entradas`, `caja_abierta_de_una_fiesta_pasada`, `retomar_la_caja`,
`modo_entradas_cerrado`.

**La suite entera:** `bash tool/suite_por_tandas.sh` → **7.452 pruebas, 0 fallas** (1-dic, con las cuatro etapas).
**Las roturas a propósito:** `tool/roturas_entradas_dic.txt`, **36 de 36** atrapadas; `tool/roturas_talonarios.txt`,
17 de 17 (se actualizaron dos renglones que cambiaron, y uno de `roturas_6.9.3.txt`).

**Lo que NO se probó:**
- **con el mouse**, en la ventana de prueba, y en un celular de verdad;
- **la migración v87 sobre una copia de la base real**;
- **el SQL en la nube** (no se corrió);
- dos equipos corrigiendo la misma venta a la vez (vale la última por hora; si coinciden, por id);
- el papel del comprobante reimpreso de una venta corregida (dice lo corregido por `legibleDeLaVenta`; no se miró el
  PDF).
