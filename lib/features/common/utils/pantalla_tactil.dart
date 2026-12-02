import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// **Si este aparato se maneja con el dedo y abre un teclado en pantalla** (2-dic-2026): la
/// tablet, el celular y la página de la web. En la PC no.
///
/// Con el teclado en pantalla, un buscador que toma el foco solo (al abrir, o al cerrarse un
/// cartel) abre el teclado sin que nadie lo pida y tapa la lista. Las pruebas lo reemplazan:
/// en `flutter test` `Platform` dice Windows.
final pantallaTactilProvider = Provider<bool>((ref) {
  if (kIsWeb) return true;
  try {
    return Platform.isAndroid || Platform.isIOS;
  } catch (_) {
    return false;
  }
});
