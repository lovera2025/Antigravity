# Venta de entradas: el número repetido no frena, REVISAR Y CORREGIR, el aviso una vez y cerrar caja por sesión (1-dic-2026)

**SIN PUBLICAR.** El usuario dijo: "no publiques hasta que yo diga; hay muchos cambios que realizar después de
este, los iremos juntando para publicar todo junto". La versión no tiene número todavía (la publicada es la 6.9.10).

## Para retomar en otro chat

**Dónde estamos:** de 4 etapas de código, **3 hechas, probadas y guardadas** (1, 2 y 4); **falta la 3 (cerrar caja
por sesión)** y el cierre de todo (la suite entera, las roturas, el sandbox con el mouse, las capturas).

| Etapa | Qué | Estado | Commit |
|---|---|---|---|
| 1 | Un número que figura en otra venta **no frena** la venta | Hecha y probada | `e70c6ab` |
| 2 | **REVISAR Y CORREGIR**, del jefe (tabla nueva v87) | Hecha y probada | `8f6795c` |
| 3 | **CERRAR CAJA afuera de las fiestas, por sesión** | **SIN EMPEZAR** (diseño decidido, abajo) | — |
| 4 | El aviso de "agregaron después" **una sola vez** | Hecha y probada | `64849cc` |
| 5 | Suite entera, roturas, sandbox, capturas | **Falta** | — |

**El plan aprobado** está en
`C:\Users\lover\.claude\plans\en-ventas-de-entradas-tender-moore-of-883dc6d9-adb2-421c-8384-a903555a31a5.md`.

**Lo que falta, en orden:**
1. **Etapa 3** (ver "La etapa 3, como quedó decidida", abajo).
2. **Las roturas a propósito**: `tool/roturas_entradas_dic.txt` (no existe todavía) con los casos de las etapas 1, 2 y
   4 (y los de la 3), y `bash tool/romper_una_regla.sh`. **Y actualizar los renglones que cambiaron** en
   `tool/roturas_talonarios.txt` (casos 4 y 5: `errorDeLosNumeros` ya no recibe lo vendido) y en
   `tool/roturas_agregaron_despues.txt` (la variable `avisa` de `_cargar` ahora se llama `avisaAlEntrar`; el renglón
   `!_yaEntro && widget.familiaId == null && agregaron.hay && puede;` quedó igual a propósito).
3. **La suite entera**: `bash tool/suite_por_tandas.sh`. Hasta ahora corrieron solo los tests de entradas y sus
   vecinos (ver "Lo probado").
4. **La ventana de prueba** (`tool/venta_entradas_prueba.dart`): precargar el caso del 13 y una bonificada vendida en
   otra fiesta, y recorrer con el mouse: vender con VENDER IGUAL, REVISAR Y CORREGIR desde el jefe, EDITAR, el aviso
   una vez. `python -I tool/huella_de_la_base.py` antes y después.
5. **Capturas** para el usuario (`tool/venta_entradas_muestra_test.dart`, PC y 360 px): el aviso rojo y su ventana,
   los títulos de los talonarios, REVISAR Y CORREGIR y su editor, el aviso con NUEVO.
6. **Antes de publicar** (cuando él diga): la migración **v87 sobre una copia de la base real**
   (`tool/verificar_migracion_v87_test.dart`, no existe: copiar el de la v86), **correr el SQL**
   `supabase/migrations/20261201120000_entradas_correcciones.sql` con su OK, la foto de la mora antes y después.
7. Con la versión instalada: **el jefe corrige con REVISAR Y CORREGIR lo mal cargado de verdad** (ver "El caso").

**No se hizo y estaba en el plan:** el renglón "N números para revisar" en ENTRADAS de la fiesta
(`RetiroEntradasScreen`). Hoy el aviso está solo en VENTAS. Preguntarle si lo quiere también ahí.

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

## La etapa 3, como quedó decidida (SIN PROGRAMAR)

Pedido: "un botón afuera de las fiestas que englobe todo lo vendido en esa sesión; abre a la mañana, vende y cierra al
mediodía, después abre a la tarde y cierra a la noche, como pasa en cobros".

- **La sesión** = todas las cajas **abiertas** de esa persona (operador, o null = jefe) en **este equipo**, de cualquier
  fiesta. Por debajo siguen las filas por fiesta de `entradas_cajas` (**sin columnas ni tablas nuevas**; una 6.9.10 las
  sigue leyendo).
- **Abrir:** la primera vez que entra a VENDER de cualquier fiesta sin caja abierta pregunta el cambio (como hoy). Con
  una caja abierta **hoy** en otra fiesta, la de esta se abre sola con cambio 0.
- **Cerrar:** tarjeta arriba en `EntradasHomeScreen` ("Caja abierta desde las HH:MM · N fiestas" y CERRAR CAJA); para
  el jefe, en Cierre de caja → ENTRADAS; el candado de VENDER abre el mismo cierre. Una pantalla con todo, **un** "tiene
  que haber", lo contado opcional una vez, **un** papel A4 con un bloque por fiesta. Todas las cajas se cierran en una
  transacción, con la misma hora.
- **Lo contado, por caja:** sin contar, todo vacío; con sobrante, entero a la primera caja; con faltante, baja en
  cascada (ninguna con contado negativo). Suma de contado = lo contado; contado − diferencia = lo esperado de cada caja.
- **Supuestos puestos en el plan (él no los objetó):** el jefe cierra solo su propia sesión; la caja de la noche de la
  fiesta (abierta hasta el mediodía) entra en el CERRAR CAJA de la mañana siguiente pero no hace que otra fiesta se abra
  sola; la nota va en todas las cajas.
- **Cuidados que encontró el diseño:**
  - `test/modo_entradas_cerrado_test.dart` lee `entradas_home_screen.dart` crudo: **la cadena `cierre_caja` no puede
    aparecer ahí, ni en un comentario ni en una clave**;
  - `test/entrada_operador_test.dart` monta `EntradasHomeScreen` sin la venta en memoria: si el inicio lee la sesión,
    hay que sumarle `EntradasEnMemoria().reemplazos`;
  - `test/solo_modo_jefe_test.dart` tiene fijo el conjunto de funciones que cierran una caja: sumar `cerrarSesion` a
    propósito;
  - `cerrarCajasDeOtroDia` sella las cajas a las 23:59:59: **las que se cerraron solas no se agrupan** por la hora;
  - `cerrada_at` se compara como instante, no como texto (lo que baja de la nube cambia de formato);
  - `avisarQueCambioLaVenta` es por fiesta: al cerrar la sesión, una vez por cada una;
  - lo sin cargo de la sesión cuenta desde que empezó la sesión, no desde que se abrió la caja de esa fiesta;
  - en `EntradasDeUnEquipo` (la ventana de prueba) un cierre de varias cajas encola una fila por caja.

## Lo probado

Corridos y en verde, juntos: `talonarios_de_entradas`, `entradas_numeros`, `para_rendir`, `para_rendir_pantalla`,
`para_rendir_en_los_dobles`, `entradas_cuentas`, `lugares_pagos`, `entradas_repositorio`,
`vender_entradas_pantalla`, `venta_entradas_prueba`, `ventas_de_entradas`, `historial_de_entradas`,
`cierre_por_bloques`, `cierre_de_entradas`, `retiro_entradas_screen`, `entrada_operador`, `solo_modo_jefe`,
`arneses_sin_base`, `venta_entradas_no_toca`, `borrados_de_otra_pc`, `sync_tablas_v80/v82/v86`, y los nuevos
`sugerencia_de_numeros`, `entradas_correcciones`, `sync_tablas_v87`, `numeros_para_revisar`, `agregaron_vistos`.

**Lo que NO se probó:**
- **la suite entera** (5.700 y pico): puede haber un test lejano que lea la versión de la base o una lista de tablas;
- **las roturas a propósito** de lo nuevo;
- **con el mouse**, en la ventana de prueba, y en un celular de verdad;
- **la migración v87 sobre una copia de la base real**;
- **el SQL en la nube** (no se corrió);
- dos equipos corrigiendo la misma venta a la vez (vale la última por hora; si coinciden, por id);
- el papel del comprobante reimpreso de una venta corregida (dice lo corregido por `legibleDeLaVenta`; no se miró el
  PDF).
