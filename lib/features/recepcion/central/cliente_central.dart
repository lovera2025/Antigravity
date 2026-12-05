import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../models/totem_config.dart';
import '../../plano/modelo/armado_salon.dart';
import '../../totem/services/tiempos_a_mano.dart';
import '../chat/chat_del_puesto.dart';
import '../chat/mensaje_de_puesto.dart';
import '../services/como_lo_nombran.dart';
import '../services/plano_de_la_puerta.dart';
import '../services/puerta_del_evento.dart';
import 'ir_a_otra_pagina.dart';
import 'ocupacion_de_las_teles.dart';
import 'pedidos_de_la_puerta.dart';
import 'salto_a_la_tele_2.dart';

/// El celular de la puerta, del lado del celular: se conecta a la central
/// (`CentralPuerta`) por el wifi del router, recibe la lista y le manda lo que
/// se ingresa.
///
/// - **Lo que se toca se ve al instante**, aunque la respuesta tarde: hasta que
///   la central contesta, la lista se muestra con eso puesto ([puerta]).
/// - **Sin conexión con la central se sigue marcando.** Lo marcado queda en el
///   celular ([pendientes], guardado, por si se cierra el navegador) y se manda
///   solo al volver, en el orden en que se tocó y diciendo cuánto hace: así la
///   central sabe si todavía se saluda en el tótem.
/// - **La central decide.** Si otro celular ya lo había ingresado, contesta "ya
///   ingresó a las 22:41 · Pato" y eso es lo que se dice ([avisos]).
///
/// Sin pantalla: la pantalla del celular (`PantallaPuesto`) lo escucha.
class ClienteCentral extends ChangeNotifier {
  ClienteCentral({
    required this.servidor,
    required GuardadoDelCelular guardado,
    DateTime Function()? ahora,
    WebSocketChannel Function(Uri)? abrir,
    this.latido = const Duration(seconds: 5),
    this.silencioMaximo = const Duration(seconds: 12),
    this.pausa = const Duration(seconds: 1),
    List<int> Function()? puertosDeLaTele2,
    void Function(Uri)? irA,
  })  : _guardado = guardado,
        _ahora = ahora ?? DateTime.now,
        _abrir = abrir ?? WebSocketChannel.connect,
        _salto = SaltoALaTele2(puertos: puertosDeLaTele2),
        _irA = irA ?? irAOtraPagina;

  /// La dirección de la central: la misma de la que se bajó la página.
  final Uri servidor;

  // ── El salto a la Tele 2 (29-nov-2026) ─────────────────────────────────────

  final SaltoALaTele2 _salto;
  final void Function(Uri) _irA;

  /// A dónde se conecta ahora: null es [servidor] (la Tele 1, o la notebook).
  Uri? _destino;
  var _seFue = false;

  /// La página vino de la Tele 1, que se apagó: el cartel de "Ahora estás en la Tele 2".
  bool llegoDeLaTele1 = false;

  /// Sin la Tele 1 hace más de 20 s y con una Tele 2 esa noche: la página la está
  /// buscando, sin que nadie escanee.
  bool get esperandoALaTele2 => _salto.esperandoALaTele2(_ahora());

  /// La Tele 2 contestó, pero con otro código (nunca se conectó a la Tele 1 esa
  /// noche): ahí sí hay que escanear su QR.
  bool get tele2ConOtroCodigo => _tele2ConOtroCodigo;
  var _tele2ConOtroCodigo = false;

  /// Desde cuándo está sin conexión, o null.
  DateTime? get cortadaDesde => _salto.cortadaDesde;

  /// Ya conectado a la Tele 2 y sin nada por mandar: la página se recarga desde ella
  /// (con el nombre, el código, el id y su escuela en el link), así una recarga
  /// después no busca a la Tele 1. Lo marcado sin conexión se manda antes.
  void _quizasIrseALaTele2() {
    final d = _destino;
    if (d == null || _seFue || !SaltoALaTele2.esOtraTele(d, servidor)) return;
    if (_estado != EstadoDelPuesto.conectado || _pendientes.isNotEmpty) return;
    final codigo = _codigo;
    final nombre = _nombre;
    if (codigo == null || nombre == null) return;
    _seFue = true;
    _irA(SaltoALaTele2.paginaDelCelular(d, codigo: codigo, nombre: nombre, celular: _celular, tele: _tele));
  }
  final GuardadoDelCelular _guardado;
  final DateTime Function() _ahora;
  final WebSocketChannel Function(Uri) _abrir;

  /// Cada cuánto se le pregunta a la central si sigue ahí.
  final Duration latido;

  /// Sin noticias de la central en este tiempo, se da la conexión por caída.
  final Duration silencioMaximo;

  /// La espera entre reintentos: una vez, dos, hasta cinco. Un pedido que la
  /// central no pudo hacer se vuelve a mandar a las tres.
  final Duration pausa;

  EstadoDelPuesto _estado = EstadoDelPuesto.cargando;
  EstadoDelPuesto get estado => _estado;

  String _celular = '';
  String? _nombre;
  String? _codigo;

  // ── Quién ocupa cada tele (2-dic-2026) ────────────────────────────────────

  /// Esta pestaña del navegador: cada vez que se abre la página es otra. Una pestaña vieja
  /// de este celular que se despierta no le saca la tele a la que se está usando.
  final String _pestana = pestanaDeEstaPagina(const Uuid().v4());

  /// La próxima conexión toma la tele: se escaneó su QR, se eligió en TU TELE sin conexión,
  /// o VOLVER A TOMAR. Se apaga al llegar a la central.
  var _tomarAlConectar = false;

  /// USAR ESTA (la pestaña): la próxima conexión saca a la otra pestaña.
  var _usarAlConectar = false;

  /// **Se escaneó un QR** (el de la tele o el de Recepción, 5-dic-2026): la próxima conexión
  /// lo dice, y un celular sacado desde la tele vuelve a entrar. Se apaga al llegar.
  var _escaneoAlConectar = false;

  /// De qué arranque de la central es la lista que se tiene (5-dic-2026): con otro, las
  /// versiones se vuelven a contar desde cero.
  String? _sesion;

  /// DESVINCULARME: este celular se fue y no se vuelve a conectar solo.
  var _soltado = false;

  /// La tele que le tomaron (otro celular escaneó su QR) o liberó la tele, o null.
  int? _perdio;
  int? get teleQuePerdio => _perdio;

  /// Quién la tomó; null si la liberó la tele.
  String? _perdioPor;
  String? get quienLaTomo => _perdioPor;

  /// El id de este celular (la central lo usa para decir quién ocupa cada tele).
  String get celular => _celular;

  /// Quién ocupa la tele [n], o null si está libre (o la central no lo dice).
  TeleOcupada? ocupadaDe(int n) => teles.where((t) => t.numero == n).firstOrNull?.ocupada;

  /// Si la tele [n] la ocupa este celular.
  bool laOcupo(int n) {
    final o = ocupadaDe(n);
    return o != null && o.celular == celular;
  }

  /// **VOLVER A TOMAR LA TELE**: se la habían tomado o la liberó la tele. Ya conectado, en el
  /// momento; sin conexión, al volver.
  void volverATomar() {
    if (_estado == EstadoDelPuesto.conectado && _canal != null) {
      _mandar({'t': 'tomar'});
    } else {
      _tomarAlConectar = true;
      reconectar();
    }
  }

  /// USAR ESTA: este celular se abrió en otra pestaña y se sigue en esta.
  void usarEsta() {
    _usarAlConectar = true;
    reconectar();
  }

  /// **DESVINCULARME** (2-dic-2026): la tele queda libre y este celular se olvida del código,
  /// el nombre y la tele, así no se vuelve a conectar solo y el próximo escaneo pide el nombre
  /// de nuevo. Con algo sin mandar no se hace (no se pierde ningún ingreso): devuelve qué
  /// decir. Null: hecho.
  Future<String?> desvincularme() async {
    final faltan = _pendientes.length;
    if (faltan > 0) {
      return faltan == 1
          ? 'Hay 1 cosa sin mandar a la tele: esperá que se mande.'
          : 'Hay $faltan cosas sin mandar a la tele: esperá que se manden.';
    }
    // Sin conexión, la tele no se enteraría y quedaría ocupada (revisión del 2-dic).
    if (_estado != EstadoDelPuesto.conectado || _canal == null) {
      return 'Sin conexión con la tele: esperá que vuelva para desvincularte.';
    }
    _mandar({'t': 'soltar'});
    _soltado = true;
    _reintento?.cancel();
    _latidos?.cancel();
    final canal = _canal;
    _canal = null;
    unawaited(_escucha?.cancel());
    unawaited(canal?.sink.close());
    _codigo = null;
    _nombre = null;
    _tele = null;
    _perdio = null;
    _perdioPor = null;
    // Lo de la tele ya no es de este celular: ni la lista ni quién ocupa cada una.
    _teles = const [];
    _lista = null;
    _puertaArmada = null;
    _sucia = true;
    await _guardado.guardar(_kCodigo, null);
    await _guardado.guardar(_kNombre, null);
    await _guardado.guardar(_kTele, null);
    _poner(EstadoDelPuesto.desvinculado);
    return null;
  }
  String? get nombre => _nombre;
  String? get codigo => _codigo;

  String? _eventoId;
  String? get eventoId => _eventoId;

  /// "ESCUELA NORMAL — Egresados (12/12) · masivo", como lo nombra la PC.
  String? _titulo;
  String? get titulo => _titulo;

  Map<String, dynamic>? _lista;
  var _version = 0;
  Map<String, String> _por = const {};

  /// Los segundos de la llegada de esa noche, como los tiene la PC. Null si la
  /// central no los mandó (una PC con la versión de antes). Con dos teles, los
  /// de la tele de este celular.
  TiemposAMano? _tiempos;
  TiemposAMano? get tiempos {
    final t = _tele;
    if (t != null && t != 1 && t != kLasDosTeles) {
      return _tiemposTeles[t] ?? _tiempos;
    }
    return _tiempos;
  }

  /// Los de las otras teles (la 2), como los manda la Tele 1.
  Map<int, TiemposAMano> _tiemposTeles = const {};

  // ── "Tu tele" (la tele es el tótem, 24-nov-2026) ──────────────────────────

  /// La tele de este celular: lo que se marca acá se saluda en esa. Null: la
  /// central es una notebook, o este celular todavía no eligió.
  int? _tele;
  int? get tele => _tele;

  /// Las teles de la noche, si la central es una tele: la 1 y la 2, con quién
  /// maneja cada una. Vacía con la central en una notebook.
  List<TeleDelCelular> _teles = const [];
  List<TeleDelCelular> get teles => _teles;

  /// "Tele 1" si la central es la Tele 1; null si es la PC.
  String? _central;

  /// "la PC" o "la Tele 1": "Conectado a la Tele 1".
  String get central => _central == null ? 'la PC' : 'la $_central';

  /// Elige la tele de este celular: desde ahora, lo que se marca acá se saluda
  /// en esa ([kLasDosTeles]: en las dos).
  Future<void> elegirTele(int n) async {
    if (!esTeleValida(n)) return;
    _tele = n;
    // Elegirla es tomarla (2-dic-2026): sin conexión, al volver. Si le habían tomado otra, el
    // cartel se va: ahora está en esta (revisión del 2-dic: quedaba tapando la lista).
    if (_estado != EstadoDelPuesto.conectado || _canal == null) _tomarAlConectar = true;
    _sinCartel();
    // La pregunta era para la otra tele (revisión del 26-nov).
    if (_pregunta != null && _pregunta!.tele != n) _pregunta = null;
    await _guardado.guardar(_kTele, '$n');
    _mandar({'t': 'tele', 'n': n});
    if (!_cerrado) notifyListeners();
  }

  /// Saca el cartel "te tomaron la tele".
  void _sinCartel() {
    _perdio = null;
    _perdioPor = null;
  }

  void _recibirTeles(Map<String, dynamic> m) {
    final lista = m['lista'];
    if (lista is! List) return;
    _teles = [
      for (final j in lista)
        if (j is Map && j['n'] is int)
          TeleDelCelular(
            numero: j['n'] as int,
            conectada: j['conectada'] == true,
            manejan: [
              if (j['maneja'] is List)
                for (final x in j['maneja'] as List)
                  if (x is String) x,
            ],
            evento: j['evento'] is String ? j['evento'] as String : null,
            titulo: j['titulo'] is String ? j['titulo'] as String : null,
            sinTele: j['sinTele'] == true,
            ocupada: TeleOcupada.fromJson(j['ocupa']),
          ),
    ];
    // La volvió a tomar (o la recuperó al volver): el cartel se va.
    final perdio = _perdio;
    if (perdio != null && laOcupo(perdio)) {
      _perdio = null;
      _perdioPor = null;
    }
    final escuelas = m['escuelas'];
    _escuelas = [
      if (escuelas is List)
        for (final e in escuelas)
          if (e is Map && e['id'] is String && e['titulo'] is String)
            EscuelaDelCelular(e['id'] as String, e['titulo'] as String),
    ];
    _lasDos = m['lasDos'] != false;
    if (!_cerrado) notifyListeners();
  }

  // ── TU TELE: la escuela y el giro, desde el celular (25-nov-2026) ─────────

  /// Las escuelas que se pueden poner en una tele (las que vienen).
  List<EscuelaDelCelular> _escuelas = const [];
  List<EscuelaDelCelular> get escuelas => _escuelas;

  /// Si "Las dos" se puede elegir: solo con la misma escuela en las dos.
  bool _lasDos = true;
  bool get lasDosSePuede => _lasDos;

  /// La tele sobre la que se actúa desde TU TELE: la de este celular ("Las
  /// dos", o sin elegir: la Tele 1).
  int get teleQueManeja {
    final t = _tele;
    return t == null || t == kLasDosTeles ? 1 : t;
  }

  /// CAMBIAR LA ESCUELA de la tele [tele], sin PIN: la tele la cambia y sus
  /// celulares pasan solos. Devuelve si se mandó (sin conexión no).
  bool cambiarEscuela(int tele, String eventoId) {
    if (_estado != EstadoDelPuesto.conectado || _canal == null) return false;
    _mandar({'t': 'escuela', 'tele': tele, 'evento': eventoId});
    return true;
  }

  /// GIRAR la tele [tele]: "horizontal", "vertical" o "dar_vuelta".
  bool girarTele(int tele, String como) {
    if (_estado != EstadoDelPuesto.conectado || _canal == null) return false;
    _mandar({'t': 'girar', 'tele': tele, 'como': como});
    return true;
  }

  /// "La Tele 1 cambió a ESCUELA B · MANTENER · CAMBIAR": la que está
  /// esperando respuesta, si hay.
  PreguntaDeLaTele? _pregunta;
  PreguntaDeLaTele? get pregunta => _pregunta;

  /// Contesta la pregunta: vale la primera respuesta de todos los celulares de
  /// esta tele. Sin conexión no se manda y la pregunta queda (revisión del
  /// 26-nov): devuelve si se mandó.
  bool contestar({required bool cambiar}) {
    final p = _pregunta;
    if (p == null) return false;
    if (_canal == null || _estado != EstadoDelPuesto.conectado) return false;
    _mandar({'t': 'contesta', 'id': p.id, 'cambiar': cambiar});
    _pregunta = null;
    if (!_cerrado) notifyListeners();
    return true;
  }

  void _recibirPregunta(Map<String, dynamic> m) {
    final id = m['id'];
    final texto = m['texto'];
    final evento = m['evento'];
    final tele = m['tele'];
    if (id is! String || texto is! String || evento is! String) return;
    _pregunta = PreguntaDeLaTele(id: id, texto: texto, evento: evento, tele: tele is int ? tele : null);
    if (!_cerrado) notifyListeners();
  }

  void _cerrarPregunta(Map<String, dynamic> m) {
    if (_pregunta?.id == m['id']) _pregunta = null;
    final texto = m['texto'];
    if (texto is String && texto.isNotEmpty && !_avisos.isClosed) _avisos.add(texto);
    if (!_cerrado) notifyListeners();
  }

  final _pendientes = <PedidoPendiente>[];
  List<PedidoPendiente> get pendientes => List.unmodifiable(_pendientes);

  /// Los que la central ya contestó pero todavía no están en la lista que
  /// mandó: se siguen mostrando hasta que llegue una más nueva.
  final _confirmados = <(PedidoPendiente, int)>[];
  final _enCamino = <String>{};

  /// Cuántos se mandaron al volver la conexión, para decirlo un rato.
  int _seMandaron = 0;
  int get seMandaron => _seMandaron;
  Timer? _borrarSeMandaron;

  final _avisos = StreamController<String>.broadcast();

  /// Lo que la central contestó cuando no hizo lo que se pidió: "PÉREZ, JUAN ya
  /// ingresó a las 22:41 · Pato.".
  Stream<String> get avisos => _avisos.stream;

  final _hechos = StreamController<String>.broadcast();

  /// Lo que la central confirmó de una silla: "Silla sumada a la mesa 13 de
  /// GÓMEZ, ANA.". Una anotada sin conexión se confirma al volver, y así no
  /// queda dicho "se manda al volver" cuando ya se mandó.
  Stream<String> get hechos => _hechos.stream;

  WebSocketChannel? _canal;
  StreamSubscription<dynamic>? _escucha;
  Timer? _reintento;
  Timer? _latidos;
  DateTime _ultimaNoticia = DateTime.fromMillisecondsSinceEpoch(0);
  var _intentos = 0;
  var _cerrado = false;

  PuertaDelEvento? _puertaArmada;
  var _sucia = true;

  // ── Desde afuera ──────────────────────────────────────────────────────────

  /// Lee lo guardado y, si ya se sabe el nombre, se conecta. [codigoDelEnlace]
  /// es el que trae el QR (`?c=4821`); [teleDelEnlace], la tele del QR que se
  /// escaneó (`&t=2`).
  ///
  /// Desde la Tele 2 (29-nov-2026, el salto): [celularDelEnlace] y [nombreDelEnlace] traen
  /// el mismo puesto que estaba en la Tele 1 (lo guardado en el navegador es de cada
  /// dirección), y [deLaTele1] prende el cartel de llegada.
  ///
  /// [tomar] (2-dic-2026): se escaneó el QR de una tele: la toma aunque la tenga otro
  /// celular (el último que escanea manda).
  Future<void> iniciar({
    String? codigoDelEnlace,
    String? teleDelEnlace,
    String? celularDelEnlace,
    String? nombreDelEnlace,
    bool deLaTele1 = false,
    bool tomar = false,
    bool escaneo = false,
  }) async {
    final celularDelLink = celularDelEnlace?.trim() ?? '';
    if (celularDelLink.isNotEmpty && celularDelLink.length <= 64) {
      _celular = celularDelLink;
      await _guardado.guardar(_kCelular, _celular);
    } else {
      _celular = await _guardado.leer(_kCelular) ?? '';
    }
    if (_celular.isEmpty) {
      _celular = const Uuid().v4();
      await _guardado.guardar(_kCelular, _celular);
    }
    final nombreDelLink = nombreDelEnlace?.trim() ?? '';
    if (nombreDelLink.isNotEmpty && nombreDelLink.length <= 40) {
      await _guardado.guardar(_kNombre, nombreDelLink);
    }
    llegoDeLaTele1 = deLaTele1;
    _escaneoAlConectar = escaneo || tomar;
    // El salto a la Tele 2 recarga la misma pestaña: sigue siendo la que se usa.
    if (deLaTele1) _usarAlConectar = true;
    _nombre = await _guardado.leer(_kNombre);
    final teleDelQr = int.tryParse(teleDelEnlace ?? '');
    if (teleDelQr != null && esTeleValida(teleDelQr)) {
      _tele = teleDelQr;
      _tomarAlConectar = tomar;
      await _guardado.guardar(_kTele, '$teleDelQr');
    } else {
      final guardada = int.tryParse(await _guardado.leer(_kTele) ?? '');
      _tele = guardada != null && esTeleValida(guardada) ? guardada : null;
    }
    if (codigoDelEnlace != null && _esCodigo(codigoDelEnlace)) {
      _codigo = codigoDelEnlace;
      await _guardado.guardar(_kCodigo, _codigo);
    } else {
      _codigo = await _guardado.leer(_kCodigo);
    }
    _pendientes
      ..clear()
      ..addAll(PedidoPendiente.listaDesdeTexto(await _guardado.leer(_kPendientes)));
    _sucia = true;
    if (_faltaAlgo) {
      _poner(EstadoDelPuesto.faltanDatos);
      return;
    }
    _conectar();
  }

  bool get _faltaAlgo =>
      (_nombre?.trim().isEmpty ?? true) || !_esCodigo(_codigo ?? '');

  static bool _esCodigo(String c) => RegExp(r'^\d{4}$').hasMatch(c.trim());

  /// El nombre de quien usa el celular y, si no vino en el QR, el código que
  /// muestra la PC.
  Future<void> ponerDatos({required String nombre, String? codigo}) async {
    _nombre = nombre.trim();
    _chat?.nombre = _nombre!;
    await _guardado.guardar(_kNombre, _nombre);
    if (codigo != null && _esCodigo(codigo)) {
      _codigo = codigo.trim();
      await _guardado.guardar(_kCodigo, _codigo);
    }
    if (_faltaAlgo) {
      _poner(EstadoDelPuesto.faltanDatos);
      return;
    }
    _intentos = 0;
    _conectar();
  }

  /// La lista como se ve en este celular: la de la central, con lo que se
  /// tocó acá y todavía no está en ella.
  PuertaDelEvento? get puerta {
    final lista = _lista;
    final eventoId = _eventoId;
    if (lista == null || eventoId == null) return null;
    if (_sucia || _puertaArmada == null) {
      final cambios = [
        for (final (c, _) in _confirmados) c,
        ..._pendientes,
      ];
      _puertaArmada = PuertaDelEvento.fromJson(
        cambios.isEmpty ? lista : listaConCambios(lista, cambios),
        eventoId: eventoId,
      );
      _sucia = false;
    }
    return _puertaArmada;
  }

  /// El chat de la puerta de este celular (6.5.0). Se arma cuando ya se sabe
  /// quién es (después de [iniciar]); los mensajes van por el wifi.
  ChatDelPuesto? _chat;
  ChatDelPuesto get chat => _chat ??= ChatDelPuesto(
        yo: _celular,
        nombre: _nombre ?? '',
        enviar: (m) => _mandar({'t': 'chat', 'm': m.toJson()}),
      )..puedeMandar = _estado == EstadoDelPuesto.conectado;

  void _recibirChat(Map<String, dynamic> m) {
    final uno = MensajeDePuesto.fromJson(m['m']);
    if (uno != null) chat.recibir(uno);
    final todos = m['todos'];
    if (todos is List) {
      chat.ponerHistoria([
        for (final j in todos) ?MensajeDePuesto.fromJson(j),
      ]);
    }
  }

  void _recibirPuestos(Map<String, dynamic> m) {
    final lista = m['lista'];
    if (lista is! List) return;
    chat.ponerPuestos([for (final j in lista) ?PuestoDelChat.fromJson(j)]);
  }

  /// El salón para VER EN EL PLANO (6.5.0), como lo mandó la central. Null:
  /// sin salón, o una central de antes que no lo manda.
  SalonParaLaPuerta? _salon;

  /// De qué escuela es [_salon] (la central de una tele lo dice): el de otra
  /// escuela no se muestra (revisión del 26-nov).
  String? _salonDe;
  SalonParaLaPuerta? get salon => _salonDe == null || _salonDe == _eventoId ? _salon : null;

  void _recibirSalon(Map<String, dynamic> m) {
    final armado = m['armado'];
    final cfg = m['cfg'];
    SalonParaLaPuerta? nuevo;
    try {
      if (armado is Map<String, dynamic> && cfg is Map<String, dynamic>) {
        nuevo = SalonParaLaPuerta.de(
          ArmadoSalon.fromJson(armado),
          TotemConfig.fromJson(cfg),
        );
      }
    } catch (e) {
      // Un salón que no se entiende es como no tenerlo: el botón no aparece.
      debugPrint('El salón que mandó la central no se entiende: $e');
    }
    _salon = nuevo;
    final de = m['evento'];
    _salonDe = de is String && de.length == 36 ? de : null;
    if (!_cerrado) notifyListeners();
  }

  /// Lo que se agrega a "ADENTRO · 22:41" de [personaId]: que todavía no se
  /// mandó (sin conexión), o quién lo ingresó.
  String? marca(String personaId) {
    bool suyo(PedidoPendiente p) =>
        p.pedido.que.esIngreso && p.pedido.personaId == personaId;
    final esperando = _pendientes.any(suyo);
    if (esperando && _estado != EstadoDelPuesto.conectado) return kPorMandar;
    if (esperando || _confirmados.any((c) => suyo(c.$1))) {
      final ultimo = [
        for (final (c, _) in _confirmados) c,
        ..._pendientes,
      ].lastWhere(suyo);
      return ultimo.pedido.que == QuePide.ingresar ? _nombre : null;
    }
    return _por[personaId];
  }

  Future<void> ingresar(PersonaPuerta persona) =>
      _pedir(QuePide.ingresar, persona.id);

  Future<void> deshacer(PersonaPuerta persona) =>
      _pedir(QuePide.deshacer, persona.id);

  /// Suma una silla a la familia de [grupo]. Como un ingreso: sin conexión
  /// queda guardada y se manda al volver, y la central decide si entra.
  Future<void> sumarSilla(GrupoPuerta grupo, DatosSilla datos) =>
      _pedir(QuePide.sumarSilla, grupo.titular.id, silla: datos);

  Future<void> quitarSilla(GrupoPuerta grupo, DatosSilla datos) =>
      _pedir(QuePide.quitarSilla, grupo.titular.id, silla: datos);

  /// Cuántas sillas se tocaron acá y la central todavía no contestó.
  int get sillasPorMandar => _pendientes
      .where((p) => p.pedido.que == QuePide.sumarSilla || p.pedido.que == QuePide.quitarSilla)
      .length;

  /// Los pedidos de **cómo lo nombran** (v85) que esperan respuesta: no se guardan para
  /// mandar después (un nombre que llega tarde ya no sirve), se esperan acá.
  final _nombrar = <String, Completer<Map<String, Object?>?>>{};

  /// **Cambia cómo nombra el locutor a la familia de [grupo]** (v85). Solo con la
  /// central: sin conexión devuelve null enseguida. Espera la respuesta (hasta
  /// [espera]); si se corta o no llega, null. [id] repetido es el mismo pedido (la
  /// central no lo hace dos veces).
  Future<Map<String, Object?>?> nombrar(
    GrupoPuerta grupo,
    DatosNombres datos, {
    required String id,
    Duration espera = const Duration(seconds: 8),
  }) async {
    if (_estado != EstadoDelPuesto.conectado || _canal == null) return null;
    final listo = _nombrar[id] ?? Completer<Map<String, Object?>?>();
    _nombrar[id] = listo;
    _mandar(PedidoPuerta(
      id: id,
      que: QuePide.nombrar,
      personaId: grupo.titular.id,
      nombres: datos,
      evento: eventoId,
    ).toJson());
    try {
      return await listo.future.timeout(espera, onTimeout: () => null);
    } finally {
      _nombrar.remove(id);
    }
  }

  /// Cambia los segundos de la llegada de esa noche. Solo con la central: un
  /// cambio de segundos que llega tarde ya no sirve. Devuelve si se mandó.
  bool ponerTiempos(TiemposAMano t) {
    if (_estado != EstadoDelPuesto.conectado || _canal == null) return false;
    final tele = _tele;
    if (tele != null && tele != 1 && tele != kLasDosTeles) {
      _tiemposTeles = {..._tiemposTeles, tele: t};
    } else {
      _tiempos = t;
    }
    _mandar(PedidoPuerta(
      id: const Uuid().v4(),
      que: QuePide.tiemposTotem,
      personaId: '',
      tiempos: t,
      tele: tele,
    ).toJson());
    if (!_cerrado) notifyListeners();
    return true;
  }

  /// "Actualizar la lista": se vuelve a conectar ya, sin esperar el reintento.
  void reconectar() {
    if (_faltaAlgo || _cerrado) return;
    _intentos = 0;
    _conectar();
  }

  @override
  void dispose() {
    _cerrado = true;
    _reintento?.cancel();
    _latidos?.cancel();
    _borrarSeMandaron?.cancel();
    unawaited(_escucha?.cancel());
    unawaited(_canal?.sink.close());
    unawaited(_avisos.close());
    unawaited(_hechos.close());
    _chat?.dispose();
    super.dispose();
  }

  // ── Por dentro ────────────────────────────────────────────────────────────

  void _poner(EstadoDelPuesto nuevo) {
    _estado = nuevo;
    if (nuevo == EstadoDelPuesto.conectado) {
      _salto.cortadaDesde = null;
      _tele2ConOtroCodigo = false;
      // Ya llegó a la central: tomar, USAR ESTA y el escaneo eran para esta conexión.
      _tomarAlConectar = false;
      _usarAlConectar = false;
      _escaneoAlConectar = false;
    }
    _chat?.puedeMandar = nuevo == EstadoDelPuesto.conectado;
    _sucia = true;
    if (!_cerrado) notifyListeners();
  }

  Future<void> _pedir(
    QuePide que,
    String personaId, {
    DatosSilla? silla,
  }) async {
    final p = PedidoPendiente(
      PedidoPuerta(
        id: const Uuid().v4(),
        que: que,
        personaId: personaId,
        silla: silla,
        // La tele de cuando se tocó: si se manda al volver el wifi, se saluda
        // (o no) en esa.
        tele: _tele,
        // Y la escuela que se miraba (25-nov-2026): si la tele cambia antes de
        // que se mande, va a la suya.
        evento: _eventoId,
      ),
      marcado: _ahora(),
    );
    _pendientes.add(p);
    _sucia = true;
    await _guardarPendientes();
    if (!_cerrado) notifyListeners();
    _mandarPendientes();
  }

  Future<void> _guardarPendientes() => _guardado.guardar(
        _kPendientes,
        PedidoPendiente.listaATexto(_pendientes),
      );

  void _conectar() {
    if (_cerrado || _soltado) return;
    _reintento?.cancel();
    _latidos?.cancel();
    unawaited(_escucha?.cancel());
    unawaited(_canal?.sink.close());
    _enCamino.clear();

    // Con el código cambiado y la lista a la vista, el cartel rojo queda mientras se vuelve a
    // probar (5-dic-2026): no parpadea cada vez.
    if (_estado != EstadoDelPuesto.conectado &&
        _estado != EstadoDelPuesto.sinConexion &&
        !(_estado == EstadoDelPuesto.codigoMal && _lista != null)) {
      _poner(EstadoDelPuesto.conectando);
    }
    final base = _destino ?? servidor;
    // En la Tele 2 (el salto), la escuela de este celular va con el otro número.
    final tele = SaltoALaTele2.esOtraTele(base, servidor) ? SaltoALaTele2.teleDespuesDelSalto(_tele) : _tele;
    final esSeguro = base.scheme == 'https';
    final uri = base.replace(
      scheme: esSeguro ? 'wss' : 'ws',
      path: '/vivo',
      queryParameters: {
        'c': _codigo!,
        'id': _celular,
        'p': _nombre!,
        if (tele != null) 't': '$tele',
        'k': _pestana,
        if (_tomarAlConectar) 'tomar': '1',
        if (_usarAlConectar) 'usar': '1',
        if (_escaneoAlConectar) 'escaneo': '1',
      },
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
        // La central no contesta: el wifi se cortó sin avisar.
        unawaited(canal.sink.close());
        _seCorto(null);
        return;
      }
      _mandar({'t': 'hola'});
    });
  }

  void _seCorto(int? codigoDeCierre) {
    if (_cerrado || _soltado) return;
    _canal = null;
    _latidos?.cancel();
    _enCamino.clear();
    // Un "cómo lo nombran" que esperaba: sin respuesta.
    for (final c in _nombrar.values) {
      if (!c.isCompleted) c.complete(null);
    }
    // Probando la Tele 2: con otro código (una Tele 2 que nunca se enganchó) se sigue
    // buscando (la Tele 1 puede volver) y se dice que hay que escanear su QR. Lo demás,
    // como siempre: "otra pestaña" (4003) es otra pestaña.
    final d = _destino;
    if (d != null && SaltoALaTele2.esOtraTele(d, servidor) && codigoDeCierre == 4001) {
      _tele2ConOtroCodigo = true;
      _salto.tele2Descartada = true;
      codigoDeCierre = null;
    }
    switch (codigoDeCierre) {
      case 4001:
        _poner(EstadoDelPuesto.codigoMal);
        // **Nunca a ciegas** (5-dic-2026): con la lista ya bajada se sigue viendo y marcando,
        // y se vuelve a probar cada tanto por si la central vuelve con el código de antes.
        // Cada 15 pausas: menos de cinco errores por minuto, así la central no la frena.
        if (_lista != null) _reintento = Timer(pausa * 15, _conectar);
        return;
      case 4004:
        // Sacado desde la tele (5-dic-2026): no vuelve solo; vuelve escaneando el QR. Lo que
        // tenía sin mandar queda guardado y se manda entonces.
        _poner(EstadoDelPuesto.sacado);
        return;
      case 4002:
        _poner(EstadoDelPuesto.faltanDatos);
        return;
      case 4003:
        _poner(EstadoDelPuesto.otraPestana);
        return;
      case 4029:
        _poner(EstadoDelPuesto.frenado);
        _reintento = Timer(pausa * 60, _conectar);
        return;
    }
    // Con la lista ya bajada se sigue trabajando; sin ella, se espera.
    _salto.cortadaDesde ??= _ahora();
    _destino = _salto.destino(servidor, _ahora());
    _poner(_lista == null ? EstadoDelPuesto.conectando : EstadoDelPuesto.sinConexion);
    _intentos++;
    _reintento = Timer(pausa * (_intentos < 5 ? _intentos : 5), _conectar);
  }

  void _mandar(Map<String, Object?> mensaje) {
    try {
      _canal?.sink.add(jsonEncode(mensaje));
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
      case 'puerta':
        _recibirLista(json);
      case 'esperando':
        // Su tele pasó a una escuela que la central recién empieza a
        // atender: la lista de antes ya no vale y no se marca en ella
        // (revisión del 26-nov). La de esta llega enseguida.
        final evento = json['evento'];
        if (evento is String && evento.length == 36 && evento != _eventoId) {
          _eventoId = evento;
          _lista = null;
          _titulo = null;
          _version = 0;
          _puertaArmada = null;
          _sucia = true;
        }
        _intentos = 0;
        _poner(EstadoDelPuesto.conectado);
      case 'respuesta':
        unawaited(_recibirRespuesta(json));
      case 'salon':
        _recibirSalon(json);
      case 'chat':
        _recibirChat(json);
      case 'puestos':
        _recibirPuestos(json);
      case 'teles':
        _recibirTeles(json);
      case 'respaldo':
        // Dónde está la Tele 2 (29-nov-2026): si la Tele 1 se apaga, se la busca ahí.
        final dir = SaltoALaTele2.direccionValida(json['dir']);
        if (dir != null && dir != _salto.respaldo) {
          _salto
            ..respaldo = dir
            ..tele2Descartada = false;
        }
      case 'aviso':
        // "Caro pasó la Tele 1 a ESCUELA B" (25-nov-2026).
        final texto = json['texto'];
        if (texto is String && texto.isNotEmpty && !_avisos.isClosed) _avisos.add(texto);
      case 'tu_tele':
        // La central cambió la tele de este celular ("Las dos" con escuelas
        // distintas no va).
        final n = json['n'];
        if (n is int && esTeleValida(n)) {
          _tele = n;
          unawaited(_guardado.guardar(_kTele, '$n'));
          if (!_cerrado) notifyListeners();
        }
      case 'desvinculado':
        // Otro celular escaneó el QR de su tele, o la tele la liberó (2-dic-2026).
        final n = json['tele'];
        final por = json['por'];
        if (n is int && esTeleValida(n)) {
          _perdio = n;
          _perdioPor = por is String && por.isNotEmpty ? por : null;
          if (!_cerrado) notifyListeners();
        }
      case 'pregunta':
        _recibirPregunta(json);
      case 'pregunta_cerrada':
        _cerrarPregunta(json);
      case 'codigo':
      case 'espera':
      case 'nombre':
      case 'otra_pestana':
      case 'soltado':
      case 'sacado':
        // Llega antes del cierre, que es el que dice qué hacer.
        break;
    }
  }

  void _recibirLista(Map<String, dynamic> m) {
    final v = m['v'];
    final lista = m['puerta'];
    final evento = m['evento'];
    if (v is! int || lista is! Map<String, dynamic> || evento is! String) {
      return;
    }
    final volvio = _estado != EstadoDelPuesto.conectado;
    // Una central que se reinició vuelve a contar desde 1: con otra sesión (5-dic-2026), la
    // lista vale aunque el celular ya estuviera "conectado".
    final sesion = m['s'];
    final otraSesion = sesion is String && sesion != _sesion;
    if (v <= _version && !volvio && !otraSesion && evento == _eventoId) return;
    if (sesion is String) _sesion = sesion;
    _version = v;
    _lista = lista;
    _eventoId = evento;
    final titulo = m['titulo'];
    _titulo = titulo is String && titulo.isNotEmpty ? titulo : null;
    final por = m['por'];
    _por = por is Map
        ? {for (final e in por.entries) '${e.key}': '${e.value}'}
        : const {};
    _tiempos = TiemposAMano.fromJson(m['tiempos']);
    final central = m['central'];
    _central = central is String && central.isNotEmpty ? central : null;
    final deTeles = m['tiemposTeles'];
    _tiemposTeles = {
      if (deTeles is Map)
        for (final e in deTeles.entries)
          if (int.tryParse('${e.key}') != null &&
              TiemposAMano.fromJson(e.value) != null)
            int.parse('${e.key}'): TiemposAMano.fromJson(e.value)!,
    };
    _confirmados.removeWhere((c) => c.$2 < v || volvio);
    _intentos = 0;
    _poner(EstadoDelPuesto.conectado);
    if (volvio && _pendientes.isNotEmpty) _alVolverHay = _pendientes.length;
    _mandarPendientes();
    _quizasIrseALaTele2();
  }

  /// Cuántos había para mandar cuando volvió la conexión.
  int _alVolverHay = 0;

  void _mandarPendientes() {
    if (_estado != EstadoDelPuesto.conectado || _canal == null) return;
    final ahora = _ahora();
    for (final p in _pendientes) {
      if (!_enCamino.add(p.pedido.id)) continue;
      final hace = ahora.difference(p.marcado);
      _mandar(
        p.pedido.conHace(hace.isNegative ? Duration.zero : hace).toJson(),
      );
    }
  }

  Future<void> _recibirRespuesta(Map<String, dynamic> m) async {
    final id = m['id'];
    // La de un "cómo lo nombran" se atiende antes: no va a la lista de pendientes.
    final nombrar = _nombrar[id];
    if (nombrar != null) {
      if (!nombrar.isCompleted) nombrar.complete(Map<String, Object?>.from(m));
      return;
    }
    final i = _pendientes.indexWhere((p) => p.pedido.id == id);
    if (i < 0) return;
    if (m['ok'] != true) {
      // La central no pudo: se vuelve a mandar en un rato.
      _enCamino.remove(id);
      Timer(pausa * 3, () {
        if (!_cerrado) _mandarPendientes();
      });
      return;
    }
    final hecho = _pendientes.removeAt(i);
    _enCamino.remove(id);
    // Si la central no hizo nada (ya había entrado por otro celular), lo que
    // vale es su lista, con su hora y su nombre: no se sigue mostrando lo que
    // se tocó acá.
    if (m['hizo'] != 'nada') _confirmados.add((hecho, _version));
    _sucia = true;
    await _guardarPendientes();
    _quizasIrseALaTele2();
    final aviso = m['aviso'];
    final esSilla = hecho.pedido.que == QuePide.sumarSilla ||
        hecho.pedido.que == QuePide.quitarSilla;
    if (esSilla && m['hizo'] != 'nada') {
      final nombre = puerta?.grupos
              .where((g) => g.titular.id == hecho.pedido.personaId)
              .firstOrNull
              ?.titular
              .nombre ??
          'la familia';
      if (!_hechos.isClosed) {
        _hechos.add(textoSillaHecha(
          sumar: hecho.pedido.que == QuePide.sumarSilla,
          mesa: m['mesa'],
          nombre: nombre,
          aviso: aviso is String ? aviso : null,
        ));
      }
    } else if (aviso is String && aviso.isNotEmpty && !_avisos.isClosed) {
      _avisos.add(aviso);
    }
    if (_alVolverHay > 0 && _pendientes.isEmpty) {
      _seMandaron = _alVolverHay;
      _alVolverHay = 0;
      _borrarSeMandaron?.cancel();
      _borrarSeMandaron = Timer(const Duration(seconds: 6), () {
        _seMandaron = 0;
        if (!_cerrado) notifyListeners();
      });
    }
    if (!_cerrado) notifyListeners();
  }
}

/// En qué anda el celular.
enum EstadoDelPuesto {
  /// Leyendo lo guardado.
  cargando,

  /// Falta el nombre, o el código si no vino en el QR.
  faltanDatos,

  /// Buscando a la central, todavía sin la lista.
  conectando,

  conectado,

  /// Tenía la lista y se cortó: se sigue marcando.
  sinConexion,

  /// La central no reconoce el código: cambió, o se escribió mal.
  codigoMal,

  /// Demasiados códigos mal seguidos: hay que esperar un minuto.
  frenado,

  /// El mismo celular se abrió en otra pestaña, que quedó a cargo.
  otraPestana,

  /// DESVINCULARME (2-dic-2026): se fue de la tele y no se vuelve a conectar solo.
  desvinculado,

  /// Lo sacaron desde la tele (5-dic-2026): no se vuelve a conectar solo, vuelve escaneando
  /// el QR. Lo que tenía sin mandar queda guardado.
  sacado,
}

/// Algo que se tocó en el celular y la central todavía no contestó.
class PedidoPendiente {
  final PedidoPuerta pedido;

  /// Cuándo se tocó, con el reloj del celular.
  final DateTime marcado;

  const PedidoPendiente(this.pedido, {required this.marcado});

  static List<PedidoPendiente> listaDesdeTexto(String? texto) {
    if (texto == null || texto.isEmpty) return const [];
    try {
      final lista = jsonDecode(texto);
      if (lista is! List) return const [];
      return [
        for (final e in lista)
          if (e is Map<String, dynamic> &&
              PedidoPuerta.fromJson(e) != null &&
              e['marcado'] is int)
            PedidoPendiente(
              PedidoPuerta.fromJson(e)!,
              marcado:
                  DateTime.fromMillisecondsSinceEpoch(e['marcado'] as int),
            ),
      ];
    } catch (_) {
      return const [];
    }
  }

  static String listaATexto(List<PedidoPendiente> lista) => jsonEncode([
        for (final p in lista)
          {...p.pedido.toJson(), 'marcado': p.marcado.millisecondsSinceEpoch},
      ]);
}

/// La lista que mandó la central ([PuertaDelEvento.toJson]) con [cambios]
/// puestos encima, en orden: ingresar deja a la persona adentro desde que se
/// tocó; deshacer, afuera. No toca [lista].
Map<String, dynamic> listaConCambios(
  Map<String, dynamic> lista,
  List<PedidoPendiente> cambios,
) {
  final copia = jsonDecode(jsonEncode(lista)) as Map<String, dynamic>;
  final personas = <String, Map<String, dynamic>>{};
  for (final g in copia['grupos'] as List) {
    final grupo = g as Map<String, dynamic>;
    final t = grupo['titular'] as Map<String, dynamic>;
    personas[t['id'] as String] = t;
    for (final a in grupo['acompanantes'] as List) {
      final ac = a as Map<String, dynamic>;
      personas[ac['id'] as String] = ac;
    }
  }
  for (final c in cambios) {
    // Una silla no cambia quién está adentro: la trae la lista de la central.
    if (!c.pedido.que.esIngreso) continue;
    final p = personas[c.pedido.personaId];
    if (p == null) continue;
    final adentro = c.pedido.que == QuePide.ingresar;
    final fila = (p['fila'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    if (!adentro && p['fila'] == null) continue;
    p['fila'] = {
      ...fila,
      'ingresado': adentro,
      'tocada': c.marcado.toUtc().toIso8601String(),
    };
  }
  return copia;
}

/// Lo que el celular guarda en el navegador.
abstract class GuardadoDelCelular {
  Future<String?> leer(String clave);
  Future<void> guardar(String clave, String? valor);
}

/// En el navegador del celular (el `localStorage` de la página).
class GuardadoEnElNavegador implements GuardadoDelCelular {
  @override
  Future<String?> leer(String clave) async {
    try {
      return (await SharedPreferences.getInstance()).getString(clave);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> guardar(String clave, String? valor) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (valor == null) {
        await prefs.remove(clave);
      } else {
        await prefs.setString(clave, valor);
      }
    } catch (_) {}
  }
}

/// Una tele de la noche, como la ve el celular.
class TeleDelCelular {
  final int numero;
  final bool conectada;
  final List<String> manejan;

  /// La escuela que muestra (25-nov-2026), si se sabe.
  final String? evento;
  final String? titulo;

  /// **Su tele se apagó y otra tomó la lista** (29-nov-2026): lo marcado se anota igual,
  /// pero ninguna tele lo saluda. El celular dice "Sin tele", no "Tele 2 (apagada)": si
  /// no, la recepcionista tocaba "Tele 1" y pasaba a la lista de la otra escuela.
  final bool sinTele;

  /// Quién la ocupa (2-dic-2026), o null: libre.
  final TeleOcupada? ocupada;
  const TeleDelCelular({
    required this.numero,
    required this.conectada,
    this.manejan = const [],
    this.evento,
    this.titulo,
    this.sinTele = false,
    this.ocupada,
  });
}

/// Una escuela que se puede poner en una tele desde TU TELE.
class EscuelaDelCelular {
  final String id;
  final String titulo;
  const EscuelaDelCelular(this.id, this.titulo);
}

/// "La Tele 1 cambió a ESCUELA B · MANTENER · CAMBIAR".
class PreguntaDeLaTele {
  final String id;
  final String texto;

  /// La escuela a la que se cambiaría.
  final String evento;

  /// La tele por la que se pregunta.
  final int? tele;
  const PreguntaDeLaTele({required this.id, required this.texto, required this.evento, this.tele});
}

const _kTele = 'puesto_tele';
const _kCelular = 'puesto_celular';
const _kNombre = 'puesto_nombre';
const _kCodigo = 'puesto_codigo';
const _kPendientes = 'puesto_pendientes';
