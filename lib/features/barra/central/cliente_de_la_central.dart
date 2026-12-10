import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'buscar_central.dart';
import '../cuentas/reglas_de_la_barra.dart';
import 'filas_de_la_red.dart';
import 'llave_de_la_barra.dart';
import 'lo_de_cada_caja.dart';
import 'subida_de_lo_de_otros.dart' show tablasQueSoloAgregan;

/// Desde cuánta diferencia con la hora de la central VENDER avisa que el reloj de la tablet
/// está corrido (26-nov-2026).
const kRelojCorridoMaximo = Duration(minutes: 10);

/// Cómo está una caja con la central de la barra.
enum EstadoDeLaCentral {
  /// Todavía no se la buscó (la cajera no abrió VENDER).
  apagada,

  /// Preguntando por la red del salón, sin haberla encontrado nunca.
  buscando,

  /// Conectada: lo que vende esta caja les llega a las demás, y al revés.
  conectada,

  /// Estuvo conectada y se cortó: se sigue vendiendo con lo de este equipo, y se la busca.
  sinCentral,
}

/// La caja de la barra, del lado de la tablet: busca la central de la fiesta por el wifi
/// del salón (o va a la dirección que escribió la cajera), le manda lo que escribe esta
/// caja y guarda lo que hacen las demás.
///
/// - **Vender nunca espera a la central.** Se guarda en la tablet como siempre, y después
///   se avisa ([mandar]). Sin central se sigue vendiendo: lo de esta caja queda contado en
///   [porMandar] y se manda al volver.
/// - **Al conectarse se manda todo lo de la fiesta que tiene este equipo y se recibe todo
///   lo de la central**: así un corte (el wifi, la notebook que se reinició) se arregla
///   solo, sin cola que cuidar. Lo repetido no cambia nada ([BarraDeLaRed.guardarDeOtroEquipo]).
/// - Lo que llega se guarda sin la cola de subida: lo sube el equipo que lo hizo.
/// - **Lo de esta caja lo puede subir la central** (5-dic-2026, `SubidorDeLoDeOtros`): la
///   tablet le pregunta qué de su cola ya está en la nube (cuando la central avisa que
///   subió, y cada [preguntaCada] mientras tenga algo) y lo saca de su cola si dice lo
///   mismo ([BarraDeLaRed.sacarDeLaCola]). Así una tablet sin internet en toda la noche
///   termina "Todo subido · por la central".
/// - **La central le dice "lo tengo"** (10-dic-2026, "las tablets le pasan todo al celu y
///   el celu sube"): con `{t:'recibido'}` la tablet **saca de su cola** las ventas, vales,
///   anulaciones, cierres y movimientos que la central ya guardó (desde ahí los sube la
///   central, [BarraDeLaRed.entregadasALaCentral]) y **deja en la cola, marcadas como
///   entregadas**, la caja y el reparto, que se editan en el lugar: si después cambian (la
///   nota del cierre, el cambio), igual suben. VENDER dice "Nada por entregar · lo sube la
///   central" ([porEntregar]); nunca "subido", que es solo lo que confirma la nube.
/// - **Se engancha a la central de su barra** ([barraDeLaCaja], [EleccionDeCentral],
///   25-nov-2026). La misma clase hace de **enganche entre dos centrales** de la misma
///   fiesta (`CentralBarra`): entonces [alRecibir] le pasa a su central lo nuevo que llegó
///   de la otra, para que lo reparta entre sus cajas.
class ClienteDeLaCentral extends ChangeNotifier {
  ClienteDeLaCentral({
    required this.eventoId,
    required this.equipo,
    required this.nombreCaja,
    required BarraDeLaRed barra,
    this.alGuardar,
    this.alRecibir,
    this.barraDeLaCaja,
    EleccionDeCentral? eleccion,
    BuscaCentral? buscador,
    DondeEstaLaCentral? aMano,
    WebSocketChannel Function(Uri)? abrir,
    DateTime Function()? ahora,
    this.latido = const Duration(seconds: 5),
    this.silencioMaximo = const Duration(seconds: 12),
    this.pausa = const Duration(seconds: 1),
    this.preguntaCada = const Duration(seconds: 30),
    this.cuentaCada = const Duration(seconds: 15),
    this.alSacarDeLaCola,
    this.alEntregar,
    Stream<void>? cambiosDeRed,
    required Future<CredencialDeLaBarra?> Function() credencial,
  })  : _barra = barra,
        _cambiosDeRed = cambiosDeRed,
        _credencial = credencial,
        eleccion = eleccion ?? EleccionDeCentral.deLaCaja(barra: barraDeLaCaja),
        _buscador = buscador ?? BuscaCentral(eventoId: eventoId),
        _aMano = aMano,
        _abrir = abrir ?? WebSocketChannel.connect,
        _ahora = ahora ?? DateTime.now;

  final String eventoId;
  final String equipo;

  /// "Caja 2 · Sofía": lo que ve la notebook.
  final String nombreCaja;
  final BarraDeLaRed _barra;

  /// "Barra 1": la de la caja. Null: cualquiera (la encargada).
  final String? barraDeLaCaja;

  /// Qué central sirve entre las que contestan.
  final EleccionDeCentral eleccion;

  /// Llegó algo de otra caja y se guardó: VENDER y CAJAS se rehacen.
  final void Function()? alGuardar;

  /// Lo nuevo que llegó y se guardó, fila por fila: la central que usa este cliente para
  /// engancharse con otra lo reparte entre sus cajas.
  final void Function(Map<String, List<Map<String, Object?>>> nuevas)? alRecibir;
  final BuscaCentral _buscador;

  /// Avisa cuando este equipo cambió de red ([VigiaDeLaRed]): sin central, se busca de
  /// nuevo desde cero, con un socket nuevo y sin la dirección de antes.
  final Stream<void>? _cambiosDeRed;
  StreamSubscription<void>? _escuchaDeRed;

  /// **El PIN de quien está en este aparato** (26-nov-2026): la central no deja entrar
  /// sin él. Se pide en cada conexión (la cajera pudo cambiar), y nunca viaja: viaja la
  /// firma ([LlaveDeLaBarra]).
  final Future<CredencialDeLaBarra?> Function() _credencial;

  /// El número que esta caja le pregunta a la central en cada conexión: la central lo
  /// firma, así se sabe que es la de verdad.
  String _retoPropio = '';
  CredencialDeLaBarra? _usada;
  var _verificada = false;
  RolEnLaBarra? _rol;
  String? _problema;

  /// Lo que la central no guardó de este aparato, con el motivo (los últimos 50).
  final rechazadas = <({String tabla, String id, String motivo})>[];

  /// Con qué rol la dejó entrar la central. Null: todavía no.
  RolEnLaBarra? get rol => _rol;

  /// Por qué la central no la deja entrar ("Tu PIN no tiene permiso de barra"), o null.
  String? get problema => _problema;
  final WebSocketChannel Function(Uri) _abrir;
  final DateTime Function() _ahora;
  final Duration latido;
  final Duration silencioMaximo;
  final Duration pausa;

  /// **Cada cuánto pregunta a la central qué de su cola ya está en la nube**, mientras
  /// tenga algo por subir (5-dic-2026). Además pregunta cuando la central avisa que subió.
  final Duration preguntaCada;

  /// Se sacó de la cola algo que subió la central: VENDER vuelve a contar lo que falta.
  final void Function()? alSacarDeLaCola;

  /// **La central dijo "lo tengo" y se le entregó algo** (10-dic-2026): queda anotado en el
  /// equipo, así, la próxima vez que esta tablet tenga internet, se compara con la nube y
  /// sube lo que falte (por si el celu se perdió antes de subir).
  final Future<void> Function()? alEntregar;

  /// Si la central ya le dijo "lo tengo" alguna vez: es una central que se hace cargo.
  var _entrego = false;

  /// La caja y el reparto que la central ya tiene pero siguen en la cola de esta tablet
  /// (se editan en el lugar): clave → `updated_at` entregado.
  final _entregadasEnLaCola = <String, String>{};
  int? _porEntregar;
  var _enLaCola = 0;
  Timer? _cuentaDeEntrega;

  /// **Lo de esta fiesta que esta tablet todavía no le entregó a la central** (10-dic-2026).
  /// Null: la central nunca dijo "lo tengo" (una central de antes, o con la llave apagada),
  /// o no se pudo contar.
  int? get porEntregar => _entrego ? _porEntregar : null;

  /// Cuántas entradas de la cola son de esta fiesta (lo que se mira para [porEntregar]).
  int get enLaColaDeLaFiesta => _enLaCola;

  DateTime? _ultimaPregunta;
  var _subioPorLaCentral = false;

  /// **Cada cuánto le dice a la central cuánto tiene de sus cajas** (5-dic-2026,
  /// [LoDeCadaCaja]): así la central sabe si ya tiene todo ("Todo está en este celular").
  final Duration cuentaCada;
  DateTime? _ultimaCuenta;

  /// **Algo de este equipo lo subió la central** (5-dic-2026): con la cola vacía y sin
  /// internet, VENDER dice "Todo subido · por la central".
  bool get subioPorLaCentral => _subioPorLaCentral;

  DondeEstaLaCentral? _aMano;
  DondeEstaLaCentral? _donde;
  EstadoDeLaCentral _estado = EstadoDeLaCentral.apagada;
  DateTime? _desde;
  int _cajas = 0;
  final _porMandar = <String>{};

  WebSocketChannel? _canal;
  StreamSubscription<dynamic>? _escucha;
  Timer? _latidos;
  Timer? _reintento;
  DateTime _ultimaNoticia = DateTime.fromMillisecondsSinceEpoch(0);

  /// Desde cuándo se está buscando: la central de otra barra sirve recién después de
  /// [EleccionDeCentral.esperaPorSuBarra].
  DateTime _buscandoDesde = DateTime.fromMillisecondsSinceEpoch(0);
  var _intentos = 0;
  var _cerrado = false;

  EstadoDeLaCentral get estado => _estado;
  bool get conectada => _estado == EstadoDeLaCentral.conectada;

  /// Desde cuándo no hay central (null si está conectada o nunca estuvo).
  DateTime? get desde => _desde;

  /// Cuántas cajas tiene conectadas la central, contando esta.
  int get cajas => _cajas;

  /// Lo que hizo esta caja sin central, que se manda al volver.
  int get porMandar => _porMandar.length;

  /// A dónde está conectada (o la última vez que la encontró).
  DondeEstaLaCentral? get donde => _donde;

  /// La que escribió la cajera, si no se la encuentra sola.
  DondeEstaLaCentral? get aMano => _aMano;

  // ── Desde afuera ──────────────────────────────────────────────────────────

  /// Empieza a buscar la central (o va a la que se escribió a mano).
  void arrancar() {
    if (_cerrado || _estado != EstadoDeLaCentral.apagada) return;
    _poner(EstadoDeLaCentral.buscando);
    _escuchaDeRed ??= _cambiosDeRed?.listen((_) => _cambioLaRed());
    _buscarOIr();
  }

  /// **Este equipo cambió de red** (26-nov-2026: volvió al wifi de la barra y no se
  /// actualizaba hasta apagar y prender la central). Conectada, se le pregunta a la
  /// central: si no contesta, el silencio la corta como siempre. Sin central, se busca de
  /// nuevo ya, con un socket nuevo y sin la dirección de la otra red.
  void _cambioLaRed() {
    if (_cerrado || _estado == EstadoDeLaCentral.apagada) return;
    if (conectada) {
      unawaited(_latir());
      return;
    }
    _cortar();
    _intentos = 0;
    final aMano = _aMano;
    if (aMano != null) {
      _conectar(aMano);
      return;
    }
    _donde = null;
    _buscarOIr();
  }

  /// La dirección que muestra la notebook, escrita a mano. Null: se la vuelve a buscar sola.
  void ponerAMano(DondeEstaLaCentral? donde) {
    _aMano = donde;
    if (_cerrado || _estado == EstadoDeLaCentral.apagada) return;
    _cortar();
    // Cortada, no está conectada: así al volver se manda todo de nuevo (25-nov-2026: si
    // quedaba "conectada", la próxima central no recibía lo de este equipo).
    if (_estado == EstadoDeLaCentral.conectada) {
      _desde ??= _ahora();
      _poner(EstadoDeLaCentral.sinCentral);
    }
    _intentos = 0;
    _buscarOIr();
  }

  /// Esta caja escribió [id] de [tabla]: se le manda a la central, o queda para cuando vuelva.
  Future<void> mandar(String tabla, String id) async {
    if (_cerrado || !tablasDeLaRed.contains(tabla)) return;
    if (!conectada || _canal == null) {
      if (_porMandar.add('$tabla/$id')) _avisar();
      _contarPorEntregarEnUnRato();
      return;
    }
    final fila = await _barra.filaDeLaRed(tabla, id);
    if (fila == null) return;
    _enviar({
      't': 'filas',
      'filas': {
        tabla: [fila],
      },
    });
    // Escribió algo: en el próximo latido le dice a la central cuánto tiene de sus cajas
    // (5-dic-2026), así "Todo está en este celular" no espera a la vuelta de 15 s.
    _contarEnElProximoLatido();
    _contarPorEntregarEnUnRato();
  }

  /// Escribió algo: lo que falta entregar cambió (también sin central).
  void _contarPorEntregarEnUnRato() {
    if (!_entrego || _cerrado || (_cuentaDeEntrega?.isActive ?? false)) return;
    _cuentaDeEntrega = Timer(const Duration(seconds: 1), () => unawaited(_contarPorEntregar()));
  }

  /// Cuenta lo de esta fiesta que está en la cola y la central todavía no dijo que tiene.
  Future<void> _contarPorEntregar() async {
    if (!_entrego || _cerrado) return;
    try {
      final lista = await _barra.loQueEsperaSubir(eventoId);
      _enLaCola = lista.length;
      _porEntregar = lista
          .where((e) => e.actualizada == null || _entregadasEnLaCola[e.clave] != e.actualizada)
          .length;
    } catch (e) {
      // Sin la cuenta no se dice "nada por entregar".
      debugPrint('La tablet no pudo contar lo que falta entregar a la central: $e');
      _porEntregar = null;
    }
    _avisar();
  }

  /// **La central dijo "lo tengo"** (10-dic-2026): lo que solo se agrega sale de la cola
  /// (lo sube la central); la caja y el reparto quedan, marcados como entregados.
  Future<void> _recibido(Object? filas) async {
    final lista = EnLaNube.listaDe(filas);
    if (lista.isEmpty) return;
    _entrego = true;
    final sacar = <EnLaNube>[];
    for (final e in lista) {
      final u = e.actualizada;
      if (u == null) continue;
      if (tablasQueSoloAgregan.contains(e.tabla)) {
        sacar.add(e);
      } else {
        _entregadasEnLaCola[e.clave] = u;
      }
    }
    // La marca va **antes** de sacar nada de la cola: si la app muere en el medio, la red
    // por si el celu se pierde igual sabe que hay algo entregado.
    try {
      await alEntregar?.call();
    } catch (e) {
      debugPrint('La tablet no pudo anotar que entregó: $e');
      return;
    }
    if (sacar.isNotEmpty) {
      try {
        if (await _barra.entregadasALaCentral(sacar) > 0) alSacarDeLaCola?.call();
      } catch (e) {
        debugPrint('La tablet no pudo sacar de su cola lo que tiene la central: $e');
      }
    }
    await _contarPorEntregar();
  }

  void _contarEnElProximoLatido() => _ultimaCuenta = null;

  /// Manda [filas] como están, si está conectada: lo nuevo que la central de este
  /// enganche recibió de sus cajas. Sin conexión no se guarda nada aparte: al volver,
  /// las dos puntas se mandan todo.
  void enviarFilas(Map<String, List<Map<String, Object?>>> filas) {
    if (_cerrado || !conectada || filas.isEmpty) return;
    _enviar({'t': 'filas', 'filas': filas});
  }

  /// Corta y vuelve a buscar la central desde cero (sin la dirección escrita a mano). Lo
  /// usan las ventanas de prueba para "separar" las redes de las dos barras.
  void volverABuscar() => ponerAMano(null);

  @override
  void dispose() {
    _cerrado = true;
    _cuentaDeEntrega?.cancel();
    unawaited(_escuchaDeRed?.cancel());
    _escuchaDeRed = null;
    _cortar();
    _buscador.parar();
    super.dispose();
  }

  // ── Por dentro ────────────────────────────────────────────────────────────

  void _poner(EstadoDeLaCentral nuevo) {
    _estado = nuevo;
    _avisar();
  }

  void _avisar() {
    if (!_cerrado) notifyListeners();
  }

  void _buscarOIr() {
    final aMano = _aMano;
    if (aMano != null) {
      _buscador.parar();
      _conectar(aMano);
      return;
    }
    _buscandoDesde = _ahora();
    unawaited(_buscador.buscar((donde) {
      if (_cerrado || _canal != null) return;
      // La de su barra; la de otra, solo si la suya no aparece (o, entre centrales, la
      // otra de la fiesta).
      if (!eleccion.sirve(donde, buscando: _ahora().difference(_buscandoDesde))) return;
      _buscador.parar();
      _conectar(donde);
    }));
  }

  void _cortar() {
    _reintento?.cancel();
    _latidos?.cancel();
    unawaited(_escucha?.cancel());
    unawaited(_canal?.sink.close());
    _canal = null;
    _escucha = null;
  }

  void _conectar(DondeEstaLaCentral donde) {
    if (_cerrado) return;
    _cortar();
    _donde = donde;
    _retoPropio = LlaveDeLaBarra.reto();
    _verificada = false;
    _usada = null;
    final uri = Uri(
      scheme: 'ws',
      host: donde.direccion,
      port: donde.puerto,
      path: '/barra',
      queryParameters: {
        'evento': eventoId,
        'equipo': equipo,
        'caja': nombreCaja,
        'r': _retoPropio,
        // La central lo muestra; y si es otra central, la pone aparte de las cajas.
        'barra': ?barraDeLaCaja,
        if (eleccion.esDeCentral) 'central': '1',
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
    // Si la central no está (se apagó, la notebook se reinició), la conexión rechazada
    // llega también por el stream (y de ahí se reintenta): acá solo se atiende, para que
    // no quede como un error suelto.
    unawaited(canal.ready.then<void>((_) {}, onError: (Object _) {}));
    _ultimaNoticia = _ahora();
    _escucha = canal.stream.listen(
      (m) {
        if (identical(_canal, canal)) unawaited(_mensaje(m));
      },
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
      unawaited(_latir());
    });
  }

  Future<void> _latir() async {
    final PendientesDeLaBarra p;
    try {
      p = await _barra.pendientesDeLaBarra();
    } catch (e) {
      // No se pudo contar: el latido va sin números y la central no lo toma por "nada"
      // (6-dic-2026; antes mandaba ceros y la caja quedaba "al día").
      debugPrint('La tablet no pudo contar lo que espera subir: $e');
      _enviar({'t': 'hola'});
      return;
    }
    _enviar({'t': 'hola', 'ventas': p.ventas, 'otros': p.otros});
    if (_entrego) await _contarPorEntregar();
    // Con algo nuevo esperando, ya no es "Todo subido · por la central" (6-dic-2026: la
    // marca no se apagaba nunca).
    if (!p.vacio && _subioPorLaCentral) {
      _subioPorLaCentral = false;
      if (!_cerrado) notifyListeners();
    }
    final ultima = _ultimaPregunta;
    if (!p.vacio && (ultima == null || _ahora().difference(ultima) >= preguntaCada)) {
      await _preguntarQueEstaEnLaNube();
    }
    final cuenta = _ultimaCuenta;
    if (cuenta == null || _ahora().difference(cuenta) >= cuentaCada) await _contarLoDeMisCajas();
  }

  /// Le dice a la central cuánto tiene esta tablet de sus cajas (las que se abrieron acá).
  Future<void> _contarLoDeMisCajas() async {
    if (!conectada || !_verificada) return;
    final Map<String, List<Map<String, Object?>>> filas;
    try {
      // Entera, o no se cuenta (6-dic-2026): con una tabla sin leer se mandaban ceros y la
      // central decía "todo está en este celular".
      filas = await _barra.filasDeLaFiestaEnteras(eventoId);
    } catch (e) {
      debugPrint('La tablet no pudo contar lo de sus cajas: $e');
      return;
    }
    final mias = LoDeCadaCaja.cajasDe(filas, equipo);
    // Sin cajas todavía, se vuelve a mirar en el próximo latido.
    if (mias.isEmpty) return;
    _ultimaCuenta = _ahora();
    _enviar(LoDeCadaCaja.aMensaje(LoDeCadaCaja.contar(filas, mias), claves: LoDeCadaCaja.claves(filas, mias)));
  }

  /// **Le pregunta a la central qué de lo que esta caja tiene en su cola ya está en la
  /// nube** (5-dic-2026): la central sube lo de todas las cajas cuando tiene internet, y
  /// así esta tablet no queda con "12 ventas por subir" toda la noche.
  Future<void> _preguntarQueEstaEnLaNube() async {
    if (!conectada || !_verificada) return;
    _ultimaPregunta = _ahora();
    final List<EnLaNube> lista;
    try {
      lista = await _barra.loQueEsperaSubir(eventoId);
    } catch (e) {
      debugPrint('La tablet no pudo leer lo que espera subir: $e');
      return;
    }
    if (lista.isEmpty) return;
    _enviar({
      't': 'porSubir',
      'filas': [for (final e in lista.take(2000)) e.toJson()],
    });
  }

  /// **El catálogo que mandó la central** (5-dic-2026): los productos, los precios con el
  /// stock, las recetas y el recargo de su base. Se guarda solo lo más nuevo
  /// ([BarraDeLaRed.guardarDelCatalogo]) y solo lo de esta fiesta.
  Future<void> _guardarElCatalogo(Object? filas) async {
    if (filas is! Map) return;
    var cambio = false;
    for (final tabla in tablasDelCatalogoDeLaPagina) {
      final lista = filas[tabla];
      if (lista is! List) continue;
      for (final f in lista) {
        if (f is! Map) continue;
        // Los productos son de todas las fiestas; lo demás, solo el de esta.
        if (tabla != 'barra_productos' && f['evento_id'] != eventoId) continue;
        try {
          if (await _barra.guardarDelCatalogo(tabla, Map<String, Object?>.from(f))) cambio = true;
        } catch (e) {
          debugPrint('Barra: no se guardó una fila del catálogo de la central ($tabla): $e');
        }
      }
    }
    if (cambio) alGuardar?.call();
  }

  Future<void> _sacarLoQueSubio(Object? filas) async {
    final enLaNube = EnLaNube.listaDe(filas);
    if (enLaNube.isEmpty) return;
    final sacadas = await _barra.sacarDeLaCola(enLaNube);
    if (sacadas == 0) return;
    _subioPorLaCentral = true;
    alSacarDeLaCola?.call();
    _avisar();
  }

  void _seCorto(int? codigo) {
    if (_cerrado) return;
    _canal = null;
    _latidos?.cancel();
    final estaba = _estado == EstadoDeLaCentral.conectada || _estado == EstadoDeLaCentral.sinCentral;
    if (estaba) {
      _desde ??= _ahora();
      _poner(EstadoDeLaCentral.sinCentral);
    }
    if (codigo == 4001) {
      // Es la central de otra fiesta: se busca de nuevo.
      _donde = null;
    }
    final problema = switch (codigo) {
      4005 => 'Falta el PIN: volvé a entrar con el tuyo',
      4006 => 'La central no reconoce tu PIN: la notebook tiene que bajar los operadores con internet',
      4007 => 'Tu PIN no tiene permiso de barra',
      _ => null,
    };
    if (problema != null && problema != _problema) {
      _problema = problema;
      _avisar();
    }
    _intentos++;
    final espera = pausa * (_intentos < 5 ? _intentos : 5);
    _reintento = Timer(espera, () {
      if (_cerrado) return;
      // Después de dos intentos a la misma dirección se vuelve a preguntar por la red:
      // la notebook pudo cambiar de dirección (otro router, se reinició).
      final donde = _donde;
      if (_aMano == null && (donde == null || _intentos > 2)) {
        _buscarOIr();
      } else {
        _conectar(_aMano ?? donde!);
      }
    });
  }

  void _enviar(Map<String, Object?> mensaje) {
    try {
      _canal?.sink.add(jsonEncode(mensaje));
    } catch (_) {}
  }

  Future<void> _mensaje(dynamic texto) async {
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
      case 'reto':
        await _contestarElReto(json['n']);
      case 'adelante':
        _comprobarLaCentral(json);
      case 'rechazada':
        final tabla = json['tabla'], id = json['id'], motivo = json['motivo'];
        if (tabla is String && id is String && motivo is String) {
          rechazadas.add((tabla: tabla, id: id, motivo: motivo));
          if (rechazadas.length > 50) rechazadas.removeAt(0);
          _avisar();
        }
      case 'catalogo' when _verificada:
        await _guardarElCatalogo(json['filas']);
      case 'subio' when _verificada:
        await _preguntarQueEstaEnLaNube();
      case 'enLaNube' when _verificada:
        await _sacarLoQueSubio(json['filas']);
      case 'recibido' when _verificada:
        await _recibido(json['filas']);
      case 'filas' when _verificada:
        final volvio = _estado != EstadoDeLaCentral.conectada;
        if (volvio) {
          _intentos = 0;
          _desde = null;
          _poner(EstadoDeLaCentral.conectada);
          // Lo de este equipo, entero: lo que se hizo sin central y lo que la central no
          // tenga (se reinició, es otra notebook).
          final mio = await _barra.filasDeLaFiesta(eventoId);
          _enviar({'t': 'filas', 'filas': mio});
          _porMandar.clear();
          _ultimaCuenta = null;
          unawaited(_latir());
          _avisar();
        }
        final filas = json['filas'];
        if (filas is Map) await _guardar(filas);
      case 'hola':
        final c = json['cajas'];
        var cambio = false;
        if (c is int && c != _cajas) {
          _cajas = c;
          cambio = true;
        }
        // La hora de la notebook: si la de esta tablet está muy corrida, sus cajas caen en
        // otra noche (26-nov-2026, la revisión independiente). VENDER lo avisa.
        final hora = json['hora'] is String ? DateTime.tryParse(json['hora'] as String) : null;
        if (hora != null) {
          final antes = relojCorrido;
          _desfase = hora.difference(_ahora());
          if (relojCorrido != antes) cambio = true;
        }
        if (cambio) _avisar();
    }
  }

  /// La central pregunta: se contesta con quién es y la firma del PIN de este aparato.
  Future<void> _contestarElReto(Object? reto) async {
    final canal = _canal;
    if (reto is! String || reto.isEmpty || reto.length > 64 || canal == null) return;
    final c = await _credencial();
    if (!identical(_canal, canal)) return;
    if (c == null) {
      _problema = 'Falta el PIN: volvé a entrar con el tuyo';
      _avisar();
      unawaited(canal.sink.close());
      return;
    }
    _usada = c;
    _enviar({
      't': 'soy',
      'quien': c.quien,
      'id': ?c.operadorId,
      'prueba': LlaveDeLaBarra.firma(c.llave, lado: 'caja', reto: reto, evento: eventoId, equipo: equipo),
    });
  }

  /// La central firmó el reto de esta caja con la misma llave: es la de verdad. Si no,
  /// se corta (una notebook de afuera no puede hacerse pasar por la central).
  void _comprobarLaCentral(Map<String, dynamic> json) {
    final c = _usada;
    final prueba = json['prueba'];
    final esperada = c == null
        ? null
        : LlaveDeLaBarra.firma(c.llave, lado: 'central', reto: _retoPropio, evento: eventoId, equipo: equipo);
    if (esperada == null || prueba is! String || !LlaveDeLaBarra.iguales(prueba, esperada)) {
      _problema = 'Esa no es la central de la barra';
      _avisar();
      final canal = _canal;
      if (canal != null) {
        unawaited(canal.sink.close());
        _seCorto(null);
      }
      return;
    }
    _verificada = true;
    _rol = RolEnLaBarra.values.where((r) => r.name == json['rol']).firstOrNull;
    if (_problema != null) {
      _problema = null;
      _avisar();
    }
  }

  /// Cuánto adelanta la hora de la central sobre la de esta tablet, según el último latido
  /// (negativo: la tablet va adelantada). Null: la central no la mandó (una de antes).
  Duration? _desfase;

  /// **La hora de esta tablet está corrida** contra la de la central más de
  /// [kRelojCorridoMaximo]: cuánto, en minutos redondos (positivo: la tablet va atrasada).
  /// Null: está bien, o no se sabe.
  int? get relojCorrido {
    final d = _desfase;
    if (d == null || d.abs() <= kRelojCorridoMaximo) return null;
    return d.inMinutes;
  }

  Future<void> _guardar(Map<dynamic, dynamic> filas) async {
    final nuevas = <String, List<Map<String, Object?>>>{};
    for (final tabla in tablasDeLaRed) {
      final lista = filas[tabla];
      if (lista is! List) continue;
      for (final f in lista) {
        if (!filaDeLaFiesta(tabla, f, eventoId)) continue;
        final fila = Map<String, Object?>.from(f as Map);
        try {
          if (await _barra.guardarDeOtroEquipo(tabla, fila)) (nuevas[tabla] ??= []).add(fila);
        } catch (e) {
          debugPrint('Barra: no se guardó una fila de la central ($tabla): $e');
        }
      }
    }
    if (nuevas.isEmpty) return;
    alGuardar?.call();
    alRecibir?.call(nuevas);
  }
}
