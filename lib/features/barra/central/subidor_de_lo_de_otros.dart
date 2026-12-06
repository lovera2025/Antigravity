import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/services/respuesta_de_la_nube.dart';
import 'filas_de_la_red.dart';
import 'subida_de_lo_de_otros.dart';

/// Dónde queda anotado que este equipo tiene lo de otros equipos por subir: las fiestas.
/// En la app, las preferencias del equipo (sobrevive a un reinicio y a días sin internet);
/// en las pruebas, en memoria.
abstract interface class MarcaDeLoDeOtros {
  Future<Set<String>> fiestas();
  Future<void> poner(String eventoId);
  Future<void> sacar(String eventoId);
}

class MarcaDeLoDeOtrosEnMemoria implements MarcaDeLoDeOtros {
  final marcadas = <String>{};

  @override
  Future<Set<String>> fiestas() async => {...marcadas};

  @override
  Future<void> poner(String eventoId) async => marcadas.add(eventoId);

  @override
  Future<void> sacar(String eventoId) async => marcadas.remove(eventoId);
}

/// Cómo va la subida de lo de las cajas de una fiesta, para la central.
@immutable
class EstadoDeLaSubida {
  /// Filas de otros equipos que todavía no están en la nube.
  final int faltan;

  /// Si la última vuelta no pudo hablar con la nube.
  final bool sinNube;

  /// Cuándo terminó la última vuelta que dejó todo en la nube.
  final DateTime? todoEnLaNubeA;

  const EstadoDeLaSubida({this.faltan = 0, this.sinNube = false, this.todoEnLaNubeA});

  bool get todoEnLaNube => faltan == 0 && !sinNube;

  /// "Todo en la nube" / "Subiendo lo de las cajas: 12" / "Sin internet: lo de las cajas
  /// queda en este equipo (12)".
  String get enPalabras {
    if (faltan == 0 && !sinNube) return 'Lo de las cajas: todo en la nube';
    if (sinNube) return 'Sin internet: lo de las cajas queda guardado acá ($faltan)';
    return 'Subiendo lo de las cajas: $faltan';
  }
}

/// **El que sube lo de los otros equipos** (5-dic-2026): lo usa la central (la notebook o
/// el celular) y cualquier equipo que fue central y todavía no subió todo. Sin reloj
/// propio en reposo: da una vuelta cuando la central recibe algo ([pedir]), al prenderla,
/// al abrir la app con algo marcado ([alArrancar]) y cuando vuelve internet
/// ([alVolverInternet]). Si la nube no contesta, reintenta con espera creciente mientras
/// quede algo marcado.
class SubidorDeLoDeOtros {
  SubidorDeLoDeOtros({
    required BarraDeLaRed barra,
    required NubeDeLaSubida nube,
    required MarcaDeLoDeOtros marca,
    required bool Function() hayInternet,
    DateTime Function()? ahora,
    this.demora = const Duration(seconds: 3),
    this.esperas = const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
    ],
    this.esperaConLaNubeCaida = const Duration(seconds: 30),
  })  : _barra = barra,
        _marca = marca,
        _hayInternet = hayInternet,
        _ahora = ahora ?? DateTime.now,
        _subida = SubidaDeLoDeOtros(nube: nube);

  final BarraDeLaRed _barra;
  final MarcaDeLoDeOtros _marca;
  final bool Function() _hayInternet;
  final DateTime Function() _ahora;
  final SubidaDeLoDeOtros _subida;

  /// Cuánto espera desde que llega algo hasta subirlo: lo que llega junto va junto.
  final Duration demora;

  /// Las esperas entre reintentos si la nube rechazó algo (la última se repite).
  final List<Duration> esperas;

  /// **Con la nube caída, se vuelve a probar cada 30 s** (6-dic-2026, "que no se
  /// trabe y que suba"): hasta acá esperaba hasta 5 minutos.
  final Duration esperaConLaNubeCaida;

  final _estados = <String, EstadoDeLaSubida>{};
  final _cambios = StreamController<String>.broadcast();
  final _subio = StreamController<String>.broadcast();
  final _timers = <String, Timer>{};
  final _para = <String, DateTime>{};
  final _fallos = <String, int>{};
  Future<void> _enCurso = Future<void>.value();
  bool _cerrado = false;

  /// Cómo va la subida de [eventoId]. Null: todavía no se dio ninguna vuelta.
  EstadoDeLaSubida? estadoDe(String eventoId) => _estados[eventoId];

  /// La fiesta cuyo estado cambió.
  Stream<String> get cambios => _cambios.stream;

  /// La fiesta que terminó una vuelta con algo confirmado: la central les avisa a las
  /// tablets ([CentralBarra.avisarQueSubio]).
  Stream<String> get subio => _subio.stream;

  /// Lo que la nube ya tiene, de lo que una tablet tiene en su cola.
  List<EnLaNube> confirmadasDe(Iterable<EnLaNube> pedidas) => _subida.confirmadasDe(pedidas);

  /// Llegó algo de otro equipo a [eventoId] (o se prendió la central): se anota y, en
  /// [demora], se da una vuelta.
  void pedir(String eventoId) {
    if (_cerrado) return;
    unawaited(_marca.poner(eventoId));
    _programar(eventoId, demora);
  }

  /// Una tablet preguntó por algo que todavía no se confirmó: otra vuelta, **solo si hay
  /// internet** (sin internet las tablets preguntan cada 30 s toda la noche, y no hace
  /// falta releer la fiesta cada vez).
  void pedirSiHayInternet(String eventoId) {
    if (_hayInternet()) pedir(eventoId);
  }

  /// Al abrir la app: lo marcado de antes (la central de anoche, que recién ahora tiene
  /// internet).
  Future<void> alArrancar() async {
    for (final e in await _marca.fiestas()) {
      _programar(e, Duration.zero);
    }
  }

  /// Volvió internet: se sube lo marcado enseguida.
  Future<void> alVolverInternet() async {
    for (final e in await _marca.fiestas()) {
      _fallos.remove(e);
      _programar(e, Duration.zero);
    }
  }

  /// Programa una vuelta en [en]. Si ya había una para antes, queda esa; si la que había
  /// era para después (un reintento a 5 minutos), se adelanta.
  void _programar(String eventoId, Duration en) {
    if (_cerrado) return;
    final cuando = _ahora().add(en);
    final ya = _timers[eventoId];
    final para = _para[eventoId];
    if (ya != null && ya.isActive && para != null && !para.isAfter(cuando)) return;
    ya?.cancel();
    _para[eventoId] = cuando;
    _timers[eventoId] = Timer(en, () => unawaited(_vuelta(eventoId)));
  }

  /// Una vuelta para [eventoId], de a una por vez.
  Future<void> _vuelta(String eventoId) {
    final hecho = _enCurso.then((_) => _darLaVuelta(eventoId));
    _enCurso = hecho.then<void>((_) {}, onError: (Object _) {});
    return hecho;
  }

  Future<void> _darLaVuelta(String eventoId) async {
    if (_cerrado) return;
    final filas = await _barra.filasDeLaFiesta(eventoId);
    final propias = await _barra.idsEnLaCola();
    if (!_hayInternet()) {
      _poner(eventoId, EstadoDeLaSubida(faltan: _subida.faltan(filas: filas, propias: propias), sinNube: true));
      return; // La vuelta la vuelve a pedir [alVolverInternet].
    }
    try {
      final r = await _subida.subir(eventoId, filas: filas, propias: propias);
      _fallos.remove(eventoId);
      final faltan = _subida.faltan(filas: filas, propias: propias);
      _poner(eventoId, EstadoDeLaSubida(faltan: faltan, todoEnLaNubeA: faltan == 0 ? _ahora() : null));
      if (faltan == 0) await _marca.sacar(eventoId);
      if (r.enLaNube.isNotEmpty && !_subio.isClosed) _subio.add(eventoId);
    } catch (e) {
      debugPrint('Barra: no se pudo subir lo de las cajas ($eventoId): $e');
      _poner(eventoId, EstadoDeLaSubida(faltan: _subida.faltan(filas: filas, propias: propias), sinNube: true));
      if (esCaidaDeLaNube(e)) {
        _programar(eventoId, esperaConLaNubeCaida);
      } else {
        final n = (_fallos[eventoId] ?? 0) + 1;
        _fallos[eventoId] = n;
        _programar(eventoId, esperas[(n - 1).clamp(0, esperas.length - 1)]);
      }
    }
  }

  void _poner(String eventoId, EstadoDeLaSubida estado) {
    _estados[eventoId] = estado;
    if (!_cambios.isClosed) _cambios.add(eventoId);
  }

  void cerrar() {
    _cerrado = true;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    unawaited(_cambios.close());
    unawaited(_subio.close());
  }
}
