# La central de la puerta que no se corta (5-dic-2026)

## Para retomar en otro chat

**6-dic, ~7:50: PUBLICADA en la 6.9.14**, junto con la barra después de la Técnica (tag `v6.9.14`, release con el
Setup y los dos APK, y la web). Cómo se publicó y lo que falta: "LO ÚLTIMO" de
`docs/CONTEXTO_BARRA_DESPUES_DE_LA_TECNICA_2026-12-05.md`. Lo de abajo es el estado de antes de publicar.

**Estado al 5-dic a la mañana:** programado, probado y guardado (commit `374419d`, subido a
`feature/v4.6-cierre-por-sesiones`).
- Probado con la suite entera (7.716 en verde), las 25 roturas atrapadas y la noche simulada en el sandbox.
- Las capturas se le mandaron al usuario.
- **Sin publicar.** El usuario pidió no publicar hasta que él diga, porque quizás se sumen más cosas y "lanzamos todo
  junto".

**La próxima versión (6.9.14)** lleva, por ahora, **solo esto**. Desde la 6.9.13 no entró nada más a `lib/`; lo otro
de la rama son documentos y `tool/guia_repositor_muestra_test.dart`. Sin SQL ni migración: la base sigue en la v89.

### Lo pendiente, en orden

**De esto, la central que no se corta:**
1. Lo que el usuario quiera sumar antes de publicar. Lo va a traer él.
2. **Publicar con él**, con el paso a paso de siempre:
   - la foto de la mora "antes de 6.9.14";
   - la versión en `pubspec.yaml` y en el `.iss`;
   - las novedades: proponerle algo como "Los celulares de la puerta no se cortan al pasar la tele al tótem; desde
     la tele se ve quién está conectado";
   - el instalador por pasos, y comprobar que `build\puesto` vaya entero (`FontManifest.json`, la letra de los
     íconos y `Roboto-Regular.ttf`);
   - los dos APK, el de 64 y el de 32 bits (la Quint);
   - el tag, el release y la web.
3. **Avisarle al publicar:** la tele y los celulares tienen que tener la misma versión. Una página vieja no manda
   `escaneo=1`, así que una chica sacada con un celular de antes no vuelve. Como la página la sirve la tele, alcanza
   con que la tele tenga la versión.
4. **Con la versión instalada,** la prueba en la tele de verdad con dos celulares en el router del salón:
   - Recepción → "Sumar un celular" → escanean;
   - pasar a TÓTEM → nadie se corta;
   - una toma la tele con TU TELE → la tele saluda solo lo suyo;
   - salir con el PIN → volver;
   - SACAR a una → que vuelva escaneando.
   Esto le queda a él (es un aparato físico); lo demás ya se probó en el sandbox.

**De antes, que sigue abierto (no depende de esto):**
5. Que instale la 6.9.13 en todos los equipos (PCs, notebooks, tablets y teles) y avise, y la foto de la mora
   "después de 6.9.13". Hasta entonces: no usar SACAR, las devoluciones ni LIBERAR SUS MESAS.
6. **La barra de la Técnica:**
   - Las 22 bebidas están cargadas en la nube desde el 4-dic (memoria `stock-tecnica-cargado-4dic`).
   - El jefe pone el precio de venta y las tildes **desde la PC**: en la tablet PRECIOS no muestra el precio de lista,
     y tocar esa casilla vacía lo borra. Así pasó con el SKYY COSMIC, devuelto a $7.761,68 el 5-dic.
   - **Falta confirmar el precio de lista de la Budweiser:** $1.458,33 la botella, la mitad que la Heineken.
   - Lo que le recomendé y él carga desde la PC:
     - VODKA TRAGO: stock 462, aviso 46;
     - TRAGO FERNET, con receta de 200 cc de FERNET BRANCA 750 y 500 cc de COCA-COLA 1,5 L VIDRIO: stock 225, aviso 23;
     - los combos (CHANDON + 2 SPEED, MUMM + 2 SPEED, SKY + 4 SPEED): stock y aviso vacíos;
     - el hielo, después: un producto aparte con 300 cc en la receta (cambiarla rehace GANANCIA también para lo ya
       vendido).
   - **Idea que el usuario no tomó** (no volver a preguntarla salvo que la traiga): esconder en la tablet las casillas
     del precio de lista, para que no se borren.
7. **De la Técnica:** en la nube quedó 1 solo ingreso. Lo demás puede estar todavía en la base de la Tele 1, sin
   subir. Mirarlo solo si él lo pide: la Tele 1 sube sola cuando tenga internet.

**Qué pasó en la Técnica (4-dic).** El jefe abrió Recepción en la Tele 1 y usó "Sumar un
celular". Las chicas escanearon ese QR y después él pasó la tele al TÓTEM:
- la tele cerraba esa central y abría otra con otro código: la de Recepción va por escuela y la
  de la tele, por noche;
- a los celulares les quedaba "Sin conexión con la PC" y después "El código no es el de la PC.
  Volvé a escanear el QR", que dejaba de reintentar y escondía la lista;
- en la nube quedó 1 solo ingreso de la Técnica.

Lo que pidió el usuario: algo totalmente sólido, desde el QR, donde los que pasaron se vean al
instante.
- **Las chicas siguen conectadas** aunque el jefe cambie de pantalla o salga del tótem. Se van
  solo si se desvinculan.
- **Desde la tele se puede sacar a un celular viejo**, en la tele que esté.
- **En la tele saluda solo la que la tomó.** Las demás muestran la llegada con VER EN EL PLANO.
- El chat y el locutor, de todos.

Plan aprobado: `C:\Users\lover\.claude\plans\soft-cooking-wolf-of-f0d387c4-293e-42b9-b6d2-da5719f98093.md`.

## La regla

**Un equipo tiene una sola central por noche, y ninguna pantalla la prende de nuevo ni la
apaga.** Recepción, el TÓTEM y el programa son vistas de la misma central.

1. **De Recepción al TÓTEM, en el lugar.** `CentralDeLaPuerta.prender(comoTele: true)` con la
   común prendida llama a `_pasarATele`:
   - **`CentralPuerta.pasarATele`:** `esTele` dejó de ser `final`. Mismo servidor, mismas
     conexiones, mismo código. A cada celular le vuelve a mandar la lista con "Tele 1", el salón
     con su escuela y `teles`.
   - Los códigos quedan guardados como los de la noche (`guardarCodigosCentralProvider`,
     `CodigoCentral.poner`).
   - Los oyentes de cada escuela se rehacen con lo de la tele: los nuevos se enganchan antes de
     soltar los viejos.
   - **`_conectarComoTele`** (salió de `prender`) engancha lo de la tele.
   - Solo el cambio de noche (al mediodía) sigue saliendo con otro código.
2. **De la tele a la común no se baja nunca.** `prender(eventoId)` sin `comoTele`, con la de la
   tele prendida, la usa tal cual. Si es otra escuela que la tele tiene, la Tele 1 pasa a esa
   con sus celulares. "Sumar un celular" lo avisa distinto cuando la central es la tele.
3. **Salir del modo tele no apaga la central** (`_salirDelModoTele`). Elegir TELE 2 en el equipo
   que es la central sí la apaga, y el cartel de TÓTEM lo avisa: cuenta los celulares
   conectados y es desplazable, porque en una tele de 540 de alto no entraba.
4. **En la tele saluda solo la que la tomó.** La central pone en cada ingreso la tele del pedido
   solo si ese celular la sigue teniendo (`_teleQueSaluda`). Si no tiene ninguna, el pedido va
   `sinSaludo()` (`PedidoPuerta.saluda`) y `decidirPedido` lo deja con `saludar: false`: entra,
   todos lo ven al instante, y ninguna tele lo saluda, ni una con la versión anterior.
   - **Caso escrito:** con el salto a la Tele 2, la chica de la Tele 1 que marca en la Tele 2 sin
     quedársela no se saluda en ninguna.
5. **"Celulares de la puerta"** (menú de la tele, al final para no cambiar el recorrido con las
   flechas):
   - cada celular dice si está en línea o sin señal desde qué hora, qué tele tiene y cuántos
     marcó;
   - SACAR con SÍ · NO, y SACAR LOS QUE NO ESTÁN;
   - en la Tele 2 también: la central le manda `celulares` y ella pide `sacar`.
   - El sacado recibe `4004`, sale de la lista, deja libre su tele y queda en `_sacados`,
     guardado por noche (`SacadosGuardados`). **No vuelve solo:** entra de nuevo solo con
     `escaneo=1`, que la página manda en la primera conexión después de abrir un QR (de la tele
     o de Recepción). La página saca `t` y `c` de la dirección, así recargar no vuelve a entrar.
   - La línea "Es la central de los celulares · 2 conectados: Juli, Caro" está en el menú de la
     Tele 1 (`celulares_de_la_tele.dart`).
6. **El celular nunca queda a ciegas:**
   - con el código cambiado sigue la lista con un cartel rojo (ESCRIBIR), y reintenta cada 15
     pausas por si la central vuelve con el de antes (menos de 5 errores por minuto: la central
     no la frena);
   - a la que le tomaron la tele, la lista ya no se le tapa: un cartel chico con RETOMAR;
   - **la sesión** (`CentralPuerta.sesion`, en cada lista): una lista de otra central vale
     aunque cuente desde 1.
7. **DESVINCULARME** anda también con la central de Recepción, y saca de la lista.

## Pruebas

- **`test/central_sin_cortes_test.dart` (9):** celulares de verdad contra la central de verdad.
  Cubre:
  - de Recepción al TÓTEM sin que nadie salga de "conectado";
  - salir y "Sumar un celular" con la tele de central, y el chat de todas;
  - SACAR con lo pendiente que llega una sola vez;
  - el sacado que no vuelve con la tele reiniciada;
  - SACAR LOS QUE NO ESTÁN y DESVINCULARME;
  - el código cambiado y la sesión;
  - la Tele 2 que saca.
- **`test/elegir_modo_tele_test.dart` (6):** el cartel de TÓTEM a 960 × 540 y los textos de los
  celulares.
- **Agregadas a pruebas que ya existían:**
  - `pantalla_tele_test`: salir no apaga, "Celulares de la puerta" y SACAR, y parada sin
    desbordar;
  - `teles_ocupadas_test`: el código cambiado y el sacado;
  - `cliente_de_la_tele_test`: la Tele 2 ve y saca.
- **Cambiadas porque el usuario cambió la regla:**
  - `tele_central_test`: el pedido de otra tele ya no se saluda;
  - `teles_ocupadas_test`: el salto sin quedársela, y el cartel que ya no tapa la lista
    (RETOMAR).
- **Roturas a propósito:** `tool/roturas_central_sin_cortes.txt`, 25 de 25 atrapadas.
  - Una pasaba: no reenviar la lista al convertir, porque el proveedor la mandaba de nuevo por otro lado. Se sumó una
    prueba de la central sola.
  - Dos "fallaban" porque no compilaban, no por la regla: se reescribieron con `&& 1 > 2`.
- **La noche simulada del 5-dic, con el mouse**, con la central de verdad y dos pestañas del navegador como Juli y
  Caro, en el puerto 8811:
  1. Las dos entran por el QR de Recepción ("Conectado a la PC"). Juli marca y Caro lo ve al instante.
  2. El jefe pasa al TÓTEM: el mismo código y el mismo puerto. Las dos pasan a "Conectado a la Tele 1" sin
     cortarse, con "ELEGÍ TU TELE".
  3. Juli toma la Tele 1. Lo que marca Juli, la tele lo saluda; lo de Caro entra, Juli lo ve y la tele no lo saluda.
  4. El jefe sale y abre "Sumar un celular": la central sigue siendo la de la tele.
  5. SACAR a Caro: "Te sacaron desde la tele"; recargando no vuelve, y escaneando vuelve con todo.
  6. La tele se reinicia esa noche: vuelve con el mismo código, las dos se reconectan en 2 s y Juli sigue con su
     tele.
  - La huella de la base de la PC quedó IGUAL.
  - Las capturas están en `build/capturas_central_5dic/`.
- **Simulación de la noche:** `tool/central_sin_cortes_sandbox_test.dart`, con la central de
  verdad, la página de `build/puesto` y pestañas del navegador como celulares. Órdenes por
  archivo en `build/sandbox_central/`: `totem`, `recepcion`, `sacar_<nombre>`, `sacar_idos`,
  `reiniciar`.
- **Capturas:** `tool/central_sin_cortes_muestra_test.dart`.

## Lo que falta

Está en "Lo pendiente, en orden", arriba de todo: las capturas ya se mandaron, y falta publicar con él y la prueba
en la tele de verdad.
