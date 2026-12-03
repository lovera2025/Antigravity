# El plano en papel, completo: horizontal o vertical (3-dic-2026)

Sin publicar. Va en la 6.9.13 cuando el usuario diga (sin SQL ni migración). Plan aprobado:
`C:\Users\lover\.claude\plans\decime-donde-nos-quedamos-unified-nygaard-of-6bcce634-9a1a-4ded-8ebb-a186b954a219.md`.

## Para retomar en otro chat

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
2. Publicar la 6.9.13 cuando él diga: foto de la mora "antes", versión, instalador, release, web. **Alcanza con
   instalarla en la PC que imprime el plano.**
