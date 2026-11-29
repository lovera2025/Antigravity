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
