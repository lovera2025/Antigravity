# Las teles ocupadas, Recepción en la tablet y el PIN de los operadores (2-dic-2026)

**PUBLICADA el 2-dic-2026 como la 6.9.12** (ver "Para retomar"), sin SQL ni migración. Plan aprobado:
`C:\Users\lover\.claude\plans\donde-nos-quedamos-aguardame-humble-treasure-of-10a174b9-3d7f-40a9-944c-6af685c39cf3.md`.

## Para retomar en otro chat

**PUBLICADA el 2-dic a las ~16 hs, con el usuario** ("Pública si"). Cómo se publicó:
- Foto de la mora "antes de 6.9.12": `701c4f22…` (656). Contra "antes de 6.9.11" (`f85284b3…`): un solo cambio, un
  perdón hecho desde la app a las 11:59 (mora $117.300 → 0, eximición hasta 31/12). Nada revivió.
- Sin SQL ni migración (la base sigue en la 88).
- Ningún nombre real en lo agregado desde `v6.9.11` (5.396 renglones contra la lista de 127; solo un apellido
  común en un nombre inventado de las pruebas que ya estaba).
- El armado de cero (antes se cerró la ventana de prueba y se borraron `build\windows`, `buildlutter_assets`,
  `build\puesto`, `buildarra_pagina` y `.dart_toollutter_build`): sin `kernel_blob.bin`, las dos páginas con 146
  archivos cada una y sus letras; `Setup Junior Eventos v6.9.12.exe` (42.782.399) y los dos APK firmados (88.407.898
  y 87.891.178). Registro en `build/armado_6912/`.
- Commit de la versión `f0974d2` (`6.9.12+87`), tag `v6.9.12`, release "Junior Eventos 6.9.12" (el último) con
  `Setup.Junior.Eventos.v6.9.12.exe`, `Junior.Eventos.v6.9.12.apk` y `Junior.Eventos.v6.9.12.32.bits.apk`; novedades
  "Teles: cada recepcionista ocupa su tele y se libera desde el menú; Recepción más cómoda en la tablet, y nuevas
  capacidades en el modo jefe".
- La web: `build\web` (151) a `.vercel\output\static`, `npx vercel deploy --prebuilt --prod`; `version.json` dice
  6.9.12 / 87.

**Instalada en todos los equipos y cerrada (2-dic, noche):** el usuario la instaló en las PCs, las notebooks, las tablets
y las teles; la foto de la mora "después de 6.9.12" (`569bafc0…`, 656) contra `701c4f22…`: nada revivió (un solo
cambio, un cobro del 2-dic a las 19:40 que dejó $600 de mora de una cuota, sin perdón ni eximición de antes). Lo que
sigue es el plano en papel: `docs/CONTEXTO_PLANO_EN_PAPEL_2026-12-03.md`.

**Lo que faltaba, en orden (después de publicar; hecho):**
1. Que la instale (las PCs, las notebooks, las tablets y **las dos teles juntas**, desde su menú con el PIN: una Tele 2
   vieja no tiene LIBERAR) y avise.
2. En la tele: CONFIGURACIÓN → bajar hasta BUSCAR ACTUALIZACIÓN.
3. La foto de la mora "después de 6.9.12" contra `701c4f22…` (cubre también la 6.9.11 en lo que no la tenía).
4. Lo que quedaba de la 6.9.11 (ver `docs/CONTEXTO_EXCEPCION_ENTRADAS_2026-12-02.md`).

**Dónde quedó (2-dic, a la noche, ~95 % del plan):** las cuatro cosas pedidas están **programadas y probadas**, con
la segunda vuelta hecha: la muestra de la hoja de los operadores (mandada), las roturas a propósito de las tres partes,
**la revisión independiente con sus 10 arreglos** (ver "La revisión del 2-dic (noche)", abajo), las roturas de esos
arreglos (28 de 28), **el sandbox de punta a punta de las teles** (abajo, capturas mandadas) y **la suite entera:
7.601 de 7.601** con el arreglo de la Tele 2 (la primera vuelta dio una falla de tiempo en `pagina_de_la_barra_test`, que leía las ventas antes de
que llegaran; arreglada en `b14cb97`). **Lo único que falta es publicar, cuando él diga.**

### El sandbox de punta a punta (2-dic, noche)

- **No hubo permiso para manejar la ventana de prueba con el mouse** (se pidió una vez y se negó; no se volvió a pedir).
  Se hizo sin pantalla de tele: `tool/teles_ocupadas_sandbox_test.dart` prende **la central de verdad de la Tele 1**
  (`esTele: true`, puerto 8801, código 4821, sin base ni nube) y sirve `build/puesto`. Lo que haría el control de la
  tele se pide con un archivo en `build/sandbox_teles/` (`liberar`, `reiniciar`), y la salida dice quién ocupa cada
  tele (`OCUPA …`). Los celulares, en el navegador de la app: Juli en `127.0.0.1:8801`, Caro en `localhost:8801`.
- **Recorrido, todo bien:** Juli escanea y ocupa; Caro escanea y a Juli le sale el cartel; Juli recarga y sigue con
  el cartel (no se la saca a Caro); Caro ingresa a CEIBO y Juli lo ve; VOLVER A TOMAR; LIBERAR ESTA TELE y Juli,
  recargando, no la retoma sola; Caro la toma y **la Tele 1 se reinicia**: sigue de Caro, con CEIBO adentro; una
  pestaña nueva del mismo celular no saca a la que se usa, y USAR ESTA la cambia; DESVINCULARME deja la tele libre.
- La huella de la base: IGUAL antes y después. Capturas en `build/capturas_teles_sandbox/` (mandadas).
- **Después, con el permiso del usuario, el recorrido con el mouse en `tool/tele_prueba.dart`** (las dos teles de
  verdad, la central en 127.0.0.1:8787, código 4821; capturas en `build/capturas_teles_mouse/`, mandadas): el menú
  de la Tele 1 libre (sin LIBERAR) y ocupada por Juli; LIBERAR con SÍ · NO desde la Tele 1 y desde la Tele 2 (le llega
  el cartel a cada celular); y las recepcionistas cambiando de tele desde el celular, con las dos teles al día solas.
- **El recorrido encontró un error más, arreglado:** la Tele 2 guardaba quién la ocupa (se lo dice la Tele 1) pero
  su pantalla no se volvía a dibujar, así que abajo seguía "Tele 2 · libre" con Caro adentro (y el aviso "ocupada
  por…" no salía) hasta abrir el menú. Ahora `PantallaTele` escucha a la Tele 2 (`_escucharLaSegunda`) y se redibuja
  cuando cambia quién la ocupa o la conexión. Prueba en `pantalla_tele_test` (con una Tele 2 de mentira,
  `_SegundaDePrueba`) y su rotura en `tool/roturas_revision_teles_2dic.txt` (28).
- La ventana `tool/tele_prueba.dart` se compiló en debug: **antes de armar el instalador, borrar `build\windows`**
  (ver CLAUDE.md: si no, se cuela `kernel_blob.bin`).

### La revisión del 2-dic (noche): lo que encontró y cómo quedó

Una revisión independiente (sin mis conclusiones, sobre lo guardado en git) encontró 11 cosas; 10 se arreglaron, cada
una con su prueba y su rotura (`tool/roturas_revision_teles_2dic.txt`):
1. **El cartel "te tomaron la tele" quedaba trabado** si la recepcionista elegía la otra tele en TU TELE: ahora
   elegir una tele saca el cartel (`ClienteCentral._sinCartel`).
2. **El salto a la Tele 2 con la misma escuela dejaba a una sola recepcionista**: las dos llegaban sin escanear a la
   misma tele y a la segunda le salía el cartel, con VOLVER A TOMAR ida y vuelta. **Regla nueva: el cartel es solo
   para aquel a quien se la sacaron** (un escaneo de otro o LIBERAR: `OcupacionDeLasTeles.sacadas`, guardado por
   noche con la clave `sacadas`, que una versión anterior saltea). Otro celular que llega sin escanear a una tele
   ocupada **marca sin quedársela**: nadie queda trabado. El último que escanea sigue mandando.
3. **La marca "Tele 2 solo por esta noche" se borraba** al tocar el fondo quieto o escribir la dirección de la Tele 1
   (y al otro día amanecían dos Tele 2): ahora `poner` la borra solo si cambia el papel.
4. **Acostada y baja, sin lista (cargando o sin poder leerla) no había cómo cambiar de fiesta**: el selector va arriba
   (`PanelPuerta._conElSelector`). Ojo: "acostada y baja" también es una notebook con poco alto útil (1366×768 al
   125 %): ahí también va compacta, a propósito.
5. **DESVINCULARME sin conexión** decía "la tele quedó libre" y la tele seguía ocupada: ahora no se hace sin conexión.
6. **LIBERAR se deshacía sola** si el celular liberado se reconectaba: ahora le sigue el cartel (es un "sacado").
7. **Escanear el QR de la otra tele no soltaba la primera**: ahora la suelta (`AlOcupar.dejadas`).
8. **Una pestaña vieja rechazada con cosas sin mandar** no lo decía: ahora dice cuántas y que USAR ESTA las manda.
   (Sigue el límite: las dos pestañas comparten lo guardado del navegador; con el aviso, la recepcionista lo ve.)
9. **"Las dos"**: el botón dice VOLVER A TOMAR LAS DOS TELES.
10. **Dos pantallas de Recepción a la vez** (doble toque en la tarjeta) chocaban por la llave del panel: ahora las
    llaves son de cada pantalla.
11. Menores: lo que cambia "Las dos" a una tele queda guardado (`_ponerTele`), otro código se lo dice a la Tele 2, y
    el ETag aguanta la pregunta en dos líneas. **Lo que no se cambió, a propósito:** en la web, `pantallaTactilProvider`
    da siempre "con el dedo" (una PC con la web no abre el buscador solo): en la web no se sabe bien si es una tablet,
    y la que se usa es Android.
- **Queda, sin arreglar (borde de un borde):** con la misma escuela en las dos teles, si la Tele 1 se apaga, la Tele 2
  toma la lista y después la Tele 1 vuelve, la recepcionista de la Tele 1 vuelve marcando en la Tele 2 (le queda
  guardada la Tele 1 como "su" tele del salto: `teleDespuesDelSalto`, del 29-nov). Marca igual, sin cartel; los
  saludos salen en la otra tele. Ya pasaba antes del 2-dic.
- Las roturas de las tres partes: `tool/roturas_teles_ocupadas.txt` (24), `tool/roturas_recepcion_tablet.txt` (16) y
  `tool/roturas_pin_operadores.txt` (14). "INGRESAR no se achica" se sacó: el botón toma el ancho de su texto y el
  `FittedBox` es una red que hoy nunca se activa (cambiarlo no cambia nada que se vea).

**Lo que pidió el usuario (2-dic)**, con dos videos de la tablet del 1-dic (`VID_20261201_175551`, `…180947`):
1. **Recepción en la tablet**, parada y acostada. Acostada, el encabezado ocupaba casi toda la pantalla, INGRESAR se
   veía cortado y la lista pasaba por encima de los filtros. Además, después de DESHACER se abría el teclado solo, y
   pidió los botones de la familia más compactos. Que no cambie la lógica ni los textos.
2. **Tele 1 y Tele 2**: explicar cómo se vinculan con el QR y por qué una sesión vieja traba. Después:
   - Libre / Ocupada;
   - LIBERAR;
   - el último que escanea manda.
3. **CONFIGURACIÓN en la tele**: "no tiene scroll para bajar… para buscar una nueva actualización"; que se mire en
   los demás aparatos.
4. **OPERADORES**: ver el PIN con un ojito en modo jefe, e imprimir la lista con los PIN (PDF o papel).

**Lo que contestó y quedó decidido:**
- **Dos recepcionistas, cada una con su celular (Android o iPhone): una en la Tele 1 y otra en la Tele 2.**
- **Nada se suelta solo**: no van los 45 s. La tele es del que escaneó hasta que se desvincula o la tele lo libera.
- LIBERAR y el Libre / Ocupada van **en el menú de la tele y en la página del celular**. En Recepción de la app no.
- **La tablet en la Técnica (sin internet): con la página del QR**, como un celular. La app entera marca en su
  base y la tele no se entera (la app no se conecta a la central de la tele). Lo entendió: "si escanea con la tablet
  iba a hacer lo mismo".
- Le preguntó si con esto "filtra bien" y se ve quién llegó. La respuesta: la ocupación no toca la lista, los
  ingresos ni los saludos. Cada ingreso lleva su tele y su escuela. Está probado con una toma en medio.
- **"Hoy ya hay que verificar todo"**: todo hoy, sin maqueta aparte; las capturas se le mandan a medida que salen.
- El ojito del PIN y la hoja: le pareció bien con los dos cuidados (solo modo jefe y un cartel antes de imprimir).

**Lo hecho (commits en `feature/v4.6-cierre-por-sesiones`):**

`93fbeb9` y `d2940cf`: **las teles ocupadas.**
- **La única cuenta** es `OcupacionDeLasTeles` (`recepcion/central/ocupacion_de_las_teles.dart`). En el mismo
  archivo están `TeleOcupada` y los textos `textoDeLaTele` y `textoDeLaQueOcupo`, que usan la tele y el celular.
- **Tomar**:
  - solo con un escaneo (`tomar=1`: la página lo manda si el link trae `t=` y no viene del salto; después borra `t`
    con `cambiarLaDireccionSinRecargar`), con TU TELE o con VOLVER A TOMAR;
  - **volver a conectarse no le saca la tele a nadie**;
  - al que se la sacan le llega `desvinculado` (el cartel tapa la lista). Su conexión sigue, así no se pierde lo
    que tenía sin mandar.
- **La pestaña** se guarda en `sessionStorage` (`pestanaDeEstaPagina`), así una recarga es la misma pestaña.
  - En la tele, una pestaña vieja no saca a la vigente; solo la saca un escaneo o USAR ESTA (`usarEsta`).
  - En la notebook sigue como siempre ("queda la última").
- **LIBERAR ESTA TELE**, en el menú de la tele, con SÍ · NO:
  - la Tele 1 llama a `CentralDeLaPuerta.liberarTele`;
  - la Tele 2 manda `liberar` por `/tele` (`ClienteDeLaTele.liberar`).
- **DESVINCULARME** está en la hoja TU TELE del celular (`desvincularme`).
  - Con cosas sin mandar no se hace.
  - Si se hace, olvida el código, el nombre y la tele, deja la lista vacía y no se vuelve a conectar solo.
- **El indicador**:
  - en la tele, abajo a la izquierda y chico: "Tele 1 · Juli · desde las 21:40";
  - en el menú de la tele: "Ocupada por …" o "Libre";
  - en el celular: "Ocupás la Tele 1…" y "Tele 2 (la tiene Caro)".
- **Guardado por noche** en la tele (`OcupacionGuardada`): reiniciar la Tele 1 no la deja libre.
- **La Tele 1 que pasó a Tele 2 vuelve a ser la Tele 1 la noche siguiente** (`VueltaComoTele2`,
  `ponerComoTele2PorEstaNoche`). Antes, una prueba con la Tele 1 apagada más de 3 minutos dejaba **dos Tele 2**.
- **La página abre rápido desde el segundo escaneo**: `ServirArchivos` contesta con ETag y 304.
- Pruebas:
  - `test/teles_ocupadas_test.dart` (25), con los datos y una toma en medio: nada se pierde ni se duplica, y cada
    uno saluda en su tele;
  - `test/servir_archivos_test.dart`, más lo sumado a `pantalla_tele_test` y `tele_central_provider_test`;
  - capturas con `tool/teles_ocupadas_muestra_test.dart`, mandadas al usuario.

`df86224`: **Recepción en la tablet.**
- `CortesPantalla.acostadaBaja`: más ancha que alta, con 600 o más de ancho y menos de 640 de alto.
- **Acostada**:
  - el AppBar mide 44 y las pestañas van adentro (`_PestanasChicas`);
  - la fiesta, al lado del contador (`PanelPuerta.alLadoDelContador`);
  - `LineaSinInternet(compacta:)`;
  - el buscador con Todos · Faltan · Adentro en la misma fila.
  - En la tablet de los videos (853×533) la lista pasa de media tarjeta a ~2/3 de la pantalla.
  - En la página del QR, la cabecera va en dos renglones.
- **La lista** va debajo de una línea (`Divider`) y en un `ClipRect`. El `InkWell` de "a confirmar" tiene su
  `Material`.
- **El teclado** (`pantallaTactilProvider`, que las pruebas reemplazan):
  - sin `autofocus` en la tablet, el celular y la web;
  - tocar afuera suelta el teclado;
  - `_soltarElBuscador()` antes de cada cartel, hoja o menú;
  - **`GlobalKey` por fiesta**: girar la tablet no rehace el panel.
- **Los botones de la familia**, con 600 o más de ancho, van debajo del nombre, compactos y en una fila (o en dos
  columnas parejas). En el celular, como siempre.
- **INGRESAR** se achica con `FittedBox` antes que salirse. En las pruebas no se reproduce el corte (853×533,
  960×600 y 533×853, con la letra a 1 y a 1,3): puede haber sido el encuadre del video.
- Pruebas: `test/recepcion_tablet_test.dart` (19). Capturas de antes y después con
  `tool/recepcion_tablet_muestra_test.dart` (`build/capturas_recepcion_tablet/`), mandadas.

`e6a8113`: **CONFIGURACIÓN.**
- La hoja pasó **sin cambios** a `dashboard/widgets/configuracion_sheet.dart` (`ConfiguracionSheet`), para poder
  probarla.
- **No se reproduce el problema** (`test/configuracion_en_la_tele_test.dart`):
  - en la tele (960×540), el puntero del control contra el borde de abajo baja hasta BUSCAR ACTUALIZACIÓN;
  - en la tablet y el celular baja con el dedo;
  - el menú de la tele se recorre entero con las flechas hasta "Versión nueva · INSTALAR" y "Volver al tótem"
    (prueba nueva en `pantalla_tele_test`).

**El commit de este corte: el PIN de los operadores.**
- **El ojito** (`operadores_caja_screen.dart`):
  - en la lista, "PIN ••••" y el ojito; solo en modo jefe, y si el modo jefe vence se esconde solo;
  - en la ficha de Editar, el mismo ojito.
- **IMPRIMIR LA LISTA**: el ícono de la impresora en OPERADORES, solo en modo jefe y con un cartel antes.
  - La hoja es `ListaDeOperadoresPdf` (`caja_sesiones/services/lista_de_operadores_pdf.dart`): una A4 con el
    nombre, el PIN y lo que puede cada uno, y el aviso.
  - Se entrega con `entregarListaDeOperadoresProvider` (`PdfService.entregarPdf`), que las pruebas reemplazan.
- Pruebas: `test/operadores_screen_test.dart` (28).

**Lo que falta, en orden:**
1. ~~La muestra de la hoja de los operadores~~ **Hecho (2-dic, noche):** `tool/lista_de_operadores_muestra_test.dart`,
   mandada en PNG (`build/capturas_pin_operadores/`).
2. ~~Preguntarle dónde vio que CONFIGURACIÓN no baja~~ **Hecho (2-dic):** contestó "En CONFIGURACIÓN" (la del
   inicio).
   - La causa probable: la tele tenía una versión anterior a la 6.9.10. Ahí el puntero contra el borde de abajo
     caía en el margen quieto de la hoja (`padding` del `Container`) y no bajaba.
   - Desde la 6.9.10 busca la lista más arriba (`dondeDesplazar`). Igual, **el margen pasó adentro del
     `SingleChildScrollView`**: el borde de abajo cae sobre lo que se desliza, en cualquier versión.
   - La prueba del borde (`configuracion_en_la_tele_test`) falla con la hoja vieja y pasa con la nueva.
   - **Cuando instale, que pruebe en la tele CONFIGURACIÓN → bajar hasta BUSCAR ACTUALIZACIÓN.**
3. ~~Roturas a propósito~~ **Hechas (2-dic, noche):** las tres listas, todas atrapadas después de sumar las pruebas
   que faltaban, más `tool/roturas_revision_teles_2dic.txt` (27 de 27) para los arreglos de la revisión.
4. ~~El sandbox de punta a punta de las teles~~ **Hecho (2-dic, noche):** ver "El sandbox de punta a punta".
5. ~~La suite entera~~ **Hecha (2-dic, noche): 7.601 de 7.601, con el arreglo de la Tele 2.**
6. ~~Una revisión independiente~~ **Hecha (2-dic, noche):** ver "La revisión del 2-dic (noche)".
7. **Publicar la 6.9.12 solo cuando él lo diga**: sin SQL, la foto de la mora antes, el Setup, los dos APK y la web.
   **Las dos teles se actualizan juntas** desde su menú con el PIN: una Tele 2 vieja no tiene LIBERAR. Los celulares
   bajan la página de la tele solos.
8. Sigue pendiente de la 6.9.11: que la instale en lo que falta (la PC habitual del operario, la de la casa, las
   notebooks, las tablets y las teles) y la foto de la mora "después de 6.9.11" (ver
   `docs/CONTEXTO_EXCEPCION_ENTRADAS_2026-12-02.md`).

**Para la Técnica del 4-dic, aunque no se publique a tiempo** (se le dijo):
- con la 6.9.11, mirar en el menú de cada tele que una diga Tele 1 y la otra Tele 2;
- que en el salón no quede abierta la página en ningún celular usado en pruebas;
- que cada recepcionista escanee el QR de su tele recién ahí, con el wifi del salón.

**Cómo se explicó el vínculo (para no volver a buscarlo):**
- La Tele 1 es la central. Quién está conectado vive en su memoria, no en la nube.
- Cada celular guarda en su navegador el id, el nombre, el código y la tele.
- El código dura de mediodía a mediodía.
- Antes de este cambio, "La maneja" eran todos los celulares de esa tele, sin candado, y nada se soltaba por falta de
  uso. Por eso un celular de la prueba seguía "manejando".
