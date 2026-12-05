import 'cierre_de_barra.dart';
import 'pesos.dart';

/// **Lo que dijo la cajera al cerrar su caja** (5-dic-2026, después de la Técnica: las 4
/// cajas se cerraron con $0 contado y nadie se dio cuenta). Desde ese día el cierre **deja
/// de ser a ciegas**: la pantalla le dice "Deberías tener en efectivo $X" y "Deberías tener
/// en transferencia $Y", y para cada uno contesta SÍ, ESTÁ o NO, TENGO OTRA CANTIDAD.
///
/// El efectivo va en `efectivo_contado`, como siempre. **La transferencia no tiene columna**
/// (sin SQL): cuando dice que tiene otra cantidad, va al final de la nota con una marca que
/// se lee ([marcaDeLaTransferencia]): sale así en el papel y la lee el cartel del OK. Sin la
/// marca, dijo que está (o es una versión anterior, que no preguntaba).
///
/// Puro, sin pantalla ni base.
abstract final class LoQueDijoLaCajera {
  // En cualquier lugar de la nota: al cerrar con el OK se le agrega quién aceptó.
  static final _marca = RegExp(r'\s*\[Transferencia: tiene ([^\]]*)\]');

  /// La marca que va al final de la nota: "[Transferencia: tiene $ 1.300.000]".
  static String marcaDeLaTransferencia(double tiene) => '[Transferencia: tiene ${pesos(tiene)}]';

  /// La nota que se guarda: lo que escribió y, si dijo otra cantidad de transferencia, la
  /// marca al final.
  static String? notaConLaTransferencia(String? nota, {double? transferenciaQueTiene}) {
    final escrita = sinLaMarca(nota);
    if (transferenciaQueTiene == null) return escrita.isEmpty ? null : escrita;
    final marca = marcaDeLaTransferencia(transferenciaQueTiene);
    return escrita.isEmpty ? marca : '$escrita $marca';
  }

  /// La nota sin la marca: lo que escribió la cajera.
  static String sinLaMarca(String? nota) => (nota ?? '').replaceAll(_marca, '').trim();

  /// La transferencia que dijo tener, si contestó NO, TENGO OTRA CANTIDAD. Null: dijo que
  /// está (o no se le preguntó).
  static double? transferenciaQueTiene(String? nota) {
    final m = _marca.firstMatch(nota ?? '');
    if (m == null) return null;
    final digitos = m.group(1)!.replaceAll(RegExp(r'[^0-9,]'), '').replaceAll(',', '.');
    return double.tryParse(digitos);
  }

  /// Para la encargada, en una línea: "Tino dice que tiene todo", o "Tino tiene $ 20.000
  /// menos en efectivo y $ 28.250 menos en transferencia". [nombre] null: "La cajera".
  static String resumen({
    required String? nombre,
    required CierreDeBarra cuentas,
    required double efectivoContado,
    required String? nota,
  }) {
    final quien = (nombre ?? '').trim().isEmpty ? 'La cajera' : nombre!.trim();
    final partes = <String>[];
    final efectivo = centavos(efectivoContado) - centavos(cuentas.efectivoEsperado);
    if (efectivo != 0) partes.add('${_cuanto(efectivo)} en efectivo');
    final tiene = transferenciaQueTiene(nota);
    if (tiene != null) {
      final transferencia = centavos(tiene) - centavos(cuentas.transferencia);
      if (transferencia != 0) partes.add('${_cuanto(transferencia)} en transferencia');
    }
    if (partes.isEmpty) return '$quien dice que tiene todo';
    return '$quien tiene ${partes.join(' y ')}';
  }

  /// Si [resumen] dice que algo no da.
  static bool hayDiferencia({required CierreDeBarra cuentas, required double efectivoContado, required String? nota}) {
    if (centavos(efectivoContado) != centavos(cuentas.efectivoEsperado)) return true;
    final tiene = transferenciaQueTiene(nota);
    return tiene != null && centavos(tiene) != centavos(cuentas.transferencia);
  }

  static String _cuanto(int diferenciaEnCentavos) {
    final monto = pesos(deCentavos(diferenciaEnCentavos.abs()));
    return diferenciaEnCentavos < 0 ? '$monto menos' : '$monto de más';
  }
}
