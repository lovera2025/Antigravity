import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/contrato_alumno.dart';
import '../../barra/cuentas/pesos.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/quien_opera.dart';
import '../../common/utils/solo_jefe.dart';
import '../../mi_empresa/providers/finanzas_provider.dart'
    show contratosMutationTickProvider;
import '../pdf/comprobante_devolucion_pdf.dart';
import '../services/sacar_mesas.dart';
import '../services/sacar_mesas_de_la_app.dart';

/// Lo que devuelve Editar alumno después de un SACAR (6.9.13): **la ficha se
/// vuelve a abrir con lo nuevo**. Lo que se había cambiado sin guardar se
/// pierde (el cartel lo avisa antes).
class FichaParaReabrir {
  final ContratoAlumno ficha;
  const FichaParaReabrir(this.ficha);
}

/// "Mesas y sillas del contrato" (6.9.13), en Editar alumno, solo al editar:
/// un renglón por mesa y otro por las sillas extra, con SACAR, SACAR Y
/// DEVOLVER y SACAR SILLAS. **Cada botón hace todo en el momento**, con su
/// cartel, y no espera a GUARDAR CAMBIOS. Sin modo jefe los botones se ven
/// apagados, con el motivo. La cuenta es `SacarMesas`; guarda solo
/// `sacarMesasProvider`.
class MesasYSillasDelContrato extends ConsumerStatefulWidget {
  final ContratoAlumno ficha;

  /// "ESCUELA 25 DE MAYO · fiesta 13/12/2026", para el comprobante.
  final String fiesta;

  /// Con un borde dorado: el − de Mesa Extra o de Sillas mandó acá.
  final bool resaltada;
  final Color dorado;
  final bool oscuro;

  /// Lo que leyó (los pagos), para que el − sepa si manda acá.
  final void Function(ContextoDelContrato contexto)? alLeer;

  const MesasYSillasDelContrato({
    super.key,
    required this.ficha,
    required this.fiesta,
    this.resaltada = false,
    this.dorado = const Color(0xFFD4AF37),
    this.oscuro = false,
    this.alLeer,
  });

  @override
  ConsumerState<MesasYSillasDelContrato> createState() =>
      _MesasYSillasDelContratoState();
}

class _MesasYSillasDelContratoState
    extends ConsumerState<MesasYSillasDelContrato> {
  late Future<ContextoDelContrato> _leido;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _leido = _leer();
  }

  Future<ContextoDelContrato> _leer() async {
    final c = await ref.read(sacarMesasProvider).leer(widget.ficha);
    widget.alLeer?.call(c);
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final esJefe = ref.watch(esRolJefeProvider);
    return Column(
      key: const Key('mesas_y_sillas_del_contrato'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Icon(Icons.swap_vert_rounded, size: 20, color: widget.dorado),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'Mesas y sillas del contrato',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: widget.oscuro
                ? Colors.white.withValues(alpha: 0.03)
                : Colors.black.withValues(alpha: 0.02),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: widget.resaltada
                  ? widget.dorado
                  : (widget.oscuro ? Colors.white10 : Colors.black12),
              width: widget.resaltada ? 2.5 : 1,
            ),
          ),
          child: FutureBuilder<ContextoDelContrato>(
            future: _leido,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(8),
                  child: LinearProgressIndicator(),
                );
              }
              final c = snap.data;
              final filas = c == null ? null : SacarMesas.filas(c);
              if (filas == null) {
                return const Text(
                  'No se pudieron leer sus pagos: sin ellos no se sabe cuánto '
                  'devolver, así que no se saca nada. Cerrá la ficha y abrila '
                  'de nuevo.',
                  key: Key('sin_pagos_para_sacar'),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < filas.length; i++) ...[
                    if (i > 0) const Divider(height: 18),
                    _renglon(filas[i], esJefe),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    'Cada botón se hace en el momento, con su cartel: no espera '
                    'a GUARDAR CAMBIOS.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  String _rotuloDelBoton(FilaDelContrato f) => switch (f.tipo) {
        TipoDeFila.sillas => 'SACAR SILLAS',
        _ when f.devolveria > 0.004 => 'SACAR Y DEVOLVER',
        _ => 'SACAR',
      };

  Widget _renglon(FilaDelContrato f, bool esJefe) {
    final clave = switch (f.tipo) {
      TipoDeFila.principal => 'principal',
      TipoDeFila.adicional => 'adicional_${f.n}',
      TipoDeFila.numeroDeMas => 'de_mas_${f.mesa}',
      TipoDeFila.sillas => 'sillas',
    };
    final Widget lado;
    if (f.tipo == TipoDeFila.principal) {
      lado = Chip(
        label: const Text('No se saca'),
        visualDensity: VisualDensity.compact,
        backgroundColor: Colors.grey.shade200,
      );
    } else if (f.porQueNo != null) {
      lado = Container(
        key: Key('por_que_no_$clave'),
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E1),
          border: Border.all(color: const Color(0xFFFFE082)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          f.porQueNo!,
          style: const TextStyle(fontSize: 12, color: Color(0xFF6D4C00)),
        ),
      );
    } else {
      lado = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton(
            key: Key('sacar_$clave'),
            onPressed: esJefe && !_ocupado ? () => _sacar(f) : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red.shade700,
              side: BorderSide(
                color: esJefe ? Colors.red.shade700 : Colors.grey.shade400,
              ),
              visualDensity: VisualDensity.compact,
            ),
            child: Text(_rotuloDelBoton(f)),
          ),
          if (!esJefe)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                kSoloEnModoJefe,
                key: Key('solo_jefe_$clave'),
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ),
        ],
      );
    }
    final texto = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          f.rotulo,
          key: Key('rotulo_$clave'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        if (f.detalle != null)
          Text(
            f.detalle!,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          ),
      ],
    );
    // En un celular el botón baja debajo del texto, a todo el ancho.
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 440
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [texto, const SizedBox(height: 6), lado],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: texto),
                const SizedBox(width: 12),
                lado,
              ],
            ),
    );
  }

  /// SACAR de un renglón: cartel, guardado, "Listo" y la ficha de nuevo.
  Future<void> _sacar(FilaDelContrato f) async {
    // La segunda llave: el botón ya viene apagado sin modo jefe.
    if (!ref.read(esRolJefeProvider) || _ocupado) return;
    final app = ref.read(sacarMesasProvider);
    setState(() => _ocupado = true);
    try {
      final contexto = await app.leer(widget.ficha);
      final cajas = await app.nombresDeLasCajas(contexto);
      if (!mounted) return;
      SacarDelContrato calcular(ContextoDelContrato c, int cuantas) =>
          switch (f.tipo) {
            TipoDeFila.adicional => SacarMesas.sacarAdicional(c, f.n!),
            TipoDeFila.numeroDeMas => SacarMesas.sacarNumeroDeMas(c, f.mesa!),
            TipoDeFila.sillas => SacarMesas.sacarSillas(c, cuantas),
            TipoDeFila.principal => const SacarDelContrato.noSePuede(
                QueSeSaca.adicional,
                'La mesa del contrato no se saca.',
              ),
          };
      final pedido = await pedirSacar(
        context,
        calcular: (cuantas) => calcular(contexto, cuantas),
        sillas: f.tipo == TipoDeFila.sillas ? (f.cantidad ?? 1) : null,
        cajas: cajas,
      );
      if (pedido == null || !mounted) return;
      final r = await app.hacer(
        esJefe: ref.read(esRolJefeProvider),
        contratoId: widget.ficha.id,
        mostrado: pedido.cambio,
        calcular: (c) => calcular(c, pedido.cuantas),
        medio: pedido.medio,
        motivo: pedido.motivo,
        quien: quienOpera(ref),
        fiesta: widget.fiesta,
      );
      if (!mounted) return;
      if (!r.hecho) {
        await showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('No se sacó'),
            content: Text(r.problema!),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('ENTENDIDO'),
              ),
            ],
          ),
        );
        return;
      }
      ref.read(contratosMutationTickProvider.notifier).bump();
      await _listo(r);
      if (!mounted) return;
      final fresca = await app.fichaDe(widget.ficha.id) ?? widget.ficha;
      if (!mounted) return;
      Navigator.of(context).pop(FichaParaReabrir(fresca));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _listo(ResultadoDeSacar r) async {
    final comprobante = r.comprobante;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        key: const Key('listo_sacar'),
        title: const Text('Listo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.texto, key: const Key('texto_listo_sacar')),
            if (r.fallo != null) ...[
              const SizedBox(height: 8),
              Text(r.fallo!, style: TextStyle(color: Colors.red.shade700)),
            ],
            const SizedBox(height: 8),
            Text(
              'La ficha se vuelve a abrir con lo nuevo.'
              '${comprobante == null ? '' : ' El comprobante no sale solo:'}',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('cerrar_listo_sacar'),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CERRAR'),
          ),
          if (comprobante != null)
            FilledButton(
              key: const Key('imprimir_comprobante_devolucion'),
              onPressed: () => ref
                  .read(abrirComprobanteDeDevolucionProvider)(
                    comprobante,
                    context: ctx,
                  ),
              child: const Text('IMPRIMIR EL COMPROBANTE'),
            ),
        ],
      ),
    );
  }
}

/// Lo que se eligió en el cartel.
class PedidoDeSacar {
  final SacarDelContrato cambio;
  final int cuantas;
  final String medio;
  final String motivo;

  const PedidoDeSacar({
    required this.cambio,
    required this.cuantas,
    required this.medio,
    required this.motivo,
  });
}

/// El cartel de SACAR, SACAR Y DEVOLVER y SACAR SILLAS: qué sale, cuánto se
/// devuelve y de qué caja, cómo se devuelve y el motivo. Con [sillas] (cuántas
/// tiene) se elige cuántas sacar. Null: se canceló.
Future<PedidoDeSacar?> pedirSacar(
  BuildContext context, {
  required SacarDelContrato Function(int cuantas) calcular,
  int? sillas,
  Map<String?, String> cajas = const {},
}) =>
    showDialog<PedidoDeSacar>(
      context: context,
      builder: (_) =>
          _CartelDeSacar(calcular: calcular, sillas: sillas, cajas: cajas),
    );

class _CartelDeSacar extends StatefulWidget {
  final SacarDelContrato Function(int cuantas) calcular;
  final int? sillas;
  final Map<String?, String> cajas;

  const _CartelDeSacar({
    required this.calcular,
    required this.sillas,
    required this.cajas,
  });

  @override
  State<_CartelDeSacar> createState() => _CartelDeSacarState();
}

class _CartelDeSacarState extends State<_CartelDeSacar> {
  int _cuantas = 1;
  String? _medio;
  final _motivo = TextEditingController();

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.calcular(_cuantas);
    final devuelve = c.sePuede && c.hayQueDevolver;
    final faltan = 8 - _motivo.text.trim().length;
    final listo = c.sePuede && (!devuelve || (_medio != null && faltan <= 0));
    final angosto = MediaQuery.sizeOf(context).width < 480;
    return AlertDialog(
      key: const Key('cartel_sacar'),
      insetPadding: angosto
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 16)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      title: Text(c.sePuede ? c.titulo : 'No se puede'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.sillas != null) ...[
                Row(
                  children: [
                    const Expanded(child: Text('¿Cuántas?')),
                    IconButton(
                      key: const Key('sillas_menos'),
                      onPressed: _cuantas > 1
                          ? () => setState(() => _cuantas--)
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text(
                      '$_cuantas',
                      key: const Key('sillas_cuantas'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    IconButton(
                      key: const Key('sillas_mas'),
                      onPressed: _cuantas < widget.sillas!
                          ? () => setState(() => _cuantas++)
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (!c.sePuede)
                Text(c.problema!, key: const Key('cartel_problema'))
              else ...[
                Text(_explicacion(c), key: const Key('cartel_explicacion')),
                if (devuelve) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'DE QUÉ CAJA SALE LA PLATA',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  for (final p in c.pedazos)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${pesos(p.monto)} de '
                        '${widget.cajas[p.sesionCajaId] ?? 'la caja de aquel cobro'}',
                        key: Key('pedazo_${p.pagoId}'),
                      ),
                    ),
                  Text(
                    'Una caja ya cerrada queda como cerró, con una línea más: '
                    '"Devuelto el…". Si la caja de ese cobro sigue abierta en '
                    'esta PC, sale de ese cajón.',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'CÓMO SE DEVUELVE',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  SegmentedButton<String>(
                    key: const Key('medio_devolucion'),
                    emptySelectionAllowed: true,
                    segments: const [
                      ButtonSegment(value: 'Efectivo', label: Text('Efectivo')),
                      ButtonSegment(
                        value: 'Transferencia',
                        label: Text('Transferencia'),
                      ),
                    ],
                    selected: {?_medio},
                    onSelectionChanged: (s) =>
                        setState(() => _medio = s.isEmpty ? null : s.first),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('motivo_devolucion'),
                    controller: _motivo,
                    maxLines: 2,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Motivo',
                      helperText: faltan > 0
                          ? 'Faltan $faltan letras. Queda en el comprobante y '
                              'en la caja.'
                          : 'Queda en el comprobante y en la caja.',
                      helperMaxLines: 2,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    border: Border.all(color: const Color(0xFFFFCC80)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Lo otro que cambiaste en la ficha y no guardaste se '
                    'pierde: guardalo primero.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Se hace en el momento y con internet. No se deshace: si la '
                  'quiere de nuevo, se le agrega y paga el precio del día.',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCELAR'),
        ),
        FilledButton(
          key: const Key('confirmar_sacar'),
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: listo
              ? () => Navigator.pop(
                    context,
                    PedidoDeSacar(
                      cambio: c,
                      cuantas: _cuantas,
                      medio: _medio ?? 'Efectivo',
                      motivo: _motivo.text.trim(),
                    ),
                  )
              : null,
          child: Text(
            devuelve ? 'SACAR Y DEVOLVER ${pesos(c.devolver)}' : 'SACAR',
          ),
        ),
      ],
    );
  }

  static String _explicacion(SacarDelContrato c) {
    final antes = c.antes;
    final despues = c.editado;
    final lineas = <String>[];
    if (c.que == QueSeSaca.numeroDeMas) {
      lineas.add('Está en su N° de mesa pero no en su contrato. El contrato y '
          'la plata no cambian.');
    } else if (antes != null && despues != null) {
      lineas.add('El contrato baja de ${pesos(antes.montoTotalPactado)} a '
          '${pesos(despues.montoTotalPactado)}.');
    }
    if (c.mesaQueSale != null) {
      lineas.add('La mesa ${c.mesaQueSale} queda libre en el plano.');
    }
    if (!c.hayQueDevolver && c.pagadoDeLaClase > 0.01) {
      lineas.add('Lo pagado sigue pagando lo que queda: no se devuelve nada.');
    }
    return lineas.join(' ');
  }
}
