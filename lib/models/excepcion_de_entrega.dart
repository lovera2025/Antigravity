import '../core/utils/uuid_utils.dart';
import 'entrega_entradas.dart';

/// Qué dice una fila de `entregas_por_excepcion`.
enum AccionDeExcepcion {
  /// Con el PIN del jefe (o el jefe en modo jefe) se le entregó una parte a una
  /// familia que debía algo de su contrato.
  autorizada('autorizada'),

  /// La familia terminó de pagar: quién cobró y cuándo.
  saldada('saldada');

  final String clave;
  const AccionDeExcepcion(this.clave);

  /// Null si la clave no es una de estas: una versión más nueva puede anotar
  /// algo que esta no conoce, y nunca se inventa qué fue.
  static AccionDeExcepcion? deClave(String? clave) {
    for (final a in values) {
      if (a.clave == clave) return a;
    }
    return null;
  }
}

/// Una fila de `entregas_por_excepcion` (v88, 2-dic-2026): **la entrega por
/// excepción** de una parte de lo sin cargo a una familia que debía, o el
/// momento en que esa familia terminó de pagar
/// (`docs/PLAN_ENTREGA_POR_EXCEPCION_2026-12-02.md`).
///
/// **Solo se agregan filas: nunca se editan ni se borran.** Va aparte de
/// `entradas_entregas`: la entrega en sí es un renglón de entrega como
/// cualquier otro (así la 6.9.x, el cierre y la caja de entregas la leen como
/// siempre), y esta fila dice que fue por excepción, atada a ese renglón por su
/// id ([entregaId]).
///
/// Si la familia está "saldada" no lo dice esta fila: lo dice su cuenta de hoy
/// (`EntregarPorExcepcion.estadoDe`). La fila [AccionDeExcepcion.saldada] solo
/// guarda quién cobró y cuándo.
class ExcepcionDeEntrega {
  final String id;
  final String contratoAlumnoId;
  final String? eventoId;
  final String accionClave;

  /// El renglón de `entradas_entregas` que se entregó por excepción. En una
  /// fila "saldada", vacío.
  final String? entregaId;

  /// La parte que se entregó (`ParteEntrega.clave`). En una "saldada", vacío.
  final String? parteClave;

  /// Lo que debía de su contrato al entregar, en centavos. En una "saldada", lo
  /// que debía antes del cobro que la saldó (si se sabe), o 0.
  final int deudaCentavos;

  /// Cómo se autorizó: [kConElPin] o [kModoJefe]. En una "saldada", vacío.
  final String? autorizo;

  /// Lo que escribió el jefe al autorizar. Opcional.
  final String? observacion;

  /// Quién lo anotó: quien entregó, o quien cobró.
  final String? hechoPor;
  final String? deviceId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ExcepcionDeEntrega({
    required this.id,
    required this.contratoAlumnoId,
    this.eventoId,
    required this.accionClave,
    this.entregaId,
    this.parteClave,
    this.deudaCentavos = 0,
    this.autorizo,
    this.observacion,
    this.hechoPor,
    this.deviceId,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Se autorizó con el PIN del jefe, en un equipo que no estaba en modo jefe.
  static const kConElPin = 'PIN del jefe';

  /// Lo autorizó el jefe en modo jefe, sin PIN.
  static const kModoJefe = 'Modo jefe';

  /// Hasta cuántas letras de la observación se guardan.
  static const kLargoDeLaObservacion = 160;

  AccionDeExcepcion? get accion => AccionDeExcepcion.deClave(accionClave);
  bool get esAutorizada => accion == AccionDeExcepcion.autorizada;
  bool get esSaldada => accion == AccionDeExcepcion.saldada;
  ParteEntrega? get parte => ParteEntrega.deClave(parteClave);

  /// Lo que debía, en pesos.
  double get deuda => deudaCentavos / 100;

  /// La entrega de [parte] por excepción: el renglón de la entrega es
  /// [entregaId] y [deuda] lo que debía en ese momento.
  factory ExcepcionDeEntrega.autorizada({
    String? id,
    required String contratoAlumnoId,
    required String? eventoId,
    required String entregaId,
    required ParteEntrega parte,
    required double deuda,
    required String autorizo,
    String? observacion,
    required String? hechoPor,
    required String? deviceId,
    required DateTime ahora,
  }) =>
      ExcepcionDeEntrega(
        id: id ?? UuidUtils.generate(),
        contratoAlumnoId: contratoAlumnoId,
        eventoId: eventoId,
        accionClave: AccionDeExcepcion.autorizada.clave,
        entregaId: entregaId,
        parteClave: parte.clave,
        deudaCentavos: aCentavos(deuda),
        autorizo: autorizo,
        observacion: observacionLimpia(observacion),
        hechoPor: hechoPor,
        deviceId: deviceId,
        createdAt: ahora,
        updatedAt: ahora,
      );

  /// La familia terminó de pagar: [hechoPor] es quien cobró.
  factory ExcepcionDeEntrega.saldada({
    String? id,
    required String contratoAlumnoId,
    required String? eventoId,
    double deudaAntes = 0,
    required String? hechoPor,
    required String? deviceId,
    required DateTime ahora,
  }) =>
      ExcepcionDeEntrega(
        id: id ?? UuidUtils.generate(),
        contratoAlumnoId: contratoAlumnoId,
        eventoId: eventoId,
        accionClave: AccionDeExcepcion.saldada.clave,
        deudaCentavos: aCentavos(deudaAntes),
        hechoPor: hechoPor,
        deviceId: deviceId,
        createdAt: ahora,
        updatedAt: ahora,
      );

  /// Pesos a centavos enteros, sin errores de coma.
  static int aCentavos(double pesos) => pesos <= 0 ? 0 : (pesos * 100).round();

  /// La observación sin espacios de más y cortada a [kLargoDeLaObservacion].
  /// Vacía, null.
  static String? observacionLimpia(String? texto) {
    final t = (texto ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.isEmpty) return null;
    return t.length <= kLargoDeLaObservacion ? t : t.substring(0, kLargoDeLaObservacion);
  }

  /// Las filas de cada alumno, de la más vieja a la más nueva ([enOrden]).
  static Map<String, List<ExcepcionDeEntrega>> porAlumno(
    Iterable<ExcepcionDeEntrega> filas,
  ) {
    final out = <String, List<ExcepcionDeEntrega>>{};
    for (final f in filas) {
      out.putIfAbsent(f.contratoAlumnoId, () => []).add(f);
    }
    for (final l in out.values) {
      l.sort(enOrden);
    }
    return out;
  }

  /// Por [createdAt] y, a la misma hora, por [id]: dos equipos las ordenan
  /// igual.
  static int enOrden(ExcepcionDeEntrega a, ExcepcionDeEntrega b) {
    final c = a.createdAt.compareTo(b.createdAt);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  static DateTime? _fecha(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : DateTime.tryParse(s);
  }

  static int _entero(Object? v) {
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  static String? _textoONull(Object? v) {
    final s = v?.toString().trim();
    return s == null || s.isEmpty ? null : s;
  }

  /// Venga de la base del equipo o de la nube. **Nunca tira**: una fila rara se
  /// lee con ceros, y una acción que no se conoce queda como vino.
  factory ExcepcionDeEntrega.fromMap(Map<String, dynamic> map) => ExcepcionDeEntrega(
        id: map['id']?.toString() ?? '',
        contratoAlumnoId: map['contrato_alumno_id']?.toString() ?? '',
        eventoId: _textoONull(map['evento_id']),
        accionClave: map['accion']?.toString() ?? '',
        entregaId: _textoONull(map['entrega_id']),
        parteClave: _textoONull(map['parte']),
        deudaCentavos: _entero(map['deuda_centavos']),
        autorizo: _textoONull(map['autorizo']),
        observacion: _textoONull(map['observacion']),
        hechoPor: _textoONull(map['hecho_por']),
        deviceId: _textoONull(map['device_id']),
        createdAt: _fecha(map['created_at']) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        updatedAt: _fecha(map['updated_at']) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  /// La fila completa, con las fechas en UTC ISO. La cola de sync la manda así.
  Map<String, dynamic> toMap() => {
        'id': id,
        'contrato_alumno_id': contratoAlumnoId,
        'evento_id': eventoId,
        'accion': accionClave,
        'entrega_id': entregaId,
        'parte': parteClave,
        'deuda_centavos': deudaCentavos,
        'autorizo': autorizo,
        'observacion': observacion,
        'hecho_por': hechoPor,
        'device_id': deviceId,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };
}
