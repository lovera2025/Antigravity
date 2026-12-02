import 'dart:typed_data';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../common/services/pdf_service.dart';
import '../models/operador_caja.dart';
import '../models/permisos_operador.dart';
import 'pin_de_operador.dart';

/// **La lista de los operadores con su PIN, en una hoja** (2-dic-2026, pedido del usuario:
/// "para poder pasar el pdf o imprimir si el jefe quiere"). Solo la arma el jefe, en modo
/// jefe y después de un cartel: quien tiene la hoja puede entrar como cualquiera de ellos.
///
/// Una A4: el nombre, el PIN y lo que puede hacer cada uno, por nombre. El PIN del modo jefe
/// no va. Sin la letra de la app (las pruebas), con la de fábrica del paquete.
abstract final class ListaDeOperadoresPdf {
  static const aviso = 'Hoja con el PIN de cada operador: guardala en un lugar seguro. '
      'El PIN del modo jefe no figura.';

  static Future<Uint8List> construir({
    required List<(OperadorCaja, PermisosEfectivos)> operadores,
    required DateTime fecha,
    (pw.Font, pw.Font)? letras,
  }) async {
    final ordenados = [...operadores]
      ..sort((a, b) => a.$1.nombre.toLowerCase().compareTo(b.$1.nombre.toLowerCase()));
    String dos(int n) => n.toString().padLeft(2, '0');
    final cuando = '${dos(fecha.day)}/${dos(fecha.month)}/${fecha.year} ${dos(fecha.hour)}:${dos(fecha.minute)}';
    final tema = letras == null ? null : pw.ThemeData.withFont(base: letras.$1, bold: letras.$2);
    final doc = pw.Document(theme: tema);
    const gris = PdfColor.fromInt(0xFF555555);
    pw.Widget celda(String texto, {bool negrita = false, bool titulo = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: pw.Text(
            texto,
            style: pw.TextStyle(
              fontSize: titulo ? 10 : 12,
              fontWeight: negrita || titulo ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: titulo ? gris : null,
            ),
          ),
        );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 40),
        build: (_) => [
          pw.Text('OPERADORES', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 2),
          pw.Text('Junior Eventos · impreso el $cuando', style: const pw.TextStyle(fontSize: 10, color: gris)),
          pw.SizedBox(height: 14),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.6),
            columnWidths: const {
              0: pw.FlexColumnWidth(3),
              1: pw.FlexColumnWidth(1.4),
              2: pw.FlexColumnWidth(4),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  celda('OPERADOR', titulo: true),
                  celda('PIN', titulo: true),
                  celda('PUEDE', titulo: true),
                ],
              ),
              for (final (op, permisos) in ordenados)
                pw.TableRow(
                  children: [
                    celda(op.nombre, negrita: true),
                    celda(op.pin, negrita: true),
                    celda(textoDePermisos(permisos)),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text(aviso, style: const pw.TextStyle(fontSize: 10, color: gris)),
        ],
      ),
    );
    return doc.save();
  }
}

/// Cómo se entrega la hoja: en Windows, el menú de ver, guardar o abrir la carpeta; en
/// Android, compartir (imprimir, guardar, WhatsApp). Las pruebas lo reemplazan.
final entregarListaDeOperadoresProvider =
    Provider<Future<void> Function(Uint8List bytes, String nombre, BuildContext context)>(
  (ref) => (bytes, nombre, context) => PdfService.entregarPdf(bytes, nombre, context: context),
);
