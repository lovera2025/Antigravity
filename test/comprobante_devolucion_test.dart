// El COMPROBANTE DE DEVOLUCIÓN (6.9.13): media A4, con la forma del recibo.
// Los nombres son inventados.
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:arguello_events/features/eventos/pdf/comprobante_devolucion_pdf.dart';

import 'helpers/leer_pdf.dart';

const _datos = DatosDeLaDevolucion(
  familia: 'LAPACHO, SOFÍA',
  division: '5° A',
  fiesta: 'ESCUELA 25 DE MAYO · fiesta 13/12/2026',
  queSeSaco: 'la mesa adicional 12',
  pedazos: [
    PedazoDelComprobante(
      caja: 'la caja del 10/11 (jefe)',
      cobro: 'cobro del 10/11 · Mesa Extra (2/2)',
      monto: 35000,
    ),
    PedazoDelComprobante(
      caja: 'la caja del 10/10 (Maxi)',
      cobro: 'cobro del 10/10 · Mesa Extra (1/2)',
      monto: 35000,
    ),
  ],
  medio: 'Efectivo',
  motivo: 'Vienen con menos gente',
  hechoPor: 'Jefe',
  cuando: '03/12/2026 18:42 hs',
  comoQueda: 'Cómo queda: mesa principal 10 · 2 sillas extra',
);

void main() {
  test('dice la familia, qué se sacó, cada caja, el total, cómo, el motivo y '
      'quién; sin lugar para firmas', () async {
    final bytes = await ComprobanteDevolucionPdf.armar(_datos);
    final palabras = [for (final p in palabrasDelPdf(bytes)) p.texto];
    for (final p in [
      'COMPROBANTE',
      'DEVOLUCIÓN',
      'Devolví',
      'LAPACHO,',
      'SOFÍA',
      '12,',
      '10/11',
      '10/10',
      'TOTAL',
      'DEVUELTO',
      r'$',
      '70.000',
      'Efectivo',
      'Vienen',
      'Jefe',
      'SETENTA',
    ]) {
      expect(palabras, contains(p), reason: p);
    }
    expect(palabras, isNot(contains('Firma')));
    expect(palabras, isNot(contains('Recibí')));
  });

  test('entra en media A4 y nada se sale de la hoja', () async {
    final bytes = await ComprobanteDevolucionPdf.armar(_datos);
    final ancho = PdfPageFormat.a4.width;
    for (final p in palabrasDelPdf(bytes)) {
      expect(p.x + p.ancho, lessThanOrEqualTo(ancho), reason: p.texto);
      expect(p.x, greaterThanOrEqualTo(0), reason: p.texto);
    }
    expect(ComprobanteDevolucionPdf.nombreDelArchivo(_datos),
        'Devolucion_LAPACHO_SOFÍA.pdf');
  });

  test('reimpreso dice COPIA', () async {
    final bytes = await ComprobanteDevolucionPdf.armar(const DatosDeLaDevolucion(
      familia: 'LAPACHO, SOFÍA',
      fiesta: 'ESCUELA 25 DE MAYO',
      queSeSaco: '1 silla extra',
      pedazos: [
        PedazoDelComprobante(caja: 'un cobro sin caja', cobro: 'cobro', monto: 12000),
      ],
      medio: 'Transferencia',
      motivo: 'Una abuela no viene',
      cuando: '03/12/2026 18:42 hs',
      copia: true,
    ));
    final palabras = [for (final p in palabrasDelPdf(bytes)) p.texto];
    expect(palabras, contains('COPIA'));
    expect(palabras, contains('Transferencia'));
    expect(palabras, contains('12.000'));
  });
}
