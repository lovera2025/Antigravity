# CONTEXTO 6.9.18 a 6.9.20 — Subir sin pisar, stock general, pagos a proveedores y la mora explicada (9 y 10-dic-2026)

## Para retomar en otro chat

**Dónde estamos (10-dic a la tarde):** la **6.9.20 está publicada** (release, Setup, los dos APK y la web) y es la que
se instala; la 6.9.18 y la 6.9.19 salieron el mismo día y quedaron reemplazadas sin llegar a instalarse. El SQL de la
v90 está corrido. **Nada programado queda sin publicar.** Lo que sigue depende del usuario (en orden):
1. **Instalar la 6.9.20 en todo antes de armar las barras del 12** (PCs, notebooks, tablets, teles y el celular
   central) y que avise. **No entrar a BARRA de las fiestas del 12 y del 19 con una versión anterior.**
2. **Antes del 12 (de la 6.9.14, todavía sin hacer):** probar su celular como central con el wifi compartido y una
   tablet, y la tele con dos celulares en el router del salón.
3. Con su OK, **cargar los proveedores en la nube**: Rumbo al Norte, Franco y Hnos. Pedro, con sus marcas; el de las
   gaseosas es el nombre de una persona y se le pregunta en ese momento.
4. Con todo instalado, **la foto de la mora "después de 6.9.20"** (`supabase/mora_fotos.sql`, sección 3 contra
   `ed922b0f…`): cubre de la 6.9.13 en adelante.
5. Opcional, preguntado en el momento: el SQL de `barra_historial` (sección 7 de la spec).
6. **Una prueba que falla a veces:** `test/pagina_de_la_barra_pantalla_test.dart`, "la encargada pone su PIN, ve LAS
   CAJAS…", falló una vez en la suite del 10-dic (8.050, 1 falla) y 1 de 3 corriendo el archivo; sola, 6 de 6. Espera
   unos 5 s con la red de verdad de la PC y, con otras pruebas corriendo a la vez, a veces no llega. Ese código no
   cambió ese día. Mirar si es solo el tope de la espera o algo de la página.

Lo de hoy, en orden: la revisión de los 7 commits (6 arreglos, abajo), la 6.9.18 publicada, el texto de la mora sin
repetir "cuota" y la 6.9.19 publicada, y el texto formal con todas las letras y la 6.9.20 publicada. **Decidido por
el usuario el 10-dic:** el Estado de cuenta no nombra los perdones de mora ("que quede como quedó"), y **los papeles
para familias o terceros van como escritos por una persona de la empresa, con el cuidado de un contrato**: los
montos con todas las letras y en números, y sinónimos donde algo se repite.

**LA 6.9.20 ESTÁ PUBLICADA (10-dic, ~14:20) y reemplaza a la 6.9.19: se instala directo la 6.9.20.** El usuario pidió
sinónimos donde algo se repite y "con todas las letras como se debe, pero que parezca hecho por una persona y no una
IA" ("estamos hablando de derecho al nivel de un contrato"). La explicación de la mora (`7cdc1b8`)
ahora:
- dice los montos con todas las letras y en números (`ExplicacionDeLaMora.conLetras`, con `numeroALetras` de los
  recibos; corrige el espacio doble y "veintiun" solo para el párrafo, los recibos no se tocaron);
- alterna cuota, mensualidad e interés por mora, "se abonaron en término", "se completó el";
- nombra las cuotas después de la primera frase con el ordinal (`ordinal`, `laQueSigue`: de la primera a la décima;
  de la 11 en adelante el número; hasta tres con ordinal y cuatro o más con números).
Cómo se publicó: 26 pruebas de la explicación, 4 roturas nuevas y las 33 de antes atrapadas (4 roturas viejas se
pusieron al día con el texto nuevo); la suite entera 8.050 con la falla de arriba (sola pasa); el papel de la alumna
(`build/estado_de_cuenta_6920/`) mandado y aprobado ("Sí, publicá"); foto de la mora "antes de 6.9.20" `ed922b0f…`
(656, 0 sospechosos, ninguna ficha tocada); sin SQL; versión `6.9.20+95`, el armado de cero (`ISCC` 431, 146 + 146 con
sus letras, sin `kernel_blob`; Setup 43.048.622, los dos APK firmados; `build/armado_6920/`); tag `v6.9.20`; release
"Junior Eventos 6.9.20" con las mismas novedades (**GitHub contestó 500 al crearlo y lo dejó como borrador sin
archivos: se subieron con `gh release upload` y se publicó con `gh release edit --draft=false --latest`**; comprobado
con `releases/latest`), y la web 6.9.20 / 95.

**LA 6.9.19 SE PUBLICÓ (10-dic, ~13 hs) y reemplazó a la 6.9.18; la reemplazó a su vez la 6.9.20.** El usuario vio
que la explicación de la mora repetía "cuota" (en un caso, 16 veces) y pidió "corregilo y publicá". Es lo mismo que la
6.9.18 más ese texto (`a809e8b`): "cuota" se dice una vez por párrafo, y en "por qué hubo mora" solo la primera vez
("La cuota 4…", después "La 5…", "Las 6 y 7…"); no cambia ningún número ni regla. Cómo se publicó:
- 24 pruebas de la explicación, 2 roturas nuevas y las 31 de antes atrapadas; la suite entera **8.049 en verde**;
- el papel de una alumna real, sacado de la copia (`build/estado_de_cuenta_6919/`, fuera de git), mandado al
  usuario: una hoja;
- foto de la mora "antes de 6.9.19" `9330b543…` (656): 0 sospechosos contra la de la mañana. Sin SQL (el de la v90
  ya está corrido) ni migración nueva;
- el primer armado se cortó porque GitHub contestaba 504 al bajar `pdfium` (lo baja el plugin `printing` al compilar
  con `build\windows` borrado); a los pocos minutos volvió y se armó de cero: `ISCC` 431, 146 + 146 con sus letras,
  sin `kernel_blob`; Setup 43.047.440, los dos APK firmados (121.547.306 y 121.112.506). Registro en
  `build/armado_6919/`. **Si vuelve a pasar:** esperar (se comprueba con `curl -I` a
  `github.com/bblanchon/pdfium-binaries/releases/download/chromium/5200/pdfium-win-x64.tgz`); hay copias de
  `pdfium-src` en `..\arguello_events_6.9.x\build\windows\x64`;
- commit `9202014` (`6.9.19+94`), tag `v6.9.19`, release "Junior Eventos 6.9.19" (el último) con las mismas
  novedades que la 6.9.18, y la web 6.9.19 / 94.

**Falta:** lo de "Dónde estamos", arriba.

**LA 6.9.18 ESTÁ PUBLICADA (10-dic, ~11:15, con el usuario: "Publiquemos").** Cómo se publicó:
- la revisión del 10-dic (abajo) con sus 6 arreglos y la suite entera **8.048 en verde**;
- la migración v90 sobre una copia de la base de **ese día** (v89, 6.502 pagos, el último del 9-dic): todo igual, las
  cuatro tablas nuevas vacías, la vuelta a la 89 y otra vez a la 90 igual, y la base real con el mismo SHA-256
  (`618177…`);
- la foto de la mora "antes de 6.9.18" `a39bdd6d…` (656): contra `ef4f1c8f…`, un solo cambio, un cobro del 9-dic que
  pagó las cuotas 8 y 9 sin la mora (saldo a 0, mora pendiente 9.600 → 13.200). Nada revivió;
- **el SQL de la v90 corrido en la nube** con su OK ("Sí, correlo"): conteos iguales antes y después (656 contratos,
  6.594 pagos, 153 egresos, 110 precios, 75 precios de lista, 1.837 ventas, 34 eventos); las cuatro tablas con RLS,
  su policy y un disparador de insert y uno de update; fuera de Realtime. **Probado con una escritura que se deshace
  sola**: un usuario logueado escribe y la nube pone el `updated_at`; sin usuario no se ve ni se escribe nada; las
  tablas quedaron vacías;
- versión **`6.9.18+93`**, el armado de cero (borrados `build\windows`, `build\flutter_assets`, `build\puesto`,
  `build\barra_pagina` y `.dart_tool\flutter_build`; `installer\build_installer.ps1` desde Bash, entero): `ISCC` 431,
  las dos páginas 146 + 146 con sus letras, sin `kernel_blob`; Setup 43.046.714, los dos APK firmados con
  "CN=Junior Eventos" (121.547.310 y 121.112.510). Registro en `build/armado_6918/`;
- commit `f39a2ff`, tag `v6.9.18`, release "Junior Eventos 6.9.18" (el último) con el Setup y los dos APK,
  novedades **"Barra: stock compartido entre fiestas del mismo día y pagos a proveedores; el estado de cuenta explica
  la mora"** (las eligió él), y la web 6.9.18 / 93 en Vercel.

**Reemplazada esa misma mañana por la 6.9.19** (arriba): no se instala aparte.

**Plan aprobado el 9-dic** (`C:\Users\lover\.claude\plans\c-users-lover-desktop-plan-sp-immutable-widget-of-d865e6ff-a39a-43d1-b768-8bd67184e9ef.md`).
Las tres partes van juntas en la 6.9.18, **instalada en todo antes del 12-dic** (dos fiestas ese día; Buena Vista tiene
Starlink). Maqueta aprobada: `build/maqueta_stock_general_y_proveedores_2026-12-09.html` (fuera de git, con los nombres
reales de los proveedores). El usuario: "elegí lo que mejor digas, que sea profesional, intuitivo y prolijo".

### Hecho y guardado

- **Etapa 1, subir sin pisar** (`9f09ebb`; spec `docs/SPEC_subir_sin_pisar_2026-12-08.md`):
  - El código: `lib/core/services/subir_sin_pisar.dart` y `cambios_que_gano_la_nube.dart`, conectados en
    `SyncEngine._flushQueue` (`_vaSinPisar`, `_subirSinPisar`, `_medirElReloj`, `_quedaLoDeLaNube`,
    `_quedaConLaHoraDeLaNube`, `bajarParaElArranque`).
  - La marca `_solo_si_no_esta` va en el payload (`BarraLocal._guardar`). El arranque guarda con `soloSiNoEsta: true`.
  - `bajarAntesDelArranqueProvider` es null salvo en la app (`main.dart`).
  - Pruebas: `test/subir_sin_pisar_test.dart` (13) y `tool/roturas_subir_sin_pisar.txt` (13 de 13).
- **Etapa 2, stock general** (`839dea8`):
  - **Regla.** Las fiestas del mismo día comparten el stock mientras el jefe no lo divida. Las dos guardan el mismo
    `stock_inicial`, y `StockPorBarra.compartiendo` suma lo de las otras.
  - **La cuenta.** `lib/features/barra/cuentas/stock_general.dart`; `LasHermanasDelDia` y `DatosDelStock` en
    `repositor/stock_de_la_fiesta.dart`. La usan STOCK, PRECIOS, VENDER y CAJAS.
  - **Pantalla STOCK GENERAL.** `jefe/stock_general_screen.dart`, con DIVIDIR y VOLVER A COMPARTIR. Lo sin repartir
    se calcula con `barra_stock_del_dia.total`.
  - **El recordatorio.** En PRECIOS (recuadro arriba y pregunta al guardar) y en BARRA (`_LineaDeCompartido`).
  - **El arranque.** La segunda fiesta del día arranca con el mismo total. El día siguiente cuenta lo compartido una
    vez y suma lo que quedó sin repartir.
  - **Base v90.** Cuatro tablas: `barra_stock_del_dia` y las tres de los proveedores. SQL
    `supabase/migrations/20261209120000_barra_stock_del_dia_y_proveedores.sql`, **sin correr**.
  - **Pruebas.** `test/stock_general_test.dart`, `test/stock_general_pantalla_test.dart` y `test/sync_tablas_v90_test.dart`.
    Roturas: `tool/roturas_stock_general.txt` (12 de 12).
  - **De paso:** se arreglaron `barra_home_test` y `barra_cerrar_test`, que fallaban desde el 9-dic por usar la fecha
    real contra un reloj fijo.

- **Etapa 3, proveedores y pagos** (`043d200`):
  - **De quién es cada producto:** `cuentas/proveedor_del_producto.dart`. Por la marca, como palabra entera, o
    elegido a mano.
  - **La deuda:** `cuentas/deuda_con_proveedores.dart`. Por fiesta y producto, menos lo pagado **a ese
    proveedor**.
  - **El pago:** `jefe/pagos_a_proveedores.dart`. Guarda el pago y su egreso en una transacción, sin caja de
    cobros, con `EgresosRepository.guardarEgresoEn` y `eliminarEgresoEn`.
  - **El comprobante:** `jefe/comprobante_pago_proveedor_pdf.dart`, A4 con firma.
  - **Las pantallas:**
    - PAGAR (`pagar_a_proveedor_screen.dart`): baja de la nube, **vuelve a hacer la cuenta** y, si cambió, no
      paga.
    - LOS PROVEEDORES (`los_proveedores_screen.dart`) e HISTORIAL (`historial_de_pagos_screen.dart`).
    - En GANANCIA, `_PorProveedor`.
  - **Bajar antes de pagar:** `bajarParaPagarProvider`, solo en la app.
  - **Pruebas:** `test/proveedores_de_la_barra_test.dart` y `test/pagos_a_proveedores_en_la_base_test.dart`
    (contra SQLite). Roturas: `tool/roturas_proveedores.txt`.
  - **Capturas** en `build/capturas_6.9.18/` (`tool/stock_general_y_proveedores_muestra_test.dart`), mandadas al
    usuario.
- **Revisión independiente del 9-dic.** Encontró 10 cosas; se arreglaron:
  - la versión anterior de la misma PC ya no le gana a una corrección rápida (`esteEquipo`, por `device_id`);
  - PAGAR recalcula después de bajar;
  - lo pagado va atado al proveedor;
  - una fiesta sin precio de lista ya no bloquea pagar el resto;
  - las fiestas que comparten usan un solo total (el más alto);
  - lo compartido del día anterior toma lo menor;
  - si otra PC ya armó la fiesta, lo armado solo de más no se sube y se saca (`sobraLoArmado`);
  - anular un pago dos veces no hace dos anulaciones;
  - el egreso guarda el usuario;
  - un cambio no pisa la fecha de alta de la nube.

  **Quedó como dice la spec, a propósito:** entre dos equipos sin internet gana el que **sube primero**, no el
  que editó último (la nube guarda la hora de la subida, y la edición del segundo es anterior a esa hora;
  corregido el 10-dic, antes decía "el que sube último"). Arreglarlo pide una columna nueva en tablas que ya
  existen.
- **La suite entera: 8.023 en verde** con los arreglos de la revisión (`74a84df`).
- **La migración v90, probada el 9-dic sobre una copia de la base real** (v89, 6.431 pagos, el último del 7-dic):
  todas las tablas iguales, las cuatro nuevas vacías, la vuelta a la 89 y otra vez a la 90 con los mismos datos,
  y la base real con el mismo SHA-256 (`36de7015…`). **Si pasan días antes de publicar, repetirla.**

**9-dic: no se publicaba todavía** ("se publica cuando diga yo"). **El 10-dic dijo "Publiquemos"**: salió como
6.9.18 y, con el texto de la mora corregido, como 6.9.19 (ver arriba).

### Lo que se sumó después (9-dic, noche)

- **El Estado de cuenta explica la mora.** Salió de un reclamo: una familia de la Técnica tenía que mostrarle a
  la muni cómo funciona la mora.
  - **Dónde va:** debajo del "TOTAL ABONADO EN CUOTAS DEL PLAN", solo si la cuenta tuvo mora.
  - **"¿CÓMO SE CALCULA LA MORA?"** El vencimiento a fin de mes, que una entrega parcial no completa la cuota, el
    1 % diario con los pesos de esa cuenta, el mes que queda saldado al pagar toda la mora, y que la mora va
    aparte.
  - **"¿POR QUÉ HUBO MORA EN ESTA CUENTA?"** Cuota por cuota, qué pasó con cada una que se pagó tarde (cuándo
    vencía, las entregas parciales y cuándo se terminó de pagar), con una tabla de resumen.
  - **Se adapta a cada alumno** (pedido del usuario, 9-dic): las reglas de la entrega parcial y del mes saldado
    salen solo si le tocaron (`leTocoLaEntregaParcial`, `leTocoElMesSaldado`).
  - **En cada renglón de mora:** "Corresponde a N días de atraso, a $X por día", solo si da justo.
  - **Cómo está escrito:** con palabras simples, como lo explicaría la empresa ("que no parezca una IA", pidió
    el usuario).
  - **Dónde vive:** la cuenta es `ExplicacionDeLaMora` (`eventos/services/explicacion_de_la_mora.dart`): **no
    calcula la mora, la explica**, y las fechas salen de los pagos. El PDF se arma en
    `PdfService.construirEstadoCuentaAlumnoPdf`.
  - **Una hoja si entra, dos como mucho** (pedido del usuario, 9-dic): `_ajusteDelEstadoDeCuenta` prueba los
    escalones de `AjustePdf` (primero junta el aire, después saca la línea chica de cada pago, y la letra baja como
    mucho al 92 % para meterlo en una hoja). Si no entra en una, el escalón más suave que entra en dos. Nunca se
    saca la línea de los días de cada mora ni nada de la explicación. Las hojas se cuentan con `_hojasDe`, el
    mismo que usa `_ajustarParaPaginas`.
  - **Pruebas:** `test/explicacion_de_la_mora_test.dart` (17; 24 desde el 10-dic) y
    `tool/roturas_explicacion_de_la_mora.txt` (20 de 20) más las de `tool/roturas_revision_10dic.txt`.
  - **10-dic, en la 6.9.19: sin repetir "cuota"** (lo notó el usuario en un papel: 16 veces). Se dice una vez por
    párrafo, y en "por qué hubo mora" solo la primera frase nombra la cuota ("La cuota 4…", "La 5…", "Las 6 y 7…").
    Una prueba vigila que ningún párrafo de "cómo se calcula" la diga más de dos veces.
  - **El papel de la alumna,** sacado de la copia de la base con `tool/estado_de_cuenta_desde_copia_test.dart`.
    Está en `build/estado_de_cuenta_muni/`, fuera de git, y se le mandó al usuario.

### La revisión del 10-dic (pedido del usuario: "que todo lo que se aplicó haya quedado bien")

Los 7 commits de arriba, revisados con la suite entera (8.040 en verde antes de arreglar), `flutter analyze` (sin
errores) y dos revisores independientes. Todo conectado donde va: las 4 tablas de la v90 en la base, la bajada,
la subida y `_tablasSinRevisarBorrados`; el SQL con sus disparadores, RLS y sin CHECK; los proveedores sin
llegar a la cajera; el pago y su egreso en una transacción. Se encontraron y **arreglaron** (`a2826ad`, `2b12761`;
`tool/roturas_revision_10dic.txt`, 11 de 11; después, la suite entera **8.048 en verde**):

- **El Estado de cuenta decía una regla falsa.** Cuando se paga toda la mora sin completar ninguna cuota, la
  cuenta deja de sumar mora a las cuotas que ya estaban vencidas (la eximición "permanente", `reinicia` en
  falso); el papel decía que "vuelve a contar desde el mes siguiente". En el caso del reclamo, quien sumaba los
  días con esas reglas llegaba a $82.250 y no a los $72.100 cobrados. Ahora lo dice como es
  (`leTocoDejarDeContar`, `leTocoVolverAContar`) y las reglas dan exactamente lo cobrado (una prueba lo suma).
- **"Corresponde a N días"** salía en una mora cobrada en parte (con "(parcial)") y en cada mitad de un cobro
  mixto, con días que no eran. Ahora: la parcial no lo dice, y la del mixto lo dice una vez, debajo de la
  segunda, con lo que suman (`lineasDeLasMoras`).
- **Al pasar a dos hojas la letra bajaba a 5,7 puntos**: el Estado de cuenta usa `aj.fs` (piso de 7).
- **Al compactar se perdía "devuelto el dd/mm"** de una devolución y el medio de cada mitad de un cobro mixto
  (dos renglones iguales parecían un pago doble). Esos renglones conservan la línea chica
  (`PdfService.renglonesQueSeRepiten`).
- **ANOTAR LO QUE HAY en el depósito de algo que se comparte** se leía contra la cuenta de esa fiesta sola:
  inventaba un faltante (lo vendido en la otra se restaba dos veces), bajaba lo que pasa a la fiesta siguiente y
  GANANCIA le sumaba esas unidades al proveedor. Ahora no deja contarlo hasta que el jefe lo divida
  (`StockDeLaFiesta.porQueNoSeCuenta`, con segunda llave al guardar). Las barras se cuentan siempre.
- **Cambiar el proveedor de un producto** mostraba otra vez como deuda del nuevo todo lo ya pagado al
  anterior (PAGAR con "Seleccionar todos" lo pagaba de nuevo). Ahora lo de una fiesta ya pagada queda con
  quien cobró; lo que nadie cobró va al de hoy. La rotura vieja "lo pagado a un proveedor cuenta para otro"
  se sacó: con esta regla ese caso no se puede dar.

Quedó **sin tocar**, a propósito:

- **No entrar a BARRA de las fiestas del 12 y del 19 con una versión anterior a la 6.9.18.** Hasta la 6.9.17 la
  segunda del día arrancaba "con el resto"; la 6.9.18 vería esas dos con totales distintos como compartidas y
  tomaría el más alto. El 10-dic ninguna de esas fiestas tiene precios en la nube (comprobado): alcanza con
  instalar antes de armarlas.
- El número del comprobante de pago puede repetirse si dos PCs pagan casi a la vez (solo el papel; la plata
  no). Pagar desde el celular Android no baja antes de pagar (no hay precio de lista ahí). DIVIDIR guarda
  producto por producto: si fallara a la mitad lo dice y se repite. `sobraLoArmado` mira cualquier fila de otro
  equipo (ventana muy chica).
- **Decidido por el usuario (10-dic): el Estado de cuenta no nombra los perdones de mora** ("que quede como
  quedó"). No volver a proponerlo.
- Visto en la nube: desde la foto "antes de 6.9.17" a un alumno le subió la mora. **Mirado con la foto "antes de
  6.9.18": fue un cobro del 9-dic que pagó las cuotas 8 y 9 sin la mora** (la mora que no se cobra queda en la
  ficha). No revivió nada.
- Sueltos en la carpeta, sin guardar, del 22-nov: `scripts/descartar_cola.dart` **borra la cola de subida
  entera** (busca la base en una carpeta mal escrita, `JuniorEventos`, así que hoy no la encuentra),
  `scripts_ver_cola.dart`, un `.txt` vacío y `docs/SPEC_locutor_2026-11-18.md`. No se tocaron.

### Lo que faltaba para publicar (9-dic): hecho el 10-dic

La migración sobre una copia nueva, la foto "antes", el SQL con su OK, la versión, el instalador, los dos APK, el
release y la web: todo hecho (ver "Cómo se publicó" de la 6.9.18 y de la 6.9.19, arriba). Lo que queda es lo de
"Dónde estamos".

### Lo que no se hizo, a propósito

- La versión se subió al publicar: `6.9.18+93` y después `6.9.19+94`.
- **VENDER frena igual que antes** (solo lo repartido en la barra de la caja). Lo compartido cambia solo el
  "Quedan".
- **El egreso del pago va sin caja de cobros**: no cambia el cierre de COBROS.
