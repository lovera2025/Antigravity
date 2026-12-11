# CONTEXTO 6.9.21 — Las tablets le entregan todo al celu y el celu sube (10-dic-2026)

## Para retomar en otro chat

**LA 6.9.21 ESTÁ PUBLICADA (11-dic, ~8:30, con el usuario: "Sí, publicá").** Cómo se publicó:
- la foto de la mora "antes de 6.9.21" `2b3caab6…` (656): contra "antes de 6.9.20" (`ed922b0f…`), 0 sospechosos
  (25 fichas tocadas por cobros o ediciones, ninguna mora revivida). Como la 6.9.20 se instaló entre las dos, **sirve
  también de foto "después de 6.9.20"**;
- **el SQL de `barra_cajas_no_reabrir` corrido en la nube**: antes, 27 cajas (27 cerradas), 1.948 ventas y 2
  disparadores; la prueba del bloque que se deshace sola dio "bien" y no dejó nada (ni la caja ni la función);
  después, las mismas 27 cajas y 1.948 ventas, y 3 disparadores; la huella del cuerpo de la función en la nube
  (`md5(prosrc)` `9cbfc933…`) es la del archivo. El disparador nuevo corre antes que `set_updated_at_upd_barra_cajas`
  (orden alfabético): una caja que no se deja reabrir queda igual con su `updated_at` de ahora, así los demás equipos
  bajan la cerrada;
- versión **`6.9.21+96`**, el armado de cero (borrados `build\windows`, `build\flutter_assets`, `build\puesto`,
  `build\barra_pagina` y `.dart_tool\flutter_build`; `installer\build_installer.ps1` desde Bash, entero): `ISCC` 431,
  las dos páginas 146 + 146 con sus letras, sin `kernel_blob`; Setup 43.068.471, los dos APK firmados (121.623.238 y
  121.155.670). Registro en `build/armado_6921/`;
- commit `8c94a42`, tag `v6.9.21`, release "Junior Eventos 6.9.21" (el último, comprobado con `releases/latest`) con
  el Setup y los dos APK, novedades **"Barra: las tablets le pasan todo al celular central, y el celular lo sube"**;
- la web 6.9.21 / 96 en Vercel (151 archivos; `version.json` de `arguello-events.vercel.app` dice 6.9.21).

**Falta (lo del usuario):**
1. Instalar la 6.9.21 **el 11, antes de armar las barras del 12**: su celu, las tablets, las notebooks y las PCs.
   Una tablet con la 6.9.20 anda igual, como antes (guarda todo y lo sube ella).
2. Probar su celu como central con una tablet sin internet: vender, ver "Nada por entregar · lo sube la central" en
   la tablet y "todo está en este celular" en el celu; al darle internet al celu, "Lo de las cajas: todo en la
   nube". **Si algo no anda, se apaga la llave en esa central** (el panel de la central) y ese lugar trabaja como la
   6.9.20.
3. El 12 son dos fiestas en dos lugares (Buena Vista con su celu como central, Gregoria Morales con la notebook del
   jefe): **dividir el stock en BARRA → STOCK GENERAL → DIVIDIR antes, con internet** (si no, las dos comparten el
   stock y el "Quedan" de cada lugar sale mal). Ni el celu ni la notebook se borran hasta ver "todo en la nube".
4. Con todo instalado, la foto de la mora "después de 6.9.21".

**Pedido del usuario (10-dic, con su spec `SPEC_central_del_celu_sube_todo_2026-12-10.md`, que le llegó escrita
contra la 6.9.4):** "las tablets no tendrán internet; al conectar o prender la central me pasan todo a mi celu y yo
subo esos pendientes". Lo quiere **antes de las fiestas del 12** (dijo "la idea es hacerlo ya"). Plan aprobado:
`C:\Users\lover\.claude\plans\donde-nos-quedamos-proud-possum-of-ea358849-47ca-4d78-9609-4077bb8d9b7d.md`.

**Qué ya hacía la 6.9.20 (leído en el código; la spec decía otra cosa porque era de la 6.9.4):**
- Cada venta pasa a la central en el momento y, al reconectarse, la tablet le manda toda la fiesta.
- La central del celu ya sube lo de todas las cajas (`SubidorDeLoDeOtros`, desde la 6.9.14), comparando con la
  nube, y queda anotado en el celu (`MarcaDeLoDeOtros`) para seguir al abrir la app o al volver internet.
- **Lo que faltaba:** la tablet sacaba algo de su cola **solo cuando el celu le confirmaba que ya estaba en la
  nube**. Con el celu sin internet, la tablet quedaba toda la noche con todo "por subir" y lo volvía a subir al
  encontrar internet. Es lo que vio el usuario: Güemes (588 ventas, 9 cajas) se volvió a subir el 10-dic a las
  17:05. **En la nube no faltaba nada** (Güemes y Rotonda completas, todas las cajas cerradas).

**Lo programado (commit `667f517` y los que siguen):**
1. **La central dice "lo tengo"** (`CentralBarra._recibir`, `_acusarSiEsIgual`, `_acusar`): después de guardar lo
   que mandó una caja, le contesta `{t:'recibido', filas:[{tabla, id, u}]}` con cada fila que tiene **igual**
   ([mismaFila]), solo de ese equipo (`device_id`), solo a cajas (no a la página ni a otra central), partido de a
   500. **Antes, anota en el celu que hay algo por subir** (`SubidorDeLoDeOtros.hacerseCargo`, `seHaceCargo`):
   sin poder anotarlo, no acusa.
2. **La tablet suelta** (`ClienteDeLaCentral._recibido`): lo que solo se agrega (ventas, vales, anulaciones,
   cierres, retiros, stock: `tablasQueSoloAgregan`) sale de su cola con `entregadasALaCentral` (la misma regla
   que `sacarDeLaCola`: solo con el mismo `updated_at`, **pero no cuenta como subido**). **La caja y el reparto
   quedan en la cola, marcados como entregados** (se editan en el lugar: si después cambia la nota o el cambio,
   igual sube; el subidor no los tocaría si la nube ya tiene otra versión).
3. **VENDER** (`TextosDeLaCaja.de(porEntregar:, enLaCola:)`): "Nada por entregar · lo sube la central" o "N por
   entregar a la central". **Nunca "subido" por una entrega** (regla del 6-dic). "Todo subido · comprobado con la
   nube" va primero. Si no puede leer su cola, no dice "nada" (`loQueEsperaSubir` ahora tira).
4. **Caso Tino** (`BarraLocal.guardarDeOtroEquipo`, y igual en `BarraEnMemoria`): una caja cerrada que llega de la
   central gana a la abierta que la tablet tiene en su cola, y la abierta sale de la cola. Así una tablet vieja
   ya no reabre la caja en la nube.
5. **Si el celu se pierde antes de subir** (`EntregadoALaCentral`, `comprobarLoEntregado` en
   `comprobacion_con_la_nube_de_la_app.dart`): la tablet anota que entregó; al arrancar con internet o al volver
   internet compara sus cajas de los últimos 3 días con la nube y vuelve a encolar lo que falte.
6. **La llave** (panel de la central, "Las tablets le entregan todo a este celular", prendida de fábrica,
   `GuardadoDeLaCentral.recibeTodo`): apagada, nadie suelta nada, como la 6.9.20. **Si el 11 la prueba con el celu
   no sale bien, se apaga y el 12 anda como antes.**
7. **SQL en la nube, corrido el 11-dic:** `supabase/migrations/20261210120000_barra_cajas_no_reabrir.sql`, un
   disparador `before update` en `barra_cajas`: si a una caja cerrada le llega una versión abierta, queda la de la
   nube. Protege a los equipos viejos. Trae su prueba en un bloque que se deshace solo.

**La revisión independiente (10-dic, noche):** mientras el celu conserve su base, ningún camino pierde una fila (el
acuse sale después de guardar y de anotar la marca; la marca del celu no se saca antes de subir; la tablet suelta
solo la entrada con el mismo `updated_at`; al reconectarse manda la fiesta entera desde su base, así cualquier
central nueva la recibe). Lo que encontró y se arregló:
- **La red del celu perdido:** miraba solo 3 días y solo las cajas propias, podía sacar la marca con una entrega
  en el medio, y la marca se anotaba después de soltar. Ahora `EntregadoALaCentral` guarda **desde cuándo** y
  **cuántas veces**; `comprobarConLaMarca` mira desde la primera entrega, saca la marca solo si no hubo otra
  entrega, y lo usan las dos vueltas (VENDER y la red); `loQueHizoFueraDeSusCajas` suma lo de la encargada en cajas
  de otros y lo del repositor (`idsQueTiene`); la marca se anota **antes** de sacar nada de la cola.
- **Textos:** con lo entregado sin comparar, la cola vacía ya no dice "Todo subido" en ningún lado
  (`PalabrasDeLaSubida.de(entregado:)`, `DatosSinInternetBarra.entregado`, `AccesosBarra.entregoSinComprobar`;
  vale también después de reabrir la app); escribir algo borra el "comprobado" de antes (`escribio`); VENDER no tapa
  un error en rojo.
- **Versiones distintas:** el celu no acusa una fila que trae una columna que él no tiene.
- **La caja cerrada gana a la abierta solo si no pierde nada de ella** (`cerradaContieneLaAbierta`): si el jefe
  corrigió el cambio en ese equipo, manda lo de ese equipo y la nube no deja reabrir.
- Quedan anotados, sin arreglar (no pierden nada): la tablet dice "lo sube la central" de una caja cerrada a la
  que después se le cambió la nota (la sube la tablet al tener internet); lo que la central rechazó queda "por
  entregar"; ahora sube uno solo (el celu), y un error que no es de la red en una tanda corta esa vuelta entera
  (se reintenta).

**Compatibilidad:** una tablet vieja ignora `recibido`; una central vieja no lo manda y la tablet nueva hace lo de
siempre (`porEntregar` null). No hay migración en las PCs (la base sigue en la v90).

**Pruebas:** `test/tablets_entregan_al_celu_test.dart` (la noche de Güemes con el celu sin internet toda la noche,
la central prendida tarde, el corte de wifi, la llave, la central de antes, la marca que falla o tarda, lo
rechazado, el caso Tino, las palabras, la Prueba 0 de las tablas) y `test/entregar_al_celu_en_la_base_test.dart`
(SQLite de verdad en las dos puntas). Roturas: `tool/roturas_entregar_al_celu.txt`.

**Queda para después del 12 (de la spec):** no reenviar la fiesta entera al reconectar a la misma central (id de la
central en el `hola`), guardar en bloques de 200, `compute()` para mensajes grandes, la versión en el `hola`, la
prueba de carga a 10 veces el pico, el cierre automático de cajas de fiestas pasadas en la nube, "Listo para salir".

**Lo que le queda al usuario:** instalar la 6.9.21 en todo el 11 y probar su celu como central con una tablet, sin
internet: vender, ver "Nada por entregar · lo sube la central" en la tablet y "todo está en este celular" en el
celu; al darle internet al celu, "Lo de las cajas: todo en la nube".
