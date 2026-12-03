import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/utils/ar_time.dart';
import '../../models/egreso.dart';
import '../common/services/pdf_service.dart';
import '../common/utils/currency_extensions.dart';
import '../common/widgets/admin_gate.dart';
import '../common/widgets/operational_sync_coordinator.dart';
import '../common/providers/admin_provider.dart';
import '../egresos/providers/egresos_provider.dart';
import '../egresos/repositories/egresos_repository.dart';
import '../mi_empresa/providers/finanzas_provider.dart';
import '../mi_empresa/repositories/finanzas_repository.dart';
import '../caja_sesiones/models/modo_jefe_caja.dart';
import '../caja_sesiones/repositories/sesiones_caja_repository.dart';
import 'models/medio_pago_caja.dart';
import 'models/resumen_sesion_pdf.dart';
import 'models/turno_caja.dart';
import 'providers/cierre_caja_provider.dart';
import 'providers/caja_de_entregas_provider.dart' show cajaDeEntregasDeLaFiestaProvider;
import 'providers/entradas_del_dia_provider.dart' show fiestasDeEntradasDelDiaProvider;
import 'services/aviso_cambios_caja.dart';
import 'services/cobro_agrupado.dart';
import 'services/datos_cierre_sesion.dart';
import 'services/devoluciones_en_la_caja.dart';
import 'services/sector_del_cierre.dart';
import 'widgets/anotacion_pdf_section.dart';
import 'widgets/guia_cambio_section.dart';
import 'widgets/registrar_retiro_dialog.dart';
import 'widgets/sector_barra.dart';
import 'widgets/sector_entradas.dart';
import '../entradas/providers/entradas_providers.dart'
    show cajasDeEntradasDeLaFiestaProvider;

class CierreCajaScreen extends ConsumerStatefulWidget {
  const CierreCajaScreen({super.key});

  @override
  ConsumerState<CierreCajaScreen> createState() => _CierreCajaScreenState();
}

class _CierreCajaScreenState extends ConsumerState<CierreCajaScreen> {
  static const _gold = Color(0xFFD4AF37);
  static const _efectivoColor = Color(0xFF00B894);
  static const _transferColor = Color(0xFF6C63FF);
  static const _redAccent = Color(0xFFE74C3C);

  /// Cobros mixtos. Tiene que distinguirse de un vistazo de los otros cuatro
  /// colores de la lista (efectivo, transferencia, retiros, otros egresos) y del
  /// dorado de los encabezados.
  static const _mixtoColor = Color(0xFF00A8CC);
  bool _forzoHoyOperativo = false;

  /// COBROS · BARRA · ENTRADAS (6.4.0): la plata de cada sector, cada una en su cierre.
  /// Siempre abre en COBROS.
  SectorDelCierre _sector = SectorDelCierre.cobros;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _forzoHoyOperativo) return;
      if (!ref.read(adminAuthProvider).esModoJefe) {
        _forzoHoyOperativo = true;
        ref.read(cierreCajaProvider.notifier).aplicarRestriccionOperativa();
      }
    });
  }

  Future<void> _elegirDia(BuildContext context, DateTime actual) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: DateTime(2023),
      lastDate: DateTime(ArTime.nowAr().year + 1, 12, 31),
      helpText: 'Día de cierre',
    );
    if (picked == null) return;
    await ref.read(cierreCajaProvider.notifier).setDia(picked);
  }

  Future<void> _abrirRegistrarRetiro(BuildContext context) async {
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const RegistrarRetiroDialog(),
    );
  }

  Future<void> _eliminarSesionSeleccionada(
    BuildContext context,
    CierreCajaState state,
  ) async {
    final sesion = state.sesionSeleccionada;
    if (sesion == null) return;
    final total = await ref
        .read(sesionesCajaRepositoryProvider)
        .totalCobradoSesion(sesion.id);
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar sesión de caja'),
        content: Text(
          '¿Eliminar ${state.alcanceLabel}?'
          '${total > 0.01 ? '\nTiene ${total.toCurrency()} en cobros; los pagos no se borrarán, solo quedarán sin sesión.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(sesionesCajaRepositoryProvider).eliminar(sesion.id);
    await ref.read(cierreCajaProvider.notifier).setConsolidado();
  }

  Future<void> _eliminarRetiroCajaPorEgreso(
    BuildContext context,
    Egreso e,
  ) async {
    if ((e.id).length != 36) return;
    final okPin = await AdminGate.check(context, ref);
    if (!okPin || !context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar este retiro?'),
        content: Text(
          'Se borrará el retiro "${e.proveedorVisible ?? 'Retiro de caja'}" por ${e.monto.toCurrency()} (local y nube). Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(egresosRepositoryProvider).eliminarEgreso(e.id);
      await ref.read(egresosProvider.notifier).refresh();
      await ref.read(finanzasProvider.notifier).recargar();
      await ref.read(cierreCajaProvider.notifier).refrescarManual();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Retiro eliminado'),
          backgroundColor: Color(0xFF00B894),
        ),
      );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo eliminar: $err')));
    }
  }

  /// Desglose del día: una fila por sesión con lo cobrado y su arqueo.
  List<ResumenSesionPdf> _resumenPorSesion(CierreCajaState state) {
    return state.sesionesDia.map((s) {
      double efectivo = 0;
      double transferencia = 0;
      for (final i in state.ingresosTurno) {
        if (i.sesionCajaId != s.id) continue;
        if (esTransferenciaCaja(i.medioPago)) {
          transferencia += i.monto;
        } else {
          efectivo += i.monto;
        }
      }
      double egresosEfectivo = 0;
      for (final e in state.egresosTurno) {
        if (e.sesionCajaId != s.id) continue;
        if (!esTransferenciaCaja(e.medioPago)) {
          egresosEfectivo += e.monto;
        }
      }
      // Lo devuelto con la caja abierta también salió del cajón (6.9.13): sin
      // esto, la diferencia de esa sesión daría de más.
      for (final d in state.devoluciones) {
        if (d.sesionCajaId == s.id && !d.esTransferencia) {
          egresosEfectivo += d.monto;
        }
      }
      final esJefe = esOperadorModoJefeId(s.operadorId);
      return ResumenSesionPdf(
        operador: esJefe
            ? kOperadorModoJefeNombre
            : (s.operadorNombre ?? 'Operario'),
        etiqueta: esJefe ? 'Día' : (s.etiqueta ?? '—'),
        horaApertura: ArTime.formatHora(s.abiertaAt),
        horaCierre: s.cerradaAt == null
            ? null
            : ArTime.formatHora(s.cerradaAt!),
        efectivo: efectivo,
        transferencia: transferencia,
        cambioInicial: s.cambioInicial,
        egresosEfectivo: egresosEfectivo,
        arqueo: s.arqueoCierre,
        cierreAutomatico: s.cierreAutomatico,
      );
    }).toList();
  }

  Future<void> _exportarPdf(BuildContext context, CierreCajaState state) async {
    try {
      final sesion = state.sinSesiones || state.consolidado
          ? null
          : state.sesionSeleccionada;
      await PdfService.generarCierreCajaPdfTicket(
        diaCalendarioAr: state.dia,
        turno: state.turno,
        ingresosTurno: state.ingresosTurno,
        retirosTurno: state.retirosTurno,
        otrosEgresosTurno: state.otrosEgresosTurno,
        efectivoBruto: state.efectivoBruto,
        transferenciaBruta: state.transferenciaBruta,
        retirosEfectivo: state.egresosEfectivo,
        retirosTransferencia: state.egresosTransferencia,
        emitidoPor: state.alcanceLabel,
        guiaCambioSaldo: state.fondoCambioGuia,
        guiaCantReposiciones: state.guiaCantReposiciones,
        guiaCantUsos: state.guiaCantUsos,
        guiaTotalReposiciones: state.guiaTotalReposiciones,
        guiaTotalUsos: state.guiaTotalUsos,
        sesionCambioInicial: sesion?.cambioInicial,
        sesionArqueo: sesion?.arqueoCierre,
        sesionNotaCierre: sesion?.notaCierre,
        sesionAbiertaAt: sesion?.abiertaAt,
        sesionCerradaAt: sesion?.cerradaAt,
        resumenSesiones: state.consolidado && !state.sinSesiones
            ? _resumenPorSesion(state)
            : const [],
        devueltoEfectivo: _devuelto(state, transferencia: false),
        devueltoTransferencia: _devuelto(state, transferencia: true),
        lineasDevueltoDespues: [for (final d in state.devueltoDespues) d.linea],
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo generar el PDF: $e')));
    }
  }

  /// Hoja de cierre de la sesión elegida: una A4 con el arqueo arriba y el
  /// detalle por alumno abajo. Es el mismo papel que sale solo al cerrar caja,
  /// así que el jefe puede reimprimirlo si al operario no le salió.
  Future<void> _exportarHojaCierre(
    BuildContext context,
    CierreCajaState state,
  ) async {
    final sesion = state.sesionSeleccionada;
    if (sesion == null) return;
    try {
      // Se recarga en vez de armarlo desde el estado: es una consulta acotada a
      // la sesión y garantiza que el papel diga lo mismo que diría el cierre.
      final datos = await cargarDatosCierreSesion(
        sesionIds: {sesion.id},
        finanzasRepo: ref.read(finanzasRepositoryProvider),
        egresosRepo: ref.read(egresosRepositoryProvider),
      );
      await PdfService.generarHojaCierreSesionPdf(
        sesion: sesion,
        datos: datos,
        turno: turnoDeSesion(sesion),
        emitidoPor: state.alcanceLabel,
        guiaCambioSaldo: state.fondoCambioGuia,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No se pudo generar la hoja: $e')));
    }
  }

  Future<void> _nuevaJornadaVisual(BuildContext context) async {
    await ref.read(cierreCajaProvider.notifier).avanzarANuevaJornadaVisual();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Nueva jornada lista. Solo cambió la vista; el historial sigue intacto.',
        ),
      ),
    );
  }

  void _abrirDetalleBucket(
    BuildContext context,
    CierreCajaState state,
    String bucket,
  ) {
    final isEfectivo = bucket == 'efectivo';
    // Se agrupa sobre TODOS los ingresos y después se proyecta la parte de este
    // medio: así un cobro mixto muestra acá solo lo que entró por este medio y la
    // suma de las filas sigue dando el bruto de la tarjeta.
    final ingresos = cobrosDeMedio(
      state.ingresosTurno,
      transferencia: !isEfectivo,
    );
    // Todos los egresos del turno para ese medio (retiros + otros).
    final egresos = state.egresosTurno
        .where((e) => esTransferenciaCaja(e.medioPago) != isEfectivo)
        .toList();
    final accent = isEfectivo ? _efectivoColor : _transferColor;
    final icon = isEfectivo
        ? Icons.payments_outlined
        : Icons.swap_horiz_rounded;
    final titulo = isEfectivo ? 'EFECTIVO' : 'TRANSFERENCIA';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, controller) => _DetalleBucketSheet(
          accent: accent,
          icon: icon,
          titulo: titulo,
          ingresos: ingresos,
          egresos: egresos,
          scrollController: controller,
          onEliminarRetiro: (r) async {
            Navigator.of(context).pop();
            await _eliminarRetiroCajaPorEgreso(context, r);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(cierreCajaProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white60 : Colors.black54;
    final modoJefe = ref.watch(adminAuthProvider).esModoJefe;
    // Sin modo jefe, solo Cobros: el operario ve su cierre como siempre.
    final sectores = sectoresDelCierre(modoJefe: modoJefe);
    final sector = sectores.contains(_sector) ? _sector : SectorDelCierre.cobros;
    final esCobros = sector == SectorDelCierre.cobros;
    // Una sola vez: la usan el contador y la lista, y agrupar dos veces por build
    // sería trabajo repetido en cada scroll.
    final movimientos = _movimientosUnificados(state);

    ref.listen(adminAuthProvider, (prev, next) {
      if (prev == null) return;
      if (prev.modoJefe && !next.modoJefe) {
        ref.read(cierreCajaProvider.notifier).aplicarRestriccionOperativa();
      } else if (prev.modoJefe != next.modoJefe) {
        ref.read(cierreCajaProvider.notifier).refrescarManual();
      }
    });
    // Lo dispara la sincronización cuando bajó algo nuevo, no una persona: en
    // silencio, para que la pantalla no parpadee.
    ref.listen<int>(operationalSyncRevisionProvider, (prev, next) {
      if (prev != next) {
        ref.read(cierreCajaProvider.notifier).refrescarEnSilencio();
      }
    });

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF0D0B14), const Color(0xFF0A0A0A)]
                : [const Color(0xFFF8F9FA), const Color(0xFFE9ECEF)],
          ),
        ),
        child: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: Colors.transparent,
                elevation: 0,
                title: Text(
                  'CIERRE DE CAJA',
                  style: GoogleFonts.oswald(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                    color: _gold,
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: 'Recargar',
                    icon: state.cargando
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _gold,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded, color: _gold),
                    onPressed: state.cargando
                        ? null
                        : () {
                            // ENTRADAS lee su propia cuenta: también vuelve a leer
                            // (las cajas, las fiestas del día y lo sin cargo).
                            ref.invalidate(cajasDeEntradasDeLaFiestaProvider);
                            ref.invalidate(fiestasDeEntradasDelDiaProvider);
                            ref.invalidate(cajaDeEntregasDeLaFiestaProvider);
                            ref.read(cierreCajaProvider.notifier).refrescarManual();
                          },
                  ),
                  if (modoJefe)
                    IconButton(
                      tooltip: 'Nueva jornada (solo visual)',
                      icon: const Icon(
                        Icons.event_available_rounded,
                        color: _gold,
                      ),
                      onPressed: state.cargando
                          ? null
                          : () => _nuevaJornadaVisual(context),
                    ),
                  const SizedBox(width: 4),
                ],
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (sectores.length > 1) ...[
                        _selectorSector(sectores, sector, isDark),
                        const SizedBox(height: 14),
                      ],
                      if (sector == SectorDelCierre.barra)
                        SectorBarraDelCierre(isDark: isDark, diaDelCierre: state.dia)
                      else if (sector == SectorDelCierre.entradas) ...[
                        // Por día, como COBROS (6.9.10).
                        _selectorDia(
                          context,
                          state,
                          isDark,
                          muted,
                          puedeCambiarDia: modoJefe,
                        ),
                        const SizedBox(height: 14),
                        SectorEntradasDelCierre(isDark: isDark, diaDelCierre: state.dia),
                      ] else ...[
                      _selectorDia(
                        context,
                        state,
                        isDark,
                        muted,
                        puedeCambiarDia: modoJefe,
                      ),
                      const SizedBox(height: 14),
                      if (modoJefe) ...[
                        _selectorSesiones(state, isDark),
                        const SizedBox(height: 10),
                        _botonSinSesiones(state),
                        if (state.sinSesiones) ...[
                          const SizedBox(height: 10),
                          _selectorTurnoSinSesiones(state),
                        ],
                      ] else
                        _sesionOperativaChip(state, isDark, muted),
                      const SizedBox(height: 14),
                      if (!state.consolidado && !state.sinSesiones) ...[
                        const GuiaCambioSection(),
                        if (modoJefe) ...[
                          const SizedBox(height: 10),
                          const NotaCierreSesionSection(),
                        ],
                      ],
                      if (state.anuladasSinVer.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _avisoAnulados(state),
                      ],
                      if (state.error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Aviso: ${state.error}',
                          style: const TextStyle(
                            color: Colors.orange,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: KeyedSubtree(
                          key: ValueKey(
                            '${state.sinSesiones ? 'sin' : (state.sesionSeleccionadaId ?? 'dia')}_'
                            '${state.turno.slug}_'
                            '${state.dia.toIso8601String()}',
                          ),
                          child: _bucketsRow(context, state, isDark),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _resumenLine(state, muted),
                      ],
                    ],
                  ),
                ),
              ),
              // Los movimientos y la barra de abajo (REGISTRAR RETIRO, PDF) son de Cobros.
              if (esCobros) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Row(
                    children: [
                      Container(width: 3, height: 14, color: _gold),
                      const SizedBox(width: 8),
                      Text(
                        state.sinSesiones
                            ? 'MOVIMIENTOS SIN SESIÓN'
                            : state.consolidado
                            ? 'MOVIMIENTOS DEL DÍA'
                            : 'MOVIMIENTOS DE LA SESIÓN',
                        style: GoogleFonts.oswald(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          color: _gold,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        // Filas mostradas, no líneas de pago: un cobro de plan +
                        // mora es un ítem, aunque en la base sean 4 registros.
                        '${movimientos.length} ítem(s)',
                        style: TextStyle(
                          fontSize: 11,
                          color: muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (state.ingresosTurno.isEmpty && state.egresosTurno.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _emptyState(state, muted, isDark),
                )
              else
                SliverList.list(
                  children: movimientos
                      .map((m) => _movimientoTile(context, m, isDark, muted))
                      .toList(),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: esCobros ? _bottomBar(context, state, isDark) : null,
    );
  }

  /// COBROS · BARRA · ENTRADAS, arriba del cierre (solo en modo jefe).
  Widget _selectorSector(List<SectorDelCierre> sectores, SectorDelCierre elegido, bool isDark) {
    return SegmentedButton<SectorDelCierre>(
      key: const Key('cierre_sector'),
      showSelectedIcon: false,
      segments: [
        for (final s in sectores)
          ButtonSegment(
            value: s,
            label: Text(
              s.nombre,
              key: Key('cierre_sector_${s.name}'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
          ),
      ],
      selected: {elegido},
      onSelectionChanged: (s) => setState(() => _sector = s.first),
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.selected) ? _gold.withValues(alpha: 0.2) : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.selected)
              ? _gold
              : (isDark ? Colors.white54 : Colors.black54),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: _gold.withValues(alpha: 0.45))),
      ),
    );
  }

  Widget _selectorDia(
    BuildContext context,
    CierreCajaState state,
    bool isDark,
    Color muted, {
    required bool puedeCambiarDia,
  }) {
    final txt = ArTime.formatFechaLarga(state.dia);
    final esHoy = ArTime.mismoDia(state.dia, ArTime.nowAr());
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: puedeCambiarDia ? () => _elegirDia(context, state.dia) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: (isDark ? Colors.white : Colors.black).withValues(
              alpha: 0.04,
            ),
            border: Border.all(color: _gold.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              const Icon(Icons.calendar_month_outlined, size: 18, color: _gold),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DÍA',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      esHoy ? '$txt · HOY' : txt,
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!puedeCambiarDia) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Solo jornada de hoy (modo operativo)',
                        style: TextStyle(fontSize: 10, color: muted),
                      ),
                    ],
                  ],
                ),
              ),
              if (puedeCambiarDia)
                const Icon(
                  Icons.edit_calendar_outlined,
                  size: 18,
                  color: _gold,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _selectorSesiones(CierreCajaState state, bool isDark) {
    const allKey = '__all__';
    final value = state.sinSesiones
        ? allKey
        : state.consolidado
        ? allKey
        : (state.sesionSeleccionadaId ??
              (state.sesionesDia.isEmpty
                  ? allKey
                  : state.sesionesDia.first.id));
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey(
              'sesion_${state.sinSesiones}_${state.consolidado}_'
              '${state.sesionSeleccionadaId ?? allKey}',
            ),
            initialValue: value,
            decoration: InputDecoration(
              labelText: state.sinSesiones
                  ? 'Sesión de caja (vista sin sesiones)'
                  : 'Sesión de caja',
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
            items: [
              const DropdownMenuItem(
                value: allKey,
                child: Text('Día completo · todas las sesiones'),
              ),
              for (final s in state.sesionesDia)
                DropdownMenuItem(
                  value: s.id,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          esOperadorModoJefeId(s.operadorId)
                              ? [
                                  kOperadorModoJefeNombre,
                                  ArTime.formatHora(s.abiertaAt),
                                ].join(' · ')
                              : [
                                  s.operadorNombre ?? 'Operario',
                                  s.etiqueta ?? 'Turno',
                                  ArTime.formatHora(s.abiertaAt),
                                ].join(' · '),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (s.notaCierreHumana != null) ...[
                        const SizedBox(width: 8),
                        const Tooltip(
                          message: 'Esta sesión tiene una nota',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.sticky_note_2_outlined,
                                size: 15,
                                color: Color(0xFFFFB020),
                              ),
                              SizedBox(width: 3),
                              Text(
                                'nota',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFFFB020),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      // El turno que nadie cerró tiene que distinguirse del que
                      // se cerró y arqueó: es el dato por el que el jefe entra
                      // acá. No se pierde ningún cobro, pero se ve.
                      if (s.cierreAutomatico) ...[
                        const SizedBox(width: 8),
                        Tooltip(
                          message: s.notaCierre ?? 'Cerrada por el sistema',
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 15,
                                color: Colors.orangeAccent,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'cerrada automáticamente · sin arqueo',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.orangeAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
            onChanged: state.cargando || state.sinSesiones
                ? null
                : (id) {
                    if (id == null) return;
                    final notifier = ref.read(cierreCajaProvider.notifier);
                    if (id == allKey) {
                      notifier.setConsolidado();
                    } else {
                      notifier.setSesion(id);
                    }
                  },
          ),
        ),
        if (!state.consolidado &&
            !state.sinSesiones &&
            state.sesionSeleccionadaId != null) ...[
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Eliminar sesión',
            color: Colors.redAccent,
            onPressed: state.cargando
                ? null
                : () => _eliminarSesionSeleccionada(context, state),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ],
    );
  }

  Widget _botonSinSesiones(CierreCajaState state) {
    final activo = state.sinSesiones;
    return Align(
      alignment: Alignment.centerLeft,
      child: FilterChip(
        selected: activo,
        avatar: Icon(
          activo ? Icons.history_toggle_off : Icons.history,
          size: 18,
          color: activo ? Colors.black : _gold,
        ),
        label: Text(
          activo ? 'SIN SESIONES (activo)' : 'SIN SESIONES',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.6,
            fontSize: 12,
            color: activo ? Colors.black : null,
          ),
        ),
        selectedColor: _gold,
        checkmarkColor: Colors.black,
        onSelected: state.cargando
            ? null
            : (v) => ref
                  .read(cierreCajaProvider.notifier)
                  .setSinSesiones(activo: v),
      ),
    );
  }

  Widget _selectorTurnoSinSesiones(CierreCajaState state) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in [TurnoCaja.manana, TurnoCaja.tarde, TurnoCaja.dia])
          ChoiceChip(
            label: Text(t.labelCorto),
            selected: state.turno == t,
            onSelected: state.cargando
                ? null
                : (sel) {
                    if (!sel) return;
                    ref.read(cierreCajaProvider.notifier).setTurno(t);
                  },
          ),
      ],
    );
  }

  Widget _sesionOperativaChip(CierreCajaState state, bool isDark, Color muted) {
    final sesion = state.sesionSeleccionada;
    final accent = switch (state.turno) {
      TurnoCaja.manana => const Color(0xFFE8A317),
      TurnoCaja.tarde => const Color(0xFF6C63FF),
      TurnoCaja.dia => _gold,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TU SESIÓN DE CAJA',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            color: muted,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: accent.withValues(alpha: 0.65),
              width: 1.5,
            ),
            color: accent.withValues(alpha: isDark ? 0.2 : 0.14),
          ),
          child: Column(
            children: [
              Text(
                state.alcanceLabel.toUpperCase(),
                style: GoogleFonts.oswald(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                sesion == null
                    ? 'No hay sesión activa'
                    : 'Abrió ${ArTime.formatFechaHora(sesion.abiertaAt)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: accent.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Solo movimientos ligados a esta sesión',
                style: TextStyle(fontSize: 10, color: muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bucketsRow(BuildContext context, CierreCajaState state, bool isDark) {
    final cantEgEfectivo = state.egresosTurno
        .where((e) => !esTransferenciaCaja(e.medioPago))
        .length;
    final cantEgTransf = state.egresosTurno
        .where((e) => esTransferenciaCaja(e.medioPago))
        .length;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _bucketCard(
              context: context,
              isDark: isDark,
              label: 'EFECTIVO',
              accent: _efectivoColor,
              icon: Icons.payments_outlined,
              ingresoBruto: state.efectivoBruto,
              egresosBruto: state.egresosEfectivo,
              devuelto: _devuelto(state, transferencia: false),
              neto: state.efectivoNeto,
              cantEgresos: cantEgEfectivo,
              onTap: () => _abrirDetalleBucket(context, state, 'efectivo'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _bucketCard(
              context: context,
              isDark: isDark,
              label: 'TRANSFERENCIA',
              accent: _transferColor,
              icon: Icons.swap_horiz_rounded,
              ingresoBruto: state.transferenciaBruta,
              egresosBruto: state.egresosTransferencia,
              devuelto: _devuelto(state, transferencia: true),
              neto: state.transferenciaNeta,
              cantEgresos: cantEgTransf,
              onTap: () => _abrirDetalleBucket(context, state, 'transferencia'),
            ),
          ),
        ],
      ),
    );
  }

  /// Lo devuelto de este cajón con la caja abierta (6.9.13), de un medio.
  static double _devuelto(CierreCajaState state, {required bool transferencia}) =>
      state.devoluciones
          .where((d) => d.esTransferencia == transferencia)
          .fold(0.0, (s, d) => s + d.monto);

  Widget _bucketCard({
    required BuildContext context,
    required bool isDark,
    required String label,
    required Color accent,
    required IconData icon,
    required double ingresoBruto,
    required double egresosBruto,
    double devuelto = 0,
    required double neto,
    required int cantEgresos,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
                color: accent.withValues(alpha: isDark ? 0.10 : 0.07),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(icon, color: accent, size: 18),
                      ),
                      const SizedBox(width: 8),
                      // En un celular "TRANSFERENCIA" no entra a lo ancho: se achica
                      // apenas, en vez de partirse en "TRANSFERE / NCIA".
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    // Un solo renglón, siempre: el monto se achica para entrar. Sin
                    // esto, la tarjeta (que mide su alto antes de achicarlo) guardaba
                    // lugar para dos renglones y en el celular quedaba medio vacía.
                    child: Text(
                      neto.toCurrency(),
                      maxLines: 1,
                      softWrap: false,
                      style: GoogleFonts.oswald(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : Colors.black,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Ingresos: ${ingresoBruto.toCurrency()}',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: (isDark ? Colors.white : Colors.black).withValues(
                          alpha: 0.55,
                        ),
                      ),
                    ),
                  ),
                  if (egresosBruto > 0)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Egresos: −${egresosBruto.toCurrency()}'
                        '${cantEgresos > 1 ? '  ($cantEgresos egresos)' : ''}',
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _redAccent,
                        ),
                      ),
                    )
                  else
                    Text(
                      'Sin egresos',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                  // Lo devuelto con la caja abierta (6.9.13): salió de este
                  // cajón. No es un egreso ni resta de lo cobrado.
                  if (devuelto > 0.004)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Devuelto: −${devuelto.toCurrency()}',
                        key: Key('devuelto_$label'),
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _redAccent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _resumenLine(CierreCajaState state, Color muted) {
    final post = state.anuladoPostCierre;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.account_balance_wallet_outlined, size: 14, color: muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                // El monto no se parte: en un celular el "$" quedaba al final de un
                // renglón y el número en el siguiente.
                'TOTAL NETO · ${state.alcanceLabel.toUpperCase()}: '
                '${state.totalNeto.toCurrency().replaceAll(' ', ' ')}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                  color: muted,
                ),
              ),
            ),
          ],
        ),
        // El arqueo se guardó con lo que se contó ese día, anulado incluido.
        // Esta línea explica la diferencia sin tocar lo que se contó.
        if (post.hayAlgo) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.remove_circle_outline,
                size: 14,
                color: Colors.orangeAccent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Anulado después del cierre: ${post.total.toCurrency()}'
                  '${post.efectivo > 0.004 && post.transferencia > 0.004 ? ' (efectivo ${post.efectivo.toCurrency()} · transferencia ${post.transferencia.toCurrency()})' : post.transferencia > 0.004 ? ' (transferencia)' : ' (efectivo)'}'
                  '. El arqueo guardado lo incluye.',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.orangeAccent,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (state.devoluciones.isNotEmpty) ...[
          const SizedBox(height: 8),
          _devolucionesDeLaCaja(state.devoluciones),
        ],
        // Lo devuelto con la caja ya cerrada (6.9.13): la caja queda como
        // cerró, y esto lo cuenta.
        for (final d in state.devueltoDespues) ...[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.undo_rounded,
                size: 14,
                color: Colors.orangeAccent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${d.linea}. La caja queda como cerró.',
                  key: Key('devuelto_despues_${d.renglonId}'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.orangeAccent,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// DEVOLUCIONES (6.9.13): lo devuelto con la caja abierta. Salió de este
  /// cajón, así que resta de lo que tiene que haber; lo cobrado no cambia.
  Widget _devolucionesDeLaCaja(List<DevolucionEnLaCaja> devoluciones) {
    final total = devoluciones.fold(0.0, (s, d) => s + d.monto);
    return Container(
      key: const Key('devoluciones_de_la_caja'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: _redAccent.withValues(alpha: 0.08),
        border: Border.all(color: _redAccent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'DEVOLUCIONES · −${total.toCurrency()}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
              color: _redAccent,
            ),
          ),
          const SizedBox(height: 4),
          for (final d in devoluciones)
            Text(
              '−${d.monto.toCurrency()} · ${d.queYDeQuien} · '
              '${d.medioEnPalabras} · ${ArTime.formatHora(d.creada)}',
              style: const TextStyle(fontSize: 12, color: _redAccent),
            ),
          const SizedBox(height: 4),
          const Text(
            'Salió de este cajón: resta de lo que tiene que haber.',
            style: TextStyle(fontSize: 11, color: _redAccent),
          ),
        ],
      ),
    );
  }

  /// "El jefe anuló 1 cobro de esta sesión: …", hasta que alguien lo cierra.
  Widget _avisoAnulados(CierreCajaState state) {
    final texto = textoAvisoAnulados(
      state.anuladasSinVer,
      delDia: state.consolidado,
    );
    if (texto == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: Colors.orangeAccent.withValues(alpha: 0.12),
        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: Colors.orangeAccent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$texto. Los totales ya no lo cuentan.',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Entendido',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => ref
                .read(cierreCajaProvider.notifier)
                .descartarAvisoAnulados(),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(CierreCajaState state, Color muted, bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inbox_rounded,
              size: 56,
              color: muted.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 12),
            Text(
              state.sinSesiones
                  ? 'Sin movimientos sin sesión en este turno'
                  : state.consolidado
                  ? 'Sin movimientos en las sesiones del día'
                  : 'Sin movimientos en esta sesión',
              style: GoogleFonts.oswald(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
                color: muted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              state.sinSesiones
                  ? 'Acá se listan cobros del build viejo (sin sesion_caja_id).'
                  : state.consolidado
                  ? 'Elegí otro día o verificá las sesiones abiertas.'
                  : 'Los cobros deben estar ligados a la sesión seleccionada.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
          ],
        ),
      ),
    );
  }

  /// Lista unificada y ordenada por hora descendente para la sección "Movimientos".
  ///
  /// Los ingresos van **agrupados por cobro**: un pago de plan + mora escribe 4-5
  /// filas con el mismo alumno y la misma hora, y acá se muestran como una sola.
  /// Los egresos no se agrupan: cada retiro y cada gasto es un movimiento propio.
  List<_Movimiento> _movimientosUnificados(CierreCajaState state) {
    final lista = <_Movimiento>[];
    for (final c in agruparIngresosPorCobro(state.ingresosTurno)) {
      lista.add(_Movimiento.ingreso(c));
    }
    for (final r in state.retirosTurno) {
      lista.add(_Movimiento.retiroCaja(r));
    }
    for (final e in state.otrosEgresosTurno) {
      lista.add(_Movimiento.otroEgreso(e));
    }
    lista.sort((a, b) => b.fecha.compareTo(a.fecha));
    return lista;
  }

  Widget _movimientoTile(
    BuildContext context,
    _Movimiento m,
    bool isDark,
    Color muted,
  ) {
    final Color accent;
    final IconData icon;
    switch (m.kind) {
      case _MovKind.ingreso:
        // El mixto va primero: su medioPago es 'MIXTO' y caería en efectivo.
        if (m.esMixto) {
          accent = _mixtoColor;
          icon = Icons.call_split_rounded;
        } else if (esTransferenciaCaja(m.medioPago)) {
          accent = _transferColor;
          icon = Icons.swap_horiz_rounded;
        } else {
          accent = _efectivoColor;
          icon = Icons.payments_outlined;
        }
      case _MovKind.retiroCaja:
        accent = _redAccent;
        icon = Icons.south_west_rounded;
      case _MovKind.otroEgreso:
        accent = const Color(0xFFCA6F1E);
        icon = Icons.receipt_long_outlined;
    }
    final hora = ArTime.formatHora(m.fecha);
    final montoTxt = m.kind == _MovKind.ingreso
        ? m.monto.toCurrency()
        : '−${m.monto.toCurrency()}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.03),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: accent, size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Solo el nombre va Flexible: el chip se mide primero y se
                      // queda entero, y si la ventana aprieta es el nombre el
                      // que recorta con `…`. Un apellido a medias se sigue
                      // reconociendo; media sigla de colegio, no.
                      Flexible(
                        child: Text(
                          m.titulo,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if ((m.institucion ?? '').trim().isNotEmpty) ...[
                        const SizedBox(width: 6),
                        _chipInstitucion(m.institucion!, muted, isDark),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      hora,
                      if ((m.medioPago ?? '').isNotEmpty) m.medioPago!,
                      if (m.subtitulo != null) m.subtitulo!,
                    ].join(' · '),
                    style: TextStyle(fontSize: 11, color: muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // Tercera línea solo en los mixtos. El subtítulo de arriba es
                  // de una sola línea con ellipsis: meter el desglose ahí lo
                  // cortaría justo cuando más importa.
                  if (m.esMixto)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '${m.montoEfectivo!.toCurrency()} efectivo  +  '
                        '${m.montoTransferencia!.toCurrency()} transferencia',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              montoTxt,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: accent,
              ),
            ),
            if (m.kind == _MovKind.retiroCaja &&
                (m.retiroParaEliminar?.id ?? '').length == 36)
              IconButton(
                tooltip: 'Eliminar retiro',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: muted,
                  size: 20,
                ),
                onPressed: () {
                  final e = m.retiroParaEliminar;
                  if (e != null) _eliminarRetiroCajaPorEgreso(context, e);
                },
              ),
          ],
        ),
      ),
    );
  }

  /// Menú de papeles. Dos entradas en vez de un tercer botón: la barra tiene
  /// lugar para dos y agregar uno más dejaría los rótulos ilegibles en pantallas
  /// angostas.
  Widget _botonPdf(BuildContext context, CierreCajaState state) {
    final sinMovimientos =
        state.ingresosTurno.isEmpty && state.egresosTurno.isEmpty;
    // La hoja de cierre necesita una apertura y un cierre concretos: el alcance
    // consolidado del día no los tiene.
    final puedeHoja =
        !state.sinSesiones &&
        !state.consolidado &&
        state.sesionSeleccionadaId != null;
    final puedeTicket = !sinMovimientos;
    final puedeAbrirMenu = puedeHoja || puedeTicket;

    final rotuloTicket = state.sinSesiones
        ? 'PDF · SIN SESIÓN'
        : state.consolidado
        ? 'PDF · DÍA'
        : 'PDF · SESIÓN';

    return PopupMenuButton<String>(
      enabled: puedeAbrirMenu,
      tooltip: 'Papeles',
      position: PopupMenuPosition.over,
      onSelected: (v) {
        if (v == 'hoja') {
          _exportarHojaCierre(context, state);
        } else {
          _exportarPdf(context, state);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: 'hoja',
          enabled: puedeHoja,
          child: const ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.description_outlined, size: 20),
            title: Text('Hoja de cierre'),
            subtitle: Text('1 hoja A4 completa'),
          ),
        ),
        PopupMenuItem<String>(
          value: 'ticket',
          enabled: puedeTicket,
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.receipt_long_outlined, size: 20),
            title: const Text('Ticket detallado'),
            subtitle: Text(rotuloTicket),
          ),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(
            color: puedeAbrirMenu ? _gold : _gold.withValues(alpha: 0.3),
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.picture_as_pdf_rounded,
              size: 18,
              color: puedeAbrirMenu ? _gold : _gold.withValues(alpha: 0.4),
            ),
            const SizedBox(width: 8),
            Text(
              'PAPELES',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
                color: puedeAbrirMenu ? _gold : _gold.withValues(alpha: 0.4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(BuildContext context, CierreCajaState state, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF101010) : Colors.white,
        border: Border(top: BorderSide(color: _gold.withValues(alpha: 0.25))),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      child: Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed:
                  state.sinSesiones ||
                      state.consolidado ||
                      state.sesionSeleccionadaId == null
                  ? null
                  : () => _abrirRegistrarRetiro(context),
              icon: const Icon(Icons.south_west_rounded, size: 18),
              label: const Text(
                'REGISTRAR RETIRO',
                style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: _botonPdf(context, state)),
        ],
      ),
    );
  }
}

/// Colegio del alumno, al lado del nombre en la fila del movimiento.
///
/// Una sesión mezcla varias instituciones —siete en una tarde normal—, así que
/// sin esto la única forma de saber de dónde salió la plata es reconocer al
/// alumno de memoria.
///
/// Va gris neutro a propósito: en esta pantalla el color significa medio de pago
/// (verde efectivo, violeta transferencia, naranja mixto) y teñir el chip
/// rompería esa lectura. Y va acá arriba y no en el renglón de conceptos porque
/// ese renglón se corta con `…` justo en los cobros más cargados —mora, recargo,
/// varias cuotas—, que son los que más ganas dan de saber de qué colegio son.
Widget _chipInstitucion(
  String texto,
  Color muted,
  bool isDark,
) => ConstrainedBox(
  // El colegio más largo de la base mide 20 caracteres y entra holgado. El tope
  // es contra un nombre cargado con la mano: que se corte el chip, no la fila.
  constraints: const BoxConstraints(maxWidth: 150),
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: muted.withValues(alpha: 0.25)),
    ),
    child: Text(
      texto.trim().toUpperCase(),
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.5,
        color: muted,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  ),
);

enum _MovKind { ingreso, retiroCaja, otroEgreso }

class _Movimiento {
  final DateTime fecha;
  final double monto;
  final String titulo;
  final String? subtitulo;
  final String? medioPago;
  final _MovKind kind;

  /// Solo ingresos: colegio del alumno, como chip al lado del nombre. Los retiros
  /// y los egresos lo dejan en `null` — no pertenecen a ninguna institución.
  final String? institucion;

  /// Solo [retiroCaja]: permite anular el egreso desde la lista (PIN admin).
  final Egreso? retiroParaEliminar;

  /// Solo ingresos **mixtos**: cuánto entró por cada medio. Se muestran en una
  /// tercera línea. `null` en los cobros de un solo medio, que siguen de dos
  /// líneas y compactos.
  final double? montoEfectivo;
  final double? montoTransferencia;

  bool get esMixto => montoEfectivo != null && montoTransferencia != null;

  const _Movimiento({
    required this.fecha,
    required this.monto,
    required this.titulo,
    required this.kind,
    this.subtitulo,
    this.medioPago,
    this.institucion,
    this.retiroParaEliminar,
    this.montoEfectivo,
    this.montoTransferencia,
  });

  /// Un cobro completo: el alumno es el título y los conceptos el subtítulo.
  ///
  /// Al revés de como estaba (concepto arriba, alumno abajo), porque ahora la fila
  /// representa a una persona que pagó una vez, no a una línea del plan.
  factory _Movimiento.ingreso(CobroAgrupado c) => _Movimiento(
    fecha: c.fecha,
    monto: c.monto,
    titulo: c.alumno,
    subtitulo: c.resumenConceptos,
    medioPago: c.medioUnico ?? 'MIXTO',
    institucion: c.institucion,
    kind: _MovKind.ingreso,
    montoEfectivo: c.esMixto ? c.montoEfectivo : null,
    montoTransferencia: c.esMixto ? c.montoTransferencia : null,
  );

  factory _Movimiento.retiroCaja(Egreso e) => _Movimiento(
    fecha: e.fecha ?? ArTime.nowUtc(),
    monto: e.monto,
    titulo: e.proveedorVisible ?? 'Retiro de caja',
    subtitulo: 'Retiro de caja',
    medioPago: e.medioPago,
    kind: _MovKind.retiroCaja,
    retiroParaEliminar: e,
  );

  /// Gastos ya guardados en [egresos] (p. ej. personal): mismo registro que Finanzas.
  factory _Movimiento.otroEgreso(Egreso e) => _Movimiento(
    fecha: e.fecha ?? ArTime.nowUtc(),
    monto: e.monto,
    titulo: e.proveedorVisible ?? 'Egreso',
    subtitulo: (e.categoria ?? '').trim().isEmpty ? 'Egreso' : e.categoria,
    medioPago: e.medioPago,
    kind: _MovKind.otroEgreso,
  );
}

class _DetalleBucketSheet extends StatelessWidget {
  final Color accent;
  final IconData icon;
  final String titulo;

  /// Cobros ya proyectados a este medio: cada uno trae solo su parte.
  final List<CobroAgrupado> ingresos;

  /// Todos los egresos del bucket (retiros formales + otros). Solo los de
  /// categoría [kCategoriaRetiroCaja] muestran el botón de eliminar.
  final List<Egreso> egresos;
  final ScrollController scrollController;
  final Future<void> Function(Egreso r)? onEliminarRetiro;

  const _DetalleBucketSheet({
    required this.accent,
    required this.icon,
    required this.titulo,
    required this.ingresos,
    required this.egresos,
    required this.scrollController,
    this.onEliminarRetiro,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white60 : Colors.black54;
    final totalIng = ingresos.fold<double>(0, (s, c) => s + c.monto);
    final totalEg = egresos.fold<double>(0, (s, e) => s + e.monto);
    final neto = totalIng - totalEg;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141414) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Center(
            child: Container(
              width: 48,
              height: 4,
              decoration: BoxDecoration(
                color: muted.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: GoogleFonts.oswald(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: accent,
                      ),
                    ),
                    Text(
                      'NETO ${neto.toCurrency()}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (ingresos.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Sin ingresos en este bucket.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            )
          else ...[
            Text('INGRESOS', style: _headerStyle(accent)),
            const SizedBox(height: 6),
            ...ingresos.map((i) => _filaIngreso(i, muted, isDark)),
          ],
          const SizedBox(height: 14),
          if (egresos.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'Sin egresos en este bucket.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            )
          else ...[
            Text('EGRESOS', style: _headerStyle(const Color(0xFFE74C3C))),
            const SizedBox(height: 6),
            ...egresos.map(
              (e) => _filaEgreso(e, muted, isDark, onEliminarRetiro),
            ),
          ],
        ],
      ),
    );
  }

  TextStyle _headerStyle(Color color) => TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w900,
    letterSpacing: 1.5,
    color: color,
  );

  Widget _filaIngreso(CobroAgrupado c, Color muted, bool isDark) {
    // El "(mixto)" no es adorno: acá el monto es solo la parte de este medio, y
    // sin el aviso no se entiende por qué no coincide con el recibo del alumno.
    final nombre = c.parteDeMixto ? '${c.alumno} (mixto)' : c.alumno;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        nombre,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if ((c.institucion ?? '').trim().isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _chipInstitucion(c.institucion!, muted, isDark),
                    ],
                  ],
                ),
                Text(
                  '${ArTime.formatHora(c.fecha)} · ${c.resumenConceptos}',
                  style: TextStyle(fontSize: 11, color: muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            c.monto.toCurrency(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filaEgreso(
    Egreso e,
    Color muted,
    bool isDark,
    Future<void> Function(Egreso)? onEliminarRetiro,
  ) {
    final hora = e.fecha != null ? ArTime.formatHora(e.fecha!) : '—';
    final esRetiroFormal = (e.categoria ?? '').trim() == kCategoriaRetiroCaja;
    final cat = (e.categoria ?? '').trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.proveedorVisible ??
                      (esRetiroFormal ? 'Retiro de caja' : 'Egreso'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$hora · ${e.medioPago ?? '—'}${cat.isNotEmpty ? ' · $cat' : ''}',
                  style: TextStyle(fontSize: 11, color: muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (esRetiroFormal && onEliminarRetiro != null && e.id.length == 36)
            IconButton(
              tooltip: 'Eliminar retiro',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: Color(0xFFE74C3C),
              ),
              onPressed: () => onEliminarRetiro(e),
            ),
          Text(
            '−${e.monto.toCurrency()}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: Color(0xFFE74C3C),
            ),
          ),
        ],
      ),
    );
  }
}
