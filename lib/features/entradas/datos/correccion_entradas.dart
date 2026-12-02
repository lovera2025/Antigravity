import 'dart:convert';

import '../../../core/utils/uuid_utils.dart';
import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../../barra/datos/lectura_de_filas.dart';
import 'venta_entradas.dart';

/// Los números corregidos de **un renglón** de una venta: de qué talonario
/// salió el papel y qué números tiene.
class NumerosCorregidos {
  /// `anticipadas` o `bonificada` (el nombre de `TalonarioDeEntradas`). Se
  /// guarda como texto: lo que una versión más nueva escriba se conserva.
  final String talonario;

  /// Como `TramoTalonario.aTexto` ("114-122").
  final String numeros;

  const NumerosCorregidos({required this.talonario, required this.numeros});

  static const anticipadas = 'anticipadas';
  static const bonificada = 'bonificada';

  List<TramoTalonario> get tramos => TramoTalonario.deTexto(numeros);

  Map<String, dynamic> toJson() => {'talonario': talonario, 'numeros': numeros};

  factory NumerosCorregidos.fromJson(Map<String, dynamic> m) => NumerosCorregidos(
        talonario: comoTexto(m['talonario']),
        numeros: comoTexto(m['numeros']),
      );

  @override
  bool operator ==(Object other) =>
      other is NumerosCorregidos &&
      other.talonario == talonario &&
      other.numeros == numeros;

  @override
  int get hashCode => Object.hash(talonario, numeros);
}

/// La corrección de los números de una venta de entradas
/// (`entradas_correcciones`, v87, 1-dic-2026). **Solo el jefe corrige, y con
/// motivo.**
///
/// **La venta no se toca** (nunca se edita): queda como se vendió, y esta fila
/// dice qué números tiene de verdad y de qué talonario salió cada papel. **No
/// toca la plata ni la caja.** **Solo se agregan filas**: corregir de nuevo es
/// otra fila, y vale la última de cada venta ([vigentes]).
///
/// Salió del caso del 1-dic: una venta a una familia sin descuento quedó
/// anotada con el número propuesto de las anticipadas, y el papel había salido
/// del talonario de bonificados; al otro día ese número no se podía vender.
class CorreccionEntradas {
  final String id;
  final String ventaId;
  final String eventoId;

  /// Uno por renglón de la venta, **en el mismo orden**.
  final List<NumerosCorregidos> renglones;
  final String motivo;
  final String? hechoPor;
  final String? deviceId;
  final String createdAt;
  final String updatedAt;

  const CorreccionEntradas({
    required this.id,
    required this.ventaId,
    required this.eventoId,
    required this.renglones,
    required this.motivo,
    this.hechoPor,
    this.deviceId,
    required this.createdAt,
    required this.updatedAt,
  });

  /// La corrección de [venta]: [renglones] trae, por cada renglón de la venta
  /// y en su orden, el talonario y los números. **Tiene que cerrar**, y si no
  /// tira `ArgumentError`: uno por renglón, un talonario conocido, y tantos
  /// números como entradas lleva ese renglón. Sin motivo no se corrige.
  factory CorreccionEntradas.de(
    VentaEntradas venta, {
    required List<NumerosCorregidos> renglones,
    required String motivo,
    String? hechoPor,
    String? deviceId,
    required DateTime ahora,
  }) {
    Never no(String por) => throw ArgumentError('la corrección no cierra: $por');
    final m = motivo.trim();
    if (m.isEmpty) no('corregir lleva motivo');
    if (venta.renglones.isEmpty) no('la venta no tiene renglones que se lean');
    if (renglones.length != venta.renglones.length) {
      no('la venta tiene ${venta.renglones.length} renglones y vienen '
          '${renglones.length}');
    }
    for (var i = 0; i < renglones.length; i++) {
      final r = renglones[i];
      if (r.talonario != NumerosCorregidos.anticipadas &&
          r.talonario != NumerosCorregidos.bonificada) {
        no('el talonario "${r.talonario}" no se conoce');
      }
      final tramos = r.tramos;
      if (tramos.any((t) => t.desde < 1)) no('los números empiezan en 1');
      final cuantos = tramos.fold<int>(0, (s, t) => s + t.cantidad);
      final lleva = venta.renglones[i].cantidad;
      if (cuantos != lleva) {
        no('${venta.renglones[i].nombre}: son $cuantos números y lleva $lleva');
      }
      for (var a = 0; a < tramos.length; a++) {
        for (var b = a + 1; b < tramos.length; b++) {
          if (tramos[a].seCruzaCon(tramos[b])) no('los tramos se pisan');
        }
      }
    }
    final iso = isoDe(ahora);
    return CorreccionEntradas(
      id: UuidUtils.generate(),
      ventaId: venta.id,
      eventoId: venta.eventoId,
      renglones: List.unmodifiable(renglones),
      motivo: m,
      hechoPor: hechoPor,
      deviceId: deviceId,
      createdAt: iso,
      updatedAt: iso,
    );
  }

  /// **Vuelve a lo que se anotó al vender**: deja sin efecto las correcciones
  /// de [venta] (por si una corrección estuvo mal). Es otra fila, sin
  /// renglones ([esVuelta]): como es la última, es la que vale, y no cambia
  /// nada ([valeEn] da false). Lleva motivo, como toda corrección.
  factory CorreccionEntradas.vuelta(
    VentaEntradas venta, {
    required String motivo,
    String? hechoPor,
    String? deviceId,
    required DateTime ahora,
  }) {
    final m = motivo.trim();
    if (m.isEmpty) {
      throw ArgumentError('la corrección no cierra: corregir lleva motivo');
    }
    final iso = isoDe(ahora);
    return CorreccionEntradas(
      id: UuidUtils.generate(),
      ventaId: venta.id,
      eventoId: venta.eventoId,
      renglones: const [],
      motivo: m,
      hechoPor: hechoPor,
      deviceId: deviceId,
      createdAt: iso,
      updatedAt: iso,
    );
  }

  /// Si esta fila es una vuelta a lo anotado al vender ([CorreccionEntradas.vuelta]).
  bool get esVuelta => renglones.isEmpty;

  /// La última corrección de cada venta (venta → corrección): **es la que
  /// vale**, también si es una vuelta a lo anotado al vender. Por la hora en
  /// que se hizo y, si coinciden, por el id (así dos equipos eligen la misma).
  static Map<String, CorreccionEntradas> vigentes(
    Iterable<CorreccionEntradas> correcciones,
  ) {
    final out = <String, CorreccionEntradas>{};
    for (final c in correcciones) {
      final ya = out[c.ventaId];
      if (ya == null || _esMasNueva(c, ya)) out[c.ventaId] = c;
    }
    return out;
  }

  static bool _esMasNueva(CorreccionEntradas a, CorreccionEntradas b) {
    final ta = DateTime.tryParse(a.createdAt)?.toUtc();
    final tb = DateTime.tryParse(b.createdAt)?.toUtc();
    if (ta != null && tb != null && ta != tb) return ta.isAfter(tb);
    return a.id.compareTo(b.id) > 0;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'venta_id': ventaId,
        'evento_id': eventoId,
        'renglones': jsonEncode([for (final r in renglones) r.toJson()]),
        'motivo': motivo,
        'hecho_por': hechoPor,
        'device_id': deviceId,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  /// Unos renglones ilegibles dejan la corrección sin renglones: no vale
  /// ([valeEn]) y la venta se sigue leyendo como se vendió.
  static List<NumerosCorregidos> _renglonesDe(Object? v) {
    try {
      final lista = v is String ? jsonDecode(v) : v;
      if (lista is! List) return const [];
      return [
        for (final r in lista)
          if (r is Map) NumerosCorregidos.fromJson(Map<String, dynamic>.from(r)),
      ];
    } catch (_) {
      return const [];
    }
  }

  factory CorreccionEntradas.fromMap(Map<String, dynamic> m) => CorreccionEntradas(
        id: comoTexto(m['id']),
        ventaId: comoTexto(m['venta_id']),
        eventoId: comoTexto(m['evento_id']),
        renglones: _renglonesDe(m['renglones']),
        motivo: comoTexto(m['motivo']),
        hechoPor: comoTextoONull(m['hecho_por']),
        deviceId: comoTextoONull(m['device_id']),
        createdAt: comoTexto(m['created_at']),
        updatedAt: comoTexto(m['updated_at']),
      );

  /// Si esta corrección se puede aplicar a [venta]: es de ella y trae un
  /// renglón por cada uno suyo. Si no (ilegible, o de otra forma), **no se
  /// aplica** y la venta se lee como se vendió.
  bool valeEn(VentaEntradas venta) =>
      ventaId == venta.id &&
      renglones.isNotEmpty &&
      renglones.length == venta.renglones.length;
}
