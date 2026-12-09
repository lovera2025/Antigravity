import 'dart:convert';

import '../../../core/utils/uuid_utils.dart';
import 'lectura_de_filas.dart';

// **Los proveedores de la barra y lo que se les paga** (v90, pedido del usuario el 8-dic-2026:
// "que pueda marcar qué es y qué corresponde según los proveedores, porque si no tendría que
// estar uno por uno").
//
// **Solo del jefe**, como el precio de lista: no bajan a una tablet, no viajan por la red del
// salón y **ningún vale, papel ni pantalla de la cajera nombra a un proveedor**.
//
// Los nombres de los proveedores viven solo en la base y en la nube: el repositorio es
// público.

/// Un proveedor (`barra_proveedores`): su nombre y **sus marcas**, las palabras con que un
/// producto se reconoce como suyo ("coca, sprite, fanta"). No se borra: se da de baja.
class ProveedorBarra {
  final String id;
  final String nombre;

  /// Las palabras de sus marcas, en minúscula y sin repetir.
  final List<String> marcas;

  /// Lo que el jefe quiera anotar (teléfono, CUIT): sale en el comprobante del pago.
  final String? notas;
  final bool activo;
  final String? hechoPor;
  final String? deviceId;
  final String createdAt;
  final String updatedAt;

  const ProveedorBarra({
    required this.id,
    required this.nombre,
    this.marcas = const [],
    this.notas,
    this.activo = true,
    this.hechoPor,
    this.deviceId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProveedorBarra.nuevo({
    required String nombre,
    Iterable<String> marcas = const [],
    String? notas,
    required DateTime ahora,
  }) {
    final n = nombre.trim();
    if (n.isEmpty) throw ArgumentError.value(nombre, 'nombre', 'falta el nombre');
    final iso = isoDe(ahora);
    return ProveedorBarra(
      id: UuidUtils.generate(),
      nombre: n,
      marcas: marcasDe(marcas.join(',')),
      notas: comoTextoONull(notas?.trim()),
      createdAt: iso,
      updatedAt: iso,
    );
  }

  ProveedorBarra conCambios({String? nombre, Iterable<String>? marcas, String? notas, bool? activo}) {
    final n = (nombre ?? this.nombre).trim();
    if (n.isEmpty) throw ArgumentError.value(nombre, 'nombre', 'falta el nombre');
    return ProveedorBarra(
      id: id,
      nombre: n,
      marcas: marcas == null ? this.marcas : marcasDe(marcas.join(',')),
      notas: notas == null ? this.notas : comoTextoONull(notas.trim()),
      activo: activo ?? this.activo,
      hechoPor: hechoPor,
      deviceId: deviceId,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  ProveedorBarra sellado({String? hechoPor, String? deviceId, String? createdAt, required DateTime ahora}) =>
      ProveedorBarra(
        id: id,
        nombre: nombre,
        marcas: marcas,
        notas: notas,
        activo: activo,
        hechoPor: hechoPor,
        deviceId: deviceId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: isoDe(ahora),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'nombre': nombre,
        'marcas': marcas.join(', '),
        'notas': notas,
        'activo': activo ? 1 : 0,
        'hecho_por': hechoPor,
        'device_id': deviceId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory ProveedorBarra.fromMap(Map<String, dynamic> m) => ProveedorBarra(
        id: comoTexto(m['id']),
        nombre: comoTexto(m['nombre']),
        marcas: marcasDe(comoTexto(m['marcas'])),
        notas: comoTextoONull(m['notas']),
        activo: m['activo'] == null || comoBool(m['activo']),
        hechoPor: comoTextoONull(m['hecho_por']),
        deviceId: comoTextoONull(m['device_id']),
        createdAt: comoTexto(m['created_at']),
        updatedAt: comoTexto(m['updated_at']),
      );
}

/// Las palabras de las marcas escritas por el jefe ("Coca, Sprite;  fanta"): en minúscula,
/// sin espacios de más y sin repetir. La coma, el punto y coma y el renglón separan.
List<String> marcasDe(String texto) {
  final r = <String>[];
  for (final m in texto.split(RegExp(r'[,;\n]'))) {
    final t = m.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (t.isNotEmpty && !r.contains(t)) r.add(t);
  }
  return r;
}

/// **El proveedor que el jefe le eligió a mano a un producto** (`barra_proveedor_de_producto`):
/// gana sobre lo que dicen las marcas. Una fila por producto, con id fijo; vale para todas
/// las fiestas. [proveedorId] null: volvió a "por la marca". No se borra.
class ProveedorDeProducto {
  final String id;
  final String productoId;
  final String? proveedorId;
  final String? hechoPor;
  final String? deviceId;
  final String createdAt;
  final String updatedAt;

  const ProveedorDeProducto({
    required this.id,
    required this.productoId,
    this.proveedorId,
    this.hechoPor,
    this.deviceId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ProveedorDeProducto.para({required String productoId, String? proveedorId, required DateTime ahora}) {
    final iso = isoDe(ahora);
    return ProveedorDeProducto(
      id: UuidUtils.barraProveedorDeProductoId(productoId),
      productoId: productoId,
      proveedorId: proveedorId,
      createdAt: iso,
      updatedAt: iso,
    );
  }

  ProveedorDeProducto sellado({String? hechoPor, String? deviceId, String? createdAt, required DateTime ahora}) =>
      ProveedorDeProducto(
        id: id,
        productoId: productoId,
        proveedorId: proveedorId,
        hechoPor: hechoPor,
        deviceId: deviceId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: isoDe(ahora),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'producto_id': productoId,
        'proveedor_id': proveedorId,
        'hecho_por': hechoPor,
        'device_id': deviceId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory ProveedorDeProducto.fromMap(Map<String, dynamic> m) => ProveedorDeProducto(
        id: comoTexto(m['id']),
        productoId: comoTexto(m['producto_id']),
        proveedorId: comoTextoONull(m['proveedor_id']),
        hechoPor: comoTextoONull(m['hecho_por']),
        deviceId: comoTextoONull(m['device_id']),
        createdAt: comoTexto(m['created_at']),
        updatedAt: comoTexto(m['updated_at']),
      );
}

/// Un renglón de lo que se pagó: un producto de una fiesta.
class RenglonDelPago {
  final String eventoId;
  final String fiesta;
  final String productoId;
  final String producto;
  final int cantidad;
  final double precioLista;

  /// Lo pagado por este renglón, en centavos enteros.
  final int centavos;

  const RenglonDelPago({
    required this.eventoId,
    required this.fiesta,
    required this.productoId,
    required this.producto,
    required this.cantidad,
    required this.precioLista,
    required this.centavos,
  });

  Map<String, dynamic> toJson() => {
        'evento_id': eventoId,
        'fiesta': fiesta,
        'producto_id': productoId,
        'producto': producto,
        'cantidad': cantidad,
        'precio_lista': precioLista,
        'centavos': centavos,
      };

  factory RenglonDelPago.fromJson(Map<String, dynamic> m) => RenglonDelPago(
        eventoId: comoTexto(m['evento_id']),
        fiesta: comoTexto(m['fiesta']),
        productoId: comoTexto(m['producto_id']),
        producto: comoTexto(m['producto']),
        cantidad: comoInt(m['cantidad']),
        precioLista: comoDouble(m['precio_lista']),
        centavos: comoInt(m['centavos']),
      );
}

/// Qué es una fila de `barra_pagos_proveedor`.
enum TipoDePagoAProveedor {
  pago('pago'),
  anulacion('anulacion');

  const TipoDePagoAProveedor(this.clave);
  final String clave;

  static TipoDePagoAProveedor? de(String? clave) =>
      TipoDePagoAProveedor.values.where((t) => t.clave == clave).firstOrNull;
}

/// **Un pago a un proveedor, o su anulación** (`barra_pagos_proveedor`). **Solo se agregan
/// filas**: anular es otra fila ([anulaA]). Lo que se le debe sale de la cuenta del
/// proveedor menos los renglones de los pagos no anulados: nada se marca "pagado" a mano.
class PagoAProveedor {
  final String id;
  final TipoDePagoAProveedor tipo;

  /// El número del comprobante: el que sigue al más alto (de la nube, con internet).
  final int numero;
  final String proveedorId;

  /// Cómo se llamaba el proveedor al pagarle (el comprobante lo reimprime igual).
  final String proveedorNombre;
  final String fecha;

  /// "Efectivo" o "Transferencia", como los egresos.
  final String? medio;
  final String? referencia;

  /// Lo pagado, en pesos (la suma de los renglones).
  final double total;

  /// El egreso de Finanzas que se guardó con el pago.
  final String? egresoId;
  final List<RenglonDelPago> renglones;

  /// En una anulación: el pago que anula.
  final String? anulaA;
  final String? motivo;
  final String? hechoPor;
  final String? deviceId;
  final String createdAt;
  final String updatedAt;

  const PagoAProveedor({
    required this.id,
    required this.tipo,
    required this.numero,
    required this.proveedorId,
    required this.proveedorNombre,
    required this.fecha,
    this.medio,
    this.referencia,
    required this.total,
    this.egresoId,
    this.renglones = const [],
    this.anulaA,
    this.motivo,
    this.hechoPor,
    this.deviceId,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get esAnulacion => tipo == TipoDePagoAProveedor.anulacion;

  int get centavos => renglones.fold(0, (s, r) => s + r.centavos);

  factory PagoAProveedor.pago({
    required int numero,
    required ProveedorBarra proveedor,
    required String medio,
    String? referencia,
    required List<RenglonDelPago> renglones,
    required String egresoId,
    required DateTime ahora,
  }) {
    if (renglones.isEmpty) throw ArgumentError('un pago lleva al menos un renglón');
    final iso = isoDe(ahora);
    final centavos = renglones.fold<int>(0, (s, r) => s + r.centavos);
    return PagoAProveedor(
      id: UuidUtils.generate(),
      tipo: TipoDePagoAProveedor.pago,
      numero: numero,
      proveedorId: proveedor.id,
      proveedorNombre: proveedor.nombre,
      fecha: iso,
      medio: medio,
      referencia: comoTextoONull(referencia?.trim()),
      total: centavos / 100,
      egresoId: egresoId,
      renglones: renglones,
      createdAt: iso,
      updatedAt: iso,
    );
  }

  factory PagoAProveedor.anulacion({
    required PagoAProveedor pago,
    required String motivo,
    required DateTime ahora,
  }) {
    final m = motivo.trim();
    if (m.isEmpty) throw ArgumentError.value(motivo, 'motivo', 'anular lleva un motivo');
    final iso = isoDe(ahora);
    return PagoAProveedor(
      id: UuidUtils.generate(),
      tipo: TipoDePagoAProveedor.anulacion,
      numero: pago.numero,
      proveedorId: pago.proveedorId,
      proveedorNombre: pago.proveedorNombre,
      fecha: iso,
      total: pago.total,
      egresoId: pago.egresoId,
      anulaA: pago.id,
      motivo: m,
      createdAt: iso,
      updatedAt: iso,
    );
  }

  PagoAProveedor sellado({String? hechoPor, String? deviceId, required DateTime ahora}) => PagoAProveedor(
        id: id,
        tipo: tipo,
        numero: numero,
        proveedorId: proveedorId,
        proveedorNombre: proveedorNombre,
        fecha: fecha,
        medio: medio,
        referencia: referencia,
        total: total,
        egresoId: egresoId,
        renglones: renglones,
        anulaA: anulaA,
        motivo: motivo,
        hechoPor: hechoPor,
        deviceId: deviceId,
        createdAt: createdAt,
        updatedAt: isoDe(ahora),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'tipo': tipo.clave,
        'numero': numero,
        'proveedor_id': proveedorId,
        'proveedor_nombre': proveedorNombre,
        'fecha': fecha,
        'medio': medio,
        'referencia': referencia,
        'total': total,
        'egreso_id': egresoId,
        'renglones': jsonEncode([for (final r in renglones) r.toJson()]),
        'anula_a': anulaA,
        'motivo': motivo,
        'hecho_por': hechoPor,
        'device_id': deviceId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory PagoAProveedor.fromMap(Map<String, dynamic> m) {
    final crudo = m['renglones'];
    final lista = crudo is String
        ? (crudo.trim().isEmpty ? const [] : jsonDecode(crudo) as List)
        : (crudo is List ? crudo : const []);
    return PagoAProveedor(
      id: comoTexto(m['id']),
      tipo: TipoDePagoAProveedor.de(comoTextoONull(m['tipo'])) ?? TipoDePagoAProveedor.pago,
      numero: comoIntONull(m['numero']) ?? 0,
      proveedorId: comoTexto(m['proveedor_id']),
      proveedorNombre: comoTexto(m['proveedor_nombre']),
      fecha: comoTexto(m['fecha']),
      medio: comoTextoONull(m['medio']),
      referencia: comoTextoONull(m['referencia']),
      total: comoDoubleONull(m['total']) ?? 0,
      egresoId: comoTextoONull(m['egreso_id']),
      renglones: [
        for (final r in lista)
          if (r is Map) RenglonDelPago.fromJson(Map<String, dynamic>.from(r)),
      ],
      anulaA: comoTextoONull(m['anula_a']),
      motivo: comoTextoONull(m['motivo']),
      hechoPor: comoTextoONull(m['hecho_por']),
      deviceId: comoTextoONull(m['device_id']),
      createdAt: comoTexto(m['created_at']),
      updatedAt: comoTexto(m['updated_at']),
    );
  }
}
