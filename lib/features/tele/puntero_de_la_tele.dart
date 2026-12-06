import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'aparato_de_la_tele.dart';

/// Si este aparato es una tele (`AparatoDeLaTele.esTele`). Falso en la PC, en una
/// tablet y mientras no contesta. Los tests lo reemplazan.
final esTeleProvider = FutureProvider<bool>((ref) => AparatoDeLaTele.esTele());

/// La cuenta del puntero de la tele, sin pantalla (30-nov-2026, pedido del usuario: "que
/// al entrar en la app me dé un mouse para seleccionar"): dónde está, cuánto avanza con
/// cada flecha (arranca despacio y se acelera mientras se la mantiene) y, contra un
/// borde, cuánto desplazar la lista que está debajo.
class MovimientoDelPuntero {
  MovimientoDelPuntero(Size tamano)
    : _tamano = tamano,
      posicion = Offset(tamano.width / 2, tamano.height / 2);

  Size _tamano;

  /// Dónde está la punta de la flecha, en la pantalla.
  Offset posicion;

  int _seguidas = 0;

  static const pasoInicial = 12.0;
  static const aceleracion = 3.0;
  static const pasoMaximo = 44.0;

  /// Lo que se desplaza una lista por cada flecha contra el borde.
  static const desplazamiento = 160.0;

  Size get tamano => _tamano;

  /// Si la pantalla cambia (al girar), el puntero queda adentro.
  set tamano(Size t) {
    _tamano = t;
    posicion = _acotar(posicion);
  }

  double get paso =>
      math.min(pasoMaximo, pasoInicial + _seguidas * aceleracion);

  /// Mueve hacia [direccion] (una de las cuatro, de largo 1); [repite] si la flecha
  /// sigue apretada. Devuelve cuánto desplazar si ya estaba contra ese borde; null si
  /// se movió.
  Offset? mover(Offset direccion, {bool repite = false}) {
    _seguidas = repite ? _seguidas + 1 : 0;
    final antes = posicion;
    posicion = _acotar(posicion + direccion * paso);
    if ((posicion - antes).distance < 0.5) return direccion * desplazamiento;
    return null;
  }

  Offset _acotar(Offset p) => Offset(
    p.dx.clamp(0.0, math.max(0.0, _tamano.width - 1)),
    p.dy.clamp(0.0, math.max(0.0, _tamano.height - 1)),
  );
}

/// El puntero de la tele: las flechas del control lo mueven y OK hace clic, como un
/// dedo (30-nov-2026). Va en el `builder` del `MaterialApp`, encima de todo.
///
/// - **Solo en una tele** ([esTeleProvider]): en la PC y en las tablets devuelve el hijo
///   tal cual, sin nada alrededor.
/// - **No en el tótem**: `PantallaTele` lo apaga con [SinPuntero] mientras está a la vista,
///   y su menú sigue con las flechas y OK como siempre (lo eligió el usuario).
/// - **Atrás no se toca**: cierra un diálogo o vuelve, como siempre.
/// - Mientras está prendido, un `Shortcuts` frena las flechas y OK para que no muevan
///   también el foco ni aprieten otro botón: lo único que aprieta es el puntero.
class PunteroDeLaTele extends ConsumerStatefulWidget {
  const PunteroDeLaTele({super.key, required this.child});

  final Widget child;

  /// Cuántas pantallas lo apagan ([SinPuntero]).
  static final apagados = ValueNotifier<int>(0);

  /// Para las pruebas: vuelve a cero.
  @visibleForTesting
  static void olvidar() => apagados.value = 0;

  /// El dispositivo del dedo y el de la rueda, lejos de los de verdad.
  static const dedo = 7731;
  static const rueda = 7732;

  static final flechas = <LogicalKeyboardKey, Offset>{
    LogicalKeyboardKey.arrowUp: Offset(0, -1),
    LogicalKeyboardKey.arrowDown: Offset(0, 1),
    LogicalKeyboardKey.arrowLeft: Offset(-1, 0),
    LogicalKeyboardKey.arrowRight: Offset(1, 0),
  };

  static final ok = <LogicalKeyboardKey>{
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.gameButtonA,
  };

  static final _frenos = <ShortcutActivator, Intent>{
    for (final k in [...flechas.keys, ...ok])
      SingleActivator(k): const DoNothingAndStopPropagationIntent(),
  };

  @override
  ConsumerState<PunteroDeLaTele> createState() => _PunteroDeLaTeleState();
}

class _PunteroDeLaTeleState extends ConsumerState<PunteroDeLaTele> {
  // El hijo con llave: al saber que es una tele, la app no pierde lo que estaba haciendo.
  final _llave = GlobalKey();
  final _cambio = ValueNotifier<int>(0);
  MovimientoDelPuntero? _mov;
  bool _activo = false;
  bool _apretado = false;
  bool _ruedaAgregada = false;
  int _toque = 900000;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_tecla);
    PunteroDeLaTele.apagados.addListener(_alCambiarApagados);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_tecla);
    PunteroDeLaTele.apagados.removeListener(_alCambiarApagados);
    _soltarTodo();
    _cambio.dispose();
    super.dispose();
  }

  void _alCambiarApagados() {
    if (mounted) setState(() {});
  }

  bool _tecla(KeyEvent e) {
    if (!_activo || _mov == null) return false;
    final dir = PunteroDeLaTele.flechas[e.logicalKey];
    if (dir != null) {
      if (e is! KeyUpEvent) _moverHacia(dir, repite: e is KeyRepeatEvent);
      return true;
    }
    if (PunteroDeLaTele.ok.contains(e.logicalKey)) {
      if (e is KeyDownEvent) _apretar();
      if (e is KeyUpEvent) _soltar();
      return true;
    }
    return false;
  }

  void _moverHacia(Offset dir, {required bool repite}) {
    final mov = _mov!;
    final desplazar = mov.mover(dir, repite: repite);
    final p = mov.posicion;
    _cambio.value++;
    if (_apretado) {
      GestureBinding.instance.handlePointerEvent(
        PointerMoveEvent(
          pointer: _toque,
          device: PunteroDeLaTele.dedo,
          position: p,
          delta: dir * mov.paso,
          buttons: kPrimaryButton,
        ),
      );
    } else if (desplazar != null) {
      _desplazar(p, desplazar);
    }
  }

  void _apretar() {
    if (_apretado) return;
    _apretado = true;
    _toque++;
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(
        pointer: _toque,
        device: PunteroDeLaTele.dedo,
        position: _mov!.posicion,
      ),
    );
    _cambio.value++;
  }

  void _soltar() {
    if (!_apretado) return;
    _apretado = false;
    GestureBinding.instance.handlePointerEvent(
      PointerUpEvent(
        pointer: _toque,
        device: PunteroDeLaTele.dedo,
        position: _mov!.posicion,
      ),
    );
    _cambio.value++;
  }

  /// Contra un borde, la flecha desplaza lo que está debajo, como la rueda del mouse.
  ///
  /// **Si justo en el borde no hay nada que se desplace** (una barra fija abajo, o el
  /// borde cae fuera de un diálogo), busca hacia adentro la lista más cercana y la
  /// desplaza a ella (6.9.10, pedido del usuario: "pongo el mouse como tope de pie y
  /// debería irse para abajo, y no pasa", en el cierre de caja y al bajar la versión).
  void _desplazar(Offset borde, Offset delta) {
    final p = dondeDesplazar(borde, delta, _hayListaEn);
    if (!_ruedaAgregada) {
      GestureBinding.instance.handlePointerEvent(
        PointerAddedEvent(
          device: PunteroDeLaTele.rueda,
          kind: PointerDeviceKind.mouse,
          position: p,
        ),
      );
      _ruedaAgregada = true;
    }
    GestureBinding.instance.handlePointerEvent(
      PointerScrollEvent(
        device: PunteroDeLaTele.rueda,
        kind: PointerDeviceKind.mouse,
        position: p,
        scrollDelta: delta,
      ),
    );
  }

  /// Si en [q] hay algo que se desplaza en el sentido de [delta] (una lista, un
  /// diálogo largo).
  bool _hayListaEn(Offset q, Offset delta) {
    if (!mounted) return false;
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, q, View.of(context).viewId);
    for (final e in result.path) {
      final t = e.target;
      if (t is RenderViewportBase) {
        if ((t.axis == Axis.vertical) == (delta.dy != 0)) return true;
      } else if (t is RenderAbstractViewport) {
        return true;
      }
    }
    return false;
  }

  /// Dónde mandar la rueda: en [borde] si ahí hay una lista; si no, la más cercana
  /// hacia adentro (de a 24 puntos, hasta el 60 % de la pantalla). **Si en esa línea no
  /// hay ninguna, prueba la del medio de la pantalla** (6-dic-2026, la foto de la tele:
  /// con el puntero al costado de un cartel, como SUMAR UN CELULAR, la flecha abajo no
  /// bajaba el cartel; los carteles van en el medio). Sin ninguna, en el borde, como antes.
  @visibleForTesting
  Offset dondeDesplazar(
    Offset borde,
    Offset delta,
    bool Function(Offset q, Offset delta) hayLista,
  ) {
    final tam = _mov?.tamano ?? Size.zero;
    final vertical = delta.dy != 0;
    final adentro = vertical
        ? Offset(0, delta.dy > 0 ? -24 : 24)
        : Offset(delta.dx > 0 ? -24 : 24, 0);
    final limite = (vertical ? tam.height : tam.width) * 0.6;
    Offset? buscarDesde(Offset inicio) {
      var q = inicio;
      for (var recorrido = 0.0; recorrido <= limite; recorrido += 24) {
        if (hayLista(q, delta)) return q;
        q += adentro;
      }
      return null;
    }

    final medio = vertical
        ? Offset(tam.width / 2, borde.dy)
        : Offset(borde.dx, tam.height / 2);
    return buscarDesde(borde) ?? buscarDesde(medio) ?? borde;
  }

  void _soltarTodo() {
    final p = _mov?.posicion ?? Offset.zero;
    if (_apretado) {
      _apretado = false;
      GestureBinding.instance.handlePointerEvent(
        PointerCancelEvent(
          pointer: _toque,
          device: PunteroDeLaTele.dedo,
          position: p,
        ),
      );
    }
    if (_ruedaAgregada) {
      _ruedaAgregada = false;
      GestureBinding.instance.handlePointerEvent(
        PointerRemovedEvent(
          device: PunteroDeLaTele.rueda,
          kind: PointerDeviceKind.mouse,
          position: p,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final esTele = ref.watch(esTeleProvider).value ?? false;
    final hijo = KeyedSubtree(key: _llave, child: widget.child);
    if (!esTele) {
      _activo = false;
      return hijo;
    }
    final activo = PunteroDeLaTele.apagados.value == 0;
    if (_activo && !activo) {
      // Al entrar al tótem: nada queda apretado. Fuera del dibujo, no en el medio.
      SchedulerBinding.instance.addPostFrameCallback((_) => _soltarTodo());
    }
    _activo = activo;
    return Shortcuts(
      shortcuts: activo
          ? PunteroDeLaTele._frenos
          : const <ShortcutActivator, Intent>{},
      child: LayoutBuilder(
        builder: (context, c) {
          final tam = c.biggest;
          if (tam.isFinite) {
            final mov = _mov;
            if (mov == null) {
              _mov = MovimientoDelPuntero(tam);
            } else if (mov.tamano != tam) {
              mov.tamano = tam;
            }
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              hijo,
              if (activo && _mov != null)
                IgnorePointer(
                  child: ValueListenableBuilder<int>(
                    valueListenable: _cambio,
                    builder: (context, _, _) => CustomPaint(
                      key: const ValueKey('puntero_de_la_tele'),
                      painter: _PintorDelPuntero(
                        _mov!.posicion,
                        apretado: _apretado,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// La pantalla que lo apaga mientras está a la vista: `PantallaTele` (el tótem).
class SinPuntero extends StatefulWidget {
  const SinPuntero({super.key, required this.child});

  final Widget child;

  @override
  State<SinPuntero> createState() => _SinPunteroState();
}

class _SinPunteroState extends State<SinPuntero> {
  @override
  void initState() {
    super.initState();
    // Después del dibujo: cambiarlo en medio del build avisaría a quien lo escucha.
    SchedulerBinding.instance.addPostFrameCallback(
      (_) => PunteroDeLaTele.apagados.value++,
    );
  }

  @override
  void dispose() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final v = PunteroDeLaTele.apagados.value;
      PunteroDeLaTele.apagados.value = v > 0 ? v - 1 : 0;
    });
    // Cuando se cierra la última pantalla, puede no venir otro cuadro: se pide uno.
    SchedulerBinding.instance.scheduleFrame();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Una flecha de mouse blanca con borde oscuro; la punta está en [punta]. Apretada, un
/// poco más chica.
class _PintorDelPuntero extends CustomPainter {
  _PintorDelPuntero(this.punta, {required this.apretado});

  final Offset punta;
  final bool apretado;

  static const _forma = <Offset>[
    Offset(0, 0),
    Offset(0, 26),
    Offset(7, 20),
    Offset(12, 31),
    Offset(17, 29),
    Offset(12, 18),
    Offset(21, 18),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final escala = apretado ? 0.85 : 1.0;
    final path = Path()
      ..addPolygon([for (final p in _forma) punta + p * escala], true);
    canvas.drawShadow(path, Colors.black, 3, false);
    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_PintorDelPuntero old) =>
      old.punta != punta || old.apretado != apretado;
}
