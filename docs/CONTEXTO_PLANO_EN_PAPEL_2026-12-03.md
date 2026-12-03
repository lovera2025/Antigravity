# La 6.9.13: el plano en papel completo, y sacar mesas y sillas con la devolución (3-dic-2026)

Sin publicar. Es la entrada de la 6.9.13, que sale **toda junta**: el plano en papel (hecho) y sacar mesas y sillas
con la devolución de lo pagado (sin programar). Plan del plano en papel:
`C:\Users\lover\.claude\plans\decime-donde-nos-quedamos-unified-nygaard-of-6bcce634-9a1a-4ded-8ebb-a186b954a219.md`.
Plan de sacar mesas: **`docs/PLAN_SACAR_MESAS_Y_DEVOLUCIONES_2026-12-03.md`** (con "Lo que ya se sabe del código" al
final).

## Para retomar en otro chat

**Dónde estamos (3-dic a la tarde).**
- **Hecho:** el plano en papel, completo, en hoja horizontal o vertical (`c85e121`; el detalle, abajo). La 6.9.12
  está instalada en todos los equipos y cerrada (foto "después" `569bafc0…`, nada revivió).
- **Lo que sigue:** el plan de `docs/PLAN_SACAR_MESAS_Y_DEVOLUCIONES_2026-12-03.md`, **empezando por la maqueta**
  (HTML interactivo con varias pantallas: la tarjeta de la familia de baja con LIBERAR SUS MESAS, "Mesas y sillas del
  contrato" en Editar alumno, el cartel de SACAR Y DEVOLVER con sus cajas, el comprobante, la caja cerrada con
  "Devuelto el…" y el Estado de cuenta). **No se programa nada hasta que la apruebe.**
- **Lo que decidió el usuario el 3-dic:**
  - a una familia de baja se le liberan las mesas desde su tarjeta del PLANO (LIBERAR SUS MESAS);
  - una adicional o sillas extra **ya pagadas se pueden sacar, y la plata se devuelve**;
  - la devolución **sale de la caja donde entró, cada caja lo suyo**, nunca de la de hoy;
  - **una caja cerrada queda como cerró**, con una línea más: "Devuelto el dd/mm: $X";
  - las sillas extra pagadas van igual que las mesas;
  - **SACAR hace todo en el momento**, con su cartel, como ANULAR del plano (no espera a GUARDAR);
  - una tabla nueva, `devoluciones` (v89, con su SQL; solo se agregan filas);
  - **se publica todo junto en la 6.9.13**, con él presente.
- **Lo que falta, en orden:** la maqueta y su OK; los CHECK de `pagos_contrato_alumno` en la nube (solo lectura);
  programar la Parte A (LIBERAR) y la Parte B (SACAR y devolver); las reglas de los tests guardianes y las roturas;
  las ventanas de prueba y el simulacro sobre una copia de la base; la suite entera, una revisión independiente y el
  recorrido con el mouse; las capturas para él; y publicar la 6.9.13 con él (con SQL: las PCs van de la v88 a la v89).
- **Avance del 3-dic a la noche (la maqueta la aprobó: "Mandale")** — programado, probado y guardado, sin publicar:
  - **los CHECK de la nube**: `pagos_contrato_alumno` no tiene ninguno (solo PK, FK y los dos disparadores de
    `updated_at`): un renglón en negativo entra. `sesiones_caja.id` y `pagos.sesion_caja_id` son **texto**, no uuid;
  - **Parte A, LIBERAR SUS MESAS** (`3d11faf`): `CambiosDeMesa.liberarDeBaja` + `motivoBaja`, `deshacer` lo rechaza,
    `_liberarDeBaja` en la pantalla del plano (por `_cambiarMesas`, con `conDeshacer: false`), el botón en la tarjeta
    (`liberar_de_baja`, apagado con `kSoloEnModoJefe`), la regla en `test/solo_modo_jefe_test.dart` y
    `test/liberar_de_baja_test.dart` (la pantalla entera en memoria);
  - **la cuenta, `SacarMesas`** (`0dbf748`, `eventos/services/sacar_mesas.dart`): filas, `sacarAdicional`,
    `sacarNumeroDeMas`, `sacarSillas`, los frenos y los pedazos por caja. **Los cobros se recorren primero los de la
    mesa de número más alto y, de cada una, del más nuevo al más viejo** (así la mesa que se devuelve queda en cero
    y la cantidad no vuelve a subir: `maxMesaNumeradaEnPagos` ya no cuenta una mesa devuelta, y
    `reconciliarDesdePagos` resta la devolución de su mesa). El concepto del renglón es "Devolución Mesa Extra N" con
    **el N del cobro que devuelve** (o sin número), o "Devolución Sillas extra". **Una silla extra da 1 entrada, no
    2** (lo del plan estaba mal): el freno de las entradas compara lo comprado aparte con
    `RetiroEntradas.entradasDe(ficha como queda).aComprar`. `BajaDeAdicional.de(al, conPagos: true)`;
  - **el guardado** (`ee63e59`): `ContratosRepository.sacarDelContrato` (una transacción), la tabla `devoluciones`
    (v89, `models/devolucion.dart`, `DevolucionesRepository`), el motor de sync y el SQL
    `supabase/migrations/20261203120000_devoluciones.sql` (**sin correr**); pruebas contra SQLite de verdad;
  - **la lectura** (`da5ae2c`): la caja de aquel día (`DevolucionEnLaCaja`, `FinanzasRepository.devolucionesDeSesiones`,
    `DatosCierreSesion.devoluciones` y `devueltoDespues`: pantalla, cartel de cerrar caja, ticket del día y hoja A4),
    `esDelMismoCobro` nunca junta una devolución, `PagoAlumno.desdePagos` no la cuenta como pago, el Estado de cuenta
    la marca `es_devolucion`, y **un cobro ya devuelto o la devolución misma no se anulan ni se les cambia la fecha o
    el medio** (`FinanzasRepository.frenarSiEsDeUnaDevolucion`).
  - **Falta, en orden:** el renglón rojo del Estado de cuenta con REIMPRIMIR; el comprobante (media A4); el adaptador
    `sacar_mesas_de_la_app.dart`; la sección y los carteles en `modal_alumno_premium.dart` (y el − que manda a la
    sección); las reglas guardianas nuevas; `tool/plano_prueba.dart` con una familia de baja y las muestras; la
    migración v89 sobre una copia; el simulacro; la suite, las roturas, una revisión independiente, el mouse; las
    capturas; publicar con él.
- **Para preguntarle en el camino** (no frena): en una familia de Rotonda la ficha pasó de "26, 41" a "41" (se fue
  la principal), ¿fue a propósito?; y la familia de baja con mesa en la fiesta del 7-dic, ¿LIBERAR cuando esté
  instalada?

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
1. Que el usuario mire las muestras y dé el OK.
2. Publicar la 6.9.13 cuando él diga: foto de la mora "antes", versión, instalador, release, web. Sola, alcanzaba con
   instalarla en la PC que imprime el plano; **ahora sale junto con sacar mesas y las devoluciones** (con SQL y la
   v89), así que va a todas las PCs.
