import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/ar_time.dart';
import '../../common/services/emisor_del_recibo.dart';
import '../../common/utils/currency_extensions.dart' show numeroALetras;
import '../cuentas/pesos.dart';
import '../datos/proveedores_barra.dart';

/// **El comprobante de un pago a un proveedor** (8-dic-2026, pedido del usuario): una hoja
/// A4 para control interno y para que firme el proveedor. El encabezado de la empresa, el
/// número, la fecha y la hora, el proveedor, un renglón por producto y fiesta (cantidad,
/// precio de lista y subtotal), el medio, el total en números y en letras, y el lugar para
/// la firma y la aclaración del proveedor.
///
/// Siempre "Precio de lista", nunca "costo". Es **solo del jefe**: ningún papel de la cajera
/// nombra a un proveedor. Se abre al registrar el pago y desde HISTORIAL DE PAGOS.
class ComprobantePagoProveedorPdf {
  ComprobantePagoProveedorPdf._();

  static const _oscuro = PdfColor.fromInt(0xFF2C3E50);
  static const _gris = PdfColor.fromInt(0xFF7F8C8D);
  static const _grisClaro = PdfColor.fromInt(0xFFE0E0E0);
  static const _fondo = PdfColor.fromInt(0xFFF5F6F8);
  static const _rojo = PdfColor.fromInt(0xFFE74C3C);

  /// "N° 0003".
  static String numeroDe(int n) => 'N° ${n.toString().padLeft(4, '0')}';

  static String _fechaYHora(String iso) {
    final t = DateTime.tryParse(iso);
    return t == null ? iso : ArTime.formatFechaHora(t);
  }

  /// [fuentes]: las Outfit de la app. Sin ellas, la letra de fábrica (los tests, para poder
  /// leer el texto). [anulado]: reimpreso de un pago anulado, con la marca.
  static Future<Uint8List> armar(
    PagoAProveedor pago, {
    String? notasDelProveedor,
    (pw.Font, pw.Font)? fuentes,
    pw.ImageProvider? logo,
    bool copia = false,
    String? anulado,
  }) async {
    final tema = fuentes == null ? null : pw.ThemeData.withFont(base: fuentes.$1, bold: fuentes.$2);
    final doc = pw.Document(theme: tema);
    pw.TextStyle gris([double t = 9]) => pw.TextStyle(fontSize: t, color: _gris);
    final renglones = [...pago.renglones]
      ..sort((a, b) {
        final p = a.producto.toLowerCase().compareTo(b.producto.toLowerCase());
        return p != 0 ? p : a.fiesta.compareTo(b.fiesta);
      });
    pw.Widget celda(String t, {bool derecha = false, bool negrita = false, PdfColor? color}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: pw.Text(
            t,
            textAlign: derecha ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(fontSize: 9.5, fontWeight: negrita ? pw.FontWeight.bold : null, color: color ?? _oscuro),
          ),
        );
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 32),
      build: (context) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logo != null)
              pw.Container(height: 34, margin: const pw.EdgeInsets.only(right: 12), child: pw.Image(logo)),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(EmisorDelRecibo.nombre,
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: _oscuro)),
                  pw.Text(EmisorDelRecibo.cargo, style: gris()),
                  pw.Text(EmisorDelRecibo.cuit, style: gris()),
                  pw.Text(EmisorDelRecibo.condicion, style: gris()),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('COMPROBANTE DE PAGO A PROVEEDOR',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12, color: _oscuro)),
                pw.Text(numeroDe(pago.numero), style: pw.TextStyle(fontSize: 11, color: _oscuro)),
                pw.Text(_fechaYHora(pago.fecha), style: gris(9.5)),
                if (copia) pw.Text('COPIA', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _gris)),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Divider(color: _grisClaro, thickness: 0.8),
        pw.SizedBox(height: 6),
        pw.RichText(
          text: pw.TextSpan(children: [
            pw.TextSpan(text: 'Proveedor: ', style: gris(10.5)),
            pw.TextSpan(
              text: pago.proveedorNombre,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12, color: _oscuro),
            ),
          ]),
        ),
        if ((notasDelProveedor ?? '').trim().isNotEmpty) pw.Text(notasDelProveedor!.trim(), style: gris()),
        pw.SizedBox(height: 4),
        pw.Text('Pago de lo que se usó en la barra, a precio de lista.', style: gris(9.5)),
        pw.SizedBox(height: 12),
        pw.Table(
          border: pw.TableBorder(
            horizontalInside: const pw.BorderSide(color: _grisClaro, width: 0.5),
            bottom: const pw.BorderSide(color: _grisClaro, width: 0.5),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(3.2),
            1: pw.FlexColumnWidth(2.4),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1.6),
            4: pw.FlexColumnWidth(1.7),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: _fondo),
              children: [
                celda('PRODUCTO', negrita: true),
                celda('FIESTA', negrita: true),
                celda('CANT.', derecha: true, negrita: true),
                celda('PRECIO DE LISTA', derecha: true, negrita: true),
                celda('SUBTOTAL', derecha: true, negrita: true),
              ],
            ),
            for (final r in renglones)
              pw.TableRow(children: [
                celda(r.producto),
                celda(r.fiesta),
                celda('${r.cantidad}', derecha: true),
                celda(pesos(r.precioLista), derecha: true),
                celda(pesos(r.centavos / 100), derecha: true),
              ]),
          ],
        ),
        pw.SizedBox(height: 14),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(color: _fondo, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Medio de pago: ${pago.medio ?? '—'}', style: pw.TextStyle(fontSize: 10, color: _oscuro)),
                    if ((pago.referencia ?? '').isNotEmpty)
                      pw.Text('Referencia: ${pago.referencia}', style: gris(9.5)),
                    pw.SizedBox(height: 4),
                    pw.Text('Son ${numeroALetras(pago.total)}.',
                        style: pw.TextStyle(fontSize: 9.5, fontStyle: pw.FontStyle.italic, color: _gris)),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('TOTAL ABONADO', style: gris(9)),
                  pw.Text(pesos(pago.total),
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 16, color: _oscuro)),
                ],
              ),
            ],
          ),
        ),
        if (anulado != null) ...[
          pw.SizedBox(height: 10),
          pw.Text('ANULADO: $anulado', style: pw.TextStyle(color: _rojo, fontWeight: pw.FontWeight.bold)),
        ],
        pw.SizedBox(height: 54),
        pw.Row(
          children: [
            for (final rotulo in ['Firma del proveedor', 'Aclaración'])
              pw.Expanded(
                child: pw.Container(
                  margin: const pw.EdgeInsets.symmetric(horizontal: 18),
                  padding: const pw.EdgeInsets.only(top: 4),
                  decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _oscuro, width: 0.6))),
                  child: pw.Text(rotulo, textAlign: pw.TextAlign.center, style: gris(9)),
                ),
              ),
          ],
        ),
        pw.SizedBox(height: 18),
        if ((pago.hechoPor ?? '').trim().isNotEmpty) pw.Text('Lo registró: ${pago.hechoPor!.trim()}', style: gris(8.5)),
      ],
    ));
    return doc.save();
  }
}
