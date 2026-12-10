import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/sync_queue.dart';
import '../../../core/services/avance_de_la_subida.dart';
import '../../recepcion/services/lista_sin_internet.dart';
import '../central/comprobacion_con_la_nube.dart';
import '../central/filas_de_la_red.dart';

export '../../../core/services/avance_de_la_subida.dart' show AvanceDeLaSubida, PalabrasDeLaSubida, TonoDeLaSubida;

export '../../recepcion/services/lista_sin_internet.dart' show TipoSinInternet;
export '../central/filas_de_la_red.dart' show PendientesDeLaBarra;

// "Lista para trabajar sin internet" de la barra: la línea de la pantalla de la cajera
// que dice si este equipo tiene lo que hace falta para vender sin internet (las fiestas,
// los PIN, el catálogo y los precios), y cuántas ventas esperan subir.
//
// Es la de la puerta (`recepcion/services/lista_sin_internet.dart`), más chica: no hay
// foto ni fondo, y lo que se baja es lo mismo para todas las fiestas.

/// Lo que la barra sabe de este equipo.
@immutable
class DatosSinInternetBarra {
  final bool hayInternet;

  /// La última vez que este equipo bajó todo lo de la barra. Null: nunca.
  final DateTime? alDia;
  final bool bajando;

  /// La última vez que intentó ponerse al día, no pudo.
  final bool fallo;

  /// Cuántas fiestas tienen precios en este equipo.
  final int fiestas;

  /// Ventas hechas en este equipo que todavía no subieron.
  final int sinSubir;

  /// Todo lo de la barra que espera subir: las ventas y los demás cambios (cajas,
  /// anulaciones, vales). Null: solo se contaron las ventas ([sinSubir]).
  final PendientesDeLaBarra? pendientes;

  /// **Cuántas personas tienen su PIN en este equipo** (5-dic-2026, etapa 3d): sin ellos, sin
  /// internet nadie entra. Null: no se contó.
  final int? operadores;

  /// **Si ya se contó lo que espera subir** (6-dic-2026). Antes de la primera cuenta no
  /// se dice "Todo subido": "Contando…".
  final bool contado;

  /// La última cuenta falló: se dice, nunca "Todo subido".
  final bool noSePudoContar;

  /// Cuánto va la subida ([AvanceDeLaSubida]). Null: no hay nada subiendo.
  final AvanceDeLaSubida? avance;

  /// La última vez que se comprobó con la nube que estaba todo lo de este equipo.
  final DateTime? comprobadoA;

  /// **Le entregó algo a la central y todavía no se comparó con la nube** (10-dic-2026,
  /// `EntregadoALaCentral`): con la cola vacía no dice "Todo subido".
  final bool entregado;

  const DatosSinInternetBarra({
    required this.hayInternet,
    this.alDia,
    this.bajando = false,
    this.fallo = false,
    this.fiestas = 0,
    this.sinSubir = 0,
    this.pendientes,
    this.operadores,
    this.contado = false,
    this.noSePudoContar = false,
    this.avance,
    this.comprobadoA,
    this.entregado = false,
  });

  /// Lo que espera subir, con lo que se haya contado.
  PendientesDeLaBarra get porSubir => pendientes ?? PendientesDeLaBarra(ventas: sinSubir);

  DatosSinInternetBarra copyWith({
    bool? hayInternet,
    DateTime? alDia,
    bool? bajando,
    bool? fallo,
    int? fiestas,
    int? sinSubir,
    PendientesDeLaBarra? pendientes,
    int? operadores,
    bool? contado,
    bool? noSePudoContar,
    AvanceDeLaSubida? avance,
    bool sinAvance = false,
    DateTime? comprobadoA,
    bool sinComprobado = false,
    bool? entregado,
  }) =>
      DatosSinInternetBarra(
        hayInternet: hayInternet ?? this.hayInternet,
        alDia: alDia ?? this.alDia,
        bajando: bajando ?? this.bajando,
        fallo: fallo ?? this.fallo,
        fiestas: fiestas ?? this.fiestas,
        sinSubir: sinSubir ?? this.sinSubir,
        pendientes: pendientes ?? this.pendientes,
        operadores: operadores ?? this.operadores,
        contado: contado ?? this.contado,
        noSePudoContar: noSePudoContar ?? this.noSePudoContar,
        avance: sinAvance ? null : (avance ?? this.avance),
        comprobadoA: sinComprobado ? null : (comprobadoA ?? this.comprobadoA),
        entregado: entregado ?? this.entregado,
      );

  /// **Lo que dice la subida** (6-dic-2026), con las palabras de [PalabrasDeLaSubida]:
  /// "Subiendo 12 de 40 · 30 %", "No avanza desde las 23:10", "Sin internet · 40 por
  /// subir: se suben cuando vuelva", "Todo subido · comprobado con la nube a las 23:41".
  PalabrasDeLaSubida palabras({required DateTime ahora, bool porLaCentral = false}) {
    final p = porSubir;
    return PalabrasDeLaSubida.de(
      quedan: contado ? p.total : null,
      avance: avance,
      conInternet: hayInternet,
      ahora: ahora,
      noSePudo: noSePudoContar,
      rechazadas: p.rechazadasEnPalabras,
      motivo: p.motivo,
      porLaCentral: porLaCentral,
      comprobadoA: comprobadoA,
      entregado: entregado,
    );
  }
}

/// Lo que dice la línea.
@immutable
class EstadoSinInternetBarra {
  final TipoSinInternet tipo;
  final String texto;

  const EstadoSinInternetBarra(this.tipo, this.texto);

  /// "Todo subido": con internet, cuando no queda nada de la barra por subir (pedido del
  /// 7-nov, "para quedarnos tranquilos").
  static const todoSubido = 'Todo subido';

  static EstadoSinInternetBarra de(DatosSinInternetBarra d, {required DateTime ahora}) {
    EstadoSinInternetBarra es(TipoSinInternet t, String texto) => EstadoSinInternetBarra(t, texto);
    final porSubir = d.porSubir;

    // Sin los PIN, sin internet nadie entra (5-dic-2026).
    final sinPin = d.operadores == 0;
    if (!d.hayInternet) {
      if (d.fiestas == 0) {
        return es(
          TipoSinInternet.sinLista,
          'Sin internet, y este equipo no tiene los precios de la barra: '
          'conectalo un momento a internet.',
        );
      }
      if (sinPin) {
        return es(
          TipoSinInternet.sinLista,
          'Sin internet, y este equipo no tiene los PIN de las cajeras: '
          'conectalo un momento a internet.',
        );
      }
      final palabras = d.palabras(ahora: ahora);
      final partes = [
        'Sin internet',
        d.alDia == null
            ? 'se sigue con lo de este equipo'
            : 'se sigue con lo de este equipo (al día ${EstadoSinInternet.cuandoFue(d.alDia!, ahora)})',
        // Las mismas palabras que la línea de VENDER, sin repetir "Sin internet".
        if (d.noSePudoContar || !d.contado)
          palabras.texto
        else if (porSubir.vacio)
          'nada por subir'
        else
          '${porSubir.total} por subir: se suben cuando vuelva',
      ];
      return es(TipoSinInternet.sinInternet, partes.join(' · '));
    }

    const falta = 'Todavía no está lista para trabajar sin internet';
    final alDia = d.alDia;
    if (alDia == null) {
      if (d.fallo && !d.bajando) {
        return es(TipoSinInternet.falta, '$falta: no se pudo bajar. Se vuelve a intentar sola.');
      }
      return es(TipoSinInternet.falta, 'Poniéndose al día para trabajar sin internet…');
    }
    if (d.fallo && ahora.difference(alDia) > EstadoSinInternet.vencido) {
      return es(
        TipoSinInternet.falta,
        'No se pudo poner al día desde las ${EstadoSinInternet.horaDe(alDia)}. '
        'Se vuelve a intentar sola.',
      );
    }
    if (sinPin) {
      return es(
        TipoSinInternet.falta,
        '$falta: este equipo no tiene los PIN de las cajeras. Se cargan en OPERADORES.',
      );
    }
    return es(
      TipoSinInternet.lista,
      [
        'Lista para trabajar sin internet · al día ${EstadoSinInternet.cuandoFue(alDia, ahora, hoy: true)}',
        d.palabras(ahora: ahora).texto,
      ].join(' · '),
    );
  }
}

/// **Los renglones de "Para trabajar sin internet"** (5-dic-2026, etapa 3d): lo que tiene
/// este equipo, y [falta] en lo que no.
@immutable
class RenglonesSinInternet {
  final String texto;
  final bool falta;

  const RenglonesSinInternet(this.texto, {this.falta = false});

  static List<RenglonesSinInternet> de(DatosSinInternetBarra d, {required DateTime ahora}) {
    final alDia = d.alDia;
    final op = d.operadores;
    return [
      d.fiestas == 0
          ? const RenglonesSinInternet('Sin los precios de la barra: conectalo un momento a internet', falta: true)
          : RenglonesSinInternet(d.fiestas == 1 ? 'Los precios de 1 fiesta' : 'Los precios de ${d.fiestas} fiestas'),
      if (op != null)
        op == 0
            ? const RenglonesSinInternet('Sin los PIN de las cajeras: se cargan en OPERADORES', falta: true)
            : RenglonesSinInternet(op == 1 ? 'El PIN de 1 persona' : 'Los PIN de $op personas'),
      alDia == null
          ? const RenglonesSinInternet('Nunca se puso al día con internet', falta: true)
          : RenglonesSinInternet('Al día ${EstadoSinInternet.cuandoFue(alDia, ahora, hoy: true)}'),
      _renglonDeLaSubida(d, ahora),
    ];
  }
}

/// El renglón de lo que espera subir, con las palabras de la subida (6-dic-2026).
RenglonesSinInternet _renglonDeLaSubida(DatosSinInternetBarra d, DateTime ahora) {
  final p = d.palabras(ahora: ahora);
  if (d.contado && !d.noSePudoContar && d.porSubir.vacio) {
    return RenglonesSinInternet(d.comprobadoA == null && !d.entregado ? 'Nada por subir' : p.texto);
  }
  return RenglonesSinInternet(p.texto, falta: p.tono == TonoDeLaSubida.mal);
}

/// Con qué se pone al día la barra. La app usa el motor de sync y la base
/// (`accesosBarraProvider`); los tests, unos en memoria.
class AccesosBarra {
  /// Baja las fiestas, los PIN, el catálogo y los precios. Si bajó todo.
  final Future<bool> Function() bajar;
  final Future<int> Function() contarFiestas;
  final Future<int> Function() contarSinSubir;

  /// Todo lo de la barra que espera subir. Null: solo las ventas ([contarSinSubir]).
  final Future<PendientesDeLaBarra> Function()? contarPendientes;

  /// Cuántas personas tienen su PIN en este equipo (5-dic-2026). Null: no se cuenta.
  final Future<int> Function()? contarOperadores;

  /// **Cuántas filas de la barra confirmó la nube en esta sesión** (6-dic-2026): lo único
  /// que cuenta como "subido" en "Subiendo 12 de 40". Solo crece.
  final int Function() confirmadas;

  /// **La comprobación final con la nube** (6-dic-2026): cuando la cola queda vacía después
  /// de subir, se mira en la nube que esté todo lo de las cajas de este equipo y lo que no
  /// está vuelve a subir. Null: no se comprueba (las pruebas, la web).
  final Future<ResultadoDeLaComprobacion> Function()? comprobar;

  /// **Si este equipo le entregó algo a la central y todavía no se comparó con la nube**
  /// (10-dic-2026). Null: nunca (las pruebas de antes, la web).
  final Future<bool> Function()? entregoSinComprobar;
  final Future<DateTime?> Function() leerAlDia;
  final Future<void> Function(DateTime cuando) anotarAlDia;
  final DateTime Function() ahora;

  const AccesosBarra({
    required this.bajar,
    required this.contarFiestas,
    required this.contarSinSubir,
    this.contarPendientes,
    this.contarOperadores,
    this.confirmadas = _confirmadasDeLaBarra,
    this.comprobar,
    this.entregoSinComprobar,
    this.leerAlDia = AlDiaDeLaBarra.leer,
    this.anotarAlDia = AlDiaDeLaBarra.anotar,
    this.ahora = DateTime.now,
  });
}

/// Cuándo se puso al día la barra por última vez en este equipo. Se guarda, así se
/// sabe también al abrir sin internet.
int _confirmadasDeLaBarra() => SyncQueue.confirmadasDe('barra_');

class AlDiaDeLaBarra {
  AlDiaDeLaBarra._();

  static const _clave = 'barra_al_dia_v1';

  static Future<DateTime?> leer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final crudo = prefs.getString(_clave);
      return crudo == null ? null : DateTime.tryParse(crudo);
    } catch (e) {
      debugPrint('No se pudo leer cuándo se puso al día la barra: $e');
      return null;
    }
  }

  static Future<void> anotar(DateTime cuando) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_clave, cuando.toUtc().toIso8601String());
    } catch (e) {
      debugPrint('No se pudo anotar cuándo se puso al día la barra: $e');
    }
  }
}

/// Pone al día la barra en este equipo y cuenta lo que espera subir.
///
/// - Con internet: al abrir, cada [cada] y cuando vuelve internet, baja todo lo de la
///   barra. Si bajó, anota la hora.
/// - Sin internet no intenta nada: dice con qué hora quedó.
/// - Cuántas fiestas tiene y cuánto espera subir: al abrir, al escribir ([escribio]), al
///   cambiar la conexión y al bajar; y cada [cadaCuenta] **solo mientras hay internet y
///   queda algo por subir** (pedido del usuario el 7-nov: ahorrar también eso).
class PuestaAlDiaBarra extends ChangeNotifier {
  PuestaAlDiaBarra({
    required this.accesos,
    required bool hayInternet,
    this.cada = const Duration(minutes: 5),
    this.cadaCuenta = const Duration(seconds: 10),
  }) : _datos = DatosSinInternetBarra(hayInternet: hayInternet);

  final AccesosBarra accesos;
  final Duration cada;
  final Duration cadaCuenta;

  DatosSinInternetBarra _datos;
  DatosSinInternetBarra get datos => _datos;

  bool _arrancada = false;
  bool _cerrada = false;
  Future<void>? _enCurso;
  Timer? _timer;
  Timer? _timerCuenta;

  void _poner(DatosSinInternetBarra d) {
    _datos = d;
    if (!_cerrada) notifyListeners();
  }

  /// Empieza: lee la hora guardada, cuenta, y si hay internet se pone al día.
  Future<void> arrancar() async {
    if (_arrancada) return;
    _arrancada = true;
    final alDia = await accesos.leerAlDia();
    if (_cerrada) return;
    if (alDia != null) _poner(_datos.copyWith(alDia: alDia));
    _timer = Timer.periodic(cada, (_) {
      if (_datos.hayInternet) unawaited(ponerAlDia());
    });
    await Future.wait([recontar(), if (_datos.hayInternet) ponerAlDia()]);
  }

  /// Se cortó o volvió internet.
  void conexion(bool hay) {
    if (hay == _datos.hayInternet) return;
    _poner(_datos.copyWith(hayInternet: hay));
    if (hay && _arrancada) unawaited(ponerAlDia());
    // Se vuelve a contar: el reloj de "no avanza" cuenta solo con internet (6-dic-2026).
    if (_arrancada) {
      unawaited(recontar());
    } else if (!hay) {
      _otraCuenta();
    }
  }

  /// Este equipo escribió algo (una venta, un vale, la caja): hay que volver a contar. Lo
  /// "comprobado con la nube" de antes ya no vale (10-dic-2026: con la central que dice "lo
  /// tengo", la cola puede quedar en cero antes de contar, y quedaba "comprobado").
  void escribio() {
    if (_datos.comprobadoA != null) _poner(_datos.copyWith(sinComprobado: true));
    if (_arrancada) unawaited(recontar());
  }

  /// La próxima cuenta: **solo mientras hay internet y queda algo por subir**, que es cuando
  /// el número cambia solo (la cola sube). Sin nada pendiente no se cuenta de nuevo hasta
  /// que el equipo escriba, cambie la conexión o baje algo. Es la base de este equipo, nunca
  /// la nube.
  void _otraCuenta() {
    final hace = !_cerrada && _datos.hayInternet && !_datos.porSubir.vacio;
    if (!hace) {
      _timerCuenta?.cancel();
      _timerCuenta = null;
      return;
    }
    _timerCuenta ??= Timer(cadaCuenta, () {
      _timerCuenta = null;
      unawaited(recontar());
    });
  }

  /// Si la cuenta de lo pendiente está andando (para las pruebas).
  @visibleForTesting
  bool get cuentaAndando => _timerCuenta != null;

  /// Baja todo. Si ya está bajando, espera a esa.
  Future<void> ponerAlDia() => _enCurso ??= _ponerAlDia().whenComplete(() {
        _enCurso = null;
      });

  Future<void> _ponerAlDia() async {
    if (_cerrada || !_datos.hayInternet) return;
    _poner(_datos.copyWith(bajando: true));
    var bien = false;
    try {
      bien = await accesos.bajar();
    } catch (e) {
      debugPrint('La barra no pudo ponerse al día: $e');
    }
    if (_cerrada) return;
    final cuando = accesos.ahora();
    if (bien) await accesos.anotarAlDia(cuando);
    if (_cerrada) return;
    _poner(_datos.copyWith(bajando: false, fallo: !bien, alDia: bien ? cuando : null));
    await recontar();
  }

  /// Cuántas fiestas tiene y cuánto espera subir.
  Future<void> recontar() async {
    try {
      final fiestas = await accesos.contarFiestas();
      final sinSubir = await accesos.contarSinSubir();
      final pendientes = await accesos.contarPendientes?.call();
      final operadores = await accesos.contarOperadores?.call();
      final entregado = await accesos.entregoSinComprobar?.call() ?? false;
      if (!_cerrada) {
        final quedan = pendientes?.total ?? sinSubir;
        final quedabaAntes = _datos.contado ? _datos.porSubir.total : 0;
        final avance = AvanceDeLaSubida.siguiente(
          _datos.avance,
          quedan: quedan,
          confirmadas: accesos.confirmadas(),
          conInternet: _datos.hayInternet,
          ahora: accesos.ahora(),
        );
        // Siempre se pone: lo que dice la subida depende también de la hora ("No avanza
        // desde las 23:10").
        _poner(_datos.copyWith(
          fiestas: fiestas,
          sinSubir: sinSubir,
          pendientes: pendientes,
          operadores: operadores,
          entregado: entregado,
          contado: true,
          noSePudoContar: false,
          avance: avance,
          sinAvance: avance == null,
          // Con algo esperando, la comprobación de antes ya no vale.
          sinComprobado: quedan > 0,
        ));
        // Terminó de subir: se comprueba con la nube (6-dic-2026). En reposo no.
        if (quedan == 0 && quedabaAntes > 0 && _datos.hayInternet) unawaited(_comprobar());
      }
    } catch (e) {
      // Sin la cuenta no se dice "Todo subido" (6-dic-2026): se dice que no se pudo.
      debugPrint('No se pudo contar lo de la barra: $e');
      if (!_cerrada) _poner(_datos.copyWith(noSePudoContar: true));
    }
    _otraCuenta();
  }

  bool _comprobando = false;

  /// La comprobación final con la nube: si todo está, "comprobado con la nube a las
  /// 23:41"; si algo no estaba, vuelve a la cola y se vuelve a contar (sube solo).
  Future<void> _comprobar() async {
    final comprobar = accesos.comprobar;
    if (comprobar == null || _comprobando || _cerrada) return;
    _comprobando = true;
    try {
      final r = await comprobar();
      if (_cerrada) return;
      if (r.volvieronASubir > 0) {
        await recontar();
      } else if (_datos.porSubir.vacio) {
        _poner(_datos.copyWith(comprobadoA: r.a));
      }
    } catch (e) {
      // Sin comprobar no se dice "comprobado": queda "Todo subido".
      debugPrint('No se pudo comprobar con la nube lo de la barra: $e');
    } finally {
      _comprobando = false;
    }
  }

  /// Si hay una comprobación en curso (para las pruebas).
  @visibleForTesting
  bool get comprobando => _comprobando;

  @override
  void dispose() {
    _cerrada = true;
    _timer?.cancel();
    _timerCuenta?.cancel();
    super.dispose();
  }
}
