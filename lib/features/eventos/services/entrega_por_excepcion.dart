import '../../../models/contrato_alumno.dart';
import '../../../models/excepcion_de_entrega.dart';
import 'retiro_entradas.dart';

/// Lo que autorizó el jefe en VENDER, **para esta visita** (decidido por el
/// usuario el 2-dic-2026): con el PIN del jefe (o el jefe en modo jefe) se le
/// entrega lo sin cargo a [contratoAlumnoId] aunque deba [deuda]. Vive en la
/// memoria de la pantalla; si cambia la familia o la deuda, ya no vale
/// ([EntregarPorExcepcion.sigueValiendo]). Otro día, con la otra parte, se pide
/// de nuevo.
class AutorizacionDeExcepcion {
  final String contratoAlumnoId;

  /// Lo que debía cuando se autorizó (lo que vio el jefe).
  final double deuda;

  /// Cómo se autorizó: `ExcepcionDeEntrega.kConElPin` o `kModoJefe`.
  final String autorizo;

  /// Lo que escribió el jefe. Opcional.
  final String? observacion;

  /// Cuándo se autorizó (UTC).
  final DateTime cuando;

  const AutorizacionDeExcepcion({
    required this.contratoAlumnoId,
    required this.deuda,
    required this.autorizo,
    this.observacion,
    required this.cuando,
  });
}

/// Cómo está la excepción de una familia, para su marca.
enum EstadoDeExcepcion {
  /// Nunca se le entregó nada por excepción: sin marca.
  ninguna,

  /// Se le entregó algo debiendo, y todavía debe: marca ámbar.
  pendiente,

  /// Se le entregó algo debiendo y ya terminó de pagar: marca verde.
  saldada,
}

/// La excepción de una familia, ya contada: lo que dice su marca y su detalle.
class ExcepcionDeLaFamilia {
  final EstadoDeExcepcion estado;

  /// Las autorizaciones, de la más vieja a la más nueva.
  final List<ExcepcionDeEntrega> autorizadas;

  /// La fila "saldada" que vino después de la última autorización (quién cobró
  /// y cuándo). Puede no haber: la familia pagó en otro equipo con una versión
  /// anterior, o el jefe la perdonó. Igual está saldada si hoy no debe.
  final ExcepcionDeEntrega? saldada;

  /// Lo que debe hoy (`DeudaAlumno.total`), o null si no se sabe.
  final double? debeHoy;

  const ExcepcionDeLaFamilia({
    required this.estado,
    this.autorizadas = const [],
    this.saldada,
    this.debeHoy,
  });

  static const ninguna = ExcepcionDeLaFamilia(estado: EstadoDeExcepcion.ninguna);

  bool get hay => estado != EstadoDeExcepcion.ninguna;
  bool get pendiente => estado == EstadoDeExcepcion.pendiente;

  /// La autorización más nueva: la que dice el detalle.
  ExcepcionDeEntrega? get ultima => autorizadas.isEmpty ? null : autorizadas.last;
}

/// Las reglas de la entrega por excepción (2-dic-2026,
/// `docs/PLAN_ENTREGA_POR_EXCEPCION_2026-12-02.md`). Todo es puro: VENDER, la
/// grilla del evento, `EntregarParte` y el paso del cobro usan esto mismo.
///
/// **Sin otra cuenta de deuda al lado**: lo que debe es `RetiroEntradas.deudaDe`
/// y si "pagó todo", `DeudaAlumno.pagoTodo`, la misma que el freno de la entrega.
class EntregarPorExcepcion {
  EntregarPorExcepcion._();

  /// Se le puede entregar por excepción: **lo único que la frena es la deuda**.
  /// Si además la ficha y los pagos no coinciden, no tiene mesa, sus mesas no
  /// coinciden o no entran, no: eso lo revisa el jefe, como siempre
  /// (`RetiroEntradas.bloqueoDeLaVenta` es el bloqueo sin la deuda).
  static bool sePuede(ContratoAlumno a, DeudaAlumno deuda) =>
      RetiroEntradas.bloqueo(a, deuda) == BloqueoRetiro.debe &&
      RetiroEntradas.bloqueoDeLaVenta(a, deuda) == BloqueoRetiro.ninguno;

  /// Por qué no se le puede entregar por excepción aunque lo frene la deuda, o
  /// null (si se puede, o si no debe).
  static String? porQueNo(ContratoAlumno a, DeudaAlumno deuda) {
    if (RetiroEntradas.bloqueo(a, deuda) != BloqueoRetiro.debe) return null;
    return switch (RetiroEntradas.bloqueoDeLaVenta(a, deuda)) {
      BloqueoRetiro.ninguno || BloqueoRetiro.debe => null,
      BloqueoRetiro.cuentaNoCoincide =>
        'Por excepción tampoco: la ficha y los pagos no coinciden. Pedile al jefe que lo revise.',
      BloqueoRetiro.sinMesa =>
        'Por excepción tampoco: no tiene mesa asignada. Pedile al jefe que lo revise.',
      BloqueoRetiro.mesasNoCoinciden =>
        'Por excepción tampoco: sus mesas no coinciden con su cuenta. Pedile al jefe que lo revise.',
      BloqueoRetiro.noEntran =>
        'Por excepción tampoco: tiene más personas con cena que lugares. Pedile al jefe que lo revise.',
    };
  }

  /// La autorización vale todavía para [alumnoId] con lo que debe hoy: la misma
  /// familia y la misma deuda (al centavo). Si pagó algo o le subió la mora, se
  /// pide de nuevo.
  static bool sigueValiendo(
    AutorizacionDeExcepcion? a, {
    required String alumnoId,
    required DeudaAlumno deuda,
  }) =>
      a != null &&
      a.contratoAlumnoId == alumnoId &&
      ExcepcionDeEntrega.aCentavos(a.deuda) == ExcepcionDeEntrega.aCentavos(deuda.total);

  /// Cómo está la excepción de una familia, con sus [filas] (en cualquier orden)
  /// y lo que debe hoy ([deuda], o null si no se sabe: queda pendiente).
  ///
  /// **Saldada es que hoy no debe nada** (`DeudaAlumno.pagoTodo`): si después
  /// se anula un pago, vuelve sola a pendiente. Quién cobró sale de la fila
  /// "saldada" que vino después de la última autorización, si la hay.
  static ExcepcionDeLaFamilia estadoDe(
    Iterable<ExcepcionDeEntrega> filas, {
    DeudaAlumno? deuda,
  }) {
    final enOrden = filas.toList()..sort(ExcepcionDeEntrega.enOrden);
    final autorizadas = [for (final f in enOrden) if (f.esAutorizada) f];
    if (autorizadas.isEmpty) return ExcepcionDeLaFamilia.ninguna;
    final ultima = autorizadas.last;
    ExcepcionDeEntrega? saldada;
    for (final f in enOrden) {
      if (f.esSaldada && ExcepcionDeEntrega.enOrden(f, ultima) > 0) saldada = f;
    }
    final pago = deuda?.pagoTodo ?? false;
    return ExcepcionDeLaFamilia(
      estado: pago ? EstadoDeExcepcion.saldada : EstadoDeExcepcion.pendiente,
      autorizadas: autorizadas,
      saldada: pago ? saldada : null,
      debeHoy: deuda?.total,
    );
  }

  /// Después de un cobro: hay que anotar la fila "saldada" si tenía una
  /// excepción, hoy no debe nada y todavía no hay una "saldada" después de la
  /// última autorización.
  static bool hayQueAnotarSaldada(
    Iterable<ExcepcionDeEntrega> filas, {
    required DeudaAlumno deuda,
  }) {
    if (!deuda.pagoTodo) return false;
    final e = estadoDe(filas, deuda: deuda);
    return e.hay && e.saldada == null;
  }
}
