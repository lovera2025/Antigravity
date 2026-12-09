import '../../../core/utils/uuid_utils.dart';
import 'lectura_de_filas.dart';

/// **Si el jefe dividió el stock de un producto entre las fiestas de un mismo día**
/// (`barra_stock_del_dia`, v90; pedido del usuario el 8-dic-2026).
///
/// Las fiestas del mismo día **comparten el stock mientras el jefe no lo divida**: las dos
/// muestran el mismo total y lo vendido en cualquiera se resta de ahí. Sin fila, el producto
/// es compartido. Con [dividido], cada fiesta tiene lo suyo (su `stock_inicial`) y lo que no
/// se llevó ninguna queda **sin repartir**: [total] (lo que había para repartir al dividir)
/// menos lo que lleva cada una. Lo sin repartir no se pierde: pasa a la fiesta que sigue.
///
/// Una fila por día y producto, con id fijo ([UuidUtils.barraStockDelDiaId]). **No se
/// borra**: volver a compartir le pone [dividido] en false.
class StockDelDia {
  final String id;

  /// El día de las fiestas, "AAAA-MM-DD" ([diaDeLasFiestas]).
  final String dia;
  final String productoId;
  final bool dividido;

  /// Lo que había para repartir entre las fiestas del día cuando se dividió. Null: no se
  /// sabe (se toma lo que llevan).
  final int? total;
  final String? hechoPor;
  final String? deviceId;
  final String createdAt;
  final String updatedAt;

  const StockDelDia({
    required this.id,
    required this.dia,
    required this.productoId,
    required this.dividido,
    this.total,
    this.hechoPor,
    this.deviceId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory StockDelDia.para({
    required String dia,
    required String productoId,
    required bool dividido,
    int? total,
    required DateTime ahora,
  }) {
    if (total != null && total < 0) throw ArgumentError.value(total, 'total', 'no puede ser negativo');
    final iso = isoDe(ahora);
    return StockDelDia(
      id: UuidUtils.barraStockDelDiaId(dia, productoId),
      dia: dia,
      productoId: productoId,
      dividido: dividido,
      total: total,
      createdAt: iso,
      updatedAt: iso,
    );
  }

  StockDelDia sellado({
    String? hechoPor,
    String? deviceId,
    String? createdAt,
    required DateTime ahora,
  }) =>
      StockDelDia(
        id: id,
        dia: dia,
        productoId: productoId,
        dividido: dividido,
        total: total,
        hechoPor: hechoPor,
        deviceId: deviceId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: isoDe(ahora),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'dia': dia,
        'producto_id': productoId,
        'dividido': dividido ? 1 : 0,
        'total': total,
        'hecho_por': hechoPor,
        'device_id': deviceId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory StockDelDia.fromMap(Map<String, dynamic> m) => StockDelDia(
        id: comoTexto(m['id']),
        dia: comoTexto(m['dia']),
        productoId: comoTexto(m['producto_id']),
        dividido: comoBool(m['dividido']),
        total: comoIntONull(m['total']),
        hechoPor: comoTextoONull(m['hecho_por']),
        deviceId: comoTextoONull(m['device_id']),
        createdAt: comoTexto(m['created_at']),
        updatedAt: comoTexto(m['updated_at']),
      );
}

/// El día de una fiesta, "AAAA-MM-DD", **con la misma cuenta que el arranque**
/// (`ArranqueConLaAnterior.candidatas`: el año, el mes y el día de su fecha).
String diaDeLasFiestas(DateTime fecha) =>
    '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}';
