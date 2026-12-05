import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/services/app_update_checker.dart';
import '../../core/services/sync_engine.dart';
import '../../models/evento.dart';
import '../barra/services/pantalla_despierta.dart';
import '../common/providers/admin_provider.dart';
import '../recepcion/central/central_provider.dart';
import '../recepcion/central/central_puerta.dart' show PuestoConectado;
import '../recepcion/central/codigo_central.dart';
import '../recepcion/central/ocupacion_de_las_teles.dart';
import '../recepcion/central/pedidos_de_la_puerta.dart';
import '../recepcion/providers/recepcion_provider.dart';
import '../recepcion/providers/sin_internet_provider.dart';
import '../recepcion/services/puerta_del_evento.dart';
import '../recepcion/widgets/linea_sin_internet.dart';
import '../totem/providers/totem_config_provider.dart';
import '../totem/widgets/totem_local.dart';
import 'aparato_de_la_tele.dart';
import 'calidad_de_la_tele.dart';
import 'celulares_de_la_tele.dart';
import 'cliente_de_la_tele.dart';
import 'fluidez.dart';
import 'giro_de_la_tele.dart';
import 'modo_tele.dart';
import 'actualizar_la_tele.dart';
import 'preparar_las_fiestas.dart';
import 'puntero_de_la_tele.dart';
import 'red_de_la_tele.dart';
import 'teclado_de_la_tele.dart';
import 'tele_segunda_provider.dart';
import 'toma_la_lista.dart';

const _oro = Color(0xFFD4AF37);
const _perla = Color(0xFFE8E6F0);
const _panel = Color(0xF0141220);
const _ambar = Color(0xFFFBBF24);
const _verde = Color(0xFF4ADE80);

TextStyle _letra(double size, {Color color = _perla, bool negrita = false}) =>
    GoogleFonts.outfit(
      fontSize: size,
      color: color,
      fontWeight: negrita ? FontWeight.w700 : FontWeight.w400,
    );

/// **La pantalla de la tele** (la tele es el tótem, 24-nov-2026): el tótem de
/// la fiesta a pantalla completa y, con el OK del control, un menú chico.
///
/// - La **Tele 1** prende la central de la puerta: los celulares escanean el
///   QR del menú y marcan en la base de esta tele. La Tele 2 se le engancha.
/// - La **Tele 2** busca a la Tele 1 por el wifi y copia su lista.
/// - Cada tele **saluda solo lo de su recepcionista** ([seSaludaEnLaTele]):
///   el plano, la mesa que se enciende y la flecha del camino, como siempre.
///
/// **Desde acá no hay camino al panel ni a cobrar**: lo único que sale de la
/// tele es "Salir del modo tele", con el PIN del jefe
/// (`test/modo_tele_cerrado_test.dart`).
class PantallaTele extends ConsumerStatefulWidget {
  const PantallaTele({
    super.key,
    this.ahora = DateTime.now,
    this.conDiagnostico = false,
    this.fluida = true,
  });

  /// Lo quieto en foto y el fondo en chico ([TotemLocal.enLaTele]). Siempre
  /// prendido; solo la app de prueba lo apaga (`--dart-define=fluida=no`) para
  /// medir el antes y el después en el mismo aparato.
  final bool fluida;

  /// El reloj: las pruebas lo fijan.
  final DateTime Function() ahora;

  /// "Cómo anda" en el menú, con los números (imágenes por segundo, lo que
  /// tarda cada una, el aparato). **Solo la app de prueba**
  /// (`tool/tele_prueba.dart`): en la app de verdad no se ve ningún número
  /// (pedido del usuario, 25-nov-2026; `test/pantalla_tele_test.dart`).
  final bool conDiagnostico;

  @override
  ConsumerState<PantallaTele> createState() => _PantallaTeleState();
}

enum _Vista {
  menu,
  celulares,
  fiestas,
  confirmarEscuela,
  girar,
  pin,
  direccion,
  dosRedes,
  liberar,
  // "Celulares de la puerta" y SACAR (5-dic-2026).
  celularesDeLaPuerta,
  sacar,
}

class _PantallaTeleState extends ConsumerState<PantallaTele> {
  final _foco = FocusNode(debugLabel: 'tele');
  final _fluidez = Fluidez();
  _Vista? _vista;
  String? _prendidaPara;

  /// La escuela que se eligió en LA FIESTA, esperando el OK del cartel.
  Evento? _porElegir;
  StreamSubscription<Set<String>>? _bajadas;
  StreamSubscription<Set<String>>? _apariencias;
  Timer? _relectura;
  Timer? _ayuda;
  bool _mostrarAyuda = true;

  /// Quién la maneja, para avisarlo un rato cuando cambia.
  List<String> _manejanAntes = const [];
  Timer? _borrarManejan;
  bool _mostrarManejan = false;

  /// De cuánto va el fondo: arranca a la mitad y, si la tele no llega, baja
  /// sola (`AjusteDeLaTele`), callada.
  final _ajuste = AjusteDeLaTele();
  Timer? _mirarFluidez;
  bool _hayTotem = false;

  // ── La Tele 2 toma la lista sola (29-nov-2026, `TomaLaLista`) ─────────────
  Timer? _mirarLaToma;

  /// Desde cuándo esta Tele 2 está sin la Tele 1 (con el reloj de la pantalla).
  DateTime? _sinLaTele1Desde;

  /// Cuánto falta para tomar la lista, o null si no corresponde.
  Duration? _faltaParaTomar;
  var _tomando = false;

  /// **La Tele 2 se vuelve a dibujar cuando la Tele 1 le cuenta quién la ocupa** o cambia
  /// cómo está su conexión (revisión del 2-dic): el cliente guardaba el dato pero la pantalla
  /// no se enteraba, y abajo seguía "Tele 2 · libre" con una recepcionista adentro.
  ClienteDeLaTele? _segundaEscuchada;
  (TeleOcupada?, EstadoDeLaSegunda)? _segundaVista;

  void _escucharLaSegunda(ClienteDeLaTele? s) {
    if (identical(s, _segundaEscuchada)) return;
    try {
      _segundaEscuchada?.removeListener(_cambioLaSegunda);
    } catch (_) {
      // Ya se soltó (la Tele 2 se desenganchó): no queda nada que escuchar.
    }
    _segundaEscuchada = s;
    _segundaVista = s == null ? null : (s.ocupada, s.estado);
    s?.addListener(_cambioLaSegunda);
  }

  void _cambioLaSegunda() {
    final s = _segundaEscuchada;
    if (!mounted || s == null) return;
    final ahora = (s.ocupada, s.estado);
    if (ahora == _segundaVista) return;
    _segundaVista = ahora;
    setState(() {});
  }

  /// Cada segundo, en la Tele 2: la cuenta y, al llegar a cero, pasa a principal sola.
  void _mirarSiTomaLaLista() {
    if (!mounted) return;
    final modo = ref.read(modoTeleProvider);
    final s = ref.read(teleSegundaProvider);
    final esSegunda = modo?.papel == PapelDeLaTele.segunda && s != null;
    final conectada = s?.estado == EstadoDeLaSegunda.conectada;
    if (!esSegunda || conectada) {
      _sinLaTele1Desde = null;
    } else {
      _sinLaTele1Desde ??= widget.ahora();
    }
    final falta = esSegunda
        ? TomaLaLista.falta(
            estuvoConectada: s.codigo != null,
            conectada: conectada,
            sinLaTele1Desde: _sinLaTele1Desde,
            ahora: widget.ahora(),
          )
        : null;
    if (falta?.inSeconds != _faltaParaTomar?.inSeconds) setState(() => _faltaParaTomar = falta);
    if (falta == Duration.zero && !_tomando && modo != null) {
      _tomando = true;
      // Sola, sin abrir nada encima del tótem (nadie está con el control).
      unawaited(_pasarAPrincipal(modo, mostrarCelulares: false).whenComplete(() => _tomando = false));
    }
  }

  /// La Tele 1 que se volvió a prender y ve que otra ya tomó la lista de su escuela
  /// (29-nov-2026): se pone sola como Tele 2.
  Future<void> _volverComoTele2() async {
    final modo = ref.read(modoTeleProvider);
    if (modo == null || modo.papel != PapelDeLaTele.principal) return;
    ref.read(otraTeleTomoLaListaProvider.notifier).olvidar();
    await TomaGuardada.borrar();
    // Solo por esta noche (2-dic-2026): la siguiente vuelve a ser la Tele 1 ([_mirarLaVuelta]).
    await ref.read(modoTeleProvider.notifier).ponerComoTele2PorEstaNoche(
          ModoTele(PapelDeLaTele.segunda, fondoQuieto: modo.fondoQuieto),
          CodigoCentral.claveDeLaNoche(widget.ahora()),
        );
    if (!mounted) return;
    _mostrarAviso('Otra tele ya tenía la lista: esta pasó a ser la Tele 2.');
  }

  /// La tele que tomó la lista ve que la Tele 1 de verdad estaba viva (29-nov-2026): le
  /// devuelve la lista y vuelve a ser la Tele 2. Los celulares ya saben dónde está la Tele 1.
  Future<void> _devolverLaLista() async {
    final modo = ref.read(modoTeleProvider);
    if (modo == null || modo.papel != PapelDeLaTele.principal) return;
    ref.read(laTele1EstaVivaProvider.notifier).olvidar();
    await TomaGuardada.borrar();
    // Un momento para que el aviso a los celulares salga antes de apagar la central.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    await ref.read(modoTeleProvider.notifier).poner(ModoTele(PapelDeLaTele.segunda, fondoQuieto: modo.fondoQuieto));
    if (!mounted) return;
    _mostrarAviso('La Tele 1 estaba andando: esta le devolvió la lista y vuelve a ser la Tele 2.');
  }

  /// **La Tele 1 que pasó a Tele 2 una noche** (otra tele tenía su lista) **vuelve a ser la
  /// Tele 1 la noche siguiente** (2-dic-2026). Sin esto, después de una prueba con la Tele 1
  /// apagada más de 3 minutos, las dos teles amanecían como Tele 2 y ninguna tenía la lista.
  Future<void> _mirarLaVuelta() async {
    final noche = await VueltaComoTele2.leer();
    if (!mounted || noche == null) return;
    final modo = ref.read(modoTeleProvider);
    if (modo == null || modo.papel != PapelDeLaTele.segunda) {
      await VueltaComoTele2.borrar();
      return;
    }
    // Esa misma noche sigue de Tele 2: la otra tiene la lista.
    if (noche == CodigoCentral.claveDeLaNoche(widget.ahora())) return;
    await ref.read(modoTeleProvider.notifier).poner(ModoTele(PapelDeLaTele.principal, fondoQuieto: modo.fondoQuieto));
  }

  /// Lo que tomó esta tele, guardado (29-nov-2026): reiniciada esa noche, lo vuelve a tomar; la
  /// noche siguiente vuelve a ser la Tele 2.
  Future<void> _mirarLaTomaGuardada() async {
    final t = await TomaGuardada.leer();
    if (!mounted || t == null) return;
    final modo = ref.read(modoTeleProvider);
    if (modo == null || modo.papel != PapelDeLaTele.principal) {
      await TomaGuardada.borrar();
      return;
    }
    if (t.noche != CodigoCentral.claveDeLaNoche(widget.ahora())) {
      await TomaGuardada.borrar();
      await ref.read(modoTeleProvider.notifier).poner(ModoTele(PapelDeLaTele.segunda, fondoQuieto: modo.fondoQuieto));
      return;
    }
    final central = ref.read(centralDeLaPuertaProvider);
    if (central.prendida && central.esTele) {
      ref.read(centralDeLaPuertaProvider.notifier).tomeLaListaDe(t.escuela);
    } else {
      _atenderTambien = t.escuela;
    }
  }

  /// Solo con [PantallaTele.conDiagnostico].
  AparatoDeLaTele? _aparato;

  /// Las medidas del último minuto, con su hora.
  final _ultimas = <(DateTime, MedidaDeFluidez)>[];

  /// La peor del último minuto (en la app de prueba: hacer entrar a alguien,
  /// abrir el menú y mirar esto).
  MedidaDeFluidez? get _peor => _ultimas.isEmpty
      ? null
      : _ultimas
          .map((x) => x.$2)
          .reduce((a, b) => a.porSegundo <= b.porSegundo ? a : b);

  /// Las imágenes por segundo de la pantalla.
  double get _hz {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    final hz = views.isEmpty ? 60.0 : views.first.display.refreshRate;
    return hz.isFinite && hz >= 20 ? hz : 60;
  }

  /// Cuándo arrancó: los primeros segundos (preparar las fotos, girar la
  /// pantalla) no cuentan para decidir.
  final _arranco = DateTime.now();
  static const _sinMirarAlArrancar = Duration(seconds: 15);

  void _mirar() {
    if (!mounted || !_hayTotem || _vista != null) return;
    _fluidez.tope = _hz;
    final m = _fluidez.medida;
    // Lo de cada 5 s del último minuto: lo peor es lo de la última bienvenida.
    if (m != null) {
      final ahora = DateTime.now();
      _ultimas
        ..add((ahora, m))
        ..removeWhere((x) => ahora.difference(x.$1) > const Duration(minutes: 1));
    }
    // En la app de prueba, cada medida al registro (`adb logcat -s flutter`).
    if (widget.conDiagnostico) {
      debugPrint('fluidez: ${Fluidez.detalle(m)} · '
          '${widget.fluida ? _ajuste.fondo.nombre : 'como antes'}');
    }
    if (!widget.fluida) return;
    if (DateTime.now().difference(_arranco) < _sinMirarAlArrancar) return;
    if (_ajuste.mirar(m, hz: _hz)) {
      setState(() {});
      unawaited(AjusteDeLaTele.guardar(_ajuste.fondo));
      _fluidez.olvidar();
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(PantallaDespierta.mantener(true));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    _fluidez.arrancar();
    unawaited(AjusteDeLaTele.leer().then((f) {
      if (mounted && f != _ajuste.fondo) setState(() => _ajuste.fondo = f);
    }));
    _mirarFluidez = Timer.periodic(const Duration(seconds: 5), (_) => _mirar());
    _mirarLaToma = Timer.periodic(const Duration(seconds: 1), (_) => _mirarSiTomaLaLista());
    unawaited(_mirarLaTomaGuardada());
    unawaited(_mirarLaVuelta());
    if (widget.conDiagnostico) {
      unawaited(AparatoDeLaTele.leer().then((a) {
        if (mounted) setState(() => _aparato = a);
      }));
    }
    // Lo que se bajó en la oficina con internet: una fiesta nueva aparece sola.
    _bajadas = ref.read(syncEngineProvider).cambiosBajadosStream.listen((t) {
      if (t.contains('eventos')) ref.invalidate(eventosActivosProvider);
    });
    // Lo que se guardó en Personalizar, en otra PC: la tele lo vuelve a leer
    // al momento (25-nov-2026).
    _apariencias = ref.read(syncEngineProvider).aparienciasCambiadasStream.listen((ids) {
      for (final id in ids) {
        ref.invalidate(totemConfigProvider(id));
      }
    });
    _relectura = Timer.periodic(const Duration(minutes: 10), (_) {
      ref.invalidate(eventosActivosProvider);
    });
    _ayuda = Timer(const Duration(seconds: 12), () {
      if (mounted) setState(() => _mostrarAyuda = false);
    });
  }

  @override
  void dispose() {
    _escucharLaSegunda(null);
    unawaited(PantallaDespierta.mantener(false));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    _fluidez.dispose();
    _mirarFluidez?.cancel();
    _mirarLaToma?.cancel();
    unawaited(_bajadas?.cancel());
    unawaited(_apariencias?.cancel());
    _relectura?.cancel();
    _ayuda?.cancel();
    _borrarManejan?.cancel();
    _borrarAviso?.cancel();
    _foco.dispose();
    super.dispose();
  }

  /// El cartel chico: "Caro pasó la Tele 1 a ESCUELA B" (25-nov-2026).
  String? _aviso;
  Timer? _borrarAviso;

  void _mostrarAviso(String texto) {
    setState(() => _aviso = texto);
    _borrarAviso?.cancel();
    _borrarAviso = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _aviso = null);
    });
  }

  /// Prende la central (Tele 1) o se engancha a la Tele 1 (Tele 2) para la
  /// fiesta de esta noche, una vez por fiesta y papel.
  void _asegurar(String eventoId, ModoTele modo) {
    // Con la noche: pasado el mediodía, la central sale con el código nuevo.
    final clave = '$eventoId|${modo.papel.name}|${modo.direccionAMano}|'
        '${CodigoCentral.claveDeLaNoche(widget.ahora())}';
    if (_prendidaPara == clave) return;
    _prendidaPara = clave;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (modo.papel == PapelDeLaTele.principal) {
        ref.read(teleSegundaProvider.notifier).soltar();
        final central = ref.read(centralDeLaPuertaProvider.notifier);
        // Prendida como tele, cambiar de escuela no la reinicia: la página
        // del celular ya está (revisión del 26-nov: se volvía a copiar en
        // cada cambio de escuela, antes de pasar a la otra).
        final yaPrendida = ref.read(centralDeLaPuertaProvider);
        if (!(yaPrendida.prendida && yaPrendida.esTele)) {
          await PaginaDelCelularEnAndroid.preparar();
          if (!mounted) return;
          ref.invalidate(paginaDelCelularProvider);
        }
        await central.prender(eventoId, comoTele: true);
        // Pasó a principal: la escuela de la Tele 1 que se apagó, también (o la misma, si las
        // dos teles tenían la misma escuela: igual queda anotado que la tomó, 29-nov-2026).
        final otra = _atenderTambien;
        _atenderTambien = null;
        if (mounted && otra != null) central.tomeLaListaDe(otra);
      } else {
        final central = ref.read(centralDeLaPuertaProvider);
        if (central.prendida) {
          await ref.read(centralDeLaPuertaProvider.notifier).apagar();
        }
        if (!mounted) return;
        ref
            .read(teleSegundaProvider.notifier)
            .conectar(eventoId, direccionAMano: modo.direccionAMano);
      }
    });
  }

  bool _seSaluda(String eventoId, ModoTele modo, String personaId) {
    final ahora = widget.ahora();
    final b = modo.papel == PapelDeLaTele.principal
        ? ref.read(centralDeLaPuertaProvider.notifier).bienvenidaDe(eventoId, personaId)
        : ref.read(teleSegundaProvider.notifier).bienvenida(personaId);
    return seSaludaEnLaTele(b, miTele: modo.numero, ahora: ahora);
  }

  // ── El control de la tele ─────────────────────────────────────────────────

  static final _abren = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
    LogicalKeyboardKey.gameButtonSelect,
    LogicalKeyboardKey.contextMenu,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.mediaPlayPause,
  };

  /// Solo Esc, del teclado de una PC. **Atrás del control no va acá** (30-nov-2026, en la
  /// Quint): llega como tecla y, al soltarla, Android la vuelve a mandar como el "volver"
  /// del sistema, que atiende el `PopScope`. Atendida en los dos lados, `_atras` corría dos
  /// veces: el menú se cerraba y se volvía a abrir ("no sale"). Ahora la atiende solo el
  /// `PopScope`, una vez, en cualquier versión de Android.
  static final _vuelven = {
    LogicalKeyboardKey.escape,
  };

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    // Atrás del control (o Esc del teclado): cierra lo abierto, o abre el menú.
    if (_vuelven.contains(e.logicalKey)) {
      _atras();
      return KeyEventResult.handled;
    }
    if (_vista != null) return KeyEventResult.ignored;
    if (_abren.contains(e.logicalKey)) {
      _abrir(_Vista.menu);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _abrir(_Vista? v) {
    setState(() => _vista = v);
    if (v == null) _foco.requestFocus();
  }

  /// Atrás: cierra lo abierto, o abre el menú. La app no se cierra con el
  /// control: el tótem tiene que quedar.
  void _atras() {
    switch (_vista) {
      case null:
        _abrir(_Vista.menu);
      case _Vista.menu:
        _abrir(null);
      case _Vista.pin:
        _soltarPin(false);
        _abrir(_Vista.menu);
      case _Vista.confirmarEscuela:
        _abrir(_Vista.fiestas);
      case _Vista.sacar:
        _abrir(_Vista.celularesDeLaPuerta);
      case _Vista.celulares:
      case _Vista.fiestas:
      case _Vista.girar:
      case _Vista.direccion:
      case _Vista.dosRedes:
      case _Vista.liberar:
      case _Vista.celularesDeLaPuerta:
        _abrir(_Vista.menu);
    }
  }

  // ── La pantalla ───────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final modo = ref.watch(modoTeleProvider);
    if (modo == null) return const SizedBox.shrink();
    // Todas las fiestas que vienen, listas sin internet (25-nov-2026).
    ref.watch(prepararLasFiestasProvider);
    // La escuela de esta tele: la cambia el control, un celular o la Tele 1.
    final elegida = ref.watch(fiestaDeLaTeleProvider);
    // "Caro pasó la Tele 1 a ESCUELA B": un rato, en un cartel chico.
    ref.listen(avisoEnLaTeleProvider, (_, aviso) {
      if (aviso != null) _mostrarAviso(aviso.$2);
    });
    // La Tele 1 que vuelve y ve que otra tomó la lista (29-nov-2026).
    ref.listen(otraTeleTomoLaListaProvider, (_, vio) {
      if (vio) unawaited(_volverComoTele2());
    });
    // La que tomó la lista ve a la Tele 1 viva (29-nov-2026).
    ref.listen(laTele1EstaVivaProvider, (_, vio) {
      if (vio) unawaited(_devolverLaLista());
    });
    final eventos = ref.watch(eventosActivosProvider);
    final fiesta = FiestaDeLaTele.de(
      eventos.value ?? const [],
      widget.ahora(),
      elegida: elegida,
    );
    final evento = fiesta.fiesta;
    _hayTotem = evento != null;
    if (evento != null) _asegurar(evento.id, modo);
    if (fiesta.hayQueElegir && _vista == null && eventos.hasValue) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _vista == null) _abrir(_Vista.fiestas);
      });
    }

    final central = ref.watch(centralDeLaPuertaProvider);
    final segunda = ref.watch(teleSegundaProvider);
    _escucharLaSegunda(segunda);
    // Quién ocupa esta tele (2-dic-2026): el último celular que escaneó su QR.
    final ocupada = modo.papel == PapelDeLaTele.principal ? central.ocupadas[1] : segunda?.ocupada;
    final manejan = [?ocupada?.nombre];
    _avisarSiCambianLosQueManejan(manejan);

    // El puntero de la tele no va acá: el menú del tótem se maneja con las flechas y
    // OK (30-nov-2026, lo eligió el usuario).
    return SinPuntero(
      child: PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => _atras(),
      child: Focus(
        focusNode: _foco,
        autofocus: true,
        onKeyEvent: _tecla,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Con el mouse o el dedo (la tablet, la ventana de prueba).
            onTap: _vista == null ? () => _abrir(_Vista.menu) : null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (evento == null)
                  _sinFiesta(eventos.isLoading && !eventos.hasValue, fiesta)
                else
                  TotemLocal(
                    key: ValueKey('tele-${evento.id}-${modo.papel.name}'),
                    eventoId: evento.id,
                    seSaluda: (id) => _seSaluda(evento.id, modo, id),
                    fondoQuieto:
                        modo.fondoQuieto || _ajuste.fondo == FondoDeLaTele.quieto,
                    // Lo quieto en foto y el fondo en chico: se ve igual y la
                    // placa de la tele llega (25-nov-2026).
                    enLaTele: widget.fluida,
                    escalaDelFondo: widget.fluida ? _ajuste.fondo.escala : 1,
                    ensayar: widget.fluida,
                  ),
                if (evento != null) _Vigia(eventoId: evento.id),
                Positioned(
                  left: 24,
                  bottom: 18,
                  child: _estadoAbajo(modo, central, segunda, ocupada),
                ),
                if (_aviso != null && _vista == null)
                  Positioned(
                    top: 18,
                    left: 24,
                    right: 24,
                    child: Center(
                      child: _Pastilla(
                        key: const ValueKey('tele_aviso'),
                        texto: _aviso!,
                        color: _oro,
                      ),
                    ),
                  )
                else if (_mostrarManejan && manejan.isNotEmpty && _vista == null)
                  Positioned(
                    top: 18,
                    right: 24,
                    child: _Pastilla(
                      texto: '${modo.papel.nombre} · ocupada por ${manejan.join(', ')}',
                      color: _verde,
                    ),
                  ),
                if (_vista != null)
                  Positioned.fill(
                    child: Stack(
                      children: [
                        // Tocar afuera del menú lo cierra (con el mouse o el dedo).
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _abrir(null),
                            child: const ColoredBox(color: Colors.black54),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _panelDe(_vista!, modo, evento, fiesta, central, segunda, ocupada),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }

  void _avisarSiCambianLosQueManejan(List<String> manejan) {
    final iguales = manejan.length == _manejanAntes.length &&
        manejan.every(_manejanAntes.contains);
    if (iguales) return;
    _manejanAntes = List.of(manejan);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _mostrarManejan = true);
      _borrarManejan?.cancel();
      _borrarManejan = Timer(const Duration(seconds: 8), () {
        if (mounted) setState(() => _mostrarManejan = false);
      });
    });
  }

  Widget _sinFiesta(bool cargando, FiestaDeLaTele fiesta) => Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.tv_rounded, color: _oro, size: 56),
              const SizedBox(height: 16),
              Text(
                cargando
                    ? 'Abriendo…'
                    : fiesta.hayQueElegir
                        ? 'Esta noche hay más de una fiesta: elegí cuál con el control.'
                        : 'No hay ninguna fiesta que venga en esta tele.',
                textAlign: TextAlign.center,
                style: _letra(26, negrita: true),
              ),
              if (!cargando && fiesta.ninguna) ...[
                const SizedBox(height: 10),
                Text(
                  'Con internet, en la oficina, las fiestas se bajan solas.',
                  textAlign: TextAlign.center,
                  style: _letra(18, color: Colors.white60),
                ),
              ],
            ],
          ),
        ),
      );

  /// Abajo a la izquierda, chico: lo que necesita atención (la ayuda del principio, la Tele 2
  /// sin la Tele 1, la central que no abrió) y, si no hay nada de eso, **quién ocupa esta
  /// tele** (2-dic-2026), apenas visible: "Tele 1 · Juli · desde las 21:40" o "Tele 1 · libre".
  Widget _estadoAbajo(ModoTele modo, EstadoCentral central, ClienteDeLaTele? segunda, TeleOcupada? ocupada) {
    String? texto;
    var color = _ambar;
    final falta = _faltaParaTomar;
    if (modo.papel == PapelDeLaTele.segunda && segunda != null && falta != null) {
      // Sin la Tele 1: la cuenta para tomar la lista (29-nov-2026).
      texto = TomaLaLista.aviso(falta);
    } else if (modo.papel == PapelDeLaTele.segunda && segunda != null) {
      texto = switch (segunda.estado) {
        EstadoDeLaSegunda.buscando => 'Tele 2 · buscando la Tele 1 en el wifi…',
        EstadoDeLaSegunda.conectando => 'Tele 2 · conectando con la Tele 1…',
        EstadoDeLaSegunda.cortada =>
          'Tele 2 · sin la Tele 1: sigue con la lista que tenía',
        EstadoDeLaSegunda.otraFiesta => 'Tele 2 · la Tele 1 tiene otra fiesta',
        EstadoDeLaSegunda.conectada => null,
      };
    } else if (central.error != null) {
      texto = central.error;
    }
    if (texto == null && _mostrarAyuda && _vista == null) {
      texto = '${modo.papel.nombre} · apretá OK en el control para el menú';
      color = Colors.white70;
    }
    if (texto == null) {
      // Sin la central (la Tele 1 sin prender, la Tele 2 sin la Tele 1) no se sabe.
      final sabe = modo.papel == PapelDeLaTele.principal
          ? central.prendida
          : segunda?.estado == EstadoDeLaSegunda.conectada;
      if (!sabe) return const SizedBox.shrink();
      return Text(
        textoDeLaTele(modo.papel.numero, ocupada),
        key: const ValueKey('tele_ocupada_abajo'),
        style: _letra(14, color: Colors.white38),
      );
    }
    return _Pastilla(texto: texto, color: color);
  }

  // ── Los paneles ───────────────────────────────────────────────────────────

  Widget _panelDe(
    _Vista vista,
    ModoTele modo,
    Evento? evento,
    FiestaDeLaTele fiesta,
    EstadoCentral central,
    ClienteDeLaTele? segunda,
    TeleOcupada? ocupada,
  ) {
    final Widget hijo = switch (vista) {
      _Vista.menu => _menu(modo, evento, central, segunda, ocupada),
      _Vista.liberar => _liberar(modo, ocupada),
      _Vista.celulares => _celulares(modo, central, segunda),
      _Vista.fiestas => _fiestas(fiesta, evento),
      _Vista.confirmarEscuela => _confirmarEscuela(modo, evento),
      _Vista.girar => _girar(),
      _Vista.pin => _pin(),
      _Vista.direccion => _direccion(modo),
      _Vista.dosRedes => _dosRedes(),
      _Vista.celularesDeLaPuerta => _celularesDeLaPuerta(modo, central, segunda),
      _Vista.sacar => _sacar(modo),
    };
    // Con la tele parada (540 de ancho) el panel entra entero.
    final ancho = MediaQuery.sizeOf(context).width;
    final angosta = ancho < 640;
    return Container(
      width: math.min(560, ancho - (angosta ? 24 : 48)),
      margin: EdgeInsets.all(angosta ? 12 : 24),
      padding: angosta
          ? const EdgeInsets.fromLTRB(20, 20, 20, 16)
          : const EdgeInsets.fromLTRB(28, 24, 28, 20),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _oro.withValues(alpha: 0.35)),
      ),
      child: FocusScope(
        autofocus: true,
        child: SingleChildScrollView(child: hijo),
      ),
    );
  }

  Widget _menu(
    ModoTele modo,
    Evento? evento,
    EstadoCentral central,
    ClienteDeLaTele? segunda,
    TeleOcupada? ocupada,
  ) {
    final principal = modo.papel == PapelDeLaTele.principal;
    // LIBERAR, con la central a mano: la Tele 2, solo conectada a la Tele 1.
    final sePuedeLiberar =
        ocupada != null && (principal ? central.prendida : segunda?.estado == EstadoDeLaSegunda.conectada);
    final quieto = modo.fondoQuieto || _ajuste.fondo == FondoDeLaTele.quieto;
    final otra = principal
        ? (central.teles.any((t) => t.conectada)
            ? 'La Tele 2 está conectada'
            : 'La Tele 2 no está conectada')
        : switch (segunda?.estado) {
            EstadoDeLaSegunda.conectada =>
              'Conectada a la Tele 1 (${segunda!.donde?.texto ?? ''})',
            EstadoDeLaSegunda.buscando || null => 'Buscando la Tele 1…',
            EstadoDeLaSegunda.conectando => 'Conectando con la Tele 1…',
            EstadoDeLaSegunda.cortada => 'Sin la Tele 1: sigue con la lista que tenía',
            EstadoDeLaSegunda.otraFiesta => 'La Tele 1 tiene otra fiesta',
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(modo.papel.nombre.toUpperCase(), style: _letra(28, color: _oro, negrita: true)),
        const SizedBox(height: 4),
        Text(
          evento == null ? 'Sin fiesta' : etiquetaEventoRecepcion(evento),
          style: _letra(17, color: Colors.white70),
        ),
        const SizedBox(height: 4),
        Text(
          ocupada == null ? 'Libre · ningún celular la ocupa' : 'Ocupada por ${textoDeQuienLaOcupa(ocupada)}',
          key: const ValueKey('tele_ocupada_menu'),
          style: _letra(16, color: ocupada == null ? Colors.white54 : (ocupada.conectado ? _verde : _ambar)),
        ),
        Text(otra, style: _letra(16, color: Colors.white54)),
        // Que se sepa que esta tele es la central de los celulares, y quiénes están (5-dic-2026).
        if (principal && central.prendida)
          Text(
            textoDeLaCentralEnLaTele(central.puestos),
            key: const ValueKey('tele_es_la_central'),
            style: _letra(16, color: central.conectados > 0 ? _verde : Colors.white54),
          ),
        const SizedBox(height: 18),
        _Opcion(
          key: const ValueKey('tele_sumar_celular'),
          icono: Icons.qr_code_2_rounded,
          texto: 'Sumar un celular',
          autofocus: true,
          alElegir: evento == null ? null : () => _abrir(_Vista.celulares),
        ),
        // LIBERAR ESTA TELE (2-dic-2026): suelta al celular que la ocupa (uno de una prueba,
        // uno que quedó colgado); el próximo que escanee el QR la toma.
        if (ocupada != null)
          _Opcion(
            key: const ValueKey('tele_liberar'),
            icono: Icons.link_off_rounded,
            texto: 'Liberar esta tele',
            detalle: sePuedeLiberar ? null : 'Sin la Tele 1 no se puede: el próximo que escanee el QR la toma igual.',
            alElegir: sePuedeLiberar ? () => _abrir(_Vista.liberar) : null,
          ),
        _Opcion(
          key: const ValueKey('tele_fiesta'),
          icono: Icons.celebration_outlined,
          texto: 'La fiesta',
          alElegir: () => _abrir(_Vista.fiestas),
        ),
        _Opcion(
          key: const ValueKey('tele_girar'),
          icono: Icons.screen_rotation_rounded,
          texto: 'Girar la pantalla · ${Giro.nombre(ref.watch(giroDeLaTeleProvider))}',
          alElegir: () => _abrir(_Vista.girar),
        ),
        _Opcion(
          key: const ValueKey('tele_fondo'),
          icono: quieto ? Icons.pause_circle_outline : Icons.play_circle_outline,
          texto: quieto ? 'Fondo quieto · tocá para animarlo' : 'Fondo animado · tocá para dejarlo quieto',
          alElegir: () {
            if (quieto && _ajuste.fondo == FondoDeLaTele.quieto) {
              // Lo había dejado quieto la tele sola: lo animado, en chico.
              setState(() => _ajuste.fondo = FondoDeLaTele.tercio);
              unawaited(AjusteDeLaTele.guardar(_ajuste.fondo));
            }
            ref.read(modoTeleProvider.notifier).poner(modo.con(fondoQuieto: !quieto));
          },
        ),
        if (!principal) ...[
          _Opcion(
            key: const ValueKey('tele_direccion'),
            icono: Icons.edit_outlined,
            texto: modo.direccionAMano == null
                ? 'Escribir la dirección de la Tele 1'
                : 'Tele 1 en ${modo.direccionAMano} · cambiar',
            alElegir: () => _abrir(_Vista.direccion),
          ),
          // Solo sin la Tele 1, y sin PIN (29-nov-2026: esa noche no hay nadie con el PIN, y
          // con las dos andando no aparece, así nadie rompe una noche que funciona).
          if (segunda?.estado != EstadoDeLaSegunda.conectada)
            _Opcion(
              key: const ValueKey('tele_pasar_a_principal'),
              icono: Icons.swap_horiz_rounded,
              texto: 'Tomar la lista ahora (la Tele 1 no está)',
              // Sin PIN si esta noche estuvo conectada a la Tele 1; si nunca la encontró, con el
              // PIN (al empezar, la Tele 1 puede estar tardando en prender).
              alElegir: () => _pasarAPrincipal(modo, conPin: segunda?.codigo == null),
            ),
        ],
        _Opcion(
          key: const ValueKey('tele_dos_redes'),
          icono: Icons.router_outlined,
          texto: 'Dos teles en routers separados',
          alElegir: () => _abrir(_Vista.dosRedes),
        ),
        // "Celulares de la puerta" (5-dic-2026): quiénes están, en la tele que esté, y SACAR.
        // Después de lo de siempre: el recorrido con las flechas del control no cambia.
        if (principal ? central.prendida : segunda?.estado == EstadoDeLaSegunda.conectada)
          _Opcion(
            key: const ValueKey('tele_celulares_de_la_puerta'),
            icono: Icons.smartphone_rounded,
            texto: 'Celulares de la puerta',
            alElegir: () => _abrir(_Vista.celularesDeLaPuerta),
          ),
        // Los números, solo en la app de prueba.
        if (widget.conDiagnostico) ...[
          const SizedBox(height: 8),
          ListenableBuilder(
            key: const ValueKey('tele_como_anda'),
            listenable: _fluidez,
            builder: (context, _) {
              final pantalla = MediaQuery.sizeOf(context) *
                  MediaQuery.devicePixelRatioOf(context);
              final peor = _peor;
              return Text(
                'Cómo anda: ${Fluidez.detalle(_fluidez.medida)}\n'
                '${peor == null ? '' : 'Lo peor del último minuto: ${Fluidez.detalle(peor)}\n'}'
                '${pantalla.width.round()}×${pantalla.height.round()} · '
                '${_hz.round()} Hz · ${_ajuste.fondo.nombre}'
                '${_aparato == null || _aparato!.texto.isEmpty ? '' : ' · ${_aparato!.texto}'}',
                style: _letra(15, color: Colors.white54),
              );
            },
          ),
        ],
        if (evento != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _LineaDeLaFiesta(eventoId: evento.id),
          ),
        const SizedBox(height: 10),
        // La versión nueva, con el APK de esta tele (30-nov-2026). Solo mientras el menú está
        // abierto se le pregunta a GitHub; sin internet o al día, no aparece.
        ..._versionNueva(),
        _Opcion(
          key: const ValueKey('tele_salir'),
          icono: Icons.logout_rounded,
          texto: 'Salir del modo tele (PIN del jefe)',
          // La central sigue (5-dic-2026): los celulares no se cortan.
          detalle: principal && central.conectados > 0 ? 'Los celulares siguen conectados a esta tele.' : null,
          alElegir: _salirDelModoTele,
        ),
        _Opcion(
          key: const ValueKey('tele_cerrar'),
          icono: Icons.close_rounded,
          texto: 'Volver al tótem',
          alElegir: () => _abrir(null),
        ),
      ],
    );
  }

  /// El celular que se está por sacar (5-dic-2026).
  PuestoConectado? _porSacar;

  /// **Celulares de la puerta** (5-dic-2026): quiénes están conectados a la central, en la
  /// tele que esté (la Tele 2 lo sabe por la Tele 1). Tocar uno pregunta si sacarlo.
  Widget _celularesDeLaPuerta(ModoTele modo, EstadoCentral central, ClienteDeLaTele? segunda) {
    final principal = modo.papel == PapelDeLaTele.principal;
    final lista = principal ? central.puestos : (segunda?.celulares ?? const <PuestoConectado>[]);
    final ocupadas = principal
        ? central.ocupadas
        : {if (segunda?.ocupada != null) modo.papel.numero: segunda!.ocupada!};
    final idos = sinSenal(lista);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('CELULARES DE LA PUERTA', style: _letra(26, color: _oro, negrita: true)),
        const SizedBox(height: 6),
        Text(
          lista.isEmpty
              ? 'Ningún celular escaneó el QR esta noche.'
              : 'Todos ven la misma lista al instante. En la tele saluda solo la que la tomó; '
                  'las demás muestran la llegada con VER EN EL PLANO.',
          style: _letra(16, color: Colors.white70),
        ),
        const SizedBox(height: 12),
        for (final p in lista)
          _Opcion(
            key: ValueKey('tele_celular_${p.celular}'),
            icono: p.conectado ? Icons.smartphone_rounded : Icons.phonelink_off_rounded,
            texto: textoDelCelularEnLaTele(p, ocupadas: ocupadas),
            detalle: 'Tocá para sacarlo',
            alElegir: () {
              setState(() => _porSacar = p);
              _abrir(_Vista.sacar);
            },
          ),
        if (idos > 0)
          _Opcion(
            key: const ValueKey('tele_sacar_los_que_no_estan'),
            icono: Icons.cleaning_services_outlined,
            texto: idos == 1 ? 'Sacar el que no está (1)' : 'Sacar los que no están ($idos)',
            alElegir: () {
              final hecho = principal
                  ? ref.read(centralDeLaPuertaProvider.notifier).sacarLosQueNoEstan() > 0
                  : (segunda?.sacarLosQueNoEstan() ?? false);
              _mostrarAviso(hecho
                  ? 'Se sacaron los celulares sin señal: vuelven solo si escanean el QR.'
                  : 'No se pudo: probá de nuevo con la Tele 1 conectada.');
            },
          ),
        _Opcion(
          key: const ValueKey('tele_celulares_volver'),
          icono: Icons.arrow_back_rounded,
          texto: 'Volver',
          autofocus: lista.isEmpty,
          alElegir: () => _abrir(_Vista.menu),
        ),
      ],
    );
  }

  /// "¿Sacar a Juli?" (5-dic-2026): SÍ · NO, como LIBERAR.
  Widget _sacar(ModoTele modo) {
    final p = _porSacar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('SACAR UN CELULAR', style: _letra(26, color: _oro, negrita: true)),
        const SizedBox(height: 10),
        Text(p == null ? 'Ese celular ya no está.' : '¿Sacar a ${p.nombre}?', style: _letra(20, negrita: true)),
        const SizedBox(height: 8),
        if (p != null)
          Text(
            'Su celular se desconecta y deja de ver la lista. No vuelve solo: para volver '
            'tiene que escanear el QR. Lo que tenía sin mandar se manda cuando vuelva.',
            style: _letra(16, color: Colors.white70),
          ),
        const SizedBox(height: 16),
        if (p != null)
          _Opcion(
            key: const ValueKey('tele_sacar_si'),
            icono: Icons.person_remove_alt_1_outlined,
            texto: 'Sí, sacarlo',
            alElegir: () {
              final hecho = modo.papel == PapelDeLaTele.principal
                  ? ref.read(centralDeLaPuertaProvider.notifier).sacarCelular(p.celular)
                  : (ref.read(teleSegundaProvider)?.sacar(p.celular) ?? false);
              setState(() => _porSacar = null);
              _abrir(_Vista.celularesDeLaPuerta);
              _mostrarAviso(hecho
                  ? '${p.nombre} quedó afuera: vuelve si escanea el QR.'
                  : 'No se pudo: probá de nuevo con la Tele 1 conectada.');
            },
          ),
        _Opcion(
          key: const ValueKey('tele_sacar_no'),
          icono: Icons.arrow_back_rounded,
          texto: p == null ? 'Volver' : 'No',
          autofocus: true,
          alElegir: () => _abrir(_Vista.celularesDeLaPuerta),
        ),
      ],
    );
  }

  /// "¿Liberar la Tele 1?" (2-dic-2026): SÍ · NO, para que el control no la libere sin
  /// querer.
  Widget _liberar(ModoTele modo, TeleOcupada? ocupada) {
    final tele = modo.papel.nombre;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('LIBERAR ESTA TELE', style: _letra(26, color: _oro, negrita: true)),
        const SizedBox(height: 10),
        Text(
          ocupada == null ? 'La $tele ya está libre.' : '¿Liberar la $tele?',
          style: _letra(20, negrita: true),
        ),
        const SizedBox(height: 8),
        if (ocupada != null)
          Text(
            '${ocupada.nombre} queda desvinculada: en su celular le sale un cartel, y lo que '
            'tenía sin mandar llega igual. El próximo que escanee el QR la toma.',
            style: _letra(16, color: Colors.white70),
          ),
        const SizedBox(height: 16),
        if (ocupada != null)
          _Opcion(
            key: const ValueKey('tele_liberar_si'),
            icono: Icons.link_off_rounded,
            texto: 'Sí, liberarla',
            alElegir: () {
              final hecho = modo.papel == PapelDeLaTele.principal
                  ? ref.read(centralDeLaPuertaProvider.notifier).liberarTele(1)
                  : (ref.read(teleSegundaProvider)?.liberar() ?? false);
              _abrir(null);
              _mostrarAviso(hecho
                  ? 'La $tele quedó libre: el próximo que escanee el QR la toma.'
                  : 'No se pudo liberar: probá de nuevo con la Tele 1 conectada.');
            },
          ),
        _Opcion(
          key: const ValueKey('tele_liberar_no'),
          icono: Icons.arrow_back_rounded,
          texto: ocupada == null ? 'Volver' : 'No',
          autofocus: true,
          alElegir: () => _abrir(_Vista.menu),
        ),
      ],
    );
  }

  Widget _celulares(ModoTele modo, EstadoCentral central, ClienteDeLaTele? segunda) {
    final principal = modo.papel == PapelDeLaTele.principal;
    final enlace = principal
        ? (central.enlace == null ? null : '${central.enlace}&t=1')
        : segunda?.enlaceParaCelulares;
    final direccion = principal ? central.direccion : segunda?.donde?.texto;
    final codigo = principal ? central.codigo : segunda?.codigo;
    // El locutor: su QR también en la Tele 2 (29-nov-2026), que lleva a la Tele 1.
    final enlaceLocutor = principal ? central.enlaceLocutor : segunda?.enlaceParaElLocutor;
    final codigoLocutor = principal ? central.codigoLocutor : segunda?.codigoLocutor;
    final sinPagina = principal && ref.read(paginaDelCelularProvider) == null;
    // Pasó a principal con la Tele 1 apagada: atiende también la escuela que
    // mostraba aquella, sin tele que la salude. Sus celulares escanean este
    // otro QR (revisión del 26-nov: no había cómo llegar a ella).
    final otra = principal &&
            central.enlace != null &&
            central.atiende.length > 1 &&
            !central.teles.any((t) => t.numero == 2 && t.conectada)
        ? central.atiende[1]
        : null;
    String tituloDe(String id) {
      final e = ref.read(eventosActivosProvider).value?.where((x) => x.id == id).firstOrNull;
      return e == null ? 'La otra escuela' : etiquetaEventoRecepcion(e);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('SUMAR UN CELULAR', style: _letra(26, color: _oro, negrita: true)),
        const SizedBox(height: 6),
        Text(
          'Escaneá con la cámara del celular (iPhone o Android). Se abre la '
          'recepción de la ${modo.papel.nombre}, sin internet.',
          style: _letra(16, color: Colors.white70),
        ),
        const SizedBox(height: 16),
        if (enlace == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Text(
              principal
                  ? (central.error ??
                      (central.prendida
                          ? 'Esta tele no está en ningún wifi: conectala al router.'
                          : 'Abriendo la central…'))
                  : 'Primero la Tele 2 tiene que encontrar a la Tele 1.',
              textAlign: TextAlign.center,
              style: _letra(18, color: _ambar),
            ),
          )
        else if (otra == null)
          Center(child: _qr(const ValueKey('tele_qr'), enlace, 260))
        else
          // Lado a lado si entran; parada, uno debajo del otro (28-nov-2026: en
          // una fila, el segundo se salía de la pantalla y no se podía escanear).
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 24,
            runSpacing: 16,
            children: [
              _qrConRotulo(const ValueKey('tele_qr'), enlace,
                  'ESTA TELE · ${tituloDe(central.eventoId ?? '')}'),
              _qrConRotulo(const ValueKey('tele_qr_otra'), '${central.enlace}&t=2',
                  'SIN TELE · ${tituloDe(otra)}'),
            ],
          ),
        if (direccion != null && codigo != null) ...[
          const SizedBox(height: 14),
          Text(
            'O en el navegador: $direccion · código $codigo',
            textAlign: TextAlign.center,
            style: _letra(17),
          ),
        ],
        // El locutor (28-nov-2026): su propio QR, para mirar la lista y chatear con la
        // recepción. Desde el 29-nov también en la Tele 2.
        if (enlaceLocutor != null) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _qr(const ValueKey('tele_qr_locutor'), enlaceLocutor, 120),
              const SizedBox(width: 18),
              Flexible(
                child: Text(
                  'EL LOCUTOR: este QR abre la lista con cómo nombrar a cada uno y el chat '
                  'con la recepción. No ingresa a nadie. Código $codigoLocutor.',
                  key: const ValueKey('tele_locutor'),
                  style: _letra(16),
                ),
              ),
            ],
          ),
        ],
        if (sinPagina) ...[
          const SizedBox(height: 10),
          Text(
            'A esta app le falta la página del celular: el celular no va a '
            'abrir. Hay que instalar de nuevo la app.',
            textAlign: TextAlign.center,
            style: _letra(15, color: _ambar),
          ),
        ],
        const SizedBox(height: 16),
        _Opcion(
          key: const ValueKey('tele_qr_volver'),
          icono: Icons.arrow_back_rounded,
          texto: 'Volver',
          autofocus: true,
          alElegir: () => _abrir(_Vista.menu),
        ),
      ],
    );
  }

  Widget _qr(Key key, String enlace, double tam) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: QrImageView(
          key: key,
          data: enlace,
          version: QrVersions.auto,
          size: tam,
          padding: EdgeInsets.zero,
        ),
      );

  Widget _qrConRotulo(Key key, String enlace, String rotulo) => SizedBox(
        width: 232,
        child: Column(
          children: [
            _qr(key, enlace, 200),
            const SizedBox(height: 8),
            Text(
              rotulo.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _letra(15, color: _oro, negrita: true),
            ),
          ],
        ),
      );

  Widget _fiestas(FiestaDeLaTele fiesta, Evento? evento) {
    final lista = fiesta.todas;
    final preparar = ref.watch(prepararLasFiestasProvider);
    return ListenableBuilder(
      listenable: preparar,
      builder: (context, _) => _listaDeFiestas(lista, evento, preparar.como),
    );
  }

  Widget _listaDeFiestas(
    List<Evento> lista,
    Evento? evento,
    Map<String, ComoQuedoLaFiesta> como,
  ) {
    final ahora = widget.ahora();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('LA FIESTA', style: _letra(26, color: _oro, negrita: true)),
        const SizedBox(height: 6),
        Text(
          lista.isEmpty
              ? 'No hay ninguna fiesta que venga en esta tele.'
              : 'La que muestra esta tele. Con dos teles, cada una puede tener la suya.',
          style: _letra(16, color: Colors.white70),
        ),
        const SizedBox(height: 14),
        for (final (i, e) in lista.indexed)
          _Opcion(
            key: ValueKey('tele_fiesta_${e.id}'),
            icono: e.id == evento?.id ? Icons.check_circle_rounded : Icons.circle_outlined,
            texto: etiquetaEventoRecepcion(e),
            // Cómo quedó para trabajar sin internet; cada una dice algo.
            detalle: como[e.id]?.texto(ahora) ?? PrepararLasFiestas.sinPreparar(e, lista, ahora),
            detalleBien: como[e.id]?.completa ?? false,
            autofocus: e.id == evento?.id || (evento == null && i == 0),
            alElegir: () {
              if (e.id == evento?.id) {
                _abrir(null);
              } else if (evento == null) {
                // La primera vez (más de una esta noche): sin cartel.
                unawaited(ref.read(fiestaDeLaTeleProvider.notifier).elegir(e.id));
                _abrir(null);
              } else {
                // Otra escuela, sin PIN, con un cartel que confirma.
                setState(() => _porElegir = e);
                _abrir(_Vista.confirmarEscuela);
              }
            },
          ),
        const SizedBox(height: 8),
        _Opcion(
          key: const ValueKey('tele_fiestas_volver'),
          icono: Icons.arrow_back_rounded,
          texto: 'Volver',
          autofocus: lista.isEmpty,
          alElegir: () => _abrir(_Vista.menu),
        ),
      ],
    );
  }

  /// Las dos teles en routers que no se ven (25-nov-2026): las dos como Tele 1,
  /// cada una con su escuela y sus celulares.
  Widget _dosRedes() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('DOS TELES EN ROUTERS SEPARADOS', style: _letra(24, color: _oro, negrita: true)),
          const SizedBox(height: 10),
          Text(
            'Si cada tele está en un router distinto y no se ven (la Tele 2 se queda '
            '"buscando la Tele 1"), poné las dos como Tele 1: salí del modo tele con '
            'el PIN y elegí Tele 1 en la otra. Cada una trabaja sola, con su escuela '
            'y sus celulares (cada celular escanea el QR de su tele).',
            style: _letra(16, color: Colors.white70),
          ),
          const SizedBox(height: 10),
          Text(
            'Ojo: si las dos muestran la misma escuela, no se ven. Quién entró por '
            'una puerta, la otra no lo sabe hasta que vuelve internet: una persona '
            'podría entrar por las dos.',
            style: _letra(16, color: _ambar),
          ),
          const SizedBox(height: 14),
          _Opcion(
            key: const ValueKey('tele_dos_redes_volver'),
            icono: Icons.arrow_back_rounded,
            texto: 'Volver',
            autofocus: true,
            alElegir: () => _abrir(_Vista.menu),
          ),
        ],
      );

  /// "¿Pasar la Tele 1 a ESCUELA B?": cambiar de escuela no pide PIN (la tele
  /// está con la cuenta del jefe), pero se confirma.
  Widget _confirmarEscuela(ModoTele modo, Evento? actual) {
    final nueva = _porElegir;
    final central = ref.read(centralDeLaPuertaProvider);
    final otra = modo.papel == PapelDeLaTele.principal
        ? central.teles.where((t) => t.conectada && t.evento == actual?.id).isNotEmpty
        : ref.read(teleSegundaProvider)?.escuelaDeLaTele1 == actual?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('CAMBIAR LA ESCUELA', style: _letra(26, color: _oro, negrita: true)),
        const SizedBox(height: 10),
        Text(
          nueva == null
              ? ''
              : '¿Pasar la ${modo.papel.nombre} a ${etiquetaEventoRecepcion(nueva)}?',
          style: _letra(20, negrita: true),
        ),
        const SizedBox(height: 8),
        Text(
          'Sus celulares pasan solos.'
          '${otra ? ' La otra tele tiene esta misma escuela: a sus celulares se les pregunta '
              'si la cambian también.' : ''}',
          style: _letra(16, color: Colors.white70),
        ),
        const SizedBox(height: 16),
        _Opcion(
          key: const ValueKey('tele_escuela_cambiar'),
          icono: Icons.swap_horiz_rounded,
          texto: 'Cambiar',
          autofocus: true,
          alElegir: nueva == null
              ? null
              : () {
                  unawaited(ref.read(fiestaDeLaTeleProvider.notifier).elegir(nueva.id));
                  setState(() => _porElegir = null);
                  _abrir(null);
                },
        ),
        _Opcion(
          key: const ValueKey('tele_escuela_volver'),
          icono: Icons.arrow_back_rounded,
          texto: 'Volver',
          alElegir: () => _abrir(_Vista.fiestas),
        ),
      ],
    );
  }

  // ── Lo que pide el PIN ────────────────────────────────────────────────────

  /// El PIN que se está pidiendo: para qué, y quién espera la respuesta.
  Completer<bool>? _esperaPin;
  String _paraQuePin = '';
  String? _errorDelPin;

  /// El PIN del jefe, **con el teclado de la tele** (el de Google TV no gira:
  /// con la tele parada salía acostado). Contesta true solo con el PIN bien;
  /// Atrás o CANCELAR, false.
  Future<bool> _pinDelJefe(String para) {
    _soltarPin(false);
    final espera = _esperaPin = Completer<bool>();
    setState(() {
      _paraQuePin = para;
      _errorDelPin = null;
    });
    _abrir(_Vista.pin);
    return espera.future;
  }

  void _soltarPin(bool bien) {
    final espera = _esperaPin;
    _esperaPin = null;
    if (espera != null && !espera.isCompleted) espera.complete(bien);
  }

  Future<void> _probarPin(String pin) async {
    if (pin.isEmpty) return;
    final bien = await ref.read(adminAuthProvider.notifier).esPinMaestro(pin);
    if (!mounted) return;
    if (!bien) {
      setState(() => _errorDelPin = 'Ese no es el PIN del jefe.');
      return;
    }
    _abrir(_Vista.menu);
    _soltarPin(true);
  }

  Widget _pin() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_paraQuePin.toUpperCase(), style: _letra(24, color: _oro, negrita: true)),
          const SizedBox(height: 6),
          Text('PIN del jefe', style: _letra(16, color: Colors.white70)),
          const SizedBox(height: 12),
          TecladoDeLaTele(
            key: ValueKey('tele_pin_$_paraQuePin'),
            oculto: true,
            error: _errorDelPin,
            alEscribir: () {
              if (_errorDelPin != null) setState(() => _errorDelPin = null);
            },
            alListo: _probarPin,
            alCancelar: () {
              _soltarPin(false);
              _abrir(_Vista.menu);
            },
          ),
        ],
      );

  // ── Girar ─────────────────────────────────────────────────────────────────

  /// Horizontal · Vertical · Dar vuelta, **sin PIN**: cada tele recuerda la
  /// suya ([GiroGuardado]).
  Widget _girar() {
    final giro = ref.watch(giroDeLaTeleProvider);
    final parada = Giro.esParada(giro);
    void poner(int cuartos) =>
        unawaited(ref.read(giroDeLaTeleProvider.notifier).poner(cuartos));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('GIRAR LA PANTALLA', style: _letra(26, color: _oro, negrita: true)),
        const SizedBox(height: 6),
        Text(
          'Vertical: para la tele colgada parada. Si se ve cabeza abajo, '
          '"Dar vuelta". Cada tele recuerda la suya.',
          style: _letra(16, color: Colors.white70),
        ),
        const SizedBox(height: 14),
        _Opcion(
          key: const ValueKey('tele_giro_horizontal'),
          icono: parada ? Icons.circle_outlined : Icons.check_circle_rounded,
          texto: 'Horizontal',
          autofocus: !parada,
          alElegir: () => poner(Giro.horizontal(giro)),
        ),
        _Opcion(
          key: const ValueKey('tele_giro_vertical'),
          icono: parada ? Icons.check_circle_rounded : Icons.circle_outlined,
          texto: 'Vertical',
          autofocus: parada,
          alElegir: () => poner(Giro.vertical(giro)),
        ),
        _Opcion(
          key: const ValueKey('tele_giro_dar_vuelta'),
          icono: Icons.flip_camera_android_rounded,
          texto: 'Dar vuelta (se ve cabeza abajo)',
          alElegir: () => poner(Giro.darVuelta(giro)),
        ),
        const SizedBox(height: 8),
        _Opcion(
          key: const ValueKey('tele_girar_volver'),
          icono: Icons.arrow_back_rounded,
          texto: 'Volver',
          alElegir: () => _abrir(_Vista.menu),
        ),
      ],
    );
  }

  // ── La versión nueva (30-nov-2026) ───────────────────────────────────────

  /// Cuánto se bajó del APK nuevo, de 0 a 1; null si no se está bajando.
  double? _bajando;

  /// Lo que pasó al tocar INSTALAR, si hay algo que decir.
  String? _avisoDeInstalar;

  List<Widget> _versionNueva() {
    final nueva = ref.watch(versionNuevaEnLaTeleProvider).value;
    if (nueva == null) return const [];
    final bajando = _bajando;
    return [
      _Opcion(
        key: const ValueKey('tele_instalar'),
        icono: Icons.system_update_alt_rounded,
        texto: bajando == null
            ? 'Versión nueva ${nueva.latestVersion} · INSTALAR (PIN del jefe)'
            : 'Bajando la versión ${nueva.latestVersion}… ${(bajando * 100).round()} %',
        alElegir: () => _instalarVersionNueva(nueva),
      ),
      if (_avisoDeInstalar != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(_avisoDeInstalar!, style: _letra(16, color: Colors.white70)),
        ),
    ];
  }

  /// INSTALAR: con el PIN del jefe (instalar corta el tótem), baja el APK de esta tele y
  /// abre el instalador de Android.
  Future<void> _instalarVersionNueva(AppUpdateInfo nueva) async {
    final url = nueva.apkDownloadUrl;
    if (_bajando != null || url == null) return;
    if (!await _pinDelJefe('Instalar la versión ${nueva.latestVersion}')) return;
    if (!mounted) return;
    setState(() {
      _bajando = 0;
      _avisoDeInstalar = null;
    });
    String? aviso;
    try {
      final contesto = await ref.read(instalarEnLaTeleProvider)(url, (avance) {
        if (mounted) setState(() => _bajando = avance);
      });
      aviso = contesto == InstalarEnLaTele.faltaElPermiso
          ? 'Permití instalar desde Junior Eventos y volvé a tocar INSTALAR.'
          : 'Se abrió el instalador: apretá INSTALAR.';
    } catch (e) {
      debugPrint('No se pudo instalar la versión nueva: $e');
      aviso = 'No se pudo bajar la versión nueva. Probá de nuevo con internet.';
    }
    if (!mounted) return;
    setState(() {
      _bajando = null;
      _avisoDeInstalar = aviso;
    });
  }

  /// **Salir del modo tele no apaga la central** (5-dic-2026, pedido del usuario): el jefe va
  /// al programa (a Recepción, a sumar más celulares) y las chicas siguen conectadas, con el
  /// chat y el locutor. Volver a TÓTEM no reinicia nada. Se van solo si se desvinculan, o si
  /// se las saca desde "Celulares de la puerta".
  Future<void> _salirDelModoTele() async {
    if (!await _pinDelJefe('Salir del modo tele')) return;
    ref.read(teleSegundaProvider.notifier).soltar();
    await ref.read(modoTeleProvider.notifier).poner(null);
  }

  /// Al pasar a principal: la escuela que mostraba la Tele 1, para atenderla
  /// también (25-nov-2026).
  String? _atenderTambien;

  /// "Pasar a principal" (la Tele 1 se apagó): esta tele lleva la lista y
  /// **atiende las dos escuelas**, la suya y la que mostraba la Tele 1
  /// (todas quedaron guardadas sin internet). Los celulares de la Tele 1
  /// escanean el QR de esta.
  /// Solo sin la Tele 1 (29-nov-2026), y sin PIN si esta noche estuvo conectada a ella: la tele
  /// ya está en modo jefe. [mostrarCelulares]: a mano, abre SUMAR UN CELULAR; sola, no.
  Future<void> _pasarAPrincipal(ModoTele modo, {bool conPin = false, bool mostrarCelulares = true}) async {
    if (ref.read(teleSegundaProvider)?.estado == EstadoDeLaSegunda.conectada) return;
    if (conPin && !await _pinDelJefe('Tomar la lista')) return;
    final segunda = ref.read(teleSegundaProvider.notifier);
    await segunda.soltarParaSerPrincipal();
    final escuela = segunda.escuelaDeLaTele1 ?? ref.read(fiestaDeLaTeleProvider);
    _atenderTambien = escuela;
    if (escuela != null) {
      await TomaGuardada.anotar(CodigoCentral.claveDeLaNoche(widget.ahora()), escuela);
    }
    await ref
        .read(modoTeleProvider.notifier)
        .poner(ModoTele(PapelDeLaTele.principal, fondoQuieto: modo.fondoQuieto));
    if (mounted && mostrarCelulares) _abrir(_Vista.celulares);
  }

  /// La dirección de la Tele 1, **con el teclado de la tele** (el de Google TV
  /// no gira). Vacía: la busca sola.
  Widget _direccion(ModoTele modo) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('LA DIRECCIÓN DE LA TELE 1', style: _letra(24, color: _oro, negrita: true)),
          const SizedBox(height: 6),
          Text(
            'La que muestra la Tele 1 en "Sumar un celular", por ejemplo '
            '192.168.0.10:8787. Vacía: la busca sola.',
            style: _letra(16, color: Colors.white70),
          ),
          const SizedBox(height: 12),
          TecladoDeLaTele(
            key: const ValueKey('tele_teclado_direccion'),
            inicial: modo.direccionAMano ?? '',
            conPuntos: true,
            alListo: (t) async {
              final texto = t.trim();
              _abrir(_Vista.menu);
              await ref.read(modoTeleProvider.notifier).poner(
                  texto.isEmpty ? modo.con(sinDireccion: true) : modo.con(direccionAMano: texto));
            },
            alCancelar: () => _abrir(_Vista.menu),
          ),
        ],
      );
}

/// "Lista para trabajar sin internet" de la fiesta: la misma línea de
/// Recepción, con lo de esta tele.
class _LineaDeLaFiesta extends ConsumerWidget {
  const _LineaDeLaFiesta({required this.eventoId});
  final String eventoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final puerta = ref.watch(puertaDelEventoProvider(eventoId)).value;
    return Theme(
      data: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      child: LineaSinInternet(
        eventoId: eventoId,
        personas: puerta?.total ?? 0,
        adentro: puerta?.adentro ?? 0,
      ),
    );
  }
}

/// Mantiene viva la puesta al día de la fiesta (la lista, los alumnos y la foto
/// se bajan solos con internet) mientras la tele la muestra.
class _Vigia extends ConsumerWidget {
  const _Vigia({required this.eventoId});
  final String eventoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(puestaAlDiaProvider(eventoId));
    return const SizedBox.shrink();
  }
}

class _Pastilla extends StatelessWidget {
  const _Pastilla({super.key, required this.texto, required this.color});
  final String texto;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(texto, style: _letra(15, color: color)),
      );
}

/// Una opción del menú: grande, y con un borde dorado cuando el control la
/// tiene elegida.
class _Opcion extends StatelessWidget {
  const _Opcion({
    super.key,
    required this.icono,
    required this.texto,
    required this.alElegir,
    this.autofocus = false,
    this.detalle,
    this.detalleBien = false,
  });

  final IconData icono;
  final String texto;
  final VoidCallback? alElegir;
  final bool autofocus;

  /// Una segunda línea, más chica (cómo quedó la fiesta sin internet).
  final String? detalle;
  final bool detalleBien;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TextButton(
          autofocus: autofocus,
          onPressed: alElegir,
          style: ButtonStyle(
            alignment: Alignment.centerLeft,
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            shape: WidgetStateProperty.resolveWith(
              (s) => RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: s.contains(WidgetState.focused)
                    ? const BorderSide(color: _oro, width: 3)
                    : BorderSide(color: Colors.white.withValues(alpha: 0.12)),
              ),
            ),
            backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.focused)
                  ? _oro.withValues(alpha: 0.18)
                  : Colors.white.withValues(alpha: 0.04),
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? Colors.white38 : _perla,
            ),
          ),
          child: Row(
            children: [
              Icon(icono, size: 26),
              const SizedBox(width: 14),
              // Sin color propio: el del botón (apagado si no se puede).
              Expanded(
                child: detalle == null
                    ? Text(texto, style: GoogleFonts.outfit(fontSize: 19))
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(texto, style: GoogleFonts.outfit(fontSize: 19)),
                          Text(
                            detalle!,
                            style: GoogleFonts.outfit(
                              fontSize: 14,
                              color: detalleBien ? _verde : _ambar,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      );
}
