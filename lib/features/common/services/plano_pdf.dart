import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show Matrix4;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/ar_time.dart';
import '../../../models/plano_evento.dart';
import '../../plano/estilos/estilo_plano.dart';
import '../../plano/modelo/armado_salon.dart';
import '../../plano/modelo/estado_plano.dart';
import '../../plano/modelo/reserva_de_mesa.dart';
import '../../plano/services/medir_salon.dart';
import '../../plano/services/familias_en_el_plano.dart';
import '../../plano/services/plano_de_la_fiesta.dart';
import '../../plano/services/plano_papel.dart';
import 'planilla_tema.dart';

/// Los colores del plano en papel. Siempre sobre blanco: los fondos oscuros de
/// Gala y Neón son para la pantalla, en la hoja serían tinta tirada.
///
/// En blanco y negro las divisiones van en gris alternado; en color, en el
/// color de su estilo llevado a papel ([TemaPlano.papel]): el que la fiesta
/// eligió en pantalla es el que sale. En los dos casos la leyenda dice qué
/// mesas tiene cada una: el relleno ayuda, pero no es el único dato.
class _Tinta {
  final bool bn;

  /// El estilo de la fiesta: de él salen los colores de las divisiones.
  final EstiloPlano estilo;

  /// El color de cada división de la leyenda, como índice en la paleta: el
  /// que eligió la fiesta en Personalizar. Así una división lleva en el papel
  /// el mismo lugar de la paleta que en la pantalla.
  final List<int> colores;

  _Tinta(this.bn, {required this.estilo, this.colores = const []});

  late final _rellenos = TemaPlano.de(estilo).papel;
  late final _trazos = TemaPlano.de(estilo).papelNumero;

  int _enPaleta(int division) =>
      division < colores.length ? colores[division] : division;

  static const blanco = PdfColors.white;
  static const negro = PdfColor.fromInt(0xFF1F2328);
  static const _grisDivision = PdfColor.fromInt(0xFFD9D9D9);

  PdfColor get trazoVacia => const PdfColor.fromInt(0xFF8C8C8C);
  PdfColor get numeroVacia => const PdfColor.fromInt(0xFF7A7A7A);
  PdfColor get hormigon => bn
      ? const PdfColor.fromInt(0xFFF5F5F5)
      : const PdfColor.fromInt(0xFFFAF8F3);
  PdfColor get hormigonBorde => const PdfColor.fromInt(0xFF6E6E6E);
  PdfColor get sector => bn
      ? const PdfColor.fromInt(0xFFEDEDED)
      : const PdfColor.fromInt(0xFFECE9E1);
  PdfColor get sectorBorde => const PdfColor.fromInt(0xFFA3A3A3);
  PdfColor get sectorTexto => const PdfColor.fromInt(0xFF4A4A4A);
  PdfColor get escenario => const PdfColor.fromInt(0xFF3D3D3B);
  PdfColor get silla => const PdfColor.fromInt(0xFFDADADA);
  PdfColor get sillaBorde => const PdfColor.fromInt(0xFF8A8A8A);
  PdfColor get pasto => bn
      ? const PdfColor.fromInt(0xFF9A9A9A)
      : const PdfColor.fromInt(0xFF5B9A2E);
  PdfColor get apellido => const PdfColor.fromInt(0xFF2C2C2A);
  PdfColor get marco => const PdfColor.fromInt(0xFFC9C9C9);

  /// El relleno de una mesa con familia.
  PdfColor relleno(int? division) {
    if (division == null || division < 0) return blanco;
    if (bn) return division.isEven ? blanco : _grisDivision;
    final l = _rellenos;
    return PdfColor.fromInt(l[_enPaleta(division) % l.length].toARGB32());
  }

  /// El anillo y el número de una mesa con familia.
  PdfColor trazo(int? division) {
    if (bn || division == null || division < 0) return negro;
    final l = _trazos;
    return PdfColor.fromInt(l[_enPaleta(division) % l.length].toARGB32());
  }
}

/// Lo que ya se decidió de una hoja antes de dibujarla: qué parte va al papel,
/// a qué escala y si entran los apellidos.
class _HojaPapel {
  final HojaPlano hoja;
  final RectPlano marco;

  /// Puntos de papel por unidad del plano.
  final double escala;

  /// Alto de la letra de los apellidos, en puntos. Cero: no se escriben.
  final double tamApellido;

  /// Lo que queda para el dibujo: a lo alto, entre el encabezado y el pie (o la
  /// hoja entera, con la columna al costado); a lo ancho, la hoja o lo que deja
  /// la columna.
  final double alto;
  final double ancho;

  /// El encabezado y la leyenda van en una columna a la derecha del plano (la
  /// hoja horizontal, cuando así el plano sale más grande).
  final bool alCostado;

  /// Se dibujan las sillas (si el estilo las lleva y se ven). False: se dejan
  /// afuera para que entren los apellidos.
  final bool sillas;

  /// Con qué se midieron el encabezado y el pie. Se dibujan con esto mismo:
  /// así ocupan exactamente lo que se midió y el dibujo no pasa de hoja.
  final RectPlano? marcoDelEncabezado;
  final bool avisaSinApellidos;

  const _HojaPapel({
    required this.hoja,
    required this.marco,
    required this.escala,
    required this.tamApellido,
    required this.alto,
    required this.ancho,
    required this.alCostado,
    required this.sillas,
    required this.marcoDelEncabezado,
    required this.avisaSinApellidos,
  });
}

/// El plano del salón en papel: una hoja A4, horizontal o vertical, por cada hoja
/// del armado, con el plano completo (3-dic-2026: el playón entero, con el
/// Ingreso; antes terminaba en la última fila de mesas).
///
/// Las cuentas (qué se recorta, la leyenda, dónde va el nombre de cada
/// división) las hace [PlanoPapel], con tests. Acá solo se dibuja.
///
/// - **Siempre sobre blanco**, con el lenguaje de cada estilo: Gala con anillo
///   doble y su serif, Arquitecto con las sillas, Neón con anillo grueso.
/// - El dibujo se escala para entrar entero: nunca se recorta una mesa.
/// - Los apellidos van debajo de la mesa principal de cada familia. Si a ese
///   tamaño no se leen, no se escriben y el pie lo dice.
/// - Lleva la regla en metros y, si el salón se armó a medida, lo que mide el
///   playón.
class PlanoPdf {
  PlanoPdf._();

  /// La hoja: A4 horizontal (la de siempre, la que viene elegida) o vertical
  /// (2-dic-2026, pedido del usuario: la planilla del sorteo ya lo preguntaba y
  /// el plano no).
  static PdfPageFormat formatoDe({required bool vertical}) =>
      vertical ? PdfPageFormat.a4 : PdfPageFormat.a4.landscape;

  /// La columna del costado de la hoja horizontal (el encabezado y la leyenda)
  /// y lo que la separa del plano, en puntos.
  static const double _anchoColumna = 126;
  static const double _separacionColumna = 8;

  /// Con la letra más chica que esto un apellido no se lee impreso.
  static const double apellidoMinimoPt = 4.3;
  static const double apellidoMaximoPt = 7.5;

  /// Lo que ocupa un apellido de nueve letras con la letra más chica.
  static const double apellidoMinimoAnchoPt = 25;

  /// El lugar de la regla en el pie. Es fijo: así el alto del pie no depende
  /// de la escala, que a su vez depende del alto del pie.
  static const double _anchoRegla = 120;
  static const double _altoRegla = 10;

  static String _dos(int n) => n.toString().padLeft(2, '0');

  /// El radio de lo que se dibuja de una mesa, con sus sillas, en unidades
  /// del plano. [sillas] en false: la hoja va sin sillas (ver [tamApellido]).
  static double ocupa(
    ArmadoSalon armado,
    EstiloPlano estilo,
    double escala, {
    bool sillas = true,
  }) {
    final tema = TemaPlano.de(estilo);
    final r = armado.radio * tema.escalaMesa;
    return r + (_conSillas(estilo, escala, sillas: sillas) ? 13 : 2);
  }

  /// Arquitecto dibuja las ocho sillas si en el papel se llegan a ver, y si la
  /// hoja no las dejó afuera para que entren los apellidos ([sillas]).
  static bool _conSillas(
    EstiloPlano estilo,
    double escala, {
    bool sillas = true,
  }) =>
      sillas && TemaPlano.de(estilo).sillas && 12 * escala >= 2.6;

  /// El alto de la letra de los apellidos en una hoja, en puntos. Cero si no
  /// entran a un tamaño que se lea: tienen que caber entre una mesa y la de
  /// abajo.
  static double tamApellido({
    required ArmadoSalon armado,
    required String hoja,
    required EstiloPlano estilo,
    required double escala,
    bool sillas = true,
  }) {
    final paso = PlanoPapel.pasoVertical(armado, hoja);
    final hueco = paso == null
        ? double.infinity
        : (paso - 2 * ocupa(armado, estilo, escala, sillas: sillas)) * escala;
    final radioPt = armado.radio * TemaPlano.de(estilo).escalaMesa * escala;
    // La letra sigue al tamaño de la mesa, pero una mesa chica con lugar alrededor
    // (un salón con el playón entero, a 3 m) igual lleva el apellido, con la letra
    // más chica que se lee. Si esto la dejara en cero, una familia separada no diría
    // de quién es: el pedido del 2-nov. Sin lugar a lo ancho no: saldría "GÓ…".
    final anchoPt = (PlanoPapel.pasoHorizontal(armado, hoja) ?? armado.radio * 3) *
        0.86 *
        escala;
    final segunLaMesa = radioPt * 0.52;
    final tam = [
      hueco * 0.8,
      anchoPt >= apellidoMinimoAnchoPt
          ? math.max(segunLaMesa, apellidoMinimoPt)
          : segunLaMesa,
      apellidoMaximoPt,
    ].reduce(math.min);
    return tam >= apellidoMinimoPt ? tam : 0;
  }

  /// La letra de los apellidos de una hoja y si se dibujan las sillas. Si con
  /// las sillas el apellido no entra entre una fila y la de abajo y sin ellas
  /// sí, la hoja va sin sillas: el apellido sirve más que las sillas
  /// (3-dic-2026, con el plano completo las mesas salen más chicas).
  static ({double tam, bool sillas}) letraYSillas({
    required ArmadoSalon armado,
    required String hoja,
    required EstiloPlano estilo,
    required double escala,
    required bool hayApellidos,
  }) {
    final conSillas = tamApellido(
      armado: armado,
      hoja: hoja,
      estilo: estilo,
      escala: escala,
    );
    if (conSillas > 0 || !hayApellidos) return (tam: conSillas, sillas: true);
    final sinSillas = tamApellido(
      armado: armado,
      hoja: hoja,
      estilo: estilo,
      escala: escala,
      sillas: false,
    );
    return sinSillas > 0
        ? (tam: sinSillas, sillas: false)
        : (tam: 0.0, sillas: true);
  }

  /// Lo que el apellido y la flecha de la última fila necesitan por debajo del aire
  /// que ya deja [PlanoPapel.marco], en unidades del plano. Si no se les hace lugar
  /// quedan afuera del recorte, y el número de la otra mesa no se puede perder.
  ///
  /// Va de a 5 unidades: la escala depende del recorte y esto de la escala, y con
  /// un valor exacto la cuenta podría no quedarse quieta.
  static double lugarDebajo({
    required ArmadoSalon armado,
    required EstiloPlano estilo,
    required double escala,
    required double tamApellido,
    required bool conFlecha,
    bool sillas = true,
  }) {
    if (tamApellido == 0 && !conFlecha) return 0;
    final radioPt = armado.radio * TemaPlano.de(estilo).escalaMesa * escala;
    final letraFlecha = tamApellido == 0
        ? math.max(apellidoMinimoPt, radioPt * 0.5)
        : tamApellido;
    final textoPt =
        tamApellido * 1.15 + (conFlecha ? letraFlecha * 1.15 : 0) + 1.5;
    final falta = PlanoPdf.ocupa(armado, estilo, escala, sillas: sillas) +
        textoPt / escala -
        armado.radio * PlanoPapel.aireEnRadios;
    return falta <= 0 ? 0 : (falta / 5).ceil() * 5.0;
  }

  static Future<Uint8List> construir({
    required String institucion,
    required PlanoDeLaFiesta plano,
    required EstiloPlano estilo,
    String? lineaSorteo,
    bool blancoYNegro = false,

    /// Las familias con adicional van marcadas: juntas con una línea, separadas
    /// con un aro punteado y el número de la otra mesa.
    bool familias = true,
    pw.Font? regular,
    pw.Font? negrita,

    /// La letra del estilo (la serif de Gala, la de Neón). Null: la de las
    /// planillas.
    pw.Font? letraPlano,
    DateTime? generada,

    /// La hoja vertical en vez de horizontal.
    bool vertical = false,
  }) async {
    final formato = formatoDe(vertical: vertical);
    final tema = PlanillaTema(blancoYNegro: blancoYNegro);
    final tinta = _Tinta(
      blancoYNegro,
      estilo: estilo,
      colores: plano.colores,
    );
    final theme = regular != null && negrita != null
        ? pw.ThemeData.withFont(base: regular, bold: negrita)
        : null;
    // Los números de Gala no van en su serif: sus cifras son de estilo antiguo
    // y un 1 se lee como una I ("101" parece "IOI"). En pantalla se le piden
    // las cifras alineadas a la letra; el PDF no sabe pedirlas.
    final letraNumeros = estilo == EstiloPlano.gala
        ? regular ?? pw.Font.helvetica()
        : letraPlano ?? negrita ?? pw.Font.helveticaBold();
    final letraApellidos = letraPlano ?? regular ?? pw.Font.helvetica();
    final letraEtiquetas = negrita ?? pw.Font.helveticaBold();

    final armado = plano.armado;
    final estado = plano.estado;
    final cuando = generada ?? ArTime.nowAr();
    final textoGenerada = 'Generado el ${_dos(cuando.day)}/${_dos(cuando.month)}/'
        '${cuando.year} · ${_dos(cuando.hour)}:${_dos(cuando.minute)}';
    final resumen = PlanoPapel.resumen(armado, estado);
    final divisiones = PlanoPapel.divisiones(estado);
    final marcas = familias ? plano.familias : null;
    final hojas = armado.hojas;
    // Las mesas reservadas para quien no es alumno (los profes, 6.5.0), con
    // quiénes se sientan: debajo de una mesa entra el nombre, no ocho personas,
    // así que la lista va al pie de su hoja.
    final reservas = <({int mesa, ReservaDeMesa reserva})>[
      for (final e in plano.config.libres.entries.toList()
        ..sort((a, b) => a.key.compareTo(b.key)))
        if (estado.info(e.key).nombreDeReservada != null)
          if (ReservaDeMesa.deMotivo(e.value.motivo) case final r?)
            (mesa: e.key, reserva: r),
    ];
    final ancho = formato.width - 2 * PlanillaTema.margen;

    // Lo que se dice del salón debajo del título: el título y el subtítulo del
    // plano, cuántas mesas, lo que mide el playón y, si no entra entero, hasta
    // dónde se ve.
    List<String> datosDelSalon(HojaPlano hoja, RectPlano? marco) {
      final titulo = plano.config.titulo?.trim() ?? '';
      final subtitulo = plano.config.subtitulo?.trim() ?? '';
      final alFondo =
          marco == null ? null : PlanoPapel.textoAlFondo(armado, hoja.id, marco);
      return [
        if (titulo.isNotEmpty) titulo,
        if (subtitulo.isNotEmpty) subtitulo,
        resumen.texto,
        ?_textoPlayon(armado, hoja, plano.medidas.playon.aproximado),
        ?alFondo,
      ];
    }

    String tituloDeLaHoja(HojaPlano hoja) =>
        hojas.length > 1 && hoja.titulo.trim().isNotEmpty
            ? 'Plano del salón · ${hoja.titulo}'
            : 'Plano del salón';
    final version = armado.nombre.trim().isEmpty ? 'Plano' : armado.nombre;
    String paginacion(int numero) =>
        hojas.length > 1 ? 'Plano · hoja $numero de ${hojas.length}' : 'Plano';

    pw.Widget encabezado(HojaPlano hoja, RectPlano? marco) {
      return tema.encabezado(
        titulo: tituloDeLaHoja(hoja),
        institucion: institucion,
        version: version,
        generada: textoGenerada,
        extra: lineaSorteo,
        control: datosDelSalon(hoja, marco).join(' · '),
      );
    }

    // El mismo encabezado, en la columna del costado de la hoja horizontal: lo
    // mismo, uno debajo del otro.
    pw.Widget encabezadoAlCostado(HojaPlano hoja, RectPlano? marco) {
      final suave =
          tema.estilo(size: PlanillaTema.secundario, color: tema.textoSuave);
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(height: 3, color: tema.acento),
          pw.SizedBox(height: 6),
          pw.Text(
            tituloDeLaHoja(hoja).toUpperCase(),
            style: tema.estilo(
              size: PlanillaTema.secundario,
              negrita: true,
              color: tema.acento,
              espaciado: 1.6,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(institucion, style: tema.estilo(size: 15, negrita: true)),
          pw.SizedBox(height: 5),
          pw.Text(
            version.toUpperCase(),
            style: tema.estilo(
              size: PlanillaTema.secundario,
              negrita: true,
              color: tema.textoSuave,
              espaciado: 1.2,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(textoGenerada, style: suave),
          if (lineaSorteo != null) ...[
            pw.SizedBox(height: 1),
            pw.Text(lineaSorteo, style: suave),
          ],
          pw.SizedBox(height: 4),
          for (final d in datosDelSalon(hoja, marco))
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1.5),
              child: pw.Text(
                d,
                style: tema.estilo(size: 8.5, color: tema.textoSuave),
              ),
            ),
          pw.SizedBox(height: 6),
          pw.Container(height: 0.6, color: tema.linea),
          pw.SizedBox(height: 8),
        ],
      );
    }

    final letraPie = tema.estilo(size: 7.5, color: tema.textoSuave);

    // La leyenda: las divisiones, las marcas y quiénes se sientan en cada
    // reservada. En el pie va en renglones que siguen; en la columna del
    // costado ([enColumna]), una cosa debajo de la otra, y el texto que no entra
    // baja de renglón.
    List<pw.Widget> leyenda(
      int numero, {
      required bool sinApellidos,
      bool enColumna = false,
    }) {
      pw.Widget item(pw.Widget simbolo, String texto) => enColumna
          ? pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: 14,
                  padding: const pw.EdgeInsets.only(top: 0.5),
                  child: simbolo,
                ),
                pw.SizedBox(width: 3),
                pw.Expanded(child: pw.Text(texto, style: letraPie)),
              ],
            )
          : pw.Row(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                simbolo,
                pw.SizedBox(width: 3),
                pw.Text(texto, style: letraPie),
              ],
            );
      pw.Widget mesa({
        bool llena = false,
        bool libre = false,
        bool fijada = false,
        bool pasto = false,
        bool conflicto = false,
        bool reservada = false,
        int sillasExtra = 0,
      }) =>
          pw.CustomPaint(
            size: const PdfPoint(13, 9),
            painter: (g, size) => _mesa(
              g,
              cx: size.x / 2,
              cy: size.y / 2,
              r: 3.4,
              escala: 0,
              estilo: EstiloPlano.arquitecto,
              tinta: tinta,
              llena: llena,
              division: null,
              conflicto: conflicto,
              libre: libre,
              reservada: reservada,
              fijada: fijada,
              pasto: pasto,
              sillasExtra: sillasExtra,
              conSillas: false,
              grosor: 0.6,
            ),
          );

      return [
        for (final d in divisiones)
          item(
            pw.Container(
              width: 7,
              height: 7,
              decoration: pw.BoxDecoration(
                color: tinta.relleno(d.indice),
                shape: pw.BoxShape.circle,
                border: pw.Border.all(
                  color: tinta.trazo(d.indice),
                  width: 0.6,
                ),
              ),
            ),
            d.texto,
          ),
        if (resumen.pasto > 0)
          item(mesa(pasto: true), 'Pasto: avisar a la familia'),
        // Las que no se usan y, aparte, las que son para alguien
        // que no es alumno (los profes): esas llevan su nombre.
        if (estado.mesas.any(
          (i) => i.libre && i.nombreDeReservada == null,
        ))
          item(mesa(libre: true), 'Libre: no se usa'),
        if (estado.mesas.any((i) => i.nombreDeReservada != null))
          item(
            mesa(libre: true, reservada: true),
            'Reservada: no es de un alumno',
          ),
        if (estado.mesas.any((i) => i.conCandado))
          item(mesa(fijada: true), 'Fijada antes del sorteo'),
        if (resumen.sillasExtra > 0)
          item(mesa(llena: true, sillasExtra: 1), 'Lleva sillas extra'),
        if (resumen.conflictos > 0)
          item(mesa(conflicto: true), 'Revisar: no cierra'),
        if (marcas?.hayJuntas ?? false)
          item(
            pw.Container(
              width: 13,
              height: 7,
              decoration: pw.BoxDecoration(
                borderRadius: pw.BorderRadius.circular(3.5),
                border: pw.Border.all(
                  color: _Tinta.negro,
                  width: 0.6,
                ),
              ),
            ),
            'Juntas',
          ),
        if (marcas?.haySeparadas ?? false)
          item(
            pw.CustomPaint(
              size: const PdfPoint(9, 9),
              painter: (g, size) {
                g
                  ..setStrokeColor(_Tinta.negro)
                  ..setLineWidth(0.6)
                  ..setLineDashPattern([1.2, 1])
                  ..drawEllipse(size.x / 2, size.y / 2, 3.6, 3.6)
                  ..strokePath()
                  ..setLineDashPattern();
              },
            ),
            'Separadas: al lado, la otra mesa',
          ),
        if (sinApellidos)
          pw.Text(
            'A este tamaño los apellidos no se leen: están en la '
            'planilla del sorteo.',
            style: letraPie,
          ),
        // Quiénes se sientan en cada reservada de esta hoja.
        for (final r in reservas)
          if (armado.mesa(r.mesa)?.hoja == hojas[numero - 1].id)
            pw.Text(
              'Mesa ${r.mesa} · ${r.reserva.para.toUpperCase()}'
              '${r.reserva.quienes.isEmpty ? '' : ': ${r.reserva.quienes.join(' · ')}'}',
              style: tema.estilo(size: 7.5, negrita: true),
            ),
      ];
    }

    // La regla en metros. Su lugar es fijo: así lo que ocupa no depende de la
    // escala, que a su vez depende de lo que ocupa.
    pw.Widget regla(double? escala, {bool alIzquierda = false}) {
      final r = escala == null
          ? null
          : MedirSalon.reglaPara(
              escala,
              armado.metrosPorUnidad,
              maxPx: _anchoRegla - 34,
            );
      return pw.SizedBox(
        width: _anchoRegla,
        height: _altoRegla,
        child: r == null
            ? null
            : pw.Row(
                mainAxisAlignment: alIzquierda
                    ? pw.MainAxisAlignment.start
                    : pw.MainAxisAlignment.end,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Container(
                    width: r.px,
                    height: 4,
                    margin: const pw.EdgeInsets.only(bottom: 1.5),
                    decoration: pw.BoxDecoration(
                      border: pw.Border(
                        left: pw.BorderSide(color: tema.texto, width: 0.9),
                        right: pw.BorderSide(color: tema.texto, width: 0.9),
                        bottom: pw.BorderSide(color: tema.texto, width: 0.9),
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 4),
                  pw.Text(
                    MedirSalon.metros(r.metros),
                    style: tema.estilo(size: 7.5, negrita: true),
                  ),
                ],
              ),
      );
    }

    // El pie, debajo del plano: la leyenda, la regla y la hoja.
    pw.Widget pie(int numero, {double? escala, required bool sinApellidos}) {
      return pw.Container(
        margin: const pw.EdgeInsets.only(top: 6),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Wrap(
                spacing: 10,
                runSpacing: 2,
                crossAxisAlignment: pw.WrapCrossAlignment.center,
                children: leyenda(numero, sinApellidos: sinApellidos),
              ),
            ),
            pw.SizedBox(width: 10),
            regla(escala),
            pw.SizedBox(width: 12),
            pw.Text(paginacion(numero), style: letraPie),
          ],
        ),
      );
    }

    // La columna del costado de la hoja horizontal: el encabezado, la leyenda
    // y, abajo de todo, la regla y la hoja. [paraMedir]: sin el espacio que
    // empuja la regla al fondo, para saber cuánto ocupa.
    pw.Widget columna(
      int numero,
      HojaPlano hoja, {
      required double? escala,
      required bool sinApellidos,
      required RectPlano? marco,
      bool paraMedir = false,
    }) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        mainAxisSize: paraMedir ? pw.MainAxisSize.min : pw.MainAxisSize.max,
        children: [
          encabezadoAlCostado(hoja, marco),
          for (final w in leyenda(
            numero,
            sinApellidos: sinApellidos,
            enColumna: true,
          ))
            pw.Padding(padding: const pw.EdgeInsets.only(bottom: 3), child: w),
          if (paraMedir) pw.SizedBox(height: 8) else pw.Spacer(),
          regla(escala, alIzquierda: true),
          pw.SizedBox(height: 3),
          pw.Text(paginacion(numero), style: letraPie),
        ],
      );
    }

    // El dibujo ocupa lo que dejan el encabezado y la leyenda, y su escala sale
    // de ese lugar. Pero lo que dice la leyenda ("los apellidos no se leen")
    // sale de la escala: se mide, se decide, y si lo decidido le cambia el
    // texto se vuelve a medir.
    //
    // [alCostado]: la hoja horizontal con el encabezado y la leyenda en una
    // columna a la derecha, y el plano a todo el alto. Null si esa columna no
    // entra a lo alto.
    final altoUtil = formato.height - 2 * PlanillaTema.margen;
    Future<_HojaPapel?> decidir(int i, {required bool alCostado}) async {
      final hoja = hojas[i];
      final hayApellidos = armado.mesasDeHoja(hoja.id).any((m) {
        final info = estado.info(m.numero);
        return info.principal && (info.ocupante ?? info.fijadaPara) != null;
      });
      RectPlano? marcoMedido;
      var avisa = false;
      var abajo = 0.0;
      final conFlecha = familias && plano.familias.haySeparadas;
      late _HojaPapel decidida;
      for (var vuelta = 0; vuelta < 4; vuelta++) {
        final double anchoDibujo;
        final double alto;
        if (alCostado) {
          final mide = await _medirAlto(
            theme,
            _anchoColumna,
            () => [
              columna(
                i + 1,
                hoja,
                escala: null,
                sinApellidos: avisa,
                marco: marcoMedido,
                paraMedir: true,
              ),
            ],
          );
          if (mide > altoUtil - 2) return null;
          anchoDibujo = ancho - _anchoColumna - _separacionColumna;
          alto = altoUtil - 2;
        } else {
          final ocupado = await _medirAlto(
            theme,
            ancho,
            () => [
              encabezado(hoja, marcoMedido),
              pie(i + 1, sinApellidos: avisa),
            ],
          );
          anchoDibujo = ancho;
          // Dos puntos de aire, para que un redondeo no mande el dibujo a la
          // hoja siguiente. Y un piso: con un encabezado desmedido el dibujo
          // sale chico, pero sale.
          alto = math.max(80.0, altoUtil - ocupado - 2);
        }
        final marco = PlanoPapel.marco(
          armado,
          hoja.id,
          proporcion: anchoDibujo / alto,
          abajo: abajo,
          entero: true,
        );
        final escala =
            math.min(anchoDibujo / marco.ancho, alto / marco.alto);
        final (:tam, :sillas) = letraYSillas(
          armado: armado,
          hoja: hoja.id,
          estilo: estilo,
          escala: escala,
          hayApellidos: hayApellidos,
        );
        decidida = _HojaPapel(
          hoja: hoja,
          marco: marco,
          escala: escala,
          tamApellido: tam,
          alto: alto,
          ancho: anchoDibujo,
          alCostado: alCostado,
          sillas: sillas,
          marcoDelEncabezado: marcoMedido,
          avisaSinApellidos: avisa,
        );
        final faltan = tam == 0 && hayApellidos;
        final debajo = lugarDebajo(
          armado: armado,
          estilo: estilo,
          escala: escala,
          tamApellido: tam,
          conFlecha: conFlecha,
          sillas: sillas,
        );
        if (marco == marcoMedido && faltan == avisa && debajo == abajo) break;
        marcoMedido = marco;
        avisa = faltan;
        abajo = debajo;
      }
      return decidida;
    }

    // Cada hoja "a su manera" (3-dic-2026, maqueta aprobada por el usuario): la
    // horizontal, con lo del encabezado y la leyenda al costado si así el plano
    // sale más grande (no quedan costados vacíos); un salón muy ancho y bajo, o
    // la hoja vertical, con el encabezado arriba y la leyenda debajo del plano.
    final decididas = <_HojaPapel>[];
    for (var i = 0; i < hojas.length; i++) {
      final arriba = (await decidir(i, alCostado: false))!;
      final costado = vertical ? null : await decidir(i, alCostado: true);
      decididas.add(
        costado != null && costado.escala >= arriba.escala ? costado : arriba,
      );
    }

    final doc = pw.Document(
      theme: theme,
      title: 'Plano del salón',
      author: 'Junior Eventos',
    );
    for (var i = 0; i < decididas.length; i++) {
      final h = decididas[i];
      final dibujo = _DibujoPlano(
        armado: armado,
        hoja: h,
        estado: estado,
        familias: marcas,
        estilo: estilo,
        tinta: tinta,
        bloques: plano.config.bloques,
        letraNumeros: letraNumeros,
        letraApellidos: letraApellidos,
        letraEtiquetas: letraEtiquetas,
      );
      if (h.alCostado) {
        doc.addPage(
          pw.MultiPage(
            pageFormat: formato,
            margin: const pw.EdgeInsets.all(PlanillaTema.margen),
            maxPages: 4,
            build: (_) => [
              pw.SizedBox(
                height: h.alto,
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(width: h.ancho, height: h.alto, child: dibujo),
                    pw.SizedBox(width: _separacionColumna),
                    pw.SizedBox(
                      width: _anchoColumna,
                      height: h.alto,
                      child: columna(
                        i + 1,
                        h.hoja,
                        escala: h.escala,
                        sinApellidos: h.avisaSinApellidos,
                        marco: h.marcoDelEncabezado,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      } else {
        doc.addPage(
          pw.MultiPage(
            pageFormat: formato,
            margin: const pw.EdgeInsets.all(PlanillaTema.margen),
            maxPages: 4,
            header: (_) => encabezado(h.hoja, h.marcoDelEncabezado),
            build: (_) => [
              // La leyenda va pegada debajo del plano: en la hoja vertical el
              // plano llena el ancho y abajo sobra lugar.
              pw.SizedBox(
                width: double.infinity,
                height: math.min(h.alto, h.marco.alto * h.escala + 1),
                child: dibujo,
              ),
              pie(
                i + 1,
                escala: h.escala,
                sinApellidos: h.avisaSinApellidos,
              ),
            ],
          ),
        );
      }
    }
    return doc.save();
  }

  /// Cuánto ocupan unos widgets apilados, en puntos: se arman en una página
  /// de alto libre, que el motor recorta al alto exacto del contenido.
  static Future<double> _medirAlto(
    pw.ThemeData? theme,
    double ancho,
    List<pw.Widget> Function() construir,
  ) async {
    final doc = pw.Document(theme: theme);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(ancho, double.infinity),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: construir(),
        ),
      ),
    );
    await doc.save();
    return doc.document.pdfPageList.pages.first.pageFormat.height;
  }

  /// "playón de 30 m de frente, 46 m de fondo y 39,8 m de costado". Solo si
  /// el salón se armó a medida en una hoja: es lo que se mide con la cinta.
  static String? _textoPlayon(
    ArmadoSalon armado,
    HojaPlano hoja,
    bool aproximado,
  ) {
    final borde = hoja.contorno;
    if (borde == null || armado.hojas.length != 1) return null;
    final acostados = <({double y, double largo})>[];
    final costados = <double>[];
    for (final (a, b) in borde.lados) {
      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final largo = armado.aMetros(math.sqrt(dx * dx + dy * dy));
      if (dx.abs() >= dy.abs()) {
        acostados.add((y: (a.y + b.y) / 2, largo: largo));
      } else {
        costados.add(largo);
      }
    }
    if (acostados.length != 2 || costados.isEmpty) return null;
    acostados.sort((a, b) => a.y.compareTo(b.y));
    final lados = costados.map(MedirSalon.metros).toSet().join(' y ');
    return 'playón de ${MedirSalon.metros(acostados.first.largo)} de frente, '
        '${MedirSalon.metros(acostados.last.largo)} de fondo y $lados de '
        'costado${aproximado ? ' (medidas aproximadas)' : ''}';
  }

  // ── Una mesa ────────────────────────────────────────────────────────────

  /// Dibuja una mesa con centro en ([cx], [cy]) y radio [r], en puntos. La usan
  /// el plano y la leyenda del pie, para que el símbolo sea el mismo.
  ///
  /// El color y el grosor se ponen siempre **antes** de trazar cada figura: en
  /// un PDF no se pueden cambiar a mitad de un trazo.
  static void _mesa(
    PdfGraphics g, {
    required double cx,
    required double cy,
    required double r,
    required double escala,
    required EstiloPlano estilo,
    required _Tinta tinta,
    required bool llena,
    required int? division,
    required bool conflicto,
    required bool libre,
    required bool fijada,
    required bool pasto,
    required int sillasExtra,
    required bool conSillas,
    double? grosor,

    /// Libre para alguien ("Profes"): punteada como una libre, sin la raya de
    /// "no se usa". El nombre lo escribe quien llama.
    bool reservada = false,
  }) {
    // Los trazos acompañan al tamaño de la mesa, sin pasarse.
    final k = grosor ?? (r / 12).clamp(0.55, 1.3);
    final trazo = llena ? tinta.trazo(division) : tinta.trazoVacia;

    if (conSillas) {
      void silla(double angulo) {
        final nx = math.cos(angulo), ny = math.sin(angulo);
        final px = cx + nx * (r + 9 * escala);
        final py = cy + ny * (r + 9 * escala);
        final a = 6 * escala, b = 3.5 * escala;
        g
          ..moveTo(px - ny * a - nx * b, py + nx * a - ny * b)
          ..lineTo(px + ny * a - nx * b, py - nx * a - ny * b)
          ..lineTo(px + ny * a + nx * b, py - nx * a + ny * b)
          ..lineTo(px - ny * a + nx * b, py + nx * a + ny * b)
          ..closePath();
      }

      g
        ..setFillColor(tinta.silla)
        ..setStrokeColor(tinta.sillaBorde)
        ..setLineWidth(0.3 * k);
      for (var i = 0; i < 8; i++) {
        silla(math.pi / 8 + i * math.pi / 4);
        g.fillAndStrokePath();
      }
      // Las de más, en los huecos de los costados, llenas.
      g.setFillColor(_Tinta.negro);
      for (var i = 0; i < sillasExtra.clamp(0, 2); i++) {
        silla(i == 0 ? 0 : math.pi);
        g.fillPath();
      }
    } else {
      // Sin las ocho sillas, las de más se marcan con un punto al costado.
      final rPunto = math.max(1.1, r * 0.17);
      for (var i = 0; i < sillasExtra.clamp(0, 2); i++) {
        final px = cx + (i == 0 ? 1 : -1) * (r + rPunto * 1.3);
        g
          ..setFillColor(_Tinta.blanco)
          ..drawEllipse(px, cy, rPunto * 1.35, rPunto * 1.35)
          ..fillPath()
          ..setFillColor(_Tinta.negro)
          ..drawEllipse(px, cy, rPunto, rPunto)
          ..fillPath();
      }
    }

    g
      ..setFillColor(llena ? tinta.relleno(division) : _Tinta.blanco)
      ..drawEllipse(cx, cy, r, r)
      ..fillPath();

    if (pasto) {
      // Rayada: se lee igual en blanco y negro.
      final paso = math.max(1.6, r * 0.34);
      g
        ..saveContext()
        ..drawEllipse(cx, cy, r, r)
        ..clipPath()
        ..setStrokeColor(tinta.pasto)
        ..setLineWidth(0.45 * k);
      for (var d = -2 * r; d <= 2 * r; d += paso) {
        g.drawLine(cx + d - r, cy - r, cx + d + r, cy + r);
      }
      g
        ..strokePath()
        ..restoreContext();
    }

    final ancho = conflicto
        ? 2.2 * k
        : switch (estilo) {
            EstiloPlano.gala => (llena ? 1.2 : 0.6) * k,
            EstiloPlano.arquitecto => (llena ? 0.9 : 0.6) * k,
            EstiloPlano.neon => (llena ? 1.9 : 0.8) * k,
          };
    g
      ..setStrokeColor(conflicto ? _Tinta.negro : trazo)
      ..setLineWidth(ancho);
    if (libre) g.setLineDashPattern([2.2 * k, 1.6 * k]);
    g
      ..drawEllipse(cx, cy, r, r)
      ..strokePath();
    if (libre) g.setLineDashPattern();

    // Gala: el anillo doble de las mesas con familia.
    if (estilo == EstiloPlano.gala && llena && !conflicto && r > 5) {
      g
        ..setLineWidth(0.4 * k)
        ..drawEllipse(cx, cy, r - 1.9 * k, r - 1.9 * k)
        ..strokePath();
    }

    if (libre && !reservada) {
      g
        ..setStrokeColor(tinta.trazoVacia)
        ..setLineWidth(0.8 * k)
        ..drawLine(cx - r * 0.62, cy - r * 0.62, cx + r * 0.62, cy + r * 0.62)
        ..strokePath();
    }

    if (fijada) {
      // El candado, a las once.
      final x = cx - r * 0.72, y = cy + r * 0.72;
      final a = math.max(1.5, r * 0.2);
      g
        ..setFillColor(_Tinta.blanco)
        ..drawEllipse(x, y, a * 1.75, a * 1.75)
        ..fillPath()
        ..setStrokeColor(_Tinta.negro)
        ..setLineWidth(a * 0.34)
        ..moveTo(x - a * 0.55, y)
        ..curveTo(x - a * 0.55, y + a * 1.35, x + a * 0.55, y + a * 1.35,
            x + a * 0.55, y)
        ..strokePath()
        ..setFillColor(_Tinta.negro)
        ..drawRect(x - a, y - a * 0.95, a * 2, a * 1.2)
        ..fillPath();
    }

    if (conflicto) {
      // Un signo de admiración, a la una.
      final x = cx + r * 0.72, y = cy + r * 0.72;
      final a = math.max(1.6, r * 0.24);
      g
        ..setFillColor(_Tinta.negro)
        ..drawEllipse(x, y, a * 1.5, a * 1.5)
        ..fillPath()
        ..setFillColor(_Tinta.blanco)
        ..drawRect(x - a * 0.2, y - a * 0.25, a * 0.4, a * 1.1)
        ..fillPath()
        ..drawRect(x - a * 0.2, y - a * 0.9, a * 0.4, a * 0.4)
        ..fillPath();
    }
  }
}

/// Texto que la letra puede escribir: lo que no tiene se cambia por "?". Sin
/// esto, un apellido con un signo raro frenaría el PDF entero.
String _seguro(PdfFont f, String texto) {
  final b = StringBuffer();
  for (final r in texto.runes) {
    b.writeCharCode(f.isRuneSupported(r) ? r : 0x3F);
  }
  return b.toString();
}

/// Una hoja del plano, dibujada. Ocupa todo el lugar que le dan y encuadra
/// adentro lo que decidió [_HojaPapel].
class _DibujoPlano extends pw.Widget {
  _DibujoPlano({
    required this.armado,
    required this.hoja,
    required this.estado,
    required this.familias,
    required this.estilo,
    required this.tinta,
    required this.bloques,
    required this.letraNumeros,
    required this.letraApellidos,
    required this.letraEtiquetas,
  });

  final ArmadoSalon armado;
  final _HojaPapel hoja;
  final EstadoPlano estado;
  final FamiliasEnElPlano? familias;
  final EstiloPlano estilo;
  final _Tinta tinta;
  final List<BloqueDivision> bloques;
  final pw.Font letraNumeros;
  final pw.Font letraApellidos;
  final pw.Font letraEtiquetas;

  @override
  void layout(
    pw.Context context,
    pw.BoxConstraints constraints, {
    bool parentUsesSize = false,
  }) {
    final ancho = constraints.hasBoundedWidth ? constraints.maxWidth : 800.0;
    final alto =
        constraints.hasBoundedHeight ? constraints.maxHeight : ancho / 1.6;
    box = PdfRect(0, 0, ancho, alto);
  }

  @override
  void paint(pw.Context context) {
    super.paint(context);
    final g = context.canvas;
    final caja = box!;
    final marco = hoja.marco;
    // La escala se vuelve a sacar del lugar real: si el dibujo recibiera
    // menos lugar del previsto, se achica en vez de recortarse.
    final s = math.min(caja.width / marco.ancho, caja.height / marco.alto);
    // Centrado a lo ancho y pegado arriba: una hoja con pocas filas no queda
    // flotando en el medio del papel.
    final ox = caja.left + (caja.width - marco.ancho * s) / 2 - marco.x * s;
    final oy = caja.top + marco.y * s;
    double px(double x) => ox + x * s;
    double py(double y) => oy - y * s;

    final fNumeros = letraNumeros.getFont(context);
    final fApellidos = letraApellidos.getFont(context);
    final fEtiquetas = letraEtiquetas.getFont(context);
    final tema = TemaPlano.de(estilo);
    final conSillas = PlanoPdf._conSillas(estilo, s, sillas: hoja.sillas);
    final r = armado.radio * tema.escalaMesa * s;
    final ocupa = PlanoPdf.ocupa(armado, estilo, s, sillas: hoja.sillas);
    final paso = PlanoPapel.pasoHorizontal(armado, hoja.hoja.id);
    var masRenglones = 1;
    // Entre el apellido de una mesa y el de la de al lado queda aire.
    final anchoApellido = (paso ?? armado.radio * 3) * 0.86;
    // Una sola medida de letra para toda la hoja: la que deja entrar un
    // apellido de nueve letras, sin pasar de la que entra a lo alto.
    final tamApellido = hoja.tamApellido == 0
        ? 0.0
        : math.max(
            hoja.tamApellido * 0.8,
            math.min(
              hoja.tamApellido,
              anchoApellido *
                  s /
                  fApellidos.stringMetrics('DOMINGUEZ').advanceWidth,
            ),
          );

    g
      ..saveContext()
      ..drawRect(px(marco.x), py(marco.abajo), marco.ancho * s, marco.alto * s)
      ..clipPath();

    // ── El hormigón ─────────────────────────────────────────────────────
    final borde = hoja.hoja.contorno;
    if (borde != null) {
      g
        ..setFillColor(tinta.hormigon)
        ..setStrokeColor(tinta.hormigonBorde)
        ..setLineWidth(0.9);
      for (final (i, p) in borde.puntos.indexed) {
        if (i == 0) {
          g.moveTo(px(p.x), py(p.y));
        } else {
          g.lineTo(px(p.x), py(p.y));
        }
      }
      g
        ..closePath()
        ..fillAndStrokePath();
    }

    // ── Sectores ────────────────────────────────────────────────────────
    final sectores = armado.sectoresDeHoja(hoja.hoja.id);
    bool esEscena(SectorPlano x) =>
        x.tipo == TipoSector.escenario || x.tipo == TipoSector.pasarela;
    for (final sec in sectores) {
      final c = sec.caja;
      final radio = math.min(
        (esEscena(sec) ? 6 : 14) * s,
        math.min(c.ancho, c.alto) * s / 2,
      );
      if (esEscena(sec)) {
        // Sin borde: el escenario y la pasarela quedan como una sola figura.
        g
          ..setFillColor(tinta.escenario)
          ..drawRRect(px(c.x), py(c.abajo), c.ancho * s, c.alto * s, radio, radio)
          ..fillPath();
      } else {
        g
          ..setFillColor(tinta.sector)
          ..setStrokeColor(tinta.sectorBorde)
          ..setLineWidth(0.5)
          ..drawRRect(px(c.x), py(c.abajo), c.ancho * s, c.alto * s, radio, radio)
          ..fillAndStrokePath();
      }
    }
    for (final sec in sectores) {
      _rotulo(g, fApellidos, sec, s, px, py,
          esEscena(sec) ? _Tinta.blanco : tinta.sectorTexto);
    }

    // ── Mesas ───────────────────────────────────────────────────────────
    final mesas = armado.mesasDeHoja(hoja.hoja.id);
    bool llevaApellido(int n) {
      final i = estado.info(n);
      return i.principal && (i.ocupante ?? i.fijadaPara) != null;
    }

    // Debajo de las mesas: la cápsula que une a cada familia. Sobre blanco, con
    // línea negra: se lee igual en color y en blanco y negro.
    final aire = (conSillas ? 14.0 : 5.0) * s;
    for (final tramo in familias?.capsulas ?? const <List<int>>[]) {
      final puntos = [
        for (final n in tramo) ?armado.mesa(n),
      ].where((m) => m.hoja == hoja.hoja.id).toList();
      if (puntos.length < 2) continue;
      void linea() {
        g.moveTo(px(puntos.first.x), py(puntos.first.y));
        for (final q in puntos.skip(1)) {
          g.lineTo(px(q.x), py(q.y));
        }
      }

      g
        ..saveContext()
        ..setLineCap(PdfLineCap.round)
        ..setLineJoin(PdfLineJoin.round)
        ..setStrokeColor(_Tinta.negro)
        ..setLineWidth(2 * (r + aire) + 1.2);
      linea();
      g
        ..strokePath()
        ..setStrokeColor(_Tinta.blanco)
        ..setLineWidth(2 * (r + aire));
      linea();
      g
        ..strokePath()
        ..restoreContext();
    }

    for (final m in mesas) {
      final info = estado.info(m.numero);
      final llena = info.estado == EstadoMesa.ocupada ||
          info.estado == EstadoMesa.fijada ||
          info.estado == EstadoMesa.conflicto;
      final cx = px(m.x), cy = py(m.y);
      PlanoPdf._mesa(
        g,
        cx: cx,
        cy: cy,
        r: r,
        escala: s,
        estilo: estilo,
        tinta: tinta,
        llena: llena,
        division: info.division,
        conflicto: info.estado == EstadoMesa.conflicto,
        libre: info.libre,
        reservada: info.nombreDeReservada != null,
        // Una fijada que ya se entregó es una mesa más (12-nov-2026), como en
        // la pantalla: la marca queda para la que todavía espera a su familia.
        fijada: info.conCandado,
        pasto: m.pasto,
        sillasExtra: info.sillasExtra,
        conSillas: conSillas,
      );

      // El número, lo más grande que entra.
      final texto = '${m.numero}';
      final ancho = fNumeros.stringMetrics(texto).advanceWidth;
      var tam = r;
      if (ancho * tam > r * 1.42) tam = r * 1.42 / ancho;
      final color = llena ? tinta.trazo(info.division) : tinta.numeroVacia;
      if (m.pasto) {
        // Sobre el rayado, un fondo blanco para que el número se lea.
        final w = ancho * tam + tam * 0.3, h = tam * 0.95;
        g
          ..setFillColor(_Tinta.blanco)
          ..drawRRect(cx - w / 2, cy - h / 2, w, h, tam * 0.2, tam * 0.2)
          ..fillPath();
      }
      _escribir(g, fNumeros, texto, tam, cx, cy, color, referencia: '0');

      final marca = familias?.marcas[m.numero];
      // El apellido de esta mesa: el de la principal o, en una familia separada, el
      // de cualquiera de sus mesas. A este tamaño puede no entrar ninguno.
      final conApellido = llevaApellido(m.numero);
      // Y la que se dejó libre para alguien ("Profes") lleva ese nombre.
      final apellidoDeLaMesa = tamApellido == 0
          ? null
          : conApellido
              ? (info.ocupante ?? info.fijadaPara!).apellido
              : info.nombreDeReservada?.toUpperCase() ??
                  marca?.apellidoQueFalta(yaLoLleva: false);
      // El apellido, en uno o en dos renglones (2-dic-2026, pedido del usuario: los
      // compuestos salían cortados, "BLANCO SANCH…"). Se arma antes que la flecha de
      // la otra mesa, que va debajo del último renglón.
      final franjaApellido = apellidoDeLaMesa == null
          ? null
          : PlanoPapel.franjaApellido(m, ocupa: ocupa, ancho: anchoApellido, alto: tamApellido / s);
      final apellido = franjaApellido == null
          ? null
          : _apellidoEnRenglones(
              fApellidos,
              _seguro(fApellidos, apellidoDeLaMesa!),
              tamApellido,
              franjaApellido.ancho * s,
              hasta: _renglonesQueEntran(
                franjaApellido,
                limite: _hastaDondeBaja(
                  m,
                  franjaApellido,
                  mesas: mesas,
                  sectores: sectores,
                  // La mesa de abajo con sus sillas, o la línea de "Juntas"
                  // que la rodea, que va un poco más afuera.
                  rodea: armado.radio * tema.escalaMesa + (conSillas ? 14 : 5),
                  fondo: marco.abajo,
                ),
                conFlecha: marca?.otra != null,
              ),
            );
      if (apellido != null) {
        masRenglones = math.max(masRenglones, apellido.renglones.length);
      }
      if (marca != null) {
        if (marca.separada) {
          g
            ..setStrokeColor(_Tinta.negro)
            ..setLineWidth(0.7)
            ..setLineDashPattern([2.2, 1.6])
            ..drawEllipse(cx, cy, r + aire, r + aire)
            ..strokePath()
            ..setLineDashPattern();
        }
        // La letra, a las siete: P la principal, A las demás.
        final a = math.max(1.9, r * 0.36);
        final lx = cx - r * 0.72, ly = cy - r * 0.72;
        g
          ..setFillColor(_Tinta.blanco)
          ..setStrokeColor(_Tinta.negro)
          ..setLineWidth(0.45)
          ..drawEllipse(lx, ly, a, a)
          ..fillAndStrokePath();
        _escribir(g, fEtiquetas, marca.principal ? 'P' : 'A', a * 1.3, lx, ly,
            _Tinta.negro,
            referencia: 'H');
        final otra = marca.otra;
        if (otra != null) {
          final franja = PlanoPapel.franjaApellido(
            m,
            ocupa: ocupa,
            ancho: anchoApellido,
            alto: (tamApellido == 0 ? r * 0.5 : tamApellido) / s,
          );
          final debajo = apellidoDeLaMesa != null;
          // Sin la flecha en esta letra, se dice en palabras.
          final texto = fEtiquetas.isRuneSupported(0x2192)
              ? '\u2192 $otra'
              : 'a la $otra';
          _escribir(
            g,
            fEtiquetas,
            texto,
            math.max(4.3, tamApellido == 0 ? r * 0.5 : tamApellido * 0.9),
            cx,
            py(franja.centroY +
                (debajo ? franja.alto * 1.15 * (apellido?.renglones.length ?? 1) : 0)),
            _Tinta.negro,
            referencia: 'H',
          );
        }
      }

      if (apellido != null && franjaApellido != null) {
        for (var k = 0; k < apellido.renglones.length; k++) {
          final renglon = apellido.renglones[k];
          // Sin salirse de lo que se ve.
          final mitad = fApellidos.stringMetrics(renglon).advanceWidth * apellido.tam / 2;
          final desde = px(marco.x) + mitad + 1;
          final hasta = math.max(desde, px(marco.derecha) - mitad - 1);
          _escribir(
            g,
            fApellidos,
            renglon,
            apellido.tam,
            cx.clamp(desde, hasta).toDouble(),
            py(franjaApellido.centroY + franjaApellido.alto * 1.15 * k),
            tinta.apellido,
            referencia: 'H',
          );
        }
      }
    }

    // ── El nombre de cada división, sobre su bloque ─────────────────────
    final tamEtiqueta = math.max(5.5, math.min(7.5, r * 0.55));
    final etiquetas = PlanoPapel.etiquetas(
      armado: armado,
      hoja: hoja.hoja.id,
      estado: estado,
      bloques: bloques,
      marco: marco,
      ocupa: ocupa,
      // Puede tapar la punta de una silla, no la mesa.
      despeje: armado.radio * tema.escalaMesa + 4,
      alto: tamEtiqueta * 1.35 / s,
      ancho: (t) =>
          (fEtiquetas.stringMetrics(_seguro(fEtiquetas, t)).advanceWidth *
                  tamEtiqueta +
              tamEtiqueta * 1.1) /
          s,
      // El nombre de la división no va donde ya hay un apellido o una flecha.
      llevaApellido: (n) =>
          llevaApellido(n) || (familias?.marcas[n]?.separada ?? false),
      anchoApellido: anchoApellido,
      // Con apellidos en dos o tres renglones, el nombre de la división no los
      // pisa.
      altoApellido:
          tamApellido / s * (masRenglones == 1 ? 1 : 1.15 * masRenglones),
    );
    for (final e in etiquetas) {
      final c = e.caja;
      final radio = c.alto * s / 2;
      g
        ..setFillColor(_Tinta.negro)
        ..setStrokeColor(_Tinta.blanco)
        ..setLineWidth(0.8)
        ..drawRRect(px(c.x), py(c.abajo), c.ancho * s, c.alto * s, radio, radio)
        ..fillAndStrokePath();
      _escribir(g, fEtiquetas, _seguro(fEtiquetas, e.texto), tamEtiqueta,
          px(c.centroX), py(c.centroY), _Tinta.blanco,
          referencia: 'H');
    }

    // ── Lo que mide cada lado, si el hormigón entra entero ──────────────
    if (borde != null) _cotas(g, fEtiquetas, borde, marco, sectores, s, px, py);

    g.restoreContext();

    // El borde de lo que se ve.
    g
      ..setStrokeColor(tinta.marco)
      ..setLineWidth(0.4)
      ..drawRect(px(marco.x), py(marco.abajo), marco.ancho * s, marco.alto * s)
      ..strokePath();
  }

  /// Escribe [texto] centrado en ([cx], [cy]). [referencia] es con qué se
  /// centra a lo alto ("0" para números, "H" para mayúsculas): así todos los
  /// renglones quedan a la misma altura, tengan tilde o no.
  void _escribir(
    PdfGraphics g,
    PdfFont f,
    String texto,
    double tam,
    double cx,
    double cy,
    PdfColor color, {
    required String referencia,
    double espaciado = 0,
  }) {
    if (texto.isEmpty || tam <= 0) return;
    final m = f.stringMetrics(texto);
    final ref = f.stringMetrics(referencia);
    final ancho = m.advanceWidth * tam + espaciado * (texto.runes.length - 1);
    g
      ..setFillColor(color)
      ..drawString(
        f,
        tam,
        texto,
        cx - ancho / 2,
        cy - (ref.top + ref.bottom) / 2 * tam,
        // Siempre, también el cero: en un PDF el espaciado queda puesto hasta que
        // alguien lo cambie. Con null, lo que venía después del nombre de un sector
        // salía más ancho de lo medido, y corrido de su mesa.
        charSpace: espaciado,
      );
  }

  /// **El apellido de una mesa, en uno, dos o tres renglones** (2 y 3-dic-2026,
  /// pedido del usuario: los compuestos salían cortados, "BLANCO SANCH…"). Si no
  /// entra, primero se achica (hasta el 85 %); si así tampoco y es de más de una
  /// palabra y hay lugar debajo ([hasta] renglones), va en dos renglones (o en
  /// tres) partido donde quedan más parejos, con la letra que entre hasta el 70 %
  /// (nunca menos de la que se lee); si no, en un renglón con esa letra. Solo se
  /// corta con "…" lo que ni así entra.
  ({List<String> renglones, double tam}) _apellidoEnRenglones(
    PdfFont f,
    String texto,
    double tam,
    double maximo, {
    required int hasta,
  }) {
    // Los anchos de [f] son con letra de 1 punto: la letra con que un texto
    // entra en [maximo] es maximo / ancho. (Multiplicarla otra vez por [tam]
    // daba letras enormes y encimadas: "GM…" en vez de "GOMEZ FURTADO", en la
    // muestra de la Técnica del 2-dic.)
    double ancho(String t) => f.stringMetrics(t).advanceWidth;
    bool entra(String t, double letra) => ancho(t) * letra <= maximo + 0.01;
    if (entra(texto, tam)) return (renglones: [texto], tam: tam);
    // Primero, un poco más chico en un renglón.
    final achicado = math.max(tam * 0.85, maximo / ancho(texto));
    if (entra(texto, achicado)) return (renglones: [texto], tam: achicado);
    // Lo más chico que se le permite a un apellido que no entra (3-dic-2026: "se
    // nota todo cortado"): hasta el 70 % de la letra de la hoja, sin bajar de la
    // que se lee impresa.
    final piso = math.min(tam, math.max(PlanoPdf.apellidoMinimoPt, tam * 0.7));
    double letraPara(double unidad) =>
        math.min(tam, math.max(piso, maximo / unidad));
    final palabras = texto.split(' ').where((p) => p.isNotEmpty).toList();
    // El texto partido en [n] renglones donde quedan más parejos, y el ancho
    // del más largo.
    (List<String>, double)? partir(int n) {
      if (n > hasta || palabras.length < n) return null;
      List<String>? mejor;
      var mejorAncho = double.infinity;
      void probar(List<String> r) {
        final w = r.map(ancho).reduce(math.max);
        if (w < mejorAncho) {
          mejorAncho = w;
          mejor = r;
        }
      }
      for (var i = 1; i < palabras.length; i++) {
        if (n == 2) {
          probar([
            palabras.take(i).join(' '),
            palabras.skip(i).join(' '),
          ]);
          continue;
        }
        for (var j = i + 1; j < palabras.length; j++) {
          probar([
            palabras.take(i).join(' '),
            palabras.sublist(i, j).join(' '),
            palabras.skip(j).join(' '),
          ]);
        }
      }
      final m = mejor;
      return m == null ? null : (m, mejorAncho);
    }

    final enDos = partir(2), enTres = partir(3);
    // En dos renglones y, si no, en tres, con la letra que entre.
    for (final p in [?enDos, ?enTres]) {
      final t = letraPara(p.$2);
      if (p.$2 * t <= maximo + 0.01) return (renglones: p.$1, tam: t);
    }
    // En un renglón, más chico.
    final t1 = letraPara(ancho(texto));
    if (entra(texto, t1)) return (renglones: [texto], tam: t1);
    // Ni así entra entero: se corta con "…", en los renglones que haya.
    final p = enTres ?? enDos;
    if (p != null) {
      final t = letraPara(p.$2);
      return (
        renglones: [for (final r in p.$1) _recortar(f, r, t, maximo)],
        tam: t,
      );
    }
    return (renglones: [_recortar(f, texto, t1, maximo)], tam: t1);
  }

  /// Hasta dónde puede bajar el apellido de la mesa [m], en unidades del plano:
  /// hasta lo que de verdad hay debajo, a lo ancho de su franja (la mesa de
  /// abajo con lo que la [rodea], o un sector), y si no hay nada, hasta el borde
  /// de lo que se ve. (3-dic-2026: medido contra una fila supuesta, un apellido
  /// de la última fila se cortaba con "…" teniendo lugar, y uno de dos renglones
  /// pisaba la línea de "Juntas" de la fila de abajo.)
  static double _hastaDondeBaja(
    MesaPlano m,
    RectPlano franja, {
    required List<MesaPlano> mesas,
    required List<SectorPlano> sectores,
    required double rodea,
    required double fondo,
  }) {
    var limite = fondo;
    for (final o in mesas) {
      if (o.y <= m.y + 1) continue;
      if (o.x + rodea < franja.x || o.x - rodea > franja.derecha) continue;
      limite = math.min(limite, o.y - rodea);
    }
    for (final sec in sectores) {
      final c = sec.caja;
      if (c.y <= m.y) continue;
      if (c.derecha < franja.x || c.x > franja.derecha) continue;
      limite = math.min(limite, c.y - 2);
    }
    return limite;
  }

  /// Cuántos renglones del apellido (1 a 3) entran debajo de la mesa, con la
  /// flecha a la otra mesa si la lleva, sin pasar del [limite].
  static int _renglonesQueEntran(
    RectPlano franja, {
    required double limite,
    required bool conFlecha,
  }) {
    final renglon = franja.alto * 1.15;
    for (var n = 3; n >= 2; n--) {
      final hasta = franja.centroY +
          renglon * (n - 1 + (conFlecha ? 1 : 0)) +
          franja.alto / 2;
      if (hasta <= limite) return n;
    }
    return 1;
  }

  /// Corta [texto] con "…" hasta que entre en [maximo] puntos.
  String _recortar(PdfFont f, String texto, double tam, double maximo) {
    if (f.stringMetrics(texto).advanceWidth * tam <= maximo) return texto;
    final puntos = f.isRuneSupported(0x2026) ? '…' : '.';
    final runas = texto.runes.toList();
    while (runas.length > 1) {
      runas.removeLast();
      final corto = '${String.fromCharCodes(runas).trimRight()}$puntos';
      if (f.stringMetrics(corto).advanceWidth * tam <= maximo) return corto;
    }
    return String.fromCharCodes(runas);
  }

  void _rotulo(
    PdfGraphics g,
    PdfFont f,
    SectorPlano sec,
    double s,
    double Function(double) px,
    double Function(double) py,
    PdfColor color,
  ) {
    if (sec.texto.trim().isEmpty) return;
    final texto = _seguro(
      f,
      estilo == EstiloPlano.neon ? sec.texto : sec.texto.toUpperCase(),
    );
    final alto = (sec.vertical ? sec.caja.ancho : sec.caja.alto) * s;
    final largo = (sec.vertical ? sec.caja.alto : sec.caja.ancho) * s;
    var tam = math.min(11.0, alto * 0.5);
    final letras = texto.runes.length;
    double anchoCon(double t) =>
        f.stringMetrics(texto).advanceWidth * t + t * 0.1 * (letras - 1);
    final entra = largo * 0.9;
    if (anchoCon(tam) > entra) tam *= entra / anchoCon(tam);
    if (tam < 3.2) return;
    final cx = px(sec.caja.centroX), cy = py(sec.caja.centroY);
    if (!sec.vertical) {
      _escribir(g, f, texto, tam, cx, cy, color,
          referencia: 'H', espaciado: tam * 0.1);
      return;
    }
    g
      ..saveContext()
      ..setTransform(
        Matrix4.identity()
          ..translateByDouble(cx, cy, 0, 1)
          ..rotateZ(math.pi / 2),
      );
    _escribir(g, f, texto, tam, 0, 0, color,
        referencia: 'H', espaciado: tam * 0.1);
    g.restoreContext();
  }

  /// El largo de cada lado del hormigón, del lado de afuera. Un lado que el
  /// recorte corta, o cuyo número no entra en lo que se ve, no lleva nada: lo
  /// dice el encabezado.
  void _cotas(
    PdfGraphics g,
    PdfFont f,
    ContornoPlano borde,
    RectPlano marco,
    List<SectorPlano> sectores,
    double s,
    double Function(double) px,
    double Function(double) py,
  ) {
    const tam = 7.0;
    final altoU = tam / s;
    var cx = 0.0, cy = 0.0;
    for (final p in borde.puntos) {
      cx += p.x / borde.puntos.length;
      cy += p.y / borde.puntos.length;
    }
    bool adentro(({double x, double y}) p) =>
        p.x >= marco.x - 0.5 &&
        p.x <= marco.derecha + 0.5 &&
        p.y >= marco.y - 0.5 &&
        p.y <= marco.abajo + 0.5;
    for (final (a, b) in borde.lados) {
      final dx = b.x - a.x, dy = b.y - a.y;
      final largo = math.sqrt(dx * dx + dy * dy);
      if (largo < 1 || !adentro(a) || !adentro(b)) continue;
      var nx = -dy / largo, ny = dx / largo;
      final mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2;
      // La normal que se aleja del centro.
      if ((mx - cx) * nx + (my - cy) * ny < 0) {
        nx = -nx;
        ny = -ny;
      }
      final texto = MedirSalon.metros(armado.aMetros(largo));
      final ancho = f.stringMetrics(texto).advanceWidth * tam / s;
      final x = mx + nx * (altoU * 0.9 + ancho / 2 * nx.abs());
      var y = my + ny * altoU * 0.9;
      // Si cae sobre un sector (el escenario está pegado al frente, el Ingreso
      // al fondo), va del otro lado del sector; si ahí cae sobre otro, del otro
      // lado de ese. Se mira todo el texto, no solo su medio: el "46 m" del
      // fondo se encimaba con el INGRESO (3-dic-2026, con el plano completo).
      bool pisa(RectPlano c) =>
          x + ancho / 2 > c.x - 4 &&
          x - ancho / 2 < c.derecha + 4 &&
          y + altoU / 2 > c.y - 4 &&
          y - altoU / 2 < c.abajo + 4;
      var libre = false;
      for (var vuelta = 0; vuelta <= sectores.length; vuelta++) {
        final choca = [
          for (final sec in sectores)
            if (pisa(sec.caja)) sec.caja,
        ];
        if (choca.isEmpty) {
          libre = true;
          break;
        }
        if (ny < -0.9) {
          y = choca.map((c) => c.y).reduce(math.min) - 4 - altoU * 0.55;
        } else if (ny > 0.9) {
          y = choca.map((c) => c.abajo).reduce(math.max) + 4 + altoU * 0.55;
        } else {
          break;
        }
      }
      if (!libre) continue;
      if (x - ancho / 2 < marco.x ||
          x + ancho / 2 > marco.derecha ||
          y - altoU / 2 < marco.y ||
          y + altoU / 2 > marco.abajo) {
        continue;
      }
      _escribir(g, f, texto, tam, px(x), py(y), tinta.sectorTexto,
          referencia: '0');
    }
  }
}
