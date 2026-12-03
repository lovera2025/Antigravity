import 'dart:typed_data';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../barra/cuentas/pesos.dart';
import '../../common/services/pdf_service.dart';
import '../../common/utils/currency_extensions.dart' show numeroALetras;
import '../../entradas/pdf/papeles_de_entradas.dart' show isotipoDeLosPapeles;
import '../../entradas/pdf/recibo_de_entradas_pdf.dart';

/// Un pedazo de lo devuelto, ya en palabras: de qué caja salió y de qué cobro.
class PedazoDelComprobante {
  /// "la caja del 10/11 (Maxi)", "un cobro sin caja".
  final String caja;

  /// "cobro del 10/11 · Mesa Extra (2/2)".
  final String cobro;
  final double monto;

  const PedazoDelComprobante({
    required this.caja,
    required this.cobro,
    required this.monto,
  });
}

/// Lo que dice el COMPROBANTE DE DEVOLUCIÓN (6.9.13): la familia, qué se sacó,
/// el monto, de qué caja sale cada pedazo, cómo se devolvió, el motivo, cuándo
/// y quién. Lo arma `sacar_mesas_de_la_app.dart` (al terminar, con IMPRIMIR EL
/// COMPROBANTE: nada se imprime solo) y el Estado de cuenta (REIMPRIMIR).
class DatosDeLaDevolucion {
  final String familia;
  final String? division;

  /// "ESCUELA 25 DE MAYO · fiesta 13/12/2026".
  final String fiesta;

  /// "la mesa adicional 12", "2 sillas extra".
  final String queSeSaco;
  final List<PedazoDelComprobante> pedazos;

  /// "Efectivo" o "Transferencia".
  final String medio;
  final String motivo;
  final String? hechoPor;

  /// "03/12/2026 18:42 hs".
  final String cuando;

  /// "Cómo queda: mesa principal 10 · 2 sillas extra". Null: nada.
  final String? comoQueda;

  /// Reimpreso desde el Estado de cuenta: va COPIA.
  final bool copia;

  const DatosDeLaDevolucion({
    required this.familia,
    this.division,
    required this.fiesta,
    required this.queSeSaco,
    required this.pedazos,
    required this.medio,
    required this.motivo,
    this.hechoPor,
    required this.cuando,
    this.comoQueda,
    this.copia = false,
  });

  double get total =>
      double.parse(pedazos.fold(0.0, (s, p) => s + p.monto).toStringAsFixed(2));
}

/// El COMPROBANTE DE DEVOLUCIÓN, media A4, con la forma del recibo de pago
/// ([ReciboDeEntradasPdf]): "Devolví a", "La suma de pesos", un renglón por
/// caja y el recuadro "TOTAL DEVUELTO". Sin lugar para firmas.
class ComprobanteDevolucionPdf {
  ComprobanteDevolucionPdf._();

  static ContenidoDelRecibo contenido(DatosDeLaDevolucion d) {
    final division = (d.division ?? '').trim();
    return ContenidoDelRecibo(
      titulo: 'COMPROBANTE DE DEVOLUCIÓN',
      bajoElTitulo: d.fiesta,
      copia: d.copia,
      fecha: d.cuando,
      rotuloDelNombre: 'Devolví a: ',
      recibiDe: d.familia,
      alLadoDelNombre: division.isEmpty ? null : ' · $division',
      sumaEnLetras: numeroALetras(d.total),
      concepto: 'Devolución de lo pagado de ${d.queSeSaco}, que se sacó del '
          'contrato.',
      renglones: [
        for (final p in d.pedazos)
          RenglonDelRecibo(
            'De ${p.caja}',
            monto: pesos(p.monto),
            nota: p.cobro,
          ),
      ],
      notas: [
        'Motivo: ${d.motivo}',
        if (d.comoQueda != null) d.comoQueda!,
        'Cada pedazo sale de la caja donde entró: una caja ya cerrada queda como '
            'cerró.',
      ],
      total: pesos(d.total),
      rotuloDelTotal: 'TOTAL DEVUELTO',
      enElTotal: ['Cómo se devolvió: ${d.medio}'],
      pie: [
        if ((d.hechoPor ?? '').trim().isNotEmpty) 'Lo hizo: ${d.hechoPor!.trim()}',
      ],
    );
  }

  /// [fuentes]: las Outfit de la app. Sin ellas, la letra de fábrica (los
  /// tests, para poder leer el texto).
  static Future<Uint8List> armar(
    DatosDeLaDevolucion d, {
    (pw.Font, pw.Font)? fuentes,
    pw.ImageProvider? logo,
  }) =>
      ReciboDeEntradasPdf.armar(contenido(d), fuentes: fuentes, logo: logo);

  static String nombreDelArchivo(DatosDeLaDevolucion d) {
    final limpio = d.familia
        .replaceAll(RegExp(r'[^A-Za-zÁÉÍÓÚÑáéíóúñ0-9 ]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    return 'Devolucion_${limpio.isEmpty ? 'familia' : limpio}.pdf';
  }
}

/// Arma el comprobante con las letras de la app y lo entrega como los demás
/// papeles (en Windows, el menú de ver o guardar). **Nunca sale solo**: lo
/// abre IMPRIMIR EL COMPROBANTE o REIMPRIMIR. Los tests y las ventanas de
/// prueba lo reemplazan.
typedef AbrirComprobanteDeDevolucion = Future<void> Function(
  DatosDeLaDevolucion datos, {
  BuildContext? context,
});

final abrirComprobanteDeDevolucionProvider =
    Provider<AbrirComprobanteDeDevolucion>((ref) {
  return (datos, {context}) async {
    final bytes = await ComprobanteDevolucionPdf.armar(
      datos,
      fuentes: await PdfService.fuentesOutfit(),
      logo: await isotipoDeLosPapeles(),
    );
    if (context != null && !context.mounted) return;
    await PdfService.entregarPdf(
      bytes,
      ComprobanteDevolucionPdf.nombreDelArchivo(datos),
      context: context,
    );
  };
});
