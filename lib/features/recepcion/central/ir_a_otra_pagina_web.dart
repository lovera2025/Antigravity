import 'dart:js_interop';

@JS('location')
external _Ubicacion get _ubicacion;

extension type _Ubicacion(JSObject _) implements JSObject {
  @JS('replace')
  external void reemplazar(JSString url);
}

/// La página se abre desde [destino] y reemplaza a la de ahora: si después se
/// recarga, se recarga desde ahí (la Tele 1 ya no está).
void irAOtraPagina(Uri destino) {
  try {
    _ubicacion.reemplazar(destino.toString().toJS);
  } catch (_) {}
}

@JS('history')
external _Historia get _historia;

extension type _Historia(JSObject _) implements JSObject {
  @JS('replaceState')
  external void reemplazarEstado(JSAny? estado, JSString titulo, JSString url);
}

/// **Cambia la dirección que se ve sin recargar la página** (2-dic-2026): después de un
/// escaneo se saca la tele del link, así recargar la página no vuelve a tomar la tele.
void cambiarLaDireccionSinRecargar(Uri nueva) {
  try {
    _historia.reemplazarEstado(null, ''.toJS, nueva.toString().toJS);
  } catch (_) {}
}

@JS('sessionStorage')
external _Almacen get _almacenDeLaPestana;

extension type _Almacen(JSObject _) implements JSObject {
  @JS('getItem')
  external JSString? leer(JSString clave);
  @JS('setItem')
  external void guardar(JSString clave, JSString valor);
}

/// **El id de esta pestaña del navegador** (2-dic-2026): se guarda en la pestaña
/// (`sessionStorage`), así una recarga (el navegador la recarga al volver, o el salto a la
/// Tele 2) sigue siendo la misma pestaña, y otra pestaña del mismo celular es otra. Sin
/// dónde guardarlo, [nueva].
String pestanaDeEstaPagina(String nueva) {
  try {
    final clave = 'puesto_pestana'.toJS;
    final guardada = _almacenDeLaPestana.leer(clave)?.toDart;
    if (guardada != null && guardada.isNotEmpty) return guardada;
    _almacenDeLaPestana.guardar(clave, nueva.toJS);
  } catch (_) {}
  return nueva;
}
