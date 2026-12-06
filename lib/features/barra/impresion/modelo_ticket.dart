import 'package:image/image.dart' as img;

import '../../../core/utils/ar_time.dart';
import '../cuentas/cierre_de_barra.dart';
import '../cuentas/numero_de_ticket.dart';
import '../cuentas/pesos.dart';
import '../cuentas/vales_de_barra.dart';
import '../datos/barra_repositorio.dart';
import 'ticket_esc_pos.dart';

/// Qué dice cada papel de la barra, renglón por renglón, sin saber cómo se imprime: la
/// misma lista va a la impresora (`TicketEscPos`) y al PDF del ticket.
abstract final class ModeloTicket {
  /// "04/12/2026 - 23:41", en hora de Argentina, la del equipo no importa.
  static String fechaYHora(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    final ar = ArTime.toAr(dt);
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(ar.day)}/${dos(ar.month)}/${ar.year} - ${dos(ar.hour)}:${dos(ar.minute)}';
  }

  static const _dias = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  /// "Vie 04/12/2026 - 23:41": con el día, para que un vale de otra noche se note.
  ///
  /// **Lo impreso dice la fecha y la hora reales** (regla del usuario, 26-nov-2026): el
  /// vale de la 01:30 de la fiesta del viernes dice "Sáb 05/12/2026 - 01:30". La caja sigue
  /// siendo de la noche en que se abrió (`DiaDeOperacion.deLaCaja`): LAS CAJAS, el cierre y
  /// el stock la cuentan en el 04/12.
  static String diaFechaYHora(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    return '${_dias[ArTime.toAr(dt).weekday - 1]} ${fechaYHora(iso)}';
  }

  /// El papel de IMPRIMIR UNA PRUEBA (6.4.0): para ver que la impresora anda **sin
  /// cargar una venta que nadie compró**. Sin logo (ahorra papel). Dice cuál es (su
  /// nombre en grande y el final de su id, el de la etiqueta), los acentos y una regla
  /// de 32 cifras, que entra justa en un renglón. No es una venta: no se anota.
  static List<LineaTicket> dePrueba({
    required String nombre,
    required String id,
    required DateTime ahora,
  }) =>
      [
        const TextoTicket('PRUEBA DE IMPRESORA', negrita: true),
        if (nombre.trim().isNotEmpty)
          for (final r in partirPorPalabras(nombre.trim().toUpperCase(), letrasPorRenglon ~/ 2))
            GrandeTicket(r),
        // Sin "…" ni "·": la tabla 850 de la impresora no los tiene.
        TextoTicket('TP-POS58 - ${finDelId(id).replaceFirst('…', '...')}'),
        TextoTicket(diaFechaYHora(ahora.toUtc().toIso8601String())),
        const SeparadorTicket(),
        const TextoTicket(lineaDeAcentos),
        const TextoTicket(reglaDe32, centrado: false),
        const SeparadorTicket(),
        const TextoTicket('Si leés esto, la impresora anda.'),
        const TextoTicket('No es una venta: no cuenta en'),
        const TextoTicket('ninguna caja.'),
      ];

  static String _caja(CajaBarra caja) {
    final nombre = caja.operadorNombre;
    return nombre == null ? 'Caja ${caja.numeroCaja}' : 'Caja ${caja.numeroCaja} - $nombre';
  }

  /// Un texto centrado partido por palabras: un nombre de fiesta largo no se corta
  /// en el medio de una palabra.
  static List<LineaTicket> _centrado(String texto, {bool negrita = false}) => [
        for (final r in partirPorPalabras(texto, letrasPorRenglon))
          TextoTicket(r, negrita: negrita),
      ];

  static List<LineaTicket> _encabezado({
    required String fiesta,
    required CajaBarra caja,
    required String momento,
    img.Image? logo,
    String? titulo,
  }) =>
      [
        if (logo != null) LogoTicket(logo),
        const TituloTicket('JUNIOR EVENTOS'),
        TextoTicket(titulo ?? 'BARRA', negrita: true),
        ..._centrado(fiesta),
        TextoTicket(momento),
        ..._centrado(_caja(caja)),
      ];

  /// El ticket de una venta. Con [anulacion], dice que está anulada arriba y abajo, y
  /// no da las gracias.
  static List<LineaTicket> deVenta(
    VentaBarra venta, {
    required CajaBarra caja,
    required String fiesta,
    AnulacionBarra? anulacion,
    img.Image? logo,
  }) {
    final anulada = anulacion != null;
    final hayEfectivo = centavos(venta.efectivo) > 0;
    final hayTransferencia = centavos(venta.transferencia) > 0;
    return [
      ..._encabezado(
        fiesta: fiesta,
        caja: caja,
        momento: fechaYHora(venta.createdAt),
        logo: logo,
      ),
      if (anulada) const TextoTicket('*** ANULADA ***', negrita: true),
      const SeparadorTicket(),
      for (final r in venta.renglones)
        RenglonTicket('${r.cantidad} x ${r.nombre}', pesos(r.subtotal)),
      const SeparadorTicket(),
      RenglonTicket('TOTAL', pesos(venta.total), negrita: true),
      if (centavos(venta.recargo) > 0) ...[
        RenglonTicket('Recargo transf.', pesos(venta.recargo)),
        RenglonTicket('COBRADO', pesos(venta.cobrado), negrita: true),
      ],
      if (hayEfectivo || !hayTransferencia)
        RenglonTicket('Efectivo', pesos(venta.efectivo)),
      if (hayTransferencia) RenglonTicket('Transferencia', pesos(venta.transferencia)),
      if (venta.recibe != null && hayEfectivo) ...[
        RenglonTicket('Recibe', pesos(venta.recibe!)),
        RenglonTicket('Vuelto', pesos(venta.vuelto)),
      ],
      const SeparadorTicket(),
      // Sin QR (7-nov): ninguna pantalla lo lee y son 3 cm de papel. El número alcanza
      // para buscar la venta.
      TextoTicket(
        NumeroDeTicket.texto(numeroCaja: caja.numeroCaja, numero: venta.numero),
        negrita: true,
      ),
      if (anulada) ...[
        const TextoTicket('*** ANULADA ***', negrita: true),
        ..._centrado('Motivo: ${anulacion.motivoParaMostrar}'),
        if (!anulacion.valeVolvio) ..._centrado('El vale no volvió'),
        ..._centrado('${fechaYHora(anulacion.createdAt)}'
            '${anulacion.hechoPor == null ? '' : ' - ${anulacion.hechoPor}'}'),
      ] else
        const TextoTicket('¡Gracias, salud!'),
    ];
  }

  /// Un vale: lo que el barman entrega y se queda. Sin logo, sin precios y sin QR, y con
  /// todo lo que hace falta para reclamarlo: la fiesta, el día y la hora, la caja con su
  /// cajera y el número de la venta. Lo que se entrega va en letras dobles. Una
  /// [copia] lo dice en grande arriba y abajo, con quién, cuándo y por qué.
  static List<LineaTicket> deVale(
    Vale vale, {
    required VentaBarra venta,
    required CajaBarra caja,
    required String fiesta,
    CopiaDeVale? copia,
    String? consumoDe,
  }) {
    // "Caja 2 · Marta · N° 0017-3": la cajera en el medio, y el orden del vale en la
    // venta si no es el único.
    final numero = [
      'Caja ${caja.numeroCaja}',
      if (caja.operadorNombre != null) caja.operadorNombre!,
      'N° ${venta.numero.toString().padLeft(4, '0')}${vale.numero == null ? '' : '-${vale.numero}'}',
    ].join(' · ');
    return [
      if (copia != null) const GrandeTicket('*** COPIA ***'),
      ..._centrado(fiesta.toUpperCase(), negrita: true),
      TextoTicket(diaFechaYHora(venta.createdAt)),
      ..._centrado(numero),
      // El consumo personal (6-dic-2026): el barman ve que no es de un cliente.
      if (consumoDe != null) ...[
        const GrandeTicket('CONSUMO'),
        GrandeTicket(consumoDe.toUpperCase()),
      ],
      if (vale.porSeparado) ...[
        GrandeTicket('VALE POR ${vale.bebidas.single.cantidad}'),
        GrandeTicket(vale.bebidas.single.nombre.toUpperCase()),
      ] else
        for (final b in vale.bebidas) GrandeTicket('${b.cantidad} ${b.nombre.toUpperCase()}'),
      if (copia != null) ...[
        ..._centrado('Copia ${copia.numero}'
            '${copia.hechoPor == null ? '' : ' - ${copia.hechoPor}'}'),
        TextoTicket(fechaYHora(copia.createdAt)),
        ..._centrado('Motivo: ${copia.motivo}'),
        const TextoTicket('Se entrega solo con el jefe'),
        const GrandeTicket('*** COPIA ***'),
      ] else if (vale.esDeSilla) ...[
        // La silla no la entrega el barman: la familia lleva el vale a la
        // recepcionista, que la suma y se queda el papel (decisión del 6-nov).
        // La suelta (6.5.0) no va a una mesa: el papel lo dice.
        if (vale.esDeSillaSuelta)
          ..._centrado('Silla suelta: no va a la mesa', negrita: true),
        ..._centrado('Llevá este vale a la recepcionista', negrita: true),
        ..._centrado('Ella suma la silla y se queda el vale'),
      ] else ...[
        const TextoTicket('Vale solo hoy · una sola vez'),
        const TextoTicket('El barman se queda el vale'),
      ],
    ];
  }

  /// "23:41", en hora de Argentina.
  static String _hora(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    final ar = ArTime.toAr(dt);
    return '${ar.hour.toString().padLeft(2, '0')}:${ar.minute.toString().padLeft(2, '0')}';
  }

  static String _medioCorto(MedioBarra m) => switch (m) {
        MedioBarra.efectivo => 'efect.',
        MedioBarra.transferencia => 'transf.',
        MedioBarra.mixto => 'mixto',
        MedioBarra.otro => 'otro',
      };

  /// La lista de precios de una fiesta, para pegar en la barra: por categoría, en el
  /// orden de PRECIOS, y al final el recargo por transferencia si hay. Sin logo ni
  /// fotos (en 58 mm no entran, y se ahorra papel).
  static List<LineaTicket> deListaDePrecios({
    required String fiesta,
    String? fecha,
    required List<({String nombre, String categoria, double precio})> productos,
    double recargoPct = 0,
  }) {
    final categorias = <String>[];
    for (final p in productos) {
      final c = p.categoria.trim();
      if (!categorias.contains(c)) categorias.add(c);
    }
    return [
      const TituloTicket('LISTA DE PRECIOS'),
      ..._centrado(fiesta, negrita: true),
      if (fecha != null && fecha.trim().isNotEmpty) TextoTicket(fecha),
      for (final c in categorias) ...[
        const SeparadorTicket(),
        if (c.isNotEmpty) TextoTicket(c.toUpperCase(), negrita: true, centrado: false),
        for (final p in productos)
          if (p.categoria.trim() == c) RenglonTicket(p.nombre, pesos(p.precio)),
      ],
      if (productos.isEmpty) ...[
        const SeparadorTicket(),
        const TextoTicket('Sin precios cargados'),
      ],
      if (recargoPct > 0) ...[
        const SeparadorTicket(),
        ..._centrado('Pagando por transferencia: + ${_porcentaje(recargoPct)} %'),
      ],
    ];
  }

  static String _porcentaje(double pct) =>
      pct == pct.roundToDouble() ? pct.toInt().toString() : pct.toString().replaceAll('.', ',');

  /// Lo vendido en un renglón por categoría. Si nada tiene categoría, un solo renglón
  /// con las unidades: "Otros" solo no dice nada.
  static List<LineaTicket> _porCategoria(CierreDeBarra cuentas) {
    final grupos = cuentas.porCategoria;
    final sinNinguna =
        grupos.length == 1 && grupos.single.nombre == VendidoDeCategoria.sinCategoria;
    if (grupos.isEmpty || sinNinguna) {
      return [RenglonTicket('Unidades vendidas', '${cuentas.unidades}')];
    }
    return [
      for (final g in grupos) RenglonTicket('${g.unidades} x ${g.nombre}', pesos(g.plata)),
    ];
  }

  /// LO VENDIDO DE LA FIESTA (11-nov-2026): **todas las cajas de una noche juntas**, por
  /// categoría y, sin [corto], con cada bebida debajo. [cuentas] sale de
  /// `CierreDeBarra.deLaFiesta`. No es el cierre de ninguna caja: no lleva lo contado ni
  /// la diferencia. Con [dia] dice de qué noche son ("Las 3 cajas del 4/12", 25-nov-2026).
  static List<LineaTicket> deLoVendido(
    CierreDeBarra cuentas, {
    required String fiesta,
    required int cajas,
    required DateTime ahora,
    bool corto = false,
    DiaDeOperacion? dia,
  }) =>
      [
        const TituloTicket('JUNIOR EVENTOS'),
        const TextoTicket('LO VENDIDO - BARRA', negrita: true),
        ..._centrado(fiesta),
        TextoTicket(dia == null
            ? (cajas == 1 ? 'La caja de la fiesta' : 'Las $cajas cajas juntas')
            : (cajas == 1 ? 'La caja del ${dia.diaYMes}' : 'Las $cajas cajas del ${dia.diaYMes}')),
        TextoTicket(fechaYHora(ahora.toUtc().toIso8601String())),
        const SeparadorTicket(),
        if (cuentas.porProducto.isEmpty) const TextoTicket('Sin ventas'),
        if (corto)
          ...(cuentas.porProducto.isEmpty ? const <LineaTicket>[] : _porCategoria(cuentas))
        else
          for (final g in cuentas.porCategoria) ...[
            RenglonTicket('${g.unidades} x ${g.nombre.toUpperCase()}', pesos(g.plata), negrita: true),
            // Sin sangría: el renglón de 32 la pierde. La categoría va en negrita.
            for (final p in g.productos) RenglonTicket('${p.unidades} x ${p.nombre}', pesos(p.plata)),
          ],
        if (cuentas.sillas > 0)
          RenglonTicket('Sillas extra vendidas', '${cuentas.sillas}', negrita: true),
        if (cuentas.sillasSueltas > 0)
          RenglonTicket('Sillas sueltas vendidas', '${cuentas.sillasSueltas}', negrita: true),
        const SeparadorTicket(),
        RenglonTicket('Ventas', '${cuentas.ventas}'),
        RenglonTicket('Efectivo', pesos(cuentas.efectivo)),
        RenglonTicket('Transferencia', pesos(cuentas.transferencia)),
        if (centavos(cuentas.recargos) > 0)
          RenglonTicket('De ellos, recargos', pesos(cuentas.recargos)),
        RenglonTicket('TOTAL VENDIDO', pesos(cuentas.total), negrita: true),
        if (cuentas.anuladas > 0)
          RenglonTicket('Anuladas (no cuentan)', '${cuentas.anuladas}'),
        // El consumo personal (6-dic-2026): cuántas tomó el equipo. El detalle, en la app.
        if (cuentas.consumos.isNotEmpty)
          RenglonTicket('Consumo personal', '${cuentas.unidadesDeConsumo}'),
      ];

  /// El papel del cierre de una caja: lo vendido por producto, las sillas de la noche,
  /// los totales, el efectivo esperado, lo contado y la diferencia **como se anotó al
  /// cerrar**. Una caja abierta sale sin lo contado.
  ///
  /// Con [historial] (las ventas de la caja), al final una línea por venta, la primera
  /// arriba, con las [anulaciones] marcadas: es lo que la cajera lee en la pantalla y
  /// guarda en el PDF. Por la impresora sale sin historial, para ahorrar papel.
  ///
  /// **[corto]** (11-nov-2026): lo vendido va **por categoría** y no por bebida, así el
  /// papel mide lo mismo se venda lo que se venda. Es el que sale por la impresora; el
  /// detalle de cada bebida se mira en la app.
  static List<LineaTicket> deCierre(
    CajaBarra caja,
    CierreDeBarra cuentas, {
    required String fiesta,
    img.Image? logo,
    List<VentaBarra>? historial,
    Iterable<AnulacionBarra> anulaciones = const [],
    bool corto = false,
  }) {
    final cerrada = !caja.abierta;
    final anuladas = ventasAnuladas(anulaciones);
    final consumos = {for (final a in anulaciones) if (a.esConsumo) a.ventaId};
    final delHistorial = [
      for (final v in historial ?? const <VentaBarra>[])
        if (v.cajaBarraId == caja.id) v,
    ]..sort((a, b) => a.numero.compareTo(b.numero));
    return [
      ..._encabezado(
        fiesta: fiesta,
        caja: caja,
        momento: 'Abrió ${fechaYHora(caja.abiertaAt)}',
        logo: logo,
        titulo: 'CIERRE DE CAJA - BARRA',
      ),
      if (cerrada) TextoTicket('Cerró ${fechaYHora(caja.cerradaAt!)}'),
      if (!cerrada) const TextoTicket('*** CAJA ABIERTA ***', negrita: true),
      if (cuentas.porProducto.isNotEmpty) ...[
        const SeparadorTicket(),
        if (corto)
          ..._porCategoria(cuentas)
        else
          for (final p in cuentas.porProducto)
            RenglonTicket('${p.unidades} x ${p.nombre}', pesos(p.plata)),
        if (cuentas.sillas > 0)
          RenglonTicket('Sillas extra vendidas', '${cuentas.sillas}', negrita: true),
        if (cuentas.sillasSueltas > 0)
          RenglonTicket(
            'Sillas sueltas vendidas',
            '${cuentas.sillasSueltas}',
            negrita: true,
          ),
      ],
      const SeparadorTicket(),
      RenglonTicket('Ventas', '${cuentas.ventas}'),
      if (cuentas.mixtos > 0) RenglonTicket('De ellas, mixtas', '${cuentas.mixtos}'),
      RenglonTicket('Efectivo', pesos(cuentas.efectivo)),
      RenglonTicket('Transferencia', pesos(cuentas.transferencia)),
      if (centavos(cuentas.recargos) > 0)
        RenglonTicket('De ellos, recargos', pesos(cuentas.recargos)),
      RenglonTicket('TOTAL VENDIDO', pesos(cuentas.total), negrita: true),
      if (cuentas.anuladas > 0) ...[
        RenglonTicket('Anuladas (no cuentan)', '${cuentas.anuladas}'),
        RenglonTicket(
          'Lo anulado',
          pesos(cuentas.efectivoAnulado + cuentas.transferenciaAnulada),
        ),
      ],
      // El consumo personal (6-dic-2026): cuántas tomó el equipo. El detalle, en la app.
      if (cuentas.consumos.isNotEmpty)
        RenglonTicket('Consumo personal', '${cuentas.unidadesDeConsumo}'),
      const SeparadorTicket(),
      RenglonTicket('Cambio inicial', pesos(cuentas.cambioInicial)),
      // Lo que dio y lo que sacó la encargada (v84, maqueta del 27-nov): solo si hubo.
      if (centavos(cuentas.cambioAgregado) != 0)
        RenglonTicket(cuentas.rotuloDelCambio, masOMenos(cuentas.cambioAgregado)),
      if (centavos(cuentas.retirado) != 0) RenglonTicket(cuentas.rotuloDeLoSacado, masOMenos(-cuentas.retirado)),
      RenglonTicket('Efectivo esperado', pesos(cuentas.efectivoEsperado), negrita: true),
      if (cuentas.porQueDaNegativo case final porQue?)
        for (final r in partirPorPalabras(porQue, letrasPorRenglon)) TextoTicket(r, centrado: false),
      if (cerrada && caja.efectivoContado != null) ...[
        RenglonTicket('Efectivo contado', pesos(caja.efectivoContado!), negrita: true),
        ..._centrado(diferenciaEnPalabras(caja.diferencia ?? 0), negrita: true),
      ],
      if (caja.notaCierre != null) ...[
        const SeparadorTicket(),
        for (final r in partirPorPalabras('Nota: ${caja.notaCierre}', letrasPorRenglon))
          TextoTicket(r, centrado: false),
      ],
      if (historial != null) ...[
        const SeparadorTicket(),
        const TextoTicket('HISTORIAL', negrita: true),
        if (delHistorial.isEmpty) const TextoTicket('Sin ventas'),
        for (final v in delHistorial)
          RenglonTicket(
            '${v.numero.toString().padLeft(4, '0')} ${_hora(v.createdAt)} '
            '${consumos.contains(v.id) ? 'CONSUMO' : anuladas.contains(v.id) ? 'ANULADA' : _medioCorto(v.medio)}',
            pesos(v.cobrado),
          ),
      ],
    ];
  }
}
