import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/ar_time.dart';
import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../../barra/cuentas/cierre_de_barra.dart' show diferenciaEnPalabras;
import '../../barra/cuentas/pesos.dart';
import '../cuentas/total_de_la_sesion.dart';

/// **El papel del cierre de la sesión de entradas: una sola hoja A4 con el
/// total y un bloque por fiesta** (2-dic-2026, pedido del usuario: cerrada la
/// caja en varias fiestas juntas, un solo papel además de la hoja de cada una).
///
/// - Arriba, **la sesión**: una línea por fiesta (cuántas entradas, efectivo,
///   transferencia y total) y el total.
/// - **El efectivo, una sola vez**: el cambio con que abrió, el efectivo de
///   cada fiesta, lo que tenía que haber, lo contado y la diferencia.
/// - Abajo, **cada fiesta**: qué vendió (solo los bloques con algo: el papel no
///   gasta renglones en ceros) con sus números, y lo entregado sin cargo.
///
/// **No lleva el detalle venta por venta**: eso está en la hoja del cierre de
/// cada fiesta (`CierreCajaEntradasPdf`). **Nunca sale solo**: va con su botón.
///
/// No hace ninguna cuenta propia: todo sale de [TotalDeLaSesion].
class CierreSesionEntradasPdf {
  CierreSesionEntradasPdf._();

  static const _gris = PdfColor.fromInt(0xFF5F6368);
  static const _fondo = PdfColor.fromInt(0xFFF1F3F4);
  static const _rojo = PdfColor.fromInt(0xFFB3261E);
  static const _tinta = PdfColor.fromInt(0xFF1F2328);

  static String _hora(DateTime m) => ArTime.formatHora(m).replaceAll(' hs', '');
  static String _numeros(List<TramoTalonario> t) => t.isEmpty ? '—' : TramoTalonario.legible(t);
  static String _cuantas(int n) => n == 1 ? '1 entrada' : '$n entradas';
  static String _fiestas(int n) => n == 1 ? '1 fiesta' : '$n fiestas';

  /// [fuentes]: las Outfit de la app (`PdfService.fuentesOutfit`). Sin ellas va
  /// la letra de fábrica del paquete (los tests, para poder leer el texto).
  static Future<Uint8List> armar(
    TotalDeLaSesion s, {
    (pw.Font, pw.Font)? fuentes,
    pw.ImageProvider? logo,
    DateTime? emitido,
  }) async {
    final theme = fuentes == null
        ? pw.ThemeData.base()
        : pw.ThemeData.withFont(base: fuentes.$1, bold: fuentes.$2);
    final doc = pw.Document(theme: theme);
    final cuando = emitido ?? DateTime.now();
    final abrio = s.abrio;
    final cerro = s.cerro;

    pw.Widget celda(String t, {bool negrita = false, bool derecha = false, PdfColor? color}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2.5),
          child: pw.Text(
            t,
            textAlign: derecha ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: color ?? _tinta,
            ),
          ),
        );

    // Lo que va al lado del título puede ser largo (el nombre de la fiesta):
    // con su tope de ancho, baja de renglón en vez de salirse de la hoja.
    pw.Widget titulo(String t, [String? bajada]) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10, bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Expanded(
                child: pw.Text(t,
                    style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
              ),
              if (bajada != null)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 6),
                  child: pw.Text(bajada, style: const pw.TextStyle(fontSize: 8.5, color: _gris)),
                ),
            ],
          ),
        );

    pw.TableRow fila(List<pw.Widget> hijos, {bool fondo = false}) => pw.TableRow(
          decoration: fondo ? const pw.BoxDecoration(color: _fondo) : null,
          children: hijos,
        );

    const borde =
        pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5));

    // ── La sesión: una línea por fiesta y el total ──────────────────────────
    final laSesion = pw.Table(
      columnWidths: const {
        0: pw.FlexColumnWidth(4),
        1: pw.FlexColumnWidth(1.2),
        2: pw.FlexColumnWidth(1.6),
        3: pw.FlexColumnWidth(1.6),
        4: pw.FlexColumnWidth(1.6),
      },
      border: borde,
      children: [
        fila([
          celda('Fiesta', negrita: true),
          celda('Entradas', negrita: true, derecha: true),
          celda('Efectivo', negrita: true, derecha: true),
          celda('Transf.', negrita: true, derecha: true),
          celda('Total', negrita: true, derecha: true),
        ], fondo: true),
        for (final f in s.fiestas)
          fila([
            celda(f.fiesta),
            celda('${f.bloques.entradasVendidas}', derecha: true),
            celda(pesos(f.bloques.efectivo), derecha: true),
            celda(pesos(f.bloques.transferencia), derecha: true),
            celda(pesos(f.bloques.vendido), derecha: true, negrita: true),
          ]),
        fila([
          celda('Total de la sesión', negrita: true),
          celda('${s.entradas}', negrita: true, derecha: true),
          celda(pesos(s.efectivo), negrita: true, derecha: true),
          celda(pesos(s.transferencia), negrita: true, derecha: true),
          celda(pesos(s.vendido), negrita: true, derecha: true),
        ], fondo: true),
      ],
    );

    // ── El efectivo, una sola vez ───────────────────────────────────────────
    pw.Widget renglon(String a, String m, {bool negrita = false, PdfColor? color}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.2),
          child: pw.Row(children: [
            pw.Expanded(
              child: pw.Text(a,
                  style: pw.TextStyle(fontSize: 9, fontWeight: negrita ? pw.FontWeight.bold : null)),
            ),
            pw.Text(m,
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: negrita ? pw.FontWeight.bold : null,
                  color: color,
                )),
          ]),
        );
    final contado = s.contado;
    final diferencia = s.diferencia;
    final efectivo = pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _tinta, width: 0.8),
        borderRadius: pw.BorderRadius.circular(3),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text('EL EFECTIVO', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 3),
          renglon('Cambio con que abrió', pesos(s.cambio)),
          for (final f in s.fiestas)
            if (centavos(f.bloques.efectivo) != 0)
              renglon('+ Efectivo de ${f.fiesta}', pesos(f.bloques.efectivo)),
          if (s.anuladas > 0)
            renglon('Anuladas (no cuentan: se devolvió la plata)', '${s.anuladas}'),
          if (centavos(s.anuladoDespuesDeContar) != 0)
            renglon('+ Anulado después de cerrar (estaba al contar)',
                pesos(s.anuladoDespuesDeContar)),
          renglon(s.cerrada ? 'Tenía que haber' : 'Tiene que haber', pesos(s.teniaQueHaber),
              negrita: true),
          if (s.cerrada) renglon('Contado', contado == null ? 'Sin contar' : pesos(contado)),
          if (diferencia != null)
            renglon(
              'Diferencia',
              diferenciaEnPalabras(diferencia),
              negrita: true,
              color: centavos(diferencia) < 0 ? _rojo : null,
            ),
          pw.SizedBox(height: 3),
          pw.Text(
            'Transferencias (en la cuenta, no en la caja): ${pesos(s.transferencia)}',
            style: const pw.TextStyle(fontSize: 8.5, color: _gris),
          ),
        ],
      ),
    );

    // ── Cada fiesta: solo lo que tuvo ───────────────────────────────────────
    List<pw.Widget> deLaFiesta(FiestaDeLaSesion f) {
      final b = f.bloques;
      final conAlgo = [
        for (final t in b.enOrden)
          if (!t.vacio) t,
      ];
      return [
        titulo(f.fiesta.toUpperCase(), '${_cuantas(b.entradasVendidas)} · ${pesos(b.vendido)}'),
        if (conAlgo.isEmpty && b.sinCargo.vacio)
          pw.Text('Sin ventas en esta sesión.', style: const pw.TextStyle(fontSize: 8.5, color: _gris))
        else
          pw.Table(
            columnWidths: const {
              0: pw.FlexColumnWidth(2.2),
              1: pw.FlexColumnWidth(1),
              2: pw.FlexColumnWidth(3.2),
              3: pw.FlexColumnWidth(1.6),
              4: pw.FlexColumnWidth(1.6),
              5: pw.FlexColumnWidth(1.6),
            },
            border: borde,
            children: [
              fila([
                celda('Qué', negrita: true),
                celda('Cuántas', negrita: true, derecha: true),
                celda('Números', negrita: true),
                celda('Efectivo', negrita: true, derecha: true),
                celda('Transf.', negrita: true, derecha: true),
                celda('Total', negrita: true, derecha: true),
              ], fondo: true),
              if (!b.sinCargo.vacio)
                fila([
                  celda('Sin cargo'),
                  celda('${b.sinCargo.pulseras + b.sinCargo.generales}', derecha: true),
                  celda('${b.sinCargo.pulseras} VIP · '
                      '${b.sinCargo.generales == 1 ? '1 general' : '${b.sinCargo.generales} generales'}'
                      '${b.sinCargo.numerosDeGenerales.isEmpty ? '' : ' (${_numeros(b.sinCargo.numerosDeGenerales)})'}'),
                  celda('—', derecha: true),
                  celda('—', derecha: true),
                  celda('—', derecha: true),
                ]),
              for (final t in conAlgo)
                fila([
                  celda(t.bloque.titulo),
                  celda('${t.cantidad}', derecha: true),
                  celda(_numeros(t.numeros)),
                  celda(pesos(t.efectivo), derecha: true),
                  celda(pesos(t.transferencia), derecha: true),
                  celda(pesos(t.total), derecha: true, negrita: true),
                ]),
            ],
          ),
        if (b.anuladas.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text(
              '${b.anuladas.length == 1 ? '1 venta anulada' : '${b.anuladas.length} ventas anuladas'}: '
              'no ${b.anuladas.length == 1 ? 'cuenta' : 'cuentan'}.',
              style: const pw.TextStyle(fontSize: 8.5, color: _rojo),
            ),
          ),
      ];
    }

    final estado = cerro == null ? 'sigue abierta' : 'cerró a las ${_hora(cerro)}';
    final encabezado = pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _tinta, width: 1.6)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (logo != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(right: 8),
              child: pw.SizedBox(width: 30, height: 30, child: pw.Image(logo)),
            ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('JUNIOR EVENTOS', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                pw.Text(
                  'Cierre de caja de entradas · toda la sesión',
                  style: const pw.TextStyle(fontSize: 9.5, color: _gris),
                ),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text('Caja de ${s.quien}', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.Text(
                '${abrio == null ? '' : '${ArTime.formatFechaCorta(abrio)} · '}${_fiestas(s.fiestas.length)}',
                style: const pw.TextStyle(fontSize: 9),
              ),
              pw.Text(
                '${abrio == null ? '' : 'abrió a las ${_hora(abrio)} · '}$estado',
                style: const pw.TextStyle(fontSize: 8.5, color: _gris),
              ),
            ],
          ),
        ],
      ),
    );

    final nota = s.nota;
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(
          marginLeft: 28,
          marginRight: 28,
          marginTop: 26,
          marginBottom: 26,
        ),
        header: (ctx) => ctx.pageNumber == 1
            ? encabezado
            : pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Text(
                  'Cierre de caja de entradas · toda la sesión · Caja de ${s.quien}',
                  style: const pw.TextStyle(fontSize: 8.5, color: _gris),
                ),
              ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Emitido: ${ArTime.formatFechaHora(cuando)}',
                style: const pw.TextStyle(fontSize: 8, color: _gris)),
            pw.Text('Hoja ${ctx.pageNumber} de ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _gris)),
          ],
        ),
        // Las tablas van como hijas directas: así se parten entre hojas.
        build: (_) => [
          titulo('LA SESIÓN', '${_fiestas(s.fiestas.length)} · ${_cuantas(s.entradas)}'),
          laSesion,
          pw.SizedBox(height: 8),
          efectivo,
          for (final f in s.fiestas) ...deLaFiesta(f),
          pw.SizedBox(height: 6),
          pw.Text(
            'El detalle venta por venta está en la hoja del cierre de cada fiesta.',
            style: const pw.TextStyle(fontSize: 8.5, color: _gris),
          ),
          if (nota.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.Text('Nota: $nota', style: const pw.TextStyle(fontSize: 9)),
          ],
          pw.SizedBox(height: 26),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Firma de quien cerró: ____________________', style: const pw.TextStyle(fontSize: 9)),
              pw.Text('Firma del jefe: ____________________', style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  /// Cómo se llama el archivo.
  static String nombreDelArchivo(TotalDeLaSesion s) {
    String limpio(String t) => t
        .replaceAll(RegExp(r'[^A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final abrio = s.abrio;
    final dia = abrio == null ? '' : '_${ArTime.formatFechaCorta(abrio).replaceAll('/', '-')}';
    final hora = abrio == null ? '' : '_${_hora(abrio).replaceAll(':', '')}';
    return 'Cierre_entradas_sesion_${limpio(s.quien)}$dia$hora.pdf';
  }
}
