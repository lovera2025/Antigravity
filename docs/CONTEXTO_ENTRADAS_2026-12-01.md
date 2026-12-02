# Venta de entradas: el número repetido no frena, REVISAR Y CORREGIR, el aviso una vez y cerrar caja por sesión (1-dic-2026)

**SIN PUBLICAR.** El usuario dijo: "no publiques hasta que yo diga; hay muchos cambios que realizar después de
este, los iremos juntando para publicar todo junto". La versión no tiene número todavía (la publicada es la 6.9.10).

## Para retomar en otro chat

**Dónde estamos (2-dic-2026, a la tarde):** **todo lo de esta tanda está programado, probado y guardado en la rama
(subido). SIN PUBLICAR**: sale junto con lo que venga, cuando el usuario diga. La suite entera pasó
(**7.469 pruebas, 0 fallas**) y las roturas a propósito también (**46 de 46** de lo nuevo). El recorrido con el mouse está hecho
y las capturas, mandadas.

| Etapa | Qué | Estado | Commit |
|---|---|---|---|
| 1 | Un número que figura en otra venta **no frena** la venta | Hecha y probada | `e70c6ab` |
| 2 | **REVISAR Y CORREGIR**, del jefe (tabla nueva v87) | Hecha y probada | `8f6795c` |
| 3 | **CERRAR CAJA afuera de las fiestas, por sesión** (solo quien vende) | Hecha y probada | `578410b`, `e6b4ce5` |
| 4 | El aviso de "agregaron después" **una sola vez** | Hecha y probada | `64849cc` |
| 5 | Suite entera y roturas | Hechas (1 y 2-dic) | — |
| 6 | El editor en el celular, las capturas y el recorrido con el mouse | Hechos (2-dic) | `1a12afa`, `01a7f91` |
| 7 | **El papel único del cierre de la sesión** | Hecho y probado (2-dic) | el de este contexto |

**El plan aprobado** está en
`C:\Users\lover\.claude\plans\en-ventas-de-entradas-tender-moore-of-883dc6d9-adb2-421c-8384-a903555a31a5.md`
(la etapa 3 salió más chica que en el plan: ver "Etapa 3", abajo).

**Lo que falta, en orden:**
1. **Que el usuario diga qué le parecen las capturas.** Se le mandaron el 2-dic las 15 de las pantallas (con el
   editor ya arreglado en el celular), y después la muestra del papel de la sesión y la caja cerrada con su botón.
   Lo único que contestó fue **"sí" al papel único de la sesión** (hecho). Están en `build/capturas_entradas_dic/`
   (fuera de git); se rehacen con `flutter test tool/entradas_dic_muestra_test.dart --dart-define=salida=<carpeta>`
   (15 imágenes y `Dic_13_papel_de_la_sesion.pdf`; a imagen, con `tool/pdf_a_png.ps1` **y la ruta entera**: con una
   relativa falla).
2. **Antes de publicar** (cuando él diga): la migración **v87 sobre una copia de la base real**
   (`tool/verificar_migracion_v87_test.dart`, no existe: copiar el de la v86), **correr el SQL**
   `supabase/migrations/20261201120000_entradas_correcciones.sql` con su OK, la foto de la mora antes y después, y
   ponerle número de versión y novedades.
3. Con la versión instalada: **el jefe corrige con REVISAR Y CORREGIR lo mal cargado de verdad** (ver "El caso").
   **Hasta entonces, en las PCs (6.9.10) el 13 de esa fiesta sigue frenado.**

**Quedó como está, a propósito (no volver a preguntarlo; si lo pide, se hace):**
- **En la pantalla del cierre de la sesión cada fiesta muestra sus cuatro bloques aunque estén en cero** (es el
  `ResumenDelCierre` de siempre). Se le preguntó el 2-dic si esconder los que están en cero y no lo contestó. **El
  papel sí los saca**: lleva solo los bloques con algo.
- En **Cierre de caja → ENTRADAS** (el del jefe) las cajas de una sesión se siguen viendo **una por fiesta**, sin
  agrupar.
- El renglón "N números para revisar" en ENTRADAS de la fiesta (`RetiroEntradasScreen`): el aviso está solo en
  VENTAS. Y el CERRAR CAJA del jefe, que **él no quiso** (ver "Etapa 3").
- Visto en el recorrido y sin tocar (no es de esta tanda): en Cierre de caja, el título "CIERRE DE CAJA" queda
  encima de lo que se desliza.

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
  una sola vez y la nota. Cerrada, **cada fiesta tiene su hoja** (IMPRIMIR EL CIERRE; ninguna se abre sola), y **un solo papel
  de toda la sesión** (IMPRIMIR EL CIERRE DE LA SESIÓN, 2-dic: ver abajo).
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

## 2-dic — el editor en el celular, el recorrido con el mouse y el papel de la sesión (hechos)

**El editor de CORREGIR NÚMEROS en un celular** (`widgets/corregir_numeros_dialog.dart`, commit `1a12afa`). A
360-400 px los dos desplegables se cortaban y no se llegaba a leer "← sugerida"; el motivo también.
- Cada opción va **en dos renglones** (`_opcion`): arriba la venta, o "Bonificados" / "Anticipadas", con "← sugerida";
  abajo, chico, la fecha y cuántas entradas, o "Uno solo, para todas las fiestas" / "De <fiesta>". Nada se recorta:
  si no entra, baja de renglón.
- **`itemHeight: null` y además `isDense: false`**: `DropdownButtonFormField` viene denso, y así el botón mide un
  renglón y la opción de dos se desborda (30 px).
- El motivo, de 1 a 3 renglones; y en un celular la ventana va casi de borde a borde (`insetPadding` 12).
- `RevisionDeNumeros.nombreDelTalonario` ya no existe: `tituloDelTalonario` y `detalleDelTalonario`.
- Prueba a 360 y 400 de ancho en `test/numeros_para_revisar_test.dart` (mira `didExceedMaxLines` de cada texto de
  los dos desplegables, el menú abierto y que el motivo se vea entero).

**La ventana de prueba trae "el caso de diciembre"** (`tool/venta_entradas_prueba.dart`, `armarLados` con
`conElCasoDeDiciembre`; en la ventana, siempre; explicado en su cabecera; commit `01a7f91`): Carla tiene **dos
fiestas** (PUERTO VIEJO y ROTONDA, `laOtraFiestaDeCarla`, con precio y sin alumnos) y la noche trae un número mal
anotado: Maxi le vendió a CHAJÁ sus 8 sin descuento y quedó "13 al 20" de las anticipadas, y en bonificados faltan
justo 8 (114 al 121) entre dos ventas de ROTONDA de la caja de Rocío (106 al 113 y 122 al 129).

**El recorrido con el mouse, hecho el 2-dic** en esa ventana (permiso por `arguello_events.exe` **con el exe ya
corriendo**; la huella de la base, antes y después: IGUAL):
- Carla, en PUERTO VIEJO: el aviso de quienes agregaron después, el cambio, la anticipada **13** a alguien de afuera:
  avisa en rojo, y al cobrar **TENGO EL PAPEL: VENDER IGUAL**;
- el jefe: VENTAS dice "1 número para revisar", REVISAR Y CORREGIR trae la sugerencia "muy probable" (la de CHAJÁ,
  Bonificados 114 al 121), los dos desplegables abiertos se leen enteros, GUARDAR, EDITAR y **VOLVER A LO ANOTADO AL
  VENDER**;
- Carla entra a ROTONDA: **la caja se abre sola**, sin otro cambio; vende; desde el inicio, **CERRAR CAJA** junta las
  dos fiestas ("tiene que haber $ 33.000", faltan $ 500), IMPRIMIR EL CIERRE de una fiesta abre su hoja;
- el jefe, en Cierre de caja → ENTRADAS: las cuatro cajas del día, las de Carla cerradas;
- Carla vuelve a entrar a PUERTO VIEJO: **el aviso no vuelve a salir** y le pregunta el cambio (es otra sesión).
**Todo anduvo.** El mismo recorrido está en 4 pruebas (`test/venta_entradas_prueba_test.dart`, grupo "el caso de
diciembre"), con el papel de la sesión al final.

**El papel único del cierre de la sesión** (pedido del usuario el 2-dic: "sí" a "un solo papel con el total y un
bloque por fiesta"; **además** de la hoja de cada fiesta, que no cambió).
- **Cómo se llega:** cerrada la caja en varias fiestas (CERRAR CAJA del inicio de Entradas o el candado de VENDER),
  en "Caja de entradas cerrada": **IMPRIMIR EL CIERRE DE LA SESIÓN** (`sesion_imprimir_todo`), arriba de las fiestas.
  **Con su botón: no sale solo.** Con la caja en una sola fiesta sigue siendo el cierre de siempre, con su hoja.
- **El papel** (`pdf/cierre_sesion_entradas_pdf.dart`, `CierreSesionEntradasPdf`, A4): arriba "Caja de <quien>", el
  día, cuántas fiestas, cuándo abrió y cerró; **LA SESIÓN** (una línea por fiesta: entradas, efectivo,
  transferencia y total, y el total); **EL EFECTIVO una sola vez** (el cambio, el efectivo de cada fiesta que lo
  tuvo, tenía que haber, contado y diferencia); y **cada fiesta con solo los bloques que tuvieron algo**, con sus
  números ("Sin ventas en esta sesión." si no tuvo nada; las anuladas, en un renglón). La nota y las dos firmas.
  **No lleva el detalle venta por venta** (lo dice: está en la hoja de cada fiesta). Con muchas fiestas sigue en
  otra hoja, y un nombre largo baja de renglón.
- **La única suma de la sesión: `TotalDeLaSesion`** (`cuentas/total_de_la_sesion.dart`, pura; `FiestaDeLaSesion` es
  una caja con su `CierrePorBloques.deLaCaja` y el nombre de su fiesta). **La leen la pantalla y el papel**, así
  dicen lo mismo. "Tenía que haber" de una caja cerrada y contada es lo de ese momento (`esperadoAlCerrar`): lo
  anulado después va aparte (`anuladoDespuesDeContar`).
- **`abrirCierreDeLaSesionProvider`** (`pdf/papeles_de_entradas.dart`) lo arma con las letras de la app y lo entrega
  como los demás. **Una ventana de prueba donde se vende y que llega al inicio de Entradas, a VENDER o al cierre de
  la sesión lo reemplaza** (`test/arneses_sin_base_test.dart` lo exige; en la de la venta, `PapelesDeLaPrueba.sesiones`).
- De paso: la hoja de una caja decía "1 venta · 1 entradas"; ahora "1 entrada".
- Pruebas: `test/cierre_sesion_entradas_pdf_test.dart` (la suma y el papel: una hoja, sin ceros, nueve fiestas con
  nombres largos sin salirse del margen) y `test/cerrar_sesion_entradas_test.dart` (el botón, y que el papel diga lo
  mismo que la pantalla). Roturas 41 a 46 de `tool/roturas_entradas_dic.txt`.

**Las roturas viejas, al día** (`tool/roturas_6.9.3.txt`, casos 23, 64 y 66, que ya no encontraban su renglón). La
23 mostró un hueco: nadie vigilaba que ENTRADAS del cierre mostrara la caja de entregas; ahora
`test/cierre_por_sector_test.dart` lo mira.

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

Con lo del 2-dic: `cierre_sesion_entradas_pdf` (nuevo), `cierre_por_sector`, y el recorrido del caso de diciembre en
`venta_entradas_prueba`.

**La suite entera:** `bash tool/suite_por_tandas.sh` → **7.469 pruebas, 0 fallas** (2-dic, con todo lo de arriba; el 1-dic,
con las cuatro etapas, 7.452).
**Las roturas a propósito:** `tool/roturas_entradas_dic.txt`, **46 de 46** atrapadas (36 del 1-dic, 4 del editor en
el celular y 6 del papel de la sesión); `tool/roturas_talonarios.txt`, 17 de 17; y las tres viejas de
`roturas_6.9.3.txt` (23, 64 y 66), al día.

**Probado con el mouse** (2-dic), en la ventana de prueba: ver "2-dic", arriba.

**Lo que NO se probó:**
- **en un celular de verdad** (el editor en el celular se miró en la captura a 400 de ancho y en su prueba);
- el papel de la sesión **impreso** (se miró el PDF pasado a imagen);
- **la migración v87 sobre una copia de la base real**;
- **el SQL en la nube** (no se corrió);
- dos equipos corrigiendo la misma venta a la vez (vale la última por hora; si coinciden, por id);
- el papel del comprobante reimpreso de una venta corregida (dice lo corregido por `legibleDeLaVenta`; no se miró el
  PDF).
