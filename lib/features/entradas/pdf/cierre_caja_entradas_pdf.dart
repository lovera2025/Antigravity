import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/ar_time.dart';
import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../../barra/cuentas/cierre_de_barra.dart' show diferenciaEnPalabras;
import '../../barra/cuentas/pesos.dart';
import '../cuentas/cierre_de_entradas.dart';
import '../cuentas/cierre_por_bloques.dart';
import '../datos/entradas_repositorio.dart';

/// Lo que lleva el papel del cierre de una caja de entradas.
class DatosDelCierreDeEntradas {
  /// La caja como quedó guardada al cerrar (lo contado sale de acá: no se
  /// vuelve a calcular).
  final CajaEntradas caja;

  /// La cuenta de la caja en bloques (`CierrePorBloques.deLaCaja`): de acá sale
  /// todo lo que dice el papel.
  final CierrePorBloques bloques;

  /// La escuela (la institución de la fiesta).
  final String fiesta;
  final DateTime? fechaFiesta;

  /// Con el detalle (una línea por venta y por entrega), o solo el resumen.
  final bool conDetalle;

  /// Qué bloque va (todo, o uno solo).
  final FiltroDelCierre filtro;

  const DatosDelCierreDeEntradas({
    required this.caja,
    required this.bloques,
    required this.fiesta,
    this.fechaFiesta,
    this.conDetalle = true,
    this.filtro = FiltroDelCierre.todo,
  });

  CierreDeEntradas get cuentas => bloques.cuentas;

  DatosDelCierreDeEntradas con({bool? conDetalle, FiltroDelCierre? filtro}) =>
      DatosDelCierreDeEntradas(
        caja: caja,
        bloques: bloques,
        fiesta: fiesta,
        fechaFiesta: fechaFiesta,
        conDetalle: conDetalle ?? this.conDetalle,
        filtro: filtro ?? this.filtro,
      );
}

/// **El papel del cierre de una caja de entradas: hoja A4 entera, bien
/// detallada** (6.9.10, pedido del usuario el 30-nov-2026, como la hoja de
/// cierre de cobros). Se abre solo al cerrar la caja, para imprimirlo desde el
/// PDF.
///
/// - Arriba, **el resumen**: los cuatro bloques (sin cargo, bonificadas,
///   precio entero, de afuera) con cuántas, sus números y la plata, y **el
///   efectivo paso a paso** (el cambio, lo de cada bloque, lo que tenía que
///   haber, lo contado y la diferencia).
/// - Con el detalle: una línea por venta de cada bloque, una por entrega sin
///   cargo y las anuladas con su motivo. **Se adapta a cuánto hay**: las tablas
///   siguen en otra hoja ("Hoja 2 de 3") y una línea nunca se corta.
/// - Con un filtro, el resumen y solo ese bloque.
///
/// No hace ninguna cuenta propia: todo sale de [CierrePorBloques].
class CierreCajaEntradasPdf {
  CierreCajaEntradasPdf._();

  static const _gris = PdfColor.fromInt(0xFF5F6368);
  static const _fondo = PdfColor.fromInt(0xFFF1F3F4);
  static const _rojo = PdfColor.fromInt(0xFFB3261E);
  static const _tinta = PdfColor.fromInt(0xFF1F2328);

  static String _hora(DateTime m) => ArTime.formatHora(m).replaceAll(' hs', '');
  static String _dia(DateTime m) => ArTime.formatFechaCorta(m);
  static String _numeros(List<TramoTalonario> t) => t.isEmpty ? '—' : TramoTalonario.legible(t);

  static String _generales(int n) => n == 1 ? '1 general' : '$n generales';

  /// [fuentes]: las Outfit de la app (`PdfService.fuentesOutfit`). Sin ellas va
  /// la letra de fábrica del paquete (los tests, para poder leer el texto).
  static Future<Uint8List> armar(
    DatosDelCierreDeEntradas d, {
    (pw.Font, pw.Font)? fuentes,
    pw.ImageProvider? logo,
    DateTime? emitido,
  }) async {
    final theme = fuentes == null
        ? pw.ThemeData.base()
        : pw.ThemeData.withFont(base: fuentes.$1, bold: fuentes.$2);
    final doc = pw.Document(theme: theme);
    final b = d.bloques;
    final c = d.caja;
    final cuando = emitido ?? DateTime.now();
    final abrio = DateTime.tryParse(c.abiertaAt);
    final cerro = DateTime.tryParse(c.cerradaAt ?? '');
    final estado = c.abierta
        ? 'sigue abierta'
        : c.seCerroSola
            ? 'se cerró sola a las ${_hora(cerro!)} del ${_dia(cerro)} (sin contar)'
            : 'cerró a las ${_hora(cerro!)}';
    final bloques = [
      for (final t in b.enOrden)
        if (d.filtro.incluye(t.bloque)) t,
    ];

    pw.Widget celda(String t, {bool negrita = false, bool derecha = false, PdfColor? color, double tam = 8.5}) =>
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2.5),
          child: pw.Text(
            t,
            textAlign: derecha ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
              fontSize: tam,
              fontWeight: negrita ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: color ?? _tinta,
            ),
          ),
        );

    pw.Widget titulo(String t, [String? bajada]) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10, bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(t, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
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

    // ── El resumen ──────────────────────────────────────────────────────────
    final resumen = pw.Table(
      columnWidths: const {
        0: pw.FlexColumnWidth(2.2),
        1: pw.FlexColumnWidth(1),
        2: pw.FlexColumnWidth(3.2),
        3: pw.FlexColumnWidth(1.6),
        4: pw.FlexColumnWidth(1.6),
        5: pw.FlexColumnWidth(1.6),
      },
      border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
      children: [
        fila([
          celda('Qué', negrita: true),
          celda('Cuántas', negrita: true, derecha: true),
          celda('Números', negrita: true),
          celda('Efectivo', negrita: true, derecha: true),
          celda('Transf.', negrita: true, derecha: true),
          celda('Total', negrita: true, derecha: true),
        ], fondo: true),
        if (d.filtro.conSinCargo)
          fila([
            celda('Sin cargo'),
            celda('${b.sinCargo.pulseras + b.sinCargo.generales}', derecha: true),
            celda('${b.sinCargo.pulseras} VIP · ${_generales(b.sinCargo.generales)}'
                '${b.sinCargo.numerosDeGenerales.isEmpty ? '' : ' (${_numeros(b.sinCargo.numerosDeGenerales)})'}'),
            celda('—', derecha: true),
            celda('—', derecha: true),
            celda('—', derecha: true),
          ]),
        for (final t in bloques)
          fila([
            celda(t.bloque.titulo),
            celda('${t.cantidad}', derecha: true),
            celda(_numeros(t.numeros)),
            celda(pesos(t.efectivo), derecha: true),
            celda(pesos(t.transferencia), derecha: true),
            celda(pesos(t.total), derecha: true, negrita: true),
          ]),
        if (d.filtro == FiltroDelCierre.todo)
          fila([
            celda('Total vendido', negrita: true),
            celda('${b.entradasVendidas}', negrita: true, derecha: true),
            celda(''),
            celda(pesos(b.efectivo), negrita: true, derecha: true),
            celda(pesos(b.transferencia), negrita: true, derecha: true),
            celda(pesos(b.vendido), negrita: true, derecha: true),
          ], fondo: true),
      ],
    );

    // ── El efectivo paso a paso ─────────────────────────────────────────────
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
    final contado = b.contado;
    final diferencia = b.diferencia;
    // De una caja cerrada y contada, "Tenía que haber" es lo de ese momento,
    // como en la pantalla (`esperadoAlCerrar`): el cierre no se corrige. Si
    // después se anuló algo en efectivo, va su renglón y la cuenta cierra (la
    // hoja reimpresa se contradecía; revisión del 30-nov). Solo la caja entera.
    final alCerrar = c.abierta || b.dia != null ? null : CierreDeEntradas.esperadoAlCerrar(c);
    final teniaQueHaber = alCerrar ?? b.tieneQueHaber;
    final anuladoDespuesDeContar =
        deCentavos(centavos(teniaQueHaber) - centavos(b.tieneQueHaber));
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
          renglon('Cambio con que abrió', pesos(b.cambio)),
          for (final t in b.enOrden)
            if (centavos(t.efectivo) != 0) renglon('+ ${t.bloque.titulo} en efectivo', pesos(t.efectivo)),
          if (b.anuladas.isNotEmpty)
            renglon('Anuladas (no cuentan: se devolvió la plata)', '${b.anuladas.length}'),
          if (centavos(anuladoDespuesDeContar) != 0)
            renglon('+ Anulado después de cerrar (estaba al contar)', pesos(anuladoDespuesDeContar)),
          renglon('Tenía que haber', pesos(teniaQueHaber), negrita: true),
          if (!c.abierta)
            renglon('Contado', contado == null ? 'Sin contar' : pesos(contado)),
          if (diferencia != null)
            renglon(
              'Diferencia',
              diferenciaEnPalabras(diferencia),
              negrita: true,
              color: centavos(diferencia) < 0 ? _rojo : null,
            ),
          pw.SizedBox(height: 3),
          pw.Text(
            'Transferencias (en la cuenta, no en la caja): ${pesos(b.transferencia)}'
            '${centavos(b.cuentas.recargos) > 0 ? ' · de eso, ${pesos(b.cuentas.recargos)} de recargos' : ''}',
            style: const pw.TextStyle(fontSize: 8.5, color: _gris),
          ),
          if (b.cuentas.hayAnuladoDespues)
            pw.Text(
              'Anulado después del cierre: ${pesos(b.cuentas.anuladoDespues)} (el cierre no se corrige)',
              style: const pw.TextStyle(fontSize: 8.5, color: _rojo),
            ),
        ],
      ),
    );

    // ── El detalle ──────────────────────────────────────────────────────────
    List<pw.Widget> detalleDe(TotalDelBloque t) => [
          titulo(t.bloque.titulo.toUpperCase(),
              '${t.ventas == 1 ? '1 venta' : '${t.ventas} ventas'} · '
              '${t.cantidad == 1 ? '1 entrada' : '${t.cantidad} entradas'}'),
          pw.Table(
            columnWidths: const {
              0: pw.FixedColumnWidth(34),
              1: pw.FixedColumnWidth(30),
              2: pw.FlexColumnWidth(3.4),
              3: pw.FlexColumnWidth(2.4),
              4: pw.FlexColumnWidth(1.4),
              5: pw.FlexColumnWidth(1.4),
            },
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
            children: [
              fila([
                celda('Hora', negrita: true),
                celda('N°', negrita: true),
                celda('Comprador', negrita: true),
                celda('Cuántas · números', negrita: true),
                celda('Medio', negrita: true),
                celda('Monto', negrita: true, derecha: true),
              ], fondo: true),
              for (final l in t.lineas)
                fila([
                  celda(_hora(l.hora)),
                  celda('${l.venta.numero}'),
                  celda(l.venta.compradorNombre),
                  celda('${l.cantidad} · ${_numeros(l.numeros)}'),
                  celda(CierrePorBloques.medio(l.venta)),
                  celda(pesos(l.total), derecha: true),
                ]),
            ],
          ),
        ];

    final detalle = <pw.Widget>[
      if (d.conDetalle) ...[
        for (final t in bloques)
          if (!t.vacio) ...detalleDe(t),
        if (d.filtro.conSinCargo && !b.sinCargo.vacio) ...[
          titulo('SIN CARGO',
              '${b.sinCargo.familias == 1 ? '1 familia' : '${b.sinCargo.familias} familias'} · '
              '${b.sinCargo.pulseras} VIP · ${_generales(b.sinCargo.generales)}'),
          pw.Table(
            columnWidths: const {
              0: pw.FixedColumnWidth(34),
              1: pw.FlexColumnWidth(3),
              2: pw.FlexColumnWidth(3),
              3: pw.FlexColumnWidth(2.4),
            },
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
            children: [
              fila([
                celda('Hora', negrita: true),
                celda('Familia', negrita: true),
                celda('Qué · números', negrita: true),
                celda('Retiró', negrita: true),
              ], fondo: true),
              for (final e in b.sinCargo.entregas)
                fila([
                  celda(_hora(e.cuando)),
                  celda(e.familia),
                  celda([
                    if (e.pulseras > 0) '${e.pulseras} VIP',
                    if (e.generales > 0)
                      '${e.generales} generales${e.tramos.isEmpty ? '' : ' ${_numeros(e.tramos)}'}',
                  ].join(' · ')),
                  celda(
                    e.loQueNoCuenta ?? (e.retiroNombre ?? '—'),
                    color: e.loQueNoCuenta != null ? _rojo : null,
                  ),
                ]),
            ],
          ),
        ],
        if (d.filtro == FiltroDelCierre.todo && b.anuladas.isNotEmpty) ...[
          titulo('ANULADAS', 'no cuentan en lo vendido ni en el efectivo'),
          pw.Table(
            columnWidths: const {
              0: pw.FixedColumnWidth(34),
              1: pw.FixedColumnWidth(30),
              2: pw.FlexColumnWidth(3),
              3: pw.FlexColumnWidth(1.6),
              4: pw.FlexColumnWidth(3.4),
            },
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
            children: [
              fila([
                celda('Hora', negrita: true),
                celda('N°', negrita: true),
                celda('Comprador', negrita: true),
                celda('Monto', negrita: true, derecha: true),
                celda('Motivo', negrita: true),
              ], fondo: true),
              for (final a in b.anuladas)
                fila([
                  celda(_hora(DateTime.tryParse(a.venta.createdAt) ?? DateTime.utc(1970))),
                  celda('${a.venta.numero}'),
                  celda(a.venta.compradorNombre),
                  celda(pesos(a.venta.cobrado), derecha: true),
                  celda('${a.anulacion.motivo}${a.anulacion.devueltas ? '' : ' (no devolvió las entradas)'}'),
                ]),
            ],
          ),
        ],
      ],
    ];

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
                  d.filtro == FiltroDelCierre.todo
                      ? 'Cierre de caja de entradas'
                      : 'Cierre de caja de entradas · ${d.filtro.titulo}',
                  style: const pw.TextStyle(fontSize: 9.5, color: _gris),
                ),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(d.fiesta, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.Text(
                '${abrio == null ? '' : _dia(abrio)} · Caja de ${c.operadorNombre ?? 'Jefe'}',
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

    final nota = (c.notaCierre ?? '').trim();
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
                  'Cierre de caja de entradas · ${d.fiesta} · Caja de ${c.operadorNombre ?? 'Jefe'}',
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
        build: (_) => [
          titulo('RESUMEN'),
          resumen,
          pw.SizedBox(height: 8),
          efectivo,
          ...detalle,
          if (nota.isNotEmpty) ...[
            pw.SizedBox(height: 8),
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
  static String nombreDelArchivo(DatosDelCierreDeEntradas d) {
    String limpio(String s) => s
        .replaceAll(RegExp(r'[^A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final quien = limpio(d.caja.operadorNombre ?? 'Jefe');
    final abrio = DateTime.tryParse(d.caja.abiertaAt);
    final dia = abrio == null ? '' : '_${ArTime.formatFechaCorta(abrio).replaceAll('/', '-')}';
    return 'Cierre_entradas_${limpio(d.fiesta)}_$quien$dia.pdf';
  }
}
