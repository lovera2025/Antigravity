# La 6.9.13: el plano en papel completo, y sacar mesas y sillas con la devolución (3-dic-2026)

**PUBLICADA el 3-dic-2026 como la 6.9.13** (ver "Para retomar"). Es la entrada de la 6.9.13, que salió **toda junta**: el plano en papel y sacar mesas y sillas con la
devolución de lo pagado (las dos programadas y probadas el 3-dic). Plan del plano en papel:
`C:\Users\lover\.claude\plans\decime-donde-nos-quedamos-unified-nygaard-of-6bcce634-9a1a-4ded-8ebb-a186b954a219.md`.
Plan de sacar mesas: **`docs/PLAN_SACAR_MESAS_Y_DEVOLUCIONES_2026-12-03.md`** (con "Lo que ya se sabe del código" al
final).

## Para retomar en otro chat

**PUBLICADA el 3-dic a las ~13 hs, con el usuario** ("todo entra entonces? si es así publica ahora mismo"; antes dio
el OK a los planos de las 9 fiestas: "Sí, están bien"). Cómo se publicó:
- Ningún nombre real en lo agregado desde `v6.9.12` (9.941 renglones contra la lista: 0 nombres completos; solo dos
  apellidos comunes en nombres inventados de las pruebas).
- Foto de la mora "antes de 6.9.13": `4601aee5…` (656). Contra "después de 6.9.12" (`569bafc0…`): **nada
  sospechoso**, 11 fichas tocadas por cobros.
- **El SQL `20261203120000_devoluciones.sql`, corrido** (la primera vez el conector no contestó; se miró que no hubiera
  quedado nada y se corrió de nuevo): conteos iguales antes y después (6.372 pagos, 656 contratos, 286 cajas, 19
  movimientos); la tabla vacía, con RLS, una policy, sus dos disparadores, 5 índices y fuera de Realtime; probada con
  una escritura que se deshace sola (con usuario escribe, la hora se pone sola al insertar y al cambiar, un anónimo no
  ve nada).
- El armado de cero (borrados antes `build\windows`, `build\flutter_assets`, `build\puesto`, `build\barra_pagina` y
  `.dart_tool\flutter_build`): `ISCC` con 431 archivos, sin `kernel_blob.bin`, las dos páginas con 146 archivos cada
  una y sus tres letras; `Setup Junior Eventos v6.9.13.exe` (42.835.624) y los dos APK firmados (88.539.418 y
  88.071.850). Registro en `build/armado_6913/`.
- Commit de la versión `885f700` (`6.9.13+88`), tag `v6.9.13`, release "Junior Eventos 6.9.13" (el último) con
  `Setup.Junior.Eventos.v6.9.13.exe`, `Junior.Eventos.v6.9.13.apk` y `Junior.Eventos.v6.9.13.32.bits.apk`; novedades
  **"El plano impreso sale completo, en hoja horizontal o vertical, y nuevas capacidades en el modo jefe"** (sin nombrar
  las devoluciones: las novedades las ve cualquiera).
- La web: `build\web` (151) a `.vercel\output\static`, `npx vercel deploy --prebuilt --prod`; `version.json` dice
  6.9.13 / 88.
- **No se hizo el recorrido con el mouse** (pidió publicar ya): LIBERAR está probado con la pantalla del plano montada
  en las pruebas, no a mano. Las capturas de sacar mesas no tuvieron un OK propio: publicó con "si es así publica".

**Lo que falta, en orden:**
1. Que la instale (las PCs van de la **v88 a la v89**, probado sobre una copia; las notebooks, las tablets y las teles)
   y avise.
2. **No usar SACAR, SACAR Y DEVOLVER ni LIBERAR SUS MESAS hasta que todas las PCs tengan la 6.9.13**: una 6.9.12 lee la
   devolución como un cobro raro.
3. La foto de la mora "después de 6.9.13" contra `4601aee5…`.
4. Las preguntas de abajo (Rotonda "26, 41" y la familia de baja del 7-dic).

**Dónde estaba antes de publicar (3-dic, noche).** La 6.9.13 lleva dos cosas, **las dos programadas y probadas, sin publicar**:
- **el plano en papel**, completo, en hoja horizontal o vertical (`c85e121`; el detalle, abajo). **Con su OK** a las
  hojas de las 9 fiestas (3-dic: "Sí, están bien");
- **sacar mesas y sillas con la devolución de lo pagado** (plan: `docs/PLAN_SACAR_MESAS_Y_DEVOLUCIONES_2026-12-03.md`;
  la maqueta `docs/maqueta_sacar_mesas_y_devoluciones_2026-12-03.html` la aprobó: "Mandale"; preguntó si iba a tener
  la forma de la app: **sí, la maqueta era un boceto de qué va y qué dice**).

La 6.9.12 está instalada en todos los equipos y cerrada (foto "después" `569bafc0…`, nada revivió).

**Lo que decidió el usuario el 3-dic:**
- a una familia de baja se le liberan las mesas desde su tarjeta del PLANO (LIBERAR SUS MESAS);
- una adicional o sillas extra **ya pagadas se pueden sacar, y la plata se devuelve**;
- la devolución **sale de la caja donde entró, cada caja lo suyo**, nunca de la de hoy;
- **una caja cerrada queda como cerró**, con una línea más: "Devuelto el dd/mm: $X";
- las sillas extra pagadas van igual que las mesas;
- **SACAR hace todo en el momento**, con su cartel, como ANULAR del plano (no espera a GUARDAR);
- una tabla nueva, `devoluciones` (v89, con su SQL; solo se agregan filas);
- **se publica todo junto en la 6.9.13**, con él presente.

**Lo programado (commits del 3-dic a la noche, todos subidos):**
- **los CHECK de la nube**: `pagos_contrato_alumno` no tiene ninguno (solo PK, FK y los dos disparadores de
  `updated_at`): un renglón en negativo entra. `sesiones_caja.id` y `pagos.sesion_caja_id` son **texto**, no uuid;
- **Parte A, LIBERAR SUS MESAS** (`3d11faf`): `CambiosDeMesa.liberarDeBaja` + `motivoBaja` (un "mover" sin mesas
  después); `deshacer` lo rechaza ("si vuelve, se le da mesa con DAR MESA"); `_liberarDeBaja` en la pantalla del plano
  (por `_cambiarMesas`, con el motivo fijo, solo con internet y `conDeshacer: false`); el botón `liberar_de_baja` en la
  tarjeta (apagado con `kSoloEnModoJefe`). Los textos que decían "sacásela en Editar alumno" dicen "liberá sus mesas
  desde su tarjeta". `tool/plano_prueba.dart` trae una familia de baja (CHAJA) con "Familias con mesa";
- **la cuenta, `SacarMesas`** (`0dbf748`, `eventos/services/sacar_mesas.dart`): las filas de la sección,
  `sacarAdicional`, `sacarNumeroDeMas`, `sacarSillas`, los frenos y los pedazos por caja. **Lo que se devuelve es lo
  pagado de más** (de las mesas: lo que pasa lo que cuestan las que quedan; si queda otra sin pagar, nada). **Los
  cobros se recorren primero los de la mesa de número más alto y, de cada una, del más nuevo al más viejo**; el
  concepto del renglón es "Devolución Mesa Extra N" con **el N del cobro que devuelve** (o sin número) o "Devolución
  Sillas extra". `maxMesaNumeradaEnPagos` ya no cuenta una mesa devuelta y `reconciliarDesdePagos` resta la devolución
  de su mesa: **la cantidad de mesas no vuelve a subir sola**. Frenos: la principal nunca; una mesa **fijada en el
  plano** ("se suelta desde el PLANO"); **las entradas ya compradas** (lo comprado aparte contra
  `RetiroEntradas.entradasDe(ficha como queda).aComprar`: **una silla extra da 1 entrada, no 2** como decía el plan);
  las sillas que ya no entrarían; las personas que no entrarían; sin pagos leídos; y, para que nada quede raro, que
  los pagos sigan diciendo la misma cantidad de mesas y que lo pagado no pase el total. `BajaDeAdicional.de(al,
  conPagos: true)`;
- **el guardado** (`ee63e59`): `ContratosRepository.sacarDelContrato` (una transacción: el N° de mesa con su renglón
  de `mesas_movimientos`, la ficha, un renglón en negativo por pedazo **en la caja y con la fecha de su cobro** y
  `created_at` de ahora, y las filas de `devoluciones` con el mismo acto). Tabla `devoluciones` (v89,
  `models/devolucion.dart`, `DevolucionesRepository`, en el motor con lo del cobro) y el SQL
  `supabase/migrations/20261203120000_devoluciones.sql` (**sin correr**);
- **la lectura** (`da5ae2c`): la caja de aquel día (`DevolucionEnLaCaja`, `FinanzasRepository.devolucionesDeSesiones`,
  `DatosCierreSesion.devoluciones` y `devueltoDespues`: la pantalla del cierre, el cartel de cerrar caja, el ticket del
  día y la hoja A4). **Con la caja cerrada** queda como cerró y suma "Devuelto el 03/12: $ 35.000 · Mesa adicional de
  APELLIDO · efectivo. La caja queda como cerró."; **con la caja abierta** va en DEVOLUCIONES (rojo) y resta de lo que
  tiene que haber. `esDelMismoCobro` nunca junta una devolución (si no, el recibo reimpreso la metía: lleva la fecha del
  cobro), `PagoAlumno.desdePagos` no la cuenta como pago (si no, devolver contaba como "pagó después del sorteo"), el
  Estado de cuenta la marca `es_devolucion`, y **un cobro ya devuelto o la devolución misma no se anulan ni se les
  cambia la fecha o el medio** (`FinanzasRepository.frenarSiEsDeUnaDevolucion`);
- **el adaptador y el papel** (`051126f`): `SacarMesasDeLaApp` (`sacar_mesas_de_la_app.dart`, con `PuertosDeSacar`):
  solo en modo jefe, con internet, sin mesas de la otra PC por bajar, después de `bajarParaLosLugares` y **si la
  cuenta da lo mismo que se mostró**; después rehace la cuenta, anota lo que se le bajó (`lugaresVistos`), deja la
  puerta al día y sube. El COMPROBANTE DE DEVOLUCIÓN (`eventos/pdf/comprobante_devolucion_pdf.dart`): media A4 con la
  forma del recibo ("Devolví a", "TOTAL DEVUELTO"), sin firmas; `ContenidoDelRecibo` sumó `rotuloDelNombre` y
  `rotuloDelTotal`;
- **la pantalla** (`6dd9d14`): `widgets/mesas_y_sillas_del_contrato.dart` (la sección y su cartel), incluida en
  `modal_alumno_premium.dart` solo al editar; **después de sacar, Editar alumno se cierra con `FichaParaReabrir` y la
  fiesta la vuelve a abrir con lo nuevo** (`_mostrarModalEditarAlumno`); el − de Mesa Extra o de Sillas, si lo que
  baja (de lo guardado) tiene número o pagos, manda a la sección (`_mandarALaSeccion`). En el Estado de cuenta la
  devolución va en rojo y REIMPRIMIR saca su comprobante con COPIA (`_reimprimirDevolucion`).

**Lo probado:**
- las pruebas nuevas: `test/liberar_de_baja_test.dart`, `cambios_de_mesa_test` (grupo de la baja),
  `sacar_mesas_test` (17), `sacar_del_contrato_en_la_base_test` (SQLite de verdad: todo o nada),
  `sync_tablas_v89_test`, `devoluciones_en_la_caja_test` (la caja cerrada y abierta, y los frenos),
  `comprobante_devolucion_test`, `sacar_mesas_de_la_app_test`, `mesas_y_sillas_del_contrato_test` (montada, también a
  360 de ancho); las guardianas (`solo_modo_jefe_test`, `puerta_sigue_al_salon_test`);
- **la migración v89 sobre una copia de la base real** (`tool/verificar_migracion_v89_test.dart`, 3-dic): las 129
  tablas, índices y triggers iguales, `devoluciones` nueva y vacía, ida y vuelta 88↔89 sin perder nada;
- **el simulacro** (`tool/simulacro_sacar_mesas_test.dart`, informe con nombres en `build/`): 211 familias con mesa
  adicional o sillas extra; **176 devoluciones de verdad en la copia, 0 problemas** (ninguna mora cambió, el saldo da
  con los pagos, la cantidad de mesas no volvió a subir, ninguna caja cerrada cambió lo que tenía que haber y todas
  suman su línea). Frenos encontrados: 25 mesas fijadas en el plano y 15 con sillas que no entrarían;
- **para contarle**: en 56 pedazos la plata viene de **cobros viejos, de antes de las cajas** ("sin caja"): esos no
  salen en ninguna caja, solo en Finanzas de aquel día.

- **la revisión independiente (3-dic, noche) encontró 10 cosas, todas arregladas** (`62f96cd`, con sus roturas en
  `tool/roturas_sacar_mesas_revision.txt`):
  - el Estado de cuenta juntaba el cobro y su devolución como un "mixto" (misma fecha, distinto medio):
    `esParMixtoPlan` no junta una devolución;
  - cambiar la fecha tildando **otra** línea del mismo cobro movía la mesa ya devuelta fuera de su caja: se frenan
    también las líneas hermanas;
  - el freno de anular o cambiar dependía de que bajara la fila de `devoluciones`: ahora también mira **el renglón en
    negativo** (misma fecha, misma caja, misma clase mesa/silla; una línea de la base nunca se devuelve), y
    `frenarSiEsDeUnaDevolucion` relee la línea entera si le falta algo;
  - el − de Editar alumno miraba lo guardado: ahora mira el contador (`ahora:`), también en el segundo −, y sin los
    pagos todavía usa lo que dice la ficha;
  - "Generar Recibo" (`getUltimosPagosLote`) y lo cobrado de una sesión (`totalCobradoSesion`) no cuentan la
    devolución; REIMPRIMIR de Finanzas sobre una devolución dice que su comprobante va desde el Estado de cuenta;
  - el saldo de la ficha se recortaba en 0 antes de sumar lo devuelto;
  - **si una devolución anterior no bajó entera de la otra PC** (está el renglón pero no su fila de `devoluciones`),
    no se saca (`renglonesDeDevolucion`); y antes de guardar se baja también `devoluciones`, el plano, las ventas de
    entradas y las cajas (`SyncEngine.bajarParaSacar`);
  - **de la caja abierta de otra PC no se devuelve** ("que la cierren primero"); de una caja ya cerrada, el renglón
    va **un segundo después de su cierre si el reloj de esta PC estuviera atrasado** (`horaPorCaja`): así una caja
    cerrada queda siempre como cerró, sin comparar relojes de dos PCs a ciegas;
  - el cartel ya no dice "la caja de hoy no se toca" y el rótulo del motivo no se corta en el celular.

**Lo hecho después de la revisión (3-dic, noche, ~90 %):**
- **las roturas a propósito, 42 de 42 atrapadas**: `tool/roturas_sacar_mesas.txt` (31) y
  `tool/roturas_sacar_mesas_revision.txt` (11). La R6 ("Generar Recibo" junta la devolución con el último cobro) no se
  atrapaba: la prueba de `sacar_del_contrato_en_la_base_test.dart` ahora devuelve la silla del cobro más nuevo
  (`ed385dd`);
- **la suite entera** (`bash tool/suite_por_tandas.sh`): 7.693 pruebas; la única que falló fue
  `salto_a_la_tele_2_test`, por la carga de la máquina (sola pasa 3 de 3);
- **las capturas, mandadas** (`tool/sacar_mesas_muestra_test.dart`, en `build/capturas_sacar_mesas/`, fuera de git):
  la tarjeta del plano con LIBERAR, la sección de Editar alumno, los carteles de SACAR Y DEVOLVER y SACAR SILLAS (en la
  PC y en el celular), la caja cerrada con "Devuelto el…" y el comprobante. **Falta que las mire y dé el OK.**

**Lo que falta, en orden:**
1. Que el usuario mire las capturas y dé el OK (si pide cambios, se hacen y se vuelven a sacar).
2. El recorrido con el mouse en `tool/plano_prueba.dart` (LIBERAR en CHAJA), con la huella de la base antes y después
   (`python -I tool/huella_de_la_base.py`, `--comparar`). Editar alumno no tiene ventana de prueba: queda cubierto por
   la prueba montada y las capturas.
3. Publicar la 6.9.13 con él: foto de la mora "antes", **el SQL de `devoluciones` con su OK** (conteos iguales y una
   escritura de prueba que se deshace sola), la versión (`6.9.13+88`, novedades a elegir con él), el instalador (antes,
   borrar `build\windows`, `build\flutter_assets`, `build\puesto`, `build\barra_pagina` y `.dart_tool\flutter_build`),
   el release con el Setup y los dos APK, y la web. Las PCs van de la v88 a la v89 (probado sobre una copia). **No usar
   SACAR, las devoluciones ni LIBERAR hasta que todas las PCs tengan la 6.9.13.** Después, la foto "después".

**Lo que no se probó:** el − de Editar alumno que manda a la sección se probó en su cuenta pura
(`menosDeMesaVaPorSacar`, `menosDeSillaVaPorSacar`), no con la ventana de Editar alumno montada (es enorme); la caja de
hoy con una devolución se probó en los datos, no con la pantalla del cierre montada; `totalCobradoSesion` y
REIMPRIMIR de Finanzas sobre una devolución no tienen prueba propia; nada contra la nube de verdad.

**Para contarle:** en 56 pedazos del simulacro la plata viene de cobros de antes de las cajas ("sin caja"): esos no
salen en ninguna caja, solo en Finanzas de aquel día. Y una silla extra da 1 entrada, no 2 como decía el plan.

**Para preguntarle en el camino** (no frena): en una familia de Rotonda la ficha pasó de "26, 41" a "41" (se fue la
principal), ¿fue a propósito?; y la familia de baja con mesa en la fiesta del 7-dic, ¿LIBERAR cuando esté instalada?

## El plano en papel (lo hecho)

**Qué pidió.** El plano impreso de la Técnica (fiesta del viernes 4-dic) "se nota todo cortado": terminaba en la
última fila de mesas (el papel decía "el hormigón sigue 11 m más hacia el fondo, con el Ingreso"), los apellidos
compuestos salían con "…" y su impresora sacaba la hoja acostada a media hoja. Quiere que **"vertical y horizontal, a
su manera, salga completo como se muestra el plano mismo"**. Para él **acostado = horizontal**: se dice siempre
horizontal y vertical. Lo vio en una maqueta interactiva (el cartel responsive, con la Técnica de verdad) y aprobó.
**Viene elegida Horizontal** (es la de siempre); el cartel no nombra a nadie.

**Lo que quedó programado y probado (sin commit de publicación):**
- **El plano entero en el papel:** `PlanoPapel.marco(..., entero: true)` (`plano/services/plano_papel.dart`): con el
  borde del playón entran el borde entero, todos los sectores (también los de afuera del playón, como la cabina del DJ
  de la Rotonda) y todas las mesas; sin el salto del sector del fondo ni `gananciaMinima`. Lo pide siempre
  `PlanoPdf.construir`. Un armado del Canva da lo mismo que antes. Ya no aparece "se ve hasta donde hay mesas". La
  pantalla del PLANO no se tocó.
- **Cada hoja a su manera** (`plano_pdf.dart`, `decidir(alCostado:)`):
  - **Horizontal:** el plano a la izquierda a todo el alto y una columna de 126 pt a la derecha con el título, los
    datos, la leyenda y la regla (`columna`, `encabezadoAlCostado`), si así el plano sale más grande; si no (un
    salón muy ancho y bajo), el encabezado arriba y la leyenda debajo. **El ancho de la columna está medido:** con
    170 y con 140 pt la Normal Mariano Iloza perdía los apellidos (queda justo en el límite de la letra).
  - **Vertical** (`PlanoPdf.formatoDe(vertical:)`): el encabezado arriba, el plano a todo el ancho y la leyenda
    pegada debajo del plano (no al pie de la hoja).
- **El garabato de la mesa 13** (letras enormes encimadas en vez del apellido en dos renglones): la letra de los
  renglones se multiplicaba dos veces por el tamaño. Arreglado en `_apellidoEnRenglones`.
- **Los apellidos que no entran** (`_apellidoEnRenglones`): primero más chico en un renglón (hasta 85 %), después
  en **dos o tres renglones** partidos donde quedan más parejos, con la letra hasta el 70 % (nunca menos de
  `apellidoMinimoPt`), después un renglón con esa letra; solo lo que ni así entra se corta con "…".
- **Hasta dónde baja el apellido** (`_hastaDondeBaja`): hasta lo que de verdad hay debajo, a lo ancho de su franja
  (la mesa de abajo con sus sillas o la línea de "Juntas", o un sector), y si no hay nada, el borde del dibujo.
- **Sin sillas si así entran los apellidos** (`PlanoPdf.letraYSillas`, `_HojaPapel.sillas`): el apellido sirve más que
  las sillas dibujadas.
- **Las medidas de cada lado ("46 m") no se enciman con un sector** (`_cotas`): se mira el texto entero; si no hay
  lugar, no se escriben.
- **El cartel de IMPRIMIR** (`plano/widgets/imprimir_plano_dialog.dart`): "La hoja: Horizontal · Vertical"
  (`ComoImprimirPlano.vertical`), con **la hoja de muestra en vivo, que es el PDF de verdad pasado a imagen**
  (`PdfService.vistaDelPlano`, con `Printing.raster`; si no se puede, lo dice y se imprime igual). Responsive: en
  una pantalla angosta o parada, todo apilado y los botones a todo el ancho (EN COLOR arriba); acostada y ancha (≥
  700), la hoja a la izquierda y lo que se elige a la derecha (300 a 380 de ancho). La ventana de prueba
  `tool/plano_prueba.dart` tiene el mismo cartel.

**Lo que se probó:**
- `test/plano_pdf_test.dart` (grupo "el plano completo…"), `test/plano_papel_test.dart` (entero, Canva igual, la
  cabina de afuera) y `test/imprimir_plano_dialog_test.dart` (la hoja, la muestra, y 5 pantallas: 360×780, 800×1280,
  1280×800, 1366×768 y 780×360, sin nada encimado ni afuera).
- Roturas a propósito: `tool/roturas_plano_completo.txt`, 10 de 10 atrapadas.
- **Las 9 fiestas de verdad**, horizontal y vertical, sobre una copia de la base (`tool/plano_de_una_fiesta_muestra_test.dart`
  con `evento=todos`; las hojas en `build/plano_completo/fiestas/`, llevan nombres, fuera de git), mirada por un
  revisor aparte. Se le mandaron la Técnica (las dos) y la Normal (horizontal).
- Foto de la mora "después de 6.9.12" (`569bafc0…`): nada revivió. **La 6.9.12 está instalada en todos los equipos.**

**Lo que se sabe y no se cambió:**
- **En vertical, los salones anchos salen chicos y sin apellidos** (6 de las 9 verticales): el plano completo es más
  ancho que alto y la hoja vertical es angosta. La letra sigue al tamaño de la mesa (`tamApellido`: con mesas chicas
  no se escribe, para no cortar). Para esos salones, horizontal. Puerto Viejo (más alto que ancho) es al revés: en
  horizontal sin apellidos, en vertical con.
- Ya pasaba antes: la cápsula "Juntas" en diagonal (Técnica 63-62, Rotonda 12-13), apellidos de un renglón que
  tocan la línea de su cápsula, y un nombre cargado sin coma (Técnica mesa 13) que no entra ni en tres renglones.
- La regla de "hasta dónde baja el apellido" no tiene rotura propia (no hay test que mida la posición del segundo
  renglón contra la mesa de abajo); se miró en las muestras.

**Lo que falta, en orden:**
1. ~~Que el usuario mire las muestras y dé el OK.~~ **Hecho el 3-dic a la tarde:** se volvieron a armar las 9 fiestas
   con el programa como quedó (sobre `build/copia_base_3dic/data.db`, en `build/plano_completo/fiestas_3dic/`, fuera de
   git), se le mandaron las 7 que no había visto (seis horizontales y Puerto Viejo en vertical) y dijo "Sí, están
   bien".
2. Publicar la 6.9.13 cuando él diga: foto de la mora "antes", versión, instalador, release, web. Sola, alcanzaba con
   instalarla en la PC que imprime el plano; **ahora sale junto con sacar mesas y las devoluciones** (con SQL y la
   v89), así que va a todas las PCs.
