import '../core/utils/uuid_utils.dart';

/// Lo que una familia tenía cargado en un momento (`lugares_vistos`, v86,
/// 30-nov-2026): las mesas (con la del contrato) y las sillas extra, como las
/// cuenta `LugaresCargados`.
///
/// **Se anota cuando a una familia se le baja una mesa adicional o una silla
/// extra** (`LugaresAlSorteo.vistoSiBajo`, desde `guardarEdicionDeAlumno`, el
/// único camino que edita la ficha). Regla del usuario (30-nov): lo que tenía
/// al sorteo tiene descuento **mientras no se lo saquen**; si se lo sacan y se
/// lo vuelven a poner, lo que se vuelve a poner es nuevo y va sin descuento.
/// `LugaresAlSorteo.vigente` toma lo más bajo que tuvo después del sorteo.
///
/// **Solo se agregan filas.** Aparte de `contratos_alumnos` (la trampa de sus
/// columnas, en CLAUDE.md).
class LugarVisto {
  final String id;
  final String eventoId;
  final String contratoAlumnoId;

  /// Las mesas, con la del contrato (1 = solo la del contrato).
  final int mesas;

  /// Las sillas extra que cuentan (con precio).
  final int sillas;

  /// Cuándo la familia quedó con esto (ISO, UTC).
  final String vistoAt;
  final String createdAt;
  final String updatedAt;

  const LugarVisto({
    required this.id,
    required this.eventoId,
    required this.contratoAlumnoId,
    required this.mesas,
    required this.sillas,
    required this.vistoAt,
    required this.createdAt,
    required this.updatedAt,
  });

  factory LugarVisto.nuevo({
    required String eventoId,
    required String contratoAlumnoId,
    required int mesas,
    required int sillas,
    required DateTime ahora,
  }) {
    final iso = ahora.toUtc().toIso8601String();
    return LugarVisto(
      id: UuidUtils.generate(),
      eventoId: eventoId,
      contratoAlumnoId: contratoAlumnoId,
      mesas: mesas,
      sillas: sillas,
      vistoAt: iso,
      createdAt: iso,
      updatedAt: iso,
    );
  }

  DateTime? get vistoEl => DateTime.tryParse(vistoAt);

  Map<String, dynamic> toMap() => {
        'id': id,
        'evento_id': eventoId,
        'contrato_alumno_id': contratoAlumnoId,
        'mesas': mesas,
        'sillas': sillas,
        'visto_at': vistoAt,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  static int _entero(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  factory LugarVisto.fromMap(Map<String, dynamic> m) => LugarVisto(
        id: '${m['id'] ?? ''}',
        eventoId: '${m['evento_id'] ?? ''}',
        contratoAlumnoId: '${m['contrato_alumno_id'] ?? ''}',
        mesas: _entero(m['mesas']),
        sillas: _entero(m['sillas']),
        vistoAt: '${m['visto_at'] ?? ''}',
        createdAt: '${m['created_at'] ?? ''}',
        updatedAt: '${m['updated_at'] ?? ''}',
      );
}
