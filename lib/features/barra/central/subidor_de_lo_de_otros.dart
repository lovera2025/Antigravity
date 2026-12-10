import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/services/avance_de_la_subida.dart';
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
  /// Filas de otros equipos que todavía no están confirmadas en la nube.
  final int faltan;

  /// **Filas que la nube tiene distintas y esta central no toca** (6-dic-2026): las sube
  /// su tablet. Antes contaban como hechas.
  final int lasSubeSuTablet;

  /// Si la última vuelta no pudo hablar con la nube (la red).
  final bool sinNube;

  /// **La nube contestó con un error que no es de la red** (la sesión, una regla suya),
  /// en palabras (6-dic-2026): antes se decía "Sin internet".
  final String? noAcepto;

  /// No se pudo leer lo de la fiesta en este equipo: no se sabe cuánto falta.
  final bool noSePudoLeer;

  /// Cuándo terminó la última vuelta que dejó todo en la nube.
  final DateTime? todoEnLaNubeA;

  /// Cuánto va la vuelta ("Subiendo 120 de 807 · 14 %").
  final AvanceDeLaSubida? avance;

  const EstadoDeLaSubida({
    this.faltan = 0,
    this.lasSubeSuTablet = 0,
    this.sinNube = false,
    this.noAcepto,
    this.noSePudoLeer = false,
    this.todoEnLaNubeA,
    this.avance,
  });

  bool get todoEnLaNube =>
      faltan == 0 && lasSubeSuTablet == 0 && !sinNube && noAcepto == null && !noSePudoLeer;

  /// Lo que dice el panel de la central, con las palabras de la subida
  /// ([PalabrasDeLaSubida]): "Lo de las cajas: todo en la nube", "Lo de las cajas:
  /// Subiendo 120 de 807 · 14 %", "Lo de las cajas: Sin internet · 40 por subir: se suben
  /// cuando vuelva", "Lo de las cajas: La nube no aceptó: hay que volver a entrar".
  PalabrasDeLaSubida palabras({required DateTime ahora}) {
    const de = 'Lo de las cajas';
    final suTablet = lasSubeSuTablet == 0
        ? ''
        : ' · ${lasSubeSuTablet == 1 ? '1 la sube su tablet' : '$lasSubeSuTablet las sube su tablet'}';
    if (noSePudoLeer) return const PalabrasDeLaSubida('$de: ${PalabrasDeLaSubida.noSePudoContar}', TonoDeLaSubida.mal);
    if (todoEnLaNube) return const PalabrasDeLaSubida('$de: todo en la nube', TonoDeLaSubida.bien);
    if (noAcepto != null) return PalabrasDeLaSubida('$de: La nube no aceptó: $noAcepto$suTablet', TonoDeLaSubida.mal);
    if (faltan == 0) {
      // Lo que le toca a esta central está; lo demás lo sube su tablet.
      return PalabrasDeLaSubida('$de: en la nube$suTablet', TonoDeLaSubida.espera);
    }
    final p = PalabrasDeLaSubida.de(quedan: faltan, avance: avance, conInternet: !sinNube, ahora: ahora);
    return PalabrasDeLaSubida('$de: ${p.texto}$suTablet', p.tono);
  }

  /// [palabras], con la hora de ahora.
  String get enPalabras => palabras(ahora: DateTime.now()).texto;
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

  /// Cuántas veces se pidió una vuelta por fiesta: si llega un pedido mientras una vuelta
  /// sube, esa vuelta no saca la marca (6-dic-2026: la sacaba, y si la app se reiniciaba
  /// lo que llegó en el medio no se subía).
  final _pedidos = <String, int>{};
  Future<void> _enCurso = Future<void>.value();
  bool _cerrado = false;

  /// Cómo va la subida de [eventoId]. Null: todavía no se dio ninguna vuelta.
  EstadoDeLaSubida? estadoDe(String eventoId) => _estados[eventoId];

  /// La fiesta cuyo estado cambió.
  Stream<String> get cambios => _cambios.stream;

  /// La fiesta que terminó una vuelta con algo confirmado: la central les avisa a las
  /// tablets ([CentralBarra.avisarQueSubio]).
  Stream<String> get subio => _subio.stream;

  /// **Lo que la nube tiene igual, ahora**, de lo que una tablet tiene en su cola
  /// (6-dic-2026): se lee de la nube y se compara con lo que mandó la tablet. Sin internet,
  /// o si la nube no contesta, nada.
  Future<List<EnLaNube>> confirmadasDe(Iterable<EnLaNube> pedidas) async {
    if (_cerrado || !_hayInternet()) return const [];
    try {
      return await _subida.confirmarContraLaNube(pedidas);
    } catch (e) {
      debugPrint('Barra: no se pudo comparar con la nube lo que pregunta una tablet: $e');
      return const [];
    }
  }

  /// Llegó algo de otro equipo a [eventoId] (o se prendió la central): se anota y, en
  /// [demora], se da una vuelta.
  void pedir(String eventoId) {
    if (_cerrado) return;
    _pedidos[eventoId] = (_pedidos[eventoId] ?? 0) + 1;
    // Si no se puede anotar (10-dic-2026), se dice y se sigue: la vuelta igual se da.
    unawaited(_marca.poner(eventoId).catchError((Object e) {
      debugPrint('Barra: no se pudo anotar lo que hay que subir ($eventoId): $e');
    }));
    _programar(eventoId, demora);
  }

  /// **Esta central se hace cargo de subir lo de [eventoId]** (10-dic-2026, "las tablets le
  /// pasan todo al celu y el celu sube"): la marca queda **guardada en el equipo antes** de
  /// que la central le diga a una caja "lo tengo" (así, aunque la app se cierre, al abrirla
  /// o al volver internet se sube) y se pide una vuelta. False si no se pudo guardar: no se
  /// acusa nada y la caja sigue con todo en su cola.
  Future<bool> hacerseCargo(String eventoId) async {
    if (_cerrado) return false;
    try {
      await _marca.poner(eventoId);
    } catch (e) {
      debugPrint('Barra: no se pudo anotar lo que hay que subir ($eventoId): $e');
      return false;
    }
    pedir(eventoId);
    return true;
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
    final pedidosAlEmpezar = _pedidos[eventoId] ?? 0;
    final Map<String, List<Map<String, Object?>>> filas;
    final Set<String> propias;
    try {
      // Entera, o nada (6-dic-2026): con una tabla sin leer, "faltan" daba 0 y se decía
      // "todo en la nube".
      filas = await _barra.filasDeLaFiestaEnteras(eventoId);
      propias = await _barra.idsEnLaCola();
    } catch (e) {
      debugPrint('Barra: no se pudo leer lo de la fiesta para subirlo ($eventoId): $e');
      _poner(eventoId, const EstadoDeLaSubida(noSePudoLeer: true));
      _programar(eventoId, esperaConLaNubeCaida);
      return;
    }
    final inicio = _subida.loQueFalta(filas: filas, propias: propias);
    AvanceDeLaSubida? avance(int quedan) => AvanceDeLaSubida.siguiente(
          _estados[eventoId]?.avance,
          quedan: quedan,
          confirmadas: _subida.confirmadasEnLaSesion,
          conInternet: _hayInternet(),
          ahora: _ahora(),
        );
    if (!_hayInternet()) {
      _poner(
        eventoId,
        EstadoDeLaSubida(
          faltan: inicio.faltan,
          lasSubeSuTablet: inicio.lasSubeSuTablet,
          sinNube: true,
          avance: avance(inicio.faltan),
        ),
      );
      return; // La vuelta la vuelve a pedir [alVolverInternet].
    }
    // Mientras sube, después de cada tanda: cuánto va.
    _subida.alAvanzar = (n) {
      final quedan = inicio.faltan - n < 0 ? 0 : inicio.faltan - n;
      _poner(
        eventoId,
        EstadoDeLaSubida(faltan: quedan, lasSubeSuTablet: inicio.lasSubeSuTablet, avance: avance(quedan)),
      );
    };
    try {
      final r = await _subida.subir(eventoId, filas: filas, propias: propias);
      _fallos.remove(eventoId);
      // Lo que falta, **releído** (6-dic-2026): lo que llegó mientras subía también cuenta.
      final ahora = await _barra.filasDeLaFiestaEnteras(eventoId);
      final falta = _subida.loQueFalta(filas: ahora, propias: await _barra.idsEnLaCola());
      _poner(
        eventoId,
        EstadoDeLaSubida(
          faltan: falta.faltan,
          lasSubeSuTablet: falta.lasSubeSuTablet,
          todoEnLaNubeA: falta.nada ? _ahora() : null,
          avance: avance(falta.faltan),
        ),
      );
      // La marca se saca solo con todo confirmado y si no llegó nada mientras subía.
      if (falta.nada && (_pedidos[eventoId] ?? 0) == pedidosAlEmpezar) await _marca.sacar(eventoId);
      // Lo que la nube todavía no tiene igual se vuelve a mirar (sin martillar).
      if (falta.faltan > 0) _programar(eventoId, esperaConLaNubeCaida);
      if (r.enLaNube.isNotEmpty && !_subio.isClosed) _subio.add(eventoId);
    } catch (e) {
      debugPrint('Barra: no se pudo subir lo de las cajas ($eventoId): $e');
      final caida = esCaidaDeLaNube(e);
      final antes = _estados[eventoId];
      _poner(
        eventoId,
        EstadoDeLaSubida(
          faltan: antes?.faltan ?? inicio.faltan,
          lasSubeSuTablet: antes?.lasSubeSuTablet ?? inicio.lasSubeSuTablet,
          sinNube: caida,
          // Un error que no es de la red se dice como es (6-dic-2026): antes, "Sin internet".
          noAcepto: caida ? null : motivoEnPalabras(_comoError(e)),
          avance: antes?.avance,
        ),
      );
      if (caida) {
        _programar(eventoId, esperaConLaNubeCaida);
      } else {
        final n = (_fallos[eventoId] ?? 0) + 1;
        _fallos[eventoId] = n;
        _programar(eventoId, esperas[(n - 1).clamp(0, esperas.length - 1)]);
      }
    } finally {
      _subida.alAvanzar = null;
    }
  }

  /// El error como lo anota la cola, para decirlo en palabras.
  static String _comoError(Object e) => queDijoLaNube(e) == QueDijoLaNube.sinPermiso ? 'SIN_PERMISO: $e' : '$e';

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
