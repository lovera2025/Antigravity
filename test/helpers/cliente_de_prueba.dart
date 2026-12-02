// El celular de la puerta (`ClienteCentral`) de mentira: la prueba le pone
// cada estado y mira lo que se le pidió. Lo usan `test/pantalla_puesto_test.dart`
// y `tool/celulares_muestra_test.dart`.
import 'dart:async';

import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/pedidos_de_la_puerta.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/totem/services/tiempos_a_mano.dart';

import 'puerta_en_memoria.dart';

class _NadaGuardado implements GuardadoDelCelular {
  @override
  Future<String?> leer(String clave) async => null;

  @override
  Future<void> guardar(String clave, String? valor) async {}
}

/// El cliente, con el estado que pone la prueba y lo que se le pidió.
class ClienteDePrueba extends ClienteCentral {
  ClienteDePrueba()
      : super(
          servidor: Uri.parse('http://127.0.0.1:1/'),
          guardado: _NadaGuardado(),
        );

  EstadoDelPuesto e = EstadoDelPuesto.conectado;
  PuertaDelEvento? p;
  String? n = 'Juli';
  String? cod = '4821';
  String? tit = 'ESCUELA DE MUESTRA — Egresados (12/12) · masivo';
  List<PedidoPendiente> pend = [];
  int mandados = 0;
  Map<String, String> marcas = {};

  /// Los segundos de la llegada que manda la PC, y los que se pidieron.
  TiemposAMano? tie;
  final tiemposPedidos = <TiemposAMano>[];

  /// Las sillas que se pidieron sumar o quitar.
  final sillasPedidas = <(QuePide, String, DatosSilla)>[];

  final ingresados = <String>[];
  final deshechos = <String>[];
  final datos = <(String, String?)>[];
  var reconexiones = 0;
  final avisosDePrueba = StreamController<String>.broadcast();
  final hechosDePrueba = StreamController<String>.broadcast();

  void cambio() => notifyListeners();

  /// El salto a la Tele 2 (29-nov-2026).
  bool esperandoT2 = false;
  bool otroCodigoT2 = false;
  DateTime? cortada;

  @override
  bool get esperandoALaTele2 => esperandoT2;
  @override
  bool get tele2ConOtroCodigo => otroCodigoT2;
  @override
  DateTime? get cortadaDesde => cortada;

  @override
  EstadoDelPuesto get estado => e;
  @override
  PuertaDelEvento? get puerta => p;
  @override
  String? get eventoId => p == null ? null : eventoMasivo;
  @override
  String? get nombre => n;
  @override
  String? get codigo => cod;
  @override
  String? get titulo => tit;
  @override
  List<PedidoPendiente> get pendientes => pend;
  @override
  int get seMandaron => mandados;
  @override
  Stream<String> get avisos => avisosDePrueba.stream;
  @override
  Stream<String> get hechos => hechosDePrueba.stream;
  @override
  String? marca(String personaId) => marcas[personaId];

  @override
  Future<void> ingresar(PersonaPuerta persona) async =>
      ingresados.add(persona.id);
  @override
  Future<void> deshacer(PersonaPuerta persona) async =>
      deshechos.add(persona.id);
  @override
  Future<void> ponerDatos({required String nombre, String? codigo}) async =>
      datos.add((nombre, codigo));
  @override
  void reconectar() => reconexiones++;

  @override
  TiemposAMano? get tiempos => tie;
  @override
  bool ponerTiempos(TiemposAMano t) {
    if (e != EstadoDelPuesto.conectado) return false;
    tiemposPedidos.add(t);
    tie = t;
    notifyListeners();
    return true;
  }

  /// "Tu tele" (24-nov-2026): las teles que manda la Tele 1 y la elegida.
  List<TeleDelCelular> tel = const [];
  int? miTele;
  String? centralTele;
  final telesElegidas = <int>[];

  @override
  List<TeleDelCelular> get teles => tel;
  @override
  int? get tele => miTele;
  @override
  String get central => centralTele == null ? 'la PC' : 'la $centralTele';
  @override
  Future<void> elegirTele(int n) async {
    telesElegidas.add(n);
    miTele = n;
    notifyListeners();
  }

  /// TU TELE (25-nov-2026): las escuelas, la pregunta y lo que se pidió.
  List<EscuelaDelCelular> esc = const [];
  PreguntaDeLaTele? preg;
  var lasDos = true;
  final escuelasPedidas = <(int, String)>[];
  final girosPedidos = <(int, String)>[];
  final respuestas = <bool>[];

  @override
  List<EscuelaDelCelular> get escuelas => esc;
  @override
  PreguntaDeLaTele? get pregunta => preg;
  @override
  bool get lasDosSePuede => lasDos;
  @override
  int get teleQueManeja => miTele == null || miTele == kLasDosTeles ? 1 : miTele!;
  @override
  bool cambiarEscuela(int tele, String eventoId) {
    escuelasPedidas.add((tele, eventoId));
    return true;
  }

  @override
  bool girarTele(int tele, String como) {
    girosPedidos.add((tele, como));
    return true;
  }

  /// Quién ocupa cada tele (2-dic-2026): este celular es [yo]; la que le tomaron, [perdio].
  String yo = 'cel-yo';
  int? perdio;
  String? perdioPor;
  var vueltasATomar = 0;
  var pestanasUsadas = 0;

  /// Lo que contesta DESVINCULARME (null: hecho) y cuántas veces se pidió.
  String? desvincularDice;
  var desvinculaciones = 0;

  @override
  String get celular => yo;
  @override
  int? get teleQuePerdio => perdio;
  @override
  String? get quienLaTomo => perdioPor;
  @override
  void volverATomar() {
    vueltasATomar++;
    notifyListeners();
  }

  @override
  void usarEsta() {
    pestanasUsadas++;
    reconectar();
  }
  @override
  Future<String?> desvincularme() async {
    desvinculaciones++;
    if (desvincularDice == null) {
      e = EstadoDelPuesto.desvinculado;
      notifyListeners();
    }
    return desvincularDice;
  }

  /// Sin conexión: la respuesta no sale.
  var contestarSale = true;

  @override
  bool contestar({required bool cambiar}) {
    if (!contestarSale) return false;
    respuestas.add(cambiar);
    preg = null;
    notifyListeners();
    return true;
  }

  @override
  Future<void> sumarSilla(GrupoPuerta grupo, DatosSilla datos) async =>
      sillasPedidas.add((QuePide.sumarSilla, grupo.titular.id, datos));
  @override
  Future<void> quitarSilla(GrupoPuerta grupo, DatosSilla datos) async =>
      sillasPedidas.add((QuePide.quitarSilla, grupo.titular.id, datos));
}
