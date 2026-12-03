/// Un pedazo de una devolución (v89, 6.9.13): lo que se le devolvió a una
/// familia de **un** cobro, en la caja de ese cobro, al sacarle una mesa
/// adicional o sillas extra que ya había pagado (`SacarMesas`).
///
/// **Solo se agregan filas**: nada la cambia ni la borra. Las filas de un mismo
/// SACAR Y DEVOLVER comparten el [acto]: con eso se arman el comprobante y la
/// línea "Devuelto el…" de la caja de aquel momento.
///
/// La plata en sí es un renglón en negativo de `pagos_contrato_alumno`
/// ([renglonId]) con la caja y la fecha del cobro que devuelve ([pagoId]): así
/// baja lo pagado, el saldo y Finanzas de aquel día, y la caja de hoy no se
/// mueve. Esta fila guarda lo que el renglón no puede decir: el motivo, quién,
/// cómo se devolvió y de qué cobro salió.
class Devolucion {
  final String id;

  /// El SACAR Y DEVOLVER del que es parte: todas sus filas lo comparten.
  final String acto;
  final String? eventoId;
  final String contratoAlumnoId;

  /// "mesa" o "sillas".
  final String que;

  /// El número de mesa que salió con ella, si tenía.
  final int? mesa;

  /// 1 mesa, o cuántas sillas.
  final int cantidad;

  /// La plata que se devolvió de este cobro (lo que había entrado a la caja).
  final double monto;

  /// Lo que bajó de lo pagado (como `monto_gross` del cobro).
  final double montoGross;

  /// Cómo se devolvió: "Efectivo" o "Transferencia".
  final String? medioPago;

  /// La caja del cobro: de ahí sale la plata. Null: un cobro viejo, sin caja.
  final String? sesionCajaId;

  /// El cobro que se devuelve.
  final String? pagoId;

  /// El renglón en negativo de `pagos_contrato_alumno`.
  final String? renglonId;

  /// La fecha del cobro que se devuelve.
  final String? fechaCobro;
  final String? motivo;
  final String? hechoPor;
  final String? deviceId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Devolucion({
    required this.id,
    required this.acto,
    required this.eventoId,
    required this.contratoAlumnoId,
    required this.que,
    this.mesa,
    this.cantidad = 1,
    required this.monto,
    required this.montoGross,
    this.medioPago,
    this.sesionCajaId,
    this.pagoId,
    this.renglonId,
    this.fechaCobro,
    this.motivo,
    this.hechoPor,
    this.deviceId,
    required this.createdAt,
    required this.updatedAt,
  });

  static const queMesa = 'mesa';
  static const queSillas = 'sillas';

  bool get esDeMesa => que == queMesa;

  Map<String, dynamic> toMap() => {
        'id': id,
        'acto': acto,
        'evento_id': eventoId,
        'contrato_alumno_id': contratoAlumnoId,
        'que': que,
        'mesa': mesa,
        'cantidad': cantidad,
        'monto': monto,
        'monto_gross': montoGross,
        'medio_pago': medioPago,
        'sesion_caja_id': sesionCajaId,
        'pago_id': pagoId,
        'renglon_id': renglonId,
        'fecha_cobro': fechaCobro,
        'motivo': motivo,
        'hecho_por': hechoPor,
        'device_id': deviceId,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  factory Devolucion.fromMap(Map<String, dynamic> m) {
    DateTime fecha(Object? v) =>
        DateTime.tryParse(v?.toString() ?? '')?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    String? texto(Object? v) {
      final t = v?.toString().trim() ?? '';
      return t.isEmpty ? null : t;
    }

    return Devolucion(
      id: m['id'].toString(),
      acto: m['acto']?.toString() ?? '',
      eventoId: texto(m['evento_id']),
      contratoAlumnoId: m['contrato_alumno_id']?.toString() ?? '',
      que: m['que']?.toString() ?? queMesa,
      mesa: (m['mesa'] as num?)?.toInt(),
      cantidad: (m['cantidad'] as num?)?.toInt() ?? 1,
      monto: (m['monto'] as num?)?.toDouble() ?? 0,
      montoGross: (m['monto_gross'] as num?)?.toDouble() ?? 0,
      medioPago: texto(m['medio_pago']),
      sesionCajaId: texto(m['sesion_caja_id']),
      pagoId: texto(m['pago_id']),
      renglonId: texto(m['renglon_id']),
      fechaCobro: texto(m['fecha_cobro']),
      motivo: texto(m['motivo']),
      hechoPor: texto(m['hecho_por']),
      deviceId: texto(m['device_id']),
      createdAt: fecha(m['created_at']),
      updatedAt: fecha(m['updated_at']),
    );
  }
}
