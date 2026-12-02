import '../../barra/cuentas/pesos.dart';
import '../datos/caja_entradas.dart';
import 'cierre_de_entradas.dart';
import 'cierre_por_bloques.dart';

/// Lo de una fiesta dentro de la sesión: su caja, su cuenta en bloques
/// (`CierrePorBloques.deLaCaja`, la del cierre de una caja) y cómo se llama.
class FiestaDeLaSesion {
  final CajaEntradas caja;
  final CierrePorBloques bloques;
  final String fiesta;

  const FiestaDeLaSesion({
    required this.caja,
    required this.bloques,
    required this.fiesta,
  });

  /// Si en esta fiesta no se vendió, no se anuló ni se entregó nada.
  bool get sinNada => bloques.sinNada;
}

/// **El total de la sesión de quien vende entradas** (2-dic-2026): lo de todas
/// las cajas que se cierran juntas, una por fiesta. Es **la única suma de la
/// sesión**: la leen la pantalla del cierre (`CerrarSesionEntradasScreen`) y el
/// papel (`CierreSesionEntradasPdf`), así los dos dicen lo mismo.
///
/// No hace ninguna cuenta de una venta: suma lo que ya contó [CierrePorBloques]
/// de cada caja, en centavos.
class TotalDeLaSesion {
  /// La principal primero (`SesionDeEntradas.enOrden`): la del cambio.
  final List<FiestaDeLaSesion> fiestas;

  const TotalDeLaSesion(this.fiestas);

  int _suma(double Function(FiestaDeLaSesion f) cual) =>
      fiestas.fold(0, (s, f) => s + centavos(cual(f)));

  int get entradas => fiestas.fold(0, (s, f) => s + f.bloques.entradasVendidas);
  double get efectivo => deCentavos(_suma((f) => f.bloques.efectivo));
  double get transferencia => deCentavos(_suma((f) => f.bloques.transferencia));
  double get vendido => deCentavos(_suma((f) => f.bloques.vendido));

  /// El cambio con que se abrió la sesión (el de la principal; las demás se
  /// abren solas, con 0).
  double get cambio => deCentavos(_suma((f) => f.bloques.cambio));

  /// Con las cajas abiertas: el cambio más el efectivo de lo vendido.
  double get tieneQueHaber => deCentavos(_suma((f) => f.bloques.tieneQueHaber));

  /// Lo que tenía que haber **al cerrar**: de cada caja cerrada y contada, lo
  /// de ese momento (`CierreDeEntradas.esperadoAlCerrar`: el cierre no se
  /// corrige); de las demás, lo de ahora.
  double get teniaQueHaber => deCentavos(_suma(
        (f) => CierreDeEntradas.esperadoAlCerrar(f.caja) ?? f.bloques.tieneQueHaber,
      ));

  /// Efectivo anulado después de cerrar, que estaba en el cajón al contar: lo
  /// que separa [teniaQueHaber] de [tieneQueHaber]. Cero si nada se anuló.
  double get anuladoDespuesDeContar =>
      deCentavos(centavos(teniaQueHaber) - centavos(tieneQueHaber));

  bool get seConto => fiestas.any((f) => f.caja.efectivoContado != null);

  /// Lo contado de toda la sesión (se reparte entre las cajas al guardar).
  /// Null si no se contó.
  double? get contado =>
      seConto ? deCentavos(_suma((f) => f.caja.efectivoContado ?? 0)) : null;

  /// Null si no se contó.
  double? get diferencia =>
      seConto ? deCentavos(_suma((f) => f.caja.diferencia ?? 0)) : null;

  int get anuladas => fiestas.fold(0, (s, f) => s + f.bloques.anuladas.length);

  bool get cerrada => fiestas.isNotEmpty && fiestas.every((f) => !f.caja.abierta);

  String get quien => fiestas.isEmpty ? '' : (fiestas.first.caja.operadorNombre ?? 'Jefe');

  /// Desde cuándo: la caja que se abrió primero.
  DateTime? get abrio {
    DateTime? primera;
    for (final f in fiestas) {
      final m = DateTime.tryParse(f.caja.abiertaAt)?.toUtc();
      if (m != null && (primera == null || m.isBefore(primera))) primera = m;
    }
    return primera;
  }

  /// Cuándo se cerró (todas llevan la misma hora). Null si alguna sigue abierta.
  DateTime? get cerro {
    if (!cerrada) return null;
    DateTime? ultima;
    for (final f in fiestas) {
      final m = DateTime.tryParse(f.caja.cerradaAt ?? '')?.toUtc();
      if (m != null && (ultima == null || m.isAfter(ultima))) ultima = m;
    }
    return ultima;
  }

  /// La nota del cierre (va la misma en todas las cajas).
  String get nota {
    for (final f in fiestas) {
      final n = (f.caja.notaCierre ?? '').trim();
      if (n.isNotEmpty) return n;
    }
    return '';
  }
}
