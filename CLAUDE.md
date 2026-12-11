# Junior Eventos / Argüello Events

App Flutter de gestión operativa para eventos: presupuestos, finanzas, recepción
con check-in por QR y un tótem que se proyecta en el salón.

- Paquete: `arguello_events` · versión en `pubspec.yaml` (mantener en sync con
  `installer/junior_eventos_setup.iss`).
- Supabase: proyecto `bucnrydgojyzntgesxqb` (ArguelloApp). Credenciales en
  `lib/main.dart:29-34`.
- Web deployada en `https://arguello-events.vercel.app` (`kWebBaseUrl`). Se publica desde esta PC con la sesión de
  Vercel del usuario: `flutter build web --release`, `build/web` copiado a `.vercel/output/static` con su
  `config.json` (todas las rutas a `index.html`) y `npx vercel deploy --prebuilt --prod`. El detalle, en el punto 6
  de "Lo que falta para publicar" del CONTEXTO de la 6.0.0.

## Antes de tocar nada: la rama

**El desarrollo va en `feature/v4.6-cierre-por-sesiones`, no en `main`.** Esa
rama está ~200 commits adelante y va por la v6.2.0 (publicada el 23-oct; al 23-oct, instalada
en las tres PCs: la casa, el operario y el jefe); `main` quedó en la 2.2.0.
Ramificar de `main` significa trabajar sobre código de hace meses.

**La 6.1.0:** las bajas temporales y el aviso "Revisar la ficha"
(hechos), el salón primero (etapas 1 a 4 hechas), "lejos" medido en el salón, los predios
con nombre (la migración v74 ya probada sobre una copia de la base real) y las muestras de
la etapa 5, en una sola versión. **Publicada el 19-oct** (el SQL de los predios corrido y la
web también). Lo de YACARE en la PC del jefe quedó resuelto. La mora por cuota suelta (fase 2) quedó descartada.
Entrada: `docs/CONTEXTO_v6.1.0_2026-10-18.md`.

**La 6.1.1** (publicada el 19-oct; al 23-oct, instalada en las tres PCs): lo que se borra a mano en una PC desaparece
también en la otra (ver la trampa "Lo que se borra a mano…", abajo). Entrada: `docs/CONTEXTO_v6.1.1_2026-10-19.md`.

**Las instalaciones las hace el usuario por su cuenta y avisa.** Si un "falta instalar" de acá quedó viejo, lo que
vale es lo que diga él.

**La 6.2.0: "Tu fondo"** (publicada el 23-oct: el SQL de sus columnas corrido, el release y la web; **instalada en
las tres PCs** el 23-oct). La quinta apariencia del tótem: una imagen propia es el fondo. Las novedades
dicen "Nuevas características y detalles". Entrada: `docs/CONTEXTO_v6.2.0_2026-10-23.md`; el detalle,
`docs/PLAN_TU_FONDO_2026-10-23.md`.

**La 6.2.1** (**publicada el 24-oct**: los dos SQL, el release y la web; **instalada en las tres PCs**, confirmado
por el usuario el 2-nov, así que congelar la mora ya se puede): la foto del tótem se saca,
cambia de forma y se agranda; las frases se agrandan; las dos se mueven juntas, con manijas en Personalizar. El
camino a la mesa va en escuadra. La página del celular de la puerta abre sin internet. Y se sumaron tres cosas:
**"Congelar la mora"** (ver "La mora congelada", abajo), **la limpieza** (sin OPERADORES, sin "Restaurar mora", sin
PRESUPUESTOS en Mi Empresa, sin `/op` ni rutas viejas, y código muerto afuera) y **el evento particular que muestra
todo lo de su presupuesto** (detalle de cada servicio, lugar, combos; nunca dos eventos del mismo presupuesto). Las
novedades dicen "Nuevas capacidades en el modo jefe, limpieza". Entrada: `docs/CONTEXTO_v6.2.1_2026-10-23.md`.

**La 6.3.0: el plano antes de los sorteos** (`docs/PLAN_NUMEROS_EN_ORDEN_2026-10-29.md`; el orden de todo, en
`docs/HOJA_DE_RUTA_2026-11-02.md`). **Publicada el 4-nov** (los dos SQL, v76 y v77, el release y la web), sola y antes que la barra, porque
los sorteos son en noviembre (decisión del usuario). Las novedades dicen "El plano, ordenado para los sorteos". **El mismo día salió la
6.3.1** (`docs/CONTEXTO_v6.3.1_2026-11-04.md`, sin SQL): en ENTRADAS, sin cargo solo las 8 de la mesa del contrato; las de la mesa adicional
y las sillas extra, al 50 %, aparte. **Instalada en las tres PCs (4-nov)**, y la foto de la mora "después" comparada con la de antes: vacía. Entrada: `docs/CONTEXTO_v6.3.0_2026-11-02.md`. Para mirar el plano sin base ni nube: `flutter run -d windows -t tool/plano_prueba.dart`.

**La 6.3.3, publicada el 7-nov a la mañana: la mora adelantada (la 6.3.2) y el sync en reposo, en un solo instalador `6.3.3+65`**
(el usuario dijo "vamos"). Sale de la rama **`release/6.3.x`** (creada desde el tag `v6.3.1`, en la carpeta `..\arguello_events_6.3.x`),
y cada commit va también a esta rama con `cherry-pick`. **Ningún instalador de la 6.3.x sale de la rama feature**: tiene la v78 y cuatro
SQL sin correr. Tags `v6.3.2` (el commit de la mora, sin release) y `v6.3.3`; release de GitHub y web publicados, sin SQL. **Instalada en las tres
PCs el 7-nov**; la foto "después" muestra solo a los 4 del simulacro, y en reposo cada PC le pide a la nube unas 370 cosas por hora
(antes, miles). Cerrada. La barra y Entradas siguen en esta rama para la 6.4.0.
- **Programado el 7-nov, sin publicar, en `release/6.3.x` y acá: cambiar la fecha de un cobro a otro día lo saca de su caja**
  (Mi Empresa → lápiz → Corregir medio de pago; `cajaTrasCambioDeFecha`, `cierre_caja/services/fecha_y_caja.dart`). Regla del usuario:
  esa plata no entró ese día. Una caja cerrada no se toca. Cambia todo el cobro junto (`lineasDelMismoCobro`), sin fechas futuras, y al
  cambiar la fecha o anular se revisa la mora del alumno en el momento. **No sale como 6.3.4 sola: va con todo junto en la 6.4.0**
  (decidido el 7-nov a la noche). Caso: TIPA, GASTON, que sigue en la caja del modo jefe del 7-nov hasta entonces. Entrada:
  `docs/CONTEXTO_v6.3.4_2026-11-07.md`, que empieza con "Para retomar en otro chat".
- **Programado el 8-nov (noche), sin publicar: el aviso entre PCs que llega por el socket ya no se tira**
  (`docs/SPEC_pulso_por_el_socket_2026-11-07.md`, `cuerpoDelBroadcast`). Ver "El sync en reposo", en Arquitectura. Sale con todo junto
  en la 6.4.0.
- **La mora adelantada** (entrada: `docs/CONTEXTO_v6.3.2_2026-11-09.md`, que empieza con "Para retomar en otro chat"). La mora cobrada
  por adelantado de una cuota que no se completa se volvía a pedir (ULMO, CELIA: $268.100 en vez de $235.200). El simulacro,
  repetido el 7-nov sobre la base del día: a 4 alumnos les baja la mora, a nadie le sube. Foto "antes de 6.3.3" sacada.
- **El sync en reposo** (`docs/PLAN_SYNC_EN_REPOSO_2026-11-06.md`, con el diseño aprobado al final; entrada:
  `docs/CONTEXTO_v6.3.3_2026-11-06.md`): sin el ciclo de 10 s, el pulso como transporte, red de seguridad de 5 y 30 min, latido
  cada 5 min (7 commits en las dos ramas). La etapa 6 quedó en `docs/pendientes/sync-novedades-en-una-consulta.md`. Ver "El sync en
  reposo", en Arquitectura.

**La 6.3.0 lleva también, dormidos, operadores con permisos** (etapas 1 a 3 de `docs/PLAN_MODO_ENTRADAS_2026-10-30.md`, `docs/CONTEXTO_OPERADORES_2026-11-02.md`)
**y la barra, etapas 1 a 4.** Entradas 4 y 5 están hechas en la rama (8-nov); **no darle Entradas a nadie, ni tildar a nadie como
Encargada de barra, ni crear operadores sin Cobros hasta que las tres PCs tengan la 6.4.0** (la 6.3.x deja anular una entrega, deja
cobrar a quien no tiene Cobros y lee a la encargada como "sin Barra"). Para mirarlo:
`flutter run -d windows -t tool/operadores_prueba.dart`.

**8-nov (noche), en la rama para la 6.4.0: la Encargada de barra, el cierre por sector y probar la impresora** (detalle en el
CONTEXTO de la barra). La encargada es Barra con un 2 en `permisos_operador.barra` (sin SQL): vende con su caja y ve LAS CAJAS
(`widgets/las_cajas_screen.dart`, la vista de CAJAS del jefe), con la llave **`mandaEnLaBarraProvider`** (jefe en modo jefe o
encargada), que solo usa `cajas_de_la_fiesta.dart`; el catálogo y los precios siguen con `esRolJefeProvider`. En una tablet no se
prende la central (`centralSePrendeAcaProvider`). El cierre de caja de hoy, en modo jefe, tiene **COBROS · BARRA · ENTRADAS**
(`cierre_caja/services/sector_del_cierre.dart`): BARRA va por fiesta y solo mira; los movimientos, REGISTRAR RETIRO y los papeles son de
COBROS. "La impresora de este equipo" tiene **IMPRIMIR UNA PRUEBA** (`ModeloTicket.dePrueba`: no es una venta, no se anota) y el
**nombre de cada impresora**, guardado en el equipo. Ventanas de prueba: `tool/cierre_sector_prueba.dart` y `tool/barra_prueba_web.dart`
(la de la barra, para el navegador; Romi 7777 es la encargada).

**En curso desde el 2-nov (noche): la barra** (`docs/PLAN_BARRA_2026-11-03.md`, 12 etapas, aprobado; estado en `docs/CONTEXTO_BARRA_2026-11-02.md`,
que empieza con **"Para retomar en otro chat"**). Las etapas 1 (la impresora), 2 (los datos) y 3 (las cuentas, `lib/features/barra/cuentas/`, y lo que dice cada papel,
`impresion/modelo_ticket.dart`) se cerraron el 3-nov, y también la 4: **la cajera entra con su PIN (`AppRoleKind.barra`, que nunca arma el
panel), elige la fiesta, abre su caja sin cambio ni turno y vende** (`widgets/barra_home_screen.dart`, `vender_screen.dart`, `cobrar_hoja.dart`;
para mirarla, `flutter run -d windows -t tool/barra_prueba.dart`, y con `--dart-define=papel=pantalla` los papeles se ven como texto, sin
imprimir). **La 5 se cerró el 7-nov: VENTAS** (`widgets/ventas_de_la_caja_screen.dart`): las ventas de su caja; **REIMPRIMIR con freno**
(`VentaDeLaCaja`, `cuentas/reimpresion_de_barra.dart`: solo la última, una vez por vale, con motivo, el mismo vale que salió con COPIA),
IMPRIMIR LO QUE FALTA, el TICKET con precios (sin logo) y **ANULAR, también la cajera**, con motivo (`anular` está en `BarraDeLaCaja`).
**Cada vale que sale se anota en `barra_vales`** (v78; solo se agregan filas; la venta no se toca). **La 6 se cerró el 7-nov: cerrar la
caja** (el candado en VENDER, `widgets/cerrar_caja_barra_screen.dart`): **cuenta a ciegas** (ninguna plata de la caja a la vista;
`modo_barra_cerrado_test` lo vigila), confirma, se cierra y recién ahí ve lo esperado, la diferencia y el cierre entero como el papel, con
lo vendido por producto, las sillas y el historial; solo la nota cambia después (`anotarCierre`). **La 7 se programó el 7-nov: el jefe en la
PC** (`lib/features/barra/jefe/`): la tarjeta BARRA en el Centro de Comando, **la fiesta primero** (abre en la próxima; la de anoche sigue al
día siguiente), CATÁLOGO, PRECIOS con el **recargo por fiesta** (`barra_recargos`, v78, cuarto SQL sin correr; cada cobro arranca con ese) y
la lista en 58 mm, y CAJAS con una tarjeta por caja, el stock de la fiesta, y anular y reimprimir cualquier venta; cada guardado pregunta por
el modo jefe, y arriba está el ícono de la impresora de esa PC (`faltaLaImpresora` avisa si nunca se eligió). **Cerrada el 7-nov con el
recorrido con el mouse: `tool/barra_prueba.dart` pone a la cajera y al jefe lado a lado sobre la misma barra en memoria**, y lo que hace
uno le llega al otro como en la app (el detalle y lo que encontró, en "El recorrido de la etapa 7" del CONTEXTO de la barra). **La 8 se
cerró el 7-nov: el jefe en el iPhone.** En la web BARRA lee y escribe directo en la nube por `BarraNube` (también las fiestas,
`BarraNube.eventos()`), con la única llave `enLaWebProvider` (`barra_del_jefe_provider.dart`; las pantallas del jefe no preguntan por
`kIsWeb`, y nunca por el singleton de Supabase: `test/barra_en_la_web_test.dart`). CAJAS se relee sola cada 30 s y al deslizar hacia
abajo (las tablas de la barra no están en Realtime), y sin impresora: quedan los PDF. Para mirarla, `tool/barra_web_prueba.dart` **compilado
como la web de verdad** (`flutter build web -t … --output build/barra_web_prueba` y un servidor estático, `.claude/launch.json`): el compilador
de desarrollo de la web (`flutter run -d web-server`) se cae con este proyecto y deja la página en blanco. **La central de la barra se
cerró el 7-nov a la noche** (`lib/features/barra/central/`; el detalle en "La central de la barra" del CONTEXTO de la barra): **es la
bajada de la nube, pero por la red del salón.** La notebook de la barra la prende desde BARRA → CAJAS; las tablets la encuentran solas
(preguntan por UDP al 8777, la notebook contesta; si el router no deja, la dirección se escribe a mano en VENDER) y se conectan por
WebSocket al 8797-8806 (la puerta usa 8787-8796). Lo que escribe una caja (`barra_cajas`, `barra_ventas`, `barra_anulaciones`,
`barra_vales`) va a la notebook y de ahí a las demás, que lo guardan **sin encolarlo** con `BarraLocal.guardarDeOtroEquipo`, **el único
camino para escribir una fila que no es de este equipo** (no pisa lo que está en la cola; `sync_engine.dart` no se tocó). Al conectarse
o reconectarse, las dos puntas se mandan todo lo de la fiesta: no hay cola de lo no mandado. Cada escritura de la caja pasa por
`BarraConLaRed`, que avisa por `AvisoALaRed` (`test/barra_con_la_red_test.dart` falla si una no avisa). El catálogo, los precios y el
recargo no viajan por la red del salón. **VENDER, la notebook y Recepción dicen "Todo subido" o cuánto falta** (pedido del usuario), y la
cuenta **no corre sola salvo mientras hay internet y algo está subiendo**: se cuenta cuando el equipo escribe (`AvisoALaRed.escrituras`),
cambia la conexión o baja algo. Probarla: `flutter run -d windows -t tool/central_barra_prueba.dart` (dos tablets y la notebook, con la
central de verdad en esta PC).
**La etapa 9 se cerró el 8-nov: la app entera en Android, firmada** (el detalle en "Etapa 9" del CONTEXTO de la barra). **La clave de
firma vive fuera del repo**, en `Documentos\Junior Eventos\claves` (con su `LEEME.txt`; copia en el Google Drive del usuario);
`android/key.properties` la apunta y no va a git. **Nunca a GitHub: el repositorio es público.**
Android solo actualiza la app con la misma clave: perderla obliga a desinstalar de cada tablet. `build.gradle.kts` firma con ella si
existe; **el instalador frena sin ella y comprueba con `apksigner` que el APK salió con "CN=Junior Eventos"**, y deja
`installer\dist\Junior Eventos v<versión>.apk` (arm64) para el release. La tablet se entera de una versión nueva en la pantalla del PIN
(`versionNuevaEnLaTabletProvider`), y DESCARGAR abre el APK en el navegador (`actualizar_app.dart`). En Android la tarjeta TÓTEM se ve
apagada ("Se proyecta desde la PC", `KioskLauncher.disponible`), y VENDER deja la pantalla prendida (`PantallaDespierta`, un canal propio en
`MainActivity.kt`). **Para saber si algo corre en la tablet se pregunta por `Platform`, no por `defaultTargetPlatform`: en `flutter test`
dice siempre Android.** Probado en el emulador `Recepcion_Tablet` (sin ventana y con `-gpu host`: con `swiftshader` se cae al abrir la app):
`tool/tablet_barra_prueba.dart` como APK, la central de verdad en esta PC y la tablet conectada a `10.0.2.2:8797` por `ws://`: la venta
llegó a la notebook y la anulación volvió; la app de verdad abrió hasta el login. **La etapa 10 se cerró el 8-nov con el
celular Android del usuario y el router de su casa**: conectado a la central de esta PC por el wifi, la TP-POS58 desde Android y sin la
fibra, "todo ok". Queda repetirlo con la tablet y el TP-Link del salón cuando estén, sin código.
**Entradas 4 y 5, programadas el 8-nov (noche), sin publicar** (detalle, las roturas y lo que no se comprobó en "Para retomar en otro chat" de
`docs/CONTEXTO_OPERADORES_2026-11-02.md`): la entrega desde Entradas abre `RetiroEntradasScreen.mostrador`, sin cobrar ni editar; los
botones de cada uno los decide `PermisosDeEntrega`; la familia que debe va a "En caja" (`enCajaProvider`, en memoria) y cuando el pago
baja salta "pagó: ya podés entregar" con sonido; **anular una entrega es solo del jefe, también en la oficina**. Probar:
`flutter run -d windows -t tool/entradas_prueba.dart`. Queda para la instalación: el sonido y la entrega en dos PCs de verdad.
**La barra vende con la app en cada tablet, no
por QR como la puerta, y la central de la barra sigue en pie** (decidido el 7-nov). **Lo que
se imprime en la barra ahorra papel: sin logo en vales, copias, ticket ni cierre, y el ticket sin QR** (pedido del usuario, 7-nov). **Los
PDF de la barra son de 58 mm, una sola hoja larga, nunca A4** (`PapelPdf`; en pantalla, `PapelEnPantalla`: la misma lista de líneas que va
a la impresora). **Debajo del total, EFECTIVO · TRANSFERENCIA · MIXTO; transferencia
es todo lo de Mercado Pago, sin comprobante que tildar; el recargo por transferencia va sobre lo transferido** y la venta lo guarda aparte
(`recargo`: `efectivo + transferencia = total + recargo`). **Las cuentas van en centavos enteros** (`centavos`), y **una venta
anulada no cuenta, tampoco en el efectivo esperado del cierre**. **El papel de cada compra es un vale, no el ticket** (pedido del jefe, 3-nov,
el "3b"): sin logo, sin precios y sin QR, TODO JUNTO o POR SEPARADO (cada vale armado a mano con su "vale por" hasta que no quede nada: `widgets/elegir_vales.dart`), uno por papel, en letras
grandes (`GrandeTicket`), y **el barman se lo queda**: ese es el control, junto con la fiesta y el día impresos y la COPIA marcada. **La silla de la
noche es otra cosa** (6-nov): un producto con "silla" en el nombre (`esSillaDeLaPuerta`) sale aparte, **un vale por silla** con su número, y su pie dice
"Llevá este vale a la recepcionista · Ella suma la silla y se queda el vale" (ver "Las sillas de la noche" en El tótem). La app ya imprime
por Bluetooth desde la PC y desde un celular Android (`lib/features/barra/impresion/`, `flutter run -d windows -t tool/impresora_prueba.dart`), pero todavía no tiene pantallas de barra.
**Los datos** son cinco tablas de la v77 (`barra_productos`, `barra_precios`, `barra_cajas`, `barra_ventas`, `barra_anulaciones`), con su SQL
`supabase/migrations/20261103140000_barra.sql` **sin correr**, y viven en `lib/features/barra/datos/`: `BarraDelJefe` (PC y web) y `BarraDeLaCaja`
(solo en el equipo: la web no vende). **Una venta nunca se edita: anular es otra fila.** El número del ticket es por caja, en la misma
transacción, y una caja vive en un solo equipo. Ninguna tabla de la barra va en la limpieza padre-hija de la cola: perdería una venta sin subir.
**En `BarraNube`, `order` va siempre con `ascending: true`:** el paquete ordena de mayor a menor si no se le dice. La impresora es una **TP-POS58 por BLE**, y la escritura va
sin respuesta: "impreso" no dice que el papel salió bien, hay que mirarlo, **con foto** (el 3-nov el "salió bien" escondía los acentos rotos). Lo que dio
el papel está en `OpcionesEscPos.deLaPrueba`: **los acentos van con la tabla 850** (`tabla_850.dart`; con la 1252 salen letras raras), 32 letras por
renglón (`renglonesDe` parte por palabras), QR nativo y el isotipo. La impresora se recuerda por equipo (`ImpresoraRecordada`) y se conecta sola.
`universal_ble` queda en la 3.1.0 (la 3.1.1 choca con `file_picker` 10), y para que compile en Android `android/build.gradle.kts` le aplica el plugin de
Kotlin (espera el Android Gradle Plugin 9). El `applicationId` de Android es `ar.com.junioreventos.app`. **VENDER tiene dos diseños** (Noche dorada y Mostrador, `estilos/disenio_barra.dart`; cada
equipo recuerda el suyo) **y las fotos de los tragos y las marcas vienen adentro de la app** (`assets/barra/`, 74): cada producto toma la suya por el nombre
(`FotoDeLaBarra.para`: primero lo que se toma, después la cerveza sin marca, al final lo sin alcohol). **Una foto nueva lleva su renglón en
`docs/FOTOS_DE_LA_BARRA.md`** (autor y licencia; un test lo exige), y solo de fuentes libres: nunca de páginas de marcas ni de supermercados.
**Después de la barra, Entradas 4 a 6, y se publica todo en una**, **sin apuro de fecha** (6-nov: "cuando salga nomás, ahora hay más
tiempo"), preguntando. **La 6.4.0 se publicó el 9-nov a la madrugada, con el usuario** (la foto de la mora "antes de 6.4.0", los
cuatro SQL con los conteos iguales, el release `v6.4.0` con el Setup y el APK, y la web). **Instalada en las tres PCs (lo confirmó el
usuario el 10-nov); falta la foto de la mora "después de 6.4.0"**, que es el paso 0 de publicar la 6.5.0. Antes de eso estaba todo programado y probado (27 de 28, 96 %, con la encargada y el cierre por sector). Lo que lleva, la revisión de bugs y el paso a paso: "Para retomar en otro chat" de
`docs/CONTEXTO_v6.4.0_2026-11-06.md`. Lo de antes de publicar quedó hecho el 8-nov: la migración v78 sobre una copia de la base real
(con `barra_recargos`, SHA-256 igual; repetirla si pasan días), el aviso entre PCs contra la nube y **PAPEL con la TP-POS58: contesta**
(con rollo "hay", sin rollo "no hay"), así que el aviso de papel de VENDER sale de verdad.

**La 6.5.0, programada el 9 y el 10-nov, publicada el 10-nov** (`docs/CONTEXTO_v6.5.0_2026-11-09.md`, que empieza con "Para retomar en otro
chat": ahí está lo hecho, **lo que quedó sin probar** y el paso a paso; el plan del 9-nov, `docs/PLAN_PUERTA_PLANO_Y_SORTEO_2026-11-09.md`).
Sin SQL. **PUBLICADA el 10-nov** (tag `v6.5.0`, release con el Setup y el APK, web en Vercel), con las fotos de la mora "después de
6.4.0" y "antes de 6.5.0". **Instalada en las tres PCs (lo dijo el usuario el 10-nov a la noche) y cerrada el 11-nov a las 7:44:**
la ficha de la etapa 12 corregida (`build/corregir_mora_10nov_6.5.0.sql`, una fila, $372.368 → 0, sin ninguna PC trabajando) y la
foto "después de 6.5.0" (642 alumnos), que comparada con la de antes no muestra nada sospechoso. El chat con la
barra (cajeras y encargada con solapas, un puente entre las dos notebooks) lo pidió y **lo dejó para después**:
`docs/pendientes/chat-con-la-barra.md`. Lleva:
- **la Encargada de barra entra con su PIN desde la web del iPhone** (etapa 10): en la web el PIN se le pregunta a la nube
  (`operadorPorLaNube`; **en la nube `operadores_caja.activo` es booleano**), entra solo la encargada (`OpcionesDeEntrada.de(enLaWeb:)`)
  y ve las fiestas y LAS CAJAS (`BarraHomeEnLaWeb`). No vende ni imprime;
- **el inicio y el cierre de caja en un celular** (etapa 11): en el inicio, el título corto y los botones en un menú
  (`encabezado_del_inicio.dart`); en el cierre, un renglón por cosa;
- **el modal del cobro se cierra apenas el pago queda guardado** (`DespuesDeGuardarCobro`, `cerrarRuta`): lo de después no lo frena ni
  dice "Reintentá", y lo que falla queda en `cobros_despues_de_guardar.txt`;
- **la recepcionista ve el plano** en su pantalla (VER EN EL PLANO, VER LA LLEGADA, "Ver el plano entero"; `SalonParaLaPuerta`), sin
  que la tele se entere; el celular lo recibe de la notebook;
- **sillas sueltas** (`sillas_puerta.mesa = 0`, ver "Las sillas de la noche");
- **el chat de la puerta** (ver "Los celulares de la puerta");
- **las mesas de más van lejos y el jefe elige dónde** (ver "El sorteo sobre el plano");
- **la planilla del sorteo sale parada** (10-nov): el cartel pregunta "La hoja: Parada · Acostada", con Parada elegida
  (`PlanillaSorteoPdf.construir(vertical:)`). Acostada, en una impresora puesta en vertical, salía a media hoja o cortada. Los grises y
  las líneas de `PlanillaTema` van más oscuros. La de entrega y el plano siguen acostados. La impresora de la oficina es una Epson L495;
- **el recibo de un evento particular sale entero** (10-nov, `PdfService._buildDocument`, `construirReciboParticularPdf`): ver la trampa
  "En una fila de un PDF…", abajo;
- **una mesa del plano se reserva para quien no es alumno** (los profes, 10-nov): ver "La mesa reservada", en El salón;
- **los profes aparecen en Recepción y el tótem los saluda con su mesa** (10-nov): ver "Los que se sientan en una mesa reservada", en El
  tótem.
**No crear "Silla suelta" en el catálogo, ni usar SILLA SUELTA, ni reservar una mesa con "Es para alguien" hasta que las PCs y las
tablets tengan la 6.5.0.**

**La 6.5.1: las mesas que llegan después del sorteo van al fondo** (programada el 10 y el 11-nov, versión `6.5.1+68`.
**PUBLICADA el 11-nov a la mañana, con el usuario**: foto de la mora "antes de 6.5.1" (642 alumnos), tag `v6.5.1`, release con el
Setup y el APK, y la web. **Instalada en la PC de la casa (11-nov, 7:48): al minuto la mesa se dio sola, como decía el
simulacro. Falta que instale las otras dos, primero la que sortea, y la foto "después de 6.5.1"** (la lista entera, en "Lo
pendiente" del CONTEXTO);
`docs/CONTEXTO_v6.5.1_2026-11-10.md`, que empieza con "Para retomar en otro chat"). Sin SQL. Salió de los audios del jefe después del
sorteo de una escuela de 101 mesas: el candado estuvo bien (**no se cambia la regla de lo pagado**: el usuario lo había pedido y se
descartó al escucharlo), y lo que pidió fue que el último número quede al fondo y que quien llega tarde reciba el número que sigue.
- **La numeración puede terminar al fondo** (Acomodar → "La numeración termina: Junto al escenario · Al fondo"; ver "El salón").
- **La última numeración elegida queda para las fiestas que vienen, en las tres PCs** (11-nov, pedido del usuario; sin tabla ni
  SQL: `NumeracionRecordada`, ver "El salón").
- **Con el sorteo hecho, el cartel del SORTEO pregunta dónde van las mesas que faltan**, y viene elegido "en una mesa nueva, al
  fondo", con el número que sigue (`MesasNuevasAlFondo`).
- **La mesa se da sola** a quien le tocó por un pago posterior al sorteo, **y a quien agrega una mesa después del sorteo con una
  cuota entera de su contrato paga, aunque no pague la mesa en el momento** (`MesaNuevaSola`; ver "Lo que cambia el salón", en
  Roles). Se apaga en un solo lugar: `kMesaNuevaSolaHabilitada`. **El sorteo sigue con "algo pagado": la cuota entera es solo
  para esto.**
- Probado con dos PCs simuladas y una nube de mentira (`test/mesa_nueva_sola_dos_pcs_test.dart`) y con un simulacro sobre una copia
  de la base (`tool/simulacro_mesa_nueva_sola_test.dart`). **No se probó con dos PCs de verdad contra la nube.**
- **El plano se toca desde una PC con la 6.5.1:** una con la 6.5.0 que guarde el salón antes del sorteo lo vuelve a la numeración
  de siempre.

**La 6.6.0: una sola mesa, el papel corto y el cierre con el OK** (programada el 11-nov, versión `6.6.0+69`). **PUBLICADA el
11-nov a las 15 hs, con el usuario**: la migración v79 probada sobre una copia de la base real, la foto de la mora "después de
6.5.1 · antes de 6.6.0" (642 alumnos, sin nada sospechoso), el SQL de `barra_cierres` corrido con los conteos iguales, el tag
`v6.6.0`, el release con el Setup y el APK, y la web. **Reemplazada esa misma noche por la 6.6.1**: llegó a instalarse en la PC de la casa (en las otras dos, sin confirmar), y la foto "después de 6.6.0" no se sacó (ese tramo lo cubre la de "antes de 6.6.1"). La 6.5.1 quedó instalada en las tres PCs (lo confirmó ese día). Entrada: `docs/CONTEXTO_v6.6.0_2026-11-11.md`, que
empieza con "Para retomar en otro chat" (ahí está **lo que no se probó**).
- **Mover una sola mesa** (sin SQL): con una familia de varias mesas, Mover y Cambiar preguntan "¿Cuál mesa querés mover?"
  (`elegirCualMesa`). Con una sola, el toque decide: una vacía (`CambiosDeMesa.moverUna`) o la de otra familia
  (`intercambiarUna`, sin pedir la misma cantidad). **Las fijadas van mesa por mesa**, y `deshacer` igual si la familia conservó
  alguna mesa. El renglón de `mesas_movimientos` es el de siempre. Van por `_cambiarMesas`: ningún guardado nuevo del salón.
- **El papel del cierre de la barra, corto** (sin SQL): por la impresora lo vendido va **por categoría**
  (`ModeloTicket.deCierre(corto: true)`, `CierreDeBarra.porCategoria`), así mide lo mismo se venda lo que se venda. El detalle se
  mira en la app: LAS CAJAS → una caja → **LO VENDIDO**, el filtro de ventas (con "Transferencia" queda la lista para Mercado
  Pago) y **LO VENDIDO DE LA FIESTA**. IMPRIMIR pregunta qué papel (`elegir_papel.dart`).
- **La caja de barra se cierra cuando la encargada acepta** (pedido del usuario, que eligió el aviso en el aparato de ella y no
  el PIN en la tablet de la cajera). Tabla nueva **`barra_cierres` (v79)**, con su SQL
  `supabase/migrations/20261111120000_barra_cierres.sql` (**corrido el 11-nov**). Una fila por paso (`PasoDelCierre`: pedido, ok,
  recontar, cancelado, sin_ok); **solo se agregan filas**, y **`barra_cajas` no cambia: la caja la cierra siempre su propio
  equipo** cuando le llega el ok. Cruza por la central (`tablasDeLaRed`, ahora cinco) y por la nube.
  - La regla, sin pantalla: `PedidoDeCierre` (`cuentas/pedido_de_cierre.dart`). **No compara la hora de un equipo con la de
    otro:** la respuesta se ata al pedido por el id.
  - **La cajera sigue a ciegas también mientras espera** (`_esperar`, que `test/modo_barra_cerrado_test.dart` vigila). Los
    totales los ve solo quien manda en la barra (`mostrarOkDelCierre`, `AvisoDePedidosDeCierre` en `widgets/ok_del_cierre.dart`).
  - Para que ninguna caja quede trabada: LA ENCARGADA ESTÁ ACÁ (su PIN en esa tablet; **solo el de una encargada**, no el del
    jefe), CERRAR SIN ESPERAR a los 3 minutos con motivo (queda marcada en LAS CAJAS) y VOLVER A VENDER.
  - La tablet que espera y el equipo de la encargada **miran su propia base cada 3 s**: no le piden nada a la nube. En la web,
    con la relectura de 30 s de LAS CAJAS.
  - **No usarlo hasta que las PCs y las tablets tengan la versión.**
- **La base del equipo va por la v79: no correr la app desde esta carpeta contra la base de verdad** (las PCs tienen la 78
  hasta que instalen la 6.6.0).
- **`installer\build_installer.ps1` tarda más que el tope de 10 minutos de la herramienta de Claude** y se corta a mitad: se
  hace por pasos, con las mismas comprobaciones (está en el CONTEXTO de la 6.6.0).
- **La 6.6.0 salió con la página del celular de la puerta incompleta** (lo vio el usuario el 11-nov a la noche: íconos como
  cuadraditos): `ISCC` se llevó `build\puesto` a medio copiar, sin la carpeta `assets`. Con internet se ve el texto y no los
  íconos; **sin internet no dibuja nada**. La arregla la 6.6.1, y el instalador ahora **no compila** si faltan
  `FontManifest.json`, la letra de los íconos o `Roboto-Regular.ttf` de la página (tres líneas con nombre en el `.iss`; el
  script lo comprueba antes; `test/instalador_puesto_test.dart`). **Por pasos: mirar esos tres archivos antes de `ISCC` y
  contar en su registro los archivos de `build\puesto`.** Una PC con la 6.6.0 no sirve para los celulares sin internet.
- `tool/barra_prueba_web.dart` no dejaba entrar con PIN desde la 6.5.0 (se lo preguntaba a la nube): arreglado en `armarLados`.

**La 6.6.1: la numeración fila por fila y las adicionales al final** (programada y probada el 11-nov a la noche, versión
`6.6.1+70`. **PUBLICADA el 11-nov a las 23 hs, con el usuario**: la foto de la mora "antes de 6.6.1" (642 alumnos, sin nada
sospechoso), el tag `v6.6.1`, el release con el Setup y el APK, y la web. **El usuario avisa cuando instale en todas las PCs ("mañana te aviso", dicho el 11-nov a la medianoche); falta eso y
la foto "después de 6.6.1".** `docs/CONTEXTO_v6.6.1_2026-11-11.md`, que empieza con "Para retomar en otro chat" y trae **la
guía paso a paso para el jefe**). Sin SQL ni migración. **Arregla además la página del celular de la puerta, que en la 6.6.0
salió incompleta** (ver el último punto de la 6.6.0, arriba). Salió de un audio del jefe para el sorteo del 12-nov: quiere las
mesas principales en las filas de adelante, a todo lo ancho, y las adicionales al fondo.
- **"Fila por fila"**, la tercera numeración de Acomodar (`FinNumeracion.filas`): cada fila cruza la pasarela y la siguiente
  vuelve. Ver "El salón".
- **"Las mesas adicionales: Con su familia · Al final"**, en el cartel del SORTEO. **Viene en "Con su familia"** (el usuario:
  "que le des la opción, porque por ahí puede que no"). Con "Al final": cuántas quedan pegadas a la principal (Ninguna, 1 o 2)
  y **Dejar juntas** por familia. Ver "El sorteo sobre el plano".
- **Lo del cartel no se guarda antes de SORTEAR**; "Fila por fila" sí, con GUARDAR en Acomodar.
- **El plano y el sorteo de esa fiesta, desde una PC con la 6.6.1:** una con la 6.6.0 no conoce "Fila por fila" (la toma por
  la de siempre y, al guardar la config del plano, pierde la clave) ni tiene la opción.
- Probado con un simulacro sobre una copia de la base (`tool/simulacro_adicionales_al_final_test.dart`: sorteando todo lo
  cargado, principales del 1 al 66 y adicionales del 67 al 79; 200 sorteos por caso, todos pasan el control final) y con las
  muestras (`tool/adicionales_al_final_muestra_test.dart`). **No se sorteó de verdad con la opción.**

**La 6.6.2: los papeles sin datos de cobro, y el orden por cumplimiento** (programada y probada el 12-nov, versión `6.6.2+71`.
**PUBLICADA el 12-nov a las 14:37, con el usuario**: la foto de la mora "antes de 6.6.2" (642 alumnos, sin nada sospechoso), el
tag `v6.6.2`, el release con el Setup y el APK, y la web. **Reemplazada una hora después por la 6.7.0**: llegó a instalarse
solo en la PC de la casa, y su foto "después" es la de la 6.7.0;
`docs/CONTEXTO_v6.6.2_2026-11-12.md`, que empieza con "Para retomar en otro chat" y dice **lo que no se probó**; el pedido
entero, en `docs/SPEC_frente_por_cumplimiento_2026-11-12.md`). Sin SQL ni migración.
- **Si se corta la luz mientras se arma el instalador, se compila de cero** (pasó el 12-nov): borrar `build\puesto`, y también
  `build\windows` y `.dart_tool\flutter_build`, porque volver a compilar no reescribe lo que ya dio por hecho. El detalle, en
  "Cómo se publicó" del contexto.
- **Ningún papel del sorteo dice "sin pagar", quién sorteó ni cuántos cambios hubo** (pedido del usuario): la línea es "Sorteo
  del 12/11/2026 21:40 hs" (`RegistroSorteo.lineaParaPlanilla`), SIN MESA va en rojo y nada más, y la planilla para repartir
  no dice "· lejos · en la zona elegida". Los cambios se siguen contando y se ven en PLANO → HISTORIAL. **En un PDF el texto
  sale palabra por palabra: para comprobar que algo no está se busca cada palabra, no la frase.**
- **El candado se ve solo mientras la fijada espera a su familia** (`InfoMesa.conCandado`, una regla para la pantalla y el
  papel). Entregada, es una mesa más; si la ocupa otra familia, el candado sigue. El dato no cambia. El usuario no quiere
  ocuparse del candado: **no ofrecerle un botón para sacarlo** (lo rechazó).
- **En una tele acostada, el salón del tótem es toda la pantalla**: el fondo claro del plano llega a los cuatro bordes
  (`EscenaTotem._conElSalon`, `pantallaCompleta`). El dibujo no cambia de lugar ni de tamaño (`CuadroDelSalon` no se tocó), el
  nombre en una franja va sobre el cartel oscuro, y parada no cambia nada. La idea de animar algo en el plano mientras nadie
  entra quedó en `docs/ideas/totem-plano-animado-en-la-espera.md`: **mostrársela en movimiento antes de programar**.
- **El orden por cumplimiento: programado solo el servicio, sin pantalla** (`eventos/services/cumplimiento_de_cuotas.dart`:
  `CumplimientoDeCuotas`, `PlanDeLaFiesta`, `OrdenPorCumplimiento`, `fraseDelPuesto`). Sale de los pagos, nunca de los campos
  de la mora. La app no lo llama todavía. **La lista de una fiesta se saca con `tool/orden_del_frente_test.dart` sobre una
  copia de la base, lleva nombres y cómo pagó cada uno, y va a `build/`, nunca a git.** El 12-nov se entregó una para fijar
  las mesas a mano.
- **Decidido por el usuario el 12-nov para el orden que se reparte solo:** recorre todo el salón, de la pasarela hacia afuera,
  y el azar solo desempata; tolerancia 0 días; ninguna mesa cambia de número; un historial con una oración por familia, sin
  decir "mora" ni "deuda".

**La 6.7.0: "Cumplimiento debido", la preferencia por cumplimiento** (programada el 12-nov a la tarde, versión `6.7.0+72`.
**PUBLICADA el 12-nov a las 15:47, con el usuario**: la foto de la mora "antes de 6.7.0" (642 alumnos, ningún cambio contra
la de "antes de 6.6.2"), el tag `v6.7.0`, el release con el Setup y el APK, y la web. **Falta que instale, primero la PC que
sortea, y la foto "después de 6.7.0"**, que cubre también la 6.6.1 y la 6.6.2 (la 6.6.2 está solo en la PC de la casa);
`docs/CONTEXTO_v6.7.0_2026-11-12.md`, que empieza con "Para retomar en otro chat": ahí está **lo que falta, en orden**).
Sin SQL ni migración. Las novedades dicen "Nuevas capacidades en el modo jefe, en el plano": el usuario eligió no nombrar
el cumplimiento, porque las ve cualquiera. Él creía que el tilde ya estaba hecho en la 6.6.2 y lo pidió esa misma tarde.
- **Un tilde en PLANO → PERSONALIZAR → Mesas: "Cumplimiento debido"** (el nombre lo eligió él; "Mesas por orden" lo
  confundía con el orden de los números). Prendido, cada familia queda con su mesa, de la que mejor cumplió a la que peor,
  desde la pasarela hacia afuera. "Ver la lista y el porqué" muestra quién quedó dónde, con su oración.
- **No toca el sorteo: le fija a cada familia su mesa** (`OrdenEnElSalon.prender`, por `_cambiarConfig`) **y el SORTEO de
  siempre se las entrega.** Se ve en el plano antes de sortear, destildar lo borra, y Deshacer funciona como siempre. Entregadas,
  no llevan candado. La spec pedía un camino nuevo dentro de `SorteoConPlano`: no hizo falta.
- `MesasDelPaso` (`plano/services/mesas_del_paso.dart`) ordena las mesas del dibujo: **línea** es el puesto de la mesa en su
  fila y su lado contando desde el medio de la pasarela; por columnas, primero toda la línea 1, después la 2. **No mira ni
  cambia números.**
- Lo guardado va en la clave **`frente`** de la config del plano (`OrdenDelPlano`), y las fijadas del orden llevan el motivo
  "Por orden" (`MesaFijada.esPorOrden`): **sin el puesto ni nada de cómo pagó**, porque el motivo lo ve cualquiera. El
  Historial las junta en un renglón sin nombres.
- **Lo fijado a mano y lo libre no se tocan.** Con familias ya con mesa no se tilda ni se destilda. **Con el sorteo por
  división no se prende** (no sabe respetar los bloques): es lo primero que sigue.
- **"Por columnas · Por filas", debajo del tilde** (`RecorridoDelOrden`; el usuario contestó "Ambas" el 12-nov): por
  columnas (viene así) va primero toda la columna pegada a la pasarela; por filas, toda la fila pegada al escenario.
  Cambia solo el orden de `MesasDelPaso.de(armado, recorrido:)`. Se elige antes de tildar; **prendido, tocar el otro lo
  reparte de nuevo**, y con el sorteo hecho no se cambia. Va en la clave `recorrido` de `frente`, solo si es `filas`.
- **Las mesas al costado de la pista cuentan como primera línea** (lo confirmó el 12-nov, mirando el dibujo).
- **Sin modo jefe el tilde no aparece**, a propósito: la pantalla no dice "cumplimiento" a quien no es el jefe.
- Probado con sus tests, con la pantalla entera en memoria, con un simulacro sobre una copia de la base (200 sorteos de
  verdad por columnas y 200 por filas) y **recorrido con el mouse** en `tool/plano_prueba.dart` (12-nov). **No se usó
  todavía en un sorteo de verdad.**
- **El plano y el tilde, desde una PC con la 6.7.0:** una anterior ve esas mesas como fijadas comunes y no tiene el tilde.
- **Lo de arriba es la 6.7.0 como salió. La 6.7.1 lo cambió** (el tilde pasó al cartel del SORTEO): ver abajo.

**La 6.7.1: "Cumplimiento debido" en el cartel del SORTEO, y la cruz para alinear** (programada el 12-nov a la tarde,
**no se publicó sola: salió adentro de la 6.8.0, publicada el 13-nov** (ver abajo; "Por filas" quedó como el dibujo
corregido, que se le reenvió antes de publicar);
`docs/CONTEXTO_v6.7.1_2026-11-12.md`, que empieza con "Para retomar en otro chat" y dice **lo que falta, en orden, y lo
que no se probó**). Sin SQL ni migración. Salió de que el usuario probó la
6.7.0: al tildar en el plano las mesas ya aparecían repartidas ("se pierde la emoción") y el cartel se confundía.
- **El tilde va en el cartel del SORTEO, no en el plano** (`sorteo_mesas_dialog.dart`, `por_cumplimiento`). Antes de
  sortear el plano se ve vacío; al apretar SORTEAR se reparte, salen los números en la grilla y después se ve el plano.
  Tildado, debajo: **Por columnas · Por filas**; se esconde por división, "hasta qué mesa", "lejos" y las mesas nuevas al
  fondo; **queda "Las mesas adicionales: Con su familia · Al final"** (le gusta: primero todas las principales).
- **"Por filas" es el camino de la numeración "Fila por fila"** (`ArmarAMedida.ordenarNumeros(fin: filas)`): cada fila
  entera cruzando la pasarela, y la siguiente de vuelta; en un salón numerado así es 1, 2, 3, 4. **No alternar un lado y
  el otro de la pasarela**: así salió la 6.7.0 y lo corrigió ("1, 2, 3, 4 sin que la pasarela interrumpa").
- **Las fijadas "Por orden" son solo para esa corrida del sorteo: no se guardan** (`OrdenEnElSalon.paraElSorteo`:
  `configDelSorteo` y `configAGuardar`). Lo que queda es `frente` (quién, dónde y por qué). Por eso deshacer el sorteo
  deja el salón vacío, sin candados. **El motor del sorteo sigue sin tocarse.**
- **Con el sorteo ya hecho, reacomoda** sin deshacerlo: las familias que entran al orden van al sorteo como si no
  tuvieran mesa. **Nadie pierde una mesa.** Se queda donde está quien tiene una fijada a mano, quien está de baja y quien
  tiene más mesas que las pagas y menos que las del contrato (al motor solo se le puede pedir "la base" o "todas").
- **El renglón de un reacomodo lleva `_reacomodo`** (`SorteoMesasRegistro.reacomodo`): con eso `UltimosSorteados`
  devuelve a cada familia a su mesa de antes al deshacer "solo lo último"; si alguna ya la tiene otra, no toca a ninguna.
- **En el plano no queda nada del cumplimiento**, salvo en HISTORIAL: "Las mesas se ubicaron por orden: N familias", con
  **VER EL PORQUÉ** solo en modo jefe y mientras alguna familia siga en su mesa (`OrdenEnElSalon.vigente`).
- **Lo que dejó el tilde de la 6.7.0 se limpia solo al sortear** (`sinFijadasDelOrden`, `apagado`).
- **La cruz para alinear** (`plano/services/cruz_de_alineado.dart`, en Acomodar): mientras se arrastra una mesa o un
  sector, dos líneas por su medio; verde y gruesa cuando queda en línea. Un sector se alinea con sectores y con el medio
  del playón; una mesa, con mesas. **A menos de medio paso de la línea queda justo en línea**: de a un cuarto de metro
  podía no caer nunca ahí. Él quería "esa cruz en el mouse", no guías que peguen ni botones de alinear.
- **Antes de publicar quiere las capturas de cada prueba** (está en el celular): se sacan en `tool/plano_prueba.dart`,
  que tiene el cartel de verdad (también con familias sentadas) y un ícono de Historial. **La grilla de verdad no se
  puede abrir en el sandbox.**
- Sigue pendiente el tilde con el sorteo **por división**.

**La 6.8.0: el link del delegado, y todo lo de la 6.7.1** (programada el 12-nov a la noche, versión `6.8.0+74`.
**PUBLICADA el 13-nov a las 8:10, con el usuario**: la foto de la mora "antes de 6.8.0" (642 alumnos; una sola alumna
listada, por un cobro del 12-nov que no saldó toda la mora), el SQL del link corrido con los conteos iguales y **probado
en la nube de verdad** (30 comprobaciones en un bloque que se deshace solo), el tag `v6.8.0`, el release con el Setup y
el APK, y la web. Las novedades dicen "Acompañantes y música desde el celular, y nuevas capacidades en el modo jefe".
**No se instaló: el usuario prefirió instalar directo la 6.9.0** (dicho el 15-nov), así que no hay foto "después de
6.8.0";
`docs/CONTEXTO_v6.8.0_2026-11-12.md`, que empieza con "Para retomar en otro chat": ahí está **cómo se publicó, lo que
falta y lo que no se probó**). **Un SQL en la nube, solo de agregar, corrido el 13-nov**
(`supabase/migrations/20261113120000_link_delegado.sql`: tres tablas y 17 funciones); **sin migración en las PCs**. El usuario pidió algo más fácil que
el Excel para acompañantes y música, y seguro; lo fue decidiendo con una maqueta y pidió probarlo en un sandbox antes de
integrarlo.
- **Convive con el Excel**, que no cambió. PLANILLAS → "Acompañantes y música" tiene debajo **LINK PARA LOS DELEGADOS**
  (`link_del_delegado_panel.dart`): un link **por evento masivo**, con día y hora límite y cuántos delegados (1 a 5).
- **La página** (`?delegado&clave=…`, `lib/features/delegado/pagina/`): sin usuario y **sin código**. Los alumnos activos
  por división; **Guardar** en cada alumno y **Enviar** abajo, una sola vez, con un aviso y una casilla. 2 acompañantes, ni
  uno más; música hasta 300 letras. Lo ya cargado en el programa va gris y no se toca. **Varios delegados no se pisan**:
  el alumno que cargó uno queda a su nombre.
- **A la grilla entra solo lo que el jefe acepta.** TRAER LO CARGADO abre el "Antes de guardar" de siempre
  (`PlanillaDelegado.comparar`, con `LecturaPlanilla.delLink`) y **ACEPTAR Y CARGAR guarda por el `onImportar` del Excel**:
  la ventana no tiene otro camino a la grilla (`test/solo_modo_jefe_test.dart`).
- **Todo va por funciones de la nube; las tres tablas (`links_delegado`, `celulares_delegado`, `cargas_delegado`) están
  cerradas del todo** y no son de la base de las PCs. Nada de `lib/features/delegado/` lee una tabla, y la página no usa
  el reloj del celular: el límite lo decide y lo escribe la nube (`test/link_delegado_cerrado_test.dart`). El SQL **nunca
  escribe en `contratos_alumnos`**.
- **Las reglas se prueban contra el mismo archivo de la migración**, en un Postgres de prueba:
  `tool/delegado_sandbox/` (`npm install` y `node pruebas.mjs`; `node_modules` no va a git). **Un cambio al SQL del link
  se corre ahí antes de darlo por bueno.**
- **El aviso no tiene reloj** (`avisosDelDelegadoProvider`): se pregunta al arrancar y al volver a la ventana. Salta
  cuando un delegado **envía** (o vence con algo sin traer), nunca por cada guardado. Es una alerta **que se toca** en
  ALERTAS del Centro de Comando (`alertas_del_delegado.dart`): abre el evento masivo directo en la revisión
  (`DetalleEventoMasivoScreen(abrirLoDelDelegado: true)`). Y un punto en PLANILLAS.
- De punta a punta: `tool/link_delegado_prueba.dart` compilado como la web y servido por
  `tool/delegado_sandbox/servidor.mjs` (la página y la ventana de verdad, contra el Postgres de prueba).
- **Una llamada a una función de la nube lleva siempre `params`, aunque no mande ninguno**: sin eso la librería manda
  `null` de cuerpo y la llamada falla sin error a la vista (así el aviso del inicio no llegaba).
- **Un SQL de funciones corrido por el conector se comprueba con `md5(prosrc)`** contra la huella del cuerpo de cada
  función del archivo: el conector recibe el texto copiado, no el archivo. **Y una prueba en la nube de verdad va en un
  bloque `do` que termina con `raise exception` con el resultado**: Postgres deshace todo y no queda ni una fila (los
  roles, con `set_config('role', …, true)` y `request.jwt.claims`).
- **No crear links hasta que las PCs tengan la 6.8.0.** Falta, con la versión instalada: crear un link de verdad, abrirlo
  en un celular desde WhatsApp y aceptar desde el programa.

**La 6.8.1: el rótulo de la mora y el recibo reimpreso entero — NO SALE SOLA: va adentro de la 6.9.0** (programada y
probada sobre una copia de la base el 14-nov; el usuario vio los recibos y todo lo que pidió está hecho; esa noche
decidió no publicarla sola y sacar todo junto en la 6.9.0; `docs/CONTEXTO_v6.8.1_2026-11-14.md`, que empieza con "Para
retomar en otro chat"). Se programó en la rama **`release/6.8.x`** (desde el tag `v6.8.0`, carpeta
`..\arguello_events_6.8.x`) y cada commit está también acá; **de esa rama no se publica nada**. Antes de publicar la
6.9.0 se vuelve a correr el comparador de la mora sobre una copia nueva y se le mandan los papeles. Sin SQL ni migración. Una familia reclamó un recibo del 14/11 que nombraba
una cuota ya cobrada, y el jefe avisó que los recibos reimpresos salían con menos datos.
- **Cada línea de mora va a lo que dice su concepto** (`MoraTrackedOrigen._repartirMoraDelLote`; specs
  `docs/SPEC_remanente_mora_por_concepto_2026-11-14.md` y su Anexo D, sin nombres). La plata no cambia: el comparador
  lo vigila. La regla de la 6.8.0 queda copiada solo para comparar (`test/helpers/inferir_de_la_6_8_0.dart`).
- **Para un cobro ya guardado, las cuotas del arrastre son las que nombra su texto** (`arrastreDeUnaLinea`,
  `cuotasNombradasDelArrastre`): la reconstrucción desde los pagos no sabe de perdones ni exenciones. Solo se saca una
  si otra línea anterior ya la nombró y no se debía; con un perdón, ninguna. Sin respaldo para repartir, un renglón
  "Cuotas 2, 3 y 4" con la suma. Lo mostró el comparador: **antes de cambiar cómo se nombra la mora, correrlo**
  (`tool/rotulo_mora_antes_despues_test.dart` en la 6.8.0 y en la versión, `tool/comparar_rotulo_mora.py`, sobre una
  copia de `tool/copiar_base_solo_lectura.py`).
- **El recibo reimpreso sale con el cobro entero** (`ReciboDeUnCobro`: REIMPRIMIR del Estado de cuenta, "Generar
  recibo" y Finanzas), sin anulados.
- **El recuadro verde de todo recibo explica cada mora** (pedido y aprobado por el usuario): título "MORA ABONADA EN SU
  TOTALIDAD / PARCIALMENTE / EN ESTE PAGO · N moras", una tabla **"Mora de · Debía · Pagó · Quedó" siempre** (también
  cuando todo se paga entero: lo eligió él, para que todos los recibos tengan el mismo formato), el renglón que explica
  la mora pagada en partes y el pie. Con un perdón en la ficha, solo lo pagado. La tabla no junta cuotas en "y N cuotas
  más".

**La 6.9.0: los arreglos de la noche, la 6.8.1 adentro y la venta de entradas — PUBLICADA el 15-nov a la noche, con
el usuario** (plan aprobado el 13-nov; `docs/CONTEXTO_v6.9.0_2026-11-13.md`, que empieza con "Para retomar en otro
chat": ahí está **cómo se publicó, lo que falta y lo que no se probó**). Versión `6.9.0+75`, tag `v6.9.0`, release
"Junior Eventos 6.9.0" con el Setup y el APK, y la web. Las novedades dicen "Venta de entradas, y correcciones en la
mora y en los recibos". **Un SQL en la nube, solo de agregar, corrido el 15-nov**
(`supabase/migrations/20261113200000_venta_de_entradas.sql`: las cinco tablas, con los conteos iguales y probado que
un anónimo no ve ni escribe nada). **La 6.8.0 no se instaló: las PCs saltan directo a la 6.9.0** (las de la 6.5.1, con
la base de la 78 a la 80: probado sobre una copia). **Falta: que instale (primero la PC que sortea) y avise, y la foto
de la mora "después de 6.9.0"**, que cubre de la 6.6.1 en adelante.
- **Parte A, programada y guardada entera** (sin SQL ni migración): 8 de los 9 problemas de la revisión del 13-nov
  (`docs/SPEC_arreglos_antes_de_las_fiestas_2026-11-13.md`, con la segunda revisión al final) y ocho chicos.
  **El P6 (la mesa "principal" con "Al final") no se toca: un sorteo hecho queda como está** (decisión del usuario).
- **Parte B, la venta de entradas** (`docs/SPEC_venta_de_entradas_2026-11-13.md`): **hecha la etapa 1** (los datos:
  cinco tablas nuevas, v80, `lib/features/entradas/datos/`, el motor y el SQL
  `supabase/migrations/20261113200000_venta_de_entradas.sql`, **sin correr**) **y la etapa 2** (14-nov: las cuentas,
  `lib/features/entradas/cuentas/`, puras, sin pantalla ni base). **La maqueta de las pantallas** (`docs/maqueta_venta_de_entradas_2026-11-14.html`;
  `preview_start` con `maquetas`) **la aprobó el usuario el 14-nov.** Hecha la **etapa 3** (14-nov): el permiso
  "Vende entradas" (Entradas con un **2** en `permisos_operador.entradas`, sin SQL; la llave
  `puedeVenderEntradasProvider`) y PRECIOS (en ENTRADAS de la fiesta, solo en modo jefe). Hecha la **etapa 4**
  (14-nov): la caja de entradas, VENDER (`entradas/widgets/vender_entradas_screen.dart`, con la hoja del cobro de la
  barra) y el comprobante de media hoja (`entradas/pdf/`). **Hechas el 15-nov la etapa 5** (VENTAS:
  `entradas/widgets/ventas_de_entradas_screen.dart`, historial, reimprimir, "Pago verificado" y anular, las dos
  últimas solo del jefe, y el historial impreso) **y la 6**: CERRAR CAJA en VENDER
  (`entradas/widgets/cerrar_caja_entradas_screen.dart`, a ciegas, con su papel de media hoja), ENTRADAS en el cierre
  de caja (`cierre_caja/widgets/sector_entradas.dart`) y la entrega con lo vendido a la vista y VENDERLE ESAS
  ENTRADAS. **La 7, el 15-nov a la tarde: la ventana de prueba, el recorrido con el mouse y las capturas, hechos**
  (falta publicar con el usuario: "Lo que sigue" del CONTEXTO). `tool/venta_entradas_prueba.dart` pone la tablet de
  Carla y la PC del jefe lado a lado, **cada una con su base** (`EntradasDeUnEquipo`), y una nube de prueba sube lo
  guardado a los 2 s (CORTAR INTERNET lo deja en la cola); `test/venta_entradas_prueba_test.dart` la vigila. Se le
  mandaron las capturas (`build/capturas_6.9.0/`). Al recorrerla apareció que **VENDER quedaba en "1 venta subiendo"
  con la venta ya en la nube**: ahora escucha `pendingStream` del motor (`MotorDePrueba.pendiente` en las pruebas).
  La revisión final de toda la 6.9.0 encontró 6 problemas medios (la tele, la caja abierta después del mediodía y tres
  del recibo reimpreso), arreglados. **La hoja A4 del historial de ventas en la "forma C"** que eligió el usuario
  (un renglón por venta y otro solo si hace falta; las hojas armadas con medidas fijas para imprimir **por hojas**,
  con el cartel Todo junto · Por hojas) **se cerró el 15-nov a la noche**: muestra de 1.000 entradas mandada, 43
  roturas detectadas y una segunda revisión independiente (13 confirmados, 11 arreglados, 2 eran límites ya
  anotados en la 6.8.1). Falta lo de antes de publicar (la v80 y el comparador sobre una copia de la base).
  - **El papel con medidas fijas se mide con la letra de la app** (`test/historial_de_entradas_test.dart`, "con las
    letras de la app"): Outfit tiene los números de distinto ancho ("0004" salía "000") y **un PDF con Outfit no se
    lee palabra por palabra** (`palabrasDelPdf` da vacío), así que se mide con `PdfFont.stringMetrics`. **Lo que no
    entra en una pw.Page no se dibuja, sin error**: los totales con muchos repetidos desaparecían; ahora se parten
    entre hojas (`HojaDelHistorial`). Lo que no entra en su columna va entero en el segundo renglón.
  - **Una tanda está "impresa" solo si sus hojas dicen lo mismo** (`HistorialEntradasPdf.firmaDeLasHojas`).
  - **La fiesta que ya pasó y sigue por una caja abierta va al final y marcada**, en Entradas y en la barra
    (`laFiestaYaPaso`, `enElOrdenDeLasFiestas` en `dia_de_la_fiesta.dart`), y la lista se relee al volver de VENDER.
  - **En la ventana del tótem, lo que guardó y le llegó a la principal no le gana a la principal**
    (`PreferenciasDeLaVentana`, `_sinEntregar`).
  - **Quien vende no ve sumas de plata en VENTAS ni en su historial impreso** (`conPlata`): cuenta su caja a ciegas.
  - **Dos alumnos con el mismo nombre ya no se pisan los números** (`RetiroEntradas.tramosDeOtros` los junta). (Que
    la entrega sin cargo no diera un número vendido cambió en la 6.9.3: son dos talonarios.)
  - **Las cinco tablas de entradas y `entradas_retiro` están en `tablasDeLaPuerta`**: sin el SQL de la v80 en la nube,
    "Lista para trabajar sin internet" no queda lista.
  - **El efectivo "anulado después del cierre" de una caja cerrada sale de lo anotado al cerrar**
    (`CierreDeEntradas.esperadoAlCerrar` = lo contado menos la diferencia), no de comparar la hora de dos equipos: la
    tablet que cierra sin internet no sabe de lo que el jefe anuló antes desde la oficina.
  - **Lo que escribe la venta en este equipo avisa con `avisarQueCambioLaVenta`** (ENTRADAS del cierre no se entera
    por la bajada: no baja de ningún lado). Una pantalla nueva que escriba en la venta tiene que avisar.
  - Pendiente, con el motivo: anular la misma venta desde dos PCs a la vez
    (`docs/pendientes/anular-dos-veces-desde-dos-pcs.md`).
- **Para trabajar:** `bash tool/suite_por_tandas.sh` (la suite entera) y `bash tool/romper_una_regla.sh <casos>` (las
  roturas a propósito). Mientras corre la suite no se escribe en `lib/` ni en `test/`.
- **Lo que dejó la etapa 4 como regla:**
  - **VENDER arma `PedidoDeEntradas` de nuevo en cada dibujo** con lo escrito, y guarda con `guardarEn`; antes de
    abrir una caja o guardar, `_frenaSinPermiso()` (`test/solo_modo_jefe_test.dart` lo exige en
    `lib/features/entradas/widgets/`).
  - **La venta se guarda antes de abrir el comprobante**: sin impresora, igual queda.
  - **Nada de la venta nombra la tabla de los pagos**, ni para releer: escucha `contratos_alumnos`.
  - **Las pantallas de la venta se miran con `tool/venta_entradas_muestra_test.dart`** (el tema claro de la app,
    `test/helpers/tema_de_la_app.dart`): mirándolas aparecieron tres defectos de diseño con todos los tests en verde.
  - Para montar una pantalla de la venta en un test: `EntradasEnMemoria` y `EntregaEnMemoria` (`test/helpers/`).
- **Las cuentas de la venta de entradas** (lo que las pantallas tienen que usar, sin hacer otra cuenta al lado):
  - `PrecioDeEntradas`: el precio de hoy (**la anticipada rige hasta su último día inclusive, a la medianoche de
    Argentina**) y el de los lugares adicionales, **siempre sobre el valor de la entrada, nunca sobre la anticipada**.
  - `LugaresDeLaFamilia`: cuántas al 50 % le corresponden, compró y le quedan. **No se guarda: se cuenta cada vez**
    de la cuenta del alumno y de las ventas no anuladas.
  - **Dos talonarios desde la 6.9.3:** `NumerosDeEntradas.ocupadosDeLaVenta` (solo lo vendido) es el `deOtros` de
    VENDER, y `ocupadosDeLaEntrega` (solo lo entregado sin cargo) el de la entrega. Una venta anulada **con** las
    entradas devueltas libera sus números; sin devolver, quedan anulados para siempre.
  - `PedidoDeEntradas`: lo que decide VENDER. **La pantalla guarda con `guardarEn`**, que manda al repositorio lo
    mismo que arma `venta(...)`; el descuento a mano lo decide `puedeDescontar`, no la pantalla.
  - `CierreDeEntradas`: **una anulada no cuenta, tampoco en el efectivo que tiene que haber**; los descuentos a
    mano van en su renglón (el 50 % de los lugares no es uno); la diferencia de una caja cerrada es la que se anotó
    al cerrar, y lo anulado después va aparte.
- **Una venta de entradas no es un pago de cuota:** no toca saldo, mora, el cierre de COBROS, el contrato ni el
  salón. `test/venta_entradas_no_toca_test.dart` lee `lib/features/entradas/{datos,cuentas,widgets,pdf}` y falla si
  aparece algo de eso. Una venta nunca se edita: anular es otra fila.
- **La base del equipo va por la v90 (el stock del día y los proveedores, 9-dic, salió en la 6.9.18 a la 6.9.20; las PCs
  tienen la 89 hasta instalarla): no correr la app desde esta carpeta contra la base de verdad.** La v89
  (`devoluciones`, 3-dic) salió en la 6.9.13. La v87 (`entradas_correcciones`) y la v88
  (`entregas_por_excepcion`) salieron en la 6.9.11.
  La v86 es del 30-nov (`lugares_vistos`, salió en la 6.9.8).
- **La v85 (28-nov: `como_lo_nombran`, el locutor; la v84 es el precio de lista, las
  recetas de los tragos y los retiros y el cambio de la encargada): no correr la app desde esta carpeta contra la base
  de verdad** hasta que esta PC tenga instalada la versión con la v85. Los arneses que no abren la base sí.
- **El locutor, "Cómo lo nombran" (28-nov, a medias, sin publicar; lo hecho y lo que falta en "Etapa D" del CONTEXTO
  del 4-dic):** tabla aparte `como_lo_nombran` (v85; **la ficha de la oficina no cambia**: `PersonaPuerta.nombre` sigue
  siendo lo cargado y `nombrado` es lo cambiado), un solo camino para escribir (el pedido `QuePide.nombrar` por
  `ResolvedorDePedidos`, con firma y conflicto), y CÓMO LO NOMBRAN en la tarjeta de la familia. Falta el locutor en la
  central, su página, el tótem y el sync.
- **Desde la página del iPhone nada se repite a ciegas** (28-nov, tercera revisión): lo mandado sin respuesta queda
  "por confirmar" (`QuedaPorConfirmar`) y se reenvía con el mismo número al reconectarse; las pantallas de la barra dicen
  el error con `textoDelError` (`barra/datos/aviso_al_anotar.dart`), nunca "probá de nuevo" si el error es un
  `AvisoAlAnotar`. **Una pantalla de la barra nueva que guarde algo y la use la página, igual.** Los PIN se prueban de a
  uno por dirección en la central (`_deAUnoPorIp`).
- Lo que la Parte A dejó como regla:
  - **La fiesta sigue en la lista de la barra y de Entradas hasta el mediodía siguiente**
    (`primerDiaDeLasFiestasQueVienen`, `common/utils/dia_de_la_fiesta.dart`). No "desde ayer": con fiestas dos noches
    seguidas se abriría la caja equivocada.
  - **La ventana del tótem no escribe las preferencias** (`PreferenciasDeLaVentana`): cada ventana es otro proceso y
    en Windows cada guardado reescribe el archivo entero con su copia; pisaba la sesión. Le pide a la principal por el
    puente (`guardar_preferencia`), que guarda solo `totem_config_v1_<evento>` y `totem_orient_v1_<evento>`. Un test
    lee los archivos de esa ventana y falla si alguno usa `SharedPreferences` a mano.
  - **`totemConfigProvider` nunca emite la config de fábrica ante un error** y reintenta hasta leerla una vez;
    Personalizar no guarda si la fila de la nube ya no es la que se abrió (`sigueComoSeAbrio`).
  - **En la puerta, todo lo que sube ya va por `_subirYa` con `markCompleted(leidaCon:)`**: `_syncImmediately` no
    existe más (borraba de la cola un ingreso hecho mientras subía otra cosa de esa persona).
  - **El aviso entre equipos tiene sus nombres en `core/services/pulso_entre_equipos.dart`**; la web lo manda al
    anotar un paso del cierre de la barra, y la tablet que espera el OK baja solo `barra_cierres`
    (`SyncEngine.bajarCierresDeLaBarra`) mientras espera.
  - **`PcDespierta`** le avisa a Windows cada 30 s que hay uso mientras la tele está a la vista o una central
    prendida (sin nada que soltar). No alcanza con la tapa cerrada.
  - Recepción pregunta antes de pasar la tele o la central de los celulares a otra fiesta (`elegirEventoEnRecepcion`).
  - `tool/kiosco_prueba.dart --dart-define=auto=true` corre solo, sin mouse, y no escribe las preferencias del
    programa instalado (comparte ese archivo: `%APPDATA%\Junior Eventos\Junior Eventos\shared_preferences.json`).
- **Publicada el 15-nov** (lo de antes de publicar quedó hecho: la migración v80 sobre copias de la base real desde
  la 79 y desde la 78, el comparador de la mora sin sumas movidas, la foto "antes de 6.9.0" sin nada sospechoso, el SQL
  con su OK). **No tildar "Vende entradas" ni cargar precios hasta que todas las PCs y las tablets tengan la 6.9.0.**

**La 6.9.1: "Primero las familias de una sola mesa" en el cartel del SORTEO — PUBLICADA el 16-nov a la tarde, con
el usuario** (foto de la mora "antes de 6.9.1" sin nada sospechoso, sin SQL, tag `v6.9.1`, release con el Setup y el
APK, y la web; `docs/CONTEXTO_v6.9.1_2026-11-16.md`, que empieza con "Para retomar en otro chat": ahí está **cómo se
publicó y lo que falta, en orden**). **Falta que la instale (primero la PC que sortea) y la foto "después de
6.9.1".** Pedido del jefe: las familias con una sola mesa en el contrato adelante y las
que tienen adicional detrás; se combina con "Con su familia · Al final" y con Cumplimiento debido (cada grupo por
cumplimiento). Sin SQL ni migración; el motor del sorteo y el puntaje del cumplimiento no se tocaron.
- **De lo que elige el cartel a lo que se sortea hay un solo camino: `SorteoDelCartel`** (`eventos/services/
  sorteo_del_cartel.dart`), que usan la pantalla de la fiesta, `tool/plano_prueba.dart` y las pruebas de punta a punta
  (`test/helpers/plano_en_memoria.dart` monta el PLANO de verdad).
- **Reglas del usuario (16-nov): ninguna familia de una sola mesa va atrás, y la principal va siempre con sus
  adicionales.**
- **El salón justo (decidido el 16-nov sobre un dibujo): solo cuando no entra de otra forma, la familia con
  adicional tapa el hueco junto a la pasarela con sus mesas una detrás de la otra**, del mismo lado
  (`FamiliasEnLosHuecos`, las menos familias posibles; también en Cumplimiento debido, que antes las dejaba
  partidas sin avisar). El cartel lo dice en gris (`una_mesa_detras`); el rojo, solo si ni así entra.
- **"Juntas" es una sola regla, `MesasJuntas`** (`plano/services/mesas_juntas.dart`): seguidas y pegadas (los
  tramos de siempre) o una detrás de la otra, nunca en diagonal ni a los dos lados de la pasarela. La usan el
  control final del sorteo (`validar`), el dibujo y el papel (`FamiliasEnElPlano`: cápsula, no aro punteado) y
  el aviso de Mover. **El motor y `tramosPegados` no cambiaron.** En un plano ya sorteado no cambia ninguna mesa:
  solo se dibuja con cápsula una familia que ya tenía una mesa justo detrás de la otra.
- La mesa adicional "a confirmar" quedó afuera de la 6.9.1: se terminó en la 6.9.2 (su Parte 4, abajo).

**La 6.9.2: la planilla del sorteo, el descuento según el sorteo, el link del delegado de nuevo y la mesa adicional
"a confirmar" — PUBLICADA el 18-nov a las 14 hs, con el usuario** (se llamaba 6.10.0: él le puso 6.9.2 el 18-nov;
`docs/CONTEXTO_v6.9.2_2026-11-17.md`, que empieza con "Cómo se publicó" y "Para retomar en otro chat": ahí está **lo
que falta, en orden**). Versión `6.9.2+77`, tag `v6.9.2`, release con el Setup y el APK, y la web. Las novedades dicen
"Link de los delegados mejorado, y nuevas capacidades en el modo jefe". **Un SQL en la nube, solo de agregar, corrido
el 18-nov** (el del link) y probado en la nube de verdad; sin migración en las PCs (la base sigue en la 80). Foto de
la mora "antes de 6.9.2" sin nada sospechoso. **El 18-nov a la noche el usuario dijo que cree que ya está en las tres
PCs** (PLANILLAS ya dice "Link para los delegados"), y se sacó la foto "después de 6.9.2" (`e3ea7b63…`, 642 alumnos):
comparada con la de antes, nada sospechoso (22 fichas tocadas por cobros o ediciones, ninguna mora que subiera). Las
tablets: sin confirmar. Hasta que todos los equipos la tengan: **no vender entradas desde uno sin esta versión.**
- **Parte 1, programada: la planilla del sorteo usa la cuenta de la entrega** (`RetiroEntradas.entradasDe`). En la
  mesa principal, los con cena y las generales que completan sus 8; aparte, "8 al 50 %" debajo de la adicional y "2
  al 50 %" debajo de las sillas. Antes sumaba las sillas como generales ("1 con cena · 9 generales").
- **Parte 2, programada y probada (18-nov): el descuento es solo para lo que la familia tenía al sorteo** (regla del
  usuario, 17-nov). La mesa adicional y las sillas extra **cargadas al sorteo, pagadas o no**, van con el descuento de
  PRECIOS y se compran cuando quiera; **lo agregado después paga el precio del día, sin descuento** (la 6.9.3
  corrigió el texto, que decía "la entrada entera": el código ya cobraba el precio del día).
  - `EntradasDeAlumno` ya no tiene `alCincuenta`: `conDescuento`, `sinDescuento`, `aComprar`, `deMesas`, `deSillas`.
  - Cada sorteo del jefe anota `_lugares` en su renglón (`LugaresAlSorteo`, `eventos/services/lugares_al_sorteo.dart`);
    **el sorteo de la fiesta es el primer renglón del jefe en pie**. Lo lee `fotoDeLosLugaresProvider`: si no se
    puede leer, todo va con descuento.
  - **Las fiestas ya sorteadas: el jefe acepta una lista** (ENTRADAS → PRECIOS → REVISAR LA LISTA,
    `eventos/widgets/lugares_al_sorteo_dialog.dart`). El programa propone por las huellas (`LugaresAlSorteo.enDuda`):
    viene **tildado "paga entera" solo lo que tiene huella de que vino después** (el alumno cargado después del
    sorteo, o la mesa que el programa dio sola sin ningún pago de mesa hasta ahí); lo demás queda **"para revisar",
    sin tildar** (no se le cobra entera a nadie por una duda). Hasta que acepte, todo va con descuento, y ENTRADAS se
    lo recuerda en modo jefe.
  - **Aceptar le agrega `_lugares` al renglón del sorteo que ya existe: es la única excepción a "solo se agregan
    renglones"**, aprobada por el usuario con el plan (un renglón aparte rompería "deshacer solo los últimos", el
    HISTORIAL y la línea de los papeles). Un solo camino: `RevisionDeLugares` (`eventos/services/revision_de_lugares.dart`)
    → `SorteosMesasRepository.completarLugares`, que reescribe **el texto crudo** con la clave agregada
    (`resultadoConLugares`: no pierde una clave que la versión no conozca) y sube la fila como `insert` (en la nube,
    `upsert`). **Pide internet y relee todo antes de guardar** (`SyncEngine.bajarParaLosLugares`); si la lista cambió
    mientras se miraba, muestra la nueva. Solo en modo jefe, y la venta de entradas no puede llamarlo
    (`test/solo_modo_jefe_test.dart`, `test/venta_entradas_no_toca_test.dart`).
  - **Lo que cuenta es cuándo se AGREGÓ, no cuándo se pagó** (el usuario, 27-nov). Para una fiesta sorteada antes de la
    6.9.2 se averigua con **las copias de la base** (`Documentos\Junior Eventos\backups\antes_de_vNN.db`:
    `mesa_extra_cantidad` y `sillas_extra_cantidad` de cada ficha ese día) y con **`mora_fotos.contrato_updated_at`**
    (la última vez que se tocó la ficha en cada foto). **Una lista aceptada no se vuelve a abrir desde el programa**:
    el 27-nov se corrigieron tres alumnos en la nube con su OK. `tool/lugares_para_aceptar_test.dart` calcula, con el
    código del programa, lo que quedaría anotado. **El arreglo va en la versión del 4-dic** (un registro en la nube
    de cada cambio de mesas o sillas; ver "EMPEZAR POR ACÁ" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`).
  - **La lista no vive en `lib/features/entradas/`**: lee alumnos y pagos, que la venta no toca. PRECIOS recibe la
    foto y un `revisarLugares` de quien lo abre.
  - `sorteos_mesas` está en `tablasDeLaPuerta`: la tablet que vende sin internet necesita el registro.
  - **Una prueba que monte la entrega o VENDER reemplaza `sorteosMesasRepositoryProvider`**
    (`EntregaEnMemoria.reemplazos`): sin eso la pantalla va a leer la base y, en `flutter test`, se queda esperando.
    Para la lista, `RevisionEnMemoria` (`test/helpers/revision_en_memoria.dart`).
  - Simulacro sobre una copia de la base (`tool/simulacro_lugares_al_sorteo_test.dart`, 18-nov): 5 fiestas sorteadas
    sin revisar, 6 lugares tildados y 8 para revisar; sin aceptar nada, las cuentas de todos dan igual que hoy; y
    guardar lo aceptado no cambia ninguna otra tabla, renglón ni columna. **La lista lleva nombres: va a `build/`.**
  - **Un equipo con la 6.9.x no conoce la regla y vende todo con descuento:** al publicar, no vender entradas desde un
    equipo sin esta versión.
- **Parte 3, programada, probada y cerrada (18-nov): el link del delegado, de nuevo** (el usuario vio la maqueta
  y dijo "hacé la mejor que a vos te parezca": se hizo la forma B, todo en una hoja). La suite entera y las roturas
  a propósito, hechas ("El cierre de la Parte 3" del CONTEXTO).
  - **Un SQL nuevo en la nube, solo de agregar, corrido el 18-nov** (el link estaba en uso: 7 links, 169
    cargas; quedaron como estaban):
    `supabase/migrations/20261118120000_link_delegado_reabrir.sql` (la columna `cargas_delegado.enviado_at`, la tabla
    `cambios_delegado` y funciones: de 17 a 22). **Ninguna función cambia de firma**; lo de más va en funciones
    nuevas (`delegado_alumnos_estado`, `delegado_historial`). La web vieja anda con el SQL nuevo; **la ventana y la
    página nuevas no andan con el SQL viejo**.
  - **El delegado es la persona, no el celular** (`delegado_llave(nombre)`): el mismo nombre entra desde otro
    celular aunque el cupo esté lleno, y el cupo cuenta personas.
  - **Todos corrigen todo** (con un cartel antes de tocar lo de otro o lo del programa), **Enviar no cierra** (se
    envía las veces que haga falta; guardar después deja ese alumno "sin enviar"), **cierra solo la fecha límite** y
    **se reabre las veces que quiera** (una fecha futura lo prende). Cada guardado queda en el historial
    (`cambios_delegado`, solo se agregan filas), con quién y cuándo.
  - **A la grilla sigue entrando solo lo que el jefe acepta**, por el `onImportar` del Excel.
  - **La ventana propia**: PLANILLAS ▾ → "Link para los delegados" (solo en modo jefe) y la alerta del Centro de
    Comando abren `link_del_delegado_ventana.dart` (`link_del_delegado_panel.dart` ya no existe; "Acompañantes y
    música" quedó solo con el Excel). **`detalle_evento_masivo_screen.dart` es el único que lee
    `linkDelDelegadoProvider`** (`_abrirLinkDeLosDelegados`); la ventana recibe el link ya armado.
  - **El aviso mira cada carga** (`delegado_aviso`): avisa mientras haya algo enviado sin traer, no por la hora del
    último traer (un delegado que enviaba con la revisión del jefe abierta no avisaba nunca). **`traido` va siempre
    con la lista de alumnos.**
  - Las reglas: `tool/delegado_sandbox/` corre los dos SQL en orden (`node pruebas.mjs`, 77). **Las roturas a
    propósito del SQL: `node roturas.mjs`** (43 casos, sobre una copia; el archivo de verdad no se toca). De punta
    a punta: `tool/link_delegado_prueba.dart` compilado como la web y `preview_start` con `delegado-sandbox`.
  - **Lo que contesta la nube lo lee el programa en una prueba** (`test/nube_del_delegado_se_lee_test.dart`, con
    `test/datos/nube_del_delegado.json`, que saca `node muestras.mjs` del SQL de verdad). **Si cambia el SQL del
    link: `node muestras.mjs` y después esa prueba** (si no, `pruebas.mjs` falla en M1).
- **Parte 4, programada y probada (18-nov): la mesa adicional "a confirmar"** (pedido del jefe, 16-nov). La
  adicional que no está paga entera se ve **"a confirmar"**: sin ninguna palabra de plata, porque la familia puede
  estar mirando. Sin SQL ni migración.
  - **Sale de los pagos, nunca de los campos del contrato**: `AdicionalesDeLaFamilia`
    (`eventos/services/adicional_a_confirmar.dart`; lo de las mesas se reparte de la primera adicional a la última).
    **Sin los pagos (null) no se marca ninguna.** Los lee `pagosPorContrato`, para la puerta y para el PLANO.
  - **En la puerta** (Recepción, el celular y el tótem): la línea apagada "Mesa adicional 15 · a confirmar", al
    tocarla "Esta mesa la confirma el jefe", no se le suman sillas y el tótem enciende solo las mesas pagas. **La
    recepcionista no cobra ni anula.**
  - **En el PLANO** la mesa va punteada, apagada y con un relojito (`PintorPlano._aConfirmar`; **el papel no la
    distingue**). En la tarjeta de su familia: "Mesa adicional N · a confirmar" y, **solo en modo jefe**, "A pagar"
    con **COBRAR** y **ANULAR**; sin modo jefe los dos se ven apagados con el motivo y sin el monto.
  - **COBRAR no guarda nada**: el plano se cierra y devuelve `CobrarDesdeElPlano`, y la fiesta abre **el cobro de
    siempre** (`_abrirPlano` → `_mostrarModalPagoAlumno`). Cuando el pago entra o baja de la otra PC, la mesa vuelve
    sola a la normalidad (el plano relee con `pagos_contrato_alumno`).
  - **ANULAR, solo con $0 pagado y con internet** (`_anularAConfirmar`). Dos pasos, en este orden: la familia deja
    esa mesa (`CambiosDeMesa.soltarUna`, por `_cambiarMesas`: su renglón, la puerta al día; **sin tipo de movimiento
    nuevo**, es un "mover" con una mesa menos, motivo "Mesa adicional anulada") y después la adicional se baja del
    contrato (`BajaDeAdicional`). Antes de guardar baja las fichas y los pagos (`bajarParaLosLugares`) y vuelve a
    mirar que siga sin pagos. Si lo segundo falla, lo dice en rojo y la mesa ya quedó vacía. No ofrece DESHACER, y
    **deshacer no devuelve una mesa que ya no está en el contrato**.
  - **La ficha de un alumno se edita por un solo camino: `guardarEdicionDeAlumno`**
    (`eventos/services/edicion_de_alumno.dart`, donde también viven `datosEdicionAlumno` y `camposMoraDelAlumno`). Lo
    usan Editar alumno y ANULAR; `test/solo_modo_jefe_test.dart` falla si aparece otro.
  - Los guardados del salón del plano siguen siendo `_guardar`, `_cambiarConfig` y `_cambiarMesas`.
  - Para mirarlo: `tool/plano_prueba.dart` (con "Familias con mesa", PEREZ y SOSA la tienen a confirmar; el ícono de
    la izquierda apaga el modo jefe) y las capturas de `tool/a_confirmar_muestra_test.dart`.
  - **Un equipo con la 6.9.1 o anterior no la conoce**: ve esa mesa como una más y el tótem la enciende.
- **Un PDF se pasa a imagen con `tool/pdf_a_png.ps1`** (25-nov, PowerShell con el lector de PDF de Windows:
  `& tool/pdf_a_png.ps1 -Pdf <archivo> -Carpeta <carpeta>`); hasta ahí no había con qué (ni `pdftoppm` ni un paquete
  de Python). Lo de abajo sigue valiendo para leer el texto. Y un PDF armado con las
  letras de la app no se lee con `palabrasDelPdf`: las muestras en PDF se le mandan para que las mire él, y lo que
  dicen se comprueba en los tests con la letra de fábrica.

**La 6.9.3: VENDER con la entrega adentro, la entrega en dos partes, PRECIOS nuevo y Entradas para rendir — PUBLICADA
el 22-nov a la tarde, con el usuario** (los dos SQL corridos y probados en la nube, tag `v6.9.3`, release con el Setup
y el APK, y la web; **falta que la instale, primero la PC que sortea, y la foto de la mora "después de 6.9.3"**) (`docs/CONTEXTO_v6.9.3_2026-11-20.md`, que empieza con "Para retomar en otro chat":
ahí está **lo que falta, lo que no se probó y el paso a paso para publicar**). Sale del audio 6 del jefe (lo que se
vende son las anticipadas; las pulseras y las generales de los alumnos llegan aparte). La versión sigue en `6.9.2+77`:
al publicar, `6.9.3+78`, novedades **"Actualizaciones y estabilidad"**. **Dos SQL en la nube, solo de agregar,
corridos el 22-nov** (`supabase/migrations/20261120120000_entradas_entregas.sql` y `20261121120000_entradas_para_rendir.sql`) y
**la v81 y la v82 en las PCs, que solo crean una tabla cada una** (las dos probadas sobre una copia de la base real:
la v81 el 20-nov, la v82 el 22-nov, de la 80 a la 82 de una y en dos pasos, `tool/verificar_migracion_v82_test.dart`).
- **Lo que pidió el 22-nov (hecho):**
  - **Ningún papel de la venta sale solo**: el comprobante (aviso de VENDER: IMPRIMIR EL COMPROBANTE, después VER
    DE NUEVO con COPIA), la constancia (IMPRIMIR LA CONSTANCIA; CONSTANCIA sale REIMPRESA solo con movimientos) y el
    cierre (IMPRIMIR EL CIERRE; después de LISTO, Cierre de caja → ENTRADAS, la impresora del renglón). **Un papel
    nuevo de la venta va con su botón, nunca solo.**
  - **El número del talonario es obligatorio en cada venta** (`kTalonarioObligatorio`, en `PedidoDeEntradas.falta`);
    las generales sin cargo siguen opcionales.
  - **PLANILLAS → "Para el DJ"** (`planilla_dj_pdf.dart`): egresado, acompañantes y música, nada más, sin modo jefe.
  - **PRECIOS en otras fiestas**: al guardar, "¿Poner estos precios también en otras fiestas?"
    (`PreciosEnOtrasFiestas`, `fiestasParaLosPreciosProvider`, que las pruebas reemplazan). Con "el mismo día" no
    se tilda una fiesta que es ese día o antes; la de anoche no se ofrece.
  - `entradas_config` y `sorteos_mesas` están en `_tablasDelCobro`: el precio llega enseguida a la tablet.
  - **Los papeles de la venta (venta, rendición y cierre) tienen la forma del recibo de pago de las cuotas**
    (`recibo_de_entradas_pdf.dart`, `EmisorDelRecibo`), en media A4; **el del cierre no dice la diferencia**.
- **Los dos talonarios:** lo que se vende (las anticipadas, `NumerosDeEntradas.ocupadosDeLaVenta`) y lo que se
  entrega sin cargo (las generales de los alumnos, `ocupadosDeLaEntrega`) ya no se frenan entre sí; cada uno no deja
  repetir lo suyo. **Los números de las generales son opcionales.**
- **PRECIOS:** "¿Qué se vende ahora? ANTICIPADA · GENERAL" (`cuentas/eleccion_de_precios.dart`); sin SQL, las mismas
  columnas. **Lo agregado después del sorteo paga el precio del día, sin descuento** (antes decía "la entrada entera").
- **A PAGAR vende solo lo pagado entero, cosa por cosa** (`eventos/services/lugares_pagos.dart`, de los pagos): la
  mesa adicional o la silla paga entera se le vende aunque deba otra cosa; la que no, "a confirmar". **Lo que frena
  A PAGAR es `RetiroEntradas.bloqueoDeLaVenta`** (sin la deuda: sin mesa, mesas que no coinciden, no entran), no
  `bloqueo`, donde la deuda va primero y tapaba esos frenos.
- **La entrega en dos partes:** las pulseras VIP con cena y las generales, cada una cuando llega, en
  **`entradas_entregas`** (v81, solo se agregan renglones; el estado de cada parte es su último renglón). **Un solo
  camino: `EntregarParte`**, y el único que escribe la tabla es `entregar_parte_de_la_app.dart`. Con las dos partes
  se escribe también la fila completa de `entradas_retiro` (para la 6.9.x, el plano y la planilla vieja); **sin
  internet no**: la escribe `completarLaFila` cuando vuelve la red. **`EntregaPorPartes.frenoPorLaOtraParte`**: si
  la otra parte se entregó con otra cuenta y entre las dos se pasaría de lo sin cargo, no se entrega (lo revisa el
  jefe). Anular una parte o las dos, solo el jefe, con motivo.
- **VENDER:** un solo botón con "Vende entradas"; la lista con el filtro (Pagó todo · Debe · Ya retiró · Todos, y
  Revisar si hay alguien), el total de la fiesta, GRATIS en dos renglones, A PAGAR por origen y la planilla por
  material. **Lo que baja con VENDER ocupado se relee al terminar** (`_hayQueReleer`).
- Probado: la suite entera (5.724), `test/entregar_parte_en_la_base_test.dart` contra SQLite de verdad, las roturas
  de `tool/roturas_6.9.3.txt` (16 de 16), una revisión independiente (5 arreglados) y el recorrido con el mouse.
- **"Todo subido" de VENDER es que no queda nada** (`952900a`): la línea cuenta ventas, entregas (por familia,
  `familiasSinSubir`) y cambios de la caja (`cambiosSinSubir`) con `PendientesDeEntradas`. Una escritura nueva de la
  venta o de la entrega tiene que entrar en alguna de las tres cuentas.
- **La caja de entregas** (pedido del usuario el 20-nov, en la misma 6.9.3, sin SQL): en Cierre de caja → ENTRADAS,
  debajo de las cajas de venta y siempre, lo entregado sin cargo **por quién lo entregó**, con el detalle de cada
  entrega, las anuladas e IMPRIMIR en A4. La cuenta es `CajaDeEntregas` (`eventos/services/caja_de_entregas.dart`),
  sin otra cuenta al lado (`ResumenPorPartes`, `EstadoDeLaEntrega`). **Toda prueba que monte el cierre de ENTRADAS
  reemplaza `cajaDeEntregasDeLaFiestaProvider`** (`reemplazosDelCierre`): si no, leería la base del equipo. Sin
  contar material (descartado por ahora).
  - **Los 8 arreglos de su revisión, hechos el 20-nov a la noche** (detalle en "Los arreglos del 20-nov (noche)" del
    CONTEXTO). Qué pasó con cada entrega sale de **`HistoriaDeLaEntrega`** (`entrega_por_partes.dart`): las mismas
    novedades y el mismo orden que `EstadoDeLaEntrega`, **lo último de cada historia es lo que dice el estado**. Cada
    entrega lleva cómo quedó cada parte (`ComoQuedoLaParte`: sigue, anulada, o "NO CUENTA: se volvió a entregar"), y
    la pantalla y el papel leen solo `EntregaDeLaCaja.estado`. Las anulaciones se cuentan por acto (misma hora y
    quién) y las que no van al lado de una entrega se ven en "Anulaciones de una entrega anterior".
  - **Lo de familias hoy de baja va en las filas y el TOTAL** (decisión del usuario: "la tabla suma justo"), con una
    línea que dice cuánto es. **La conciliación** (los tests): filas − bajas = la tarjeta de arriba, también las
    familias (`familiasConTodo + familiasConUnaSolaParte`).
  - **La planilla de entrega pasa por `imprimirPlanillaDeEntregaProvider`** (VENDER y la impresora de la entrega):
    las ventanas de prueba la reemplazan, igual que `imprimirEntregasSinCargoProvider`; `test/arneses_sin_base_test.dart`
    falla si una ventana con el cierre o la entrega no lo hace.
- **Lo que falta de la 6.9.3, en orden**, en "Para retomar en otro chat" del CONTEXTO (22-nov): de "Entradas para
  rendir", la ventana de prueba y las muestras, y el cierre (roturas 36 a 61, la regla 61, `verificar_migracion_v82` sobre una copia, la
  suite y una revisión independiente); de antes, las muestras de la caja, el recorrido con el mouse (con el permiso del
  usuario), que mire las capturas, preguntarle por "Emitido:" 3 horas antes en otros papeles
  (`docs/pendientes/horas-corridas-en-otros-papeles.md`) y publicar con él. El arreglo 9 y las roturas 21 a 35 quedaron
  hechos el 20-nov (`ca149c0`). Y lo que sumó la auditoría del 21/22-nov (punto 6 de "Lo que falta"): que PRECIOS y
  la lista del sorteo lleguen enseguida a la tablet, contar sobre una copia cuántas familias quedan trabadas, y cuatro
  preguntas para el usuario.
- **No usar PRECIOS nuevo, entregar por partes ni dar entradas para rendir hasta que todas las PCs y las tablets
  tengan la 6.9.3**: una 6.9.x ve una entrega a medias como "Pendiente", junta los talonarios y vendería los números
  de un bloque para rendir.
- **Entradas para rendir (21 y 22-nov, adentro de la 6.9.3; etapas 2 a 6 de 9 hechas, sin publicar;
  `docs/SPEC_entradas_para_rendir_2026-11-20.md`, maqueta aprobada; lo programado, en "Entradas para rendir: lo
  programado" del CONTEXTO).** Al que se le dan entradas sin plata (un egresado o alguien de afuera) las vende y rinde
  después: al precio del día en que se las llevó (queda fijo), toda la plata, sin comisión, con los números reservados.
  **La pulsera no se vende** (lo aclaró el usuario el 20-nov): lo único que se vende son las anticipadas; las pulseras
  VIP y las generales se entregan sin cargo. **La regla de quién retira sin cargo no cambió** ("olvidá el viceversa").
  - **Tabla `entradas_para_rendir` (v82; solo se agregan renglones: `dio`, `vendio`, `devolvio`, `no_volvieron`,
    `anulo` con id fijo)**, con su SQL `supabase/migrations/20261121120000_entradas_para_rendir.sql` **sin correr**. La
    escribe solo `EntradasLocal` (`darParaRendir`, `rendir` en una transacción, `noVolvieron`, `anularDeParaRendir`).
  - **La plata de una rendición es una venta común de `entradas_ventas`**: sin familia, a nombre de quien rinde, con un
    renglón "<precio> · para rendir" (`MovimientoParaRendir.sufijoDelRenglon`) al precio fijo y sin descuento; entra en
    el cierre de la caja que cobró y se anula en VENTAS con `devueltas: false`.
  - Las cuentas, en `cuentas/para_rendir.dart` (`ParaRendir.de`, `errorAlDar`, `errorAlRendir`, ...); VENDER no vende
    ni propone un número de un bloque (`ocupadosParaRendir`); **la entrega sin cargo no mira los bloques** (dos
    talonarios).
  - Dar, NO VOLVIERON y anular: solo el jefe, con la llave al empezar y **otra vez después de la ventana**; rendir, con
    "Vende entradas" (`_frenaSinPermiso`, también dos veces). Quien vende no ve plata en el aviso de VENDER.
  - **Los papeles (22-nov):** la constancia (`pdf/para_rendir_pdf.dart`, una A4 con dos copias de media
    hoja, "sin pulseras", sin lugar para firmas desde el 2-dic; sale con IMPRIMIR LA CONSTANCIA y con CONSTANCIA) y el comprobante de la rendición
    (`DatosDelComprobante.rendicion`: Recibió/Rinde; después de rendir con venta y en VENTAS → REIMPRIMIR). **Ningún
    papel de lo vendido dice "pulseras"**, salvo el historial A4, que espera una pregunta al usuario (cambiar su texto
    cambia `firmaDeLasHojas`). **Una ventana de prueba que llegue a PARA RENDIR reemplaza
    `abrirConstanciaParaRendirProvider`** (`test/arneses_sin_base_test.dart`).
- **El locutor (en pausa, `docs/SPEC_locutor_2026-11-18.md`) pasa a la v85**: la v81 es de la entrega en dos partes,
  la v82 de las entradas para rendir, la v83 del stock por barra y la v84 del precio de lista, las recetas y los
  retiros.
- **Los tragos llevan receta** (26-nov, WhatsApp del jefe; `docs/maqueta_recetas_y_estilos_2026-11-27.html`): lo que
  va en cc (fernet, coca, vodka) **no se cuenta en la barra**, solo calcula botellas para GANANCIA
  (`CuentaDelProveedor.paraElProveedor`); lo que va entero (el Speed del vodka) **baja de su stock**. Toda cuenta del
  stock de la barra recibe las ventas por `RecetasDeLaBarra.paraElStock`; las cuentas de la plata, no. **El stock de lo
  que no se vende solo se carga en PRECIOS sin tildar** (se guarda con `activo: false` y precio 0), y el "Quedan" de un
  trago con receta es lo menor entre su propio stock y lo que alcanza lo entero (28-nov). El precio de
  lista (`barra_costos`) es solo del jefe y **no baja a una tablet** (`SyncEngine.bajaLoDelJefe`).
- **En PRECIOS, un trago es un renglón más** (27-nov, noche): su precio de lista sale de las botellas, y **cómo se
  prepara va en una línea chica debajo del nombre**; tocándola se abre su ventanita (`_abrirReceta`). Nunca la receta
  abierta en la lista ni un bloque de botellas ("como mucho un pequeño subtexto", el usuario). **El precio de lista, lo
  que se gana, las recetas y GANANCIA son solo del jefe en modo jefe** (`veElCostoYLaGanancia`): sin modo jefe, PRECIOS
  ni los lee.
- **"Precio de lista · lo que me cobra el proveedor" y "Le debo al proveedor"**, siempre esas palabras, en pantalla y
  en papel (27-nov: la primera maqueta no lo convenció por eso y por lo repetido). Nunca "lista" sola ni "costo".
- **Los retiros y el cambio de la encargada** (`barra_caja_movimientos`, `MovimientoDeCaja`; 27-nov): los anota la
  encargada desde su sesión, en cualquier caja (también la suya), siempre con motivo; nunca la cajera ni con el PIN de
  la encargada en su tablet. Solo se agregan filas, y sobre una caja cerrada no (`CajaYaCerrada`). Cruzan por la red
  del salón **antes que `barra_cierres`**. **Toda pantalla o papel que diga el efectivo esperado pasa `movimientos:`**
  (`test/cierre_con_retiros_test.dart` lo lee). **Y dice quién lo hizo** (28-nov, el usuario: "que diga quién"):
  `CierreDeBarra.rotuloDelCambio` y `rotuloDeLoSacado` ("Cambio que dio Romi", "Sacó Romi y el jefe";
  `quienesLoHicieron`), nunca "la encargada" fijo.
- **"¿Volvió el vale?" al anular** (28-nov, decidido por el usuario; sin SQL): `pedirAnulacion`
  (`barra/widgets/anular_venta_dialog.dart`) pregunta SÍ, LO TENGO · NO, YA SE ENTREGÓ (una venta de solo sillas no
  pregunta). La respuesta va **al final del motivo** (`AnulacionBarra.marcaValeNoVolvio`, `valeVolvio`,
  `motivoParaMostrar`: lo que se muestra y se imprime). **La plata cuenta toda anulada (`ventasAnuladas`); el stock,
  solo las del vale de vuelta (`ventasAnuladasConElVale`)**, y GANANCIA lo entregado sin el vale como perdido.
  `test/volvio_el_vale_test.dart` falla si una cuenta del stock usa `ventasAnuladas(`. Una versión anterior lee la
  marca como parte del motivo y devuelve el stock: no anular "sin el vale" hasta que todos tengan la versión.
- **La página del iPhone de la encargada y del repositor** (28-nov, sin publicar; detalle en "Etapa B" del CONTEXTO del
  4-dic): la sirve la central de la barra (`/pagina` y los archivos de `{app}\barra_pagina`, `ServirArchivos`), se entra
  **solo con el PIN** (no viaja; `QuienEsQuienEnLaBarra.paraLaPagina`) y vuelve sola con la ficha de la noche. **No es
  una caja.** Lo que anota (`tablasDeLaPagina`) lo guarda la notebook **con su cola** (`guardarDeLaPagina`) y recién
  ahí la página lo da por hecho. Nunca le llega el precio de lista. Es `lib/barra_pagina_main.dart` con las mismas
  pantallas (`LasCajasScreen`, `StockDeLasBarrasScreen`) y `BarraDeLaPagina` en memoria; **un texto de esas pantallas
  que hable de "la web" o "internet" mira `enLaPaginaDeLaBarraProvider`**. Un símbolo fuera de Roboto en esas
  pantallas necesita una letra que venga con la app (sin internet no hay respaldo; la página usa Outfit).

**La 6.9.4: la planilla del sorteo por número de mesa y DAR MESA — PUBLICADA el 26-nov a las 6:55** (lo pidió él:
foto de la mora "antes de 6.9.4" sin nada sospechoso, tag `v6.9.4`, release con el Setup y el APK, y la web;
**instalada en las tres PCs (29-nov) y cerrada: la foto "después de 6.9.4" (`46b1ca16…`) no mostró nada sospechoso**; `docs/CONTEXTO_v6.9.4_2026-11-25.md`, que
empieza con "Para retomar en otro chat"; los nombres del caso, en `build/nombres_6.9.4.md`, fuera de git). Sale de la rama **`release/6.9.x`**
(desde el tag `v6.9.3`, carpeta `..\arguello_events_6.9.x`): la feature tiene la v83 y lo del 4-dic a medio hacer y
**no se publica de ahí**. Versión `6.9.4+79`, sin SQL ni migración. Lo de esa rama está también acá con `cherry-pick`.
- **La planilla:** el cartel suma "Orden: Alfabético · Por número de mesa" (`OrdenPlanillaSorteo`,
  `PlanillaSorteo.porMesa`): todo el salón de la mesa 1 a la última, cada adicional en su número.
- **La principal de una familia es la primera mesa anotada** (`SalonMesas.principal`, `enOrdenDelContrato`,
  `mesasEnOrden`), no la de número más bajo: con "107, 106" es la 107. **`ContratosRepository.asignarNumerosMesa`
  conserva la principal primera** (`MesasExtraUtils.conLaPrincipalDeAntes`): todo lo que escriba `numero_mesa` pasa
  por ahí. El plano (`OcupantePlano.principalAnotada`) y la puerta (`GrupoPuerta.principal`) la respetan. Para lo
  sorteado (todo de menor a mayor) no cambia nada, y mover una sola mesa lo sigue dejando de menor a mayor
  (`CambiosDeMesa.reemplazar`). La columna MESA de la grilla dice "107 y 106 (1 extra)" (`SalonMesas.textoMesas`).
- **DAR MESA** (solo modo jefe, con internet; `MesaQueDaElJefe`, `_darMesa` en la pantalla de la fiesta, "SIN MESA ·
  DAR MESA A TODOS"): la fijada, después **una mesa del fondo que quedó vacía**
  (`MesasNuevasAlFondo.vaciasDelFondo`; primero a quien ya tiene mesa) y si no una nueva. **La mesa sola también usa
  la vacía**, pero solo si queda de menor a mayor (`soloSiQuedaEnOrden`). El renglón lleva `delJefe` + `automatico`.
- **No usar DAR MESA hasta que todas las PCs y la notebook de la puerta tengan la 6.9.4**: una 6.9.3 lee "107, 106"
  con la principal en la 106.

**La 6.9.5: todo lo del 4-dic, más el locutor en el chat y el salto solo a la Tele 2 — PUBLICADA el 29-nov a la
noche, con el usuario** (los 4 SQL corridos con los conteos iguales, las 4 correcciones de lugares, tag `v6.9.5`, release
con el Setup y el APK, y la web; novedades "La tele como tótem, la barra por noche con encargada y repositor, y el
locutor"). **Falta que la instale (PCs, notebooks, tablets y teles) y la foto de la mora "después de 6.9.5"** (la de
antes es `5fe1f099…`). **Entrada: "EMPEZAR POR ACÁ" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`** ("Cómo se publicó" y lo
que falta). Sale de la rama feature (base v85; las PCs van de la v82 a la v85). Plan del chat:
`C:\Users\lover\.claude\plans\estamos-hablando-que-todo-memoized-dawn-of-1dc7400e-e6a7-46fe-b863-942a7d469abf.md`.
- **Lo que anota el repositor también va por noche, como las cajas** (29-nov, pedido del usuario para practicar el 30-nov
  y que la Técnica arranque limpia): `StockPorBarra.deLaNoche` pasa solo `movimientosDeLaNoche`; **cada noche arranca con
  el stock y el reparto del jefe** (PRECIOS, de la fiesta). El "voy en camino" se cumple contando las reposiciones de toda
  la fiesta (`avisos_previos` se anota así). **Toda pantalla nueva que liste o cuente movimientos del stock usa la noche.**
- **El efectivo esperado negativo se explica** (`CierreDeBarra.porQueDaNegativo`): toda pantalla o papel de la barra que
  diga el esperado la muestra debajo (`test/cierre_con_retiros_test.dart` lo vigila).
- El APK pesa 88 MB porque lleva la página del celular para la tele (`assets/puesto`).
- **El locutor está en el chat de la puerta** (`6f9c581`): su id en el chat es `idDelLocutorEnElChat` (`locutor:` + su
  celular), viaja marcado (`PuestoDelChat.locutor`), y fuera del chat **sigue sin poder hacer nada**. Un celular de la
  puerta no entra con un id `locutor:`.
- **El salto solo a la Tele 2** (`SaltoALaTele2`, `recepcion/central/salto_a_la_tele_2.dart`): la Tele 1 les dice a los
  celulares y al locutor dónde está la Tele 2 (`respaldo`); la Tele 2 guarda los códigos de la Tele 1
  (`CodigoCentral.guardarLosDeLaTele1`) y los usa al tomar la lista; las páginas, a los 20 s sin la Tele 1, prueban las dos,
  mandan lo pendiente y **se recargan desde la Tele 2** con el código, el nombre y el id en el link (`irAOtraPagina`).
- **La Tele 2 toma la lista sola a los 3 minutos** (`TomaLaLista`, `tele/toma_la_lista.dart`): esa noche no hay nadie con
  el PIN. **Manda la que nunca se apagó:** la Tele 1 mira si otra tomó su lista solo al arrancar (y entra como Tele 2); la
  que tomó la lista y ve a la Tele 1 viva se la devuelve. Lo tomado queda por noche (`TomaGuardada`). El celular de la
  escuela de la Tele 1 dice "Sin tele" (`TeleDelCelular.sinTele`). El detalle y lo que encontró la revisión, en el CONTEXTO.
- **Frenar una corrida de roturas en segundo plano no la frena en Windows**: el bash y su `flutter test` siguen vivos y,
  con otra corrida encima, se pisan los respaldos (el 29-nov quedaron tres archivos con la rotura puesta). Antes de correr
  roturas, mirar que no quede ninguna (`Get-CimInstance Win32_Process` con `romper_una_regla|flutter_tester`).

**La 6.9.6: la tele acostada muestra el plano completo — PUBLICADA el 30-nov a las 0:20, con el usuario** ("publica
cuando todo esté"; vio las capturas y le gustaron). Versión `6.9.6+81`, tag `v6.9.6`, release "Junior Eventos 6.9.6" con
el Setup y el APK, novedades **"La tele acostada muestra el plano completo"**, y la web. Sin SQL ni migración. Foto de la
mora "antes de 6.9.6" (`d64bda68…`, 656) contra "antes de 6.9.5": nada sospechoso. **La 6.9.5 no hace falta
instalarla: se instala directo la 6.9.6. Falta que la instale (PCs, notebooks, tablets y teles) y avise, y la foto de la
mora "después de 6.9.6"**, que cubre también la 6.9.5. Lo que lleva: ver "Acostada, el plano completo" en El tótem y
"LO ÚLTIMO" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`. **Para que salgan las flechas en la Técnica, el jefe tiene que
agregar el Ingreso en su PLANO** (no lo tenía; anda también con la 6.9.5). Y **una Pista**, para que lo de la espera vaya adentro del
salón y el plano ocupe toda la tele, como Rotonda (sin Pista va al costado; probado con una de prueba). **La tele Quint
es de 32 bits**: el release lleva también `Junior.Eventos.v6.9.6.32.bits.apk` (sumado el 30-nov con su OK); el aviso de
versión nueva le ofrece el de 64 (no anda) y el instalador no arma el de 32 a `installer\dist`: **al publicar, sumarlo a
mano** (`app-armeabi-v7a-release.apk`, con `apksigner`).

**La 6.9.7: la tele con el control, los números y las actualizaciones — PUBLICADA el 30-nov a la mañana**:
- tag `v6.9.7`, release con el Setup y **los dos APK, el de 64 bits y el de 32 bits**, y la web. Sin SQL;
- foto de la mora "antes de 6.9.7": `8c46fd24…`, sin nada sospechoso;
- **en la tele salen los números de las mesas**: `zoom` de la `VistaPlano` del tótem = los píxeles por punto, y en la PC
  no cambia nada;
- **la Quint la instaló sola desde el menú del tótem** (lo confirmó él el 30-nov);
- **falta:** que instale en lo demás y la foto "después".

**30-nov (de madrugada): la tele con el control — salió en la 6.9.7** (el detalle en
"LO ÚLTIMO" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`).
- **Atrás del control lo atiende solo el `PopScope` de `PantallaTele`**: `_vuelven` es solo `escape`. Con la tecla
  también, se atendía dos veces y el menú "no salía". La prueba manda la tecla y el "volver", como la Quint.
- **El puntero de la tele** (`puntero_de_la_tele.dart`, en el `builder` del `MaterialApp`): las flechas lo mueven y OK
  hace clic, solo con `esTele` y fuera del tótem (`SinPuntero`). En la PC y las tablets devuelve el hijo tal cual.
- **La tele se actualiza sola desde el menú del tótem**, con el PIN del jefe y el APK de sus bits
  (`actualizar_la_tele.dart`, `apkAssetUrl(bits:)`). **El instalador ya deja el APK de 32 bits**: al publicar, subir
  los dos.

**La 6.9.8: los dos talonarios y "lo sacado después del sorteo" — PUBLICADA el 30-nov a las ~10:35, con el usuario**
(tag `v6.9.8`, release con el Setup y los dos APK, la web y el SQL de `lugares_vistos` con su OK; foto de la mora
"antes de 6.9.8" `97469a37…`, 0 sospechosos). **Falta que la instale y avise, la foto "después de 6.9.8" y, con todos
los equipos en la versión, volver a correr la sección 3 del SQL.** El detalle, en "LO ÚLTIMO" de
`docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`.
- **Lo vendido son dos talonarios, y uno no frena al otro** (regla del usuario): **anticipadas** = todo lo sin
  descuento (afuera, para rendir, lo que una familia agregó después del sorteo: el renglón `suelta`); **entrada
  bonificada** = lo que una familia compra con descuento (el renglón `lugar`; "los de afuera no tienen descuento").
  El talonario sale del tipo del renglón, nunca de un descuento a mano. **Las pulseras VIP y las generales sin cargo no
  comparten talonario con lo vendido.** (La 6.9.8 sacó el tilde de los números de ENTREGAR; **la 6.9.9 lo volvió a
  poner**: ver abajo.)
  - Cada renglón de la venta lleva sus números (`RenglonEntradas.numeros`, en el JSON de `renglones`, sin SQL);
    `VentaEntradas.numeros` sigue con todos juntos (para las versiones de antes y los papeles). **La única cuenta de
    qué números son de cada talonario: `NumerosDeEntradas.deLaVenta(v, TalonarioDeEntradas)`.** Una venta de antes
    sin números por renglón va por el tipo; una de antes que mezcla, en los dos.
  - VENDER tiene un juego de casilleros por talonario (`_Casilleros`: `vender_*` las anticipadas, `vender_bon_*` la
    bonificada); con las dos cosas en una venta, los dos casilleros, un cobro y un comprobante.
- **Lo sacado después del sorteo y vuelto a poner va sin descuento** (regla del usuario; el caso: una familia de una
  escuela, 4 sillas al sorteo, 3 el 28-nov, 4 otra vez el 30-nov). Tabla **`lugares_vistos` (v86)**: lo que
  la familia quedó teniendo cada vez que se le bajó algo; la anota **solo `guardarEdicionDeAlumno`**
  (`LugaresAlSorteo.vistoSiBajo`) y la cuenta `LugaresAlSorteo.vigente(registros, vistos:)` deja de lo anotado al
  sorteo lo más bajo desde entonces. **Toda prueba o ventana que monte la entrega, VENDER o el plano reemplaza
  `lugaresVistosRepositoryProvider`** (`LugaresVistosEnMemoria`): si no, la pantalla va a la base y se queda esperando.
  SQL `supabase/migrations/20261130120000_lugares_vistos.sql` **corrido el 30-nov**: su sección 3 cargó lo ya
  registrado en `lugares_cambios`. **El usuario pidió que reconcilie al instalar, sin tocar la nube a mano**; la sección
  3 se vuelve a correr cuando todas las PCs tengan la versión.
- Hasta que todos los equipos tengan la 6.9.8, los de antes siguen con un solo talonario para lo vendido, piden números
  al entregar y dan el descuento a lo vuelto a poner.

**La 6.9.9: los números de las generales — PUBLICADA el 30-nov a las ~14:30, con el usuario** ("Sí, publicá"; tag
`v6.9.9` en `7f566a8`, release "Junior Eventos 6.9.9" con el Setup y los dos APK, novedades "Entradas: los números de
las generales vuelven a la entrega, y el jefe los puede corregir", y la web; sin SQL ni migración; foto de la mora
"antes de 6.9.9" `cb259013…`, 0 sospechosos). **Falta que la instale y avise, y la foto "después de 6.9.9"**, que
cubre también la 6.9.8. El detalle, en "EMPEZAR POR ACÁ" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`. En la
Técnica las generales sin cargo se numeraban: la 6.9.8 había sacado el tilde, y la que entregaba empezó en el 100 y
anotó "6" por "106".
- **ENTREGAR vuelve a tener "Vienen con número"** (opcional, como en la 6.9.7), y **el "Del" viene escrito con el
  próximo número** (el más alto entregado a otra familia + 1; `FormularioEntregaParte._proximoDelTalonario`).
- **NÚMEROS DE LAS GENERALES** (ENTRADAS de la fiesta, al lado del total de las partes; **solo en modo jefe**, con
  internet; `eventos/widgets/numeros_de_las_generales_screen.dart`): la primera y la última entrega, "Empezó en el",
  "El próximo del papel" (avisa si faltan o sobran, y CONTAR DESDE EL PAPEL PARA ATRÁS), y **todas se recalculan
  solas** en el orden de la hora. Tocar una entrega marca dónde saltó el talonario (las que siguen continúan desde
  ahí, también con dos tramos), y ▲▼ la pone en el orden en que se cortaron los papeles. La cuenta, pura:
  `NumerosDeLasGenerales` (`eventos/services/numeros_de_las_generales.dart`). **La lista de las entregas no está
  siempre a la vista** (el usuario: "parece una lista infinita"): se abre con VER Y ACOMODAR, o sola cuando no
  coincide con el papel o hay un error (`_hayQueMirar`).
- **Se guarda con un renglón nuevo** de `entradas_entregas`, `accion = 'numeros'` (`EntregaEntradas.correccionDeNumeros`),
  que en `motivo` lleva **el id de la entrega que corrige**: va atada por el id, no por la hora. **No es una novedad
  de la parte** (`accion` da null: la 6.9.8 lo ignora). Los números que valen los dice
  `EntregaEntradas.numerosCorregidos` (la última corrección de cada entrega), y los leen `EstadoDeLaEntrega` (también
  `EstadoDeUnaParte.renglonId`) y `CajaDeEntregas`. La fila de `entradas_retiro` entregada con esas generales se
  reescribe con los números nuevos **sin cambiar su hora de entrega** (una entrega de las 8 juntas de una 6.9.x se
  corrige solo así). **El único camino: `EntregarParte.corregirNumeros`** (mira la nube de cada familia; si algo
  cambió mientras se miraba, no guarda; no deja dos con el mismo número; relee).

**La 6.9.10: el cierre de caja de entradas por día, como el de cobros, y el historial de las familias — PUBLICADA el
30-nov a las ~16:50, con el usuario** ("publica nomás"; tag `v6.9.10` en `c06873b`, release "Junior Eventos 6.9.10" con
el Setup y los dos APK, novedades "Entradas: el cierre de caja como el de cobros y por día, y el historial de las
familias", y la web; sin SQL ni migración; foto de la mora "antes de 6.9.10" `e60ab327…`, 0 sospechosos). **Falta que la
instale y avise, y la foto "después de 6.9.10"**. El detalle, en "EMPEZAR POR ACÁ" de
`docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`. Lo principal:
- **La caja de entradas de otro día se cierra sola como cobros, salvo la noche de su fiesta, que sigue hasta el mediodía
  siguiente** (`CajaDeOtroDia.sello`, `entradas/cuentas/caja_de_otro_dia.dart`; la fecha sale de `eventos.fecha_evento`).
  Lo encontró la revisión: a las 00:00 la caja de la puerta se cerraba con la fiesta en marcha. **VENDER la cierra solo
  al entrar**, nunca con una venta o un cierre a medio hacer.
- **HISTORIAL de las familias** (ENTRADAS de la fiesta y VENDER, para el jefe o quien tiene "Vende entradas"; solo se
  mira, las sumas de plata solo el jefe): la única cuenta es `HistorialDeLasFamilias`
  (`entradas/cuentas/historial_de_las_familias.dart`; busca familias y "¿de quién es el 230?" en cada talonario).
- **CORREGIR una venta solo si es de la caja abierta con que se vende en ese equipo** (`_seCorrigeAca`): la venta nueva
  tiene que caer donde está la plata.
- **Ya no se cuenta a ciegas**: como cobros, el cartel con lo de la sesión, "tiene que haber" con lo contado opcional, y
  se abre sola la hoja A4 entera y detallada (`CierreCajaEntradasPdf`, `pw.MultiPage`). La caja de otro día se cierra
  sola (`cerrarCajasDeOtroDia`). El cierre del jefe, ENTRADAS, va por día.
- **La única cuenta de los bloques** (bonificadas, precio entero, de afuera, sin cargo): `CierrePorBloques`
  (`entradas/cuentas/cierre_por_bloques.dart`); en pantalla, `ResumenDelCierre`.
- **Toda prueba o ventana que monte ENTRADAS del cierre reemplaza `fiestasDeEntradasDelDiaProvider` y
  `cajaDeEntregasDeLaFiestaProvider`** (`reemplazosDelCierre` lo hace).
- En la tele, el puntero contra el borde busca la lista más cercana (`dondeDesplazar`).

**La 6.9.11: lo de la venta de entradas del 1 y 2-dic, los papeles sin firmas y entregar por excepción — PUBLICADA el
2-dic a la mañana, con el usuario** ("probá todo antes de publicar"; "ya sabés que tenés mi ok"). Versión `6.9.11+86`, tag
`v6.9.11`, release "Junior Eventos 6.9.11" con el Setup (42,75 MB) y los dos APK, novedades "Entradas: entregar por
excepción con el PIN del jefe, corregir números repetidos y cerrar caja por sesión", y la web (`version.json` 6.9.11 /
86). **Dos SQL corridos el 2-dic** (`20261201120000_entradas_correcciones.sql` y
`20261202120000_entregas_por_excepcion.sql`): conteos iguales, las dos tablas con RLS, policy y sus dos disparadores, fuera
de Realtime, probadas con una escritura que se deshace sola. Las PCs van de la **v86 a la v88** (probado sobre una copia,
`tool/verificar_migracion_v88_test.dart`). Foto de la mora "antes de 6.9.11": `f85284b3…` (656); contra "antes de 6.9.10",
2 moras que subieron, las dos por un cobro con el resto congelado (no revivió nada). **Falta que la instale (PCs,
notebooks, tablets y teles) y avise, y la foto "después de 6.9.11".** Hasta que todos los equipos la tengan: no entregar
por excepción ni corregir números desde un equipo con la 6.9.10. Lo que lleva, abajo (el 1-dic) y en
`docs/CONTEXTO_EXCEPCION_ENTRADAS_2026-12-02.md`.
- **Antes de armar el instalador después de un `flutter run` de una ventana de prueba, borrar `build\windows` y
  `build\flutter_assets`** (además de `build\puesto`, `build\barra_pagina` y `.dart_tool\flutter_build`): si no, se cuela
  `kernel_blob.bin` (127 MB, de la versión de prueba) y el Setup pasa de 43 a 69 MB. Se mira contando en el registro de
  `ISCC` que no aparezca `kernel_blob`.
- **`installer\build_installer.ps1` se corre desde Bash** (`powershell.exe -NoProfile -ExecutionPolicy Bypass -File
  installer/build_installer.ps1 > registro 2>&1`), en segundo plano: lanzado desde PowerShell con `*>`, el aviso "Wasm dry
  run findings" de `flutter build web` se vuelve un error y corta el script.

**1-dic (salió en la 6.9.11): el número repetido no frena, REVISAR Y CORREGIR, el aviso una vez y CERRAR CAJA
afuera de las fiestas** (`docs/CONTEXTO_ENTRADAS_2026-12-01.md`, que empieza con "Para retomar en otro chat": ahí
está **lo que falta, en orden**). **Al 2-dic está todo hecho y probado**: las cuatro etapas, el editor de CORREGIR
NÚMEROS arreglado en el celular, **el papel único del cierre de la sesión**, la suite entera en verde
(7.469), las roturas atrapadas (46 de 46) y **el recorrido con el mouse** en la ventana de prueba. Las
capturas (`tool/entradas_dic_muestra_test.dart`: 15 imágenes y el PDF del papel) **se le mandaron el 2-dic; contestó
solo "sí" al papel único**. Falta lo de antes de publicar (la v87 sobre una copia, el SQL, la foto de la mora).
**No se publica hasta que el usuario diga: va junto con lo que venga.** La versión no tiene número todavía.
- **CERRAR CAJA de entradas, afuera de las fiestas y por sesión, solo para quien vende** (pedido del usuario: "como
  pasa en cobros"). **La sesión son las cajas abiertas de esa persona en ese equipo, de cualquier fiesta**; por debajo
  sigue habiendo una caja por fiesta (sin columnas ni tablas nuevas). El botón está arriba de la lista de fiestas
  (`EntradasHomeScreen`) y el candado de VENDER abre el mismo cierre (`cerrarLaCajaDeEntradas`,
  `widgets/cerrar_sesion_entradas_screen.dart`): con una sola fiesta, el de siempre; con varias,
  `CerrarSesionEntradasScreen` (un "tiene que haber", lo contado una vez). `cerrarSesion` las cierra en una
  transacción, con la misma hora, y reparte lo contado (`SesionDeEntradas.repartir`: lo que sobra a la primera, lo que
  falta en cascada). **El cambio se pide una vez por sesión**: con una caja abierta hoy en otra fiesta, la de esta se
  abre sola (`SesionDeEntradas.hayUnaDeHoy`). **La caja del jefe no cambió** (lo decidió él: una por fiesta, y se
  cierra sola a la medianoche). Cada fiesta de la sesión tiene su hoja, la de siempre.
- **El papel único del cierre de la sesión** (2-dic, pedido del usuario; **con su botón, nunca solo**): en "Caja de
  entradas cerrada", **IMPRIMIR EL CIERRE DE LA SESIÓN** (`pdf/cierre_sesion_entradas_pdf.dart`, una hoja A4): la
  sesión (una línea por fiesta y el total), **el efectivo una sola vez** y cada fiesta **solo con los bloques que
  tuvieron algo**; sin el detalle venta por venta, que está en la hoja de cada fiesta. **La única suma de la sesión es
  `TotalDeLaSesion`** (`cuentas/total_de_la_sesion.dart`): la leen la pantalla y el papel. Lo abre
  `abrirCierreDeLaSesionProvider`, y **una ventana de prueba donde se vende y que llega al inicio de Entradas, a
  VENDER o al cierre de la sesión lo reemplaza** (`test/arneses_sin_base_test.dart`). En la pantalla, cada fiesta
  sigue mostrando sus cuatro bloques aunque estén en cero: se le preguntó y no contestó, **no volver a preguntarlo**.
- **El editor de CORREGIR NÚMEROS se lee entero en un celular** (2-dic): cada opción de un desplegable va en dos
  renglones (`_opcion`), con **`itemHeight: null` e `isDense: false`** (un `DropdownButtonFormField` viene denso: el
  botón mide un renglón y la opción de dos se desborda). **Un desplegable nuevo con texto largo, igual**, y su prueba
  a 360 de ancho mira `didExceedMaxLines`.
- **`tool/venta_entradas_prueba.dart` trae "el caso de diciembre"** (`conElCasoDeDiciembre`; en la ventana, siempre;
  está en su cabecera): Carla con dos fiestas (PUERTO VIEJO y ROTONDA) y el 13 mal anotado, para recorrer con el
  mouse el número repetido, REVISAR Y CORREGIR y el cierre de la sesión. **El permiso de computer-use por
  `arguello_events.exe` solo resuelve con el exe ya corriendo.** `tool/pdf_a_png.ps1` necesita **la ruta entera**
  del PDF y de la carpeta: con una relativa falla.
- **Los talonarios, confirmados el 1-dic:** las **anticipadas, uno por fiesta** (la gente de afuera, lo dado para
  rendir **y lo sin descuento de una familia**); **los bonificados, uno solo para todas las fiestas**. Por eso los
  ocupados y el número propuesto de la bonificada miran las ventas de todas las fiestas de la temporada
  (`ventasDeTodasLasFiestas`, `TemporadaDeEntradas`: el año calendario de Argentina;
  `NumerosDeEntradas.siguienteDeLaBonificada`: el que sigue a la venta más nueva, no el número más alto).
- **Un número que figura en otra venta no frena** (el caso: no se podía vender la anticipada 13 porque una venta
  vieja la tenía mal anotada, con el papel en la mano): VENDER **avisa en rojo y pregunta "TENGO EL PAPEL: VENDER
  IGUAL"** (`numero_repetido_dialog.dart`). En `PedidoDeEntradas`, `ocupados` y `ocupadosBonificada` **avisan**
  (`repetidos`) y `reservados` (lo dado para rendir) **frena**; `venta()` tira si hay un repetido sin aceptar. **No
  volver a meter lo vendido en `errorDeLosNumeros`.** `NumerosDeEntradas.error`, `ocupadosAlVender` y
  `RetiroEntradas.errorTramos` no cambiaron (PARA RENDIR y la entrega sin cargo siguen frenando con "ya se le dio a").
- **REVISAR Y CORREGIR** (VENTAS, solo modo jefe; `numeros_para_revisar_screen.dart`,
  `corregir_numeros_dialog.dart`): por cada número que está en dos ventas, **cuál corregir, de qué talonario salió el
  papel y con qué números**, con el porqué (`RevisionDeNumeros`, `cuentas/sugerencia_de_numeros.dart`: el hueco justo
  del talonario a esa hora, la corrida, "está bien como está", "sin pista"). **Nada se corrige solo.** EDITAR las veces
  que haga falta y VOLVER A LO ANOTADO AL VENDER (lo pidió al ver la maqueta).
- **La venta no se toca: la corrección es una fila aparte**, `entradas_correcciones` (**v87**; solo se agregan filas;
  vale la última; sin renglones, vuelve a lo anotado). El repositorio la pone en cada venta al leerla
  (`VentaEntradas.correccion`, que `toMap` no escribe) y **`NumerosDeEntradas.deLaVenta` sigue siendo la única
  cuenta**, con el talonario de la corrección. **Nada lee `venta.numeros` a mano:** `todosDeLaVenta`, `delRenglon`,
  `talonarioDelRenglon`. SQL `supabase/migrations/20261201120000_entradas_correcciones.sql` **sin correr** (va antes
  de instalar).
- **El aviso de quienes agregaron después sale una sola vez** por persona y por fiesta, en el equipo
  (`AgregaronVistos`, en las preferencias): vuelve solo con una familia nueva, una que agregó más o un sorteo nuevo
  (`AgregaronDespues.nuevasContra`), con las nuevas primero y marcadas NUEVO. VER lo abre siempre.
- **Toda prueba que monte una pantalla de entradas tiene reemplazado `nombresDeLasFiestasProvider`** (lo hace
  `EntradasEnMemoria.reemplazos`): si no, abriría la base.
- **Los nombres del caso real no van al repositorio**; los tests usan inventados.
- **Los papeles de la venta de entradas van sin lugar para firmas** (2-dic, pedido del usuario: "no es necesario las
  firmas"): la hoja del cierre de cada fiesta, la de la sesión y la constancia para rendir. Un papel nuevo de la venta,
  igual. Los tests lo vigilan (`isNot(contains('Firma'))`). Muestra de la constancia:
  `tool/constancia_para_rendir_muestra_test.dart`.

**2-dic (salió en la 6.9.11): entregar por excepción con el PIN del jefe** (`docs/CONTEXTO_EXCEPCION_ENTRADAS_2026-12-02.md`,
el plan en `docs/PLAN_ENTREGA_POR_EXCEPCION_2026-12-02.md`, la maqueta aprobada en
`docs/maqueta_entrega_por_excepcion_2026-12-02.html`).
- En VENDER, a la familia que debe, **ENTREGAR POR EXCEPCIÓN** (al lado de MANDAR A CAJA) **solo si lo único que frena
  es la deuda** (`EntregarPorExcepcion.sePuede`: `bloqueo` da `debe` y `bloqueoDeLaVenta` da `ninguno`). Pide **el PIN
  maestro de ese equipo** (sin internet anda; en modo jefe no lo pide) y una observación.
- **La autorización vale para esa visita**: solo en la memoria de VENDER (`_autorizacion`); cambiar de familia o que
  cambie lo que debe (al centavo, `sigueValiendo`) la borra. Se entrega por el `_entregar` de siempre: **una sola llamada
  a `.entregar(`** en VENDER.
- **`EntregarParte.entregar(excepcion:)`** vuelve a mirar todo y anota la fila `autorizada` de **`entregas_por_excepcion`
  (v88, solo se agregan filas) en la misma transacción que el renglón de la entrega** (`PuertosDeLaEntrega.guardar(…,
  excepcion:)`). La entrega es un renglón común de `entradas_entregas`. **La tabla la escriben solo
  `entregar_parte_de_la_app.dart` y `entrega_por_excepcion_de_la_app.dart`** (la fila `saldada`, un paso de
  `DespuesDeGuardarCobro` antes de la subida); `test/entrega_por_excepcion_test.dart` lo vigila.
- **La marca** (`MarcaDeExcepcion`, `eventos/widgets/marca_de_excepcion.dart`): ámbar "Excepción · debe $ X" mientras
  debe, verde "Excepción saldada" cuando ya no; en VENDER va en lugar del chip cuando dice lo mismo
  (`marcaEnLugarDelChip`), y en la grilla debajo de la división. **Saldada es que hoy no debe nada** (`estadoDe`, con
  `pagoTodo`): si se anula un pago vuelve a ámbar. **El ícono va aparte del texto: la letra de la app no trae "⚠"** (salía
  un cuadradito).
- **Toda ventana o prueba que ponga la entrega en memoria a mano pone también
  `entregasPorExcepcionRepositoryProvider`** (`test/arneses_sin_base_test.dart`; `EntregaEnMemoria.reemplazos` ya lo trae).

**La 6.9.12: las teles ocupadas, Recepción en la tablet y el PIN de los operadores — PUBLICADA el 2-dic a las ~16 hs,
con el usuario** ("Pública si"; sin SQL ni migración; foto de la mora "antes de 6.9.12" `701c4f22…`, nada revivió; tag
`v6.9.12` en `f0974d2`, release con el Setup y los dos APK, novedades "Teles: cada recepcionista ocupa su tele y se
libera desde el menú; Recepción más cómoda en la tablet, y nuevas capacidades en el modo jefe", y la web 6.9.12 / 87).
**Instalada en todos los equipos (PCs, notebooks, tablets y teles; lo dijo el usuario el 2-dic a la noche) y cerrada: la foto "después de 6.9.12" (`569bafc0…`) contra `701c4f22…` no mostró nada revivido** (un solo cambio: un cobro del 2-dic que dejó $600 de mora de una cuota). Entrada: "Para retomar en otro
chat" de `docs/CONTEXTO_TELES_Y_TABLET_2026-12-02.md`. A la noche: las roturas de las tres partes, una revisión
independiente con 10 arreglos (con sus roturas, `tool/roturas_revision_teles_2dic.txt`) y el sandbox de punta a punta
(`tool/teles_ocupadas_sandbox_test.dart`: la central de verdad de la Tele 1 sin pantalla, y los celulares en el
navegador). Con el mouse en las dos teles (un arreglo más: la Tele 2 no se redibujaba) y la suite entera, 7.601 en verde.
- **Cada tele la ocupa el celular que escaneó su QR** (una recepcionista por tele).
  - La única cuenta es `OcupacionDeLasTeles` (`recepcion/central/ocupacion_de_las_teles.dart`), y los textos salen
    de ahí.
  - **Se toma solo con un escaneo (`tomar=1`), con TU TELE o con VOLVER A TOMAR; volver a conectarse no le saca la
    tele a nadie.**
  - **El cartel "te tomaron la tele" es solo para aquel a quien se la sacaron** (un escaneo de otro o LIBERAR:
    `OcupacionDeLasTeles.sacadas`, guardado por noche; revisión del 2-dic). Otro celular que llega sin escanear a una
    tele ocupada (el salto a la Tele 2 con la misma escuela) **marca sin quedársela**: nadie queda trabado. Escanear
    la otra tele suelta la de antes, y DESVINCULARME no se hace sin conexión.
  - Nada se suelta solo: LIBERAR ESTA TELE (en el menú de la tele) o DESVINCULARME (en el celular).
  - Al que se la sacan no se le corta la conexión, así lo que tenía sin mandar llega igual.
  - Se guarda por noche en la tele (`OcupacionGuardada`).
  - La pestaña va en `sessionStorage` (`pestanaDeEstaPagina`): en la tele, una pestaña vieja no saca a la vigente.
  - **Las dos teles se actualizan juntas.**
- **La Tele 1 que pasó a Tele 2 una noche vuelve a ser la Tele 1 la siguiente** (`VueltaComoTele2`): ya no amanecen
  dos Tele 2. `ServirArchivos` contesta con ETag y 304.
- **Recepción acostada y baja** (`CortesPantalla.acostadaBaja`): lo de arriba compacto y la lista con ~2/3 del alto.
  - Con el dedo (`pantallaTactilProvider`, que las pruebas reemplazan), el buscador no toma el foco solo y lo suelta
    antes de cada cartel (`_soltarElBuscador`). **Un cartel, hoja o menú nuevo del panel tiene que soltarlo igual.**
  - `PanelPuerta` lleva una `GlobalKey` por fiesta, **de cada pantalla de Recepción** (dos a la vez no chocan):
    girar no lo rehace. Sin lista (cargando o sin poder leerla), el selector de la fiesta sigue arriba.
  - La lista va en un `ClipRect`, debajo de una línea.
- **Para la Técnica, la tablet de la puerta va con la página del QR**, no con la app entera: sin internet, la app no
  le avisa a la tele.
- CONFIGURACIÓN es `dashboard/widgets/configuracion_sheet.dart`.
- OPERADORES: el PIN con un ojito, y la lista con los PIN para imprimir (`ListaDeOperadoresPdf`, con
  `entregarListaDeOperadoresProvider`). Las dos cosas solo en modo jefe, y la lista con un cartel antes.

**La 6.9.13: el plano en papel completo, LIBERAR SUS MESAS y sacar mesas y sillas con la devolución — PUBLICADA el
3-dic a las ~13 hs, con el usuario** ("si es así publica ahora mismo"; antes, el OK a los planos de las 9 fiestas).
Versión `6.9.13+88`, tag `v6.9.13` en `885f700`, release "Junior Eventos 6.9.13" con el Setup y los dos APK, novedades
"El plano impreso sale completo, en hoja horizontal o vertical, y nuevas capacidades en el modo jefe", y la web
(6.9.13 / 88). **El SQL de `devoluciones` corrido el 3-dic** (conteos iguales, probado con una escritura que se deshace
sola); las PCs van de la **v88 a la v89**. Foto de la mora "antes de 6.9.13": `4601aee5…`, nada sospechoso. **No se
instala aparte: va directo la 6.9.14, y su foto "después" cubre las dos**. No se hizo el recorrido con el mouse (pidió publicar ya).
Entrada: "Para retomar en otro chat" de `docs/CONTEXTO_PLANO_EN_PAPEL_2026-12-03.md`. Va junto con sacar mesas
y sillas con la devolución (plan en `docs/PLAN_SACAR_MESAS_Y_DEVOLUCIONES_2026-12-03.md`; la maqueta la aprobó el
3-dic: "Mandale"; revisión independiente, roturas 42 de 42 y la suite). Lo decidido por el usuario el 3-dic: LIBERAR SUS MESAS para una familia de baja, en el PLANO; en Editar
alumno, "Mesas y sillas del contrato" con SACAR, SACAR Y DEVOLVER y SACAR SILLAS, en el momento; **la plata pagada se
devuelve y sale de la caja donde entró, cada caja lo suyo**, nunca de la de hoy; **una caja cerrada queda como
cerró**, con la línea "Devuelto el dd/mm: $X"; tabla nueva `devoluciones` (v89, SQL
`supabase/migrations/20261203120000_devoluciones.sql` **sin correr**). Se publica todo junto, con él.
- **La devolución es un renglón en negativo de `pagos_contrato_alumno` por cada cobro**, con la caja
  (`sesion_caja_id`) y la fecha (`fecha_pago`) del cobro que devuelve y `created_at` de ahora; concepto "Devolución
  Mesa Extra N" (el N del cobro) o "Devolución Sillas extra". **Los cobros no se tocan.** La cuenta es `SacarMesas`
  (`eventos/services/sacar_mesas.dart`); guarda solo `ContratosRepository.sacarDelContrato` (una transacción), que
  llama solo `sacar_mesas_de_la_app.dart`, que pide solo `widgets/mesas_y_sillas_del_contrato.dart`
  (`test/solo_modo_jefe_test.dart`).
- **Una devolución nunca es un cobro:** la caja la separa (`DevolucionEnLaCaja`, `DatosCierreSesion.devoluciones` y
  `devueltoDespues`), `esDelMismoCobro` no la junta, `PagoAlumno.desdePagos` no la cuenta, y **un cobro ya devuelto o
  la devolución no se anulan ni se les cambia la fecha o el medio** (`FinanzasRepository.frenarSiEsDeUnaDevolucion`).
  Algo nuevo que sume cobros de una caja tiene que saltear `MesasExtraUtils.esConceptoDevolucion`.
- **De la caja abierta de otra PC no se devuelve** ("que la cierren primero"); de una caja ya cerrada, el renglón en
  negativo va un segundo después de su cierre si el reloj de esta PC estuviera atrasado (`horaPorCaja`): la caja
  cerrada queda siempre como cerró. Con una devolución que no bajó entera (el renglón sin su fila de
  `devoluciones`), no se saca. Lo encontró la revisión independiente del 3-dic (10 cosas, todas arregladas).
- **No usar SACAR, las devoluciones ni LIBERAR hasta que todas las PCs tengan la 6.9.13**: una 6.9.12 lee la
  devolución como un cobro raro. Pedido: "que vertical y horizontal, a su
manera, salga completo como se muestra el plano mismo"; **para él acostado = horizontal: se dice horizontal y
vertical**, y viene elegida Horizontal (el cartel no nombra a nadie).
- **El papel lleva el playón entero, con el Ingreso y todos los sectores** (`PlanoPapel.marco(entero: true)`, que
  pide siempre `PlanoPdf`): ya no dice "se ve hasta donde hay mesas". La pantalla del PLANO no cambió.
- **Horizontal:** el plano a todo el alto y una columna de 126 pt a la derecha con el título y la leyenda, si así
  sale más grande (medida: con más ancho, la Normal Mariano Iloza perdía los apellidos). **Vertical:** encabezado
  arriba y la leyenda pegada debajo del plano.
- **Los apellidos que no entran van en dos o tres renglones** (letra hasta el 70 %, nunca menos de la que se lee),
  bajan hasta lo que de verdad hay debajo (`_hastaDondeBaja`), y si con las sillas no entran, la hoja va sin sillas
  (`PlanoPdf.letraYSillas`). Solo lo que ni así entra lleva "…".
- **El cartel de IMPRIMIR muestra la hoja tal como sale: el PDF de verdad pasado a imagen** (`PdfService.vistaDelPlano`)
  y se acomoda a la pantalla (apilado si es angosta o parada; la hoja a la izquierda si es acostada y ancha).
- **En vertical, los salones anchos salen chicos y sin apellidos:** para esos, horizontal.

**La 6.9.14: la barra después de la Técnica y la central de la puerta que no se corta — PUBLICADA el 6-dic a la
mañana, con el usuario** ("Dale dale"; los dos bloques de abajo). Versión `6.9.14+89`, commit `304d5b6`, tag
`v6.9.14`, release "Junior Eventos 6.9.14" con el Setup y los dos APK, novedades "Barra: el stock baja siempre, el
cierre dice cuánto tiene que haber y la central puede ser un celular; la puerta y la tele ya no se cortan", y la web
(6.9.14 / 89). Sin SQL ni migración (la base sigue en la v89). Foto de la mora "antes de 6.9.14": `79599c23…` (656),
contra "antes de 6.9.13" solo un perdón del 3-dic: nada revivió. **Los APK pesan 32 MB más (~121 MB) porque llevan
la página del iPhone de la barra:** es lo esperado. **La 6.9.13 no hace falta instalarla aparte.** **Falta:** que la
instale (PCs, notebooks, tablets y teles; la tele y los celulares de la puerta con la misma versión) y avise; **antes
del 12-dic, probar su celular como central** con el wifi compartido y una tablet, y la tele con dos celulares en el
router del salón; la foto de la mora "después de 6.9.14" (cubre también la 6.9.13); y no usar SACAR, las devoluciones
ni LIBERAR hasta que todas las PCs la tengan. Entrada: "LO ÚLTIMO" de
`docs/CONTEXTO_BARRA_DESPUES_DE_LA_TECNICA_2026-12-05.md`.

**La 6.9.15: la barra pasa lo que quedó de fiesta en fiesta — PUBLICADA el 6-dic al mediodía, con el usuario**
("Sale publicación?"; commit `56ce936`, tag `v6.9.15`, release con el Setup y los dos APK, y la web 6.9.15 / 90;
la suite entera 7.892 en verde; **falta que la instale en todos los equipos y la foto de la mora "después"**; versión `6.9.15+90`; novedades "La barra pasa lo que quedó de fiesta en fiesta", las eligió él; sin SQL ni
migración; foto de la mora "antes de 6.9.15" `eb8e33fe…`, ningún cambio contra la de la mañana). Entrada: "LA 6.9.15"
de `docs/CONTEXTO_BARRA_DESPUES_DE_LA_TECNICA_2026-12-05.md`; la guía para el jefe,
`docs/GUIA_BARRA_DE_FIESTA_EN_FIESTA_2026-12-06.md`. Lleva:
- **Cada fiesta arranca con lo que quedó de la anterior** ("vamos de fiesta en fiesta sabiendo lo que quedó de la
  anterior; si estaba tildado, tiene que quedar así salvo que se haga lo contrario"). Al entrar el jefe en BARRA (modo
  jefe y `veElCostoYLaGanancia`) a una fiesta sin ninguna fila de precios, se cargan solos lo tildado, los precios, el
  precio de lista, las recetas, el recargo y **el stock que quedó**. La cuenta es `LoQueQuedo`
  (`barra/cuentas/lo_que_quedo.dart`: vendido de más → 0, tragos sin stock propio, botellas por cc con el cálculo
  marcadas "contalas") y la regla `ArranqueConLaAnterior` (`barra/jefe/arranque_con_la_anterior.dart`: `decidir`,
  `armar`, `preparar`, **que no guarda**). **Lo guarda BARRA en `_guardarElArranque`, con `_frenaSinModoJefe()`**
  (`test/solo_modo_jefe_test.dart` lo exige; `arranque_con_la_anterior.dart` está entre los permitidos de
  `test/precio_de_lista_solo_lo_lee_el_jefe_test.dart`). No arranca si la anterior no pasó (corte del mediodía) o tiene
  cajas con ventas sin cerrar.
- **Dos fiestas el mismo día** (12 y 19): la primera que se abre arranca con todo; la otra, con **el resto**; la fiesta
  que sigue **suma lo que quedó en las dos**. Probado con el calendario entero (`tool/calendario_de_diciembre_test.dart`).
- **COPIAR DE OTRA FIESTA** trae también el stock que quedó y las botellas sin tildar.
- **En la tele, "Sumar un celular" se desplaza** y el puntero baja un cartel aunque esté al costado
  (`PunteroDeLaTele.dondeDesplazar` prueba también por el medio de la pantalla).

**La 6.9.16: el consumo personal en la barra — PUBLICADA el 6-dic a las ~11:30, con el usuario (la trae la 6.9.17)** ("Dale actualiza y
que funcione todo"; commit `83068c3`, tag `v6.9.16`, release "Junior Eventos 6.9.16" con el Setup y los dos APK, y la
web 6.9.16 / 91; versión `6.9.16+91`; novedades **"Barra: consumo personal del equipo"**, las eligió él; sin SQL ni
migración; foto de la mora "antes de 6.9.16" `16d9a26e…`, 0 sospechosos contra `eb8e33fe…`; la suite entera 7.940 en
verde). **Falta que la instale en todo y avise, y la foto de la mora "después"** (cubre de la 6.9.13 en adelante). Entrada:
"EMPEZAR ACÁ" de `docs/CONTEXTO_BARRA_DESPUES_DE_LA_TECNICA_2026-12-05.md`; maqueta aprobada
`docs/maqueta_consumo_personal_2026-12-06.html`. La regla del usuario: **lo que toma el equipo no se cobra, pero baja
el stock y al proveedor se le debe igual**; lo anota la cajera sola, sin tope, con quién.
- **Se guarda como la venta (en efectivo) y su anulación "sin el vale de vuelta" con el motivo `Consumo personal ·
  <quién>[ · <nota>]`**, en una sola transacción (`BarraDeLaCaja.anotarConsumo`, `AnulacionBarra.consumo`,
  `esConsumo`, `quienConsumio`): nunca queda la venta sola, que contaría como cobrada. Sin SQL: las cuentas de siempre
  ya dan lo pedido.
- **Un consumo no es una anulada:** `VentaDeLaCaja.anulada` lo deja afuera (no se anula, sin ticket), `CierreDeBarra`
  lo saca de `anuladas` y `efectivoAnulado` y lo da por persona en `consumos`; GANANCIA lo cuenta en `consumidas`, no
  en `perdidas` (`consumidasSinCobrar`), con el mismo "le debo". **Una cuenta o pantalla nueva que mire las
  anulaciones pregunta por `esConsumo`.**
- **La central acepta de la cajera solo un consumo nuevo de su caja** (`ReglasDeLaBarra.anotaConsumo`, en
  `porQueNoSeGuarda`); una anulación común de la cajera sigue rechazada.
- En el cobro de VENDER, el tilde **"Es consumo personal"** (siempre destildado; apagado con una silla de la noche),
  quién (los nombres ya anotados en la caja son botones), una nota, "No se cobra" y **"¿Seguro que es consumo
  personal?"**: sin el SÍ no se guarda nada (`pedirCobroOConsumo`). El vale sale con **CONSUMO** y el nombre en
  grande; los vales de un consumo no dicen plata ni ofrecen ticket; VENTAS dice "CONSUMO · Maxi"; LAS CAJAS, el
  consumo por persona ("No entra en lo que tiene que haber") y el filtro Consumo.
- Probado en seis tamaños (celular parado y acostado, tablet parada y acostada, PC y tele): `test/consumo_personal_test.dart`,
  capturas `tool/consumo_muestra_test.dart`, roturas `tool/roturas_consumo_personal.txt` (32).
- **No usar el tilde hasta que las tablets, el celular central y las notebooks tengan la 6.9.16**: una 6.9.15 ve el
  consumo como una venta anulada sin el vale (la plata y el stock dan igual, pero dice "ANULADA" y lo cuenta como
  perdido), y su central le rechaza a la cajera la marca de consumo.

**La 6.9.17: el precio de lista y las recetas pasan de fiesta en fiesta — PUBLICADA el 6-dic a la tarde, con el
usuario** ("Si obviamente"; commit `345c0dd`, tag `v6.9.17`, release "Junior Eventos 6.9.17" con el Setup y los dos
APK, y la web 6.9.17 / 92; **falta que la instale en todo y la foto de la mora "después"**, que cubre de la 6.9.13 en
adelante; la 6.9.16 no hace falta aparte; versión `6.9.17+92`; novedades **"Barra: el precio de lista y las recetas pasan de fiesta
en fiesta"**, las eligió él; sin SQL ni migración; foto de la mora "antes de 6.9.17" `ef4f1c8f…`, 0 sospechosos; la
suite entera 7.948 en verde). Entrada: "6-dic (mediodía): Rotonda sin precio de lista" en "EMPEZAR ACÁ" de
`docs/CONTEXTO_BARRA_DESPUES_DE_LA_TECNICA_2026-12-05.md`. Salió de que Rotonda (6-dic) se cargó a mano antes de la
6.9.15 y quedó sin precio de lista: se arregló en la nube con su OK (`tool/rotonda_desde_la_tecnica_test.dart`) y,
para que no vuelva a pasar:
- **Al arrancar una fiesta, el precio de lista y las recetas que la anterior no tiene salen de la fiesta más nueva que
  los tenga** (`ArranqueConLaAnterior.armar(masViejas:)`, `leerListas`); lo que quedó y los tildes siguen saliendo
  solo de la del día anterior.
- **A una fiesta ya cargada se le completa lo que le falta al entrar el jefe en BARRA** (`completar`,
  `prepararLoQueFalta`, `_guardarLoQueFalta` con la llave del modo jefe; aviso `textoDeLoQueFalta`): el precio de lista
  de lo que no tiene **ninguna** fila y las recetas de los tragos sin **ninguna** fila. **Nunca pisa nada**; no agrega
  productos ni tilda. **Una receta sacada a propósito no vuelve:** `BarraDelJefe.tragosConReceta` (las prendidas y las
  apagadas; `recetas()` trae solo las prendidas). Una implementación nueva de `BarraDelJefe` lo tiene que traer.
- **Con el modo jefe prendido, VENDER toma al jefe** (`rolEnLaBarraProvider`): no vende ni anota consumo, aunque se
  haya entrado con el PIN de una cajera (el 6-dic el usuario no encontraba el tilde por eso).

**La 6.9.18: subir sin pisar, el stock general del día, los proveedores y el Estado de cuenta que explica la
mora — PUBLICADA el 10-dic a la mañana, con el usuario** ("Publiquemos"; versión `6.9.18+93`, tag `v6.9.18`,
release con el Setup y los dos APK, novedades "Barra: stock compartido entre fiestas del mismo día y pagos a
proveedores; el estado de cuenta explica la mora", y la web 6.9.18 / 93; foto de la mora "antes de 6.9.18"
`a39bdd6d…`, nada revivió). Base **v90** (4 tablas: `barra_stock_del_dia` y las tres de los proveedores); su SQL
`supabase/migrations/20261209120000_barra_stock_del_dia_y_proveedores.sql` **corrido el 10-dic** con su OK.
**Reemplazada esa misma mañana por la 6.9.19** (abajo): no se instala aparte. Entrada: "Dónde estamos" de
`docs/CONTEXTO_v6.9.18_2026-12-09.md`.
- **Lo viejo de una PC no pisa lo nuevo de la nube** en las tablas de la barra (`subir_sin_pisar.dart`): entre dos
  equipos sin internet gana el que sube primero.
- **Las fiestas del mismo día comparten el stock mientras el jefe no lo divida** (STOCK GENERAL). **Lo
  compartido no se cuenta en el depósito** (`StockDeLaFiesta.porQueNoSeCuenta`): primero se divide.
- **Proveedores y pagos** (solo el jefe; nunca en un vale ni ante la cajera). **Lo de una fiesta ya pagada queda
  con el proveedor que cobró**, aunque después el producto pase a otro.
- **El Estado de cuenta explica la mora** (`ExplicacionDeLaMora`: no la calcula, la explica). Sus reglas tienen
  que dar exactamente lo que cobró la cuenta: cuando se paga toda la mora sin completar ninguna cuota, las
  vencidas **dejan de sumar** (eximición permanente). La letra con `aj.fs` (piso de 7).
- Revisada el 10-dic (dos revisores independientes; 6 arreglos con sus roturas, `tool/roturas_revision_10dic.txt`).
  **No entrar a BARRA de las fiestas del 12 y del 19 con una versión anterior**: la 6.9.17 arma la segunda "con
  el resto" y la 6.9.18 las vería compartidas.

**La 6.9.19: la 6.9.18 con la explicación de la mora más fácil de leer — PUBLICADA el 10-dic (~13 hs), con el
usuario** ("corregilo y publicá"; `6.9.19+94`, tag `v6.9.19`, release con el Setup y los dos APK, las mismas novedades
y la web 6.9.19 / 94; sin SQL; foto "antes de 6.9.19" `9330b543…`, 0 sospechosos). **Reemplazada esa misma tarde
por la 6.9.20** (abajo). "Cuota" una vez por párrafo, y en "por qué hubo mora" solo la primera vez ("La
cuota 4…", "La 5…"). **El Estado de cuenta no nombra los perdones de mora** (decidido por el usuario: "que quede como
quedó"). Si al armar GitHub contesta 504 al bajar `pdfium`, esperar unos minutos (ver "Para retomar" del CONTEXTO de
la 6.9.18). Lo que falta, en la 6.9.20.

**La 6.9.20: la explicación de la mora como un papel de la empresa — PUBLICADA el 10-dic (~14:20), con el usuario**
("Sí, publicá", después de ver el papel; `6.9.20+95`, tag `v6.9.20`, release con el Setup y los dos APK, las mismas
novedades y la web 6.9.20 / 95; sin SQL; foto "antes de 6.9.20" `ed922b0f…`, 0 sospechosos). **Se instala directo la
6.9.20** (ni la 6.9.18 ni la 6.9.19 se llegaron a instalar). El pedido: "con todas las letras como se debe, pero que
parezca hecho por una persona y no una IA", porque el papel tiene peso de contrato.
- **Los papeles para familias o terceros van así:** montos con todas las letras y en números
  (`ExplicacionDeLaMora.conLetras`, con `numeroALetras` de los recibos; el espacio doble y "veintiun" se corrigen solo
  ahí), sinónimos donde algo se repite (cuota, mensualidad, interés por mora, "se abonaron en término") y, en "por qué
  hubo mora", las cuotas después de la primera frase con su ordinal ("la cuarta", "la sexta y la séptima";
  `ordinal`, `laQueSigue`).
- **Si `gh release create` contesta 500**, el release queda como borrador sin archivos: subirlos con `gh release upload`
  y publicarlo con `gh release edit --draft=false --latest`; comprobar con `releases/latest`.
- **`test/pagina_de_la_barra_pantalla_test.dart` ("la encargada pone su PIN…") falla a veces con la PC cargada** (sola
  pasa): ver el punto 6 de "Dónde estamos" del CONTEXTO de la 6.9.18.
- **Falta (en orden, en "Dónde estamos" del CONTEXTO de la 6.9.18):** instalarla en todo antes de armar las barras del
  12, probar el celular como central y la tele con dos celulares antes del 12, los proveedores con su OK y la foto
  "después de 6.9.20".

**La 6.9.21: las tablets le entregan todo al celu y el celu sube — PUBLICADA el 11-dic (~8:30), con el usuario**
("Sí, publicá"; `6.9.21+96`, commit `8c94a42`, tag `v6.9.21`, release con el Setup y los dos APK, novedades "Barra:
las tablets le pasan todo al celular central, y el celular lo sube", y la web 6.9.21 / 96; foto de la mora "antes de
6.9.21" `2b3caab6…`, 0 sospechosos, que sirve también de "después de 6.9.20"). Entrada: "Para retomar en otro chat"
de `docs/CONTEXTO_v6.9.21_2026-12-10.md`. Sin migración en las PCs; **un SQL en la nube, corrido el 11-dic** con su
prueba ("bien") y los conteos iguales: `supabase/migrations/20261210120000_barra_cajas_no_reabrir.sql` (una caja
cerrada no se reabre). **Falta: que la instale en todo el 11, probar su celu como central con una tablet sin
internet, dividir el stock de las dos fiestas del 12 (Buena Vista con su celu, Gregoria Morales con la notebook del
jefe) y la foto "después de 6.9.21".** La notebook como central hace lo mismo que el celu.
- **La central dice "lo tengo"** (`{t:'recibido'}`, `CentralBarra._acusarSiEsIgual`/`_acusar`) con cada fila de esa
  caja que guardó igual, **después de anotar en el celu que hay algo por subir** (`SubidorDeLoDeOtros.hacerseCargo`,
  `seHaceCargo`). **La tablet suelta** lo que solo se agrega (`entregadasALaCentral`: no cuenta como subido) y deja la
  caja y el reparto en su cola, marcados como entregados. **Desde ahí lo sube el celu** (`SubidorDeLoDeOtros`, el de
  la 6.9.14).
- **Entregar no es subir:** VENDER dice "Nada por entregar · lo sube la central" (`PalabrasDeLaSubida.nadaPorEntregar`)
  o "N por entregar a la central"; con lo entregado sin comparar con la nube (`EntregadoALaCentral`), nada dice
  "Todo subido".
- **Si el celu se pierde antes de subir:** la tablet compara con la nube al tener internet, desde la primera
  entrega, también lo que hizo fuera de sus cajas, y vuelve a encolar lo que falte (`comprobarConLaMarca`).
- **Una caja cerrada que llega de la central gana a la abierta de la cola** solo si no pierde nada de ella
  (`cerradaContieneLaAbierta`).
- **La llave** en el panel de la central ("Las tablets le entregan todo a este celular", prendida de fábrica):
  apagada, todo como la 6.9.20. **Si la prueba del 11 con su celu no sale bien, se apaga.**
- **Una tabla nueva que la barra escriba de noche va en `tablasDeLaRed`** (la Prueba 0 de
  `test/tablets_entregan_al_celu_test.dart` falla si no está ahí ni entre las del jefe).
- Probada: `test/tablets_entregan_al_celu_test.dart`, `test/entregar_al_celu_en_la_base_test.dart` (SQLite en las dos
  puntas), roturas `tool/roturas_entregar_al_celu.txt`, la suite entera, una revisión independiente (sus arreglos,
  en el CONTEXTO) y capturas (`tool/entregar_al_celu_muestra_test.dart`). **No se corrió en el emulador**: el cambio
  es Dart común; lo prueba su celu de verdad.

**5-dic: la central de la puerta que no se corta — salió en la 6.9.14** (commit `374419d`; entrada:
`docs/CONTEXTO_CENTRAL_SIN_CORTES_2026-12-05.md`).

En la Técnica, el jefe usó "Sumar un celular" en Recepción de la Tele 1 y después pasó al TÓTEM. La tele abrió otra
central con otro código, y los celulares quedaron en "El código no es el de la PC".
- **Un equipo tiene una sola central por noche, y ninguna pantalla la prende de nuevo ni la apaga.**
  - De Recepción al TÓTEM se convierte en el lugar (`CentralPuerta.pasarATele`, `_pasarATele`): el mismo servidor y
    el mismo código.
  - De la de la tele a la de Recepción no se baja.
  - Salir del modo tele no la apaga.
  - **Una pantalla nueva que necesite la central llama a `prender`, nunca a `apagar`.**
- **En la tele saluda solo la que la tomó** (`_teleQueSaluda`, `PedidoPuerta.sinSaludo`).
  - Lo de las demás entra y lo ven todas al instante, con `saludar: false`, y ellas lo muestran con VER EN EL PLANO.
  - A la que le tomaron la tele ya no se le tapa la lista: le queda un cartel chico con RETOMAR.
- **"Celulares de la puerta"** está en el menú de la tele, en la Tele 1 y en la Tele 2, al final para no cambiar el
  recorrido con las flechas.
  - SACAR cierra el celular con `4004` y lo anota en `_sacados`, guardado por noche (`SacadosGuardados`).
  - El sacado no vuelve solo: vuelve solo con `escaneo=1`, que la página manda al abrir un QR. Después saca `t` y `c` de
    la dirección.
- **El celular nunca queda a ciegas.**
  - Con el código cambiado sigue la lista y reintenta.
  - La lista de otra central vale aunque cuente desde 1 (`sesion`).
- Pruebas: `test/central_sin_cortes_test.dart` y las roturas de `tool/roturas_central_sin_cortes.txt` (25).
- Noche simulada: `tool/central_sin_cortes_sandbox_test.dart`, con órdenes por archivo en `build/sandbox_central/`.

**5 y 6-dic: la barra después de la Técnica — salió en la 6.9.14; tiene que estar instalado antes del 12-dic**
(Buena Vista, en el campo; Puerto Viejo el 19-dic). **Entrada para retomar: "Para
retomar en otro chat" de `docs/CONTEXTO_BARRA_DESPUES_DE_LA_TECNICA_2026-12-05.md`** (lo que falta, en orden, y el %).
En la Técnica el STOCK no bajó (nadie repartió), las 4 cajas cerraron con $0 contado y lo de las tablets llegó a la nube
a las 6. Lo vendido estaba completo.
- **El stock baja siempre de lo cargado** (hecho, etapa 1): lo que queda = lo cargado + lo que entró − todo lo vendido
  en todas las barras (con lo de adentro de los combos) − lo que faltó. **Repartir por barra es opcional.** El depósito
  existe para todo producto con stock cargado y descuenta lo que ninguna barra descuenta. La única cuenta es
  `StockPorBarra.totales`; **STOCK, PRECIOS, CAJAS, el "Quedan" de VENDER y GANANCIA leen ese número**, con los precios
  con las bajas. Lo que frena VENDER no cambió (solo lo repartido). STOCK mira la noche de la fiesta, no la del reloj
  (`stockDeLaFiestaProvider(fiestaDelStock(fiesta))`).
- **Las palabras del stock son claras, con números de verdad** (pedido fuerte del usuario: "sin tanto tecnicismo"):
  "Cargaste 120 · Se vendieron 125 · Se vendieron 5 más de las que cargaste", "Quedan 508". Salen de
  `repositor/texto_del_stock.dart`; **una pantalla nueva del stock no arma otro texto al lado**.
- **El cierre de la cajera dice cuánto debería tener** (etapa 2, hecha):
  "Deberías tener en efectivo $X" y "en transferencia $Y", SÍ, ESTÁ o NO, TENGO OTRA CANTIDAD; **ya no se cuenta a
  ciegas** (`test/modo_barra_cerrado_test.dart` tiene la regla nueva). La transferencia que dice tener va en la nota con
  una marca (`cuentas/lo_que_dijo_la_cajera.dart`, sin SQL) y la encargada ve arriba del OK "Tino dice que tiene todo" o,
  en rojo, lo que le falta. La espera del OK y VENTAS siguen sin plata.
- **La central sube lo de todas las cajas** (etapa 3a): compara con la nube, sin cola "de paso" ni migración
  (`central/subida_de_lo_de_otros.dart`, `subidor_de_lo_de_otros.dart`); lo que solo agrega va sin pisar, una caja solo
  si la nube no la tiene o la tiene abierta. **`subidorDeLoDeOtrosProvider` es null salvo en la app** (`main.dart` lo
  reemplaza con `subidorDeLaApp`): ninguna prueba ni ventana de prueba le pide nada a la nube. Cada tablet saca de su
  cola lo que la central ya subió (`sacarDeLaCola`, solo con el mismo `updated_at`): "Todo subido · por la central".
- **El catálogo viaja de la central a las tablets** (etapa 3b, `guardarDelCatalogo`: solo lo más nuevo, nunca
  `barra_costos`).
- **La central en el celular Android del jefe (modo jefe) o de la encargada** (etapa 3c, `central_en_el_celular.dart`,
  `ServicioDeLaCentral.kt` "connectedDevice", `esteEquipoEsAndroidProvider`), para una barra o **"las dos"**; la página
  del iPhone va en el APK (`copiarPaginaDeLaBarra`). Probada en el emulador de celular, también con la pantalla apagada.
- **"Todo está en este celular" por caja** (etapa 3d, `LoDeCadaCaja`) y "Lista para trabajar sin internet" con los PIN.
- **6-dic: la etapa 4 cerrada (~90 %): nada se da por subido sin que la nube lo devuelva** (regla del usuario: "que no
  invente que subió"). `core/services/respuesta_de_la_nube.dart` (`subirConfirmando`: alta y cambio piden de vuelta el
  id; un cambio sin la fila en la nube sube la fila entera; borrado y cambio solo con sesión; `queDijoLaNube` por
  código, **nunca por el texto del error**); la cola no anula alta+borrado ni vuelve cambio un borrado; con la nube
  caída se prueba **cada 30 s** y `ConnectivityService` lo decide con un ping (reprueba sola en "no contesta", no en
  la web); **"con internet" para las palabras es que la nube contesta (`online`)**. Las palabras, en un solo lugar
  (`core/services/avance_de_la_subida.dart`): "Subiendo 12 de 40 · 30 %" (**solo lo confirmado por la nube**), en
  rojo "No avanza desde las 23:10" y "La nube no aceptó…", "Sin internet · 40 por subir: se suben cuando vuelva",
  "No se pudo contar lo que falta subir" (una cuenta que falla nunca dice "Todo subido"). **La central confirma a la
  tablet solo lo que la nube tiene igual en ese momento** (`EnLaNube.fila`, `misma_fila.dart`), relee lo que sube, y
  separa "las sube su tablet"; "todo está en este celular" va fila por fila. **La comprobación final**
  (`central/comprobacion_con_la_nube*.dart`, null salvo en la app): al vaciarse la cola, lo de las cajas de este
  equipo que la nube no tiene vuelve a subir ("Todo subido · comprobado con la nube a las 23:41"). **Un camino nuevo
  de subida o de "Todo subido" se prueba con la nube contestando "listo" sin guardar** (`NubeDePrueba.sinDevolver`,
  `guardaLoEscrito`). Entrada: "Para retomar" del CONTEXTO de la barra después de la Técnica.
- **6-dic (madrugada): la noche simulada y la revisión independiente, hechas** (detalle en "LO ÚLTIMO" del CONTEXTO de
  la barra después de la Técnica). La noche: `tool/noche_completa_prueba.dart` (el celular del jefe como central de las
  dos barras, 4 tablets sin internet, la encargada, COMPARAR CON LA NUBE) y su prueba automática
  `test/noche_completa_de_la_barra_test.dart`: la nube termina con exactamente lo de cada tablet. La revisión encontró
  4 cosas, arregladas:
  - **Un cambio pendiente no vuelve a crear en la nube una fila que otra PC borró a mano** (`SeBorroEnLaNube`): en las
    tablas de `_tablasAReconciliar` gana el borrado; "subir la fila entera" queda para `invitados` y la barra. **Una
    tabla nueva que se borre a mano va en `_tablasAReconciliar`, y con eso queda protegida.**
  - El aviso de Android de la central se va con la app (`START_NOT_STICKY`, `onTaskRemoved`).
  - CERRAR CAJA relee el "Deberías tener" cada 5 s y al tocar CERRAR.
  - "Todo está en este celular" compara la caja por cómo está, no por su `updated_at` (`_claveDeLaCaja`).
- **Una prueba que mire la noche de la barra no usa la hora fija de `BarraEnMemoria` con la hora de verdad de la
  pantalla**: pasado el mediodía, la caja queda "de otra noche" (así falló `barra_pantalla_test` el 6-dic).
- **Publicada el 6-dic en la 6.9.14** (la suite entera 7.865 en verde antes de publicar).

**Para la Técnica del 4-dic (plan aprobado el 25-nov; entrada: `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`, que empieza
con "Para retomar en otro chat")**: la fiesta es **sin internet** y el usuario quiere todo **sin bugs**; no se publica
hasta que él lo diga. Cuatro partes: **la tele** (girar, cada tele con su escuela desde el celular sin PIN, todo
guardado sin internet) y **la barra por día de operación** (las cajas de cada noche aparte, y nada se rompe pasada la
medianoche), las dos **programadas en sesiones aparte y juntas en esta rama el 26-nov**, cada una después de su
revisión independiente, con la suite y las roturas sobre lo junto (el chat que retoma el plan coordina las sesiones:
"actualizá" va para todas); **la encargada en su iPhone** por una página que
sirve la notebook por el wifi (después de la barra por día); y **el repositor con el stock por barra**, cuya base
(sin pantallas) está acá: **v83** (`barra_stock_barras`, `barra_stock_movimientos`; SQL
`20261125120000_barra_stock.sql` **sin correr**) y **la única cuenta, `StockPorBarra`**
(`lib/features/barra/cuentas/stock_por_barra.dart`). **Sin stock no se vende** (solo si el jefe repartió ese producto
en esa barra), el depósito es el límite, y **un conteo guarda hasta dónde conocía el equipo** (`FotoDeStock`): lo de
después se suma una sola vez aunque llegue tarde o del otro router. Las barras se comparan siempre con `claveDeBarra`.
Cada barra tiene su router Mercusys MW305R y su notebook: el programa tiene que andar con las barras unidas por wifi o
cada una sola (`docs/GUIA_ROUTERS_DE_LAS_BARRAS.md`).

**25-nov, para la Técnica del 4-dic (Parte 2 del plan): la barra por noche, la madrugada y una central por barra —
programado y probado en el sandbox, SIN PUBLICAR; juntado en esta rama el 26-nov** (venía de
`claude/sleepy-jepsen-bea21a`; `docs/CONTEXTO_BARRA_POR_NOCHE_2026-11-25.md`, que empieza con "Para retomar en otro chat"). Sin SQL.
- **La noche de una caja es el día en que se abrió, en hora de Argentina, con el corte al mediodía**
  (`barra/cuentas/dia_de_operacion.dart`, `DiaDeOperacion`, `CajasPorDia`: **la única cuenta del día de la barra**);
  las ventas van con su caja aunque sean de madrugada. Una pantalla o cuenta nueva de la barra que sume cajas **pasa
  por `CajasPorDia`**: LAS CAJAS, BARRA del cierre, el stock, el "Quedan" de VENDER y los vales anulados de la puerta
  ya son de una noche (las cajas de prueba de otros días no se suman). Nada se borra.
- La hora de la barra en un lugar: **`relojDeLaBarraProvider`** (`relojDelJefeProvider` la sigue).
- **La barra de cada caja va en `sede`** ("Barra 1" · "Barra 2", `services/barras_del_salon.dart`); la central dice
  la suya, la tablet se engancha a la de su barra, y **dos centrales de la fiesta que se ven se enganchan solas**
  (`CentralBarra.engancharConOtras`, una sola punta). **Para mandar por UDP, `mandarDatagrama`**: el `send` seguido
  de otro se perdía en Windows.
- `PantallaDespierta` cuenta cuántas pantallas la piden (VENDER, LAS CAJAS, la tele).
- **26-nov: revisión independiente, 9 arreglos** (el detalle en "Lo que encontró la revisión del 26-nov" del CONTEXTO):
  **cada barra tiene sus números de caja** (`numerosDeCaja`: la 1, del 1 al 6; la 2, del 7 al 12; el vale no dice la
  barra); el diálogo pide primero la barra; la caja vieja de otra noche se pregunta (CERRARLA PRIMERO · ABRIR LA DE
  ESTA NOCHE) y VENDER avisa si la caja es de otra noche o la hora de la tablet está corrida (`AvisoDeLaNoche`); el
  enganche tiene su propio id y la notebook que prende su central suelta su conexión de caja; prender, volver y
  apagar la central van de a uno; **`FiestasDelJefe.laQueAbre` es la de antes (ENTRADAS del cierre) y la barra usa
  `laQueAbreEnLaBarra`**. El corte al mediodía lo confirmó el usuario el 26-nov.
- Ventana de prueba: `tool/dos_barras_prueba.dart`; roturas: `tool/roturas_barra_por_noche.txt` (41, todas atrapadas).

**Para retomar el plan del 4-dic: el bloque "LO ÚLTIMO" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`** (28-nov a la
tarde, ~95 %, nada publicado: los arreglos de la tercera revisión probados y guardados en `3c1939e`, y el locutor en
marcha, con la central y su lista hechas; ahí está lo que falta, en orden. Para el mouse, la nube o su OK, se le avisa
al celular y se lo espera).
- **Desde el iPhone, lo mandado sin respuesta queda "por confirmar"** (`ClienteDeLaPagina._porConfirmar`); si al
  final no se anotó va a `noSeAnotaron` (la franja roja). **Una pantalla de la barra que use `ref` después de esperar
  una escritura lo lee antes**: la respuesta puede llegar con la pantalla cerrada.
- **El locutor entra a la central de la puerta con su propio código y `r=locutor`** (`CentralPuerta.codigoLocutor`):
  solo mira, va en `_locutores` (no en los puestos), y recibe `ListaDelLocutor` de todas las escuelas solo cuando
  cambia.

**28-nov (noche): la etapa E — el plano a todo lo ancho, la tele parada y Noche y Blanco, SIN PUBLICAR** (el detalle en
"LO ÚLTIMO" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`; sigue la F con el usuario).
- **El salón del tótem va recortado a lo dibujado** (`totem/services/salon_a_lo_ancho.dart`, `SalonALoAncho.recortar`:
  las mesas con sus sillas, todos los sectores y el ingreso; nada cambia de lugar). Lo arma `EscenaTotem` una vez por
  plano, acostada y parada, y **el camino se busca sobre el recortado**. Acostada, el salón de 152 mesas pasa del 58 %
  al 68 % del ancho.
- **Acostada, el plano completo, tal como lo armó el jefe** (29-nov a la noche, sale en la 6.9.6; "en horizontal muestre el
  plano completo y vertical quede como esté"): `SalonALoAncho.recortar(conElBorde: true)` suma el borde del playón al
  recorte, y `EscenaTotem._salonMostrado(acostada:)` lo usa solo acostada. **Parada, lo de siempre.** En 7 de los 10
  salones de verdad no cambia nada; en la Técnica entran las puntas de abajo del trapecio (las mesas, de 11,2 a 8,8 px
  de radio en la tele). Una hoja sin borde (Canva) queda como antes. **Las flechas salen solo si el plano tiene un
  sector Ingreso** (la Técnica no lo tenía: lo agrega el jefe en PLANO → Acomodar). Comparar antes y después:
  `tool/plano_completo_acostada_muestra_test.dart` (`--dart-define=pc=true` para el tamaño de la ventana de la PC).
- **El fondo del plano llega a los bordes: `CuadroDelSalon.banda`** (acostada, toda la pantalla; parada, del salón hasta
  abajo y de costado a costado; pedido del usuario: "horizontal y vertical deben verse bien").
- **Parada, automático pone la llegada ARRIBA** (en el espacio que deja el salón) si entra lo mínimo, y **lo de arriba
  flota** (`EscenaTotem.flotaEnU`, `flotaCada`: sube y baja cada 3 s; se mueve la foto, sin volver a sacarla; quieta no
  se mueve). "En la pista" elegida en Personalizar se respeta; con la pista parada, el salón va pegado abajo.
- **Noche y Blanco en todas las pantallas de la barra**: `DisenioBarra.nocheDorada` y `DisenioBarra.blanco` (lo
  guardado como `mostrador` es Blanco). **Una pantalla de la barra no escribe un color a mano: lo toma de `TemaBarra`**
  (`texto`, `textoSuave`, `bien`, `atencion`, `mal`, `acento`, `sobreAcento`, `alertaFondo`…; en Noche, los de siempre)
  y **toma el diseño del aparato** (`ref.watch(disenioDeLaBarraProvider)`), nunca Noche fijo:
  `test/barra_noche_y_blanco_test.dart` lo vigila (también el contraste de Blanco). **`TemaBarra.of` pedido desde más
  arriba del tema de la pantalla da el diseño del aparato** (el `context` de un `State` que arma su tema en el build).
  "Cómo se ve" (`BotonComoSeVe`) está en VENDER, LAS CAJAS, STOCK y BARRA del jefe. Quedan con el tema de la app el
  inicio de la barra, la impresora, abrir caja y la línea sin internet.
- Roturas: `tool/roturas_plano_ancho.txt` (20) y `tool/roturas_noche_y_blanco.txt` (16).

**28-nov (22 a 23 hs): la noche simulada con el mouse, en las ventanas de prueba** (el detalle, lo que se le pregunta y
lo que no se recorrió, en "LO ÚLTIMO" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`; capturas en
`build/capturas_noche_28nov/`). Cinco arreglos, sin publicar:
- **La Tele 2 copia también cómo lo nombran** (`{'t': 'nombres'}`, `CentralPuerta.ponerNombres`,
  `ComoLoNombranRepository.guardarDeOtraTele` / `subirLoDeOtraTele`, igual que las filas de la puerta): antes saludaba
  a su escuela con el nombre cargado. **Un dato nuevo que el tótem de la Tele 2 necesite tiene que viajar por `/tele`.**
- **VENDER: una tarjeta nunca más angosta que `TarjetaProducto.anchoMinimo` (128)**: con menos lugar, menos columnas
  (nunca menos de dos). En una tablet de 600 parada el "− n +" se salía.
- Los dos QR de la Tele 2 que pasó a principal van en `Wrap`; la entrega del jefe dice "(compró N)" también en lo sin
  descuento; ANULAR dice "al momento por el wifi" también desde una tablet conectada a la central.
- **No compilar la web (`build/puesto`, `build/barra_pagina`) mientras corre `flutter test`**: salió sin
  `FontManifest.json`, como la 6.6.0.

**28-nov: los que agregaron después del sorteo, la notebook a la vista y el repositor con los frenos del stock —
programado y probado en el sandbox, SIN PUBLICAR** (etapas 1 a 3 del plan de ese día; el detalle, lo que no se hizo y
lo que falta, en "EMPEZAR POR ACÁ" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`). ~84 % del plan del 4-dic.
- **Lugares al sorteo, sin lista que revisar** (pedido del usuario): quién agregó mesa o sillas después del sorteo lo
  dice **`AgregaronDespues`** (`eventos/services/agregaron_despues.dart`: lo de hoy contra lo anotado al sorteo, la
  misma cuenta que cobra VENDER), y **al entrar a VENDER** sale el aviso con esas familias y un solo botón
  (`entradas/widgets/agregaron_despues_dialog.dart`; sin plata; no sale con `familiaId`). **Los dudosos van sin
  descuento.** Las 4 fiestas sin anotar se anotan una vez en la nube **con su OK** (sin hacer).
  `supabase/lugares_cambios.sql` (el registro de cada cambio de mesas o sillas, solo anota) está **sin correr**.
  **Una prueba que monte VENDER de entradas cierra ese aviso** (`_montar(dejarElAviso:)`, `cerrarElAviso`).
- **La notebook de la barra: la vista simple es solo del jefe** ("solo la central, en modo jefe"; la encargada no la
  tiene) y **sigue aunque venza el modo jefe**. Probada (`test/notebook_de_la_barra_a_la_vista_test.dart`).
- **Lo que la central no aceptó se ve** en la notebook y en LAS CAJAS (`EstadoCentralBarra.rechazos`). **El OK del
  cierre tiene segunda llave** (`daElOk`; LA ENCARGADA ESTÁ ACÁ va por `responderConLaEncargada`, y sigue siendo
  solo con el PIN de una encargada). Un retiro que llega con la caja ya cerrada se guarda.
- **El repositor de barra es Barra con un 3** (`PermisoOperador.repositorBarra`, sin SQL; el tilde en OPERADORES; no
  es cajera ni encargada). Entra por BARRA y ve solo **STOCK** (`lib/features/barra/repositor/`): REPONER, FALTANTE,
  ANOTAR LO QUE HAY, ENTRÓ MERCADERÍA, VOY EN CAMINO. La encargada y el jefe la abren para mirar. **El jefe reparte
  en PRECIOS → STOCK POR BARRA** (`jefe/reparto_del_stock.dart`).
- **VENDER cuenta el stock con `StockParaVender`** (`cuentas/stock_para_vender.dart`): lo repartido, en la barra de la
  caja y de esa noche; lo demás, el stock general de siempre. **Con señal** (`hayCentralALaVistaProvider`) lo que no
  queda **no se vende** y al cobrar se mira otra vez; **sin señal** avisa en rojo y deja (queda en negativo y se
  descuenta de lo repuesto). Arriba, "está en camino" y "Se repusieron…" con OK. **Una prueba que monte VENDER y
  quiera "con señal" reemplaza ese provider.**
- **Toda pantalla que diga cuánto queda en una barra sale de `StockPorBarra` o de `StockParaVender`**, con las
  palabras de `repositor/texto_del_stock.dart`. Un guardado nuevo del stock va por `BarraConLaRed` (llave y aviso).
- **Lo vendido con el stock en cero se ve arriba de las cajas**, para la encargada (LAS CAJAS) y el jefe (BARRA →
  CAJAS): `AvisoDeVendidoSinStock` (`repositor/aviso_de_vendido_sin_stock.dart`); la cajera no lo ve. **Las
  pantallas del repositor se prueban también a 360 de ancho**: ahí apareció un renglón que se salía.
- **Los precios (con el stock general) no viajan por el wifi del salón:** el reparto de la Técnica se hace con
  internet, antes. **No tildar "Repositor de barra" ni repartir por barra hasta que todos los equipos tengan la
  versión.**
- **"¿Volvió el vale?" al anular: decidido el 28-nov, SIN PROGRAMAR** (lo primero al retomar; el diseño, en el
  punto 1 de "Lo que falta, en orden" del CONTEXTO). Hoy anular devuelve el stock siempre; con la pregunta, solo si
  el vale volvió (si ya se entregó, la plata se anula y el stock no vuelve). **Mostrarle la ventana antes de
  programar.**

**26-nov (noche): todo en un solo chat, y el precio de lista del audio 77** (plan aprobado; el detalle en "Para
retomar" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`). **No se abren sesiones en paralelo**: cada parte va en el mismo
chat, una detrás de la otra (lo pidió el usuario). El jefe quiere cargar con el stock el **precio de lista** del
proveedor y ver, **solo él**, lo que le tiene que pagar y la ganancia, juntando varias noches (rinde el martes): la lista
en PRECIOS por fiesta, lo perdido se paga igual, tabla nueva `barra_costos` en la v84, pestaña PROVEEDOR; maqueta
primero. **Anular sigue como el 26-nov, y el posnet no lleva nada en la app** (quien vende mira el verde y aprieta
CONFIRMAR, como hoy). **Las pantallas de la barra, atractivas, intuitivas y fáciles para cada rol**, con maqueta de
estilos antes y probadas en el sandbox con capturas por rol.

**26-nov (tarde): la barra sólida y segura — el PIN en la central y quién puede qué, SIN PUBLICAR** (plan del 26-nov;
el detalle y lo que falta en "Para retomar" de `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`). Su orden: la barra y sus
permisos, las pantallas en la app de verdad, publicar; el plano impreso entero, después.
- **Lo impreso dice la fecha y la hora reales** (el vale de la 01:30, "Sáb 05/12"); la caja sigue siendo de su noche.
- **Quién puede qué en la barra: una sola regla, `ReglasDeLaBarra`** (`barra/cuentas/reglas_de_la_barra.dart`), con
  el rol del aparato en **`rolEnLaBarraProvider`**. **La cajera no anula** (la encargada, desde su aparato o con su
  PIN en la tablet: `laEncargadaAutoriza`, `anularConLaEncargada`), **no ve plata en VENTAS**, pone el cambio una sola
  vez (si abrió sin cambio y no vendió); **la encargada cierra su propia caja sola, sin pedirle el OK a nadie** (27-nov: "Ella es la
  encargada"; `ReglasDeLaBarra.cierraSinPedir`; el 26-nov la aprobaba el jefe), igual que el jefe; **LAS CAJAS no muestra nada sin encargada o jefe**. Una pantalla o un guardado nuevo de la barra pregunta
  por `ReglasDeLaBarra`, nunca por el rol a mano.
- **27-nov, lo que cambió de esas reglas (programado, sin publicar; `docs/CONTEXTO_PLAN_4DIC_2026-11-25.md`, "LEER
  PRIMERO (lo último)"):** la encargada **cierra su propia caja sola** (`cierraSinPedir`); **el cambio con que abrió una
  caja, sin motivo, lo reescribe solo el jefe** (`pisaElCambioInicial`): la cajera y la encargada lo ponen una vez antes
  de vender, y después la encargada lo cambia desde LAS CAJAS con el porqué; **leer el precio de lista y la ganancia
  también mira el rol** (`BarraConLaRed.costos`, `listaDelProveedorProvider`, `gananciaDelJefeProvider`: vacío a quien
  no es el jefe, **sin tirar un error**: Riverpod 3 reintenta al provider que falla y la pantalla queda cargando); **el
  jefe en una tablet se conecta a la central** (`BarraJefeScreen._buscarLaCentral`); **la conexión con la central es de
  la persona** (`quienUsaLaBarraProvider`: si entra otra, se rehace; toda prueba que arme un equipo de la barra lo
  reemplaza); y **VENDER dice el problema del PIN y lo que la central no aceptó** (`TextosDeLaCaja.de(problema:,
  rechazadas:)`). **Ninguna comprobación del rol pide la clave de nuevo.** El PIN maestro de fábrica no le preocupa al
  usuario: no insistir ni poner un aviso. **Sin señal se sigue vendiendo**: con el stock en 0 avisa y deja vender, y lo
  vendido de más se descuenta solo de lo que se reponga (falta programarlo, con el repositor).
- **La notebook de la barra a la vista de todos (27-nov, programado SIN PRUEBAS; `jefe/vista_simple_de_la_notebook.dart`):**
  queda en **la vista simple**, solo la central y **sin botón APAGAR** (`PanelCentralDeLaBarra(sinApagar:)`: "si no, todos
  se desconectan"); lo del jefe vuelve **manteniendo apretado 2 s el logo de arriba** con **la clave de esa notebook, la
  que ya tiene para el modo jefe** (no una nueva). **Viene apagado**: el candado de arriba la deja así ya o tilda que se
  bloquee sola a los 2 minutos con la central prendida. Bloquear nunca toca la central.
- **La segunda llave:** `BarraConLaRed(rolDeQuienUsa:)` tira `NoLeTocaEnLaBarra` si no le toca (anular, cerrar sin el
  OK, el cambio, el catálogo); `barraDeEsteEquipoProvider` la pone siempre.
- **La central de la barra pide el PIN** (`central/llave_de_la_barra.dart`): reto y firma, **el PIN no viaja**; la
  central reconoce con `QuienEsQuienEnLaBarra` (los operadores y el PIN maestro de esa notebook) y firma de vuelta
  (una notebook de afuera no se hace pasar por la central). Sin PIN no recibe ni guarda nada. **El jefe y el enganche
  entre centrales entran con el PIN maestro: el mismo en las dos notebooks.** De cada aparato acepta solo lo que le
  toca (`ReglasDeLaBarra.porQueNoSeGuarda`); lo demás va a `CentralBarra.rechazos`. **Toda prueba o ventana que arme
  la central le pasa `quienEsQuien`, y cada cliente su `credencial`** (`QuienEsQuienEnMemoria`, en
  `test/helpers/barra_en_memoria.dart`; las ventanas, `personasDelSalon` de `tool/salon_de_barra_prueba.dart`).
- **Se reconecta sola al volver al wifi** (`VigiaDeLaRed`; los sockets de la búsqueda se reabren solos). El botón
  PRENDER / APAGAR LA CENTRAL queda como está.
- **El stock cruza sin internet** (`barra_stock_*` en `tablasDeLaRed`) y **se cuenta por noche:
  `StockPorBarra.deLaNoche`**.
- Roturas: `tool/roturas_permisos_barra.txt` (19), `tool/roturas_reconexion.txt` (6), `tool/roturas_stock_por_noche.txt` (5).

**Antes de la barra 5 (5 y 6-nov): el tótem con el salón y las sillas de la noche, hechos en la rama** (`docs/PLAN_TOTEM_SALON_Y_SILLAS_2026-11-05.md`;
lo de las sillas en **`docs/CONTEXTO_v6.4.0_2026-11-06.md`**, el tótem en `docs/CONTEXTO_TOTEM_SALON_Y_SILLAS_2026-11-05.md`). **El tótem:** en
un masivo sorteado la tele muestra el salón entero y claro (`CuadroDelSalon`, `temaPlanoDelTotem(claro: true)`); el nombre salta en grande y
se acomoda **en la pista, resumido** (`ResumenEnElSalon`), con la mesa encendida, el camino y el borde que late (`PanelPlano.pulsar`); **con
cola no se acorta** (`TiemposDeBienvenida`); los segundos y el lugar se eligen en Personalizar ("LA LLEGADA") y se cambian a mano esa noche con
el reloj de Recepción (`TiemposAMano`, vive en la PC, viaja por `tiempos_totem` y en la ficha). SQL `20261105100000_totem_config_llegada.sql`
**sin correr**. **Las sillas de la noche (6-nov):** desde los sorteos (10-nov) una silla más se pide solo esa noche (**mesas, nunca esa
noche**); **la recepcionista no toca plata**: la barra la cobra como producto y da un vale, y la puerta la anota con el número del vale en
`sillas_puerta` (v78, filas que solo se agregan; quitar deja la huella con motivo). En la oficina, con la fiesta sorteada, no se suman sillas
extra al contrato salvo en modo jefe. Ver "Las sillas de la noche" en El tótem. SQL `20261105120000_sillas_puerta.sql` **sin correr**; la
prueba de punta a punta quedó hecha en el sandbox el 6-nov (`tool/puerta_sandbox_test.dart`).

**Las pruebas de punta a punta las hace Claude, en un sandbox, y se asegura de que salgan bien** (regla del usuario, 6-nov). Aisladas:
los arneses `tool/*_prueba.dart` en memoria, sin la base real ni la nube; el navegador de la app con pestañas que hacen de celulares.
Nunca contra `Documentos\Junior Eventos\data.db` ni contra Supabase. No se le pide al usuario que pruebe: queda para él solo lo que
necesita un aparato físico (la impresora, un celular en el router del salón) o su OK. Publicar se propone recién con la prueba hecha.

**Una ventana de prueba no abre la base de la PC, ni escribe las preferencias del programa ni su carpeta de PDF** (15-nov: cinco
lo hacían con un clic; ninguna llegó a migrar la base). Toda `tool/*_prueba.dart` llama a `LocalDatabase.cerrarParaLaPrueba()` al
arrancar (desde ahí abrir la base o buscar su carpeta falla), usa `SharedPreferences.setMockInitialValues` y pone en memoria lo que
muestra; `test/arneses_sin_base_test.dart` lo vigila, también que `InvitadosEnMemoria` reemplace todo lo que abre la base. **Antes
y después de cada sesión con el mouse, `python -I tool/huella_de_la_base.py`** (sin abrir la base: la versión, el SHA-256, las
preferencias y la carpeta de PDF; `--comparar` dice IGUAL). Una ventana compilada corre con la carpeta del exe como la actual:
las rutas van con `carpetaEnBuild` (`tool/raiz_del_proyecto.dart`). **Para traer una ventana de prueba al frente no se usa
`open_application`: abre otra copia.** Se la trae con PowerShell (`(New-Object -ComObject WScript.Shell).AppActivate(<pid>)`).

## Documentación del proyecto

Hay convenciones propias, y conviene respetarlas antes de inventar otras:

- `docs/CONTEXTO_<version>_<fecha>.md` — qué se hizo en cada release y por qué.
  El más reciente es el mejor punto de entrada al estado actual.
- `docs/pendientes/` — trabajo **ya decidido** que se postergó. Un archivo por
  pendiente, con estado, fecha y —lo importante— **por qué** se postergó.
- `docs/ideas/` — lo que capaz nunca se hace. No confundir con pendientes.
- `tool/` — scripts de diagnóstico y arreglo puntuales (`recalcular_contrato.dart`,
  auditorías de mora, reconciliaciones). Muchos son de un solo uso pero
  documentan incidentes reales.

Los mensajes de commit describen el efecto para el usuario, no el cambio
técnico: "el perdón de mora ahora cruza entre las dos PCs", no "fix sync".

**Los nombres de alumnos del repositorio son inventados desde el 26-nov-2026** (el repositorio es público). Los reales
se cambiaron por apellidos de árboles y pájaros ("CEIBO, ANA", "ULMO, CELIA") en las ramas feature y `release/6.9.x`;
la tabla real → inventado está en `build/nombres_reemplazados_2026-11-26.md` (fuera de git, solo en la PC de la casa).
En la historia de git y en las ramas viejas siguen los reales. Un caso nuevo va sin nombre o con uno inventado.

## Arquitectura

**Offline-first.** SQLite local (`lib/core/database/local_database.dart`, va por
la versión 90 en la rama, con las tablas de la entrega en dos partes, de las entradas para rendir, del stock por barra, del precio de lista, las recetas y los retiros, del locutor, de lo sacado después del sorteo, de las correcciones de los números de una venta, de la entrega por excepción, de las devoluciones y del stock del día y los proveedores; las PCs tienen la 89 hasta instalar la 6.9.20) es la fuente de verdad del escritorio; los cambios se encolan en
`_sync_queue` y suben a Supabase cuando hay red. La web va directo a Supabase.

- Escritorio/móvil: `InvitadosRepository` (SQLite + cola de sync).
- Web sin usuario (la página del QR): `SupabaseInvitadosRepository`, que **no
  lee la tabla**: busca y anota por funciones de la nube (ver "La lista de la
  puerta, cerrada a los anónimos", abajo).

**El sync en reposo** (6.3.3; `docs/CONTEXTO_v6.3.3_2026-11-06.md`). **En reposo, la app no le pide nada a la nube.** Hasta la
6.3.2 el coordinador bajaba 16 tablas cada 10 s haya o no novedades: unas 7.500 consultas por hora por PC, el 95 % de lo que la app
le pedía a la nube (plan Free, instancia Nano). Ahora:
- **Lo que corre solo vive en el motor (`SyncEngine`), no en una pantalla:** la subida a los 2 s de guardar, sus reintentos con
  espera creciente (`esperaCreciente`: 30 s, 1, 2, 5 min, y 5 para siempre; para cualquier rol), el pulso, y **la red de seguridad**:
  lo del cobro cada 5 minutos (con la cuenta de borrados), lo de carga cada 30. Si alguien bajó todo hace menos de un minuto, la
  vuelta se saltea. `OperationalSyncCoordinator` ya no tiene reloj: baja al abrir (`bajarAlArrancar`), al volver a la ventana si
  pasó más de un minuto (`bajarAlMirar`), y refresca las pantallas **solo cuando bajó algo nuevo** (`cambiosBajadosStream`, que
  además invalida la proyección de Finanzas). Un test lee el coordinador y falla si vuelve un `Timer.periodic`.
- **El pulso es el transporte:** un aviso que llega con la PC ocupada se guarda y se atiende a los 3 s (antes se tiraba); si el canal
  estuvo caído más de 20 s, al volver se baja lo del cobro; sin red, lo atiende la vuelta de la red. **Una sola bajada a la vez**:
  atender el aviso marca al motor ocupado.
- **Vuelve la red** (de `offline` a `online`): primero sube lo que esperaba y después baja lo del cobro (y lo de carga, si nunca bajó).
  Es el caso de cobrar en el campo sin internet.
- **Sin ping antes de bajar o subir:** la primera tabla hace de ping. **Una nube caída (`esCaidaDeLaNube`) no se le cuenta a la
  fila**: no suma intentos ni la deja "trabada"; se corta la pasada y se reintenta. El motor no se frena esperando que alguien
  diga que la nube volvió: la próxima vuelta lo prueba con un solo pedido.
- **El latido de la caja, cada 5 minutos** (`kLatidoSesionPeriodo`; en uso hasta 11, sin señales después de 20: van juntos,
  `test/latido_sesion_test.dart`). Avisa a la otra PC marcado `latido: true`, que baja `sesiones_caja` sin refrescar pantallas.
- **Los relojes del motor pasan por `RelojDelMotor`**; las pruebas le pasan `RelojDePrueba` (`test/helpers/`), nunca `fake_async`
  (el motor hace I/O real). `test/sync_en_reposo_test.dart` cuenta, con `NubeDePrueba`, qué pide el motor en cada momento.
- **Un comentario que diga "el ciclo de 10 s lo cubre" está viejo.** El tope de un borrado o un cambio cuyo aviso se perdió pasa de
  10 s a 5 minutos (antes de cobrar se baja todo igual).
- **Un broadcast llega con dos formas, y se lee siempre con `cuerpoDelBroadcast`** (`core/services/cuerpo_del_broadcast.dart`; en la
  rama desde el 8-nov, sale en la 6.4.0; `docs/SPEC_pulso_por_el_socket_2026-11-07.md`). Por el socket, la librería manda los datos
  sueltos (`{origen, tablas, …, type, event}`); por REST, el servidor los envuelve en `payload`. Hasta la 6.3.3 `_alRecibirPulso` y el
  tótem de la web leían solo `payload`: lo del socket, que es casi todo, se tiraba sin error (lo tapaba el ciclo de 10 s), y en las PCs
  lo nuevo de la otra llega al volver a la ventana, antes de cobrar o con la red de 5 minutos hasta instalar la 6.4.0.
  **Ningún aviso nuestro lleva una clave `payload`**, y **las pruebas del pulso van con las dos formas**
  (`test/pulso_por_el_socket_test.dart`, que también falla si vuelve `payload['payload']`). La forma cruda que manda la nube no se
  probó contra Supabase (`tool/pulso_prueba.dart`, sección 7.9 del SPEC, pide el OK del usuario): se comprueba con los registros
  después de instalar (sección 9).

**Rutas por URL en web** (`lib/main.dart:80-130`): se detectan con `contains()`
sobre `Uri.base`, no con path parsing.

| URL | Pantalla | Login |
|---|---|---|
| `?cotizar` | Catálogo público | No |
| `?totem&evento=<id>&clave=<k>` | Tótem (el link, con la clave, sale de Personalizar tótem) | **No** (deliberado: se proyecta desde una smart TV) |
| `/lista?evento=<id>` | Lo que ve el invitado al escanear el QR: busca su nombre y entra con su DNI | No |
| `?buscar&evento=<id>` | La misma página que `/lista` | No |

`/op` y las rutas internas `/operador` y `/recepcion_unified` se sacaron en la 6.2.1 (la segunda abría Recepción en la
web sin pedir usuario): `/op` cae en el login. `test/puerta_cerrada_test.dart` vigila que no vuelvan.

**Ventana secundaria de escritorio.** El tótem nativo corre en otra ventana vía
`desktop_multi_window` (`KioskLauncher`). Esa ventana **no** inicializa el
singleton de Supabase (crashea `app_links`): crea un `SupabaseClient` propio y lo
inyecta con `supabaseProvider.overrideWithValue(...)` (`main.dart:48-64`). Por eso
**todo provider que use Supabase debe leer `supabaseProvider`, nunca
`Supabase.instance`**, si va a correr en el tótem.

Comunicación entre ventanas: `DesktopMultiWindow.invokeMethod` con los métodos
`refresh`, `list_reset`, `guest_checkin`, `guest_removed`.

## Roles y permisos

Solo dos roles en `perfiles.rol`: `Admin` y `Asesor`. La única comparación de rol
de toda la app está en `user_role_provider.dart:66`.

- Admin → `DashboardScreen`, con `UserPermissions.admin()` (todo en true).
- Asesor → `AsesorHomeScreen`, con flags granulares de `permisos_usuario`
  (`puede_eventos`, `puede_totem`, `puede_recepcion`, …). Cada flag prende o
  apaga una tarjeta del menú.

**Desde la 6.2.1 no se asignan desde la app:** la pestaña OPERADORES de Mi Empresa se sacó (no había asesores en
uso: una sola cuenta, sin entrar desde abril). Los permisos siguen en la nube (`permisos_usuario`) y
`AsesorHomeScreen` los lee; para darlos, SQL o volver a poner la pestaña (está en la historia de git).

**Los operadores tienen otros permisos, que no son esos** (sin publicar): Cobros, Entradas y Barra, en la tabla aparte `permisos_operador` (v76), y en
`permisos_operador_cambios` quién dio o sacó cada uno. Los carga el jefe en OPERADORES (`operadores_caja_screen.dart`, con doble llave).
- **Sin fila, es de Cobros solo (`PermisosEfectivos.de`); con fila en cero, no tiene permisos.** Son dos cosas distintas: así Maxi y Juan siguen igual, sin
  volver a darles nada. Guardar sin cambiar nada no escribe.
- **Un PIN y se despliegan las opciones** (`OpcionesDeEntrada`, en `RoleGateScreen`). `buscarOperador` baja de la nube un PIN que no está en esta PC, antes de
  decir que es incorrecto. Barra entra a `BarraHomeScreen` (`entrarComoBarra`, sin caja de cuotas ni latido; `test/modo_barra_cerrado_test.dart`).
- **`destinoDeEntrada` decide la pantalla, y con `AppRoleKind.entradas` nunca arma el panel:** va a `EntradasHomeScreen`, sin camino a cobrar ni a editar
  (`test/modo_entradas_cerrado_test.dart`). `sesionCajaIdParaCobro` lo rechaza.
- **De la caja a Entradas, la caja queda abierta y latiendo.** Entrar directo a Entradas no abre ni mira ninguna caja.
- **Encargada de barra (6.4.0) no es una puerta más:** es Barra con un 2 en la misma columna (`PermisosEfectivos.encargadaBarra`;
  `PermisoOperador.deEntrada` son las tres de siempre). Entra por BARRA (`AppRoleState.esEncargadaDeBarra`), y el registro anota
  `encargada_barra`. **Una pantalla nueva que deje anular o ver todas las cajas de la barra pregunta por `mandaEnLaBarraProvider`**,
  nunca por el rol a mano (`test/solo_modo_jefe_test.dart`).

**Ojo:** hay un segundo concepto de "admin" totalmente independiente, por PIN
local (`admin_provider.dart`, PIN maestro `2026`, TTL 3 min), que gatea Mi
Empresa. No se cruza con el rol de Supabase.

**El rol se cachea** (`user_role_cache.dart`) y hoy solo se invalida al cambiar
de sesión (`main.dart:567-576`), así que un permiso recién asignado no se ve
hasta re-loguear.

**Lo que cambia el salón, solo en modo jefe** (v6.0.0). Armar y personalizar el plano, sortear, deshacer, restaurar,
cambiar o mudar familias y escribir el "N° de mesa" de Editar alumno piden modo jefe (`esRolJefeProvider`, en
`caja_sesiones/providers/app_role_provider.dart`; no hay PIN nuevo). Sin él se ve, se imprime y se entrega.
- **Lo bloqueado se ve, apagado y con el motivo** (`kSoloEnModoJefe`, en `common/utils/solo_jefe.dart`). Si
  desapareciera, el operario no sabría que existe ni a quién pedírselo.
- **Doble llave:** los botones, y `_frenaSinModoJefe()` al principio de cada función que guarda el salón, en
  `detalle_evento_masivo_screen.dart` y `plano_evento_screen.dart`.
- `test/solo_modo_jefe_test.dart` lee esas dos pantallas y falla si aparece un guardado del salón sin la llave.
  **Un guardado nuevo del salón tiene que llevarla.**
- **La única excepción es la mesa que se da sola** (6.5.1, pedido del usuario el 10-nov: "¿por qué tendría que apretar?").
  A la familia que **le tocó una mesa por un pago posterior al último sorteo del jefe**, el programa se la da sin modo jefe:
  su fijada, si tenía una esperándola, o una mesa nueva al fondo. `MesaNuevaSola` (`plano/services/mesa_nueva_sola.dart`)
  decide, y `mesa_nueva_sola_de_la_app.dart` solo lee y guarda, por `asignarNumerosMesa`. **Es angosta a propósito, y así
  tiene que seguir:**
  - solo agrega: nunca mueve ni saca una mesa, ni da una libre del salón;
  - **no alcanza con haber pagado algo después del sorteo:** con lo pagado hasta el último sorteo, deshacer o restaurar del
    jefe no le tocaba, y ahora sí. Lo que el jefe deshace no vuelve solo, aunque esa familia pague otra cuota;
  - **o acaba de agregar una mesa** (regla del usuario, 11-nov: "solo agrego al sistema, ya debería darle"): con **una cuota
    entera** de su contrato paga (`tieneUnaCuotaPaga`, de los pagos; una entrega parcial no alcanza) la recibe **en el momento
    de cargarla en Editar alumno**, aunque esa mesa no esté paga; la paga antes de
    retirar las entradas (`RetiroEntradas.bloqueo` ya frena a quien debe). Solo si tenía todas las suyas
    (`MesaNuevaSola.agregoUnaMesa`): si le faltaba una de antes, lo decide el jefe. **No queda anotado que la agregó:** si en
    ese momento no hay internet no se le da sola más tarde (salvo que la pague), y el aviso manda al SORTEO del jefe;
  - fuera de eso, la cuenta del candado sin excepciones tildadas: la adicional que ya estaba cargada sin pagar no entra, y
    quien no pagó nada de su contrato, nunca;
  - solo con internet, sin mesas de otra PC por bajar y con el plano recién leído de la nube;
  - el renglón va marcado automático (`_auto`) y **no cuenta como "el último sorteo"**.
  Mira después de un cobro (un paso de `DespuesDeGuardarCobro`, detrás de la subida), al guardar Editar alumno si se agregó
  una mesa, al abrir y cuando baja algo (`VigiaDeLaMesaNueva`, sin reloj propio: espera 20 a 60 s y **mira primero la base
  de esta PC, sin pedirle nada a la nube**).
  Si dos PCs le dan la misma mesa nueva a dos familias, la que no figura en el plano de la nube pasa a la que sigue. El test
  nombra el archivo y lo que se le permite.

## El salón: plano, sorteo y entradas

Todo lo de la v6.0.0 está en `lib/features/plano/` (`modelo/`, `dibujo/`, `estilos/`, `services/`, `widgets/`) y se
abre desde la barra de la fiesta (`GrupoFiestaToolbar`: PLANO, SORTEO ▾, PLANILLAS ▾ y ENTRADAS, al lado de MÁS).
El detalle de cada parte, con sus decisiones, está en `docs/CONTEXTO_FASE3_PLANO_SORTEO_2026-09-26.md`.

**Cinco tablas nuevas, todas aparte** (ver la primera trampa de abajo): `sillas_reparto`, `entradas_retiro` y
`sorteos_mesas` (v72), `planos_evento` y `mesas_movimientos` (v73).
- `planos_evento`: una fila por fiesta, con id fijo. Lleva la copia del armado (`armado_json`) y, en `config`
  (JSON en texto), las mesas fijadas y libres, los bloques, los colores, los textos y las medidas.
  **La fila sube entera**, así que antes de sortear, deshacer o restaurar se lee el plano de la nube
  (`leerPlanoParaSortear`): con el de esta PC se pisaba lo que la otra acababa de cambiar.
- `sorteos_mesas` y `mesas_movimientos`: **solo se agregan renglones**. Deshacer es otro renglón, nunca un borrado.
  **La única excepción** (6.9.2): aceptar la lista de PRECIOS de una fiesta ya sorteada le agrega `_lugares` al
  renglón de su sorteo (`completarLugares`; ver "La 6.9.2"). Nada de lo que el renglón dice del sorteo cambia.
- **No agregar un valor a `sorteos_mesas.tipo`:** el SQL de la nube lo limita a `sorteo`, `deshacer` y `restaurar`.
  Lo nuevo del registro viaja adentro del texto `resultado`, con claves que empiezan con guion bajo (`_antes`,
  `_quedan`); una clave así que la versión no conoce se ignora.

**El sorteo sobre el plano no toca el motor.** `SorteoConPlano` le arma las entradas y traduce la salida. Lo único que
le pasa es `OrdenLejos`: en qué orden probar las candidatas de una mesa "lejos" (cerca, a unas mesas, bien lejos), sin sacar
ninguna. Por eso lo que entra no depende de esa opción.
- **El sorteo no recorre las mesas por número.** `CasillerosPlano` las pone en fila: primero las comunes, por
  número, y **el pasto al final**; en cada corte (otra hoja, mesas sueltas, un número que no existe) mete un
  casillero fantasma, siempre ocupado, para que una familia no quede a los dos lados.
- **Por eso el bloque de una división es su lista de mesas, no un rango.** `BloqueDivision.mesas` es la lista
  exacta; `desde` y `hasta` son solo el número más bajo y el más alto. **Para saber si una mesa es del bloque se
  pregunta con `contiene`, nunca comparando números.** En Técnica el pasto va del 131 al 150 y una mesa agregada a
  mano lleva el 151: el bloque "121 a 151" no tiene ninguna mesa del pasto. El texto sale de `texto()`, por tramos
  ("121-130 y 151").
- **Las familias que reciben una mesa fijada van aparte**, por división y con toda la escuela junta: se quedan con
  su fijada y, si les falta otra mesa, se les da pegada a esa. Si entran en la cuenta de "hasta qué mesa", una
  fijada lejos estira el salón y las demás caen repartidas hasta ahí.
- **"Sortear a los que faltan" es el mismo botón SORTEO**: completa sin mover a nadie. `UltimosSorteados` y
  `LoQueSeDeshace` (`ultimos_sorteados.dart`) dicen quiénes son los del último sorteo y qué pasa al deshacer solo
  ese. Una familia se revierte solo si hoy tiene exactamente lo que ese sorteo le dejó.
- **Con familias con mesa, el número de una mesa que se sacó y se guardó no se vuelve a dar** (`ArmadoSalon.ultimoNumero`):
  ya pudo salir impreso.
- **Sin familias con mesa, los números se ordenan solos al guardar** (`EditarArmado.paraGuardar`, con
  `ArmarAMedida.ordenarNumeros`; `ultimoNumero` vuelve a N). Las mesas no se mueven. Las fijadas, las libres y los
  bloques siguen a su mesa (`conNumerosNuevos`). No en un armado del Canva, ni **sin internet**: esa PC no puede saber si
  la otra ya sorteó.
- **La numeración puede terminar al fondo** (6.5.1, `FinNumeracion`): las dos mitades desde el escenario, y el último número
  al fondo a la derecha. Se elige en Acomodar y va en la `config` del plano (clave `numeracion`; sin la clave, la serpentina
  de siempre). `armar`, `acomodar` y `ordenarNumeros` usan el mismo recorrido (`_enSerpentina`): un cambio va en los tres.
  **Los números cambian al guardar, no mientras se acomoda:** si se renumeraran en la sesión, las fijadas quedarían apuntando
  a otra mesa.
- **O ir fila por fila** (6.6.1, `FinNumeracion.filas`, clave `filas`): cada fila entera, de una punta a la otra cruzando la
  pasarela, y la siguiente de vuelta; arranca a la izquierda del escenario salvo que a la derecha corte menos. Es un
  `_Recorrido` con `cruza`, por el mismo `_enSerpentina`. **El cruce de la pasarela es un corte** (lo pone `CasillerosPlano`,
  sin tocar): una familia junta nunca queda a los dos lados. **Va al final del enum:** una versión que no la conoce la toma
  por la de siempre. En el botón de Acomodar las tres van con `rotulo` ("Al escenario"): "Junto al escenario" no entraba.
- **La última numeración elegida queda para las fiestas que vienen** (6.5.1, `NumeracionRecordada`,
  `plano/services/numeracion_recordada.dart`). **Sin tabla ni preferencia:** cada elección va en la `config` del plano de su
  fiesta, con su momento (`numeracion_el`), y la recordada es **la más nueva de los planos que la PC tiene en su base**
  (`configsDeLasFiestas`); por eso vale en las tres PCs.
  - **Sin la clave `numeracion`, la fiesta nunca eligió**; quien eligió "Junto al escenario" lleva `escenario`
    (`ConfigPlano.eligioNumeracion`). No confundir las dos: la memoria se le aplica solo a la que nunca eligió.
  - La aplica `SesionAcomodo` al abrir Acomodar, solo si ahí se puede elegir (sin familias con mesa, salón a medida). **Nada
    cambia solo:** queda GUARDAR prendido y los números se ordenan cuando el jefe guarda.
  - **La que viene de la memoria conserva el momento de aquella elección; solo tocar la opción lleva el de ahora** (`finEl`).
    Si heredar pusiera el momento de ahora, una PC atrasada le ganaría a una elección más nueva de la otra.
  - "Estilo y armado" con mesas (A medida) sigue numerando como siempre: toma la recordada al abrir Acomodar.
- **Quien llega después del sorteo recibe una mesa nueva al fondo** (6.5.1, `MesasNuevasAlFondo`): el número que sigue al más
  alto (nunca un hueco), a continuación de la última fila del lado derecho, **fijada para su familia** con el motivo "Mesa
  nueva: llegó después del sorteo". El sorteo de siempre se la entrega: el motor no se tocó. El cartel lo pregunta solo con
  alguna familia ya sentada y en un salón a medida. **Su salto no cuenta para "los números no siguen el salón"**
  (`_avisoDeSaltos`): si contara, el plano diría "deshacé el sorteo" justo después de hacer lo pedido (se vio en la muestra).
- **La barra de Acomodar depende del momento** (`SesionAcomodo.barraReacomoda`): sin familias con mesa y con el borde del
  playón, "Distancia entre mesas", que reacomoda en vivo con la misma cuenta de ACOMODAR LAS MESAS y al guardar pasa a Medidas;
  si no, "Separar o juntar", que estira sin cambiar ninguna mesa.
- **Juntas y separadas se dibujan sin dato nuevo** (`PlanoDeLaFiesta.familias`, con `tramosPegados`), en pantalla y en papel, y
  nunca solo con un color.
- **"Lejos" se mide en el salón dibujado, igual que "juntas"** (6.1.0). Para el motor, lejos es "no en casilleros
  seguidos", y en el salón dos mesas no seguidas pueden tocarse: en el sorteo por división quedaban así entre el 4 % y
  el 8 %.
  - `_sortearEn` vuelve a sortear el tramo hasta que cada mesa lejos no toque a su familia (`lejosEnElSalon`, con
    `pegadas`).
  - `validar` lo revisa, y `preparar` dice que no entra si en ese salón no hay manera.
  - `test/sorteo_lejos_en_el_salon_test.dart` lo prueba con 60 sorteos por salón y modo.
- **Las mesas de más van lejos, y el jefe elige dónde** (6.5.0). En el cartel del sorteo, una familia con más de
  `kMesasJuntasEnElSorteo` (3) mesas viene tildada sola, con las de más separadas. **"Donde yo elija"**
  (`DistanciaLejos.enLaZona`) abre `ElegirZonaDialog` encima del cartel para tocar mesas libres.
  - Con zona, sus candidatas van primero (`_ordenLejos`), aunque estén fuera de "hasta qué mesa" (`fueraDelRango` en el motor).
    Si la zona se llena o toca a la familia, va lo más lejos que se pueda, con aviso.
  - La mesa comprada después del sorteo también se puede pedir lejos: `completar` la saltea y va como suelta.
  - Con dos familias con lejos en un salón justo, `_minimaConLejos` busca unas mesas más en vez de decir que no entra.
  - La zona va en el registro con la clave `_zonas` (`test/sorteo_zona_elegida_test.dart`).
- **Las adicionales al final** (6.6.1): `EntradaSorteoPlano.alFinal` dice, por alumno, cuántas de sus mesas van después de las
  de todas las familias. Vacío, lo de siempre. Lo arma el cartel (`SorteoConPlano.alFinalSegunElCartel`: la opción, la regla
  por cantidad y "Dejar juntas"); el servicio solo lo cumple.
  - **`SorteoConPlano.mesasAlFinal` es la misma cuenta para sortear y para `validar`**: solo en el sorteo entero, solo para
    la familia sin ninguna mesa, y la principal queda siempre adelante.
  - En `_entera`, **dos pasadas con el mismo `_sortearEn`**: las de adelante en la capacidad mínima y, con todo lo de antes
    tapado, las del final desde el casillero que sigue (un pedido aparte, con el id más `#al-final`). **El motor no se tocó.**
  - `validar` no les pide "todas juntas": las de adelante juntas, las del final juntas entre sí, y **ninguna del final antes
    que una de adelante**.
  - Con "Al final", los "lejos" de las familias sin mesa no viajan (`_separacionesQueValen`, en el cartel).
  - Va en el registro con la clave `_al_final` (`test/sorteo_adicionales_al_final_test.dart` y `…_dialog_test.dart`).

**El salón primero** (6.1.0, en curso; `docs/PLAN_SALON_PRIMERO_2026-10-16.md`): el jefe arma primero el espacio
vacío y después pone las mesas con un botón.
- **El salón vacío** es `ArmarAMedida.vacio` (clave `vacio@1`): el borde, el escenario y el Ingreso, sin mesas.
- **Las mesas las pone `ArmarAMedida.acomodar`**: dentro del borde de cada hoja y sin pisar ningún sector salvo la
  pasarela. **Sobre el mismo playón tiene que dar lo mismo que `armar`, mesa por mesa:** un test lo compara, así que un
  cambio a una de las dos cuentas va en las dos.
- **El escenario es un sector como los demás:** `conPlayon` ya no lo ata al frente.
- **No agregar claves al JSON del armado:** la 6.0.0 lo reescribe entero y las perdería
  (`test/salon_convivencia_test.dart`).
- **La primera vez, Estilo y armado viene con el salón vacío** (salvo familias ya sentadas sin plano: ahí apagado,
  con el motivo).
- **Un plano sin mesas se lee:** `PlanoEvento.armadoONull` da null solo si el armado no tiene hojas. **La 6.0.0 lo
  toma por roto** (no sortea, el tótem va sin plano, PLANO ofrece elegirlo de nuevo): el plano se toca desde una PC
  con la 6.1.0. Quien use el armado tiene que aguantar cero mesas.
- **SORTEO no sortea un salón sin mesas** (`LecturaPlano.problemaParaSortear`, las dos veces que lee el plano;
  `test/plano_para_sortear_test.dart` lee la pantalla de la fiesta). Deshacer no lo mira.
- **Las manijas** (etapa 3): dónde van y cuál hay bajo el dedo, en `ManijasPlano` (`services/manijas.dart`); lo que
  hacen, en `EditarArmado` y `SesionAcomodo`.
  - **Sobre el piso vacío se elige el playón sin agarrarlo**: arrastrar ahí mueve la vista con el plano acercado. Se
    mueve entero con la manija del medio.
  - **Mientras se arrastra, el dibujo se queda con la caja de la hoja del momento de apretar**
    (`_conCajaQuieta`): si la hoja crecía en cada paso, lo agarrado corría más rápido que el mouse.
  - Al guardar un playón cambiado a mano, las medidas guardadas lo siguen (`conMedidasDelPlayon`).
- **ACOMODAR LAS MESAS y VACIAR EL SALÓN** (etapa 4, `SesionAcomodo.acomodar` y `vaciar`): solo sin familias con mesa
  y con el borde del playón (no en un armado del Canva).
  - **Un salón sin mesas se guarda siempre**: lo que no se hace sin mesas es sortear.
  - **`SesionAcomodo.rehecho`** viaja con cada paso de Deshacer. Si está, al guardar (`paraGuardar(rehecho:)`) se
    quitan las fijadas, las libres y los bloques, porque sus números quedaron en otro lugar; el panel lo avisa antes,
    con los nombres.
  - El panel de Acomodar es un `SingleChildScrollView`, no un `ListView`: lo de abajo existe aunque no se vea.
- **Los predios con nombre** (6.1.0, sección 14 del plan): el espacio de un lugar (playón, sectores, Ingreso, sin
  mesas) guardado con nombre desde Acomodar (GUARDAR COMO PREDIO…) y elegido en Estilo y armado de otra fiesta.
  - **Tabla aparte `predios` (v74)**, de todas las fiestas. **Borrar le pone `borrado_at`: la fila no se saca** (no
    va en `_tablasAReconciliar`). Las reglas, en `PrediosDelSalon`; el repositorio que guarda lo usa solo la
    pantalla del plano (`test/solo_modo_jefe_test.dart`), y quien lee entra por `leerPrediosProvider`.
  - **La fiesta se lleva una copia** con `clave: 'predio@<id>'` (`ArmarAMedida.prefijoPredio`): sin claves nuevas en
    el JSON. `_esAMedida` acepta el prefijo, y "Volver al armado original" vuelve al predio como está hoy
    (`EditarArmado.original(a, predios:)`).
  - Las medidas del predio pasan a Medidas al elegirlo (`aplicarEleccionAlPlano(playon:)`); la distancia entre mesas
    es de cada fiesta.

**La mesa reservada** (6.5.0, sin publicar; `docs/CONTEXTO_v6.5.0_2026-11-09.md`, etapa 8). El jefe le da una mesa a quien no es alumno
(los profes: se la regala la empresa, sin contrato ni pago). **Es una mesa libre que dice para quién es**, y va entera en el motivo de la
mesa libre: `Reservada para Profes: GARCÍA, ANA; LÓPEZ, LUIS` (`ReservaDeMesa`, `plano/modelo/reserva_de_mesa.dart`).
- **Sin claves nuevas en el plano de la fiesta:** una PC con una versión anterior la ve como una libre con su motivo.
- **Tiene que empezar con "Reservada para".** Una libre con otro motivo ("Columna") no es una reserva: no se usa y sigue tachada.
  **La coma no separa los nombres** ("GARCÍA, ANA"): separan el punto y coma y el renglón.
- "Dejar libre" pregunta **No se usa · Es para alguien** (`reserva_de_mesa_dialog.dart`), y una libre tiene "Para quién es"
  (`CambiosDeMesa.cambiarMotivoDeLibre`). Todo por `_cambiarConfig`: en modo jefe.
- **En la pantalla, debajo de la mesa van los nombres** en un renglón ("GARCÍA +3", `rotuloEnPantalla`) y la lista se despliega al tocarla;
  **en el papel, "PROFES"** sin la tachadura, con la lista al pie de su hoja (`InfoMesa.rotuloDeReservada` y `nombreDeReservada`).
- Para el sorteo es una libre más: no se la da a nadie.

**En la pantalla del plano no se usa el SnackBar.** Lo que pasó se dice con `AvisoDelPlano`, al lado de los
botones del pie: el SnackBar los tapaba varios segundos después de cada cambio. Un error se dice en palabras, sin
el texto de la excepción.

**El detalle del plano depende de cuánto se ve la mesa, con el zoom** (6.3.0). El zoom agranda el dibujo por fuera, así que el pintor
no se entera solo: `PlanoEventoCuerpo` le pasa `VistaPlano.zoom` con `NivelDetalle.zoomQueCuenta`, que cambia solo al cruzar un
umbral (si no, se vuelve a pintar el salón en cada cuadro). Sin esto, en un salón con el playón entero el apellido no salía nunca.

**Una muestra sale por el camino real, sin recortar el salón**: recortada, enseñó apellidos que el papel no traía. Lo visual se
termina de probar en `tool/plano_prueba.dart`, con el mouse: ahí aparecieron cuatro errores con todos los tests en verde.

**En papel:**
- **la letra de los apellidos sigue a la mesa, pero si hay lugar a lo alto y a lo ancho va con la mínima** (`tamApellido`), y lo de
  debajo de la última fila tiene su lugar en el recorte (`lugarDebajo`). **En un PDF el espaciado de letras queda puesto**: `_escribir`
  lo pone siempre, también en cero, o lo que sigue al nombre de un sector sale más ancho de lo medido y corrido de su mesa;
- **se recorta hasta la última fila de mesas** (`PlanoPapel.marco`). En una hoja con el borde del playón, un sector
  que queda entero más al fondo que las mesas (el Ingreso del salón vacío) no estira el recorte, y
  `PlanoPapel.textoAlFondo` lo dice ("…sigue 14 m más hacia el fondo, con el Ingreso"); si no, el papel llegaba al
  fondo y las mesas salían sin apellido. En el Canva entran todos los sectores;
- el salón vacío guardado con mesas se llama "A medida del playón" (`ArmarAMedida.conNombreSegunMesas`, al guardar):
  el nombre sale en el papel y en SORTEO. La pantalla compara lo guardado con `EditarArmado.comoSeGuarda`, no con lo
  que se ve;
- cada estilo lleva sus colores a la hoja (`TemaPlano.papel` y `papelNumero`): es una cuenta sobre el color de
  pantalla, no una lista a mano;
- **los números de Gala van en Outfit**: las cifras de su serif son de estilo antiguo, un 1 se lee como una I, y el
  PDF no sabe pedir las alineadas.

**Cómo se prueba una pantalla entera.** `test/plano_evento_screen_test.dart` monta `PlanoEventoScreen` de verdad,
con reemplazos en memoria puestos por los mismos providers que usa la app. Es el modelo para otra pantalla que lea
con Riverpod. Para eso `subirYa` tiene un provider delante (`subidaInmediataProvider`, en `subir_ya.dart`).
`detalle_evento_masivo_screen.dart` no se puede montar así (son casi 10.000 líneas): lo que decide está afuera, en
servicios y diálogos con sus tests.

**Las muestras.** `tool/*_muestra_test.dart` sacan imágenes y PDF con datos inventados; todos aceptan
`--dart-define=salida=<carpeta>`. La carpeta `build/` no va a git: sirve para dejarlas donde el usuario las abra.
- **Una muestra con un menú abierto necesita una ventana alta.** Si el menú no entra debajo de su botón, Flutter
  lo corre para arriba y tapa la barra: la imagen muestra algo que en la app no pasa. `barra_fiesta_muestra_test.dart`
  falla si el menú no cuelga debajo.
- **Un HTML con muchas imágenes no se ve en el panel de la app** (ni con las imágenes adentro, por el tope de
  512 KB, ni al lado): se le abre al usuario en el navegador de la PC. Una imagen suelta sí la ve en el chat.

## El tótem

**La lista de la puerta es por evento**, y el tótem no distingue particular de masivo: lo que cambia es cómo se
carga.
- **Particulares:** a mano o por CSV, con DNI.
- **Masivos (fiestas de alumnos):** desde los alumnos (`lista_puerta.dart`). Lleva cada alumno activo y sus
  acompañantes con nombre, con la mesa del sorteo. Los ids son fijos por alumno y lugar (`idInvitadoPuerta`).

**La puerta sigue al sorteo** (v6.0.0, pedido del usuario el 13-oct-2026). El sorteo guarda la mesa en
`contratos_alumnos`; Recepción y el tótem leen `invitados`. `PuertaAlDia` (`recepcion/services/puerta_al_dia.dart`)
las pone de acuerdo sola:
- **La fiesta está en la lista de la puerta solo mientras algún alumno activo tenga mesa.** Al sortear, restaurar o
  cambiar una familia de mesa se arma o se corrige; **al deshacer el sorteo entero se vacía**. Antes de sortear no
  hay nadie.
- **Armar o vaciar la lista entera (`trasElSalon`) solo lo llaman las dos pantallas del salón**, que son del jefe y
  antes de guardar miran la nube. Una PC atrasada nunca vacía la lista: `planListaPuerta` con `soloDe` (una baja,
  un nombre, un alumno nuevo: `trasLosAlumnos`) no hace nada si en esa PC nadie tiene mesa.
- **Un guardado nuevo de mesas tiene que llamar a `trasElSalon`, antes de subir.** `test/puerta_sigue_al_salon_test.dart`
  lee las dos pantallas y falla si aparece uno que no.
- Solo se escriben y se sacan las filas que salieron de los alumnos. Lo cargado a mano en esa lista no se toca.
  El ingreso de quien se queda no se toca; el de quien se saca se va con la fila, y el aviso de Deshacer lo dice
  antes con el número.
- Un alumno eliminado se lleva sus filas en ese momento (`trasEliminar`): después ya no hay de dónde sacar sus ids.
- MÁS → "Pasar a la lista de la puerta" quedó para ponerla al día a mano. `kListaPuertaHabilitada` vuelve a
  trabarlo todo en un solo lugar.

**La lista de la puerta, cerrada a los anónimos** (v6.0.0, sección 8; detalle en "La sección 8" del CONTEXTO).
Quien no tiene usuario (la ventana del tótem, el tótem por el navegador, la página del QR y `?buscar`) **no lee ni
cambia `invitados` ni anota en `accesos`**: va por las funciones de
`supabase/migrations/20261016120000_puerta_funciones.sql`.
- **El tótem** lee `totem_lista` con la clave del tótem (`ListaDelTotem`, cada 20 s, y al instante por el canal). La
  clave (`ClaveTotem`, tabla `claves_totem`) la pide con usuario la ventana principal y se la da al tótem por el
  puente (`clave_totem`); en la web viene en el link. **Sin internet o sin clave, sigue con lo de la PC.**
- **La página del QR** busca desde 3 letras (`puerta_buscar`, en un masivo nadie) y el DNI lo compara la nube
  (`puerta_checkin`). Quien no tiene DNI cargado se anota en la recepción.
- **Con los permisos cerrados, un anónimo que lee la tabla recibe una lista vacía, sin error**, y el tótem sacaría a
  todos. Nada nuevo sin usuario puede leer `invitados` ni escuchar su Realtime: `test/puerta_cerrada_test.dart`
  lee esos archivos y compara el SQL con lo que llama la app.
- **Lo que va por el canal `totem_<evento>` sale sin DNI ni intentos** (`Invitado.sinDatosPrivados`, en
  `InvitadosRepository._emitir`; `paraAviso` en la página del QR). El canal sigue abierto a quien sepa el número
  del evento: [docs/pendientes/canal-totem-abierto.md](docs/pendientes/canal-totem-abierto.md).
- **Los dos SQL:** las funciones, antes de instalar (solo agregan); `20261016130000_puerta_cerrar_permisos.sql`,
  **último**, con todas las PCs y la web en la 6.0.0: si no, el tótem viejo queda sin nadie en la lista. **Los dos
  corridos** (15-oct, el de cerrar a las 22:53, con la web nueva y antes de instalar la oficina: lo eligió el usuario).

**Recepción distingue un evento particular de uno masivo** (v6.0.0, el objetivo del usuario desde el 14-oct-2026; se
dice "evento masivo", no "fiesta de alumnos"). Lo decide `PuertaDelEvento` (`recepcion/services/puerta_del_evento.dart`);
el panel es `PanelPuerta` (`recepcion/widgets/panel_puerta.dart`).
- **Un particular** es su lista de la puerta tal cual: nombre, DNI y mesa.
- **Un masivo sale de los alumnos de la base de la PC, no de la lista de la puerta**: así se ven con lo cargado en el
  momento, antes y después del sorteo, menos los de baja. De la lista se toma solo quién entró, por el id fijo
  (`filasPuertaDesdeAlumnos`, `idInvitadoPuerta`). Sin sortear, un aviso y sin mesa ni sillas; las sillas debajo de
  la mesa salen de `SalonMesas.repartoSillas` con `RepartoDeSillas.vigente`, como en la planilla.
- **Antes del sorteo una persona no tiene fila**: `ingresarDesdeLaPuerta` la crea al ingresarla. **Lo que sube no
  lleva la mesa**: una PC atrasada no puede pisar una mesa del sorteo en la nube. La mesa de la lista la pone solo el
  salón (`trasElSalon`).
- **Subir ya (`_subirYa`) sube lo que dice la cola, no un `update` suelto**, y saca la entrada con `markCompleted`.
  Antes marcar o deshacer un ingreso mandaba un `update` y borraba la entrada igual: una fila recién creada que no
  estaba en la nube perdía su alta y no llegaba nunca.
- El panel usa Outfit (`GoogleFonts.outfit`, que viene con la app): con Oswald, que se baja de internet, un test con
  `allowRuntimeFetching = false` falla. Se prueba entero con `test/helpers/puerta_en_memoria.dart`.

**Acompañantes y música se cargan con un Excel por institución** (v6.0.0): PLANILLAS ▾ → "Acompañantes y música",
solo en modo jefe. Lo completa un delegado; ver "Qué pasó el 13-oct" del CONTEXTO de la versión.
- Lo que decide está en `eventos/services/planilla_delegado.dart`, sin pantalla ni base: `armar`, `leer` y
  `comparar`. **`comparar` no escribe:** es el simulacro que la ventana muestra antes de guardar.
- **Del alumno se escriben solo `nombres_acompanantes`, `cantidad_acompanantes` y `musica_elegida`**, por
  `cargarAcompanantesYMusica`, que rechaza cualquier otra clave. Un Excel no cambia un nombre ni una división.
- **Una institución no pisa a otra:** el archivo lleva el id de su fiesta y un código por alumno (el principio de
  su id). El alumno se busca por el principio del código, no por el código entero.
- **La coma no separa acompañantes** (los nombres son "APELLIDO, NOMBRE"), y un casillero vacío nunca borra.
- El Excel sale protegido (`planilla_delegado_bloqueo.dart`): el paquete `excel` no sabe, así que se escribe
  después sobre el XML. **Es una ayuda, no la garantía**: Google Sheets puede no respetarlo. Si se toca cómo se
  arma el archivo, abrirlo con el Excel de verdad antes de darlo por bueno.
- `tool/simulacro_acompanantes_musica_test.dart` lo prueba entero sobre una copia de la base real.

**Recepción y el tótem nuevos van en la 6.0.0**, por partes (decisión del 13-oct-2026; antes eran "para diciembre").
Están diseñados y aprobados con maquetas: son los seis pendientes de "Tótem y Recepción" en
`docs/pendientes/PENDIENTES.md`. El orden está en `docs/CONTEXTO_v6.0.0_2026-10-11.md`.

**El retiro de entradas** (v72, `retiro_entradas_screen.dart`) es otra cosa: la entrega de entradas y pulseras en la
oficina, antes de la fiesta. Se guarda en `entradas_retiro` y no toca `invitados`.
- **Solo la mesa del contrato trae sus 8 entradas sin cargo** (6.3.1, regla del usuario del 4-nov). La mesa adicional y las sillas
  extra pagan el lugar, no la entrada: esas se compran aparte, **al 50 %** de su valor, y no se entregan en el retiro
  (`EntradasDeAlumno.conDescuento`; desde la 6.9.2, lo agregado después del sorteo va en `sinDescuento`). El precio de la entrada no va fijo: lo pone el jefe en PRECIOS. Cobrarlas es la venta de
  entradas de la 6.9.0 (`lib/features/entradas/`, ver "La 6.9.0"). Detalle: `docs/CONTEXTO_v6.3.1_2026-11-04.md`.

**Los que se sientan en una mesa reservada** (los profes; 6.5.0, sin publicar; etapa 9 del CONTEXTO de la 6.5.0) **aparecen en Recepción
y el tótem los saluda con su mesa, como a un alumno.**
- **Salen del plano** (`reservadosDeLaPuerta`, `recepcion/services/reservados_de_la_puerta.dart`): uno por nombre de cada mesa
  reservada. **Una reserva sin nombres no pone a nadie en la puerta.**
- **Su fila tiene un id fijo** (`idInvitadoReserva`: la fiesta, la mesa y el nombre) **y se crea al marcar el ingreso**, como la de un
  alumno antes del sorteo: `PuertaAlDia` no los arma ni los limpia. Corregir una letra del nombre es otra persona.
- **Un grupo por mesa** en `PuertaDelEvento.masivo(reservados:)`, con `GrupoPuerta.reservadaPara` ("PROFES", la distinción). **Sin
  `contratoId`: ni sillas de la noche ni nada de cobros.** Quien arme algo para "la familia" tiene que aguantar un grupo sin contrato.
- En la ficha del tótem, `PersonaFicha.grupo` (clave `g`); los de una mesa comparten `familia` y se saludan juntos. `armarFichaTotem`
  los lee con `leerReservados`. El tótem de la web no tiene ficha: ahí van sin mesa.

**Las sillas de la noche** (6.4.0, en la rama; `docs/CONTEXTO_v6.4.0_2026-11-06.md`). La noche de la fiesta, la familia paga la silla en la
caja de la Encargada de barra, lleva el vale a la recepcionista, y Recepción suma la silla a esa familia de un masivo sorteado con el número
del vale (`SillaPuerta`, tabla `sillas_puerta`). La recepcionista se queda el papel.
- **Si la barra anula esa venta, la silla va en rojo** ("vale anulado en la barra: revisar", `ValesAnulados`, `valesAnuladosDelEventoProvider`
  por `barraDelJefeProvider`) y no se saca sola: la recepcionista la quita con motivo. Depende de que la notebook de la puerta tenga lo de la
  barra (con internet, en segundos). Un vale anulado no sirve para sumar.
- **Un solo candado para la PC y los celulares** (`ResolvedorDePedidos`, `central/resolvedor_de_pedidos.dart`): todo lo que se pide en la
  puerta de un evento pasa por esa fila, de a uno, y `decidirSilla` decide con la base del momento. La PC la usa aunque la central esté
  apagada (`CentralDeLaPuerta.resolverDeEstaPc`). **Un camino nuevo que sume o quite sillas pasa por ahí**, no escribe el repositorio al lado.
- **El tope es 2 extra por mesa, contando las del contrato y las sumadas** (`SillasDeLaFamilia`, `services/sillas_de_la_puerta.dart`). Las
  sumadas **no entran en `SalonMesas.sillasExtra` ni en `RepartoDeSillas`**: el sorteo, la planilla, lo pagado, el retiro de entradas y el
  plano no las conocen (`test/sillas_puerta_no_toca_test.dart`).
- **El vale se compara normalizado** (`valeNormalizado`: "2 0017" → "2-17"): cada caja de la barra numera desde 1, así que va la caja.
- **`sillas_puerta` está en `tablasDeLaPuerta`**: sin su SQL en la nube, "Lista para trabajar sin internet" no queda lista.
- **En la oficina, con la fiesta ya sorteada, no se suman sillas extra al contrato** (`puedeSumarSillasAlContrato`; segunda llave
  `sillasExtraTrabadas` al guardar en Editar alumno); en modo jefe sí. Lo eligió el usuario el 6-nov: por fiesta sorteada, no por fecha.
- **La silla suelta** (6.5.0): no va a una mesa ni cuenta para el tope. **Es una fila de `sillas_puerta` con la mesa en 0**
  (`SillaPuerta.mesaSuelta`, `esSuelta`), sin columnas nuevas: ningún armado numera una mesa 0. La barra la vende como "Silla suelta"
  (`esSillaSuelta`), una por vale; la puerta la anota con SILLA SUELTA, por el mismo candado (`DatosSilla.suelta`). Una PC con la 6.4.0
  la muestra "fuera de sus mesas: revisar".

**Escondido, el tótem se pausa.** `KioskLauncher.close()` manda `pausar` antes de esconder la ventana: suelta
streams, canal y relectura. `launch`/`focus` mandan `reanudar`. Todo lo que se agregue al tótem y hable con la
nube tiene que cortarse en `_pausar()`.

**El modo kiosco** (v6.0.0, sección 6): KIOSCO en la barra del tótem pone su ventana en pantalla completa en el
monitor donde está; se sale con Esc, doble clic o SALIR DEL KIOSCO.
- **La ventana secundaria no tiene `window_manager`:** el kiosco es un canal nativo del runner de Windows
  (`windows/runner/kiosco.cpp`, `junior_eventos/kiosco`), puesto en cada ventana secundaria con
  `DesktopMultiWindowSetWindowCreatedCallback`.
- Lo que decide está en `totem/services/kiosco.dart` y `totem/widgets/capa_kiosco.dart`. **`_pausar()` sale del
  kiosco antes que nada:** una ventana escondida no puede quedar sin bordes (`test/kiosco_en_el_totem_test.dart`).
- En la web (`?totem`) el primer toque pide la pantalla completa del navegador (`KioscoNavegador`).
- **El código nativo se prueba con el arnés `tool/kiosco_prueba.dart`** (`flutter run -d windows -t
  tool/kiosco_prueba.dart`): abre el tótem de verdad con un evento inventado y sin abrir la base, así que sí se puede
  correr desde el working tree. Para manejarlo con capturas, el permiso es para `arguello_events.exe`. La barra del
  tótem se esconde a los 5 s y no recibe clics escondida: mover el mouse antes de tocarla.

**Con los datos ya bajados, Recepción y el tótem tienen que andar sin internet** (pedido del usuario el 24-sep y
otra vez el 13-oct-2026). Nada nuevo puede necesitar la nube para marcar un ingreso o saludar: lo que el tótem
muestra llega por el puente o está guardado en la PC. Una PC completa anda (sección 5, 14-oct); varios puestos, por
la notebook central (sección 7, abajo). Lo que cuida cada parte: `docs/pendientes/modo-local-sin-internet.md`.
- **El tótem que abre sin poder leer la nube le pide a la PC quién ya entró** (`lista_totem`, `ListaDeLaPc`,
  `IngresosTotem.leyoDeLaPc`): en silencio, solo hasta que lea la nube, y lo que esta PC no subió se cuida como lo
  avisado por el puente.
- **La foto del tótem se guarda en la PC** (`FotoGuardada`, en `Documentos\Junior Eventos\fotos_totem`). En el
  escritorio, la foto del evento sale de `fotoDelEvento(cfg)`, nunca de `NetworkImage`.
  - **El fondo de "Tu fondo" va en otra carpeta** (`fondos_totem`, `FotosDelTotem.fondosEnLaPc`). Cada carpeta deja
    una imagen por evento: en la misma, guardar el fondo borraba la foto del círculo.
- **Sin internet y con la sesión vencida, entra** (`sesionParaEntrar`, `test/sesion_sin_internet_test.dart`, con la
  librería de Supabase de verdad). Si la PC recuerda el rol, la nube se espera 3 s (`kEsperaDelRolRecordado`).
- **"Lista para trabajar sin internet"**, la línea de Recepción: lo que dice es `EstadoSinInternet` y cuándo se pone
  al día, `PuestaAlDiaPuerta`. Al abrir el evento con internet baja la lista entera (`bajarListaDelEvento`:
  `getByEvento` solo baja si la PC no tiene ninguna fila) y, en un masivo, `SyncEngine.tablasDeLaPuerta`. **Un dato
  nuevo que la puerta necesite sin internet tiene que entrar en esa puesta al día.**

**Los celulares de la puerta van por una notebook central** (v6.0.0, sección 7, 15-oct). Los puestos son celulares y
llevan router propio: la notebook del salón (la de la tele) sirve la página del celular y marca en su base todo lo
que le piden por el wifi, con o sin internet. Recepción → CELULARES ("Sumar un celular") muestra el QR.
- Todo en `lib/features/recepcion/central/`. **`CentralPuerta`** es el servidor (`dart:io`, WebSocket en `/vivo`,
  puertos 8787 a 8796); **`decidirPedido`** decide cada pedido con la base de ese momento, de a uno; marca por
  `InvitadosRepository`, así la cola de subida y el aviso al tótem son los de siempre. Un ingreso que llega más de un
  minuto tarde va con `saludar: false` (`marcarIngreso` e `ingresarDesdeLaPuerta` lo aceptan).
- **`CentralDeLaPuerta` escucha con `ref.container.listen`, no con `ref.listen`**: Riverpod 3 pausa lo que escucha
  un provider que nadie mira, y la central se quedaba sin lista al salir de Recepción.
- **Quién marcó se anota antes de marcar** (`MarcasDeLaNoche`, solo en memoria): la base avisa el cambio y la lista
  nueva sale enseguida; si se anotaba después, el otro celular no veía el nombre.
- **El celular** (`ClienteCentral`, `PantallaPuesto`) usa el mismo `PanelPuerta` que la PC: el panel marca por
  `AccionesPuerta` (`providers/acciones_puerta_provider.dart`), que en la PC es la base y en el celular la central.
  Lo que no puede hacer el celular (eliminar, la línea "Lista para trabajar sin internet") lo dice `AccionesPuerta`.
- **La página del celular es otra entrada**: `lib/puesto_main.dart`, armada con `flutter build web -t
  lib/puesto_main.dart --no-web-resources-cdn` (sin CDN: en el salón no hay internet). La arma
  `installer\build_installer.ps1` y el instalador la deja en `{app}\puesto`, con la regla del cortafuegos
  (`test/instalador_puesto_test.dart` lee los dos archivos).
- **Sin CDN no alcanza: la app tiene que traer su Roboto** (v6.2.1). Si no hay una familia `Roboto` en `pubspec.yaml`,
  Flutter web la baja de `fonts.gstatic.com` al arrancar y no dibuja nada hasta tenerla: sin internet, el celular veía
  la página en blanco (ensayo del 23-oct). `test/puesto_sin_internet_test.dart`. Para probar una página web sin
  internet: Edge sin ventana con `--host-resolver-rules` (ver el CONTEXTO de la 6.2.1).
- **En la web de un celular, `TextField` suelta el teclado al apoyar el dedo afuera y eso se come el toque.** El
  buscador de `PanelPuerta` lo suelta al levantarlo (`onTapUpOutside`, solo en la web).
- **El chat de la puerta** (6.5.0, `lib/features/recepcion/chat/`): **vive solo en la memoria de la notebook** (`ChatDeLaNoche`), sin
  tabla ni nube, y se elige a quién (Todos o una recepcionista). **Quién lo mandó lo dice la conexión, no el mensaje**, y cada uno llega
  solo a quien le toca. La lista de puestos se manda al que llega y a los demás solo si cambió: antes salía con cada latido, cada
  5 s. **Un `Badge` va adentro del `IconButton`**: encima, se comía el toque.
- **Las pruebas escuchan solo en esta PC** (`escuchaCentralProvider` en `loopbackIPv4`): en todas las conexiones,
  Windows abre el cartel del cortafuegos. Para mirar el celular en un navegador: `tool/central_prueba_test.dart`
  (central con un evento inventado); para probar con un celular de verdad: `tool/central_puerta_prueba.dart`
  (`flutter run -d windows`, Recepción en memoria, sin abrir la base). Cortar una prueba larga de Flutter deja el
  `flutter_tester` con el puerto tomado: cerrarlo a mano.

**A quién saluda el tótem no lo decide la pantalla** (v6.0.0). `IngresosTotem`
(`totem/services/bienvenidas_totem.dart`) lleva la lista, la cola de bienvenidas y si se viene pudiendo leer la
nube; `totem_display.dart` solo le cuenta lo que pasó (`leyo`, `noPudoLeer`, `aviso`, `baja`, `vaciar`).
- La primera lectura va en silencio, y también la primera después de un corte de más de un minuto: los que
  entraron mientras tanto van a la lista sin bienvenida atrasada. Un corte más corto no se come ningún saludo.
- **Lo que avisó esta PC por el puente no lo deshace la nube.** Sin internet el ingreso llega al tótem por el
  puente pero sube después; al volver, el tótem leía primero, lo sacaba de la lista y, al subir, lo saludaba de
  nuevo.
- Se da por conectado cuando leyó, no al intentarlo: si no, la espera entre reintentos vuelve siempre a 2 s.
- El aviso de que no hay internet va en la barra del operador (`AvisoSinInternet`), no a la vista del salón.
- `TotemLocal` (el tótem de Recepción y del asesor) usa lo mismo, alimentado desde la base de la PC.

**El tótem distingue particular de masivo por la ficha del evento** (v6.0.0, sección 2). La lista de la puerta solo
tiene nombre y mesa; quién es alumno, con quién viene, sus sillas y su música están en los alumnos, en la base de la
PC. `FichaTotem` (`totem/services/ficha_totem.dart`) se arma con lo mismo que ve Recepción (`PuertaDelEvento`).
- **La pide el tótem; la ventana principal contesta** (`PuenteFichaTotem`, método `ficha_totem`, con el manejador
  que se registra en `AuthWrapper`). Lo que se le manda a una ventana que recién nace lo traga el manejador
  provisorio de `main.dart` sin error: por eso no se empuja. Se pide al abrir, al reanudar, al cambiar de evento,
  cada 60 s y cuando llega alguien que la ficha no tiene. Sale de la PC: anda sin internet.
- **La web (`?totem`) no tiene ficha**: saluda con la fila y sigue con el QR (`hayQrEnElTotem`).
- **La familia se saluda junta y la cola se acorta**, en `IngresosTotem`: `siguiente` junta a los de la misma
  familia, el que llega con su familia en pantalla se suma a la tarjeta, y `finDeBienvenida` da 7 s sin cola, 3 s
  con cola y 3 s más al que se suma. La pantalla solo reprograma el temporizador (`_programarFin`).
- Lo que dice la tarjeta lo decide `ContenidoBienvenida`; la tarjeta y la portada son widgets aparte
  (`TarjetaBienvenida`, `PortadaTotem`), con tests y muestras. **Su letra es Outfit regular o negrita**, la que viene
  con la app: con Oswald un test con `allowRuntimeFetching = false` falla, y sin internet no está.
- **Si la ficha conoce a la persona, la ficha manda**, también cuando dice que no tiene mesa: la fila puede traer
  la mesa de un sorteo que se deshizo. En el salón nunca se dice "sin mesa".
- La música se prende o apaga en Personalizar (`totem_config.mostrar_musica`; vacía = prendida). **Guardar
  Personalizar necesita la columna en la nube**: `test/totem_config_test.dart` compara `toJson` con el SQL.

**Cuatro apariencias: Neón, Cristal, Póster y Gala** (v6.0.0, sección 3a; diseño en
`docs/pendientes/totem-apariencias.md`). Todo en `lib/features/totem/estilos/`.
- **La apariencia:** la elegida en Personalizar (`totem_config.estilo`) o, si nadie eligió, Neón en un masivo y
  Cristal en un particular (`estiloDelTotem`). Una clave vacía o desconocida va a la del tipo: nunca una pantalla rota.
- **La pantalla es una escena** (`EscenaTotem`): la espera a pantalla completa o una llegada, sobre su fondo animado.
  Cada apariencia es una `EscenaEstilo` (`escena_neon.dart`, …). Todo se mide en `u`, un 27avo del ancho de una
  pantalla vertical, así se ve igual en la tele y en chico. Lo que no entra se achica entero (`Centrado`).
- **Los fondos son shaders** (`shaders/totem_*.frag`, declarados en `pubspec.yaml`). `FondoTotem` los carga una vez
  y, si una PC no puede, pinta un degradé del color. **Cada shader usa todos sus uniformes**: uno sin usar lo saca
  el compilador y se corren las posiciones de `setFloat`. En Neón la grilla calcula su ancho en vez de `fwidth`.
  `flutter test` los compila, así que los tests y las muestras los dibujan de verdad.
- **Las letras van dentro de la app** (`fuentes_totem.dart`, familias `Totem*` en `pubspec.yaml`): Tilt Neon,
  Neonderthaw, Cormorant Garamond y Oswald. Sin `google_fonts` en el tótem. **En Gala se piden las cifras
  alineadas** (`FontFeature.liningFigures()`): las de Cormorant son antiguas y "12" se leía "I2".
- **En Neón lo que se lee va arriba del horizonte del fondo** (el 67 % de arriba) y el QR va sobre el piso: sobre la
  línea brillante no se lee.
- **`ReproductorBienvenidas`** pone los tiempos de la cola (la tarjeta en pantalla, cuándo se va, la siguiente).
  Mientras una tarjeta se va, su temporizador es el de la salida: **no se lo cancela** al llegar alguien, o la
  tarjeta queda trabada.
- Sin "YA LLEGARON" en el salón. Cuántos llegaron va en la barra del operador.
- En la ventana del escritorio, si nadie eligió apariencia, la pantalla queda en negro hasta que llega la ficha (no
  se sabe si es masivo); a los 3 s se sigue sin ella.
- **Personalizar tótem** (`totem_config_sheet.dart`, sección 3b) se dibuja con las mismas escenas, así que no puede
  mentir:
  - cuatro tarjetas (`TarjetaApariencia`, quietas) y la vista grande animada, con "Ver una llegada"
    (`LlegadaDeEjemplo`, armada con `ContenidoBienvenida.armar`);
  - en la PC es ventana al centro y si no, hoja a pantalla completa. El corte está en `CortesPantalla`
    (`common/utils/cortes_pantalla.dart`): 600 y 1.024 px, el mismo de la pantalla de Recepción;
  - una foto recién elegida va por `EscenaTotem.foto`, antes de subirla;
  - **si no se toca una tarjeta, `estilo` se guarda como estaba**, porque la config se arma campo por campo;
  - se prueba entera con `test/helpers/personalizar_en_memoria.dart`, y `PersonalizarTotem.elegirFoto` reemplaza al
    selector de archivos.

**"Tu fondo", la quinta apariencia** (v6.2.0; todo en `docs/PLAN_TU_FONDO_2026-10-23.md`). Una imagen propia es el fondo, y de ella salen la animación, los efectos, los
colores y las letras.
- **La animación de la imagen** (`AnimacionFondo`: quieta, acercarse, recorrer, flotar, respirar, ondular) **y los
  efectos** (`EfectoFondo`: van encima y se combinan) **son dos cosas distintas**: así lo pidió el usuario. Todo en
  `estilos/tu_fondo.dart`.
- **Cada imagen trae su receta** (`LecturaDelFondo.receta`, `services/lectura_del_fondo.dart`): se lee una vez en
  Personalizar y **se guarda entera con la config** (11 columnas `fondo_*`), así la PC y la web muestran lo mismo.
  "Automático · según la imagen" viene prendido; tocar algo lo apaga.
- **`EstiloTotem.deLaCasa` son las cuatro de antes**: `FondoTotem` solo pinta esas. "Tu fondo" lo pinta `FondoPropio`
  con `shaders/totem_tu_fondo.frag`, que lee la imagen (`setImageSampler`).
- **"Tu fondo" sin imagen no cuenta** (`EstiloTotem.elegida`); si la imagen no está ni baja, va
  `EscenaTotem.respaldo` (la del tipo). Sin shader, la imagen quieta (`PintorFondoQuieto`, igual al shader sin
  animación).
- **`AnimacionFondo.index` es el número que recibe el shader:** una animación nueva va al final.
- **Personalizar guarda lo del fondo entero** (`TotemConfig.conFondoDe`): la config se arma campo por campo.
- Arnés sin base ni nube: `tool/tu_fondo_prueba.dart` (Windows o web). Muestras: `tool/totem_muestra_test.dart`,
  grupo "Tu fondo".

**La foto y las frases de la espera** (v6.2.1; `docs/CONTEXTO_v6.2.1_2026-10-23.md`). En Personalizar la foto se saca
(`mostrarFoto`), cambia de forma (`FormaFoto`, nueve, con "tal cual" para un logo sin fondo) y de tamaño (50 a 300 %);
las frases, de tamaño (50 a 200 %); y las dos se mueven **juntas** (`ubicacionX`/`ubicacionY`), así la foto nunca
tapa las frases.
- **Las apariencias arman la foto con `fotoDeLaEspera` y las frases con `d.frases`**, y lo de la espera va en
  `Centrado(ubicacion: d.ubicacionDeLaEspera, child: d.bloque(...))`. Una apariencia nueva tiene que pasar por los
  tres: ahí se cuelgan las manijas de Personalizar (`alrededorDeLaFoto`, `alrededorDelTexto`, `alrededorDelBloque`).
- **`Escalado` agranda ocupando lo que mide** (`Transform.scale` no: lo de abajo se pisaría).
- Póster no usa forma, tamaños ni lugar: la foto es su fondo.

**El salón en el tótem** (antes "El plano en la llegada"; v6.0.0, sección 4). Cuando llega una familia de un masivo sorteado, la llegada va arriba
(a la izquierda en una tele horizontal) y abajo el salón con su mesa encendida y el camino desde el Ingreso.
**Desde el 5-nov, en la rama (sin publicar), cambió:** el salón se ve entero toda la espera y la llegada salta y se acomoda
en el cuadro (`CuadroDelSalon`, `EscenaTotem._conElSalon`); `_conPlano` ya no existe. Ver
`docs/CONTEXTO_TOTEM_SALON_Y_SILLAS_2026-11-05.md`. Lo de abajo sigue valiendo para la guía (`PlanoDeLaLlegada`, el camino).
- **Datos:** el armado viaja en la ficha (`FichaTotem.plano`). `armarFichaTotem` lo lee con `leerPlano`, y
  `TotemLocal` con `planoDelEventoProvider`.
- **Lo que decide**, sin pantalla:
  - `PlanoDeLaLlegada` arma la hoja, las mesas y **un solo ocupante, la familia**: uno por fila de la puerta da
    "conflicto";
  - `CaminoALaMesa` busca el paso (A* en una grilla de medio radio, sin pisar mesas con sus sillas, escenario,
    pasarela, barras, cajas ni baños), sale del sector "Ingreso" o de `armado.ingreso` y, sin paso, va recto.
    **Desde la 6.2.1 va en escuadra** (pedido del usuario: "línea recta y que doble"): solo a lo largo y a lo ancho,
    por el medio de los pasillos, con pocas vueltas, sin escalones y saliendo enseguida del cartel del Ingreso; el
    dibujo suaviza apenas la esquina y pone una flecha. No volver a las diagonales: se veía "como rayas".
    **Entre las sillas se pasa, la mesa no** (con las sillas, entre filas quedan 22 a 33 cm y por ahí camina la
    gente): si las sillas vuelven a ser pared, el camino rodea por afuera. Todo sale del plano (posiciones y radio):
    `tool/caminos_rodeo_test.dart` mide el rodeo de cada mesa en la Normal y en playones a 2 y 2,5 m.
- **Cómo se dibuja:**
  - la escena arma la guía **una vez por llegada** (`EscenaTotem.planosArmados`);
  - los temas salen de `temaPlanoDelTotem`, **guardados por apariencia y color**: `TemaPlano` no tiene `==` y uno
    nuevo por cuadro redibuja el salón.
- **Ojo con `withValues(alpha: x)`: fija la transparencia, no la multiplica.** Para aclarar un color que ya es
  transparente: `c.withValues(alpha: c.a * x)`.
- **Quien solo lee el plano entra por `leerPlanoDeLaFiestaProvider`**, no por `planosEventoRepositoryProvider`:
  `test/solo_modo_jefe_test.dart` vigila que el repositorio que guarda el salón lo usen solo la fiesta y el plano.

**Un aviso que no llega no quiere decir que la ventana murió.** `KioskLauncher` reintenta y, si igual no llega,
pregunta si la ventana sigue abierta: solo la olvida si ya no existe. Olvidarla de más dejaba a Recepción sin
avisarle al tótem toda la noche, y reabrirlo creaba una segunda ventana. Le habla a las ventanas por
`VentanasTotem`, que los tests reemplazan (`test/kiosk_launcher_test.dart`).

La Recepción de la web lee hasta 1000 invitados por evento (el "Max rows" de PostgREST). Ver
`docs/pendientes/invitados-mas-de-1000-en-web.md`. El tótem y la página del QR ya no: sus funciones devuelven un solo
JSON.

Hay dos tótems, y **lo visual se hace una sola vez**: los dos dibujan `EscenaTotem` con el mismo
`ReproductorBienvenidas` y `ContenidoBienvenida`.

- `totem_display.dart` — la pantalla del salón. Lee la nube por `totem_lista` con su clave y la ficha le llega por
  el puente. Es la que se usa en la ventana secundaria, en `?totem` y en la ruta `/totem_display`.
- `TotemLocal` (`totem/widgets/totem_local.dart`, sección 3c) — el tótem de esta PC. Lo usan la vista de Recepción
  (`VistaDelTotem`) y la pantalla del asesor. Lee lo mismo que la lista de Recepción, de la base de la PC
  (`invitadosStreamProvider` y `puertaDelEventoProvider` → `FichaTotem.desdePuerta`), así que anda sin internet y
  saluda con la mesa aunque la fila de la puerta no la tenga. Va con la clave del evento.
- **El panel viejo (`totem_panel.dart`, con sus modos y sus botones de ventana) ya no existe.** Recepción va
  según `CortesPantalla`: en la PC, la lista (60 %) y la vista lado a lado; en una tablet, pestañas RECEPCIÓN y
  TÓTEM; en el celular, la lista sola con la paleta arriba. Sobre la vista, un solo botón: la paleta.
  `test/recepcion_pantalla_test.dart` monta Recepción entera con `PuertaEnMemoria.recepcion`.

El tótem **muestra** un QR, no lo lee: no hay dependencia de cámara. El QR apunta
a `/lista?evento=<id>`, que abre el invitado en su celular. **Desde la 6.0.0, solo en
los particulares** (`hayQrEnElTotem`; en `TotemLocal`, según el tipo del evento). Al confirmar el
check-in, esa pantalla emite un broadcast (sin DNI) por el canal `totem_<eventoId>`, que es
el bus de baja latencia que evita esperar la replicación de Postgres.

Identidad visual por evento en la tabla `totem_config` (foto, título, subtítulo,
saludo, color). Sin fila, `TotemConfig.defaults()` devuelve los literales
históricos y la pantalla se ve como siempre.

## Trampas conocidas

- **No agregar columnas a `contratos_alumnos`: un dato nuevo del alumno va en una
  tabla aparte.** Esa fila se reescribe entera en tres lugares:
  - Editar alumno manda `toJson()` completo (`datosEdicionAlumno`);
  - `_pullByEvento` la rearma desde el modelo con INSERT OR REPLACE;
  - `_pullTable` la rearma con la lista de `_cleanForSqlite`.

  Una columna que falte en cualquiera de los tres se pisa o vuelve a su default en silencio. Así se perdía el perdón
  de mora. El patrón probado es el de `notas_operativas_contrato`: tabla propia, una fila por alumno con id fijo
  (`UuidUtils`), como `sillas_reparto` y `entradas_retiro` (v72). El usuario le tiene miedo a las migraciones con
  razón:
  - solo tablas nuevas, con `CREATE ... IF NOT EXISTS`;
  - copia antes de migrar (`LocalDatabase.copiaAntesDeMigrar`). Si ya hay una (`antes_de_v73.db`), saca otra con
    la fecha y la hora: reinstalar la versión vieja, seguir cobrando y volver a instalar dejaba la copia del primer
    día. **Esa copia es la última red, no el camino para volver atrás:** restaurarla deja afuera lo cobrado después;
  - probar sobre una copia de la base real (`tool/verificar_migracion_v73_test.dart` como modelo): compara tabla
    por tabla, prueba la vuelta a la versión anterior y exige que la base real quede con el mismo SHA-256. La app
    instalada tiene que estar cerrada, y se le pide al usuario: no se cierra desde acá;
  - **volver atrás es reinstalar la versión anterior sobre la misma base**: por eso una migración no puede cambiar
    nada de lo que la versión anterior lee.

- **Lo que se carga de a muchos no puede viajar con cada edición del alumno.** `datosEdicionAlumno` manda el
  número de mesa, los acompañantes y la música **solo si alguien los cambió a mano**. Editar alumno manda la ficha
  entera: una PC que todavía no bajó el sorteo o el Excel del delegado los mandaría vacíos al editar un teléfono, y
  los borraría en la nube y en las demás. Un dato nuevo que se cargue de a muchos tiene que entrar en esa regla.
  **La mora, igual** (6.1.0, `camposMoraDelAlumno`): editar a YACARE desde la PC del jefe habría vuelto a subir
  los $166.200 que en la nube ya estaban en 0.

- **La mora congelada (6.2.1): resta días, nunca cambia una fecha.** El jefe congela la mora de un alumno (el copo de
  nieve de la fila, solo modo jefe), por cuota o "Todas" (también las que se venzan). Se pidió para el que no pagó
  nada y viene a hacer un compromiso.
  - Las pausas (`PausaMora`: cuota o todas, `desde`, `hasta`) están en `features/eventos/services/mora_congelada.dart`.
    `MoraCuotaCalculator` resta los días quietos en `calcular` y `calcularDesglose` (`_diasQueCuentan`); un repaso a un
    cobro viejo no ve una pausa posterior. El tramo se cuenta desde el vencimiento efectivo, así que **un perdón (la
    eximición) no resucita** al congelar ni al recalcular (`test/mora_congelada_test.dart`).
  - **Mantener** cierra la pausa (lo congelado queda quieto para siempre); **Recalcular** la saca, pero solo en las
    cuotas que se deben: una cuota pagada mientras estaba congelada se cobró así y su pausa queda.
  - La cuenta lee un **registro en memoria** (`MoraCongelada.de(id)`), vacío por defecto: sin nada congelado todo da
    igual que antes. Se carga al abrir (`main.dart`), **antes de la revisión de la mora** (`revisarMora`) y cuando el
    sync baja filas. **No va en `ContratoAlumno`** (la trampa de las columnas de `contratos_alumnos`).
  - Tabla aparte **`mora_congelada` (v75)**, una fila por alumno con id fijo, que nunca se borra
    (`_tablasSinRevisarBorrados`). En la nube, sin CHECK, sin clave foránea y sin índice único.
  - **No congelar a nadie hasta que todas las PCs tengan la 6.2.1:** una PC más vieja cuenta la mora entera y, si
    cobra, deja la ficha sin congelar.
  - El aviso celeste ("Mora congelada desde dd/mm · C4, C5") es `AvisoMoraCongelada` y va en la grilla, el cobro y Mi
    Empresa → Cobro. La línea de la eximición dice "Sin mora hasta" (decía "Mora congelada hasta").
- **La baja temporal no toca la mora** (6.1.0; ver `docs/pendientes/mora-por-cuota.md`). Hasta la 6.0.0 la baja
  guardaba el día en `mora_fecha_referencia` y la mora quedaba cortada ahí, también después de reincorporar.
  - Ahora `fechaEfectivaMoraAr` usa siempre hoy, y la fecha se ignora: borrarla no cruza entre PCs, porque el pull
    conserva la de la PC si la nube la trae vacía.
  - Un reincorporado tiene la misma mora que uno que nunca estuvo de baja, y al reincorporar se revisa su ficha en
    el momento (`revisarMora(soloContratos:)`).
  - **Ojo: la revisión que corre al abrir el programa incluye a las bajas.** Solo
    `soloEventosMasivosActivos: true` las deja afuera.
- **Al bajar un contrato, el ajuste de la mora (`mora_tracked_ajuste`) lo manda la nube** (6.1.0, `contratoAlBajar`
  en `core/services/contrato_al_bajar.dart`).
  - Antes la PC se quedaba con el suyo si la nube traía 0: sacar un perdón o arreglar la nube a mano no le llegaba a
    las otras.
  - Las filas con cambios sin subir no llegan ahí (`pendingIds`).
  - Si se pierde un ajuste, queda escrito en `revision_mora.txt`.
  - La eximición, en cambio, sigue conservándose: hubo eximiciones que estaban solo en una PC.

- **Las tablas que se sincronizan no llevan CHECK nuevos en la nube.** El motor toma cualquier "violates" como un
  padre que falta: reencola el evento y la fila queda trabada para siempre. Los valores válidos los controla la
  app, y un test compara el SQL con lo que la app manda. (El SQL de la Fase 2 sí tiene CHECK en
  `sorteos_mesas.tipo`, en `entradas_retiro.estado` y en las cantidades: por eso no se les agrega un valor.)

- **Un cambio hecho mientras sube el anterior no se puede perder.** `SyncQueue.enqueue` no agrega una segunda
  entrada para un registro que ya está en la cola: reescribe la que hay. Si pasaba durante la subida, al terminar
  se borraba la entrada con el cambio nuevo adentro: la nube con el dato viejo, la PC con el nuevo y nada en la
  cola. Por eso `markCompleted(id, leidaCon:)` saca la entrada solo si sigue siendo la que se leyó. Estaba en la
  5.0.0; lo encontró una revisión, no un incidente.

- **Lo trabado en la cola se reintenta todo junto** (`entradasDeEstaPasada`, en `sync_engine.dart`). Antes el
  primer trabado sellaba la hora y los demás no entraban: uno que no podía subir —una tabla que todavía no existe
  en la nube— le sacaba el turno a un pago. **Por eso el SQL de la nube se corre antes de instalar** una versión
  con tablas nuevas.

- **Nada se borra de la base local salvo que alguien lo haya borrado a mano.**
  Un `DELETE` local solo es legítimo si viene con nombre y apellido —una lista
  explícita de ids que una persona eliminó— o si sale de comparar contra una
  foto **completa y contada** de la nube, del mismo alcance que se va a
  recorrer. Un lote incremental, una página que cortó en las 1000 filas de
  PostgREST, o una consulta que falló a medias: ninguna autoriza a borrar nada.

  Es la misma clase de trampa que la de `REPLICA IDENTITY` de acá abajo: parece
  gratis y rompe en silencio. El prune de `_pullTable` comparaba el delta
  incremental —las pocas líneas que alguien acababa de tocar en la otra PC—
  contra **todas** las filas locales de `presupuesto_servicios`, y borraba el
  resto. Como el monto del presupuesto no existe como columna, es la suma de sus
  líneas, los presupuestos aparecían en **$0**: sin excepción, sin log, y solo
  en la PC que más sincronizaba. La nube nunca se tocó —los `delete` a Supabase
  salen solo de la cola— y por eso el pull forzado devolvía todo.

  Hoy la decisión vive en `filasAPodar` (`sync_engine.dart`), con su test en
  `test/filas_a_podar_test.dart`. **Cualquier camino nuevo que borre tiene que
  pasar por ahí**, no reimplementar la comparación al lado.

- **Lo que se borra a mano en una PC tiene que llegar a la otra, y el pull no lo trae** (6.1.1). El pull baja lo
  nuevo y lo cambiado, nunca lo que dejó de existir. El 19-oct-2026 el jefe borró un pago de $60.000 de ARAUCARIA, VALERIA. La PC del operario, prendida y cobrando, se lo quedó: el aviso al instante (el pulso) se tiraba
  si la PC estaba ocupada, y la revisión de cada 10 minutos miraba solo seis tablas padre ("las hijas caen por
  cascada", que vale si se borra el padre, no una hija suelta). Al cobrarle, contó los dos pagos y le pisó el saldo
  a la nube ($176.100 en vez de $236.100). En la PC de la casa había además 23 renglones de presupuesto borrados.
  Ahora un borrado llega por cuatro caminos (`borrados_de_otra_pc.dart` dice cuál en `borrados_en_otra_pc.txt`):
  - **el aviso**, que ya no se tira con la PC ocupada: se reintenta a los 3 s;
  - **la cuenta de la red de seguridad, cada 5 minutos** (`_contarParaVerBorrados`; hasta la 6.3.2, cada 10 s): un
    `count` de pagos, alumnos y egresos; si en la nube hay menos que acá, se revisa esa tabla en el momento;
  - **al abrir un alumno** (`revisarPagosDelAlumno`, desde `getHistorialPagosAlumno` y antes de
    `recalcularProgresoContrato`): sus pagos contra la nube, una consulta con 3 s de tope y una vez cada 15 s por
    alumno; sin internet no hace nada;
  - **la revisión de cada 10 minutos y la del arranque**, que mira **todas las tablas que se borran a mano** y corre
    antes de la revisión de la mora. Lee lo de la PC y la cola **antes** que la nube: al revés, un cobro que subía en
    el medio se tomaba por borrado.

  Al sacar un pago se rehace la cuenta del alumno, solo si sus pagos quedaron iguales a los de la nube.
  **Una tabla nueva que se baje tiene que estar en `_tablasAReconciliar` o en `_tablasSinRevisarBorrados`, con el
  motivo**: `test/borrados_de_otra_pc_test.dart` falla si no, y también si aparece un borrado a mano de una tabla que
  no se revisa.

- **El `updated_at` de Supabase lo mantiene un trigger, no los repos.** Hay un
  `before insert or update` sobre cada tabla sincronizada que corre
  `public.update_updated_at_column()`. Estuvo aplicado a mano y sin versionar
  desde 2026 hasta que se versionó en
  `supabase/migrations/20260908120000_updated_at_trigger.sql` — leyendo solo el
  repo la conclusión razonable era que no existía, y eso ya mandó a un plan a
  "arreglar" algo que funcionaba. Si agregás una tabla al sync, **agregale el
  trigger**: sin él sus ediciones no cruzan nunca, porque el motor no rellena
  `updated_at` y varios repos tampoco.

- **El marcador del pull sale del servidor, no de la PC.** `marcaDeLoBajado`
  toma el `updated_at` más alto de lo que bajó. No volver a usar `DateTime.now()`
  para eso: se compara contra el reloj de Postgres, y la diferencia entre los
  dos relojes entra directo en el filtro.

- **`REPLICA IDENTITY` y los DELETE.** Cualquier suscripción de Realtime
  **filtrada por una columna** —sea `.stream().eq(...)` o un
  `PostgresChangeFilter`— **descarta los DELETE** si la tabla está en
  `REPLICA IDENTITY DEFAULT`: el payload del borrado lleva solo la primary key,
  el servidor no puede evaluar el filtro y tira el evento. Por eso `invitados`
  necesita `REPLICA IDENTITY FULL` (ver `supabase/migracion_totem_config.sql`).

  Vale la pena entender el orden en que pasó, porque es fácil repetirlo: el
  panel de Recepción funcionaba porque su `onPostgresChanges` **no tenía
  filtro**. Al agregarle el filtro por `evento_id` el 2026-09-02 —una
  optimización correcta y necesaria— quedó ciego a los borrados, igual que el
  tótem. Agregar un filtro a una suscripción es gratis en apariencia y rompe
  los DELETE en silencio. Si una lista filtrada no se actualiza al borrar,
  empezar por acá.
- **Un `async*` con `await for` no suelta nada al cancelarlo.** Sigue parado hasta el próximo evento del
  stream de adentro, y su `finally` corre recién ahí. `InvitadosRepository.watchByEvento` era así: al salir de
  Recepción, el canal de Realtime quedaba abierto hasta el próximo cambio del evento. Si un stream tiene que
  liberar un recurso al cancelarse, usar `StreamController` con `onCancel`.
- **Para decidir con lo pagado, leer los pagos, no los campos del contrato.** `saldo_deudor`,
  `mesa_extra_pagado` y `sillas_extra_pagado` son derivados y pueden no coincidir con los pagos. En sep-2026
  ARGUELLO, TOMAS daba $30.000 de base pagados según el contrato y no tenía ningún pago. Lo que manda es
  `grossHistoricoClaseCobro(pagos, clase)` (`cobro_abono_acumulado.dart`), lo mismo que usa el recálculo del saldo.
  El sorteo de la v5.0.0 decide así (`pago_para_sorteo.dart`). (ARGUELLO era un contrato de prueba que quedó; el
  usuario lo corrigió el 15-oct.)
- **La mora que ya se pagó no se puede volver a descontar** (regla del usuario: la mora de un mes pagada no se
  cobra más; la siguiente sí). Lo cuida el "ya usado" (`mora_cobrada_offset`): cuando un cobro salda toda la mora
  y da la eximición, cubre **todo** lo cobrado (`postCobroTrackedOffset(moraCobradaHistorialPreCobro:)`). En
  oct-2026 a 33 alumnos se les cobraba de menos (VIZCACHA, CAROLA: $1.100 en vez de $33.000), por tres caminos:
  - la revisión automática (`MoraTrackedRecovery.reconciliarTodos`) corregía en la PC pero **no subía** el "ya
    usado" ni la eximición, y solo corría con "Bajar": ahora sube todo y corre sola una vez por sesión
    (`SyncEngine.revisarMora`), con constancia en `revision_mora.txt`;
  - la mora pagada en dos veces dejaba afuera la primera parte;
  - anular un cobro dejaba su eximición.

  **El "ya usado" se queda solo con la mora de lo que se cierra** (6.3.2). Después de cualquier cobro, `historial − offset`
  (el crédito FIFO) tiene que ser exactamente la mora pagada por adelantado de cuotas que **siguen abiertas**. ULMO, CELIA pagó $130.900 de mora de las cuotas 2, 3 y 4 cerrando la 2 y la 3: el offset se quedaba con todo y los $32.900 de la 4
  se le volvían a pedir. Y al revés, mora pagada de a partes sobre una cuota que después se completaba sin mora se descontaba
  también de la siguiente. `postCobroTrackedOffset` ahora lee el desglose bruto (un `assert` frena si llega vacío);
  `test/mora_adelantada_cuota_abierta_test.dart`. Para comparar una regla vieja con la nueva sobre una copia, el repaso del
  historial acepta otra cuenta (`CuentaPostCobro cuenta`, que la app nunca pasa) y `tool/simulacro_mora_adelantada_test.dart`
  lo hace alumno por alumno, con grupos A (baja) y B (sube: lo decide el jefe), y cobro por cobro con `detalle=cambios`.
  **Los dos simulacros cargan la mora congelada** antes de repasar, como la app; sin eso los congelados salían mal.

  **La eximición se resuelve con `resolverExencion`:** la de un cobro anulado se va; la que vino de cobros la
  reemplaza la del último cobro; **la de un perdón (con ajuste de ficha, o que ningún cobro reproduce) no se toca**.
  `test/revision_mora_test.dart` cuida las tres cosas; `tool/simulacro_revision_mora_test.dart` muestra qué cambia
  con una copia de la base real.

  **A quien tiene un perdón, la revisión no le sube la mora** (6.5.0, `MoraTrackedRecovery.tienePerdon`). El repaso de los cobros usa
  las eximiciones que dieron los cobros, nunca la de un perdón: a una alumna (perdón con "sin mora hasta 30/09" permanente, la
  ventana le mostraba $0) le dejó $372.368 el 10-nov después de pagar sus cuotas. Si la cuenta se la subiría, la ficha
  queda y lo dice `revision_mora.txt`; bajarla, sí. Lo encontró la foto de la mora "después de 6.4.0".

  **La revisión no toca a quien ya terminó de pagar** (saldo 0). Su ficha la dejó el cobro, y el jefe la perdona en
  modo jefe como liquidación (queda en verde). El repaso de los cobros usa el saldo de hoy, y sin saldo da siempre
  $0: le borraba la mora a ESPINILLO, BRUNO (15-oct). No rehacerla con el saldo de cada cobro: los
  perdones de esos alumnos se anotaron con la cuenta vieja (ajuste 0) y se revivirían.
- **En una fila de un PDF, un hijo sin `flex` no tiene tope de ancho: el texto no baja de renglón y se sale de la hoja, sin error.** Así
  salía recortado el encabezado del recibo de los eventos particulares (10-nov-2026): la columna de la derecha, sin `pw.Expanded`, se
  estiraba con la frase "Este evento fue diseñado para …" y se llevaba afuera la etiqueta y la fecha. Lo que va al lado de otra cosa en un
  `pw.Row` y puede ser largo va en `pw.Expanded`. **Y un cuerpo entero metido en un solo `pw.Column` no se parte entre hojas:** con
  pocas filas deja el encabezado solo en la hoja 1, y si no entra en una hoja el paquete no termina nunca (su freno es un `assert`, que
  en la app instalada no corre). Las tablas van como hijas directas del `pw.MultiPage`. Para comprobar que nada se salga,
  `palabrasDelPdf` (`test/helpers/leer_pdf.dart`) dice dónde cae cada palabra; modelo: `test/recibo_particular_test.dart`.
- **En un PDF, una columna de renglones dentro de una celda de tabla puede perder el último, sin avisar.** El
  paquete arma cada fila dos veces y, en la segunda, le da a la celda como tope exactamente lo que mide; si la suma
  de los renglones lo pasa por un redondeo, deja el último "para la hoja siguiente" y no lo dibuja. Así no salía
  "PASTO · avisar" ni el último acompañante. Se arregla envolviendo el contenido de la celda en `AltoLibre`
  (`planilla_tema.dart`). La planilla del sorteo es la única tabla con `TableCellVerticalAlignment.full`.
- **Realtime no cubre todas las tablas.** Verificar con `pg_publication_tables`
  antes de suscribirse: varias tablas no están en la publicación
  `supabase_realtime`.
- **IDs malformados.** Supabase tira 22P02 con un UUID inválido. Los repos
  abortan si `eventoId.length != 36`; conviene mantener ese blindaje.
- **Branding inconsistente.** Los títulos de app dicen "Argüello Events" y la UI
  del tótem decía "Junior Eventos".
- **`flutter analyze` no corre en las sesiones remotas de Claude Code**: el
  contenedor no trae Flutter ni Dart. Hay que correrlo localmente.

## Archivos grandes

`detalle_evento_masivo_screen.dart` (~9900), `pdf_service.dart` (~8800),
`finanzas_view.dart` (~7600), `local_database.dart` (~3500 con todas las
migraciones), `plano_evento_cuerpo.dart` (~2200), `totem_display.dart` (~900).
Leer por tramos, no enteros.

## SQL

Las migraciones se versionan en `supabase/` y se corren a mano en el SQL Editor.
No hay CLI de Supabase configurado. Convención: cada sentencia riesgosa lleva su
`ROLLBACK` escrito arriba, comentado, y el archivo termina con las consultas de
verificación: los conteos de antes y después, que tienen que dar igual.

**Antes y después de cada versión, una foto de la mora** (`supabase/mora_fotos.sql`, tabla `mora_fotos` en la nube,
creada el 2-nov-2026 con la primera foto: 643 alumnos). Con cada actualización revivían moras cobradas o perdonadas y
no había con qué compararlas. Ahora: foto "antes de X.Y.Z" antes de correr los SQL e instalar; instalar las tres PCs
y abrirlas (la revisión de la mora corre al arrancar); foto "después de X.Y.Z"; y la comparación de la sección 3 lista
a quién le subió la mora, se le fue la eximición o el perdón, o se le descongeló. La sección 4 vuelve a un alumno a la
foto de antes. La app no conoce la tabla; se corre desde el SQL Editor o el MCP.

**Cada cambio a la mora de un alumno queda anotado en la nube** (`supabase/mora_cambios.sql`, tabla `mora_cambios` y
el trigger `contratos_alumnos_mora_cambios`, corridos el 2-nov-2026 y probados con una escritura revertida). Anota
antes → después de los seis campos de la mora y el saldo, qué otras columnas vinieron en la misma escritura (si cambió
el saldo fue un cobro; si cambió otra cosa, una edición; si nada, la revisión) y el usuario. **Solo anota, nunca
frena**: si no puede, la escritura sigue. Cuando una mora reviva, esta tabla dice qué escritura lo hizo: ese es el
camino a cerrar en el código, con su test. La app no la lee (sin políticas); una pantalla "Historial de la mora" queda
para después de operadores y barra.

**Los SQL de una versión se corren antes de instalarla**, con el OK del usuario
en el momento. Sin las tablas en la nube, lo que se cargue en las PCs queda
trabado en la cola. (La regla de "después de las 20 hs" la sacó el usuario el
13-oct-2026: lo que solo agrega se puede correr a cualquier hora.)
