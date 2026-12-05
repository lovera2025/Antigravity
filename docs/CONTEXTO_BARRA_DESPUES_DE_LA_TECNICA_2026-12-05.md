# La barra después de la Técnica (5-dic-2026)

## Para retomar en otro chat

**Plan aprobado el 5-dic** (`C:\Users\lover\.claude\plans\ya-mas-o-menos-glimmering-dragonfly-of-ab51e315-c56e-4476-8c9a-7af9e7b19b2a.md`).
Tiene que estar **publicado e instalado en todos los equipos antes del 12-dic** (Buena Vista, en el campo; después
Puerto Viejo el 19-dic): publicar a más tardar el 10. Va en la 6.9.14, junto con la central de la puerta que no se
corta (`docs/CONTEXTO_CENTRAL_SIN_CORTES_2026-12-05.md`). Sin SQL ni migración hasta ahora.

**Cómo se cuenta el avance:** diagnóstico 5 % · etapa 1, el stock, 25 % · etapa 2, el cierre, 15 % · etapa 3, la central
en el celular con la subida de lo de todos, 35 % · etapa 4, con internet, 5 % · capturas y publicar, 15 %.
**Al 5-dic a la tarde: 30 %** (diagnóstico y etapa 1 hechos). El usuario pidió que se le avise al empezar y al terminar
cada etapa, con el porcentaje y si todo va bien.

### Lo que falta, en orden
1. **Etapa 2: el cierre de la cajera deja de ser a ciegas.** "Deberías tener en efectivo $X" (el esperado, con
   `porQueDaNegativo`) y "Deberías tener en transferencia $Y" (con el recargo); para cada uno SÍ, ESTÁ o NO, TENGO OTRA
   CANTIDAD; con los dos, pide el OK; la encargada ve "Tino dice que tiene todo" o, en rojo, "Tino tiene $20.000 menos
   en efectivo". `widgets/cerrar_caja_barra_screen.dart`, `widgets/ok_del_cierre.dart`, `cuentas/pedido_de_cierre.dart`.
   Cambiar la regla de "a ciegas" en `test/modo_barra_cerrado_test.dart`, la memoria `barra-quien-puede-que` y
   CLAUDE.md. VENTAS de la cajera sigue sin plata.
2. **Etapa 3: la central en un celular Android (jefe en modo jefe o encargada)**, además de la notebook: abrir
   `centralSePrendeAcaProvider` solo a esos roles (regla nueva en `ReglasDeLaBarra`), servicio en primer plano con
   notificación fija y bloqueos de CPU/wifi/multicast (`MainActivity.kt`), "¿De qué barra? Barra 1 · Barra 2 · Las dos",
   la página del iPhone adentro del APK, la dirección en grande. **La central sube lo de todos**:
   `BarraLocal.guardarDeOtroEquipo` deja también la fila en una cola "de paso"; lo que solo agrega sube con upsert que
   ignora duplicados; una caja sube solo si es más nueva; al confirmar la nube, la tablet saca esas filas de su cola
   (`markCompleted(leidaCon:)`) y dice "Todo subido · por la notebook". Por caja: "Todo está en este celular" / "Faltan
   3 ventas por pasar a este celular". **Los precios, el recargo, el stock y las recetas viajan de la central a las
   tablets** (hoy no). Línea "Lista para trabajar sin internet" en BARRA. Si no queda firme a tiempo, el 12 va la
   notebook.
3. **Etapa 4: con internet** (él comparte datos): probar la nube cada 30 s cuando hay algo por subir y quedó "no
   disponible" (`connectivity_service.dart:31-59` no vuelve a probar solo); comprobar en el sandbox el OK del cierre,
   LAS CAJAS y el stock de las dos barras por la nube; la guía de cuántos equipos acepta su celular.
4. Capturas para él, la suite, una revisión independiente, la foto de la mora y publicar con él.
5. **Aparte, sin aprobar:** el consumo personal (una venta en $0 con `consumo_de` en sus renglones, la cajera sola,
   vale marcado). Con la etapa 1 ya baja del total como una venta.

## Qué pasó en la Técnica (4-dic) — de la nube, solo lectura
- **Lo vendido está bien:** 807 ventas en 4 cajas de 2 barras (AGOS y Tino en la 1; Pamela y Marianela en la 2), cada
  caja con sus números del 1 al último **sin huecos ni repetidos**, todas cierran. 3 anuladas con motivo (una "el vale no
  volvió"). Efectivo $6.092.500, transferencia $4.110.225 (con $195.725 de recargo).
- **Las 4 cajas se cerraron con $0 contado** ("pedido 0 → ok"): cada cierre dice que falta todo el efectivo. La plata
  seguro estaba; no se anotó lo contado. Lo arregla la etapa 2. Si él trae lo contado de verdad, se anota con su OK.
- **El stock no bajó** en el STOCK del repositor: ningún producto real se repartió (solo 3 filas de una prueba del 3-dic:
  VODKA TRAGO y dos de prueba = 5 en la Barra 1), 0 movimientos del repositor, y `StockPorBarra` solo descontaba lo
  repartido; el depósito nunca restaba ventas. Además el jefe miraba PRECIOS (lo cargado, que no cambia) y, durante la
  noche, solo veía lo que había llegado a la nube.
- **La subida:** cada equipo sube solo lo suyo; la notebook guarda lo de las tablets sin subirlo. Llegó a las 00:14,
  05:24 (Barra 1) y 06:00-06:13 (Barra 2). Todo llegó.
- 6 ventas sin vale anotado; una caja de AGOS abierta a las 19:47 sin ventas; 36 sillas vendidas y 0 en la nube de la
  puerta (lo de la puerta quedó en la Tele 1).

## Etapa 1, hecha (5-dic): el stock siempre baja de lo cargado
**La regla** (decisión del usuario: "lo cargado se descuenta siempre, sin depender del repositor"): lo que queda de cada
producto = **lo cargado + lo que entró − todo lo vendido en todas las barras (con lo que va entero adentro de los combos)
− lo que faltó**, con los conteos. Repartir por barra es opcional.
- `StockPorBarra` (`cuentas/stock_por_barra.dart`): **el depósito existe para todo producto con stock cargado** y
  **descuenta lo que ninguna barra descuenta** (producto no repartido en la barra de esa caja, caja sin barra o que no
  llegó). `totales` es el total de cada producto (`StockDeProducto` con `entro`, `falto`, `porConteos`,
  `vendidoAdentro`, `vendidoPorBarra`; `kSinBarra`): la suma de los lugares. `vendidoSinBarra` ya no existe. El
  faltante se anota aunque quede en negativo. Repartir tarde: lo vendido en esa barra deja de descontar del depósito
  (`errorDelReparto` lo devuelve a lo que hay para repartir).
- `RecetasDeLaBarra.esDeAdentro` marca los renglones que agrega `paraElStock` ("en VODKA TRAGO").
- **Un solo número en todos lados:** STOCK (`stockDeLaFiestaProvider`, ahora con clave `fiestaDelStock(fiesta)`), PRECIOS
  ("Se vendieron 92 · Quedan 508" debajo del nombre), CAJAS del jefe (`CajasDeLaFiesta` con `repartos` y
  `movimientosDeStock`), el "Quedan" de VENDER (`general: porBarra.totales`) y GANANCIA ("quedaron" = el total). Todos leen
  los precios **con las bajas** (el Speed sin tildar lleva stock).
- **STOCK mira la noche de la fiesta** (`CajasPorDia.inicial` con la fecha), no la del reloj; con más de una noche, se
  elige (`nocheDelStockProvider`).
- **La pantalla STOCK** abre en **TOTAL** (siempre arriba); con reparto, además BARRA 1 · BARRA 2 · DEPÓSITO. Sin reparto:
  sin REPONER (es pasar a una barra), con FALTANTE, ANOTAR LO QUE HAY y ENTRÓ MERCADERÍA sobre el total.
- **Palabras claras** (`repositor/texto_del_stock.dart`: `cuantoQuedaDelTotal`, `detalleDelTotal`, `vendidoPorBarra`,
  `loQueSeMovio`): "Cargaste 120 · Se vendieron 125", "Se vendieron 5 más de las que cargaste" (rojo), "Quedan 508",
  "Se vendieron 343: 72 solos y 271 en combos y tragos", "No cargaste stock", "Barra 1 vendió 93 · Barra 2 vendió 32".
  Nada de letras ni palabras de programa (lo pidió fuerte).
- **El freno de VENDER no cambió:** solo frena lo repartido por el jefe.

**Probado:** `test/stock_por_barra_test.dart` (la regla con 300 noches al azar, conteos, combos, repartir tarde),
las pantallas (STOCK, CAJAS, PRECIOS, la noche del día siguiente), las roturas de `tool/roturas_stock_siempre.txt` (13
de 13) y **el simulacro con las 807 ventas reales** (`tool/simulacro_stock_tecnica_test.dart`, datos en
`build/simulacro_tecnica/`, fuera de git): da producto por producto lo que dio la cuenta en SQL. La CORONA da −5 y la
COCA ZERO 1,5 L 22 (una menos que la tabla que se le pasó al usuario): una venta se anuló con "el vale no volvió" y la
bebida se entregó.
