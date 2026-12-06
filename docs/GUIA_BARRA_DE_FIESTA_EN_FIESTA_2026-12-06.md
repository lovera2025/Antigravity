# La barra de fiesta en fiesta (diciembre 2026, desde la 6.9.15)

Lo que queda de una fiesta pasa sola a la siguiente: lo tildado, los precios, el precio de lista, las recetas, el
recargo y **el stock que quedó**. Esto sigue así hasta que haya que comprar todo de nuevo.

## Antes de cada fiesta (el jefe, en modo jefe)

1. Abrí **BARRA** y elegí la fiesta. Si no es la que aparece, usá CAMBIAR DE FIESTA.
2. Si la fiesta está vacía, **se carga sola**. Arriba dice de dónde vino: "Esta fiesta arrancó con lo que quedó
   de …".
   - Si dice **"va a arrancar con lo que quede de X, después de su noche"**: la fiesta anterior todavía no terminó.
     Volvé a entrar desde el mediodía siguiente a esa fiesta.
   - Si dice **"X tiene N cajas con ventas sin cerrar"**: cerrá esas cajas, esperá a que suban y volvé a entrar.
3. En **PRECIOS**, revisá:
   - **las botellas de los tragos** (el aviso dice "contá las botellas…, es un cálculo"): contalas y escribí lo que
     hay de verdad;
   - **si compraste mercadería**: sumala con ENTRÓ MERCADERÍA (en STOCK) o escribiendo el número en PRECIOS;
   - lo que no va, destildalo; si cambió un precio, cambialo.

   Después tocá **GUARDAR CAMBIOS**.
4. Desde que la fiesta tiene precios, las cajeras la ven en sus tablets.

## Los días de dos fiestas (sábado 12 y sábado 19)

1. Entrá primero a **una** de las dos (BARRA abre sola en la primera). Esa arranca con **todo**, y el aviso dice:
   "Ese día también está …: acá dejá solo lo que llevás a esta fiesta".
2. **En PRECIOS de esa fiesta, dejá solo lo que llevás ahí** y tocá GUARDAR CAMBIOS.
3. **Recién después** cambiá a la otra fiesta. Arranca sola con **el resto**: lo que quedó menos lo que se llevó la
   primera.
4. Si cambiaste antes de bajar los números, la otra arranca con poco o con 0. Corregí los números a mano en PRECIOS de
   la otra.
5. La fiesta que sigue a ese día junta lo que quedó en las dos.

## Después de cada fiesta

- Que **se cierren todas las cajas** y que **suba todo**. Con la central en tu celular, sube cuando hay internet.
- La fiesta siguiente arranca con lo que quedó. Si algo llegó tarde, en PRECIOS de la fiesta nueva está **COPIAR DE
  OTRA FIESTA**: trae de nuevo lo que quedó.

## Diciembre, fiesta por fiesta

| Fiesta | Arranca con | Se carga sola desde |
|---|---|---|
| Rotonda (dom 6) | lo que quedó de la Técnica | ya, cuando instales la 6.9.15 |
| Güemes (lun 7) | lo que quedó de Rotonda | lunes 7 al mediodía, con las cajas de Rotonda cerradas y subidas |
| Gregoria Morales y Buena Vista (sáb 12) | lo que quedó de Güemes, repartido | martes 8 al mediodía |
| Nacional (vie 18) | lo que quedó en las dos del 12, sumado | domingo 13 al mediodía |
| Sagrado Corazón y Puerto Viejo (sáb 19) | lo que quedó de Nacional, repartido | **sábado 19 al mediodía** (Nacional es la noche anterior) |
| Normal (sáb 26) | lo que quedó en las dos del 19, sumado | domingo 20 al mediodía |

El 19 es el día justo: la barra del 19 se carga sola recién desde el mediodía, y antes las cajas de Nacional tienen
que estar cerradas y subidas.

## Cómo se comprobó

`tool/calendario_de_diciembre_test.dart` recorre diciembre entero en memoria, sin base ni nube:
- ventas cada noche, incluido el trago con su receta por cc;
- mercadería cargada a mano en Rotonda y en Gregoria Morales;
- lo bajado a mano en la primera fiesta del 12 y en la primera del 19.

El agua arranca con 678 → 578 → 500 / 200 → 230 → 200 / 80 → 20. Lo tildado, los precios y la receta llegan hasta
Normal.
