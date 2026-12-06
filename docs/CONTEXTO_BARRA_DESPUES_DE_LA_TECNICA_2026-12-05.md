# La barra después de la Técnica (5-dic-2026)

## Para retomar en otro chat

### EMPEZAR ACÁ (6-dic, tarde): LA 6.9.17 ESTÁ PUBLICADA (y la 6.9.16 antes)

**La 6.9.17, publicada el 6-dic a la tarde** ("Si obviamente"): commit `345c0dd` (`6.9.17+92`), tag `v6.9.17`, release
"Junior Eventos 6.9.17" (el último) con el Setup (42.952.451) y los dos APK (121.271.818 y 120.755.098), novedades
**"Barra: el precio de lista y las recetas pasan de fiesta en fiesta"**, la web 6.9.17 / 92. La suite entera 7.948 en
verde (`build/suite_6917`), foto de la mora "antes de 6.9.17" `ef4f1c8f…` (0 sospechosos), el armado de cero igual que
siempre (431, 146 + 146 con sus letras, sin `kernel_blob`; `build/armado_6917/`). Lo que lleva: ver "6-dic (mediodía):
Rotonda sin precio de lista", abajo. **Falta: que la instale en todo (la 6.9.16 no hace falta aparte) y la foto de la
mora "después".**

**Lo que se vio con él esa tarde (sin código):**
- **No encontraba el tilde del consumo:** con el modo jefe prendido en la PC, VENDER toma al jefe (`rolEnLaBarraProvider`)
  aunque se haya entrado con el PIN de una cajera, y el jefe no vende ni anota consumo. Con eso apagado lo encontró
  ("Listo si"). Se le mandó dónde está (`Consumo_0_el_cobro_*`, la ventana del cobro antes de tildar).
- **Las Coronas de la Técnica:** cargó 120 (10 cajas, 5 por barra) y las cajas vendieron 125: la Barra 1 vendió 93 y la
  Barra 2, 32 (se pasaron Coronas de una a otra). Lo más probable, 5 veces se apretó CORONA y se entregó otra cerveza;
  y en la Caja 1 de la Barra 1 hay una en efectivo y otra igual por transferencia 30 s después (01:45 y 01:46). Se le
  sugirió contar lo que quedó de Heineken, Budweiser e Imperial y que el repositor use ANOTAR LO QUE HAY al final de cada
  noche.

### LA 6.9.16 (6-dic, ~11:30): el consumo personal — PUBLICADA

**Publicada el 6-dic a las ~11:30, con el usuario** ("Y publicalo" y, con todo probado, "Dale actualiza y que funcione
todo"). Cómo se publicó:
- la suite entera **7.940 en verde, 0 fallas** (`build/suite_6916`); 32 de 32 roturas atrapadas;
- la foto de la mora "antes de 6.9.16", `16d9a26e…` (656): **nada sospechoso** contra `eb8e33fe…` (2 fichas tocadas,
  ningún saldo cambiado);
- el armado de cero (borrados `build\windows`, `buildlutter_assets`, `build\puesto`, `buildarra_pagina` y
  `.dart_toollutter_build`): `ISCC` 431, las dos páginas 146 + 146 con sus letras, sin `kernel_blob`; Setup
  42.944.900, los dos APK firmados (121.206.278 y 120.738.710). Registro en `build/armado_6916/`;
- commit `83068c3` (`6.9.16+91`), tag `v6.9.16`, release "Junior Eventos 6.9.16" (el último), novedades **"Barra:
  consumo personal del equipo"** (las eligió él, la corta), y la web 6.9.16 / 91. Sin SQL ni migración.
- Capturas mandadas (9 de `build/capturas_6916/`, de las 31 que saca `tool/consumo_muestra_test.dart`).

**6-dic (mediodía): Rotonda sin precio de lista — arreglado en la nube, con su OK.** Lo vio el jefe: "los precios de
lista no figuran en los de la rotonda". Rotonda se cargó a mano el 6-dic a las 9:54 (19 productos, desde una PC que
todavía no tenía la 6.9.15): no arrancó desde la Técnica y quedó sin precio de lista, sin recetas y sin los productos
no tildados; y **Güemes (7-dic) iba a arrancar desde Rotonda, también sin precio de lista**. Él pidió "copia lo que
quedó de técnica incluyendo los precios de lista" (y antes, lista y recetas). Hecho con la cuenta de la app
(`tool/rotonda_desde_la_tecnica_test.dart`: `StockPorBarra` + `ArranqueConLaAnterior.armar` sobre los datos de la nube
en `build/rotonda_desde_la_tecnica/`): **los 19 que él cargó coinciden exacto con lo que quedó** (0 distintos), y se
agregaron **12 productos sin tildar** con lo que quedó (Imperial 326, Budweiser 229, Heineken 134, Corona 0, Sidra 60,
Fernet Branca 31 y Cosmic 119 "contalas", Skyy 129, Agua 678, Mumm 116, Chandon 52, Speed 329), **25 precios de lista**
(los de sus facturas de Rumbo al Norte y Hnos Pedro y el WhatsApp, con IVA: comprobados uno por uno contra las fotos que
mandó) y **10 recetas** de los 5 tragos. Simulacro en la nube en un bloque que se deshace solo, después los INSERT con
los ids fijos de la app y `on conflict do nothing`. Quedó: 31 precios (17 tildados, los mismos), 25 listas, 10 recetas;
los 19 de antes sin tocar; 0 ventas de Rotonda. El recargo por transferencia de Rotonda **no se tocó** (la Técnica tenía
5 %, Rotonda ninguno): preguntarle. ROLLBACK: borrar por los ids de `build/rotonda_desde_la_tecnica/agregar.sql`.
- **Las 6 que se vendían en la Técnica, tildadas** (él, con una foto de PRECIOS: "acá falta marcar las que se usaron en
  técnica"): Imperial $5.000, Budweiser $6.000, Heineken $6.000, Corona $10.000 (stock 0: en la Técnica se vendieron
  125 de 120), Agua $3.000 y Speed $4.000, con el precio de la Técnica. Las botellas de los tragos y la Sidra siguen
  sin tildar, como allá. Rotonda: 23 tildados. **Lo que le enseña al código:** el arranque ya pasa los tildes; lo que
  se completa en una fiesta cargada a mano es solo la lista y las recetas (no agrega productos ni tilda).
- **El recargo del 5 % en Rotonda, también en la nube** (lo eligió él: "Sí, 5 %"; id fijo de la app
  `d4720f50-…`, calculado igual que `UuidUtils.barraRecargoId` y comprobado contra el de la Técnica).
- **Lo que deja como regla — la 6.9.17 (él: "Si obviamente"):** una fiesta cargada a mano cortaba la cadena del
  precio de lista. Programado:
  - **Al arrancar, el precio de lista y las recetas que la anterior no tiene salen de la fiesta más nueva que los
    tenga** (`ArranqueConLaAnterior.armar(masViejas:)`, `leerListas`, hasta 8 fiestas atrás; lo que quedó sigue
    saliendo solo de la del día anterior).
  - **A una fiesta ya cargada se le completa lo que le falta al entrar el jefe en BARRA** (`completar`,
    `prepararLoQueFalta`, `_guardarLoQueFalta` con la llave del modo jefe): el precio de lista de cada producto suyo (y
    de las botellas de sus recetas) **sin ninguna fila de lista**, y las recetas de cada trago **sin ninguna fila de
    receta**. **Nunca pisa nada**; una receta sacada a propósito (fila apagada) no vuelve: por eso
    `BarraDelJefe.tragosConReceta` (las seis implementaciones; `recetas()` trae solo las prendidas). El aviso arriba:
    "A esta fiesta le faltaba el precio de lista de N productos y las recetas de M tragos: se completó con lo de X.
    Lo que ya tenía no se tocó." (`textoDeLoQueFalta`).
  - Probado: `test/arranque_con_la_anterior_test.dart` (+5), `test/barra_jefe_pantalla_test.dart` (+2),
    `test/precio_de_lista_y_recetas_datos_test.dart` (+1, SQLite de verdad), roturas
    `tool/roturas_lista_de_la_mas_nueva.txt` (8 de 8), capturas `tool/arranque_muestra_test.dart` (la 6, PC y celular;
    mandadas).

**Lo que falta (de él):**
1. Instalar la 6.9.16 en todo: las PCs, las notebooks, su celular, las tablets y las teles (la Quint, el APK de 32
   bits). La 6.9.14 y la 6.9.15 no hacen falta aparte: la 6.9.16 trae todo.
2. **No usar el tilde del consumo hasta que las tablets, el celular central y las notebooks tengan la 6.9.16**: una
   central con la 6.9.15 le rechaza a la cajera la marca de consumo (para ella la venta quedaría cobrada).
3. Antes del 12: su celular como central con el wifi compartido y una tablet, y la tele con dos celulares en el router
   del salón (preguntó el 6-dic si "los QR de las teles ya andan": el arreglo salió en la 6.9.14, probado en el sandbox,
   no con aparatos de verdad).
4. La foto de la mora "después de 6.9.16" (cubre de la 6.9.13 en adelante).

**Lo que no se probó:** con aparatos de verdad (la tablet, la impresora y el celular central). El vale con CONSUMO se
vio en pantalla (`PapelEnPantalla`), no impreso: **mirar el primero que salga en la TP-POS58, con foto**.

#### Lo de antes de publicar (6-dic, tarde)

**Lo pidió el jefe** (audio del 4-dic; el 6-dic: "Dale hay que hacerlo" y, con la maqueta, **"Mandale" y "Y publicalo"**):
lo que toma el equipo se anota en la caja de la barra, con **quién**, **sin cobrar**, y **baja del stock**. Decidió:
**lo anota la cajera sola**, **sin tope**, a la vista. Plan aprobado:
`C:\Users\lover\.claude\plans\sigamos-bro-que-sigue-delegated-bonbon-of-41c0a8c5-3721-462a-ac6d-c62c79eca1c8.md`
(sección "Consumo personal"); el plan viejo del 4-dic, `c-users-lover-desktop-audio-d-quiet-yao-…md`. Maqueta aprobada:
`docs/maqueta_consumo_personal_2026-12-06.html`. Sin SQL ni migración.

**Cómo se guarda:** la venta (en efectivo, sin recargo) y, en la misma transacción, su anulación "sin el vale de
vuelta" con el motivo `Consumo personal · <quién>` (y ` · <nota>`). Las cuentas ya la tratan bien: la plata no cuenta
(tampoco en "Deberías tener"), el stock baja, al proveedor se le paga. Un equipo con la 6.9.15 la ve como anulada.

**Lo programado (sin commit de pruebas todavía; commit "WIP" al irse el chat):**
1. `datos/anulacion_barra.dart`: `prefijoConsumo`, `esMotivoDeConsumo`, `esConsumo`, `quienConsumio`,
   `notaDelConsumo`, `AnulacionBarra.consumo(venta, deQuien:, nota:)`.
2. `cuentas/reglas_de_la_barra.dart`: `anotaConsumo(rol)` = `abreCajaYVende`; en `porQueNoSeGuarda`,
   `barra_anulaciones` acepta de la cajera **solo** un consumo nuevo de su caja (una anulación común, no).
3. `BarraDeLaCaja.anotarConsumo(...)` → `({venta, consumo})`, en `barra_repositorio.dart`, `barra_local.dart` (una
   transacción), `central/barra_con_la_red.dart` (llave `anotaConsumo` y los dos avisos) y
   `test/helpers/barra_en_memoria.dart`.
4. `widgets/cobrar_hoja.dart`: `ConsumoPedido`, `OpcionDeConsumo`, `pedirCobroOConsumo` (`pedirCobro` sigue igual
   para entradas); el tilde `cobro_consumo_tilde` (destildado; apagado con sillas), quién (`consumo_quien_<n>`,
   `consumo_otro`, `consumo_nombre`), nota (`consumo_nota`), "No se cobra", ANOTAR CONSUMO
   (`cobro_anotar_consumo`) y la pregunta "¿Seguro…?" (`consumo_si` / `consumo_volver`).
5. `widgets/vender_screen.dart`: `_opcionDeConsumo` (nombres ya anotados en la caja; sillas → no) y
   `_anotarConsumo` (sube venta y anulación; vales con `consumoDe`).
6. El vale: `ModeloTicket.deVale(consumoDe:)` → "CONSUMO" y el nombre en grande; `ElegirVales` y
   `ValesDeLaVentaScreen` lo pasan; reimprimir en VENTAS y en CAJAS del jefe también.
7. `cuentas/reimpresion_de_barra.dart`: `anulada` es **sin** los consumos; `esConsumo`, `consumoDe`; no se anula ni
   tiene ticket. VENTAS de la cajera: "CONSUMO · Maxi". CAJAS del jefe: filtro "Consumo", renglón "CONSUMO · Maxi ·
   vale $X", y en la caja el resumen y la lista por persona ("No entra en lo que tiene que haber").
8. `cuentas/cierre_de_barra.dart`: `ConsumoDeUnaPersona`, `CierreDeBarra.consumos` (`unidadesDeConsumo`,
   `valeElConsumo`); **el consumo no suma a `anuladas` ni a `efectivoAnulado`**; `entregadasSinCobrar` sin
   consumos y `consumidasSinCobrar` aparte.
9. GANANCIA (`cuenta_del_proveedor.dart`): `consumidas` en `UsoDelProveedor`, `GananciaDeUnProducto`, `_Uso` y
   `CuentaDelProveedor`; **"le debo" igual** (vendidas + perdidas + consumidas); "N del equipo" en `porqueDe`.
10. El papel del cierre (`modelo_ticket.dart`): "Consumo personal: N" en el corto y el largo; en el historial,
    "CONSUMO".

**Probado (6-dic, tarde, en otra sesión que retomó el WIP):**
- Las 74 pruebas de la barra que ya existían (1.539 casos) pasan sin cambiar nada: una anulada sin el vale sigue igual.
- **`test/consumo_personal_test.dart` (44)**: el modelo, quién lo anota (cajera y encargada; ni el repositor ni el
  jefe; la segunda llave de `BarraConLaRed`), lo que acepta la central (`porQueNoSeGuarda`) y **la central de
  verdad** por la red de esta PC (acepta el consumo de la cajera y lo reparte; una anulación de la cajera, no),
  "Deberías tener" sin el consumo, el stock (general y por barra), GANANCIA (el mismo "le debo" que una anulada sin el
  vale, en `consumidas` y no en `perdidas`), el vale y el papel del cierre, la hoja del cobro (destildado, sin quién no
  deja, + OTRO, la nota, sin el SÍ no se guarda, sillas apagado, sin la opción no hay tilde) y VENDER de verdad. **Y
  todo en seis tamaños** (pedido del usuario: "acordate de los responsives para tablet, PC, tele"): celular parado
  (360×740) y acostado (740×360), tablet parada (800×1280) y acostada (1280×800), PC (1366×768) y tele (960×540), con
  VENDER → cobro → pregunta → vales → VENTAS, y LAS CAJAS con el consumo por persona y el filtro.
- `test/barra_repositorios_test.dart` (+4, contra SQLite de verdad): la venta y la marca en una sola transacción, las
  dos encoladas; con la caja cerrada o sin quién no queda nada (nunca una venta sola, que contaría como cobrada).
- `test/noche_completa_de_la_barra_test.dart`: Tino anota un consumo sin internet; llega a la central, a la encargada
  y a la nube, y su "deberías tener" no lo cuenta.
- **Lo que encontraron las pruebas (arreglado):** a 360 de ancho ANOTAR CONSUMO se salía (ahora ocupa lo que queda);
  después de anotar, los vales decían "Venta guardada: $X" y "Cobrado $X" y ofrecían el TICKET CON PRECIOS (ahora
  "Consumo anotado" arriba, `vales_consumo_anotado`, y "Consumo de MAXI · No se cobra" en `ElegirVales`,
  `vales_consumo_de`, sin ticket); en LAS CAJAS un consumo tenía ANULAR prendido (ahora apagado con "Es un consumo
  personal: no se anula" y la nota, `jefe_consumo_porque_<id>`). Lo de los vales con plata lo mostraron las capturas,
  no los tests: **mirar las capturas antes de dar algo visual por bueno**.
- Roturas: `tool/roturas_consumo_personal.txt` (32, todas atrapadas).
- Capturas: `tool/consumo_muestra_test.dart` (el cobro, la pregunta, los vales, VENTAS y LAS CAJAS en los cinco
  tamaños, y el vale en papel).

**Lo que faltaba (hecho todo: ver arriba, "LA 6.9.16 ESTÁ PUBLICADA"):**
1. ~~Pruebas de la barra~~, ~~`consumo_personal_test`~~, ~~la noche completa~~ **hechos** (arriba).
2. Las roturas (31).
3. La suite entera (`bash tool/suite_por_tandas.sh build/suite_6916`).
4. Capturas y mandárselas.
5. **Publicar la 6.9.16** (él ya dijo "Y publicalo"): foto de la mora "antes de 6.9.16" contra `eb8e33fe…`;
   versión `6.9.16+91`; novedades (preguntarle; propuesta: "Barra: consumo personal del equipo"); el instalador desde
   cero (borrar antes `build\windows`, `build\flutter_assets`, `build\puesto`, `build\barra_pagina`,
   `.dart_tool\flutter_build`; `installer\build_installer.ps1` desde Bash en segundo plano; mirar 431 archivos, las
   dos páginas con sus letras, sin `kernel_blob`), los dos APK, tag, release y web. Sin SQL.
6. Avisarle: no usar el tilde hasta que las tablets, su celular central y las notebooks tengan la 6.9.16.
7. CONTEXTO, CLAUDE.md, memoria.

**Lo de antes, todavía pendiente de él:** instalar la 6.9.15 en todo (la 6.9.16 la trae) y la foto de la mora
"después"; probar su celular como central antes del 12.

### LA 6.9.15 (6-dic, mediodía): cada fiesta arranca con lo que quedó de la anterior — PUBLICADA

**Publicada el 6-dic al mediodía, con el usuario** ("Sale publicación?", después de pedir verificar y la guía de cada
día: `docs/GUIA_BARRA_DE_FIESTA_EN_FIESTA_2026-12-06.md`, mandada). Cómo se publicó:
- la suite entera **7.892 en verde** (`build/suite_6915b`); en la primera vuelta fallaron 2 controles, porque el
  arranque guardaba sin la llave del modo jefe: ahora lo guarda BARRA (`_guardarElArranque`), con 15 de 15 roturas;
- la foto de la mora "antes de 6.9.15", `eb8e33fe…` (656): ningún cambio contra `79599c23…`;
- ningún nombre real en lo agregado;
- el armado de cero: `ISCC` 431, las dos páginas 146 + 146 con sus letras, sin `kernel_blob`; Setup 42.932.753, los
  dos APK firmados (121.203.430 y 120.686.710). Registro en `build/armado_6915/`;
- commit `56ce936` (`6.9.15+90`), tag `v6.9.15`, release "Junior Eventos 6.9.15" (el último), novedades **"La barra
  pasa lo que quedó de fiesta en fiesta"** (las eligió él, la opción corta), y la web 6.9.15 / 90.

**Lo que falta:**
1. Que la instale (las PCs, su celular, las tablets, las teles) y avise. La 6.9.14 no hace falta: la 6.9.15 la trae.
2. Para Rotonda (hoy): con la 6.9.15, al entrar en BARRA → Rotonda se carga sola desde la Técnica (las cajas de la
   Técnica están todas cerradas en la nube).
3. Antes del 12: probar su celular como central con el wifi compartido y una tablet.
4. La foto de la mora "después de 6.9.15" (cubre la 6.9.13 y la 6.9.14).

Entró en BARRA a Rotonda (6-dic, la fiesta de ese día) y no había nada cargado. Su regla: **"vamos de fiesta en
fiesta sabiendo lo que quedó de la anterior; si estaba tildado, tiene que quedar así para la próxima fiesta salvo
que se haga lo contrario"**, hasta que haya que comprar todo de nuevo. Plan aprobado en modo plan
(`C:\Users\lover\.claude\plans\sigamos-bro-que-sigue-delegated-bonbon-of-41c0a8c5-3721-462a-ac6d-c62c79eca1c8.md`).
Eligió: **pasa solo, con un aviso**; las botellas por cc, **con el cálculo y marcadas "contalas"**; las dos fiestas
del mismo día (12 y 19), **"todavía no sé"** (va la regla segura). Commit `f0da338`. Sin SQL ni migración.
- **La cuenta: `LoQueQuedo`** (`barra/cuentas/lo_que_quedo.dart`): lo que quedó es `StockDeProducto.queda` (el mismo
  número de STOCK, PRECIOS y GANANCIA); lo vendido de más pasa como 0; sin control sigue sin control; **un combo o un
  trago no lleva stock propio**; una botella por cc arranca con lo que quedó menos lo que se fue en los tragos
  (vendido del trago × cc ÷ lo que trae, hacia arriba), marcada `aproximado`; con un conteo, va lo contado.
- **La regla: `ArranqueConLaAnterior`** (`barra/jefe/arranque_con_la_anterior.dart`): `candidatas` (las del mismo
  día, después las anteriores de la más nueva a la más vieja, sin canceladas), `decidir` (arranca · ya tiene · sin
  anterior · la anterior no pasó (corte del mediodía, `laFiestaYaPaso`) · la anterior con cajas con ventas sin cerrar
  en su noche · otra del mismo día ya tiene barra), `armar` (precios también los de solo stock sin tildar, lista,
  recetas, recargo; nada de un producto dado de baja) y `hacer` (lee, arma, mira otra vez que siga vacía y guarda por
  `guardarPrecio`/`Costo`/`Receta`/`Recargo` + `subirDeLaBarraProvider`). El aviso: `textoDeLoQueTrajo`.
- **Dónde corre:** `barra_jefe_screen.dart`, `_mirarElArranque`, al lado de `_buscarLaCentral`: en modo jefe y con
  `veElCostoYLaGanancia`, también en la web; una vez por fiesta y por vez que se abre BARRA. El aviso arriba
  (`_AvisoDelArranque`, `jefe_arranque_aviso`), con OK.
- **COPIAR DE OTRA FIESTA** usa el mismo `armar`: trae también **el stock que quedó** y las botellas sin tildar
  (antes leía sin `conBajas` y no las copiaba).
- **GANANCIA no cambió:** "quedaron" ya era el de la última fiesta del período; lo que se le debe sale de lo vendido.
- **Probado:** `test/lo_que_quedo_test.dart` (8), `test/arranque_con_la_anterior_test.dart` (10, con la cadena de tres
  fiestas y "otro aparato se adelantó"), `test/barra_jefe_pantalla_test.dart` (4 nuevas; las 2 de COPIAR cambiaron a
  propósito: ahora trae el stock), **el simulacro con las 807 ventas reales de la Técnica**
  (`tool/simulacro_stock_tecnica_test.dart`: da la tabla que se le pasó, el Cosmic 119), roturas
  `tool/roturas_arranque_con_la_anterior.txt` 12 de 12, capturas `tool/arranque_muestra_test.dart` (mandadas).
- **Dos fiestas el mismo día (decidido el 6-dic, plan corto aprobado; commit siguiente a `f0da338`):** "llevaré tanto
  en esta fiesta y tanto en la otra". La primera que se abre arranca con todo y el aviso dice "Ese día también está X:
  acá dejá solo lo que llevás…"; **la otra arranca con el resto** (lo que quedó menos el stock cargado en las
  hermanas, `loQueSeLlevaron`, nunca menos de 0) y dice "menos lo que se llevó X"; **la fiesta que sigue junta lo que
  quedó en las dos** (`anteriores`: todas las del último día con barra; `armar` suma `LoQueQuedo` de cada una; tildes
  y precios de la más nueva). "Ya pasó" y "cajas abiertas" se miran en todas las del día anterior. El motivo
  `mismoDia` ya no existe. Si se queda sin mercadería en el camino, se carga a mano (ENTRÓ MERCADERÍA o PRECIOS) y la
  cadena sigue desde ahí. **El calendario que dio el usuario:** Técnica (4) → Rotonda (dom 6) → Güemes (lun 7) →
  Gregoria Morales + Buena Vista (12) → Nacional (18) → Sagrado Corazón + Puerto Viejo (19) → Normal (26). Pruebas en
  `test/arranque_con_la_anterior_test.dart` (grupo "dos fiestas el mismo día"), roturas 14 de 14, capturas 4 y 5 de
  `tool/arranque_muestra_test.dart` (mandadas).
- **En la nube, la Técnica tiene todas sus cajas cerradas:** con la 6.9.15, al entrar a Rotonda en BARRA arranca sola.
- **Para publicar la 6.9.15** (lleva también el arreglo de la tele, `4a26953`): la suite entera, la foto de la mora
  "antes de 6.9.15" contra `79599c23…`, versión `6.9.15+90`, novedades (propuesta: "Barra: cada fiesta arranca con lo
  que quedó de la anterior; y en la tele, Sumar un celular se ve entero"), instalador, los dos APK, tag, release, web.

### DESPUÉS DE PUBLICAR (6-dic, mañana): lo que vio en la tele con la 6.9.14 — arreglado, SIN PUBLICAR

Instaló la 6.9.14 en la tele: Recepción baja bien con el puntero ("baja bien, tiene algunos detalles"). Mandó una
foto: **"SUMAR UN CELULAR" con el locutor abierto no entraba en la tele (540 de alto)**: el QR del locutor y su
dirección quedaban cortados abajo, sin manera de bajar. Arreglado, para la próxima versión:
- **El cartel se desplaza** (`sumar_celular.dart`: `Flexible` + `SingleChildScrollView`, `Key('sumar_celular_desplaza')`);
  el título y CERRAR quedan siempre a la vista, y **SUMAR AL LOCUTOR baja solo hasta su QR** (`_abrirElLocutor`,
  `Scrollable.ensureVisible`).
- **El puntero de la tele baja un cartel aunque esté al costado** (`PunteroDeLaTele.dondeDesplazar`: si en la línea
  del puntero no hay nada que se desplace, prueba la del medio de la pantalla, donde van los carteles).
- Pruebas en `test/sumar_celular_test.dart` (grupo "en una tele (960×540)"); roturas
  `tool/roturas_tele_sumar_celular.txt`, 3 de 3 atrapadas; capturas con `tool/sumar_celular_tele_muestra_test.dart`
  (en `build/capturas_sumar_celular_tele/`, mandadas).
- **Contó también** (con una versión anterior, "6.9.13 creo, o antes"): al entrar, en el cartel del PIN del modo
  jefe, el puntero "se teletransportaba". No se pudo repetir sin la tele (no hay emulador de tele: bajar la imagen de
  Android TV, ~1 GB, pide su OK). Sospecha: el teclado de la tele se abre solo con el campo del PIN y se queda con las
  flechas. Preguntarle si pasa con la 6.9.14.
- La barra todavía no la probó.

### LO ÚLTIMO (6-dic, ~7:50): LA 6.9.14 ESTÁ PUBLICADA (100 %)

**Publicada el 6-dic a la mañana, con el usuario** ("Dale dale"). Cómo se publicó:
- Foto de la mora "antes de 6.9.14": `79599c23…` (656). Contra "antes de 6.9.13" (`4601aee5…`): **un solo cambio,
  un perdón** del 3-dic a las 17:09 (mora $80.200 → 0, ajuste −80.200, sin mora hasta 31/12; `mora_cambios` lo
  muestra escrito por la app). Nada revivió. 35 fichas tocadas, 18 saldos cambiados por cobros.
- Ningún nombre real en lo agregado desde `v6.9.13` (14.437 renglones: 0 nombres completos; un apellido común con un
  nombre inventado en `test/central_sin_cortes_test.dart`).
- El armado de cero, con `installer\build_installer.ps1` desde Bash en segundo plano (borrados antes `build\windows`,
  `build\flutter_assets`, `build\puesto`, `build\barra_pagina` y `.dart_tool\flutter_build`): `ISCC` con 431
  archivos, sin `kernel_blob`, las dos páginas con 146 archivos cada una y sus tres letras, igual que la 6.9.13;
  `Setup Junior Eventos v6.9.14.exe` (42.918.014) y los dos APK firmados "CN=Junior Eventos" (121.072.354 y
  120.653.938). **Los APK pesan 32 MB más que los de la 6.9.13 porque llevan la página del iPhone de la barra**
  (`assets/barra_pagina`, para la central en el celular): es lo esperado. Registro en `build/armado_6914/`.
- Commit de la versión `304d5b6` (`6.9.14+89`), tag `v6.9.14`, release "Junior Eventos 6.9.14" (el último) con
  `Setup.Junior.Eventos.v6.9.14.exe`, `Junior.Eventos.v6.9.14.apk` y `Junior.Eventos.v6.9.14.32.bits.apk`; novedades
  **"Barra: el stock baja siempre, el cierre dice cuánto tiene que haber y la central puede ser un celular; la puerta
  y la tele ya no se cortan"** (las eligió él).
- La web: `build\web` (151) a `.vercel\output\static`, `npx vercel deploy --prebuilt --prod`; `version.json` dice
  6.9.14 / 89. Sin SQL ni migración.

Antes de publicar: las etapas 1 a 6 hechas y probadas (la suite entera **7.865 en verde, 0 fallas**,
`build/suite_6914_b`; todas las roturas atrapadas; la noche simulada con el mouse y la huella de la base IGUAL). El
detalle, abajo en este mismo bloque.

**Lo pendiente, en orden:**
1. ~~Publicar la 6.9.14 con él~~ **hecho** (arriba).
2. **Lo que se le avisó al publicar:**
   - la tele y los celulares de la puerta tienen que tener la misma versión;
   - la 6.9.13 no hace falta instalarla aparte: se instala directo la 6.9.14 (lleva todo);
   - no usar SACAR, las devoluciones ni LIBERAR hasta que todas las PCs la tengan.
3. **Después de instalar (le queda a él, con aparatos de verdad):**
   - **antes del 12-dic**, probar su celular como central con el wifi compartido y una tablet;
   - la tele con dos celulares en el router del salón;
   - avisar cuando esté en todos los equipos, y ahí la foto de la mora "después de 6.9.14".
4. **Lo que no se probó:** el arreglo del aviso de Android en el emulador (el código compila) y todo con aparatos de
   verdad.
5. **Anotado, sin arreglar** (menores; abajo, en "Anotado, sin arreglar"). Y aparte, sin aprobar, el consumo personal.
   Las 4 cajas de la Técnica con $0 contado quedan así, salvo que él traiga lo contado.

#### El detalle de lo hecho el 6-dic

Plan del chat: `C:\Users\lover\.claude\plans\sigamos-bro-que-sigue-delegated-bonbon-of-41c0a8c5-3721-462a-ac6d-c62c79eca1c8.md`
(el usuario: "la idea es publicar ni bien me digas que ya se puede"). Commit `728353d`, sin publicar.

**La etapa 5, la noche simulada, hecha** (huella de la base IGUAL antes y después; capturas mandadas, en
`build/capturas_noche_6914/`):
- **La barra:** `tool/noche_completa_prueba.dart` (ventana nueva: el celular del jefe es la central de "las dos"
  barras en Windows, con `esteEquipoEsAndroidProvider` en true; 4 cajeras sin internet, Marta 1111 y Sofía 2222 en la
  Barra 1, Lucía 3333 y Tino 4444 en la Barra 2; Romi 7777 encargada; CORTAR INTERNET y **COMPARAR CON LA NUBE**).
  Recorrida con el mouse cruzando la medianoche: ventas en efectivo y transferencia con recargo, cortar el internet del
  celular, Romi sacó $5.000 de la Caja 1 y anuló un fernet con "NO, YA SE ENTREGÓ", Marta cerró con "Deberías tener
  $2.000" justo, Tino con $2.000 de menos (la encargada lo vio en rojo), las otras dos cerraron con internet. Resultado:
  "La nube tiene todo, fila por fila: 22 filas (4 cajas, 7 ventas). Ninguna tablet tiene algo en su cola." STOCK:
  "Cargaste 24 · Se vendieron 7 · Barra 1 vendió 5 · Barra 2 vendió 2"; el fernet anulado sin el vale, contado.
- **La prueba automática de lo mismo:** `test/noche_completa_de_la_barra_test.dart` (central de verdad por loopback,
  4 tablets + la encargada, la nube cortada y vuelta, dos cajas que cierran después de que la nube las tenía abiertas;
  compara la nube fila por fila con lo de cada tablet y el stock de la nube con el del celular). Roturas:
  `tool/roturas_noche_completa.txt`, 3 de 3 atrapadas.
- **La puerta:** `tool/central_sin_cortes_sandbox_test.dart` con las órdenes nuevas `cortar` y `volver`; dos
  celulares en el navegador: Recepción → TÓTEM con el mismo código y puerto, marcar sin internet, SACAR a Juli ("Te
  sacaron desde la tele") y volver escaneando, tomar la tele (a Caro le queda el cartel chico con RETOMAR), reiniciar la
  tele (los dos vuelven solos). **Las dos teles:** `tool/tele_prueba.dart`, un celular en cada una; cada tele saluda lo
  suyo. **Ojo al probar:** con la puerta de prueba (8811) y las teles de prueba (8787) prendidas a la vez, la Tele 2 se
  engancha a la de la puerta (misma fiesta inventada); se prueba una por vez.
- `tool/celular_central_prueba.dart`: VOLVER EL INTERNET ahora llama a `alVolverInternet()`.
- **No se repitió en el emulador de Android:** lo de Android (el servicio, la pantalla apagada) no cambió desde la etapa
  3c-3d, que se probó ahí; lo de la etapa 4 es Dart común, probado en Windows y en las pruebas.

**La etapa 6 (6-dic, madrugada):**
- **La suite entera** (`build/suite_6914`): 7.858 de 7.859. Lo que falló fue `test/barra_pantalla_test.dart` en un
  celular acostado, **por la hora**: la barra de prueba abre la caja a las 23 del 4-dic y, pasado el mediodía del 5,
  VENDER la ve "de otra noche" y ese aviso tapaba los productos. Arreglado en la prueba (`8d111bf`: abre con la hora de
  verdad); la app hacía lo correcto.
- **La revisión independiente** (otro agente, solo con `git diff v6.9.13..HEAD -- lib`; no encontró ningún camino por
  el que algo salga de la cola sin la nube). Arreglados, cada uno con su prueba y su rotura
  (`tool/roturas_revision_6914.txt`, 7 de 7):
  1. **GRAVE: un cambio pendiente volvía a crear en la nube un pago que otra PC borró a mano** (lo de "subir la
     fila entera" de la etapa 4, pensado para la Tele 2). Ahora, en una tabla que se borra a mano
     (`_tablasAReconciliar`), el cambio que no encuentra la fila pregunta si está; si no está tira `SeBorroEnLaNube`
     (`respuesta_de_la_nube.dart`): sale de la cola, **gana el borrado** (la regla de la 6.1.1) y se revisa esa
     tabla en el momento. Si está y no dejó cambiarla, queda en la cola. La fila entera sigue para `invitados` y la
     barra.
  2. **Android: el aviso "Central de la barra prendida" quedaba sin central** (la app sacada de recientes o
     cerrada): `ServicioDeLaCentral` con `START_NOT_STICKY`, `onTaskRemoved` y sin intent se apaga, y
     `MainActivity.onDestroy` lo apaga si la app se cierra de verdad. Con la pantalla apagada no cambia nada. Kotlin
     compilado (`gradlew :app:compileReleaseKotlin` con `JAVA_HOME` en el `jbr` de Android Studio); **no probado en el
     emulador**.
  3. **"Deberías tener" no se refrescaba con CERRAR CAJA abierta**: un retiro o una anulación de la encargada llegaba y
     un SÍ, ESTÁ mandaba el número viejo como contado. Ahora se relee cada 5 s
     (`CerrarCajaBarraScreen.kReleerLoQueTieneQueHaber`) y otra vez al tocar CERRAR; si cambió, se borra el SÍ, ESTÁ de
     ese número y dice "Mientras contabas cambió lo que tenés que tener…".
  4. **"Todo está en este celular" decía "falta 1" por cada caja que la central subió** (la nube le pone su hora y la
     central la baja): la clave de la caja ya no lleva `updated_at` sino cómo está (el momento del cierre, el cambio, lo
     contado, la diferencia y la nota; `_claveDeLaCaja`).
- **Anotado, sin arreglar (menores):** "Sumar un celular" para una fiesta que la tele no conoce muestra el QR de la de
  la tele (raro); el catálogo que reparte la central compara `updated_at` de relojes distintos (hace falta un reloj
  corrido y editar desde dos lugares); la tablet manda toda su cola en `porSubir` cada 30 s (pesado, no rompe); una
  central más vieja que la tablet confirmaría sin una columna nueva (con versiones iguales no pasa); la central vuelve a
  confirmar lo ya subido después de cada bajada (`_confirmadas` atado a `updated_at`: pedidos de más); y, de antes, una
  subida colgada sin tiempo límite deja al motor "ocupado" hasta reiniciar.
- **La suite entera otra vez** (`build/suite_6914_b`): **7.865 en verde, 0 fallas.** Se le dijo "ya se puede".

### EMPEZAR POR ACÁ (6-dic, mediodía): ~90 %, la etapa 4 cerrada; sigue la etapa 5, la noche simulada

**Nada publicado.** Todo guardado y subido a GitHub en la rama `feature/v4.6-cierre-por-sesiones` (último: `220b38d`
y el commit de este CONTEXTO). Va en la **6.9.14**, junto con la central de la puerta que no se corta (`374419d`,
`docs/CONTEXTO_CENTRAL_SIN_CORTES_2026-12-05.md`). **Sin SQL ni migración** (la base sigue en la v89). Publicar con él
**a más tardar el 10-dic** (el 12 es Buena Vista, en el campo, y él con su celular en modo jefe es la central; Puerto
Viejo el 19-dic). El usuario pidió el 6-dic seguir en un chat nuevo. Planes aprobados: el del 5-dic
(`C:\Users\lover\.claude\plans\ya-mas-o-menos-glimmering-dragonfly-of-ab51e315-c56e-4476-8c9a-7af9e7b19b2a.md`) y el
del 6-dic con la etapa 4, la noche simulada y publicar
(`C:\Users\lover\.claude\plans\background-from-the-session-wondrous-galaxy-of-7dfea81f-1c62-424f-a058-1b65394650a7.md`).

**Avance:** diagnóstico 5 · etapa 1 (stock) 25 · etapa 2 (cierre) 15 · etapa 3 (central en el celular) 35 · etapa 4
(que suba de verdad) 10 → **90 %** · etapa 5 (noche simulada) → 95 % · etapa 6 (revisión y publicar) → 100 %. Avisarle
al empezar y al terminar cada etapa, con el % y si todo va bien.

**Lo hecho (todo con su suite entera en verde y sus roturas atrapadas):**
- Etapas 1 a 3 (5-dic): el stock baja siempre de lo cargado; el cierre de la cajera con "Deberías tener…"; la central
  (notebook o el celular Android del jefe o la encargada, "las dos" barras) sube lo de todas las cajas, les pasa los
  precios a las tablets y dice por caja "todo está en este celular". Detalle más abajo, en cada etapa.
- **Etapa 4 (6-dic): nada se da por subido sin que la nube lo devuelva** (regla del usuario: "que por un error de
  subida o fallido no invente que subió y no sea que no suba nada: que suba y confirme que realmente subió lo
  pendiente"). Dos auditorías del código encontraron 10 caminos que daban algo por subido sin estarlo (abajo, "La
  auditoría del 6-dic"); todos arreglados. Además: con la nube caída se prueba cada 30 s y el equipo se entera solo
  cuando vuelve; la barra dice "Subiendo 12 de 40 · 30 %", en rojo "No avanza desde las 23:10" o "La nube no aceptó…",
  "Sin internet · 40 por subir: se suben cuando vuelva", "No se pudo contar lo que falta subir"; la central confirma a
  la tablet solo lo que la nube tiene igual en ese momento; la comprobación final ("Todo subido · comprobado con la nube
  a las 23:41"). Suite **7.857** en verde, **32/32 roturas** (`tool/roturas_subida_de_verdad.txt`), la prueba por la nube
  de prueba (`test/barra_por_la_nube_test.dart`: el OK del cierre, LAS CAJAS y el stock de las dos barras), y **la
  captura mandada** (`tool/subida_muestra_test.dart` → `build/capturas_etapa4/`). Lo programado, archivo por archivo, en
  "Historia de este chat (6-dic)", más abajo. La guía de los routers tiene el apartado del celular compartiendo wifi (suele
  aceptar 10 equipos).

**Lo que falta, en orden:**
1. **Etapa 5, la noche simulada con TODO lo nuevo** (pedido del 5-dic: "al final de todas las etapas probá una noche
   simulada con todo lo nuevo en la app, también las teles con lo nuevo más esto de la barra"). Todo en el sandbox,
   nunca la base de la PC ni la nube de verdad: **huella de la base antes y después** (`python -I
   tool/huella_de_la_base.py build/huella_antes.txt` y `--comparar`: IGUAL).
   - **Primero, un arreglo chico pendiente:** en `tool/celular_central_prueba.dart:67`, VOLVER EL INTERNET solo da
     vuelta un bool y no llama a `alVolverInternet()` del subidor (como hace la app en
     `subida_de_lo_de_otros_de_la_app.dart`): la subida no sigue hasta que la central recibe algo nuevo.
   - **La puerta:** `tool/central_sin_cortes_sandbox_test.dart` (puerto 8811, órdenes por archivo en
     `build/sandbox_central/`: `totem`, `recepcion`, `sacar_<nombre>`, `sacar_idos`, `reiniciar`) con dos celulares en
     el navegador; de Recepción al TÓTEM sin cortes, SACAR y volver. **Las dos teles:** `tool/tele_prueba.dart` (central
     en 127.0.0.1:8787; choca con `tool/puerta_sandbox_test.dart`, que usa el mismo puerto). Sumarle a la puerta las
     órdenes **"cortar" y "volver" internet** (`ConexionDePrueba.poner`, `test/helpers/puerta_en_memoria.dart:105`) y
     que un ingreso marcado en la Tele 2 llegue a una nube de prueba (hoy `MotorDePrueba` no sube nada): es el caso que
     arregló la etapa 4 (la fila que la Tele 1 le pasó sin subir).
   - **La barra:** una ventana nueva, `tool/noche_completa_prueba.dart`, sobre `tool/salon_de_barra_prueba.dart`
     (`armarEquipo`, `RedDePrueba`, `catalogoDePrueba`, `personasDelSalon`). La central "en el celular" se puede hacer
     en Windows: `esteEquipoEsAndroidProvider` en true, "las dos" (`kLasDosBarras`), y `subidorDeLoDeOtrosProvider` por
     `mas:` con `NubeDeLaSubidaEnMemoria`. Hace falta **internet por equipo** (tablets sin internet, la central con;
     `tool/central_barra_prueba.dart` corta a todos juntos) y **una nube de prueba que guarde y se lea**: `NubeDePrueba`
     con `guardaLoEscrito` ya lo hace (la usa `test/barra_por_la_nube_test.dart`), así la encargada lee LAS CAJAS con
     `BarraNube` de verdad. Recorrido: ventas en las dos barras (dos tablets por barra), una anulación con "¿volvió el
     vale?", un retiro de la encargada, los cierres con "Deberías tener…" (uno justo y otro con plata de menos) y el OK,
     "Todo está en este celular" por caja, "Lo de las cajas: Subiendo … %", al volver el internet **todo comprobado en
     la nube**, el STOCK total. **Al final, la nube de prueba tiene que tener exactamente lo vendido, fila por fila.**
   - **Android, en el emulador de celular** (`Medium_Phone_API_36.1`, ~500 MB libres: el APK de prueba se arma moviendo
     `build/puesto` aparte y volviéndolo a poner; `Recepcion_Tablet` no tiene lugar): `tool/celular_central_prueba.dart`
     (`--dart-define=auto=true`) y del otro lado `tool/tablet_contra_el_celular_test.dart
     --dart-define=central=127.0.0.1:8797` con `adb forward tcp:8797 tcp:8797`; cortar y volver el internet del
     celular y ver que sube, lo confirma y lo dice.
   - **Capturas por rol** (cajera, encargada, repositor, el jefe con la central en el celular, la recepcionista y las
     dos teles) en `build/capturas_noche_6914/`, y mandárselas. Para traer una ventana de prueba al frente no se usa
     `open_application` (abre otra copia): `(New-Object -ComObject WScript.Shell).AppActivate(<pid>)`.
   - Lo que aparezca se arregla con su prueba y su rotura antes de seguir.
2. **Etapa 6, la revisión y publicar con él:** la suite entera; **una revisión independiente** (otro agente, con el
   código y sin mis conclusiones) de todo lo de la 6.9.14: la barra después de la Técnica (etapas 1 a 4) y la central
   de la puerta que no se corta; cada arreglo con su rotura. Versión `6.9.14+89` (`pubspec.yaml` y
   `installer/junior_eventos_setup.iss`); las novedades las elige él. **Con él presente, en el momento:** la foto de la
   mora "antes de 6.9.14", el tag `v6.9.14`, el instalador (**por pasos**: tarda más que el tope de 10 minutos; borrar
   antes `build\windows`, `build\flutter_assets`, `build\puesto`, `build\barra_pagina` y `.dart_tool\flutter_build`; en
   el registro de `ISCC` que no aparezca `kernel_blob`; los tres archivos de la página del celular), **los dos APK**
   (64 y 32 bits; el de 32 se suma a mano; el APK crece por la página del iPhone, ~59 MB más sin comprimir), el
   release y la web. Sin SQL. Después: CLAUDE.md, este CONTEXTO y la memoria.
3. Después de instalar: que lo pruebe con **su celular de verdad y su wifi compartido** antes del 12 (no se puede desde
   acá), y la foto de la mora "después de 6.9.14".
4. **Las 4 cajas de la Técnica cerradas con $0 contado** siguen así en la nube. No se corrigen: solo si él trae lo
   contado de cada caja, con DRY-RUN y su OK.
5. **Aparte, sin aprobar:** el consumo personal (una venta en $0 con `consumo_de`; ver "Lo que falta" de abajo).

**Lo que no se probó de la etapa 4:** con un celular y una tablet de verdad (queda para él); préstamos y clientes (ya
no borran su entrada de la cola, pero esos repositorios suben por la red y no tienen prueba); que la central no saque
la marca si llega algo en el medio de una vuelta (está programado, sin rotura: la vuelta es difícil de cortar en una
prueba).

**Para trabajar (reglas que dejó la etapa 4):**
- Una prueba que suba con el motor contra `NubeDePrueba` pasa `haySesion: () => true` (sin sesión, la nube ignoraría
  cambios y borrados: el motor no los manda). Una nube de mentira propia tiene que **devolver lo escrito** cuando se le
  pide (`loQueDevolveriaLaNube`, en `test/helpers/nube_de_prueba.dart`): si no, nada se da por subido.
- Un camino nuevo de subida o de "Todo subido" se prueba con la nube contestando "listo" sin devolver la fila
  (`NubeDePrueba.sinDevolver`).
- `bash tool/suite_por_tandas.sh build/<carpeta>` (sin escribir en `lib/` ni `test/` mientras corre) y `bash
  tool/romper_una_regla.sh <casos>` (tampoco compilar nada mientras corre: los archivos quedan rotos a propósito un
  rato). Antes de correr roturas, mirar que no quede otra corrida viva.

### Historia de este chat (6-dic)

**6-dic (madrugada): plan de la etapa 4 aprobado, en un chat nuevo en modo plan**
(`C:\Users\lover\.claude\plans\background-from-the-session-wondrous-galaxy-of-7dfea81f-1c62-424f-a058-1b65394650a7.md`).
El usuario rechazó el primer plan: **"que por un error de subida o fallido no invente que subió y no sea que no suba
nada: que suba y confirme que realmente subió lo pendiente. Mirá bien los bugs; que todo sea lo más fiel posible y
profesional."** Regla: **algo está subido solo cuando la nube lo devuelve en su respuesta, con esa fila**; si no se puede
contar, se dice, nunca "Todo subido". Dos auditorías del código (abajo, "La auditoría del 6-dic") encontraron caminos
reales que hoy dan algo por subido sin estarlo; la etapa 4 los arregla primero (4a), después los 30 s (4b), las
palabras con el porcentaje (4c), la nube de prueba que guarda (4d) y las pruebas, roturas y la captura (4e). Avance:
etapa 4 → 90 %, la noche simulada → 95 %, revisión y publicar con él el 10-dic → 100 %.

**6-dic: ETAPA 4 CERRADA (90 %)** (`c800c42`, subido): la suite entera en verde (**7.857**), **32 de 32 roturas**
(`tool/roturas_subida_de_verdad.txt`), la prueba por la nube de prueba (`test/barra_por_la_nube_test.dart`: el OK del
cierre, LAS CAJAS y el stock de las dos barras) y **la captura mandada** (`tool/subida_muestra_test.dart`,
`build/capturas_etapa4/`). La guía tiene el apartado del celular compartiendo wifi. Al cerrarla, una prueba vieja
(`sync_queue_completar_test`) decía que sacar algo que ya no estaba es "sí": ahora es "no la sacó esta llamada".
**Sigue la etapa 5, la noche simulada con todo** (ver "Lo que falta, en orden", punto 2), después la 6 (revisión y
publicar con él el 10-dic).

**6-dic (mañana): etapa 4 casi entera (~88 %), programada y probada por partes, en 5 commits** (`573edbc`,
`ef2822c`, `e52153d`, `ba26441` y el de este CONTEXTO). Lo hecho:
- **4a.2-4a.4, 4b (el motor):** `core/services/respuesta_de_la_nube.dart` (`subirConfirmando`: alta y cambio piden
  de vuelta el id; un cambio sin la fila en la nube sube la fila entera; borrado y cambio solo con sesión;
  `queDijoLaNube` por código: 23503 padre, 42501/PGRST30x sin permiso, el resto rechazo; nunca se descarta por el
  texto). La cola: alta+borrado → borrado; borrado+cambio → borrado, o alta entera si la fila está acá;
  `markCompleted` da false si ya no estaba y cuenta lo confirmado (`SyncQueue.confirmadasDe`). Préstamos y clientes
  ya no borran su entrada de la cola. **Caída → 30 s fijos (10 veces), después la espera de siempre**; ocupado → 3 s;
  `ConnectivityService` lo decide un ping (`laNubeContesto`, `verificarLaNube`; reprueba cada 30 s solo en
  "no contesta", no en la web); volver de la nube sube y baja lo del cobro solo si hace más de 5 min.
- **4a.5-4a.6:** las cuentas que fallan tiran (barra, entradas, entregas) y se dice "No se pudo contar…"; la caja sin
  latido "esperando su primer aviso"; Recepción cuenta los borrados (con `evento_id` en el payload).
- **4c:** `core/services/avance_de_la_subida.dart` (`AvanceDeLaSubida`, `PalabrasDeLaSubida`): VENDER, "Lista para
  trabajar sin internet" y su detalle, la línea del equipo y "Lo de las cajas" en el panel. "Con internet" = la nube
  contesta (`online`).
- **4a.1 (la central):** `core/services/misma_fila.dart`; la tablet manda su fila (`EnLaNube.fila`) y la central la
  compara con la nube **en ese momento** (`confirmarContraLaNube`); después de subir se relee (`porId`); "agregar sin
  pisar" devuelve lo agregado; `loQueFalta` separa "las sube su tablet"; `filasDeLaFiestaEnteras` (tira); un error
  que no es de red se dice como es; la marca no se saca si llegó algo durante la vuelta.
- **4a.7-4a.10:** `LoDeCadaCaja.claves` (fila por fila; desconectada "a las 04:10 estaba todo"); la bajada no
  reabre una caja cerrada (`cajaQueNoSeReabre`); **la comprobación final** (`central/comprobacion_con_la_nube*.dart`,
  `comprobacionConLaNubeProvider`, null salvo en la app): al vaciarse la cola, lo de las cajas de este equipo que la
  nube no tiene vuelve a la cola ("Todo subido · comprobado con la nube a las 23:41"); fuera `clearQueue` y
  `sanitizeLegacyData`; los dos `tool/` copian la cola antes de vaciarla.
- Pruebas nuevas: `subida_confirmada_test`, `conectividad_prueba_sola_test`, `avance_de_la_subida_test`,
  `comprobacion_con_la_nube_test`, y casos en `subida_de_lo_de_otros_test`, `lo_de_cada_caja_test`,
  `sync_en_reposo_test` (6 y 6b). `NubeDePrueba` devuelve lo escrito (y guarda con `guardaLoEscrito`).
- **Falta de la etapa 4, en orden:** 4d (`test/barra_por_la_nube_test.dart`: el OK del cierre, LAS CAJAS y el stock
  de las dos barras por la nube que guarda; el apartado del celular compartiendo wifi en la guía); 4e (las roturas
  `tool/roturas_subida_de_verdad.txt`, la captura `tool/subida_muestra_test.dart` para mandarle, la suite entera).
  Después, la etapa 5 (la noche simulada) y la 6.

**Dónde quedamos (5-dic, casi medianoche): ~80 %. Etapas 1, 2 y 3 hechas, probadas, guardadas y subidas a GitHub; nada
publicado.** Lo próximo es la **etapa 4, en modo plan** (el usuario pidió retomar en un chat nuevo en modo plan).
Plan aprobado el 5-dic: `C:\Users\lover\.claude\plans\ya-mas-o-menos-glimmering-dragonfly-of-ab51e315-c56e-4476-8c9a-7af9e7b19b2a.md`.
Tiene que estar **publicado e instalado en todos los equipos antes del 12-dic** (Buena Vista, en el campo; Puerto Viejo
el 19-dic): publicar a más tardar el 10. Va en la **6.9.14**, junto con la central de la puerta que no se corta
(`374419d`, `docs/CONTEXTO_CENTRAL_SIN_CORTES_2026-12-05.md`). **Sin SQL ni migración** (la base sigue en la v89).

**Cómo se cuenta el avance** (avisarle al empezar y al terminar cada etapa, con el % y si todo va bien): diagnóstico 5 ·
etapa 1 (el stock) 25 · etapa 2 (el cierre) 15 · etapa 3 (la central en el celular y la subida de lo de todos) 35 ·
etapa 4 (con internet) 5 · noche simulada, capturas y publicar 15. **Ojo:** en el chat se le dijo 58 % al cerrar la
etapa 2 por un error de cuenta (era 45 %); se le corrigió.

**Lo hecho el 5-dic** (cada uno con su suite entera en verde y sus roturas a propósito atrapadas):
- Etapa 1 (`3204582`): el stock baja siempre de lo cargado. **Con esta versión instalada, la Técnica muestra el stock de
  verdad** (lo que "no bajó": es una cuenta, no hay datos que corregir); el simulacro con las 807 ventas dio igual que el
  SQL (CORONA −5).
- Etapa 2 (`78b09c7`): el cierre de la cajera con "Deberías tener…" y SÍ, ESTÁ / NO, TENGO OTRA CANTIDAD.
- Etapa 3a (`0b126aa`): la central sube lo de todas las cajas y cada tablet saca de su cola lo que ya subió ("Todo
  subido · por la central").
- Etapa 3b (`aaa5171`): el catálogo (productos, precios con el stock, recetas, recargo) viaja de la central a las tablets.
- Etapa 3c (`c19f433`, `931db5d`): la central en el celular Android del jefe (modo jefe) o de la encargada, "las dos"
  barras, servicio con aviso fijo, la página del iPhone en el APK. **Probada en el emulador de celular**, también con
  la pantalla apagada y Android dormido a la fuerza.
- Etapa 3d (`d87891a`, `51c6aa4`): por caja "todo está en este celular" / "faltan N por pasar" (también desconectada) y
  "Lista para trabajar sin internet" con los PIN y su detalle al tocarla. Probada en el emulador.
- Lo que el usuario entendió y confirmó: **él, con su celular en modo jefe, es la central; las tablets le pasan todo a
  su celular y su celular sube** (esa noche si tiene internet, o después, al abrir la app). Se le explicó qué hacer en
  Goya con internet antes de ir al campo (instalar la versión, bajar precios, stock y PIN en cada tablet hasta que la
  línea diga "Lista…" sin rojo, ensayar la central con el wifi compartido) y en el campo (prender la central, abrir las
  cajas **en el salón, nunca antes del mediodía**: una caja abierta antes de las 12 es de la noche anterior; antes de
  irse, cada caja "todo está en este celular"). No quiso la hoja impresa.

### Lo que faltaba el 5-dic (historia; lo vigente está en "EMPEZAR POR ACÁ")
1. **[HECHO el 6-dic, ver arriba] Etapa 4: con internet, que la subida no se trabe** (empezar en modo plan, con su OK):
   - **Que no se trabe** (lo pidió así: "la idea es que no se trabe y que suba"): con algo por subir y la nube "no
     disponible", probar cada 30 s (`connectivity_service.dart:31-59` no vuelve a probar solo; hoy puede tardar hasta 5
     min). Atacar la causa, no solo mostrarla.
   - **Que diga que está subiendo y el porcentaje** (pedido del 5-dic: "dice por subir y no sé si avanza o quedó
     trabado"). Donde hoy dice "por subir" o "subiendo" (la línea de VENDER, la del equipo en el panel de la central,
     cada caja en el panel, "Subiendo lo de las cajas: N" y el detalle de "Lista para trabajar sin internet"):
     - con internet, subiendo: **"Subiendo 12 de 40 · 30 %"** (la tanda arranca con lo que había por subir cuando
       empezó y crece si se suma algo; vuelve a empezar al llegar a cero);
     - si no avanza: con internet y sin subir nada por unos minutos, en rojo, **"No avanza desde las 23:10"**;
     - sin internet: **"Sin internet · 40 por subir: se suben cuando vuelva"** (esperando, no trabado).
     - Una sola cuenta para todos lados (por ejemplo `AvanceDeLaSubida`, pura, con su prueba) y las palabras en un solo
       lugar. Mostrarle la captura antes de cerrar la etapa.
   - Comprobar en el sandbox, con la nube de prueba, el OK del cierre, LAS CAJAS y el stock de las dos barras por la
     nube; y anotar cuántos equipos acepta su celular compartiendo wifi (suele ser 10).
2. **La noche simulada con TODO lo nuevo** (pedido del 5-dic: "al final de todas las etapas probá una noche simulada con
   todo lo nuevo en la app, también las teles con lo nuevo más esto de la barra"): la puerta con las dos teles y los
   celulares (la central que no se corta, `tool/central_sin_cortes_sandbox_test.dart` y lo de la 6.9.12) y la barra con
   la central en el celular, tablets sin internet, cierres con "Deberías tener…", la subida por la central y el stock
   total. Con capturas por rol. Lo de Android, en el emulador de celular (`Medium_Phone_API_36.1`, ~500 MB libres: el
   APK de prueba se arma moviendo `build/puesto` aparte y volviéndolo a poner; `Recepcion_Tablet` no tiene lugar).
3. Capturas para él, la suite, **una revisión independiente**, la foto de la mora "antes de 6.9.14" y publicar con él
   (a más tardar el 10-dic). **El APK crece**: ahora lleva también `build/barra_pagina` (~59 MB sin comprimir); el de
   prueba x86_64 salió de 105 MB. Antes de armar el instalador después de una ventana de prueba, borrar `build\windows`,
   `build\flutter_assets`, `build\puesto`, `build\barra_pagina` y `.dart_tool\flutter_build`.
4. Después de instalar: probarlo con **su celular de verdad y su wifi compartido** (no se puede desde acá).
5. **Las 4 cajas de la Técnica cerradas con $0 contado** siguen así en la nube (cada cierre dice que falta todo el
   efectivo). No se corrigen: solo si él trae lo contado de cada caja, con DRY-RUN y su OK. Él aclaró que lo que le
   importaba era el stock que no bajó (ya resuelto por la etapa 1).
6. **Aparte, sin aprobar:** el consumo personal (una venta en $0 con `consumo_de` en sus renglones, la cajera sola,
   vale marcado). Con la etapa 1 ya baja del total como una venta.

**Cómo se trabaja acá:** `bash tool/suite_por_tandas.sh build/<carpeta>` (sin escribir en lib/ ni test/ mientras corre;
la tanda 3 tarda ~7 min por "las cinco apariencias se dibujan en la tele") y `bash tool/romper_una_regla.sh
tool/roturas_<algo>.txt` (para esperar una corrida, no buscar `romper_una_regla` con un bucle de bash: se encuentra a
sí mismo; una rotura no puede dejar el archivo sin compilar). La huella de la base antes y después:
`python -I tool/huella_de_la_base.py build/huella_antes.txt` y `--comparar`. En el emulador: `tool/celular_central_prueba.dart`
(`--dart-define=auto=true`) y `tool/tablet_contra_el_celular_test.dart --dart-define=central=127.0.0.1:8797
--dart-define=caja=N` con `adb forward tcp:8797 tcp:8797`.

## La auditoría del 6-dic: lo que hoy se da por subido sin estarlo
Dos revisiones del código (la cola y el motor; la central y la tablet). [V] = seguido en el código.
**La central** (`central/subida_de_lo_de_otros*.dart`, `subidor_de_lo_de_otros.dart`, `cliente_de_la_central.dart`):
- [V] `faltan` cuenta como hechas las filas "no se toca" (`subida_de_lo_de_otros.dart:146-150, 269`) → "todo en la nube"
  y `_marca.sacar` (`subidor:177-179`). Caso: caja abierta con internet, `ponerCambio` sin internet → nunca sube por la
  central (la tablet la conserva).
- [V] `agregarSinPisar` (`upsert ignoreDuplicates`, `_de_la_app.dart:32`) confirma aunque la nube conserve otra versión
  (el test `subida_de_lo_de_otros_test.dart:78-87` lo deja asentado). Anulaciones con id fijo por venta
  (`anulacion_barra.dart:82`): dos anulaciones distintas de la misma venta → la tablet saca la suya y no sube nunca.
- [V] Una central con una versión anterior sube la fila recortada (`barra_local.dart:772-779`, `sync_engine.dart:4150`)
  y la confirma con el mismo `updated_at` → la tablet nueva saca su fila completa.
- [V] Nadie relee lo escrito; `poner` pisa sin condición; la memoria `_confirmadas`/`_noSeTocan` es solo RAM y nunca se
  revalida.
- [V] `_leer` devuelve `[]` ante un error (`barra_local.dart:43-49`) → `faltan` 0 → "todo en la nube" y se saca la marca.
- [V] `faltan` usa las filas leídas al empezar la vuelta; `pedir` marca sin esperar y la vuelta en curso desmarca.
- [V] "Todo está en este celular" compara cantidades (`lo_de_cada_caja.dart:63-66`; una anulación de más tapa un vale
  que falta) y queda fijo con la tablet desconectada.
- [V] La bajada (`_pullTable`, `sync_engine.dart:2795-2800, 2906-2910`) puede volver a abrir en la central una caja que
  tiene cerrada.
- Menores: `subioPorLaCentral` nunca se apaga (`cliente:443`); `markCompleted` da true si la entrada ya no estaba
  (`sync_queue.dart:263`); `null == null` en `updated_at` (`barra_local.dart:892`, `subida_de_lo_de_otros.dart:161`);
  cualquier error de la nube se muestra "Sin internet" (`subidor:50, 183`); quien sepa un PIN de cajera puede hacerse
  pasar por la central (anotado, fuera de esta etapa).
**El motor y la cola** (`core/services/sync_engine.dart`, `core/database/sync_queue.dart`):
- [V] `update` y `delete` sin `.select()` (`sync_engine.dart:2450-2474`; `invitados_repository.dart:602-608`): un 2xx
  con 0 filas se da por subido. Caso: la Tele 2 tiene invitados que le pasó la Tele 1 (`guardarDeOtraTele`, sin cola) y
  todavía no están en la nube → el ingreso marcado en la Tele 2 se pierde. Con la sesión vencida (anónima) la RLS
  `authenticated` filtra los UPDATE y DELETE en silencio.
- [V] Cualquier error con "violates" va al camino del padre que falta (`:2306-2327`): `markPaused` sin sumar intento
  (nunca "trabada") y `_attemptSelfHealing` vuelve a encolar el padre local como INSERT (`:2389-2394`), que pisa en la
  nube lo de otra PC. Incluye RLS 42501, UNIQUE 23505 y CHECK 23514.
- [V] Descarte por texto `'unique'`/`'duplicate'` (`:2333-2338`, `:4508-4511`): un 42P10 se descartaría como subido.
- [V] `enqueue`: alta + borrado se anulan (`sync_queue.dart:113-122`) aunque el alta pueda estar subiendo; borrado +
  cambio queda cambio (`:128-130`) y la fila resucita.
- [V] Préstamos y clientes borran su entrada de la cola sin `leidaCon` (`prestamos_alquiler_repository.dart:293-300,
  488-500`; `clientes_repository.dart:271-276`).
- [V] Las cuentas que fallan dan 0 → "Todo subido": `pendientesDeLaBarra` (`barra_local.dart:965-967`), `ventasSinSubir`
  (`:193-196`), `entradas_local.dart:697-699, 722-724`, `familiasSinSubir`; valores iniciales "Todo subido"
  (`panel_central_barra.dart:484`) y caja nueva "al día" (`central_barra.dart:919`).
- [V] Recepción no cuenta los DELETE pendientes (JOIN con la tabla local: `invitados_repository.dart:225-227`, sillas,
  nombres).
- [V] Código que vaciaría la cola: `clearQueue`, `sanitizeLegacyData` (sin uso); `tool/fix_mesa_sync_de_un_alumno.dart:135`
  y `tool/reconciliar_rotulos_mora.dart:473` (borran la cola entera de la base real, sin copia). `scripts/descartar_cola.dart`
  y `scripts_ver_cola.dart` (sin guardar en git) apuntan a `Documents\JuniorEventos` (sin espacio), que la app no usa.
- [V] Las trabadas (10 intentos) nunca se descartan y se cuentan; pero las que esperan al padre o van por `markPaused`
  nunca llegan a trabadas, y una entrada de `eventos` trabada deja esperando lo de barra y entradas de esa fiesta.
**Por qué se traba** (otra revisión): `esperaCreciente` llega a 5 min y cada fallo la estira (`sync_engine.dart:869-896`);
`ConnectivityService` no vuelve a probar solo y nadie le avisa (`connectivity_service.dart:31-59`); `flushPending` ocupado
no arma reintento (`:946`); la central no reintenta sin "online" (`subidor:170`). Diseño revisado: el estado de la nube lo
decide un ping (`laNubeContesto()` / `verificarLaNube()`), re-ping cada 30 s solo en "no contesta" (no en la web), y
volver de "la nube" (no de la red) sube y baja lo del cobro solo si hace más de 5 min.

## Etapa 3a, programada (5-dic a la noche): la central sube lo de todas las cajas
Sin SQL ni migración. Lo que hay:
- **`central/subida_de_lo_de_otros.dart`** (`SubidaDeLoDeOtros`, la cuenta): sube en tandas de 200 las filas de la
  fiesta de `tablasDeLaRed` que **no** están en la cola propia (`idsEnLaCola`). Lo que solo agrega
  (`tablasQueSoloAgregan`) va con `agregarSinPisar` (`upsert(ignoreDuplicates: true)`). Una caja: `cajaParaSubir`
  (sube si la nube no la tiene o la tiene abierta y acá cerrada; "ya está" si cierre, contado, diferencia, nota y
  cambio coinciden; si no, no se toca). Un reparto: `repartoParaSubir` (solo si falta; igual = confirmado; distinto,
  no se toca). Recuerda en memoria lo confirmado (con su `updated_at`) y lo que no se toca: la vuelta siguiente no
  manda lo que sigue igual. `confirmadasDe` contesta lo que pregunta una tablet.
- **`central/subidor_de_lo_de_otros.dart`** (`SubidorDeLoDeOtros`): sin reloj en reposo. Da una vuelta cuando la
  central recibe algo (`pedir`, con 3 s de demora), al prenderla, al abrir la app con algo anotado (`alArrancar`, desde
  `OperationalSyncCoordinator`) y cuando vuelve internet (`alVolverInternet`). La fiesta queda **anotada** en las
  preferencias (`MarcaDeLoDeOtrosGuardada`, clave `barra_lo_de_otros_por_subir`) hasta que todo está en la nube: la
  central de anoche sube aunque se haya reiniciado. Si la nube no contesta, reintenta (30 s, 1, 2, 5 min).
  `EstadoDeLaSubida.enPalabras`: "Lo de las cajas: todo en la nube", "Subiendo lo de las cajas: N", "Sin internet: lo
  de las cajas queda guardado acá (N)" (en el panel de la central, `central_barra_subida`).
- **`central/subida_de_lo_de_otros_de_la_app.dart`**: la nube de verdad (`NubeDeLaSubidaSupabase`, con
  `SyncEngine.filaParaLaNube`, la misma limpieza que lo propio) y **`subidorDeLoDeOtrosProvider`, que es null salvo en
  la app**: `main.dart` lo reemplaza con `subidorDeLaApp`. Así ninguna prueba ni ventana de prueba le pide nada a la
  nube (`test/central_sube_lo_de_todos_test.dart` lee `main.dart`).
- **El protocolo** (en `CentralBarra` y `ClienteDeLaCentral`; una versión anterior los ignora): la central avisa
  `{t:'subio'}`; la tablet con algo en su cola pregunta `{t:'porSubir', filas:[{tabla,id,u}]}` (al aviso y cada 30 s);
  la central contesta `{t:'enLaNube', …}` y la tablet lo saca de su cola con `BarraDeLaRed.sacarDeLaCola` (en
  `BarraLocal`: solo la entrada con el mismo `updated_at`, por `SyncQueue.markCompleted(leidaCon:)`). VENDER dice
  **"Todo subido · por la central"** (`TextosDeLaCaja.de(porLaCentral:)`, `subioPorLaCentral`).
- **`EnLaNube`** vive en `filas_de_la_red.dart` (es lo que viaja).
- Pruebas: `test/subida_de_lo_de_otros_test.dart` (19: la cuenta y el subidor), `test/cola_de_la_tablet_test.dart`
  (4, SQLite de verdad), `test/central_sube_lo_de_todos_test.dart` (7, la central y una tablet por loopback), y las
  roturas de `tool/roturas_central_sube_lo_de_todos.txt` (**16 de 16 atrapadas**; resultado en `build/`).
- **Lo que no hace:** una caja que la nube tiene cerrada y distinta, o un reparto que el jefe cambió, no se toca (lo
  sube el equipo que lo hizo). La tablet que nunca más se conecta a la central y nunca tiene internet: lo suyo está en
  la nube igual (lo subió la central), pero su cola no se entera.

## Etapa 3b, programada (5-dic a la noche): el catálogo viaja de la central a las tablets
Sin SQL ni migración. Una tablet que no bajó el último precio lo recibe por el wifi del salón.
- **La central manda `{t:'catalogo', filas:{…}}`** (las cuatro de `tablasDelCatalogoDeLaPagina`: productos, precios con
  el stock, recetas y recargo; **nunca `barra_costos`**) a cada caja **al conectarse** y **cuando cambia**
  (`CentralBarra.difundirElCatalogo`, que no repite lo mismo). Lo lee de su base con `BarraDeLaRed.filasDelCatalogo`
  (también los productos de baja y las recetas apagadas: así la tablet se entera de que se apagaron).
- **Cuándo cambia:** el jefe guarda un producto, precio, receta o recargo en ese equipo (`BarraConLaRed` →
  `AvisoALaRed.cambioElCatalogo` → la central; `guardarCosto` no avisa), o baja algo de la nube (la central escucha
  `operationalSyncRevisionProvider` y, cada 3 s como mucho, vuelve a mirar).
- **La tablet guarda solo lo más nuevo** (`BarraDeLaRed.guardarDelCatalogo`: solo esas cuatro tablas, sin encolar,
  no si la tiene en su cola, y solo si `cambiaLaFila` dice que es más nueva) y solo lo de su fiesta. **Esa es la
  seguridad**, no el rol de quien prendió la central: una central con un precio viejo no pisa nada. Decidido así
  porque una central la prende solo quien puede (en Android, la 3c lo cierra al jefe y la encargada).
- Una versión anterior (tablet o central) ignora el mensaje.
- Pruebas: `test/central_manda_el_catalogo_test.dart` (6, por loopback) y el grupo "el catálogo que manda la central"
  de `test/cola_de_la_tablet_test.dart` (4, SQLite de verdad). Roturas: `tool/roturas_central_manda_el_catalogo.txt`
  (**9 de 9**).

## Etapa 3d, programada (5-dic a la noche): antes de irse, y antes de salir
Sin SQL ni migración.
- **"Todo está en este celular" / "Faltan 2 ventas y 1 cambio por pasar a este celular", por caja**, en el panel de
  la central (`_Caja`), también con la tablet desconectada (así se sabe antes de irse si se lleva todo). La cuenta es
  `LoDeCadaCaja` (`central/lo_de_cada_caja.dart`): la tablet cuenta lo de **sus** cajas (`device_id`) —las ventas, y lo
  demás: anulaciones, vales, pasos del cierre, retiros y cambio, la caja y si está cerrada— y lo manda cada 15 s
  (`{t:'tengo', cajas:{id:{v,o}}}`, `ClienteDeLaCentral.cuentaCada`); la central cuenta lo mismo en su base y guarda lo
  que le falta en `CajaConectada.faltan`. Lo que la central tiene de más (lo anuló la encargada desde su iPhone) no
  resta. Una tablet de antes no lo manda: queda lo de siempre ("2 ventas por subir"). El título del panel y el estado de
  cada caja bajan de renglón en un celular angosto (antes "CENTRAL PRENDIDA · LAS DOS BARRAS" se salía a 360 de ancho).
- **"Lista para trabajar sin internet" con los PIN:** `DatosSinInternetBarra.operadores` (cuenta los operadores
  activos del equipo, `AccesosBarra.contarOperadores`); sin internet y sin PIN, en rojo "no tiene los PIN de las
  cajeras: conectalo un momento a internet"; con internet, "todavía no está lista… se cargan en OPERADORES". **Tocar la
  línea** muestra "Para trabajar sin internet": los precios de N fiestas, los PIN de N personas, al día, lo que espera
  subir, en rojo lo que falta (`RenglonesSinInternet`, `mostrarQueTieneEsteEquipo`).
- **Después de escribir algo, la tablet vuelve a contar en el próximo latido** (cada 5 s; `_contarEnElProximoLatido`),
  sin esperar la vuelta de 15 s.
- Pruebas: `test/lo_de_cada_caja_test.dart` (7, con la central y una tablet por loopback y el panel a 360 de ancho) y
  `test/sin_internet_de_la_barra_test.dart` (5). Roturas: `tool/roturas_lo_de_cada_caja.txt` (**10 de 10**).
- **Probado en el emulador de celular** (5-dic, 23:53): con la tablet de esta PC conectada a la central del celular, al
  irse la tablet la caja quedó "desconectada · todo está en este celular"
  (`build/capturas_central_celular/4_todo_esta.png`). **Etapa 3d hecha: ~80 %.**

## Etapa 3c, programada (5-dic a la noche): la central en un celular Android
Sin SQL ni migración. En el campo la central puede ser el celular del jefe (en modo jefe) o de la encargada.
- **Quién la prende:** `ReglasDeLaBarra.prendeLaCentral` (jefe o encargada) y `centralSePrendeEn`
  (`central/central_en_el_celular.dart`): en la notebook, como siempre (no mira el rol); en Android, solo ellos, y
  prendida se sigue viendo aunque venza el modo jefe. `centralSePrendeAcaProvider` lo usa, con
  **`esteEquipoEsAndroidProvider`** (las pruebas lo reemplazan para hacer de celular). **Segunda llave** en
  `CentralDeLaBarra._prender` (solo desde el botón; reanudar no pregunta).
- **Que Android no la duerma:** `ServicioDeLaCentral.kt` (servicio en primer plano **"connectedDevice"**, sin el tope de
  6 horas de "dataSync"; aviso fijo "Central de la barra prendida"; bloqueos de CPU, wifi y multicast). Lo prende y lo
  apaga `mantenerLaCentralVivaProvider` (canal `junior_eventos/central` en `MainActivity.kt`), al prender y en
  `_soltar`. Permisos nuevos: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_CONNECTED_DEVICE`, `POST_NOTIFICATIONS` (se
  pide al prender; si lo niegan, anda igual), `WAKE_LOCK`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`. El panel ofrece
  **SACAR EL AHORRO DE BATERÍA** si la app lo tiene.
- **"Las dos"** (`kLasDosBarras`): una central para las dos barras; no dice de cuál es (`barra` null, `lasDos` true) y
  las tablets de las dos se enganchan enseguida. Queda recordado para cuando se reinicia (`CentralGuardada.barra`
  guarda "Las dos"). El chip "las dos" está también en la notebook.
- **La página del iPhone en el APK:** `copiarPaginaDeLaBarra` en `build.gradle.kts` (`build/barra_pagina` →
  `assets/barra_pagina`, con el freno si está a medio armar) y `PaginaDeLaBarraEnAndroid.preparar` (canal
  `copiarPagina`) antes de prender. **El APK crece** (la página son ~59 MB sin comprimir).
- **El panel en un celular:** dice "este celular", la dirección va en grande (`central_barra_direccion_grande`) y el
  texto pide dejarlo enchufado y con la app abierta.
- Pruebas: `test/central_en_el_celular_test.dart` (8) y `tool/roturas_central_en_el_celular.txt` (**10 de 10**). Ventana
  de prueba en Android: `tool/celular_central_prueba.dart` (con `--dart-define=auto=true` se prende sola, de las dos) y
  del otro lado `tool/tablet_contra_el_celular_test.dart` (con `adb forward tcp:8797 tcp:8797`).

## Etapa 3, el plan detallado (5-dic a la noche, para su OK)
Lo leído del código: la central guarda lo de las tablets con `BarraLocal.guardarDeOtroEquipo`, **sin cola** y sin
pisar lo que está en la cola propia; el motor sube con `upsert(payload)` (`sync_engine.dart:2448`); la nube le pone su
hora a `updated_at` (el trigger), así que la hora de la nube no sirve para comparar con la de una tablet; una caja
vive en un solo equipo (solo su tablet la cambia); y la tele ya saca su página del APK (`assets/puesto`, copiada por
`MainActivity.kt` a la carpeta de la app). En cuatro partes, en este orden (cada una cierra sola, con sus tests y
roturas):
- **3a · La central sube lo de todos (sirve también para la notebook).** En vez de una cola "de paso", **la central
  compara con la nube**: no hace falta tabla nueva ni migración, y aguanta que la central se reinicie o tenga internet
  días después.
  - Al recibir algo de otro equipo, la central anota "hay algo de otros por subir" para esa fiesta (en las
    preferencias del equipo, sobrevive a un reinicio). Con internet, sube las filas de la fiesta de `tablasDeLaRed`
    que no están en su propia cola, en tandas.
  - Lo que solo agrega (ventas, anulaciones, vales, cierres, retiros y cambio, movimientos del stock) va con
    `upsert(ignoreDuplicates: true)`: si ya estaba, no lo toca ni dispara nada.
  - **Una caja** se lee primero de la nube: se sube si no está, o si en la nube está abierta y acá cerrada. Si en la
    nube ya está cerrada, no se toca (la cerró su tablet con internet). **El reparto del jefe** (`barra_stock_barras`),
    solo si no está.
  - Lo confirmado se les avisa a las tablets conectadas (`tabla`, `id`, `updated_at`): cada una saca de su cola esa
    entrada solo si dice lo mismo (`markCompleted(leidaCon:)`; una caja, solo con el mismo `updated_at`). VENDER dice
    "Todo subido · por la notebook". Lo que no llegó a avisar, la tablet lo sube igual cuando tenga internet: repetido
    no rompe nada.
  - La central dice "Subiendo lo de las cajas: N" o "Todo en la nube".
- **3b · El catálogo viaja de la central a las tablets.** `tablasDelCatalogoDeLaPagina` (productos, precios con el
  stock, recetas, recargo; **nunca el precio de lista**) ya se le manda a la página del iPhone; se les manda también a
  las cajas al conectarse y cuando cambia, **solo si la central es de un jefe o una encargada**. La tablet lo guarda
  sin cola con un camino nuevo y angosto (solo esas tablas, solo si es más nuevo y no está en su cola).
- **3c · La central en un celular Android del jefe (modo jefe) o de la encargada.**
  - `centralSePrendeAcaProvider` se abre en Android solo para esos dos (regla nueva en `ReglasDeLaBarra`, y la
    segunda llave al prender). Una cajera sigue sin poder. Prendida, sigue aunque venza el modo jefe (como la notebook).
  - Al prender: "¿De qué barra? Barra 1 · Barra 2 · Las dos". "Las dos" la anuncia sin barra, y las tablets de las dos
    se enganchan enseguida (ya lo hace `EleccionDeCentral` con una central que no dice su barra).
  - Que Android no la duerma: un servicio en primer plano con la notificación fija "Central de la barra prendida" y
    los bloqueos de CPU, wifi y multicast (`MainActivity.kt`; permisos en el manifiesto y el de notificaciones), y el
    pedido de sacarle el ahorro de batería.
  - La página del iPhone adentro del APK, como la de la puerta (`build/barra_pagina` → `assets/barra_pagina`, con el
    mismo freno de Gradle si está a medio armar).
  - La dirección en grande, para escribirla a mano en VENDER si el wifi compartido no deja que la encuentren solas.
- **3d · Antes de irse y antes de salir.**
  - Cada caja le dice a la central cuántas filas tiene de cada cosa, y la central muestra por caja "Todo está en este
    celular" o "Faltan 3 ventas por pasar a este celular".
  - "Lista para trabajar sin internet" en BARRA: la fiesta, los precios, el stock y los operadores, con la hora en que
    bajaron, y en rojo lo que falta.
- **Pruebas:** la central con `NubeDePrueba` (tablet sin internet → central con internet → todo en la nube, la tablet
  "Todo subido", una caja cerrada no se pisa con la abierta, repetidos sin error, el enganche entre centrales); las
  roturas; la central en el emulador de Android (`Recepcion_Tablet`, pantalla apagada y la app atrás) con las tablets
  en esta PC; y después su celular en su casa (eso queda para él).
- **Si 3c no queda firme para el 10-dic, el 12 va la notebook** con 3a, 3b y 3d.

## Etapa 2, programada (5-dic a la noche): el cierre de la cajera dice cuánto debería tener
**Decisión del usuario (5-dic): la cajera deja de contar a ciegas.** En las 4 cajas de la Técnica se cerró con $0
contado y la encargada dio el OK igual.
- **`widgets/cerrar_caja_barra_screen.dart`, `_contar()`:** "Contá lo que tenés y fijate si está.", luego dos cuadros:
  - **"Deberías tener en efectivo" $X** (`_cuentas.efectivoEsperado`, "Con el cambio.", y `porQueDaNegativo` si da
    negativo);
  - **"Deberías tener en transferencia" $Y** (`_cuentas.transferencia`, "Lo que entró a Mercado Pago, con el recargo.").
    Sin ventas por transferencia no se pregunta ("No hubo ventas por transferencia.").
  - En cada uno, **SÍ, ESTÁ** (`cierre_efectivo_esta` / `cierre_transferencia_esta`) o **NO, TENGO OTRA CANTIDAD**
    (`…_otra`), que abre el casillero (`cierre_contado` / `cierre_transferencia`).
  - El botón (`cierre_cerrar`) se prende con los dos contestados: **PEDIR EL OK A LA ENCARGADA**, o CERRAR LA CAJA para
    la encargada en su propia caja. La confirmación muestra efectivo y transferencia en grande.
  - Lo que tiene que haber sale de la caja como está guardada (`_cargarLoQueTieneQueHaber`, al entrar). SÍ con lo
    esperado negativo cierra con 0.
  - Al recontar (la encargada pide que cuente de nuevo) se borra todo lo contestado.
- **La transferencia no tiene columna (sin SQL):** si dice otra cantidad, va al final de la nota con la marca
  "[Transferencia: tiene $ 1.300.000]" (`cuentas/lo_que_dijo_la_cajera.dart`: `notaConLaTransferencia`,
  `transferenciaQueTiene`, `sinLaMarca`). Se lee también después de "Aceptó: Romi". Una versión anterior ve la marca como
  texto de la nota.
- **El cartel del OK (`widgets/ok_del_cierre.dart`):** arriba, en una línea, `LoQueDijoLaCajera.resumen`: "Tino dice que
  tiene todo" (verde) o "Tino tiene $ 20.000 menos en efectivo y $ 1.000 de más en transferencia" (rojo); el renglón
  "Dice que tiene" en la transferencia, y la nota sin la marca.
- La espera del OK sigue sin mostrar plata. VENTAS de la cajera sigue sin plata.
- **Tests:** `test/lo_que_dijo_la_cajera_test.dart` (nuevo), `test/barra_cerrar_test.dart` (el flujo nuevo con
  `contestar`; SÍ en las dos; otra transferencia queda en el pedido), `test/modo_barra_cerrado_test.dart` (la regla
  nueva: `_contar` muestra el esperado y la transferencia, sin lo vendido ni el papel) y `test/cierre_con_retiros_test.dart`
  (exime `lo_que_dijo_la_cajera.dart`, que compara y no muestra). Todos en verde el 5-dic. Roturas en
  `tool/roturas_cierre_deberias_tener.txt` (8 de 8 atrapadas, 5-dic). La muestra `tool/barra_cierre_muestra_test.dart`
  ya va con el flujo nuevo.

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
