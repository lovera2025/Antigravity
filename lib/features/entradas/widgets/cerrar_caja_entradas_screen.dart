import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../barra/cuentas/cierre_de_barra.dart' show diferenciaEnPalabras;
import '../../barra/cuentas/pesos.dart';
import '../../barra/widgets/pesos_enteros_formatter.dart';
import '../../barra/widgets/ventas_de_la_caja_screen.dart' show pedirMotivo;
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../cierre_caja/providers/caja_de_entregas_provider.dart';
import '../../common/utils/quien_opera.dart';
import '../../eventos/services/caja_de_entregas.dart' show EntregaDeLaCaja;
import '../cuentas/cierre_de_entradas.dart';
import '../cuentas/cierre_por_bloques.dart';
import '../datos/entradas_repositorio.dart';
import '../pdf/cierre_caja_entradas_pdf.dart';
import '../pdf/papeles_de_entradas.dart';
import '../providers/entradas_providers.dart';
import '../services/nombre_de_la_fiesta.dart';
import 'abrir_caja_entradas_dialog.dart' show kSinPermisoParaVender;
import 'elegir_papel_del_cierre.dart';
import 'resumen_del_cierre.dart';

/// Los pasos de cerrar la caja de entradas.
enum _Paso { resumen, arqueo }

/// **Cerrar la caja de entradas, como la caja de cobros** (6.9.10, pedido del
/// usuario el 30-nov-2026: "como el cierre de cobros, tal cual"), desde CERRAR
/// CAJA en VENDER:
///
/// 1. **El cartel de lo de la sesión**: lo sin cargo y lo vendido en bloques
///    (bonificadas, precio entero, de afuera) con su plata, "Revisá los totales
///    antes de confirmar", y SÍ, CERRAR CAJA.
/// 2. **"En el cajón tiene que haber $X"**, lo contado (opcional, como el
///    arqueo de cobros) y la nota, y CERRAR CAJA.
/// 3. **Se abre sola la hoja A4 del cierre**, con todo el detalle, para
///    imprimirla desde el PDF. Después, IMPRIMIR EL CIERRE la vuelve a abrir
///    (con el resumen solo, o un bloque).
///
/// Ya no se cuenta a ciegas: quien cierra ve lo vendido y lo que tiene que
/// haber antes de escribir lo contado. **Una caja cerrada no se vuelve a cerrar
/// ni se corrige:** solo se le puede agregar la nota.
///
/// Devuelve true si la caja quedó cerrada: VENDER se va y vuelve atrás.
class CerrarCajaEntradasScreen extends ConsumerStatefulWidget {
  final CajaEntradas caja;
  final Evento evento;

  const CerrarCajaEntradasScreen({
    super.key,
    required this.caja,
    required this.evento,
  });

  @override
  ConsumerState<CerrarCajaEntradasScreen> createState() =>
      _CerrarCajaEntradasScreenState();
}

class _CerrarCajaEntradasScreenState
    extends ConsumerState<CerrarCajaEntradasScreen> {
  final _contado = TextEditingController();
  final _nota = TextEditingController();

  _Paso _paso = _Paso.resumen;

  /// La caja ya cerrada, como quedó guardada. Null: todavía no se cerró.
  CajaEntradas? _cerrada;
  List<VentaEntradas> _ventas = const [];
  List<AnulacionEntradas> _anulaciones = const [];
  bool _leido = false;
  bool _ocupado = false;
  ({String texto, bool error})? _aviso;

  @override
  void initState() {
    super.initState();
    unawaited(_leer(widget.caja));
  }

  @override
  void dispose() {
    _contado.dispose();
    _nota.dispose();
    super.dispose();
  }

  String get _fiesta => nombreDeLaFiesta(widget.evento);

  int? get _contadoEscrito => PesosEnterosFormatter.leer(_contado.text);

  CajaEntradas get _caja => _cerrada ?? widget.caja;

  /// La cuenta de la caja en bloques: lo de la sesión entera, con lo sin cargo
  /// de quien la abrió mientras estuvo abierta.
  CierrePorBloques get _bloques => CierrePorBloques.deLaCaja(
        _caja,
        _ventas,
        _anulaciones,
        entregas: CierrePorBloques.entregasDeLaCaja(
          _caja,
          _entregas,
          hasta: DateTime.now().toUtc(),
        ),
      );

  /// Lo sin cargo de la fiesta (las entregas, por quién), de la caja de
  /// entregas que se mira en `build`. Mientras no llega, sin nada: la plata no
  /// depende de lo sin cargo.
  List<EntregaDeLaCaja> get _entregas =>
      ref.read(cajaDeEntregasDeLaFiestaProvider(widget.evento.id)).value?.todas ?? const [];

  void _decir(String texto, {bool error = false}) {
    if (mounted) setState(() => _aviso = (texto: texto, error: error));
  }

  /// A nombre de quién, como en VENDER: el operador, o quien opera (el jefe).
  String get _quien {
    final operador = ref.read(appRoleProvider).operador;
    if (ref.read(esRolJefeProvider) || operador == null) return quienOpera(ref);
    return operador.nombre;
  }

  Future<void> _leerVentas(CajaEntradas caja) async {
    final entradas = ref.read(entradasDeLaCajaProvider);
    _ventas = await entradas.ventasDeLaCaja(caja.id);
    _anulaciones = await entradas.anulacionesDeLaCaja(caja.id);
  }

  Future<void> _leer(CajaEntradas caja) async {
    try {
      await _leerVentas(caja);
    } catch (_) {
      // Sin las ventas se ve lo que está en la caja.
    }
    if (!mounted) return;
    setState(() {
      _leido = true;
      // Una caja que ya llegó cerrada va directo al cierre.
      if (!caja.abierta) _cerrada = caja;
    });
  }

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

  /// Cierra la caja en la base de este equipo, con lo contado si se escribió.
  /// La diferencia se anota en ese momento: después no se vuelve a calcular.
  /// Cerrada, **se abre sola la hoja A4 del cierre**.
  Future<void> _cerrarDeVerdad(double? contado, {String? nota}) async {
    if (_frenaSinPermiso()) return;
    setState(() => _ocupado = true);
    final CajaEntradas cerrada;
    try {
      await _leerVentas(widget.caja);
      final diferencia = contado == null
          ? null
          : CierreDeEntradas.de(widget.caja, _ventas, _anulaciones).diferenciaCon(contado);
      final laNota = (nota ?? '').trim();
      cerrada = await ref.read(entradasDeLaCajaProvider).cerrarCaja(
            widget.caja,
            efectivoContado: contado,
            diferencia: diferencia,
            nota: laNota.isEmpty ? null : laNota,
            quien: _quien,
          );
    } catch (_) {
      if (mounted) setState(() => _ocupado = false);
      _decir('No se pudo cerrar la caja. Probá de nuevo.', error: true);
      return;
    }
    avisarQueCambioLaVenta(ref, widget.evento.id);
    if (!mounted) return;
    // La caja ya estaba cerrada (se cerró sola al cambiar el día): una caja
    // cerrada no se vuelve a cerrar, así que lo contado no quedó. Se dice, en
    // rojo: antes decía "Caja cerrada." y el arqueo se perdía sin aviso
    // (revisión del 30-nov).
    final yaEstabaCerrada =
        cerrada.seCerroSola || (contado != null && cerrada.efectivoContado != contado);
    setState(() {
      _cerrada = cerrada;
      _ocupado = false;
    });
    _decir(
      !yaEstabaCerrada
          ? 'Caja cerrada.'
          : contado == null
              ? 'La caja ya estaba cerrada: se cerró sola al cambiar el día.'
              : 'La caja ya estaba cerrada (se cerró sola al cambiar el día): lo que '
                  'contaste no quedó guardado. Anotalo en la nota.',
      error: yaEstabaCerrada,
    );
    // Como la hoja de cierre de cobros: se abre sola, para imprimirla.
    await _abrirLaHoja(conDetalle: true, filtro: FiltroDelCierre.todo);
  }

  Future<void> _abrirLaHoja({
    required bool conDetalle,
    required FiltroDelCierre filtro,
  }) async {
    final caja = _cerrada;
    if (caja == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(abrirCierreDeEntradasProvider)(
        DatosDelCierreDeEntradas(
          caja: caja,
          bloques: _bloques,
          fiesta: _fiesta,
          fechaFiesta: widget.evento.fechaEvento,
          conDetalle: conDetalle,
          filtro: filtro,
        ),
        context: context,
      );
    } catch (_) {
      // La caja ya quedó cerrada: lo único que falló es la hoja.
      _decir(
        'La caja quedó cerrada, pero no se pudo abrir la hoja del cierre. Tocá '
        'IMPRIMIR EL CIERRE.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  /// IMPRIMIR EL CIERRE: elegir qué va (el resumen o con el detalle, y un
  /// bloque) y se abre la hoja.
  Future<void> _imprimir() async {
    if (_cerrada == null || _ocupado) return;
    final eleccion = await elegirPapelDelCierre(context);
    if (eleccion == null || !mounted) return;
    await _abrirLaHoja(conDetalle: eleccion.conDetalle, filtro: eleccion.filtro);
  }

  Future<void> _anotar() async {
    final caja = _cerrada;
    if (caja == null || _ocupado) return;
    final nota = await pedirMotivo(
      context,
      titulo: 'Una nota para el cierre',
      explicacion: 'Sale en la hoja y la ve el jefe. Lo contado no cambia.',
      ayuda: 'Por ejemplo: faltó un billete de 500',
      boton: 'GUARDAR',
      claveBoton: 'nota_guardar',
    );
    if (nota == null || !mounted) return;
    try {
      final anotada = await ref.read(entradasDeLaCajaProvider).anotarCierre(
            caja,
            nota: nota.trim().isEmpty ? null : nota.trim(),
            quien: _quien,
          );
      avisarQueCambioLaVenta(ref, widget.evento.id);
      if (mounted) setState(() => _cerrada = anotada);
      _decir('Nota guardada. Tocá IMPRIMIR EL CIERRE si la querés en la hoja.');
    } catch (_) {
      _decir('No se pudo guardar la nota. Probá de nuevo.', error: true);
    }
  }

  /// LISTO: se va el cierre, y VENDER también.
  Future<void> _listo() async {
    if (_ocupado) return;
    Navigator.of(context).pop(true);
  }

  // ── Dibujo ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cerrada = _cerrada;
    // Se mira para que lo sin cargo aparezca apenas se lee.
    ref.watch(cajaDeEntregasDeLaFiestaProvider(widget.evento.id));
    return PopScope(
      // Cerrada la caja, volver es lo mismo que LISTO: VENDER también se va.
      // Mientras se cierra o sale la hoja no se sale.
      canPop: cerrada == null && !_ocupado,
      onPopInvokedWithResult: (hecho, _) {
        if (!hecho && cerrada != null && !_ocupado) _listo();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cerrada != null
                    ? 'Caja de entradas cerrada'
                    : (_paso == _Paso.resumen ? '¿Cerrar la caja?' : 'Cerrar la caja de entradas'),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '$_fiesta · ${widget.caja.operadorNombre ?? 'Jefe'}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
              ),
            ],
          ),
          actions: [
            if (cerrada != null)
              TextButton(
                key: const Key('cierre_listo'),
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
                    key: const Key('cierre_lista'),
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (cerrada != null)
                        ..._elCierre(cerrada)
                      else if (_paso == _Paso.resumen)
                        ..._elResumen()
                      else
                        ..._elArqueo(),
                      if (_aviso != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            _aviso!.texto,
                            key: const Key('cierre_aviso'),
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

  /// Los totales de la sesión: efectivo, transferencia y lo vendido.
  List<Widget> _totales(CierrePorBloques b) => [
        _fila('Efectivo', pesos(b.efectivo), colorB: const Color(0xFF00896E), key: const Key('cierre_efectivo')),
        _fila('Transferencia', pesos(b.transferencia), colorB: const Color(0xFF5A52D5)),
        _fila('Vendido en esta sesión', pesos(b.vendido), key: const Key('cierre_vendido')),
      ];

  /// Paso 1: el cartel con lo de la sesión.
  List<Widget> _elResumen() {
    final b = _bloques;
    final abrio = DateTime.tryParse(_caja.abiertaAt);
    return [
      Text(
        'Revisá los totales antes de confirmar.',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (abrio != null)
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 12),
          child: Text(
            'Lo de esta caja desde que se abrió.',
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
          ),
        ),
      ResumenDelCierre(key: const Key('cierre_resumen'), cierre: b),
      const SizedBox(height: 6),
      ..._totales(b),
      const SizedBox(height: 18),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton(
            key: const Key('cierre_volver'),
            onPressed: _ocupado ? null : () => Navigator.of(context).pop(false),
            child: const Text('VOLVER A VENDER'),
          ),
          FilledButton.icon(
            key: const Key('cierre_si_cerrar'),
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
    final b = _bloques;
    final tema = Theme.of(context);
    return [
      _fila(
        'En el cajón tiene que haber',
        pesos(b.tieneQueHaber),
        key: const Key('cierre_tiene_que_haber'),
        grande: true,
      ),
      Text(
        'El cambio con que abrió (${pesos(b.cambio)}) más el efectivo de lo vendido '
        '(${pesos(b.efectivo)}).',
        style: TextStyle(fontSize: 12.5, color: tema.hintColor),
      ),
      const SizedBox(height: 4),
      _fila('Vendido en esta sesión', pesos(b.vendido)),
      const SizedBox(height: 16),
      TextField(
        key: const Key('cierre_contado'),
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
              deCentavos(centavos(_contadoEscrito!.toDouble()) - centavos(b.tieneQueHaber)),
            ),
            key: const Key('cierre_diferencia_previa'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('cierre_nota'),
        controller: _nota,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nota de cierre (si hace falta)'),
      ),
      const SizedBox(height: 10),
      Text(
        'Al cerrar se abre la hoja de cierre en PDF. Imprimila desde ahí.',
        style: TextStyle(fontSize: 12.5, color: tema.hintColor),
      ),
      const SizedBox(height: 18),
      Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton(
            key: const Key('cierre_atras'),
            onPressed: _ocupado ? null : () => setState(() => _paso = _Paso.resumen),
            child: const Text('VOLVER'),
          ),
          FilledButton.icon(
            key: const Key('cierre_confirmar'),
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

  /// Cerrada: lo contado y la diferencia, lo de la sesión, y la hoja.
  List<Widget> _elCierre(CajaEntradas caja) {
    final tema = Theme.of(context);
    final b = _bloques;
    final c = b.cuentas;
    final diferencia = caja.diferencia;
    final centavosDif = diferencia == null ? null : centavos(diferencia);
    final color = centavosDif == null
        ? Colors.grey.shade700
        : centavosDif == 0
            ? Colors.green.shade700
            : centavosDif < 0
                ? tema.colorScheme.error
                : Colors.orange.shade800;
    return [
      Card(
        key: const Key('cierre_resultado'),
        color: color.withValues(alpha: 0.10),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fila(
                'Contaste',
                caja.efectivoContado == null ? 'Sin contar' : pesos(caja.efectivoContado!),
                key: const Key('cierre_contaste'),
              ),
              _fila(
                'Tenía que haber',
                // Lo que se anotó al cerrar: si después se anula algo, el
                // cierre no cambia (va en "Anulado después del cierre").
                pesos(CierreDeEntradas.esperadoAlCerrar(caja) ?? b.tieneQueHaber),
                key: const Key('cierre_esperado'),
              ),
              const SizedBox(height: 6),
              Text(
                diferencia == null
                    ? (caja.seCerroSola ? 'Se cerró sola al cambiar el día' : 'Sin contar')
                    : diferenciaEnPalabras(diferencia),
                key: const Key('cierre_diferencia'),
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      ResumenDelCierre(key: const Key('cierre_resumen'), cierre: b),
      ..._totales(b),
      if (c.hayAnuladoDespues)
        _fila('Anulado después del cierre', pesos(c.anuladoDespues), colorB: tema.colorScheme.error),
      if ((caja.notaCierre ?? '').trim().isNotEmpty && !caja.seCerroSola) ...[
        const SizedBox(height: 6),
        Text(
          'Nota: ${caja.notaCierre!.trim()}',
          key: const Key('cierre_nota_guardada'),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      ],
      const SizedBox(height: 10),
      Text(
        'Una caja cerrada no se vuelve a cerrar ni se corrige: solo se le puede agregar '
        'la nota.',
        style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            key: const Key('cierre_imprimir'),
            onPressed: _ocupado ? null : _imprimir,
            icon: const Icon(Icons.print),
            label: const Text('IMPRIMIR EL CIERRE'),
          ),
          OutlinedButton.icon(
            key: const Key('cierre_anotar'),
            onPressed: _ocupado ? null : _anotar,
            icon: const Icon(Icons.edit_note),
            label: Text(
              (caja.notaCierre ?? '').trim().isEmpty || caja.seCerroSola
                  ? 'AGREGAR UNA NOTA'
                  : 'CAMBIAR LA NOTA',
            ),
          ),
        ],
      ),
    ];
  }
}
