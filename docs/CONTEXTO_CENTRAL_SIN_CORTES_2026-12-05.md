# La central de la puerta que no se corta (5-dic-2026)

## Para retomar en otro chat

**Estado:** programado y probado en el sandbox. **Sin publicar.** El usuario pidió no publicar
hasta que él diga, porque quizás se sumen más cosas y "lanzamos todo junto". Sería la 6.9.14
(sin SQL ni migración), o lo que venga después.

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

1. Que el usuario mire las capturas y la simulación.
2. Publicar cuando él diga, junto con lo que se sume.
3. Con la versión instalada: probarlo en la tele de verdad con dos celulares (Recepción → TÓTEM
   → salir → volver).
