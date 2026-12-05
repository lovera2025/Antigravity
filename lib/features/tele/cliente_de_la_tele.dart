import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../barra/central/buscar_central.dart';
import '../recepcion/central/central_puerta.dart' show PuestoConectado;
import '../recepcion/central/ocupacion_de_las_teles.dart';
import '../recepcion/central/pedidos_de_la_puerta.dart';
import '../totem/services/tiempos_a_mano.dart';
import 'red_de_la_tele.dart';

/// Cómo está la Tele 2 con la Tele 1.
enum EstadoDeLaSegunda {
  /// Preguntando por el wifi dónde está la Tele 1.
  buscando,

  /// La encontró y se está conectando.
  conectando,

  /// Conectada: recibe la lista y lo que tiene que saludar.
  conectada,

  /// Tenía la lista y se cortó: sigue con la copia y vuelve a probar.
  cortada,

  /// La Tele 1 tiene otra fiesta: no es la suya.
  otraFiesta,
}

/// **La Tele 2, del lado de la Tele 2** (la tele es el tótem, 24-nov-2026).
///
/// Busca a la Tele 1 por el wifi (`BuscaCentral`, puerto
/// `kPuertoBusquedaTele`), o va a la dirección escrita a mano, y se conecta a
/// su central por `/tele?evento=<id>&n=2`. Lo que le llega:
///
/// - **Las filas de la lista de la puerta** que cambiaron, con cómo se saluda a
///   cada ingreso ([BienvenidaDeLaNoche]): la Tele 2 anota primero la
///   bienvenida ([alRecibirBienvenidas]) y después copia las filas en su base
///   ([alRecibirFilas]), así su tótem ya sabe si saludar cuando la base avisa.
/// - **Los segundos de la llegada** que eligió su recepcionista.
/// - **Quién la maneja** ("Juli") y el código del QR de los celulares.
///
/// Sin pantalla ni base: la pantalla de la tele lo escucha.
class ClienteDeLaTele extends ChangeNotifier {
  ClienteDeLaTele({
    required String eventoId,
    required this.numero,
    required this.alRecibirFilas,
    required this.alRecibirBienvenidas,
    this.alRecibirTiempos,
    this.alRecibirNombres,
    this.tiemposAlConectar,
    this.alPedirEscuela,
    this.alGirar,
    this.alRecibirLosCodigos,
    this.direccionAMano,
    WebSocketChannel Function(Uri)? abrir,
    BuscaCentral? busca,
    DateTime Function()? ahora,
    this.latido = const Duration(seconds: 5),
    this.silencioMaximo = const Duration(seconds: 15),
  })  : _eventoId = eventoId,
        _abrir = abrir ?? WebSocketChannel.connect,
        _busca = busca,
        _ahora = ahora ?? DateTime.now;

  /// La escuela que muestra esta tele. Cambia sin desconectarse
  /// ([cambiarEscuela], 25-nov-2026).
  String _eventoId;
  String get eventoId => _eventoId;
  final int numero;

  /// La Tele 1 pide que esta tele muestre otra escuela: la pidió un celular
  /// desde TU TELE, o contestó CAMBIAR ("La Tele 1 cambió a ESCUELA B").
  /// [por]: quién.
  final void Function(String eventoId, String? por)? alPedirEscuela;

  /// Un celular pidió girar esta tele: "horizontal", "vertical" o
  /// "dar_vuelta".
  final void Function(String como)? alGirar;

  /// La escuela de la Tele 1 y las que atiende, según lo último que dijo: si
  /// la Tele 1 se apaga, esta pasa a principal y atiende las dos.
  String? _escuelaDeLaTele1;
  String? get escuelaDeLaTele1 => _escuelaDeLaTele1;
  List<String> _atiende = const [];
  List<String> get atiende => _atiende;

  /// Esta tele pasa a mostrar [eventoId] (con el control, o porque se lo pidió
  /// la Tele 1): se le cuenta a la Tele 1, sin desconectarse.
  void cambiarEscuela(String eventoId, {String? por}) {
    if (eventoId == _eventoId) return;
    _eventoId = eventoId;
    _mandar({'t': 'escuela', 'evento': eventoId, 'por': ?por});
    if (!_cerrado) notifyListeners();
  }

  /// Copia las filas en la base de esta tele (`guardarDeOtraTele`).
  final Future<void> Function(List<Map<String, dynamic>> filas) alRecibirFilas;

  /// Anota cómo se saluda a cada uno, antes de copiar sus filas.
  final void Function(Map<String, BienvenidaDeLaNoche> bienvenidas)
      alRecibirBienvenidas;

  /// Los segundos de la llegada de esta tele, cambiados desde un celular.
  final void Function(TiemposAMano t)? alRecibirTiempos;

  /// **Los códigos de la Tele 1** (29-nov-2026, el salto a la Tele 2): el de los
  /// celulares y el del locutor, cada vez que llegan. Esta tele los guarda: si la Tele
  /// 1 se apaga y esta pasa a principal, prende su central con esos.
  final void Function(String codigo, String? codigoLocutor)? alRecibirLosCodigos;

  /// Copia cómo lo nombran en la base de esta tele (28-nov-2026), en la misma
  /// fila que las filas de la puerta: así un ingreso que llega después ya
  /// saluda con lo nombrado.
  final Future<void> Function(List<Map<String, dynamic>> nombres)? alRecibirNombres;

  /// Los segundos con que arranca esta tele: se le cuentan a la Tele 1, que
  /// se los muestra a los celulares de esta tele.
  final TiemposAMano? Function()? tiemposAlConectar;

  /// "192.168.0.10:8787": si está, no se busca por el wifi.
  final String? direccionAMano;

  final WebSocketChannel Function(Uri) _abrir;
  BuscaCentral? _busca;
  final DateTime Function() _ahora;
  final Duration latido;
  final Duration silencioMaximo;

  EstadoDeLaSegunda _estado = EstadoDeLaSegunda.buscando;
  EstadoDeLaSegunda get estado => _estado;

  /// Dónde está la Tele 1 (la encontrada o la escrita).
  DondeEstaLaCentral? _donde;
  DondeEstaLaCentral? get donde => _donde;

  /// El código de los celulares: con esto la Tele 2 muestra un QR que los
  /// conecta a la Tele 1 con "Tele 2" ya elegida.
  String? _codigo;
  String? get codigo => _codigo;

  /// El código del locutor de la Tele 1 (29-nov-2026): esta tele muestra también su QR.
  String? _codigoLocutor;
  String? get codigoLocutor => _codigoLocutor;

  /// Quién maneja esta tele: el celular que la ocupa (2-dic-2026).
  List<String> _manejan = const [];
  List<String> get manejan => _manejan;

  /// Quién ocupa esta tele (2-dic-2026), como lo dice la Tele 1. Null: libre.
  TeleOcupada? _ocupada;
  TeleOcupada? get ocupada => _ocupada;

  /// Los celulares de la puerta, como los manda la Tele 1 (5-dic-2026): "Celulares de la
  /// puerta" se ve en la tele que esté.
  List<PuestoConectado> _celulares = const [];
  List<PuestoConectado> get celulares => _celulares;

  /// **SACAR** un celular desde la Tele 2 (5-dic-2026): se lo pide a la Tele 1, que es la
  /// central. Sin la Tele 1 no se puede: devuelve si se mandó.
  bool sacar(String celular) {
    if (_estado != EstadoDeLaSegunda.conectada || _canal == null) return false;
    _mandar({'t': 'sacar', 'celular': celular});
    return true;
  }

  /// SACAR LOS QUE NO ESTÁN, desde la Tele 2.
  bool sacarLosQueNoEstan() {
    if (_estado != EstadoDeLaSegunda.conectada || _canal == null) return false;
    _mandar({'t': 'sacar_los_que_no_estan'});
    return true;
  }

  /// **LIBERAR ESTA TELE** desde el menú de la Tele 2 (2-dic-2026): se lo pide a la Tele 1,
  /// que tiene la lista de quién ocupa cada una. Sin la Tele 1 no se puede: devuelve si se
  /// mandó.
  bool liberar() {
    if (_estado != EstadoDeLaSegunda.conectada || _canal == null) return false;
    _mandar({'t': 'liberar'});
    return true;
  }

  /// Los ids que se copiaron de la Tele 1 esta noche: si la Tele 1 se apaga y
  /// esta pasa a principal, se suben. [copiadasDe]: por escuela (la Tele 1
  /// manda las filas de todas las que atiende).
  final copiadas = <String>{};
  final copiadasDe = <String, Set<String>>{};

  /// Lo mismo con cómo lo nombran: los ids copiados, por escuela.
  final nombresCopiadosDe = <String, Set<String>>{};

  /// Desde cuándo está cortada.
  DateTime? _desde;
  DateTime? get cortadaDesde => _desde;

  WebSocketChannel? _canal;
  StreamSubscription<dynamic>? _escucha;
  Timer? _latidos;
  Timer? _reintento;
  DateTime _ultimaNoticia = DateTime.fromMillisecondsSinceEpoch(0);
  var _intentos = 0;
  var _cerrado = false;
  var _cadena = Future<void>.value();

  /// El link del QR para los celulares de esta tele, o null si todavía no se
  /// conectó.
  String? get enlaceParaCelulares {
    final d = _donde;
    final c = _codigo;
    if (d == null || c == null) return null;
    return 'http://${d.texto}/?c=$c&t=$numero';
  }

  /// El link del QR del locutor (29-nov-2026): lleva a la Tele 1, como el de los
  /// celulares; el locutor escanea en la tele que tenga más cerca. Null sin él.
  String? get enlaceParaElLocutor {
    final d = _donde;
    final c = _codigoLocutor;
    if (d == null || c == null) return null;
    return 'http://${d.texto}/?locutor=$c';
  }

  void arrancar() {
    final aMano = direccionAMano == null
        ? null
        : DondeEstaLaCentral.deTexto(direccionAMano!);
    if (aMano != null) {
      _donde = aMano;
      _conectar();
      return;
    }
    _buscar();
  }

  void _buscar() {
    if (_cerrado) return;
    _poner(EstadoDeLaSegunda.buscando);
    final busca = _busca ??= BuscaCentral(eventoId: eventoId, puerto: kPuertoBusquedaTele);
    unawaited(busca.buscar((donde) {
      if (_cerrado || _canal != null) return;
      busca.parar();
      _donde = donde;
      _conectar();
    }));
  }

  void _conectar() {
    if (_cerrado) return;
    final donde = _donde;
    if (donde == null) return _buscar();
    _reintento?.cancel();
    _latidos?.cancel();
    unawaited(_escucha?.cancel());
    unawaited(_canal?.sink.close());
    if (_estado != EstadoDeLaSegunda.cortada) _poner(EstadoDeLaSegunda.conectando);
    final uri = Uri(
      scheme: 'ws',
      host: donde.direccion,
      port: donde.puerto,
      path: '/tele',
      queryParameters: {'evento': _eventoId, 'n': '$numero'},
    );
    final WebSocketChannel canal;
    try {
      canal = _abrir(uri);
    } catch (_) {
      _seCorto(null);
      return;
    }
    _canal = canal;
    // Si no conecta, el error llega también por `ready`: sin esto quedaba sin
    // atender en cada reintento (lo mostró el emulador el 26-nov). Lo atiende
    // el `onError` de abajo.
    unawaited(canal.ready.catchError((Object _) {}));
    _ultimaNoticia = _ahora();
    _escucha = canal.stream.listen(
      _mensaje,
      onDone: () {
        if (identical(_canal, canal)) _seCorto(canal.closeCode);
      },
      onError: (Object _) {
        if (identical(_canal, canal)) _seCorto(null);
      },
      cancelOnError: true,
    );
    _latidos = Timer.periodic(latido, (_) {
      if (!identical(_canal, canal)) return;
      if (_ahora().difference(_ultimaNoticia) > silencioMaximo) {
        unawaited(canal.sink.close());
        _seCorto(null);
        return;
      }
      _mandar({'t': 'hola'});
    });
  }

  void _seCorto(int? codigo) {
    if (_cerrado) return;
    _canal = null;
    _latidos?.cancel();
    if (codigo == 4001) {
      _poner(EstadoDeLaSegunda.otraFiesta);
    } else {
      _desde ??= _ahora();
      _poner(_estado == EstadoDeLaSegunda.conectada ||
              _estado == EstadoDeLaSegunda.cortada
          ? EstadoDeLaSegunda.cortada
          : EstadoDeLaSegunda.conectando);
    }
    _intentos++;
    final espera = Duration(seconds: _intentos < 5 ? _intentos : 5);
    // Escrita a mano: se vuelve a probar ahí. Encontrada sola: también, y si
    // falla varias veces se busca de nuevo (la Tele 1 pudo cambiar de dirección).
    _reintento = Timer(espera, () {
      if (direccionAMano == null && _intentos > 3) {
        _donde = null;
        _buscar();
      } else {
        _conectar();
      }
    });
  }

  void _mandar(Map<String, Object?> m) {
    try {
      _canal?.sink.add(jsonEncode(m));
    } catch (_) {}
  }

  void _mensaje(dynamic texto) {
    _ultimaNoticia = _ahora();
    if (texto is! String) return;
    final Object? json;
    try {
      json = jsonDecode(texto);
    } catch (_) {
      return;
    }
    if (json is! Map<String, dynamic>) return;
    switch (json['t']) {
      case 'central':
        final c = json['codigo'];
        _codigo = c is String ? c : null;
        final cl = json['codigoLocutor'];
        _codigoLocutor = cl is String && RegExp(r'^\d{4}$').hasMatch(cl) ? cl : null;
        if (_codigo != null) alRecibirLosCodigos?.call(_codigo!, _codigoLocutor);
        final e = json['evento'];
        _escuelaDeLaTele1 = e is String && e.length == 36 ? e : null;
        _leerEscuelas(json['escuelas']);
        _intentos = 0;
        _desde = null;
        _poner(EstadoDeLaSegunda.conectada);
        final t = tiemposAlConectar?.call();
        if (t != null) _mandar({'t': 'tiempos', 'tiempos': t.toJson()});
      case 'filas':
        _recibirFilas(json);
      case 'nombres':
        _recibirNombres(json);
      case 'tiempos':
        final t = TiemposAMano.fromJson(json['tiempos']);
        if (t != null) alRecibirTiempos?.call(t);
      case 'maneja':
        final n = json['nombres'];
        _manejan = n is List ? [for (final x in n) if (x is String) x] : const [];
        _ocupada = TeleOcupada.fromJson(json['ocupa']);
        if (!_cerrado) notifyListeners();
      case 'celulares':
        final lista = json['lista'];
        _celulares = [
          if (lista is List)
            for (final x in lista) ?PuestoConectado.fromJson(x),
        ];
        if (!_cerrado) notifyListeners();
      case 'escuelas':
        _leerEscuelas(json['escuelas']);
      case 'escuela':
        // La Tele 1 pide que esta tele pase a otra escuela (25-nov-2026).
        final e = json['evento'];
        final por = json['por'];
        if (e is! String || e.length != 36 || e == _eventoId) return;
        _eventoId = e;
        alPedirEscuela?.call(e, por is String ? por : null);
        if (!_cerrado) notifyListeners();
      case 'girar':
        final como = json['como'];
        if (como is String) alGirar?.call(como);
    }
  }

  void _leerEscuelas(Object? lista) {
    if (lista is! List) return;
    _atiende = [for (final x in lista) if (x is String && x.length == 36) x];
    // La primera es la de la Tele 1.
    if (_atiende.isNotEmpty) _escuelaDeLaTele1 = _atiende.first;
  }

  /// De a una tanda por vez, en el orden en que llegaron: primero cómo se
  /// saluda, después las filas.
  void _recibirFilas(Map<String, dynamic> m) {
    final filas = m['filas'];
    if (filas is! List) return;
    final lista = [
      for (final f in filas)
        if (f is Map<String, dynamic>) f,
    ];
    final ahora = _ahora();
    final crudas = m['bienvenidas'];
    final bienvenidas = <String, BienvenidaDeLaNoche>{};
    if (crudas is Map) {
      for (final e in crudas.entries) {
        final b = BienvenidaDeLaNoche.fromJson(e.value, ahora);
        if (b != null) bienvenidas['${e.key}'] = b;
      }
    }
    _cadena = _cadena.then((_) async {
      if (_cerrado) return;
      alRecibirBienvenidas(bienvenidas);
      try {
        await alRecibirFilas(lista);
        for (final f in lista) {
          final id = f['id'];
          if (id is! String) continue;
          copiadas.add(id);
          final evento = f['evento_id'];
          (copiadasDe[evento is String ? evento : _eventoId] ??= <String>{}).add(id);
        }
      } catch (e) {
        debugPrint('La Tele 2 no pudo copiar la lista: $e');
      }
    });
  }

  /// Cómo lo nombran, en la misma fila que las filas de la puerta.
  void _recibirNombres(Map<String, dynamic> m) {
    final recibir = alRecibirNombres;
    final nombres = m['nombres'];
    if (recibir == null || nombres is! List) return;
    final lista = [
      for (final n in nombres)
        if (n is Map<String, dynamic>) n,
    ];
    if (lista.isEmpty) return;
    _cadena = _cadena.then((_) async {
      if (_cerrado) return;
      try {
        await recibir(lista);
        for (final n in lista) {
          final id = n['id'];
          final evento = n['evento_id'];
          if (id is! String) continue;
          (nombresCopiadosDe[evento is String ? evento : _eventoId] ??= <String>{}).add(id);
        }
      } catch (e) {
        debugPrint('La Tele 2 no pudo copiar cómo lo nombran: $e');
      }
    });
  }

  void _poner(EstadoDeLaSegunda e) {
    _estado = e;
    if (!_cerrado) notifyListeners();
  }

  @override
  void dispose() {
    _cerrado = true;
    _reintento?.cancel();
    _latidos?.cancel();
    _busca?.parar();
    unawaited(_escucha?.cancel());
    unawaited(_canal?.sink.close());
    super.dispose();
  }
}
