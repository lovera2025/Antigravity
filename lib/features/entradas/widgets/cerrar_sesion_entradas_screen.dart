import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/ar_time.dart';
import '../../../models/evento.dart';
import '../../barra/cuentas/cierre_de_barra.dart' show diferenciaEnPalabras;
import '../../barra/cuentas/pesos.dart';
import '../../barra/widgets/pesos_enteros_formatter.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../cierre_caja/providers/caja_de_entregas_provider.dart';
import '../../common/utils/quien_opera.dart';
import '../cuentas/cierre_por_bloques.dart';
import '../cuentas/sesiones_de_entradas.dart';
import '../cuentas/total_de_la_sesion.dart';
import '../datos/entradas_repositorio.dart';
import '../pdf/cierre_caja_entradas_pdf.dart';
import '../pdf/papeles_de_entradas.dart';
import '../providers/entradas_providers.dart';
import 'abrir_caja_entradas_dialog.dart' show kSinPermisoParaVender;
import 'cerrar_caja_entradas_screen.dart';
import 'resumen_del_cierre.dart';

/// **CERRAR CAJA, afuera de las fiestas** (1-dic-2026): abre el cierre de la
/// sesión de [operadorId] (null: el jefe) en este equipo, sin entrar a VENDER
/// de ninguna fiesta. Devuelve true si la caja quedó cerrada.
///
/// Con una sola caja abierta y su fiesta a mano ([eventos]), es el cierre de
/// siempre (`CerrarCajaEntradasScreen`, idéntico). Con varias (una por fiesta
/// en la que vendió), el de la sesión entera ([CerrarSesionEntradasScreen]).
/// Sin ninguna, no abre nada.
Future<bool> cerrarLaCajaDeEntradas(
  BuildContext context,
  WidgetRef ref, {
  required String? operadorId,
  Iterable<Evento> eventos = const [],
  String volver = 'VOLVER',
}) async {
  final abiertas = await ref
      .read(entradasDeLaCajaProvider)
      .cajasAbiertasDeEsteEquipo(operadorId: operadorId);
  if (abiertas.isEmpty || !context.mounted) return false;
  Evento? evento;
  if (abiertas.length == 1) {
    for (final e in eventos) {
      if (e.id == abiertas.single.eventoId) evento = e;
    }
  }
  final cerrada = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (_) => evento != null
          ? CerrarCajaEntradasScreen(caja: abiertas.single, evento: evento)
          : CerrarSesionEntradasScreen(operadorId: operadorId, volver: volver),
    ),
  );
  return cerrada == true;
}

enum _Paso { resumen, arqueo }

/// **Cerrar la sesión de entradas: todas las cajas abiertas de una persona en
/// este equipo, juntas** (1-dic-2026, pedido del usuario: "un botón afuera de
/// las fiestas que englobe todo lo vendido en esa sesión; abre a la mañana,
/// vende y cierra al mediodía, después abre a la tarde y cierra a la noche,
/// como pasa en cobros").
///
/// Como el cierre de una caja: el cartel con lo de la sesión (por fiesta y el
/// total), **un** "en el cajón tiene que haber", lo contado (opcional, una sola
/// vez) y la nota. Al cerrar, todas las cajas quedan cerradas con la misma hora
/// (`EntradasDeLaCaja.cerrarSesion`), y cada fiesta tiene su hoja para imprimir.
///
/// Devuelve true si la sesión quedó cerrada.
class CerrarSesionEntradasScreen extends ConsumerStatefulWidget {
  /// De quién es la sesión. Null: la del jefe.
  final String? operadorId;

  /// Cómo se llama el botón de volver sin cerrar.
  final String volver;

  const CerrarSesionEntradasScreen({
    super.key,
    required this.operadorId,
    this.volver = 'VOLVER',
  });

  @override
  ConsumerState<CerrarSesionEntradasScreen> createState() =>
      _CerrarSesionEntradasScreenState();
}

class _CerrarSesionEntradasScreenState
    extends ConsumerState<CerrarSesionEntradasScreen> {
  final _contado = TextEditingController();
  final _nota = TextEditingController();

  _Paso _paso = _Paso.resumen;

  /// Las cajas de la sesión, la principal primero: las abiertas al entrar y,
  /// después de cerrar, como quedaron guardadas.
  List<CajaEntradas> _cajas = const [];
  bool _cerrada = false;
  final _ventas = <String, List<VentaEntradas>>{};
  final _anulaciones = <String, List<AnulacionEntradas>>{};
  Map<String, String> _nombres = const {};
  bool _leido = false;
  bool _ocupado = false;
  ({String texto, bool error})? _aviso;

  @override
  void initState() {
    super.initState();
    unawaited(_leer());
  }

  @override
  void dispose() {
    _contado.dispose();
    _nota.dispose();
    super.dispose();
  }

  int? get _contadoEscrito => PesosEnterosFormatter.leer(_contado.text);

  String _fiesta(String eventoId) => _nombres[eventoId] ?? 'Fiesta';

  void _decir(String texto, {bool error = false}) {
    if (mounted) setState(() => _aviso = (texto: texto, error: error));
  }

  /// A nombre de quién, como en VENDER: el operador, o quien opera (el jefe).
  String get _quien {
    final operador = ref.read(appRoleProvider).operador;
    if (ref.read(esRolJefeProvider) || operador == null) return quienOpera(ref);
    return operador.nombre;
  }

  Future<void> _leerLasVentas(List<CajaEntradas> cajas) async {
    final entradas = ref.read(entradasDeLaCajaProvider);
    for (final c in cajas) {
      _ventas[c.id] = await entradas.ventasDeLaCaja(c.id);
      _anulaciones[c.id] = await entradas.anulacionesDeLaCaja(c.id);
    }
  }

  Future<void> _leer() async {
    var cajas = const <CajaEntradas>[];
    var nombres = const <String, String>{};
    try {
      cajas = await ref
          .read(entradasDeLaCajaProvider)
          .cajasAbiertasDeEsteEquipo(operadorId: widget.operadorId);
      await _leerLasVentas(cajas);
      nombres = await ref.read(nombresDeLasFiestasProvider)();
    } catch (_) {
      // Sin los nombres se ve "Fiesta"; sin las ventas, lo que está en la caja.
    }
    if (!mounted) return;
    setState(() {
      _cajas = cajas;
      _nombres = nombres;
      _leido = true;
    });
  }

  /// La cuenta de una caja en bloques, con lo sin cargo de quien la abrió
  /// mientras estuvo abierta: la misma del cierre de una caja.
  CierrePorBloques _bloquesDe(CajaEntradas caja) => CierrePorBloques.deLaCaja(
        caja,
        _ventas[caja.id] ?? const [],
        _anulaciones[caja.id] ?? const [],
        entregas: CierrePorBloques.entregasDeLaCaja(
          caja,
          ref.read(cajaDeEntregasDeLaFiestaProvider(caja.eventoId)).value?.todas ?? const [],
          hasta: DateTime.now().toUtc(),
        ),
      );

  /// La suma de la sesión: **la misma que lleva el papel** (`TotalDeLaSesion`).
  TotalDeLaSesion get _total => TotalDeLaSesion([
        for (final c in _cajas)
          FiestaDeLaSesion(caja: c, bloques: _bloquesDe(c), fiesta: _fiesta(c.eventoId)),
      ]);

  double get _efectivo => _total.efectivo;
  double get _transferencia => _total.transferencia;
  double get _vendido => _total.vendido;
  double get _cambio => _total.cambio;
  double get _tieneQueHaber => _total.tieneQueHaber;

  // ── La llave ─────────────────────────────────────────────────────────────

  /// Sin el permiso de vender (o el modo jefe) no se cierra la caja, aunque
  /// alguien llegue hasta acá.
  bool _frenaSinPermiso() {
    if (ref.read(puedeVenderEntradasProvider)) return false;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(kSinPermisoParaVender)),
      );
    }
    return true;
  }

  // ── Cerrar ───────────────────────────────────────────────────────────────

  /// Cierra todas las cajas de la sesión en la base de este equipo, juntas,
  /// con lo contado si se escribió (se reparte entre ellas al guardar).
  Future<void> _cerrarDeVerdad(double? contado, {String? nota}) async {
    if (_frenaSinPermiso()) return;
    setState(() => _ocupado = true);
    final List<CajaEntradas> cerradas;
    try {
      final laNota = (nota ?? '').trim();
      cerradas = await ref.read(entradasDeLaCajaProvider).cerrarSesion(
            operadorId: widget.operadorId,
            efectivoContado: contado,
            nota: laNota.isEmpty ? null : laNota,
            quien: _quien,
          );
      await _leerLasVentas(cerradas);
    } catch (_) {
      if (mounted) setState(() => _ocupado = false);
      _decir('No se pudo cerrar la caja. Probá de nuevo.', error: true);
      return;
    }
    if (!mounted) return;
    for (final c in cerradas) {
      avisarQueCambioLaVenta(ref, c.eventoId);
    }
    if (cerradas.isEmpty) {
      // Ya no había ninguna abierta (se cerraron solas, o desde VENDER).
      setState(() => _ocupado = false);
      _decir(
        'La caja ya estaba cerrada'
        '${contado == null ? '.' : ': lo que contaste no quedó guardado.'}',
        error: true,
      );
      return;
    }
    setState(() {
      _cajas = cerradas;
      _cerrada = true;
      _ocupado = false;
    });
    _decir('Caja cerrada.');
  }

  /// La hoja del cierre de una fiesta de la sesión: la de siempre.
  Future<void> _imprimir(CajaEntradas caja) async {
    if (_ocupado || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(abrirCierreDeEntradasProvider)(
        DatosDelCierreDeEntradas(
          caja: caja,
          bloques: _bloquesDe(caja),
          fiesta: _fiesta(caja.eventoId),
        ),
        context: context,
      );
    } catch (_) {
      _decir('No se pudo abrir la hoja del cierre. Probá de nuevo.', error: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// El papel de la sesión entera: una sola hoja con el total y un bloque por
  /// fiesta (2-dic-2026). Con su botón: ningún papel sale solo.
  Future<void> _imprimirLaSesion() async {
    if (_ocupado || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(abrirCierreDeLaSesionProvider)(_total, context: context);
    } catch (_) {
      _decir('No se pudo abrir el papel del cierre. Probá de nuevo.', error: true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _listo() {
    if (_ocupado) return;
    Navigator.of(context).pop(true);
  }

  // ── Dibujo ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Se miran para que lo sin cargo aparezca apenas se lee.
    for (final c in _cajas) {
      ref.watch(cajaDeEntregasDeLaFiestaProvider(c.eventoId));
    }
    final quien = _cajas.isEmpty ? '' : (_cajas.first.operadorNombre ?? 'Jefe');
    return PopScope(
      canPop: !_cerrada && !_ocupado,
      onPopInvokedWithResult: (hecho, _) {
        if (!hecho && _cerrada && !_ocupado) _listo();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _cerrada
                    ? 'Caja de entradas cerrada'
                    : (_paso == _Paso.resumen ? '¿Cerrar la caja?' : 'Cerrar la caja de entradas'),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${_cajas.length == 1 ? '1 fiesta' : '${_cajas.length} fiestas'}'
                '${quien.isEmpty ? '' : ' · $quien'}',
                key: const Key('sesion_alcance'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
              ),
            ],
          ),
          actions: [
            if (_cerrada)
              TextButton(
                key: const Key('sesion_listo'),
                onPressed: _ocupado ? null : _listo,
                child: const Text('LISTO'),
              ),
          ],
        ),
        body: !_leido
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    key: const Key('sesion_lista'),
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (_cajas.isEmpty)
                        const Text(
                          'No hay ninguna caja de entradas abierta.',
                          key: Key('sesion_sin_cajas'),
                        )
                      else if (_cerrada)
                        ..._elCierre()
                      else if (_paso == _Paso.resumen)
                        ..._elResumen()
                      else
                        ..._elArqueo(),
                      if (_aviso != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            _aviso!.texto,
                            key: const Key('sesion_aviso'),
                            style: TextStyle(
                              color: _aviso!.error
                                  ? Theme.of(context).colorScheme.error
                                  : Colors.green.shade700,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _fila(String a, String b, {Color? colorB, Key? key, bool grande = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(a, style: grande ? const TextStyle(fontSize: 16) : null)),
            const SizedBox(width: 12),
            Text(
              b,
              key: key,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: colorB,
                fontSize: grande ? 22 : null,
              ),
            ),
          ],
        ),
      );

  /// Lo de cada fiesta de la sesión: su nombre, lo vendido y su resumen.
  List<Widget> _porFiesta({bool conImprimir = false}) => [
        for (final c in _cajas)
          Card(
            key: Key('sesion_fiesta_${c.eventoId}'),
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _fiesta(c.eventoId),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        pesos(_bloquesDe(c).vendido),
                        key: Key('sesion_vendido_${c.eventoId}'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  ResumenDelCierre(cierre: _bloquesDe(c)),
                  if (conImprimir)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        key: Key('sesion_imprimir_${c.eventoId}'),
                        onPressed: _ocupado ? null : () => _imprimir(c),
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: const Text('IMPRIMIR EL CIERRE'),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ];

  /// Los totales de la sesión: efectivo, transferencia y lo vendido.
  List<Widget> _totales() => [
        _fila('Efectivo', pesos(_efectivo),
            colorB: const Color(0xFF00896E), key: const Key('sesion_efectivo')),
        _fila('Transferencia', pesos(_transferencia), colorB: const Color(0xFF5A52D5)),
        _fila('Vendido en esta sesión', pesos(_vendido), key: const Key('sesion_vendido')),
      ];

  /// Paso 1: el cartel con lo de la sesión, por fiesta y el total.
  List<Widget> _elResumen() {
    final desde = SesionDeEntradas.desde(_cajas);
    return [
      Text(
        'Revisá los totales antes de confirmar.',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 12),
        child: Text(
          'Todo lo de la caja${desde == null ? '' : ' desde las ${ArTime.formatHora(desde)}'}, '
          'de ${_cajas.length == 1 ? 'la fiesta' : 'las ${_cajas.length} fiestas'} en que '
          'vendiste.',
          key: const Key('sesion_desde'),
          style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
        ),
      ),
      ..._porFiesta(),
      const SizedBox(height: 6),
      ..._totales(),
      const SizedBox(height: 18),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton(
            key: const Key('sesion_volver'),
            onPressed: _ocupado ? null : () => Navigator.of(context).pop(false),
            child: Text(widget.volver),
          ),
          FilledButton.icon(
            key: const Key('sesion_si_cerrar'),
            onPressed: _ocupado ? null : () => setState(() => _paso = _Paso.arqueo),
            icon: const Icon(Icons.lock_outline),
            label: const Text('SÍ, CERRAR CAJA'),
          ),
        ],
      ),
    ];
  }

  /// Paso 2: lo que tiene que haber, lo contado (opcional) y la nota.
  List<Widget> _elArqueo() {
    final tema = Theme.of(context);
    return [
      _fila(
        'En el cajón tiene que haber',
        pesos(_tieneQueHaber),
        key: const Key('sesion_tiene_que_haber'),
        grande: true,
      ),
      Text(
        'El cambio con que abrió (${pesos(_cambio)}) más el efectivo de lo vendido en '
        '${_cajas.length == 1 ? 'la fiesta' : 'las ${_cajas.length} fiestas'} '
        '(${pesos(_efectivo)}).',
        style: TextStyle(fontSize: 12.5, color: tema.hintColor),
      ),
      const SizedBox(height: 4),
      _fila('Vendido en esta sesión', pesos(_vendido)),
      const SizedBox(height: 16),
      TextField(
        key: const Key('sesion_contado'),
        controller: _contado,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: const [PesosEnterosFormatter()],
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        decoration: const InputDecoration(
          labelText: 'Lo que contaste (opcional)',
          prefixText: r'$ ',
        ),
        onChanged: (_) => setState(() {}),
      ),
      if (_contadoEscrito != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            diferenciaEnPalabras(
              deCentavos(centavos(_contadoEscrito!.toDouble()) - centavos(_tieneQueHaber)),
            ),
            key: const Key('sesion_diferencia_previa'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('sesion_nota'),
        controller: _nota,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nota de cierre (si hace falta)'),
      ),
      const SizedBox(height: 18),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton(
            key: const Key('sesion_atras'),
            onPressed: _ocupado ? null : () => setState(() => _paso = _Paso.resumen),
            child: const Text('VOLVER'),
          ),
          FilledButton.icon(
            key: const Key('sesion_confirmar'),
            onPressed: _ocupado
                ? null
                : () => _cerrarDeVerdad(_contadoEscrito?.toDouble(), nota: _nota.text),
            icon: const Icon(Icons.lock),
            label: const Text('CERRAR CAJA'),
          ),
        ],
      ),
    ];
  }

  /// Cerrada: lo contado y la diferencia de toda la sesión, y cada fiesta con
  /// su hoja.
  List<Widget> _elCierre() {
    final tema = Theme.of(context);
    final total = _total;
    final seConto = total.seConto;
    final contado = centavos(total.contado ?? 0);
    final diferencia = centavos(total.diferencia ?? 0);
    final esperado = centavos(total.teniaQueHaber);
    final color = !seConto
        ? Colors.grey.shade700
        : diferencia == 0
            ? Colors.green.shade700
            : diferencia < 0
                ? tema.colorScheme.error
                : Colors.orange.shade800;
    final nota = total.nota;
    return [
      Card(
        key: const Key('sesion_resultado'),
        color: color.withValues(alpha: 0.10),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fila(
                'Contaste',
                seConto ? pesos(deCentavos(contado)) : 'Sin contar',
                key: const Key('sesion_contaste'),
              ),
              _fila('Tenía que haber', pesos(deCentavos(esperado)),
                  key: const Key('sesion_esperado')),
              const SizedBox(height: 6),
              Text(
                seConto ? diferenciaEnPalabras(deCentavos(diferencia)) : 'Sin contar',
                key: const Key('sesion_diferencia'),
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      ..._totales(),
      if (nota.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          'Nota: $nota',
          key: const Key('sesion_nota_guardada'),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      ],
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          key: const Key('sesion_imprimir_todo'),
          onPressed: _ocupado ? null : _imprimirLaSesion,
          icon: const Icon(Icons.print_outlined, size: 18),
          label: const Text('IMPRIMIR EL CIERRE DE LA SESIÓN'),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          'Una sola hoja: el total y un bloque por fiesta.',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        'Y cada fiesta tiene su hoja, con el detalle venta por venta:',
        style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
      ),
      const SizedBox(height: 6),
      ..._porFiesta(conImprimir: true),
    ];
  }
}
