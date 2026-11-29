/// **El salto solo a la Tele 2** (29-nov-2026, pedido del usuario: "que nadie tenga que
/// escanear de nuevo"). La regla, sin red ni pantalla; la usan la página del celular de
/// la puerta (`ClienteCentral`) y la del locutor (`ClienteLocutor`).
///
/// La noche: mientras la Tele 2 está conectada a la Tele 1, la Tele 1 les dice a los
/// celulares y al locutor dónde está (`{'t':'respaldo','dir':…}`). La Tele 2 guarda los
/// códigos de la Tele 1 (los de los celulares y el del locutor) y, al PASAR A PRINCIPAL,
/// prende su central con esos mismos códigos. Si la Tele 1 se apaga, después de [espera]
/// sin ella la página prueba una vez la Tele 1 y otra la Tele 2 (en los puertos de la
/// central, de a uno): atiende la primera que conteste. Si es la Tele 2, se recarga desde
/// ella con lo que necesita en el link, así una recarga posterior no busca a la Tele 1.
///
/// El chat de antes del salto no se copia: vivía en la memoria de la Tele 1.
class SaltoALaTele2 {
  SaltoALaTele2({List<int> Function()? puertos}) : _puertos = puertos ?? (() => kPuertosDeLaTele2);

  /// Cuánto se espera a la Tele 1 antes de probar la Tele 2: un corte de wifi corto
  /// no tiene por qué mandar a nadie a otra tele.
  static const espera = Duration(seconds: 20);

  /// Dónde puede escuchar la central de la Tele 2: los mismos puertos que prueba
  /// `CentralPuerta.arrancar` (8787 a 8796; en otra tele, casi siempre el primero).
  static const kPuertosDeLaTele2 = [8787, 8788, 8789, 8790, 8791, 8792, 8793, 8794, 8795, 8796];

  /// En el link de la Tele 2: la página viene de la Tele 1 (para el cartel de llegada).
  static const marcaDelLink = 'de_la_tele1';

  final List<int> Function() _puertos;

  /// La dirección de la Tele 2 (sin puerto), o null si no hay Tele 2 esta noche.
  String? respaldo;

  /// Desde cuándo no hay conexión, o null si está conectado.
  DateTime? cortadaDesde;

  /// La Tele 2 contestó con otro código (nunca se enganchó a la Tele 1): no se la prueba
  /// más (cada intento contaba como un código equivocado y la central frenaba al celular).
  bool tele2Descartada = false;

  var _vuelta = 0;

  /// Si [dir] sirve como dirección de la Tele 2: una IPv4 del wifi del salón. La
  /// central escucha en IPv4, así que la que ve la Tele 1 lo es (a veces con
  /// `::ffff:` adelante). Lo demás no se usa: va dentro de un link.
  static String? direccionValida(Object? dir) {
    if (dir is! String) return null;
    var d = dir.trim();
    if (d.startsWith('::ffff:')) d = d.substring(7);
    final partes = d.split('.');
    if (partes.length != 4) return null;
    for (final p in partes) {
      final n = int.tryParse(p);
      if (n == null || n < 0 || n > 255 || p.isEmpty || p.length > 3) return null;
    }
    return d;
  }

  /// Si está esperando a la Tele 2: hay respaldo y la Tele 1 falta hace más de [espera].
  bool esperandoALaTele2(DateTime ahora) {
    final desde = cortadaDesde;
    return respaldo != null && desde != null && ahora.difference(desde) >= espera;
  }

  /// A dónde se conecta en el próximo intento: [servidor] (la Tele 1, de donde vino la
  /// página) o, esperando a la Tele 2, una vez cada una.
  Uri destino(Uri servidor, DateTime ahora) {
    final r = respaldo;
    if (r == null || tele2Descartada || !esperandoALaTele2(ahora)) {
      _vuelta = 0;
      return servidor;
    }
    final v = _vuelta++;
    if (v.isEven) return servidor;
    // El primero (8787, donde abre casi siempre una tele) en cada otra vuelta; los demás, de a
    // uno en las que quedan.
    final puertos = _puertos();
    final k = v ~/ 2;
    final puerto = puertos.isEmpty
        ? servidor.port
        : (k.isEven || puertos.length == 1)
            ? puertos.first
            : puertos[1 + (k ~/ 2) % (puertos.length - 1)];
    return Uri(scheme: servidor.scheme, host: r, port: puerto, path: '/');
  }

  /// Si [destino] no es la Tele 1 (de donde vino la página).
  static bool esOtraTele(Uri destino, Uri servidor) =>
      destino.host != servidor.host || destino.port != servidor.port;

  /// "Tu tele" de un celular después del salto. En la Tele 2 hecha principal su propia
  /// escuela es la 1 y la de la Tele 1 que se apagó pasa a la 2 ("sin tele",
  /// `CentralPuerta.atenderSinTele`): **cada celular vuelve a su escuela**. "Las dos"
  /// sigue igual.
  static int teleDespuesDelSalto(int? tele) => switch (tele) {
        2 => 1,
        0 => 0,
        _ => 2,
      };

  /// La página del celular de la puerta, servida por la Tele 2, con lo que hace falta
  /// para seguir siendo el mismo puesto: lo guardado en el navegador es de cada
  /// dirección, y en la Tele 2 empieza vacío.
  static Uri paginaDelCelular(
    Uri destino, {
    required String codigo,
    required String nombre,
    required String celular,
    required int? tele,
  }) =>
      destino.replace(
        scheme: destino.scheme == 'wss' ? 'https' : (destino.scheme == 'ws' ? 'http' : destino.scheme),
        path: '/',
        queryParameters: {
          'c': codigo,
          't': '${teleDespuesDelSalto(tele)}',
          'p': nombre,
          'id': celular,
          marcaDelLink: '1',
        },
      );

  /// La página del locutor, servida por la Tele 2.
  static Uri paginaDelLocutor(Uri destino, {required String codigo, required String celular}) =>
      destino.replace(
        scheme: destino.scheme == 'wss' ? 'https' : (destino.scheme == 'ws' ? 'http' : destino.scheme),
        path: '/',
        queryParameters: {'locutor': codigo, 'id': celular, marcaDelLink: '1'},
      );
}
