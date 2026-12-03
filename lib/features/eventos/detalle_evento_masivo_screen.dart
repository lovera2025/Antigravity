import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../common/widgets/admin_gate.dart';
import '../common/providers/admin_provider.dart';
import '../caja_sesiones/providers/app_role_provider.dart';
import '../caja_sesiones/services/caja_auto_sync_service.dart';

import '../../models/evento.dart';
import '../../models/contrato_alumno.dart';
import '../../models/lugar_visto.dart';

import '../../models/nota_operativa_contrato.dart';
import '../../models/silla_puerta.dart';
import '../../models/sillas_reparto.dart';
import '../../models/sorteo_mesas_registro.dart';
import '../../models/plano_evento.dart';
import '../plano/plano_evento_screen.dart';
import '../plano/repositories/mesas_movimientos_repository.dart';
import '../plano/services/historial_sorteo.dart';
import '../plano/services/mesa_nueva_sola.dart';
import '../plano/services/mesa_nueva_sola_de_la_app.dart';
import 'repositories/entrega_por_excepcion_de_la_app.dart';
import 'repositories/entregas_por_excepcion_repository.dart';
import 'services/entrega_por_excepcion.dart';
import 'services/retiro_entradas.dart' show RetiroEntradas;
import 'widgets/marca_de_excepcion.dart';
import '../../models/excepcion_de_entrega.dart';
import '../plano/services/cambios_de_mesa.dart';
import '../plano/services/mesa_que_da_el_jefe.dart';
import '../plano/services/mesas_nuevas_al_fondo.dart';
import '../plano/widgets/cambio_de_mesa_dialogs.dart';
import '../plano/repositories/planos_evento_repository.dart';
import '../plano/services/plano_para_sortear.dart';
import '../plano/services/sorteo_con_plano.dart';
import '../plano/widgets/ver_el_orden_dialog.dart';
import '../../core/utils/uuid_utils.dart';
import '../common/services/pdf_service.dart';
import '../common/services/planilla_dj_pdf.dart';
import '../common/utils/quien_opera.dart';
import '../common/utils/solo_jefe.dart';
import '../common/utils/subir_ya.dart';
import '../../core/services/sync_engine.dart';
import 'repositories/notas_operativas_contrato_repository.dart';
import 'repositories/sillas_reparto_repository.dart';
import 'repositories/lugares_vistos_repository.dart';
import 'repositories/sorteos_mesas_repository.dart';

import '../common/utils/currency_extensions.dart';
import '../common/utils/currency_input_formatter.dart';
import 'repositories/eventos_repository.dart';
import 'repositories/contratos_repository.dart';
import '../../core/utils/ar_time.dart';
import '../../core/utils/pago_interes_mora.dart';
import 'services/baja_temporal.dart';
import 'services/calculadora_financiera.dart';
import 'services/cronograma_cuotas_utils.dart';
import 'services/cobro_mora_resolver.dart';
import 'services/despues_de_guardar_cobro.dart';
import 'services/filtro_mesas_sillas.dart';
import 'services/filtro_mora_masivos.dart';
import 'services/lugares_al_sorteo.dart';
import 'services/mora_congelada.dart';
import 'services/mora_cuota_calculator.dart';
import 'services/mora_concepto_rotulo.dart';
import 'services/recibo_de_un_cobro.dart';
import 'services/mora_tracked_origen.dart';
import 'services/cobro_abono_acumulado.dart';
import 'services/concepto_pago_display.dart';
import 'services/cobro_masivo_conceptos_pdf.dart';
import 'services/mesas_extra_utils.dart';
import 'services/pago_para_sorteo.dart';
import 'services/registro_sorteo.dart';
import 'services/reparto_de_sillas.dart';
import 'services/respaldo_sorteo.dart';
import 'services/salon_mesas.dart';
import 'services/sorteo_del_cartel.dart';
import 'services/sorteo_mesas_motor.dart';
import 'services/ultimos_sorteados.dart';
import '../../core/services/connectivity_service.dart';
import '../recepcion/repositories/invitados_repository.dart';
import '../recepcion/repositories/sillas_puerta_repository.dart';
import '../recepcion/services/lista_puerta.dart';
import '../recepcion/services/puerta_al_dia.dart';
import 'services/planilla_delegado_archivos.dart';
import 'utils/evento_presentacion.dart';
import 'widgets/acompanantes_musica_dialog.dart';
import 'widgets/link_del_delegado_ventana.dart';
import '../../models/mesa_extra_item.dart';
import 'widgets/celda_mesa_alumno.dart';
import 'widgets/dar_mesa_a_todos_dialog.dart';
import 'widgets/chip_dar_mesa.dart';
import 'widgets/chip_mesas_sillas.dart';
import 'widgets/grupo_fiesta_toolbar.dart';
import 'widgets/sorteo_mesas_dialog.dart';
import 'widgets/dialogo_seleccion_cuotas_plan.dart';
import 'widgets/contratos_firmados_bulk_dialog.dart';
import 'widgets/deshacer_sorteo_dialog.dart';
import 'widgets/modal_alumno_premium.dart';
import 'widgets/mesas_y_sillas_del_contrato.dart' show FichaParaReabrir;
import 'pdf/comprobante_devolucion_pdf.dart'
    show abrirComprobanteDeDevolucionProvider;
import 'repositories/devoluciones_repository.dart';
import 'services/sacar_mesas_de_la_app.dart'
    show fiestaParaElComprobante, sacarMesasProvider;
import 'widgets/nota_operativa_bottom_sheet.dart';
import 'widgets/opciones_planilla_sorteo_dialog.dart';
import 'widgets/perdonar_mora_alumno_dialog.dart';
import 'widgets/congelar_mora_dialog.dart';
import 'widgets/reparto_sillas_dialog.dart';
import 'retiro_entradas_screen.dart';
import '../delegado/datos/link_del_delegado.dart';
import '../delegado/delegado_providers.dart';
import '../entradas/datos/config_entradas.dart' show ConfigEntradas;
import '../entradas/providers/entradas_providers.dart';
import '../mi_empresa/providers/finanzas_provider.dart';

/// Evita dispose de controllers mientras el route del diálogo aún se desmonta.
void _deferDisposeTextControllers(Iterable<TextEditingController> controllers) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in controllers) {
        c.dispose();
      }
    });
  });
}

class DetalleEventoMasivoScreen extends ConsumerStatefulWidget {
  final Evento evento;

  /// Abrir ya la revisión de lo que mandaron los delegados (6.8.0). Así se
  /// llega desde la alerta del Centro de Comando.
  final bool abrirLoDelDelegado;

  const DetalleEventoMasivoScreen({
    super.key,
    required this.evento,
    this.abrirLoDelDelegado = false,
  });

  @override
  ConsumerState<DetalleEventoMasivoScreen> createState() =>
      _DetalleEventoMasivoScreenState();
}

class _DetalleEventoMasivoScreenState
    extends ConsumerState<DetalleEventoMasivoScreen> {
  bool _isLoading = true;
  bool _ocultarMontos = false;
  late DateTime _fechaEventoActual;
  List<ContratoAlumno> _alumnos = [];
  int _itemsRenderizados = 50;
  final ScrollController _lazyScrollController = ScrollController();

  /// Suma de pagos `interes_mora` por contrato (local) para mostrar mora pendiente.
  Map<String, double> _moraCobradaPorContrato = {};

  /// Mora cobrada solo en el período vigente (desde el último pago de cuota base).
  Map<String, double> _moraCobradaPeriodoPorContrato = {};

  /// Notas operativas locales por contrato (no sincronizan; no contables).
  Map<String, NotaOperativaContrato> _notasOperativasPorContrato = {};

  /// Dónde eligió cada familia sus sillas extra (`sillas_reparto`).
  Map<String, SillasReparto> _repartosPorContrato = {};

  /// Las sillas que se sumaron la noche de la fiesta, en la puerta
  /// (`sillas_puerta`, 6.4.0), vigentes y quitadas. Solo se muestran: no
  /// cambian la cuenta, el sorteo ni la planilla.
  Map<String, List<SillaPuerta>> _sillasPuertaPorContrato = {};

  /// Filtro "Sillas a confirmar": solo los que tienen que elegir.
  bool _soloSillasAConfirmar = false;

  /// Las familias a las que se les entregó algo por excepción, con el PIN del
  /// jefe (v88, 2-dic-2026), con su marca (ámbar mientras deben, verde cuando
  /// terminaron de pagar). Solo las que tienen una. Solo se muestra.
  Map<String, ExcepcionDeLaFamilia> _excepcionesPorContrato = {};

  /// La fiesta ya tiene su plano: en la columna Mesa, los números se tocan y
  /// lo abren con la familia resaltada.
  bool _fiestaTienePlano = false;

  /// DAR MESA A TODOS se está abriendo: un segundo toque no abre otro cartel.
  bool _abriendoDarMesa = false;

  /// Las mesas y sillas de cada alumno con lo que pagó de cada cosa, leído de
  /// sus pagos ([ExtrasSegunPago]). Es lo que muestra la columna Mesa antes del
  /// sorteo y lo que filtra el chip "Mesas y sillas".
  Map<String, ExtrasSegunPago> _extrasPorContrato = {};

  /// Lo que `SalonMesas.avisos` marcó de cada alumno (precio distinto, sillas
  /// de más, gente que no entra): el filtro "Para revisar".
  Map<String, List<String>> _avisosPorContrato = {};

  /// Filtro del chip "Mesas y sillas".
  FiltroExtras _filtroExtras = FiltroExtras.todos;

  /// Aviso del motor cuando baja algo de la otra PC: el reparto de sillas que
  /// eligió la otra PC aparece al instante, en cuanto baja.
  StreamSubscription<Set<String>>? _cambiosSub;

  /// Arrastre de mora abierto por cuota, reconstruido del historial de pagos.
  /// El tracked es un solo número en la ficha; esto dice de qué cuotas salió.
  /// Se calcula una vez por carga (no en cada rebuild de la grilla).
  Map<String, List<MoraPendientePreviaDetalle>> _arrastreMoraPorContrato = {};

  /// Si [_arrastreMoraPorContrato] ya se reconstruyó una vez. Antes de eso,
  /// toda ficha con mora parecería sin explicar (ver [_fichasSinExplicar]).
  bool _arrastreMoraCargado = false;

  /// Lo que la ficha de cada alumno no explica cuota por cuota, para el filtro
  /// "Revisar la ficha" (6.1.0). Vacío hasta que se reconstruyó el arrastre.
  Map<String, double> get _fichasSinExplicar {
    if (!_arrastreMoraCargado) return const {};
    return {
      for (final a in _alumnos)
        if (a.moraPendienteTracked > 0.01)
          a.id: MoraTrackedOrigen.sinExplicar(
            tracked: a.moraPendienteTracked,
            origen: _arrastreMoraPorContrato[a.id] ?? const [],
          ),
    };
  }

  /// Cuántos alumnos del evento (bajas incluidas) tienen la ficha sin
  /// explicar, para el menú del filtro de mora.
  String _textoFichasARevisar() {
    final sinExplicar = _fichasSinExplicar;
    final n = _alumnos.where((a) => (sinExplicar[a.id] ?? 0) > 0.01).length;
    if (!_arrastreMoraCargado) return 'revisando…';
    return n == 0 ? 'ninguno' : (n == 1 ? '1 alumno' : '$n alumnos');
  }

  String _busquedaAlumno = '';
  String? _cursoDivisionFiltro;
  FiltroMora _filtroMora = FiltroMora.todos;
  bool _ordenAlfabetico = true;
  bool _modoSeleccionContratos = false;
  final Set<String> _idsSeleccionContratos = {};
  RealtimeChannel? _realtimeChannel;

  /// Hay una copia de los números de mesa guardada al deshacer: el menú ofrece
  /// restaurarla.
  bool _hayRespaldoSorteo = false;

  @override
  void initState() {
    super.initState();
    _lazyScrollController.addListener(() {
      if (_lazyScrollController.position.pixels >=
          _lazyScrollController.position.maxScrollExtent - 200) {
        if (_itemsRenderizados < _alumnos.length) {
          setState(() {
            _itemsRenderizados += 50;
          });
        }
      }
    });
    _fechaEventoActual = widget.evento.fechaEvento;
    _cargarPreferenciaOcultarMontos();
    _fetchDatos();
    _cargarRespaldoSorteo();
    _setupRealtime();
    if (widget.abrirLoDelDelegado) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _abrirLinkDeLosDelegados();
      });
    }
    _cambiosSub = ref.read(syncEngineProvider).cambiosBajadosStream.listen((
      tablas,
    ) {
      if (tablas.contains('sillas_reparto')) unawaited(_cargarRepartosSillas());
      if (tablas.contains('sillas_puerta')) unawaited(_cargarSillasDeLaPuerta());
      if (tablas.contains('planos_evento')) unawaited(_cargarSiHayPlano());
      // Un cobro que bajó de la otra PC cambia qué está pagado (y la marca de
      // lo entregado por excepción, que pasa a verde cuando ya no debe).
      if (tablas.contains('pagos_contrato_alumno') ||
          tablas.contains('entregas_por_excepcion')) {
        unawaited(_cargarPagosExtras());
      }
    });
  }

  void _setupRealtime() {
    // Local-first: no refrescar desde cambios remotos automáticos.
  }

  @override
  void dispose() {
    _cambiosSub?.cancel();
    _realtimeChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _cargarPreferenciaOcultarMontos() async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'ocultarMontos_${widget.evento.id}';
    if (mounted) {
      setState(() {
        _ocultarMontos = prefs.getBool(key) ?? false;
      });
    }
  }

  Future<void> _guardarPreferenciaOcultarMontos(bool valor) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'ocultarMontos_${widget.evento.id}';
    await prefs.setBool(key, valor);
  }

  // El botón "Auditar y Sincronizar DB" y su `_forzarAuditoriaInteligente` se
  // retiraron el 2026-09-02. Ver la nota en ContratosRepository: recalculaba
  // los saldos del evento entero desde la copia LOCAL de los pagos y subía el
  // resultado, así que una PC desactualizada publicaba su atraso como si fuera
  // una decisión — fue lo que revivió una mora ya perdonada por el jefe.
  //
  // `recalcularProgresoContrato` sigue en pie: ahí el mismo cálculo está bien
  // usado, sobre un contrato puntual y justo después de persistir sus pagos.

  Future<void> _fetchDatos({bool cargaSilenciosa = false}) async {
    if (!cargaSilenciosa) setState(() => _isLoading = true);

    try {
      final repo = ref.read(contratosRepositoryProvider);

      // Carga inmediata desde base de datos local SQLite (Offline-First)
      final alumnos = await repo.getByEvento(widget.evento.id);
      final moraMap = await _cargarMoraHistorialMap(repo, alumnos);
      final moraPeriodoMap = await _cargarMoraPeriodoMap(repo, alumnos);
      if (mounted) {
        _aplicarSnapshotAlumnos(
          alumnos,
          moraMap,
          moraCobradaPeriodoPorContrato: moraPeriodoMap,
          isLoading: false,
        );
      }
      await _cargarNotasOperativas();
      unawaited(
        repo.reconciliarMesasLegacyPendientesEvento(widget.evento.id).then((n) {
          if (n > 0 && mounted) _refreshAlumnos();
        }),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error al cargar datos: $e')));
      }
      debugPrint('Error al cargar datos en DetalleEvento: $e');
      if (mounted && !cargaSilenciosa) setState(() => _isLoading = false);
    }
  }

  Future<Map<String, double>> _cargarMoraHistorialMap(
    ContratosRepository repo,
    List<ContratoAlumno> alumnos,
  ) => repo.sumMoraCobradaHistorialPorContratos(
    alumnos.map((e) => e.id).toList(),
  );

  Future<Map<String, double>> _cargarMoraPeriodoMap(
    ContratosRepository repo,
    List<ContratoAlumno> alumnos,
  ) => repo.sumMoraCobradaPeriodoPorContratos(alumnos);

  /// Aplica lista + mora cobrada y reconstruye la UI en un solo paso.
  void _aplicarSnapshotAlumnos(
    List<ContratoAlumno> alumnos,
    Map<String, double> moraCobradaPorContrato, {
    Map<String, double>? moraCobradaPeriodoPorContrato,
    bool? isLoading,
  }) {
    if (!mounted) return;
    setState(() {
      _alumnos = alumnos;
      _moraCobradaPorContrato = moraCobradaPorContrato;
      if (moraCobradaPeriodoPorContrato != null) {
        _moraCobradaPeriodoPorContrato = moraCobradaPeriodoPorContrato;
      }
      if (isLoading != null) _isLoading = isLoading;
    });
    _cargarArrastreMora(alumnos);
  }

  /// Reconstruye el arrastre por cuota de los que tienen mora en ficha.
  /// Una sola consulta de pagos para todo el evento; el replay corre acá y no
  /// en el build para no rehacerlo en cada rebuild.
  Future<void> _cargarArrastreMora(List<ContratoAlumno> alumnos) async {
    final conTracked =
        alumnos.where((a) => a.moraPendienteTracked > 0.01).toList();
    if (conTracked.isEmpty) {
      if (mounted &&
          (_arrastreMoraPorContrato.isNotEmpty || !_arrastreMoraCargado)) {
        setState(() {
          _arrastreMoraPorContrato = {};
          _arrastreMoraCargado = true;
        });
      }
      return;
    }
    try {
      final repo = ref.read(contratosRepositoryProvider);
      final pagos = await repo.getPagosForContratoIds(
        conTracked.map((a) => a.id).toList(),
      );
      final pagosPorContrato = <String, List<Map<String, dynamic>>>{};
      for (final p in pagos) {
        final id = p['contrato_alumno_id'] as String?;
        if (id == null) continue;
        pagosPorContrato.putIfAbsent(id, () => []).add(p);
      }
      final out = <String, List<MoraPendientePreviaDetalle>>{};
      for (final a in conTracked) {
        final detalle = MoraTrackedOrigen.inferir(
          contratoBase: a,
          pagos: pagosPorContrato[a.id] ?? const [],
          trackedMonto: a.moraPendienteTracked,
          recorte: MoraOrigenRecorte.loQueQueda,
        );
        if (detalle.isNotEmpty) out[a.id] = detalle;
      }
      if (!mounted) return;
      setState(() {
        _arrastreMoraPorContrato = out;
        _arrastreMoraCargado = true;
      });
    } catch (e) {
      debugPrint('⚠️ Error al reconstruir arrastre de mora: $e');
    }
  }

  /// Actualización optimista de un contrato (p. ej. inmediatamente post-cobro).
  void _patchAlumnoLocal(
    String contratoId,
    ContratoAlumno actualizado, {
    double moraCobradaExtra = 0,
  }) {
    final index = _alumnos.indexWhere((a) => a.id == contratoId);
    if (index == -1 || !mounted) return;
    setState(() {
      if (moraCobradaExtra > 0.01) {
        _moraCobradaPorContrato[contratoId] =
            (_moraCobradaPorContrato[contratoId] ?? 0.0) + moraCobradaExtra;
        _moraCobradaPeriodoPorContrato[contratoId] =
            (_moraCobradaPeriodoPorContrato[contratoId] ?? 0.0) +
            moraCobradaExtra;
      }
      _alumnos[index] = actualizado;
    });
  }

  /// Refresh ligero: solo recarga la lista desde DB sin auditoría.
  Future<void> _refreshAlumnos() async {
    try {
      final repo = ref.read(contratosRepositoryProvider);
      final alumnos = await repo.getByEvento(widget.evento.id);
      final moraMap = await _cargarMoraHistorialMap(repo, alumnos);
      final moraPeriodoMap = await _cargarMoraPeriodoMap(repo, alumnos);
      if (mounted) {
        _aplicarSnapshotAlumnos(
          alumnos,
          moraMap,
          moraCobradaPeriodoPorContrato: moraPeriodoMap,
        );
      }
      await _cargarNotasOperativas();
    } catch (e) {
      debugPrint('⚠️ Error en _refreshAlumnos: $e');
    }
  }

  Future<void> _cargarNotasOperativas() async {
    if (!mounted) return;
    final ids = _alumnos.map((e) => e.id).toList();
    final repo = ref.read(notasOperativasContratoRepositoryProvider);
    final map = ids.isEmpty
        ? <String, NotaOperativaContrato>{}
        : await repo.obtenerPorContratoIds(ids);
    if (!mounted) return;
    setState(() => _notasOperativasPorContrato = map);
    await _cargarRepartosSillas();
    await _cargarSillasDeLaPuerta();
    await _cargarPagosExtras();
    await _cargarSiHayPlano();
  }

  /// Las sillas de la puerta de esta fiesta, de la base de esta PC. Si no se
  /// pueden leer, la grilla queda sin esa línea.
  Future<void> _cargarSillasDeLaPuerta() async {
    if (!mounted) return;
    try {
      final todas = await ref
          .read(sillasPuertaRepositoryProvider)
          .delEvento(widget.evento.id);
      final porContrato = <String, List<SillaPuerta>>{};
      for (final s in todas) {
        porContrato.putIfAbsent(s.contratoAlumnoId, () => []).add(s);
      }
      if (mounted) setState(() => _sillasPuertaPorContrato = porContrato);
    } catch (e) {
      debugPrint('Las sillas de la puerta no se pudieron leer: $e');
    }
  }

  /// Las vigentes de [contratoId] que se sumaron en la puerta.
  int _sumadasEnLaPuerta(String contratoId) =>
      (_sillasPuertaPorContrato[contratoId] ?? const <SillaPuerta>[])
          .where((s) => s.vigente)
          .fold(0, (n, s) => n + s.cantidad);

  /// Si la fiesta tiene plano, según la base de esta PC. Si no se puede leer,
  /// la grilla queda como siempre, sin el salto al plano.
  Future<void> _cargarSiHayPlano() async {
    if (!mounted) return;
    try {
      final plano = await ref
          .read(planosEventoRepositoryProvider)
          .obtener(widget.evento.id);
      final tiene = plano?.armadoONull != null;
      if (!mounted || tiene == _fiestaTienePlano) return;
      setState(() => _fiestaTienePlano = tiene);
    } catch (e) {
      debugPrint('⚠️ No se pudo leer si la fiesta tiene plano: $e');
    }
  }

  /// El Historial de las mesas, para leer: los sorteos, los cambios con motivo,
  /// las mesas fijas y libres, y lo que se tocó a mano. Para deshacer un cambio
  /// hay que abrirlo desde el plano, que es donde se ve cómo queda.
  Future<void> _abrirHistorialMesas() async {
    try {
      final eventoId = widget.evento.id;
      final registros =
          await ref.read(sorteosMesasRepositoryProvider).delEvento(eventoId);
      final movimientos = await ref
          .read(mesasMovimientosRepositoryProvider)
          .delEvento(eventoId);
      final plano =
          await ref.read(planosEventoRepositoryProvider).obtener(eventoId);
      if (!mounted) return;
      await mostrarHistorialSorteo(
        context: context,
        historial: HistorialSorteo.armar(
          registros: registros,
          movimientos: movimientos,
          config: plano?.config ?? ConfigPlano.vacia,
          alumnos: _alumnos,
        ),
        // El porqué de cada familia (6.7.1) lo ve solo el jefe.
        onVerElPorque: plano?.config.frente == null
            ? null
            : () => mostrarElOrden(
                  context,
                  orden: plano!.config.frente!,
                  alumnos: _alumnos,
                ),
        soloJefe: !ref.read(esRolJefeProvider),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir el historial: $e')),
      );
    }
  }

  /// El plano del salón. Con [alumnoId], abre con esa familia resaltada; con
  /// [imprimir], abre preguntando cómo se imprime (PLANILLAS → Plano impreso).
  ///
  /// Si el plano se cierra por COBRAR de una mesa adicional "a confirmar"
  /// (6.9.2), devuelve a quién cobrarle y acá se abre **el cobro de siempre**.
  Future<void> _abrirPlano({String? alumnoId, bool imprimir = false}) async {
    final alCerrar = await Navigator.of(context).push(
      MaterialPageRoute<Object?>(
        builder: (_) => PlanoEventoScreen(
          evento: widget.evento,
          resaltarAlumnoId: alumnoId,
          imprimirAlAbrir: imprimir,
        ),
      ),
    );
    if (!mounted) return;
    await _cargarSiHayPlano();
    if (!mounted || alCerrar is! CobrarDesdeElPlano) return;
    final aQuien =
        _alumnos.where((a) => a.id == alCerrar.alumnoId).firstOrNull;
    if (aQuien != null) await _mostrarModalPagoAlumno(aQuien);
  }

  /// Lo cargado y lo pagado de mesas y sillas de cada alumno, y los avisos del
  /// salón. Sale de los pagos, en la base de esta PC: no consulta la nube.
  ///
  /// Si falla, la grilla queda sin esos datos (la columna Mesa dice lo cargado,
  /// sin pagos): no es motivo para no mostrar la lista.
  Future<void> _cargarPagosExtras() async {
    if (!mounted) return;
    final alumnos = List<ContratoAlumno>.from(_alumnos);
    try {
      final crudos = alumnos.isEmpty
          ? <String, List<Map<String, dynamic>>>{}
          : await _pagosPorContrato(
              ref.read(contratosRepositoryProvider),
              alumnos,
            );
      final extras = extrasPorAlumno(alumnos, pagosPorAlumno(alumnos, crudos));
      final avisos = <String, List<String>>{};
      for (final a in SalonMesas.avisos(alumnos, pagosPorContrato: crudos)) {
        (avisos[a.alumnoId] ??= []).add(a.detalle);
      }
      if (!mounted) return;
      setState(() {
        _extrasPorContrato = extras;
        _avisosPorContrato = avisos;
      });
      await _cargarExcepciones(alumnos, crudos);
    } catch (e) {
      debugPrint('⚠️ No se pudieron leer los pagos de mesas y sillas: $e');
    }
  }

  /// La marca de lo entregado por excepción (2-dic-2026), con los pagos que ya
  /// se leyeron: **la misma cuenta que el freno de la entrega**
  /// (`RetiroEntradas.deudaDe`, `EntregarPorExcepcion.estadoDe`). Si falla, sin
  /// marcas: es solo para mirar.
  Future<void> _cargarExcepciones(
    List<ContratoAlumno> alumnos,
    Map<String, List<Map<String, dynamic>>> pagos,
  ) async {
    try {
      final filas = alumnos.isEmpty
          ? const <String, List<ExcepcionDeEntrega>>{}
          : await ref
              .read(entregasPorExcepcionRepositoryProvider)
              .deContratos([for (final a in alumnos) a.id]);
      final marcas = <String, ExcepcionDeLaFamilia>{};
      for (final a in alumnos) {
        final suyas = filas[a.id];
        if (suyas == null || suyas.isEmpty) continue;
        final e = EntregarPorExcepcion.estadoDe(
          suyas,
          deuda: RetiroEntradas.deudaDe(
            a,
            pagos: pagos[a.id] ?? const [],
            moraCobradaHistorial: _moraCobradaPorContrato[a.id] ?? 0.0,
          ),
        );
        if (e.hay) marcas[a.id] = e;
      }
      if (!mounted) return;
      setState(() => _excepcionesPorContrato = marcas);
    } catch (e) {
      debugPrint('⚠️ No se pudieron leer las entregas por excepción: $e');
    }
  }

  Future<void> _cargarRepartosSillas() async {
    if (!mounted) return;
    final ids = _alumnos.map((e) => e.id).toList();
    final map = ids.isEmpty
        ? <String, SillasReparto>{}
        : await ref.read(sillasRepartoRepositoryProvider).obtenerPorContratoIds(ids);
    if (!mounted) return;
    setState(() => _repartosPorContrato = map);
  }

  /// El selector de la columna Mesa: dónde van las sillas extra de un alumno.
  /// Solo escribe `sillas_reparto`; la cuenta del alumno no se toca.
  Future<void> _elegirSillas(ContratoAlumno alumno) async {
    final guardado = _repartosPorContrato[alumno.id];
    final elegida = await mostrarRepartoSillasDialog(
      context: context,
      alumno: alumno,
      guardado: guardado,
    );
    if (elegida == null || !mounted) return;
    try {
      final checkpoint = DateTime.now().toUtc();
      final guardado = await ref.read(sillasRepartoRepositoryProvider).guardar(
            contratoAlumnoId: alumno.id,
            sillasPrincipal: elegida.principal,
            sillasExtra: SalonMesas.sillasExtra(alumno),
            mesas: SalonMesas.mesas(alumno),
            hechoPor: quienOpera(ref),
          );
      await _cargarRepartosSillas();
      // Arriba ya: así la otra PC lo ve en segundos, sin esperar su ciclo.
      final subio = await subirYa(
        ref.read(syncEngineProvider),
        tabla: 'sillas_reparto',
        registroId: guardado.id,
        desde: checkpoint,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sillas de ${alumno.nombreAlumno}: ${elegida.texto}'
            '${subio ? '' : ' (guardado en esta PC; sube cuando vuelva la conexión)'}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se guardó el reparto de sillas: $e')),
      );
    }
  }

  Future<void> _eliminarEvento() async {
    final hasAccess = await AdminGate.check(context, ref);
    if (!hasAccess) return;

    final alumnosActivosEl = _alumnos
        .where((a) => !a.nombreAlumno.startsWith('[BAJA]'))
        .toList();
    final double saldoAlEliminar = alumnosActivosEl.fold(
      0,
      (sum, a) => sum + a.saldoDeudor,
    );
    final bool tieneDeudaAlEliminar = saldoAlEliminar > 0.01;

    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: tieneDeudaAlEliminar
                ? Colors.deepOrangeAccent
                : Colors.redAccent,
            width: 2,
          ),
        ),
        title: Row(
          children: [
            Icon(
              tieneDeudaAlEliminar
                  ? Icons.warning_amber_rounded
                  : Icons.delete_forever_rounded,
              color: tieneDeudaAlEliminar
                  ? Colors.deepOrangeAccent
                  : Colors.redAccent,
              size: 28,
            ),
            const SizedBox(width: 12),
            Text(
              tieneDeudaAlEliminar ? '¡SALDO PENDIENTE!' : 'ATENCIÓN TITÁN',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        content: Text(
          tieneDeudaAlEliminar
              ? 'Este evento tiene ${saldoAlEliminar.toCurrency()} de saldo sin cobrar de alumnos activos. Al eliminarlo, esta deuda desaparecerá del Dashboard. ¿Estás seguro?'
              : 'El evento se ocultará de la lista de eventos activos. Los ingresos y egresos de esta fiesta se conservan en Mi Empresa para tu historial financiero.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'CANCELAR',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tieneDeudaAlEliminar
                  ? Colors.deepOrangeAccent
                  : Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tieneDeudaAlEliminar ? 'ELIMINAR CON DEUDA' : 'ELIMINAR AHORA',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      if (!mounted) return;

      setState(() => _isLoading = true);
      final repo = ref.read(eventosRepositoryProvider);

      try {
        await repo.actualizarEstado(widget.evento.id, EstadoEvento.cancelado);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Evento dado de baja. Los movimientos siguen en Mi Empresa.',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          Navigator.pop(context, true);
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error al eliminar: $e')));
        }
      }
    }
  }

  Future<void> _finalizarEvento() async {
    final hasAccess = await AdminGate.check(context, ref);
    if (!hasAccess) return;

    final alumnosActivos = _alumnos
        .where((a) => !a.nombreAlumno.startsWith('[BAJA]'))
        .toList();
    final double saldoPendiente = alumnosActivos.fold(
      0,
      (sum, a) => sum + a.saldoDeudor,
    );
    final bool tieneDeuda = saldoPendiente > 0.01;

    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: tieneDeuda ? Colors.orangeAccent : Colors.greenAccent,
            width: 2,
          ),
        ),
        title: Row(
          children: [
            Icon(
              tieneDeuda ? Icons.warning_amber_rounded : Icons.verified_rounded,
              color: tieneDeuda ? Colors.orangeAccent : Colors.greenAccent,
              size: 28,
            ),
            const SizedBox(width: 12),
            Text(
              tieneDeuda ? 'ATENCIÓN: DEUDA ACTIVA' : 'FINALIZAR EVENTO',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        content: Text(
          tieneDeuda
              ? 'Este evento aún tiene ${saldoPendiente.toCurrency()} de saldo pendiente. Al finalizarlo, este monto DEJARÁ de figurar en tu capital activo del Dashboard. ¿Deseas archivarlo de todos modos?'
              : '¡Ciclo completado! No hay saldos pendientes. El evento se archivará y dejará de contar como capital cautivo en el Dashboard.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'CANCELAR',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: tieneDeuda
                  ? Colors.orangeAccent
                  : Colors.greenAccent,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              tieneDeuda ? 'FINALIZAR CON DEUDA' : 'FINALIZAR AHORA',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      if (!mounted) return;
      setState(() => _isLoading = true);
      final repo = ref.read(eventosRepositoryProvider);
      try {
        await repo.actualizarEstado(widget.evento.id, EstadoEvento.finalizado);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('¡Evento finalizado con éxito!'),
              backgroundColor: Colors.green,
            ),
          );
          Navigator.pop(context, true);
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error al finalizar: $e')));
        }
      }
    }
  }

  Future<void> _editarFecha() async {
    final hasAccess = await AdminGate.check(context, ref);
    if (!hasAccess) return;

    if (!mounted) return;
    final nuevaFecha = await showDatePicker(
      context: context,
      initialDate: _fechaEventoActual,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFFD4AF37),
              onPrimary: Colors.black,
              surface: Color(0xFF1E1E1E),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (nuevaFecha != null &&
        nuevaFecha.isAtSameMomentAs(_fechaEventoActual) == false) {
      setState(() => _isLoading = true);
      try {
        final repo = ref.read(eventosRepositoryProvider);
        await repo.actualizarFecha(widget.evento.id, nuevaFecha);
        if (mounted) {
          setState(() {
            _fechaEventoActual = nuevaFecha;
            _isLoading = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Fecha actualizada correctamente'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al actualizar fecha: $e'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(contratosMutationTickProvider, (prev, next) {
      if (prev != null && prev != next) {
        _refreshAlumnos();
      }
    });

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryGold = const Color(0xFFD4AF37);
    final screenW = MediaQuery.sizeOf(context).width;
    final layoutCompactScreen = screenW < 1520;
    final modoJefe = ref.watch(adminAuthProvider).esModoJefe;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        toolbarHeight: layoutCompactScreen ? 48 : kToolbarHeight,
        title: Text(
          (widget.evento.cliente?.nombreCompleto ?? 'DETALLE MASIVO')
              .toUpperCase(),
          style: TextStyle(
            fontSize: layoutCompactScreen ? 12 : 14,
            letterSpacing: 1,
          ),
        ),
        backgroundColor: Colors.transparent,
        actions: [
          if (!_isLoading && modoJefe) ...[
            IconButton(
              icon: const Icon(
                Icons.edit_calendar_outlined,
                color: Colors.blueAccent,
              ),
              onPressed: _editarFecha,
              tooltip: 'Editar Fecha',
            ),
            IconButton(
              icon: const Icon(
                Icons.check_circle_outline_rounded,
                color: Colors.greenAccent,
              ),
              onPressed: _finalizarEvento,
              tooltip: 'Finalizar Evento',
            ),
            IconButton(
              icon: const Icon(
                Icons.delete_forever_outlined,
                color: Colors.redAccent,
              ),
              onPressed: _eliminarEvento,
              tooltip: 'Eliminar',
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),

      body: Stack(
        children: [
          Positioned.fill(
            child: Container(color: Theme.of(context).scaffoldBackgroundColor),
          ),
          Positioned(
            top: -50,
            right: -50,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    primaryGold.withValues(alpha: isDark ? 0.03 : 0.05),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                if (!_isLoading && modoJefe) _buildMetricsPanel(),
                Expanded(child: _buildAlumnosTab()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // FAB ya está definido inline en el build method

  Widget _buildMetricsPanel() {
    final alumnosActivos = _alumnos
        .where((a) => !a.nombreAlumno.startsWith('[BAJA]'))
        .toList();
    final totalPactado = alumnosActivos.fold<double>(
      0,
      (sum, a) => sum + a.montoTotalPactado,
    );
    final saldoPendiente = alumnosActivos.fold<double>(
      0,
      (sum, a) => sum + a.saldoDeudor,
    );
    // `pactado − saldo` es lo abonado **al plan**, gross y antes de descuento.
    // No es plata que entró: deja afuera la mora cobrada y el costo por
    // transferencia. En el Dashboard "recaudado" es `SUM(transacciones)`, que sí
    // es caja, así que el rótulo no puede ser el mismo.
    final abonadoPlan = totalPactado - saldoPendiente;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    // Misma línea que el tab alumnos: laptops 1366×768 y similares.
    final layoutCompact = screenW < 1520;

    final labelStyle = TextStyle(
      fontSize: layoutCompact ? 8.5 : 10,
      fontWeight: FontWeight.bold,
      color: Colors.grey,
    );
    final totalPactadoStyle = TextStyle(
      fontWeight: FontWeight.w900,
      fontSize: layoutCompact ? 13 : 16,
    );
    final montoGrandeStyle = TextStyle(
      fontWeight: FontWeight.w900,
      fontSize: layoutCompact ? 15 : 20,
    );

    return Container(
      margin: EdgeInsets.symmetric(
        horizontal: layoutCompact ? 8 : 24,
        vertical: layoutCompact ? 2 : 8,
      ),
      padding: EdgeInsets.all(layoutCompact ? 8 : 20),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.blue.withValues(alpha: 0.1)
            : Colors.blue.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(layoutCompact ? 14 : 24),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('TOTAL PACTADO', style: labelStyle),
              Row(
                children: [
                  Text(
                    _ocultarMontos ? '***' : totalPactado.toCurrency(),
                    style: totalPactadoStyle,
                  ),
                  SizedBox(width: layoutCompact ? 4 : 12),
                  IconButton(
                    visualDensity: layoutCompact
                        ? VisualDensity.compact
                        : VisualDensity.standard,
                    padding: layoutCompact ? EdgeInsets.zero : null,
                    constraints: layoutCompact
                        ? const BoxConstraints(minWidth: 36, minHeight: 36)
                        : null,
                    icon: Icon(
                      _ocultarMontos ? Icons.visibility_off : Icons.visibility,
                      color: Colors.grey,
                      size: layoutCompact ? 18 : 20,
                    ),
                    onPressed: () {
                      setState(() {
                        _ocultarMontos = !_ocultarMontos;
                      });
                      _guardarPreferenciaOcultarMontos(_ocultarMontos);
                    },
                  ),
                ],
              ),
            ],
          ),
          Divider(height: layoutCompact ? 8 : 24),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ABONADO DEL PLAN', style: labelStyle),
                    SizedBox(height: layoutCompact ? 2 : 4),
                    Text(
                      _ocultarMontos ? '***' : abonadoPlan.toCurrency(),
                      style: montoGrandeStyle.copyWith(color: Colors.green),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('SALDO PENDIENTE', style: labelStyle),
                    SizedBox(height: layoutCompact ? 2 : 4),
                    Text(
                      _ocultarMontos ? '***' : saldoPendiente.toCurrency(),
                      style: montoGrandeStyle.copyWith(color: Colors.amber),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Los alumnos que el operador está mirando: curso + búsqueda, sin mora.
  /// La regla vive en `filtro_mora_masivos.dart` para que la comparta la
  /// planilla y para que un test la pueda fijar.
  bool _pasaCursoYBusqueda(ContratoAlumno a) => cumpleCursoYBusqueda(
    a,
    cursoDivision: _cursoDivisionFiltro,
    busqueda: _busquedaAlumno,
  );

  /// El filtro de mora con el que se cuenta y se exporta.
  ///
  /// Con el chip en "Todos" igual se habla de mora: el chip cuenta a los que
  /// deben y la planilla exporta a los que deben, no a los 53 del evento.
  FiltroMora get _filtroMoraEfectivo =>
      _filtroMora.activo ? _filtroMora : FiltroMora.conMora;

  Widget _buildAlumnosTab() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool modoJefe = ref.watch(adminAuthProvider).esModoJefe;
    final bool puedeCambiarSalon = ref.watch(esRolJefeProvider);
    // DAR MESA (6.9.4): con el sorteo hecho, a quién le falta alguna mesa.
    final haySorteo = MesasNuevasAlFondo.haySorteo(_alumnos);
    final aDarMesa = _fiestaTienePlano
        ? MesaQueDaElJefe.aQuienes(_alumnos)
        : const <ContratoAlumno>[];
    final idsDarMesa = {for (final a in aDarMesa) a.id};
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_alumnos.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('No hay alumnos registrados para este evento.'),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _mostrarModalRegistrarAlumno,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('REGISTRAR ALUMNO'),
            ),
          ],
        ),
      );
    }

    final divisionesDisponibles =
        _alumnos
            .where((a) => !a.nombreAlumno.startsWith('[BAJA]'))
            .map((a) => a.cursoDivision?.trim())
            .where((v) => v != null && v.isNotEmpty)
            .cast<String>()
            .toSet()
            .toList()
          ..sort();

    // Un solo cálculo de mora por alumno, acá arriba: de acá comen el filtro,
    // el chip, cada fila de la tabla y la planilla. Es puro y sin consultas —
    // `_moraCobradaPorContrato` ya viene cargado para todo el evento en una
    // sola query de `_fetchDatos`.
    final moraPorAlumno = <String, MoraDeAlumno>{
      for (final a in _alumnos)
        a.id: MoraCuotaCalculator.moraPendienteOperativaDetallada(
          contrato: a,
          moraCobradaHistorial: _moraCobradaPorContrato[a.id] ?? 0.0,
        ),
    };
    final sinExplicar = _fichasSinExplicar;

    // El chip cuenta lo mismo que la grilla muestra y lo mismo que la planilla
    // imprime: curso, búsqueda y filtro de mora. Antes ignoraba los tres y
    // rotulaba el filtro igual, así que con "Mora no cobrada al pagar" mostraba
    // 59 · $3.530.504 cuando abajo había 18 filas por $297.788.
    final alumnosConMora = _alumnos
        .where(_pasaCursoYBusqueda)
        .where(
          (a) => cumpleFiltroMora(
            a,
            moraPorAlumno,
            _filtroMoraEfectivo,
            sinExplicar: sinExplicar,
          ),
        )
        .toList();
    final totalMoraEvento = alumnosConMora.fold<double>(
      0,
      (s, a) => s + (moraPorAlumno[a.id]?.total ?? 0),
    );

    // Acá va `_filtroMora` crudo, no el efectivo: en la grilla "Todos" significa
    // mostrar a todos, mientras que para el chip y la planilla significa "los
    // que deben mora".
    final alumnosFiltrados = _alumnos
        .where(_pasaCursoYBusqueda)
        .where(
          (a) => cumpleFiltroMora(
            a,
            moraPorAlumno,
            _filtroMora,
            sinExplicar: sinExplicar,
          ),
        )
        .where(
          (a) =>
              !_soloSillasAConfirmar ||
              RepartoDeSillas.faltaElegirConMesas(
                a,
                _repartosPorContrato[a.id],
              ),
        )
        .where(
          (a) => cumpleFiltroExtras(
            a,
            _extrasPorContrato[a.id],
            _filtroExtras,
            tieneAvisos: _avisosPorContrato.containsKey(a.id),
          ),
        )
        .toList();

    // El chip de mesas y sillas cuenta con el curso y la búsqueda puestos,
    // igual que los otros dos.
    final alumnosALaVista = _alumnos.where(_pasaCursoYBusqueda).toList();
    final conAvisos = _avisosPorContrato.keys.toSet();
    final pendientesDeExtras = alumnosALaVista
        .where(
          (a) => tieneAlgoPendienteDeExtras(
            a,
            _extrasPorContrato[a.id],
            tieneAvisos: conAvisos.contains(a.id),
          ),
        )
        .length;

    // Cuántos tienen que elegir dónde van sus sillas: el chip los cuenta con el
    // curso y la búsqueda puestos, igual que el de mora. Solo los que ya tienen
    // sus mesas: el reparto se elige con las mesas sorteadas.
    final sillasAConfirmar = _alumnos
        .where((a) => !a.esBajaTemporal)
        .where(_pasaCursoYBusqueda)
        .where(
          (a) => RepartoDeSillas.faltaElegirConMesas(
            a,
            _repartosPorContrato[a.id],
          ),
        )
        .length;

    if (_ordenAlfabetico) {
      alumnosFiltrados.sort(
        (a, b) => a.nombreAlumno.toLowerCase().compareTo(
          b.nombreAlumno.toLowerCase(),
        ),
      );
    } else {
      alumnosFiltrados.sort(
        (a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .compareTo(a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double availableWidth = constraints.maxWidth;
        // Laptops típicas 1366×768 y similares: más aire útil para tabla y toolbar.
        final bool layoutCompact = availableWidth < 1520;
        final double horizontalPad = layoutCompact
            ? 12
            : (availableWidth > 800 ? 32 : 16);
        final double tableWidth = availableWidth - (horizontalPad * 2);

        // El `DataTable` suma su propio margen a cada lado y un espacio entre
        // cada par de columnas. Si las fracciones se aplican sobre el ancho
        // completo, la tabla termina ~150px más ancha que la ventana y la
        // última columna se va de pantalla. Se descuenta antes de repartir.
        final double colSpacing = layoutCompact
            ? 10
            : (availableWidth > 1000 ? 24 : 16);
        const int kColumnasTabla = 7;
        final double innerTable =
            (tableWidth -
                    (_modoSeleccionContratos ? 52 : 0) -
                    (horizontalPad * 2) -
                    (colSpacing * (kColumnasTabla - 1)))
                .clamp(320.0, double.infinity);
        final double colAlumno = innerTable * 0.18;
        final double colTelefono = innerTable * 0.10;
        final double colAcomp = innerTable * 0.12;
        final double colMesa = innerTable * 0.08;
        final double colContrato = innerTable * 0.07;
        // Con las tres acciones de jefe adentro del menú ⋮, ACCIONES necesita
        // mucho menos ancho. Ese aire se lo lleva ESTADO DE DEUDA, que es la
        // que se lee todo el día. El piso de ACCIONES es el ancho real de sus
        // cinco íconos: por debajo de eso el último se va de la pantalla.
        final double anchoIconoFila = layoutCompact ? 34 : 40;
        // En modo jefe, dos más: el copo de nieve de la mora congelada (6.2.1)
        // y el menú ⋮.
        final double colAcciones = math.max(
          innerTable * 0.15,
          anchoIconoFila * (modoJefe ? 7 : 5) + 8,
        );
        final double colEstado = innerTable - colAcciones - colAlumno -
            colTelefono - colAcomp - colMesa - colContrato;

        final int contratosFirmados = alumnosFiltrados
            .where(
              (a) => a.contratoFirmado && !a.nombreAlumno.startsWith('[BAJA]'),
            )
            .length;

        final double tbIcon = layoutCompact ? 15.0 : 18.0;
        final EdgeInsets tbPadLg = EdgeInsets.symmetric(
          horizontal: layoutCompact ? 10 : 20,
          vertical: layoutCompact ? 6 : 12,
        );
        final EdgeInsets tbPadMd = EdgeInsets.symmetric(
          horizontal: layoutCompact ? 8 : 16,
          vertical: layoutCompact ? 6 : 12,
        );
        final double tbFs = layoutCompact ? 11.0 : 12.0;
        final double tbRadius = layoutCompact ? 12.0 : 16.0;

        final tableHeaderStyle = TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: layoutCompact ? 10 : 11,
          letterSpacing: 1,
        );

        // Las herramientas de la fiesta van a la vista, en su grupo (PLANO,
        // SORTEO, PLANILLAS y ENTRADAS). En este menú queda lo que no es de la
        // fiesta, y la lista de la puerta, trabada hasta diciembre.
        final Widget secondaryAlumnosToolbarButtons = BotonMasFiesta(
          compacto: layoutCompact,
          ordenAlfabetico: _ordenAlfabetico,
          modoSeleccion: _modoSeleccionContratos,
          onOrden: () => setState(() => _ordenAlfabetico = !_ordenAlfabetico),
          onSeleccion: () => setState(() {
            _modoSeleccionContratos = !_modoSeleccionContratos;
            if (!_modoSeleccionContratos) _idsSeleccionContratos.clear();
          }),
          onListaPuerta: _pasarListaPuerta,
        );
        final Widget grupoFiestaToolbar = GrupoFiestaToolbar(
          compacto: layoutCompact,
          esJefe: puedeCambiarSalon,
          onPlano: _abrirPlano,
          onSortear: _sortearMesas,
          onDeshacer: _deshacerSorteoMesas,
          onRestaurar: _hayRespaldoSorteo ? _restaurarSorteoAnterior : null,
          onHistorial: _abrirHistorialMesas,
          onPlanillaSorteo: _alumnos.isEmpty ? null : _generarPlanillaSorteo,
          onPlanoImpreso:
              _fiestaTienePlano ? () => _abrirPlano(imprimir: true) : null,
          onPlanillaEntrega: () => _abrirRetiroEntradas(imprimir: true),
          onPlanillaMora: alumnosConMora.isEmpty
              ? null
              : () => _exportarPlanillaMora(moraPorAlumno),
          alumnosConMora: alumnosConMora.length,
          onEntradas: _abrirRetiroEntradas,
          onAcompanantesYMusica: _abrirAcompanantesYMusica,
          onLinkDeLosDelegados: _abrirLinkDeLosDelegados,
          onParaElDj: _alumnos.isEmpty ? null : _imprimirParaElDj,
          hayParaTraer: ref.watch(avisosDelDelegadoProvider).value?.any(
                    (a) => a.eventoId == widget.evento.id,
                  ) ??
              false,
        );
        // Los contadores y REGISTRAR se llevan lo que piden; el grupo de la
        // fiesta usa lo que sobra, y si no le alcanza para los nombres muestra
        // solo los íconos. Se le reserva ese mínimo, y el lugar de MÁS.
        final double anchoMaximoPrimarios = math.max(
          160,
          availableWidth -
              (horizontalPad * 2) -
              GrupoFiestaToolbar.anchoSoloIconos(compacto: layoutCompact) -
              (layoutCompact ? 100 : 130),
        );
        final Widget primaryAlumnosToolbarButtons = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'ALUMNOS INSCRIPTOS',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: layoutCompact ? 10 : 12,
                letterSpacing: layoutCompact ? 0.7 : 1.2,
                color: Colors.grey,
              ),
            ),
            SizedBox(width: layoutCompact ? 8 : 12),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: layoutCompact ? 6 : 10,
                vertical: layoutCompact ? 2 : 4,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFD4AF37).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(layoutCompact ? 10 : 12),
                border: Border.all(
                  color: const Color(0xFFD4AF37).withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.people_alt_rounded,
                    size: layoutCompact ? 13 : 14,
                    color: const Color(0xFFD4AF37),
                  ),
                  SizedBox(width: layoutCompact ? 4 : 6),
                  Text(
                    '${alumnosFiltrados.where((a) => !a.nombreAlumno.startsWith('[BAJA]')).length}',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: layoutCompact ? 12 : 13,
                      color: const Color(0xFFD4AF37),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: layoutCompact ? 6 : 10),
            Tooltip(
              message: 'Contratos firmados / alumnos listados',
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: layoutCompact ? 6 : 10,
                  vertical: layoutCompact ? 2 : 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(layoutCompact ? 10 : 12),
                  border: Border.all(
                    color: Colors.teal.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.assignment_turned_in_outlined,
                      size: layoutCompact ? 13 : 14,
                      color: Colors.teal.shade700,
                    ),
                    SizedBox(width: layoutCompact ? 4 : 6),
                    Text(
                      '$contratosFirmados/${alumnosFiltrados.where((a) => !a.nombreAlumno.startsWith('[BAJA]')).length}',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: layoutCompact ? 12 : 13,
                        color: Colors.teal.shade800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: layoutCompact ? 6 : 10),
            _chipMoraToolbar(
              cantidad: alumnosConMora.length,
              total: totalMoraEvento,
              layoutCompact: layoutCompact,
              onExportar: () => _exportarPlanillaMora(moraPorAlumno),
            ),
            if (_alumnos.isNotEmpty) ...[
              SizedBox(width: layoutCompact ? 6 : 10),
              ChipMesasSillas(
                filtro: _filtroExtras,
                onFiltro: (f) => setState(() => _filtroExtras = f),
                pendientes: pendientesDeExtras,
                cuantos: contarPorFiltro(
                  alumnosALaVista,
                  _extrasPorContrato,
                  conAvisos,
                ),
                totales: totalesDeExtras(alumnosALaVista, _extrasPorContrato),
                compacto: layoutCompact,
              ),
            ],
            if (aDarMesa.isNotEmpty) ...[
              SizedBox(width: layoutCompact ? 6 : 10),
              ChipDarMesa(
                cantidad: aDarMesa.length,
                compacto: layoutCompact,
                onTap: puedeCambiarSalon ? _darMesaATodos : null,
              ),
            ],
            if (sillasAConfirmar > 0 || _soloSillasAConfirmar) ...[
              SizedBox(width: layoutCompact ? 6 : 10),
              _chipSillasAConfirmar(
                cantidad: sillasAConfirmar,
                layoutCompact: layoutCompact,
              ),
            ],
            SizedBox(width: layoutCompact ? 8 : 16),
            Tooltip(
              message: 'Registrar nuevo alumno',
              child: ElevatedButton.icon(
                onPressed: _mostrarModalRegistrarAlumno,
                icon: Icon(Icons.person_add_alt_1, size: tbIcon),
                label: Text(
                  layoutCompact ? 'REGISTRAR' : 'REGISTRAR ALUMNO',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: tbFs,
                    letterSpacing: 0.5,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD4AF37),
                  foregroundColor: Colors.black,
                  padding: tbPadLg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tbRadius),
                  ),
                  elevation: layoutCompact ? 2 : 4,
                ),
              ),
            ),
            SizedBox(width: layoutCompact ? 6 : 10),
            Tooltip(
              message: 'Marcar contratos firmados por alumno',
              child: ElevatedButton.icon(
                onPressed: _mostrarDialogContratosFirmados,
                icon: Icon(Icons.assignment_turned_in_outlined, size: tbIcon),
                label: Text(
                  'CONTRATOS',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: tbFs,
                    letterSpacing: 0.5,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade700,
                  foregroundColor: Colors.white,
                  padding: tbPadMd,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tbRadius),
                  ),
                  elevation: layoutCompact ? 2 : 3,
                ),
              ),
            ),
            // SELECCIÓN vive en el menú ⋮, pero CANCELAR no: un modo que se
            // prende desde un menú tiene que poder apagarse sin volver a abrirlo.
            if (_modoSeleccionContratos) ...[
              SizedBox(width: layoutCompact ? 6 : 8),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _modoSeleccionContratos = false;
                    _idsSeleccionContratos.clear();
                  });
                },
                icon: Icon(Icons.close, size: tbIcon),
                label: Text(
                  'CANCELAR',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: tbFs,
                    letterSpacing: 0.5,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.teal.shade800,
                  side: BorderSide(
                    color: Colors.teal.shade700,
                    width: layoutCompact ? 1.2 : 1.5,
                  ),
                  padding: tbPadMd,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tbRadius),
                  ),
                ),
              ),
            ],
          ],
        );

        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                layoutCompact ? 6 : 24,
                horizontalPad,
                layoutCompact ? 4 : 8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Izquierda: contadores + acciones principales; derecha: las
                  // herramientas de la fiesta y MÁS, alineadas al borde final.
                  Theme(
                    data: Theme.of(context).copyWith(
                      visualDensity: layoutCompact
                          ? VisualDensity.compact
                          : VisualDensity.standard,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: anchoMaximoPrimarios,
                          ),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: primaryAlumnosToolbarButtons,
                          ),
                        ),
                        SizedBox(width: layoutCompact ? 8 : 12),
                        Expanded(child: grupoFiestaToolbar),
                        SizedBox(width: layoutCompact ? 6 : 8),
                        secondaryAlumnosToolbarButtons,
                      ],
                    ),
                  ),
                  SizedBox(height: layoutCompact ? 8 : 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          decoration: InputDecoration(
                            labelText: 'Buscar por alumno o curso',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            isDense: layoutCompact,
                            contentPadding: layoutCompact
                                ? const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  )
                                : null,
                          ),
                          onChanged: (value) {
                            setState(() {
                              _busquedaAlumno = value;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        value: _cursoDivisionFiltro,
                        hint: const Text('Todos'),
                        items: [
                          const DropdownMenuItem<String>(
                            value: null,
                            child: Text('Todos'),
                          ),
                          ...divisionesDisponibles.map(
                            (div) => DropdownMenuItem<String>(
                              value: div,
                              child: Text(div),
                            ),
                          ),
                        ],
                        onChanged: (value) {
                          setState(() {
                            _cursoDivisionFiltro = value;
                          });
                        },
                      ),
                    ],
                  ),
                  if (_modoSeleccionContratos) ...[
                    const SizedBox(height: 10),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.teal.shade50,
                        border: Border.all(color: Colors.teal.shade200),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.touch_app,
                              size: 20,
                              color: Colors.teal.shade800,
                            ),
                            Text(
                              '${_idsSeleccionContratos.length} seleccionado(s)',
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                                color: Colors.teal.shade900,
                              ),
                            ),
                            Text(
                              '· Usá los checkboxes o tocá filas. El encabezado marca todos los visibles.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: _idsSeleccionContratos.isEmpty
                                  ? null
                                  : () => _aplicarContratoFirmadoSeleccionTabla(
                                      true,
                                    ),
                              icon: const Icon(
                                Icons.assignment_turned_in_outlined,
                                size: 18,
                              ),
                              label: const Text('Marcar firmado'),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: _idsSeleccionContratos.isEmpty
                                  ? null
                                  : () => _aplicarContratoFirmadoSeleccionTabla(
                                      false,
                                    ),
                              style: FilledButton.styleFrom(
                                foregroundColor: Colors.deepOrange.shade900,
                              ),
                              icon: const Icon(
                                Icons.remove_done_rounded,
                                size: 18,
                              ),
                              label: const Text('Quitar firma'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _lazyScrollController,
                scrollDirection: Axis.vertical,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: availableWidth),
                    child: DataTable(
                      columnSpacing: colSpacing,
                      horizontalMargin: horizontalPad,
                      headingRowHeight: layoutCompact ? 36 : 48,
                      dataRowMinHeight: layoutCompact ? 44 : 56,
                      // Un alumno con mora son siete renglones en ESTADO DE
                      // DEUDA (estado, saldo, cuotas, cuota pendiente, próx.
                      // vencimiento, mora pendiente y el desglose por cuota).
                      // Con el tope viejo el último salía cortado por la mitad,
                      // que es justo el que dice de qué meses viene la mora.
                      // Las filas cortas no crecen: el alto lo pide cada una.
                      dataRowMaxHeight: layoutCompact ? 112 : 136,
                      showCheckboxColumn: _modoSeleccionContratos,
                      onSelectAll: _modoSeleccionContratos
                          ? (selected) {
                              setState(() {
                                if (selected == true) {
                                  for (final a in alumnosFiltrados) {
                                    _idsSeleccionContratos.add(a.id);
                                  }
                                } else {
                                  for (final a in alumnosFiltrados) {
                                    _idsSeleccionContratos.remove(a.id);
                                  }
                                }
                              });
                            }
                          : null,
                      columns: [
                        DataColumn(
                          label: SizedBox(
                            width: colAlumno,
                            child: Text('ALUMNO', style: tableHeaderStyle),
                          ),
                        ),
                        DataColumn(
                          label: SizedBox(
                            width: colTelefono,
                            child: Text('TELÉFONO', style: tableHeaderStyle),
                          ),
                        ),
                        DataColumn(
                          label: SizedBox(
                            width: colAcomp,
                            child: Text('ACOMP.', style: tableHeaderStyle),
                          ),
                        ),
                        DataColumn(
                          label: SizedBox(
                            width: colMesa,
                            child: Text('MESA', style: tableHeaderStyle),
                          ),
                        ),
                        DataColumn(
                          label: SizedBox(
                            width: colContrato,
                            child: Text('CONT.', style: tableHeaderStyle),
                          ),
                        ),
                        DataColumn(
                          label: SizedBox(
                            width: colEstado,
                            child: Text(
                              'ESTADO DE DEUDA',
                              style: tableHeaderStyle,
                            ),
                          ),
                        ),
                        DataColumn(
                          label: SizedBox(
                            width: colAcciones,
                            child: Text('ACCIONES', style: tableHeaderStyle),
                          ),
                        ),
                      ],
                      rows: alumnosFiltrados.take(_itemsRenderizados).map((a) {
                        final int tCuotas = a.totalCuotas ?? 9;
                        final int cPagadas = a.cuotasPagadas ?? 0;
                        final int cantAcomp = a.cantidadAcompanantes ?? 0;

                        final int totalCuotas = tCuotas > 0 ? tCuotas : 9;

                        /// Misma regla que el vencimiento mostrado abajo (último día del mes por alta + cuota).
                        final mora = MoraCuotaCalculator.calcular(a);
                        final cobradoMoraHist =
                            _moraCobradaPorContrato[a.id] ?? 0.0;
                        final moraPendienteFila =
                            MoraCuotaCalculator.moraPendienteOperativa(
                              contrato: a,
                              moraCobradaHistorial: cobradoMoraHist,
                            );

                        final estadoUi = CronogramaCuotasUtils.resolverEstadoUi(
                          contrato: a,
                          moraEnMora: mora.enMora,
                          moraPendientePesos: moraPendienteFila,
                        );
                        final cronogramaLineas =
                            CronogramaCuotasUtils.lineasInformativas(
                              a,
                              moraPendientePesos: moraPendienteFila,
                            );

                        final bool estaLiquidado = a.saldoDeudor <= 0.01;
                        final Color estadoColor = estadoUi.color;
                        final IconData estadoIcono = estadoUi.icono;
                        final String estadoTexto = estadoUi.texto;

                        final String montoTexto = estaLiquidado
                            ? ''
                            : 'Saldo: ${_ocultarMontos ? '***' : a.saldoDeudor.toCurrency()}';

                        final int cuotasMostrar = estaLiquidado
                            ? totalCuotas
                            : cPagadas;
                        final cuotaInfo =
                            '($cuotasMostrar/$totalCuotas cuotas)';

                        final bool esBajaTemporal = a.nombreAlumno.startsWith(
                          '[BAJA]',
                        );
                        final String nombreLimpio = a.nombreAlumno
                            .replaceFirst('[BAJA]', '')
                            .trim();
                        final notaOp = _notasOperativasPorContrato[a.id];

                        return DataRow(
                          color: WidgetStateProperty.resolveWith<Color?>((
                            states,
                          ) {
                            if (esBajaTemporal) {
                              return isDark
                                  ? Colors.white.withValues(alpha: 0.01)
                                  : Colors.black.withValues(alpha: 0.015);
                            }
                            return null;
                          }),
                          selected:
                              _modoSeleccionContratos &&
                              _idsSeleccionContratos.contains(a.id),
                          onSelectChanged: _modoSeleccionContratos
                              ? (selected) {
                                  setState(() {
                                    if (selected == true) {
                                      _idsSeleccionContratos.add(a.id);
                                    } else {
                                      _idsSeleccionContratos.remove(a.id);
                                    }
                                  });
                                }
                              : null,
                          cells: [
                            DataCell(
                              SizedBox(
                                width: colAlumno,
                                child: esBajaTemporal
                                    ? Opacity(
                                        opacity: 0.55,
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              nombreLimpio,
                                              overflow: TextOverflow.ellipsis,
                                              maxLines: 1,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: layoutCompact
                                                    ? 12
                                                    : 13,
                                                decoration:
                                                    TextDecoration.lineThrough,
                                                fontStyle: FontStyle.italic,
                                                color: Colors.grey,
                                              ),
                                            ),
                                            if (a.cursoDivision != null &&
                                                a.cursoDivision!.isNotEmpty)
                                              Container(
                                                margin: EdgeInsets.only(
                                                  top: layoutCompact ? 2 : 3,
                                                ),
                                                padding: EdgeInsets.symmetric(
                                                  horizontal: layoutCompact
                                                      ? 6
                                                      : 8,
                                                  vertical: layoutCompact
                                                      ? 1
                                                      : 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.blue.withValues(
                                                    alpha: 0.1,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: Colors.blue
                                                        .withValues(alpha: 0.3),
                                                  ),
                                                ),
                                                child: Text(
                                                  a.cursoDivision!,
                                                  style: TextStyle(
                                                    fontSize: layoutCompact
                                                        ? 10
                                                        : 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.blue,
                                                  ),
                                                ),
                                              ),
                                            if (a.createdAt != null)
                                              Padding(
                                                padding: EdgeInsets.only(
                                                  top: layoutCompact ? 2 : 4,
                                                  left: 2,
                                                ),
                                                child: Text(
                                                  'Reg: ${a.createdAt!.day}/${a.createdAt!.month}/${a.createdAt!.year % 100}',
                                                  style: TextStyle(
                                                    fontSize: layoutCompact
                                                        ? 9
                                                        : 10,
                                                    color: Colors.grey
                                                        .withValues(alpha: 0.6),
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      )
                                    : Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            a.nombreAlumno,
                                            overflow: TextOverflow.ellipsis,
                                            maxLines: 1,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: layoutCompact ? 12 : 13,
                                            ),
                                          ),
                                          if (a.cursoDivision != null &&
                                              a.cursoDivision!.isNotEmpty)
                                            Container(
                                              margin: EdgeInsets.only(
                                                top: layoutCompact ? 2 : 3,
                                              ),
                                              padding: EdgeInsets.symmetric(
                                                horizontal: layoutCompact
                                                    ? 6
                                                    : 8,
                                                vertical: layoutCompact ? 1 : 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.blue.withValues(
                                                  alpha: 0.1,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: Colors.blue.withValues(
                                                    alpha: 0.3,
                                                  ),
                                                ),
                                              ),
                                              child: Text(
                                                a.cursoDivision!,
                                                style: TextStyle(
                                                  fontSize: layoutCompact
                                                      ? 10
                                                      : 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.blue,
                                                ),
                                              ),
                                            ),
                                          // Lo entregado por excepción, con el
                                          // PIN del jefe (2-dic-2026).
                                          if (_excepcionesPorContrato[a.id] != null)
                                            Padding(
                                              padding: EdgeInsets.only(
                                                top: layoutCompact ? 2 : 3,
                                              ),
                                              child: MarcaDeExcepcion(
                                                key: Key('grilla_excepcion_${a.id}'),
                                                excepcion:
                                                    _excepcionesPorContrato[a.id]!,
                                                alumno: a.nombreAlumno.trim(),
                                                compacta: true,
                                              ),
                                            ),
                                          if (a.createdAt != null)
                                            Padding(
                                              padding: EdgeInsets.only(
                                                top: layoutCompact ? 2 : 4,
                                                left: 2,
                                              ),
                                              child: Text(
                                                'Reg: ${a.createdAt!.day}/${a.createdAt!.month}/${a.createdAt!.year % 100}',
                                                style: TextStyle(
                                                  fontSize: layoutCompact
                                                      ? 9
                                                      : 10,
                                                  color: Colors.grey.withValues(
                                                    alpha: 0.6,
                                                  ),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                              ),
                            ),

                            DataCell(
                              SizedBox(
                                width: colTelefono,
                                child: esBajaTemporal
                                    ? Opacity(
                                        opacity: 0.55,
                                        child: Text(
                                          a.telefono?.isNotEmpty == true
                                              ? a.telefono!
                                              : '-',
                                          style: TextStyle(
                                            fontSize: layoutCompact ? 11 : 12,
                                            fontWeight: FontWeight.w500,
                                            color:
                                                a.telefono?.isNotEmpty == true
                                                ? null
                                                : Colors.grey.shade500,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      )
                                    : Text(
                                        a.telefono?.isNotEmpty == true
                                            ? a.telefono!
                                            : '-',
                                        style: TextStyle(
                                          fontSize: layoutCompact ? 11 : 12,
                                          fontWeight: FontWeight.w500,
                                          color: a.telefono?.isNotEmpty == true
                                              ? null
                                              : Colors.grey.shade500,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                              ),
                            ),

                            DataCell(
                              SizedBox(
                                width: colAcomp,
                                child: esBajaTemporal
                                    ? Opacity(
                                        opacity: 0.55,
                                        child: GestureDetector(
                                          onTap: () =>
                                              _mostrarModalDetalleAcompanantes(
                                                a,
                                              ),
                                          child: MouseRegion(
                                            cursor: SystemMouseCursors.click,
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Chip(
                                                  label: Text(
                                                    '+$cantAcomp',
                                                    style: const TextStyle(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                    ),
                                                  ),
                                                  backgroundColor: Colors.blue
                                                      .withValues(alpha: 0.1),
                                                  side: BorderSide(
                                                    color: Colors.blue
                                                        .withValues(alpha: 0.3),
                                                  ),
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 0,
                                                      ),
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  materialTapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                                if (a
                                                    .nombresAcompanantes
                                                    .isNotEmpty)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 2,
                                                        ),
                                                    child: Text(
                                                      a.nombresAcompanantes
                                                          .join(', '),
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        color: Colors
                                                            .grey
                                                            .shade600,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      )
                                    : GestureDetector(
                                        onTap: () =>
                                            _mostrarModalDetalleAcompanantes(a),
                                        child: MouseRegion(
                                          cursor: SystemMouseCursors.click,
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Chip(
                                                label: Text(
                                                  '+$cantAcomp',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                                backgroundColor: Colors.blue
                                                    .withValues(alpha: 0.1),
                                                side: BorderSide(
                                                  color: Colors.blue.withValues(
                                                    alpha: 0.3,
                                                  ),
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 0,
                                                    ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                                materialTapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              if (a
                                                  .nombresAcompanantes
                                                  .isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 2,
                                                      ),
                                                  child: Text(
                                                    a.nombresAcompanantes.join(
                                                      ', ',
                                                    ),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color:
                                                          Colors.grey.shade600,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                              ),
                            ),

                            DataCell(
                              SizedBox(
                                width: colMesa,
                                child: Opacity(
                                  opacity: esBajaTemporal ? 0.55 : 1,
                                  child: CeldaMesaAlumno(
                                    alumno: a,
                                    compacto: layoutCompact,
                                    reparto: _repartosPorContrato[a.id],
                                    onElegirSillas: esBajaTemporal
                                        ? null
                                        : () => _elegirSillas(a),
                                    onVerEnPlano: _fiestaTienePlano
                                        ? () => _abrirPlano(alumnoId: a.id)
                                        : null,
                                    extras: _extrasPorContrato[a.id],
                                    marcarPago: _filtroExtras.activo,
                                    ocultarMontos: _ocultarMontos,
                                    avisos:
                                        _avisosPorContrato[a.id] ?? const [],
                                    sillasDeLaPuerta:
                                        _sillasPuertaPorContrato[a.id] ??
                                            const [],
                                    sorteoHecho: haySorteo,
                                    darMesa: idsDarMesa.contains(a.id),
                                    onDarMesa: puedeCambiarSalon
                                        ? () => _darMesa({a.id})
                                        : null,
                                  ),
                                ),
                              ),
                            ),

                            DataCell(
                              SizedBox(
                                width: colContrato,
                                child: esBajaTemporal
                                    ? Opacity(
                                        opacity: 0.35,
                                        child: IgnorePointer(
                                          child: IconButton(
                                            padding: EdgeInsets.zero,
                                            constraints: BoxConstraints(
                                              minWidth: layoutCompact ? 32 : 36,
                                              minHeight: layoutCompact
                                                  ? 32
                                                  : 36,
                                            ),
                                            visualDensity: layoutCompact
                                                ? VisualDensity.compact
                                                : VisualDensity.standard,
                                            tooltip: 'Contrato inactivo',
                                            icon: Icon(
                                              a.contratoFirmado
                                                  ? Icons.assignment_turned_in
                                                  : Icons
                                                        .pending_actions_outlined,
                                              size: layoutCompact ? 20 : 22,
                                              color: a.contratoFirmado
                                                  ? Colors.teal.shade700
                                                  : Colors.grey.shade500,
                                            ),
                                            onPressed: () {},
                                          ),
                                        ),
                                      )
                                    : IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: BoxConstraints(
                                          minWidth: layoutCompact ? 32 : 36,
                                          minHeight: layoutCompact ? 32 : 36,
                                        ),
                                        visualDensity: layoutCompact
                                            ? VisualDensity.compact
                                            : VisualDensity.standard,
                                        tooltip: a.contratoFirmado
                                            ? 'Contrato firmado (tocar para desmarcar)'
                                            : 'Marcar contrato firmado',
                                        icon: Icon(
                                          a.contratoFirmado
                                              ? Icons.assignment_turned_in
                                              : Icons.pending_actions_outlined,
                                          size: layoutCompact ? 20 : 22,
                                          color: a.contratoFirmado
                                              ? Colors.teal.shade700
                                              : Colors.grey.shade500,
                                        ),
                                        onPressed: () =>
                                            _toggleContratoFirmado(a),
                                      ),
                              ),
                            ),
                            DataCell(
                              SizedBox(
                                width: colEstado,
                                child: esBajaTemporal
                                    ? Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.05,
                                                )
                                              : Colors.black.withValues(
                                                  alpha: 0.04,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: Colors.grey.withValues(
                                              alpha: 0.3,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons
                                                  .pause_circle_outline_rounded,
                                              color: Colors.grey.shade600,
                                              size: layoutCompact ? 14 : 16,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              'BAJA TEMPORAL',
                                              style: TextStyle(
                                                color: Colors.grey.shade600,
                                                fontWeight: FontWeight.w900,
                                                fontSize: layoutCompact
                                                    ? 10
                                                    : 11,
                                                letterSpacing: 0.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      )
                                    : SingleChildScrollView(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  estadoIcono,
                                                  color: estadoColor,
                                                  size: layoutCompact ? 14 : 16,
                                                ),
                                                SizedBox(
                                                  width: layoutCompact ? 4 : 6,
                                                ),
                                                Flexible(
                                                  child: Text(
                                                    estadoTexto,
                                                    style: TextStyle(
                                                      color: estadoColor,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: layoutCompact
                                                          ? 11
                                                          : 12,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (montoTexto.isNotEmpty)
                                              Text(
                                                montoTexto,
                                                style: TextStyle(
                                                  color: estadoColor.withValues(
                                                    alpha: 0.8,
                                                  ),
                                                  fontSize: layoutCompact
                                                      ? 10
                                                      : 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            Text(
                                              cuotaInfo,
                                              style: TextStyle(
                                                fontSize: layoutCompact
                                                    ? 9
                                                    : 10,
                                                color: Colors.grey,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            ...MesasExtraUtils.lineasResumenGrilla(
                                              a,
                                            ).map(
                                              (linea) => Padding(
                                                padding: EdgeInsets.only(
                                                  top: layoutCompact ? 1 : 2,
                                                ),
                                                child: Text(
                                                  linea,
                                                  style: TextStyle(
                                                    fontSize: layoutCompact
                                                        ? 8
                                                        : 9,
                                                    color: Colors.grey.shade600,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            if (cronogramaLineas
                                                    .cuotaPendiente !=
                                                null)
                                              Padding(
                                                padding: EdgeInsets.only(
                                                  top: layoutCompact ? 1 : 2,
                                                ),
                                                child: Text(
                                                  cronogramaLineas
                                                      .cuotaPendiente!,
                                                  style: TextStyle(
                                                    fontSize: layoutCompact
                                                        ? 8
                                                        : 9,
                                                    color: Colors.grey.shade600,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            if (cronogramaLineas
                                                    .proximoVencimiento !=
                                                null)
                                              Padding(
                                                padding: EdgeInsets.only(
                                                  top: layoutCompact ? 1 : 2,
                                                ),
                                                child: Text(
                                                  cronogramaLineas
                                                      .proximoVencimiento!,
                                                  style: TextStyle(
                                                    fontSize: layoutCompact
                                                        ? 8
                                                        : 9,
                                                    color: Colors.grey.shade600,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            if (cronogramaLineas
                                                    .moraCongeladaHasta !=
                                                null)
                                              Padding(
                                                padding: EdgeInsets.only(
                                                  top: layoutCompact ? 1 : 2,
                                                ),
                                                child: Text(
                                                  cronogramaLineas
                                                      .moraCongeladaHasta!,
                                                  style: TextStyle(
                                                    fontSize: layoutCompact
                                                        ? 8
                                                        : 9,
                                                    color: Colors
                                                        .blueGrey
                                                        .shade600,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            // La mora congelada, en celeste,
                                            // para todos (6.2.1).
                                            AvisoMoraCongelada(
                                              contratoId: a.id,
                                              tamano: layoutCompact ? 8 : 9,
                                            ),
                                            if (moraPendienteFila > 0.01) ...[
                                              Padding(
                                                padding: EdgeInsets.only(
                                                  top: layoutCompact ? 1 : 2,
                                                ),
                                                child: Builder(
                                                  builder: (_) {
                                                    final tracked =
                                                        a.moraPendienteTracked
                                                            .clamp(
                                                              0.0,
                                                              double.infinity,
                                                            );
                                                    final desglose =
                                                        MoraCuotaCalculator
                                                            .calcularDesglose(a);
                                                    final partes = <String>[];
                                                    if (tracked > 0.01) {
                                                      // Arrastre abierto por cuota (del historial).
                                                      // Sin él, heurística: todo a la última paga.
                                                      final arrastre =
                                                          _arrastreMoraPorContrato[
                                                              a.id];
                                                      if (arrastre != null &&
                                                          arrastre.isNotEmpty) {
                                                        partes.add(
                                                          MoraConceptoRotulo
                                                              .desgloseArrastre(
                                                            arrastre,
                                                            formatoMonto: (v) =>
                                                                v.toCurrency(),
                                                          ),
                                                        );
                                                      } else {
                                                        final n = cPagadas
                                                            .clamp(1, 99);
                                                        partes.add(
                                                          'Pend. C$n ${tracked.toCurrency()}',
                                                        );
                                                      }
                                                    }
                                                    if (desglose.isNotEmpty) {
                                                      partes.add(
                                                        desglose
                                                            .map(
                                                              (d) =>
                                                                  'C${d.numeroCuota} (${d.mesLabel.split(' ').first}) ${d.diasMora}d',
                                                            )
                                                            .join(' · '),
                                                      );
                                                    }
                                                    final titulo =
                                                        'Mora pendiente: ${moraPendienteFila.toCurrency()}';
                                                    final detalle =
                                                        partes.join(' · ');
                                                    return Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          titulo,
                                                          style: TextStyle(
                                                            fontSize:
                                                                layoutCompact
                                                                    ? 8
                                                                    : 9,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: Colors.orange
                                                                .shade800,
                                                          ),
                                                        ),
                                                        if (detalle.isNotEmpty)
                                                          Padding(
                                                            padding:
                                                                EdgeInsets.only(
                                                              top:
                                                                  layoutCompact
                                                                      ? 0
                                                                      : 1,
                                                            ),
                                                            child: Text(
                                                              detalle,
                                                              style: TextStyle(
                                                                fontSize:
                                                                    layoutCompact
                                                                        ? 7
                                                                        : 8,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: Colors
                                                                    .orange
                                                                    .shade700,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    );
                                                  },
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                              ),
                            ),
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _accionFilaIcono(
                                    icon: Icons.edit_outlined,
                                    tooltip: 'Editar alumno/cuotas',
                                    onPressed: () =>
                                        _mostrarModalEditarAlumno(a),
                                    habilitado: !esBajaTemporal,
                                    layoutCompact: layoutCompact,
                                  ),
                                  _accionFilaIcono(
                                    icon: Icons.payments_outlined,
                                    tooltip: 'Registrar pago',
                                    onPressed: () => _mostrarModalPagoAlumno(a),
                                    habilitado: !esBajaTemporal,
                                    layoutCompact: layoutCompact,
                                  ),
                                  _accionFilaIcono(
                                    icon: Icons
                                        .account_balance_wallet_outlined,
                                    tooltip: 'Ver Estado de Cuenta',
                                    color: const Color(0xFFD4AF37),
                                    onPressed: () =>
                                        _mostrarHistorialPagosAlumno(a),
                                    habilitado: !esBajaTemporal,
                                    layoutCompact: layoutCompact,
                                  ),
                                  _accionFilaIcono(
                                    icon: Icons.picture_as_pdf_outlined,
                                    tooltip: 'Generar Recibo',
                                    onPressed: () => _imprimirReciboAlumno(a),
                                    habilitado: !esBajaTemporal,
                                    layoutCompact: layoutCompact,
                                  ),
                                  _buildNotaOperativaButton(
                                    a,
                                    notaOp,
                                    layoutCompact,
                                  ),
                                  // Congelar la mora (6.2.1): solo el jefe lo
                                  // ve. Celeste si el alumno tiene algo
                                  // congelado.
                                  if (modoJefe)
                                    _accionFilaIcono(
                                      icon: Icons.ac_unit,
                                      tooltip: MoraCongelada.de(a.id).algoCongelado
                                          ? 'Mora congelada'
                                          : 'Congelar mora',
                                      color: MoraCongelada.de(a.id).algoCongelado
                                          ? kCelesteCongelada
                                          : null,
                                      onPressed: () => _mostrarCongelarMora(a),
                                      habilitado: !esBajaTemporal,
                                      layoutCompact: layoutCompact,
                                    ),
                                  // Las tres de jefe viven en un menú: son las
                                  // que menos se usan y las que más daño hacen
                                  // si se tocan de más.
                                  if (modoJefe)
                                    _menuJefeFila(
                                      a,
                                      esBajaTemporal: esBajaTemporal,
                                      layoutCompact: layoutCompact,
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// `C1 (Abr) 113d $30.400 · C2 (May) 45d $18.000`.
  static String _desgloseVencidaTexto(List<MoraCuotaDetalle> desglose) {
    return desglose
        .where((d) => d.interesBruto > 0.01)
        .map(
          (d) =>
              'C${d.numeroCuota} (${d.mesLabel.split(' ').first}) '
              '${d.diasMora}d ${d.interesBruto.toCurrency()}',
        )
        .join(' · ');
  }

  /// Arma la planilla de mora y la manda al PDF.
  ///
  /// Sale **lo que está filtrado en pantalla**, no lo dibujado: la tabla
  /// renderiza de a 50 filas y va agregando al scrollear, así que armar la
  /// planilla desde lo visible imprimiría 50 de 53 sin avisar.
  Future<void> _exportarPlanillaMora(
    Map<String, MoraDeAlumno> moraPorAlumno,
  ) async {
    // Los mismos dos recortes que usa el chip que dispara esta exportación.
    final filtro = _filtroMoraEfectivo;
    final sinExplicar = _fichasSinExplicar;

    MoraPdfFila filaDe(ContratoAlumno a) {
      final m = moraPorAlumno[a.id];
      final vencida =
          m?.desglose.fold<double>(0, (s, d) => s + d.interesBruto) ?? 0;
      final total = a.totalCuotas > 0 ? a.totalCuotas : 9;
      return MoraPdfFila(
        nombre: a.nombreAlumno.replaceFirst('[BAJA]', '').trim(),
        curso: (a.cursoDivision ?? '').trim(),
        telefono: (a.telefono ?? '').trim(),
        cuotas: '${a.cuotasPagadas}/$total',
        moraVencida: vencida,
        detalleVencida: _desgloseVencidaTexto(m?.desglose ?? const []),
        moraNoCobrada: m?.tracked ?? 0,
        detalleNoCobrada: MoraConceptoRotulo.desgloseArrastre(
          _arrastreMoraPorContrato[a.id] ?? const [],
          formatoMonto: (v) => v.toCurrency(),
        ),
        saldoPlan: a.saldoDeudor,
      );
    }

    // Las bajas van solo en su bloque, aunque "Revisar la ficha" las incluya.
    final activos = _alumnos
        .where((a) => !esBajaTemporal(a))
        .where(_pasaCursoYBusqueda)
        .where(
          (a) => cumpleFiltroMora(
            a,
            moraPorAlumno,
            filtro,
            sinExplicar: sinExplicar,
          ),
        )
        .toList();

    // Baja temporal: suspendidos, fuera de los cobros. Quedan fuera del filtro
    // y del conteo; se buscan aparte porque quién sale en el papel lo decide el
    // operador, no el sistema. (Las bajas definitivas borran el contrato: esos
    // alumnos no están en ninguna lista.)
    final suspendidos = _alumnos
        .where(esBajaTemporal)
        .where(_pasaCursoYBusqueda)
        .where((a) => (moraPorAlumno[a.id]?.total ?? 0) > 0.01)
        .toList();

    if (activos.isEmpty && suspendidos.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay alumnos con mora en este filtro.')),
      );
      return;
    }

    final totalMora = activos.fold<double>(
      0,
      (s, a) => s + (moraPorAlumno[a.id]?.total ?? 0),
    );

    var incluirBajas = false;
    if (!mounted) return;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Planilla de mora'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${activos.length} alumno(s) · ${totalMora.toCurrency()}\n'
                'Filtro: ${filtro.label}'
                '${_cursoDivisionFiltro?.isNotEmpty == true ? ' · $_cursoDivisionFiltro' : ''}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                'Ordenada de mayor a menor mora, con el teléfono al lado.',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
              if (suspendidos.isNotEmpty)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: incluirBajas,
                  onChanged: (v) =>
                      setDialog(() => incluirBajas = v ?? false),
                  title: Text(
                    'Incluir ${suspendidos.length} en baja temporal',
                    style: const TextStyle(fontSize: 13),
                  ),
                  subtitle: const Text(
                    'No entran en el total. Van en un bloque aparte al final.',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('Generar'),
            ),
          ],
        ),
      ),
    );
    if (confirmado != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Generando planilla de mora...'),
        duration: Duration(seconds: 2),
      ),
    );
    try {
      await PdfService.generarPlanillaMoraPdf(
        eventoTitulo:
            widget.evento.cliente?.nombreCompleto.trim().isNotEmpty == true
            ? widget.evento.cliente!.nombreCompleto.trim()
            : 'Evento masivo',
        filtroTitulo: _cursoDivisionFiltro?.isNotEmpty == true
            ? '${filtro.label} · $_cursoDivisionFiltro'
            : filtro.label,
        generadoEn: ArTime.nowAr(),
        filas: activos.map(filaDe).toList(),
        bajas: incluirBajas ? suspendidos.map(filaDe).toList() : const [],
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo generar la planilla: $e')),
      );
    }
  }

  /// Chip de mora: cuántos deben y cuánto, y el filtro por tipo.
  ///
  /// Vive al lado de los contadores de alumnos y contratos y se lee igual, pero
  /// en rojo. Cuando hay filtro puesto queda encendido y dice cuál, porque los
  /// otros dos contadores pasan a mostrar el subconjunto filtrado y sin esa
  /// marca se leerían como si el evento hubiera encogido.
  Widget _chipMoraToolbar({
    required int cantidad,
    required double total,
    required bool layoutCompact,
    required VoidCallback onExportar,
  }) {
    final activo = _filtroMora.activo;
    final color = cantidad == 0 && !activo
        ? Colors.grey
        : Colors.redAccent.shade700;
    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: layoutCompact ? 6 : 10,
        vertical: layoutCompact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: activo ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(layoutCompact ? 10 : 12),
        border: Border.all(
          color: color.withValues(alpha: activo ? 1 : 0.45),
          width: activo ? 2 : 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.report_gmailerrorred_rounded,
            size: layoutCompact ? 13 : 14,
            color: color,
          ),
          SizedBox(width: layoutCompact ? 4 : 6),
          Text(
            '$cantidad',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: layoutCompact ? 12 : 13,
              color: color,
            ),
          ),
          if (total > 0.01 && !_ocultarMontos) ...[
            SizedBox(width: layoutCompact ? 4 : 6),
            Text(
              total.toCurrency(),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: layoutCompact ? 10 : 11,
                color: color,
              ),
            ),
          ],
          if (activo) ...[
            SizedBox(width: layoutCompact ? 3 : 5),
            Text(
              _filtroMora.label.toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: layoutCompact ? 9 : 10,
                letterSpacing: 0.4,
                color: color,
              ),
            ),
          ],
          SizedBox(width: layoutCompact ? 2 : 4),
          Icon(Icons.arrow_drop_down, size: layoutCompact ? 14 : 16, color: color),
        ],
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<FiltroMora>(
          tooltip: 'Filtrar por mora',
          position: PopupMenuPosition.under,
          initialValue: _filtroMora,
          onSelected: (v) => setState(() => _filtroMora = v),
          itemBuilder: (context) => [
            for (final f in FiltroMora.values)
              PopupMenuItem<FiltroMora>(
                value: f,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    f == _filtroMora
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: f == _filtroMora ? Colors.redAccent.shade700 : null,
                  ),
                  title: Text(f.label),
                  subtitle: Text(
                    f == FiltroMora.revisarFicha
                        ? '${f.ayuda} · ${_textoFichasARevisar()}'
                        : f.ayuda,
                  ),
                ),
              ),
          ],
          child: chip,
        ),
        if (activo) ...[
          const SizedBox(width: 2),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            iconSize: layoutCompact ? 15 : 17,
            tooltip: 'Quitar el filtro de mora',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _filtroMora = FiltroMora.todos),
          ),
        ],
        if (cantidad > 0) ...[
          const SizedBox(width: 2),
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            iconSize: layoutCompact ? 16 : 18,
            tooltip: 'Planilla de mora (PDF) — para llamar',
            color: Colors.redAccent.shade700,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: onExportar,
          ),
        ],
      ],
    );
  }

  /// Chip "Sillas a confirmar": cuántas familias tienen que elegir dónde van sus
  /// sillas extra. Tocarlo deja en la grilla solo a esas, para llamarlas.
  /// DAR MESA A TODOS: el cartel con las familias tildadas y qué recibiría cada
  /// una (con lo de esta PC), y después [_darMesa] con las elegidas.
  Future<void> _darMesaATodos() async {
    if (_frenaSinModoJefe()) return;
    if (_abriendoDarMesa) return;
    _abriendoDarMesa = true;
    try {
      await _darMesaATodosSinRepetir();
    } finally {
      _abriendoDarMesa = false;
    }
  }

  Future<void> _darMesaATodosSinRepetir() async {
    final eventoId = widget.evento.id;
    final repo = ref.read(contratosRepositoryProvider);
    final alumnos = await repo.getByEvento(eventoId);
    final familias = MesaQueDaElJefe.aQuienes(alumnos);
    if (familias.isEmpty || !mounted) return;
    final pagosCrudos = await _pagosPorContrato(repo, alumnos);
    final pagos = pagosPorAlumno(alumnos, pagosCrudos);
    final registros =
        await ref.read(sorteosMesasRepositoryProvider).delEvento(eventoId);
    final plano = await ref.read(planosEventoRepositoryProvider).obtener(eventoId);
    final semilla = math.Random().nextInt(1 << 31);
    if (!mounted) return;
    final elegidos = await mostrarDarMesaATodosDialog(
      context: context,
      familias: [
        for (final a in familias)
          (alumno: a, noPago: !(pagos[a.id] ?? PagoAlumno.nada).pagoBase),
      ],
      previa: plano == null
          ? null
          : (ids) => MesaQueDaElJefe.calcular(
                plano: plano,
                alumnos: alumnos,
                pagos: pagosCrudos,
                registros: registros,
                elegidos: ids,
                azar: math.Random(semilla),
              )?.dadas,
    );
    if (elegidos == null || elegidos.isEmpty || !mounted) return;
    await _darMesa(elegidos, semilla: semilla);
  }

  /// DAR MESA (6.9.4): el jefe le da la mesa a [ids] aunque no hayan pagado, y
  /// el número aparece al instante (`MesaQueDaElJefe`). Como el sorteo: con
  /// internet, sin mesas de otra PC por bajar y con el plano de la nube; los
  /// números, el renglón y el plano en una sola transacción, la puerta al día
  /// y a subir.
  Future<void> _darMesa(Set<String> ids, {int? semilla}) async {
    if (_frenaSinModoJefe()) return;
    final repo = ref.read(contratosRepositoryProvider);
    final eventoId = widget.evento.id;
    final checkpoint = DateTime.now().toUtc();
    var guardado = false;
    setState(() => _isLoading = true);
    try {
      final distintos = await repo.mesasDeOtraPcSinBajar(eventoId);
      if (!mounted) return;
      if (distintos == null) {
        setState(() => _isLoading = false);
        await _avisarSorteo(
          'Sin internet',
          'Para dar una mesa hace falta internet: la otra PC podría dar la '
              'misma mesa a otra familia. Probá cuando vuelva la conexión.',
        );
        return;
      }
      if (distintos > 0) {
        setState(() => _isLoading = false);
        await _avisarSorteo(
          'La otra PC tiene mesas sin bajar',
          'En la nube hay números de mesa de $distintos alumno(s) que todavía '
              'no llegaron a esta PC. Esperá unos segundos y volvé a tocar DAR '
              'MESA.',
        );
        return;
      }
      final lectura = await _leerPlano(eventoId, nube: true);
      final plano = lectura.plano;
      if (!mounted) return;
      if (plano == null) {
        setState(() => _isLoading = false);
        await _avisarSorteo(
          'No se dio ninguna mesa',
          'No se pudo leer el plano de la fiesta. Probá de nuevo.',
        );
        return;
      }
      final alumnos = await repo.getByEvento(eventoId);
      final pagosCrudos = await _pagosPorContrato(repo, alumnos);
      final registros =
          await ref.read(sorteosMesasRepositoryProvider).delEvento(eventoId);
      final ahora = ArTime.nowUtc();
      final CuentaMesaNueva? cuenta;
      try {
        cuenta = MesaQueDaElJefe.calcular(
          plano: plano,
          alumnos: alumnos,
          pagos: pagosCrudos,
          registros: registros,
          elegidos: ids,
          azar: math.Random(semilla ?? math.Random().nextInt(1 << 31)),
          por: quienOpera(ref),
          ahora: ahora,
        );
      } on StateError catch (e) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        await _avisarSorteo('No se dio ninguna mesa', e.message);
        return;
      }
      if (!mounted) return;
      if (cuenta == null) {
        setState(() => _isLoading = false);
        await _avisarSorteo(
          'No hay mesa para dar',
          'Ya tiene todas sus mesas, o su número no está en el plano (eso se '
              'acomoda en PLANO). No se cambió nada.',
        );
        return;
      }
      final numeros = {
        for (final e in cuenta.asignaciones.entries)
          e.key: MesasExtraUtils.formatearAsignacionMesas(e.value),
      };
      final registro = SorteoMesasRegistro(
        id: UuidUtils.generate(),
        eventoId: eventoId,
        tipo: TipoRegistroSorteo.sorteo,
        resultado: numeros,
        antes: {
          for (final e in cuenta.antes.entries)
            if (e.value.isNotEmpty)
              e.key: MesasExtraUtils.formatearAsignacionMesas(e.value),
        },
        nuevas: cuenta.nuevas.vacio
            ? null
            : {
                for (final e in cuenta.nuevas.porAlumno.entries)
                  if (numeros.containsKey(e.key)) e.key: e.value.join(', '),
              },
        // No cuenta como "el último sorteo": quien pague después sigue
        // recibiendo su mesa sola.
        automatico: true,
        delJefe: true,
        hechoPor: quienOpera(ref),
        createdAt: ahora,
      );
      final planoNuevo = cuenta.nuevas.vacio
          ? null
          : plano.copyWith(
              armado: cuenta.nuevas.armado,
              config: cuenta.nuevas.config,
              hechoPor: quienOpera(ref),
              ahora: ahora,
            );
      await repo.asignarNumerosMesa(
        numeros,
        registro: registro,
        plano: planoNuevo,
      );
      guardado = true;
      // La puerta sigue al salón. Antes de subir, para que viaje junto.
      final puerta = await ref.read(puertaAlDiaProvider).trasElSalon(eventoId);
      final subio = await subirYa(
            ref.read(syncEngineProvider),
            tabla: 'sorteos_mesas',
            registroId: registro.id,
            desde: checkpoint,
          ) &&
          !await quedaEnCola({
            if (planoNuevo != null) 'planos_evento': [planoNuevo.id],
            'contratos_alumnos': numeros.keys,
          });
      await _fetchDatos(cargaSilenciosa: true);
      if (!mounted) return;
      final porId = {for (final a in alumnos) a.id: a};
      final dadas = [
        for (final e in cuenta.dadas.entries)
          if (e.value.isNotEmpty && porId[e.key] != null)
            'A ${CambiosDeMesa.apellido(porId[e.key]!)} '
                '${e.value.length == 1 ? 'la ${e.value.single}' : 'las ${e.value.join(' y ')}'}',
      ];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 12),
          action: SnackBarAction(
            label: 'DESHACER',
            onPressed: _deshacerSorteoMesas,
          ),
          content: Text(
            'Mesa dada. ${dadas.join('. ')}'
            '${_renglonPuerta(puerta)}'
            '${subio ? '' : ' · guardado en esta PC; sube cuando vuelva la conexión'}.',
          ),
        ),
      );
    } catch (e) {
      debugPrint('DAR MESA: $e');
      if (guardado) await _fetchDatos(cargaSilenciosa: true);
      if (mounted) {
        setState(() => _isLoading = false);
        await _avisarSorteo(
          guardado ? 'La mesa quedó dada' : 'No se dio ninguna mesa',
          guardado
              ? 'Quedó guardada en esta PC, pero no se pudo terminar de '
                  'avisar a la puerta o a la nube: sube con la cola cuando '
                  'vuelva la conexión.'
              : 'Algo falló antes de guardar: no se cambió nada. Probá de '
                  'nuevo.',
        );
      }
    } finally {
      if (mounted && _isLoading) setState(() => _isLoading = false);
    }
  }

  Widget _chipSillasAConfirmar({
    required int cantidad,
    required bool layoutCompact,
  }) {
    final activo = _soloSillasAConfirmar;
    final color = Colors.orange.shade800;
    return Tooltip(
      message: activo
          ? 'Mostrando solo a quienes tienen que elegir. Tocá para ver a todos.'
          : 'Familias que tienen que elegir dónde van sus sillas extra. '
              'Tocá para verlas.',
      child: InkWell(
        borderRadius: BorderRadius.circular(layoutCompact ? 10 : 12),
        onTap: () =>
            setState(() => _soloSillasAConfirmar = !_soloSillasAConfirmar),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: layoutCompact ? 6 : 10,
            vertical: layoutCompact ? 2 : 4,
          ),
          decoration: BoxDecoration(
            color: color.withValues(alpha: activo ? 0.22 : 0.12),
            borderRadius: BorderRadius.circular(layoutCompact ? 10 : 12),
            border: Border.all(
              color: color.withValues(alpha: activo ? 1 : 0.45),
              width: activo ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.event_seat_outlined,
                size: layoutCompact ? 13 : 14,
                color: color,
              ),
              SizedBox(width: layoutCompact ? 4 : 6),
              Text(
                '$cantidad',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: layoutCompact ? 12 : 13,
                  color: color,
                ),
              ),
              SizedBox(width: layoutCompact ? 3 : 5),
              Text(
                'SILLAS A CONFIRMAR',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: layoutCompact ? 9 : 10,
                  letterSpacing: 0.4,
                  color: color,
                ),
              ),
              if (activo) ...[
                SizedBox(width: layoutCompact ? 2 : 4),
                Icon(Icons.close, size: layoutCompact ? 13 : 15, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Un ícono de la columna ACCIONES.
  ///
  /// [habilitado] false lo deja a la vista pero muerto: en baja temporal las
  /// acciones no se esconden, se apagan, así la fila no cambia de forma.
  Widget _accionFilaIcono({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    required bool layoutCompact,
    bool habilitado = true,
    Color? color,
  }) {
    final boton = IconButton(
      visualDensity: layoutCompact
          ? VisualDensity.compact
          : VisualDensity.standard,
      constraints: BoxConstraints(
        minWidth: layoutCompact ? 34 : 40,
        minHeight: layoutCompact ? 34 : 40,
      ),
      padding: EdgeInsets.zero,
      icon: Icon(icon, size: layoutCompact ? 18 : 20, color: color),
      tooltip: habilitado ? tooltip : null,
      onPressed: habilitado ? onPressed : () {},
    );
    if (habilitado) return boton;
    return Opacity(opacity: 0.3, child: IgnorePointer(child: boton));
  }

  /// Menú ⋮ de la fila, solo en modo jefe.
  Widget _menuJefeFila(
    ContratoAlumno a, {
    required bool esBajaTemporal,
    required bool layoutCompact,
  }) {
    return PopupMenuButton<String>(
      tooltip: 'Acciones de jefe',
      position: PopupMenuPosition.under,
      // `constraints` acá adentro dimensiona el menú, no el botón: el ancho del
      // botón sale del ícono y del padding, igual que los otros de la fila.
      padding: EdgeInsets.zero,
      iconSize: layoutCompact ? 18 : 20,
      icon: const Icon(Icons.more_vert),
      onSelected: (v) {
        switch (v) {
          case 'perdonar':
            _mostrarPerdonarMora(a);
          case 'baja':
            _toggleBajaTemporal(a);
          case 'eliminar':
            _eliminarAlumnoPermanente(a);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: 'perdonar',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.cleaning_services_rounded,
              color: Colors.redAccent.shade200,
            ),
            title: const Text('Perdonar mora'),
          ),
        ),
        PopupMenuItem<String>(
          value: 'baja',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              esBajaTemporal
                  ? Icons.play_circle_outline_rounded
                  : Icons.pause_circle_outline_rounded,
              color: esBajaTemporal
                  ? Colors.greenAccent.shade700
                  : Colors.orangeAccent,
            ),
            title: Text(
              esBajaTemporal ? 'Reincorporar alumno' : 'Baja temporal',
            ),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'eliminar',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.delete_outline, color: Colors.redAccent),
            title: Text('Eliminar definitivamente'),
          ),
        ),
      ],
    );
  }

  Widget _buildNotaOperativaButton(
    ContratoAlumno a,
    NotaOperativaContrato? notaOp,
    bool layoutCompact,
  ) {
    final bool tieneNota = notaOp != null && notaOp.tieneTexto;
    final bool resuelto = tieneNota && notaOp.resuelto;
    // Al pasar el mouse, además del texto, cuándo se escribió.
    final String cuandoNota = tieneNota ? notaOp.cuando(conHora: false) : '';

    Color? bgColor;
    Color iconColor;
    IconData iconData;

    if (tieneNota) {
      if (resuelto) {
        bgColor = Colors.teal.withValues(alpha: 0.15);
        iconColor = Colors.teal.shade700;
        iconData = Icons.task_alt_rounded;
      } else {
        bgColor = const Color(0xFFD4AF37).withValues(alpha: 0.15);
        iconColor = const Color(0xFFD4AF37);
        iconData = Icons.description_rounded;
      }
    } else {
      bgColor = Colors.transparent;
      iconColor = Colors.grey.withValues(alpha: 0.4);
      iconData = Icons.note_add_outlined;
    }

    return Container(
      width: layoutCompact ? 34 : 38,
      height: layoutCompact ? 34 : 38,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: tieneNota
            ? Border.all(color: iconColor.withValues(alpha: 0.3), width: 1.5)
            : null,
      ),
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: tieneNota
            ? '${resuelto ? 'Nota resuelta' : 'Nota pendiente'}: '
                  '${notaOp.texto}'
                  '${cuandoNota.isEmpty ? '' : '\n$cuandoNota'}'
            : 'Agregar nota operativa',
        icon: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Icon(iconData, size: layoutCompact ? 16 : 18, color: iconColor),
            if (tieneNota && !resuelto)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.redAccent,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
        onPressed: () async {
          await showNotaOperativaSheet(
            context: context,
            ref: ref,
            alumno: a,
            existente: notaOp,
            onChanged: () {
              _cargarNotasOperativas();
            },
          );
        },
      ),
    );
  }

  Future<void> _toggleBajaTemporal(ContratoAlumno alumno) async {
    if (!mounted) return;
    final bool esBaja = alumno.nombreAlumno.startsWith(BajaTemporal.prefijo);
    final String nombreLimpio = BajaTemporal.nombreLimpio(alumno.nombreAlumno);
    final String msg = esBaja
        ? '¿Desea reincorporar a $nombreLimpio como alumno activo? '
              'Vuelve a los cobros con la mora de cada cuota desde su '
              'vencimiento, igual que la de cualquiera que no pagó.'
        : '¿Desea dar de baja temporal a $nombreLimpio? Se mantendrá en la '
              'lista, pero sale de los cobros y de los totales mientras esté '
              'de baja.';
    final String titulo = esBaja
        ? 'Reincorporar Alumno'
        : 'Confirmar Baja Temporal';
    final String btnText = esBaja ? 'REINCORPORAR' : 'DAR DE BAJA';
    final Color btnColor = esBaja
        ? Colors.teal.shade700
        : Colors.orange.shade800;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: btnColor, width: 2),
        ),
        title: Row(
          children: [
            Icon(
              esBaja ? Icons.person_add_rounded : Icons.person_off_outlined,
              color: btnColor,
              size: 28,
            ),
            const SizedBox(width: 12),
            Text(
              titulo,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        content: Text(msg, style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'CANCELAR',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: btnColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              btnText,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      final repo = ref.read(contratosRepositoryProvider);
      try {
        final updates = esBaja
            ? BajaTemporal.alReincorporar(alumno)
            : BajaTemporal.alDarDeBaja(
                alumno,
                ahoraUtcIso: ArTime.nowUtcIso(),
              );
        await repo.actualizarContrato(alumno.id, updates);
        if (esBaja) {
          // Su ficha se rehace desde los pagos en el momento: la 6.0.0 la
          // armaba contando la mora hasta el día de la baja (ver
          // MoraTrackedRecovery.reconciliarTodos, soloContratos).
          await ref
              .read(syncEngineProvider)
              .revisarMora(soloContratos: {alumno.id});
        }
        // Con la fiesta sorteada, la puerta lo sigue: una baja sale de la
        // lista con su familia, y al reincorporarse vuelve.
        await ref
            .read(puertaAlDiaProvider)
            .trasLosAlumnos(widget.evento.id, [alumno.id]);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                esBaja
                    ? 'Alumno reincorporado. Su mora cuenta cuota por cuota, como la de cualquiera.'
                    : 'Alumno en baja temporal. Sale de los cobros y de los totales.',
              ),
              backgroundColor: esBaja ? Colors.teal : Colors.orange,
            ),
          );
          _fetchDatos(cargaSilenciosa: true);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al cambiar estado del alumno: $e'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    }
  }

  Future<void> _eliminarAlumnoPermanente(ContratoAlumno alumno) async {
    if (!mounted) return;
    final nombreLimpio = alumno.nombreAlumno.replaceFirst('[BAJA]', '').trim();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Colors.redAccent, width: 2),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.delete_forever_rounded,
              color: Colors.redAccent,
              size: 28,
            ),
            const SizedBox(width: 12),
            Text(
              'ELIMINAR DEFINITIVO',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        content: Text(
          '¿Está seguro de que desea eliminar a $nombreLimpio de forma permanente? Esta acción borrará el registro y todos sus pagos asociados de la base de datos de forma irreversible.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'CANCELAR',
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'ELIMINAR DEFINITIVAMENTE',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      final repo = ref.read(contratosRepositoryProvider);
      try {
        await repo.eliminarContratoPermanente(alumno.id);
        // Sus filas de la puerta se van con él: después ya no hay forma de
        // saber cuáles eran.
        await ref
            .read(puertaAlDiaProvider)
            .trasEliminar(widget.evento.id, alumno.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Alumno eliminado definitivamente de la base de datos',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          _fetchDatos(cargaSilenciosa: true);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al eliminar alumno: $e'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    }
  }

  void _mostrarModalDetalleAcompanantes(ContratoAlumno alumno) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'LISTA DE ACOMPAÑANTES',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            Text(
              alumno.nombreAlumno,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: alumno.nombresAcompanantes.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No hay acompañantes registrados nominalmente.',
                        style: TextStyle(
                          fontStyle: FontStyle.italic,
                          color: Colors.grey,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: alumno.nombresAcompanantes.length,
                    separatorBuilder: (_, index) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 12,
                          backgroundColor: Colors.blue.withValues(alpha: 0.1),
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue,
                            ),
                          ),
                        ),
                        title: Text(
                          alumno.nombresAcompanantes[index],
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                          ),
                        ),
                        dense: true,
                      );
                    },
                  ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CERRAR'),
          ),
        ],
      ),
    );
  }

  /// Pagos de quienes tienen mesa extra, para avisar si alguno pagó una mesa
  /// que no figura en su cantidad. Solo lectura.
  /// Pagos de todos los alumnos, agrupados por contrato. Los usan los avisos del
  /// sorteo, lo pagado de cada uno ([pagosPorAlumno]) y la Planilla.
  Future<Map<String, List<Map<String, dynamic>>>> _pagosPorContrato(
    ContratosRepository repo,
    List<ContratoAlumno> alumnos,
  ) async {
    final ids = [for (final a in alumnos) a.id];
    final out = <String, List<Map<String, dynamic>>>{};
    for (final p in await repo.getPagosForContratoIds(ids)) {
      final id = p['contrato_alumno_id'] as String?;
      if (id != null) out.putIfAbsent(id, () => []).add(p);
    }
    return out;
  }

  /// La planilla del sorteo: una hoja por división, con lo pagado de cada uno
  /// (para marcar lo que no tiene nada pagado) y las notas operativas (las
  /// observaciones de la versión interna).
  ///
  /// Antes pregunta qué versión y cómo se imprime y, si después del sorteo se
  /// sorteó a los que faltaban, si va toda la escuela o solo ellos
  /// ([elegirOpcionesPlanillaSorteo]). Se ofrece también al terminar el
  /// sorteo: ahí [sugerirUltimos] deja elegidos a los recién sorteados.
  Future<void> _generarPlanillaSorteo({bool sugerirUltimos = false}) async {
    if (_alumnos.isEmpty) return;
    final repo = ref.read(contratosRepositoryProvider);
    final alumnos = List<ContratoAlumno>.from(_alumnos);
    try {
      // Quién sorteó y cuándo, y si después se cambió algo a mano: va arriba de
      // cada hoja, para poder responder una queja con el papel en la mano. Se
      // lee antes de preguntar: de ahí sale si hay últimos sorteados.
      final registros = await ref
          .read(sorteosMesasRepositoryProvider)
          .delEvento(widget.evento.id);
      // Y los cambios de mesa hechos desde el plano, con su motivo: sin ellos
      // contarían como "a mano".
      final movimientos = await ref
          .read(mesasMovimientosRepositoryProvider)
          .delEvento(widget.evento.id);
      if (!mounted) return;
      final ultimos = UltimosSorteados.de(
        registros,
        alumnos,
        movimientos: movimientos,
      );
      final opciones = await elegirOpcionesPlanillaSorteo(
        context: context,
        ultimos: ultimos,
        sugerirUltimos: sugerirUltimos,
      );
      if (opciones == null || !mounted) return;

      final pagos = pagosPorAlumno(
        alumnos,
        await _pagosPorContrato(repo, alumnos),
      );
      final lineaSorteo = RegistroSorteo.lineaParaPlanilla(
        RegistroSorteo.resumir(registros, alumnos, movimientos: movimientos),
      );
      // Si la fiesta tiene plano, de ahí salen las mesas del pasto (a quién
      // avisar) y el bloque de cada división. Si no se puede leer, la
      // planilla sale como siempre.
      PlanoEvento? plano;
      try {
        plano = await ref
            .read(planosEventoRepositoryProvider)
            .obtener(widget.evento.id);
      } catch (e) {
        debugPrint('⚠️ Planilla del sorteo sin el plano de la fiesta: $e');
      }
      await PdfService.generarPlanillaSorteo(
        widget.evento,
        opciones.soloUltimos
            ? [
                for (final a in alumnos)
                  if (ultimos!.familias.contains(a.id)) a,
              ]
            : alumnos,
        pagos: pagos,
        notas: _notasOperativasPorContrato,
        repartos: _repartosPorContrato,
        pasto: plano?.armadoONull?.pasto ?? const {},
        bloques: plano?.config.bloques ?? const [],
        lejos: RegistroSorteo.lejosDeLosSorteos(registros),
        lineaSorteo: lineaSorteo,
        soloUltimos: opciones.soloUltimos,
        version: opciones.version,
        blancoYNegro: opciones.blancoYNegro,
        vertical: opciones.vertical,
        orden: opciones.orden,
        // Las entradas que se compran aparte: con descuento las de lo que la
        // familia tenía al sorteo, sin descuento las de lo que agregó después.
        foto: LugaresAlSorteo.vigente(registros, vistos: await _lugaresVistos()),
        descuentoPct: await _descuentoDeLosLugares(),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo generar la planilla: $e')),
      );
    }
  }

  /// Lo que cada familia tuvo cargado cuando se le bajó algo (30-nov-2026): lo
  /// sacado después del sorteo y vuelto a poner va sin descuento. Si no se
  /// puede leer, nada (cuenta solo lo anotado al sorteo, como antes).
  Future<List<LugarVisto>> _lugaresVistos() async {
    try {
      return await ref.read(lugaresVistosRepositoryProvider).delEvento(widget.evento.id);
    } catch (_) {
      return const [];
    }
  }

  /// El descuento de las entradas de los lugares adicionales que el jefe puso
  /// en PRECIOS de esta fiesta. Viene en 50; sin precio cargado, o donde no
  /// hay base (la web), también.
  Future<double> _descuentoDeLosLugares() async {
    try {
      if (!ref.read(entradasEnEsteEquipoProvider)) return ConfigEntradas.kDescuentoDeLosLugares;
      final config =
          await ref.read(entradasDeLaFiestaProvider).config(widget.evento.id);
      return config?.descuentoLugaresPct ?? ConfigEntradas.kDescuentoDeLosLugares;
    } catch (_) {
      return ConfigEntradas.kDescuentoDeLosLugares;
    }
  }

  Future<void> _avisarSorteo(String titulo, String mensaje) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('ENTENDIDO'),
          ),
        ],
      ),
    );
  }

  Future<void> _cargarRespaldoSorteo() async {
    final r = await RespaldoSorteo.leer(widget.evento.id);
    if (mounted) setState(() => _hayRespaldoSorteo = r != null);
  }

  /// Sortear, deshacer y restaurar cambian el salón, y eso lo hace solo el
  /// jefe. La barra ya los muestra apagados sin modo jefe; esta es la segunda
  /// llave, por si algún camino llega igual hasta acá.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('$kSoloEnModoJefe: el sorteo lo hace el jefe.'),
        ),
      );
    }
    return true;
  }

  /// Sorteo de mesas, pensado para no fallar (ver [SorteoMesasMotor]):
  ///
  /// 1. Si otra PC ya asignó mesas que todavía no llegaron, no sortea: sería
  ///    repartir dos veces los mismos números.
  /// 2. El diálogo propone la capacidad con la que todo entra y no deja
  ///    sortear con menos.
  /// 3. Al confirmar se relee la base; si la lista cambió mientras el diálogo
  ///    estaba abierto, se vuelve a mostrar con los datos nuevos.
  /// 4. Se valida el resultado entero y se guarda en una sola transacción.
  ///
  /// Escribe **solo** `numero_mesa`: no toca cuentas ni pagos.
  Future<void> _sortearMesas() async {
    if (_frenaSinModoJefe()) return;
    final repo = ref.read(contratosRepositoryProvider);
    final eventoId = widget.evento.id;
    final titulo = widget.evento.cliente?.nombreCompleto ?? 'Evento masivo';

    setState(() => _isLoading = true);
    final distintos = await repo.mesasDeOtraPcSinBajar(eventoId);
    // El plano de la fiesta, si tiene. Primero la nube, por si la otra PC lo
    // cambió hace un momento; sin red, el de esta PC. Sin plano, el sorteo es
    // el de siempre. Si recién se vio que no hay conexión, no se espera a la
    // nube para nada.
    final hayRed = distintos != null;
    final lectura = await _leerPlano(eventoId, nube: hayRed);
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (distintos != null && distintos > 0) {
      await _avisarSorteo(
        'La otra PC tiene mesas sin bajar',
        'En la nube hay números de mesa de $distintos alumno(s) que todavía no '
            'llegaron a esta PC. Esperá unos segundos a que sincronice y volvé '
            'a abrir el sorteo, para no repartir dos veces los mismos números.',
      );
      return;
    }
    if (distintos == null) {
      final seguir = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Sin conexión'),
          content: const Text(
            'No se puede verificar si la otra PC ya sorteó mesas en esta '
            'institución. Seguí solo si el sorteo se hace únicamente en esta PC.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('CANCELAR'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('SEGUIR'),
            ),
          ],
        ),
      );
      if (seguir != true || !mounted) return;
    }

    // Con el salón vacío tampoco: primero se ponen las mesas.
    final problema = lectura.problemaParaSortear;
    if (problema != null) {
      await _avisarSorteo('No se puede sortear todavía', problema);
      return;
    }
    var plano = lectura.plano;

    SorteoMesasDialogResult? elegido;
    String? novedad;
    while (mounted) {
      final alumnos = await repo.getByEvento(eventoId);
      final pagosCrudos = await _pagosPorContrato(repo, alumnos);
      final pagos = pagosPorAlumno(alumnos, pagosCrudos);
      final avisos = SalonMesas.avisos(
        alumnos,
        pagosPorContrato: pagosCrudos,
      );
      if (!mounted) return;
      final config = await mostrarSorteoMesasDialog(
        context: context,
        tituloInstitucion: titulo,
        alumnos: alumnos,
        avisos: avisos,
        pagos: pagos,
        inicial: elegido,
        novedad: novedad,
        plano: plano,
        // Para el tilde "Cumplimiento debido" del cartel (6.7.1).
        eventoId: eventoId,
        pagosCrudos: pagosCrudos,
      );
      if (config == null || !mounted) return;

      // Lo que decide el sorteo es la lista **y** lo pagado: un cobro que
      // entró con el diálogo abierto también obliga a volver a mirar. Con
      // plano, también las divisiones y el plano mismo (mesas fijas o libres).
      setState(() => _isLoading = true);
      final frescos = await repo.getByEvento(eventoId);
      final crudosFrescos = await _pagosPorContrato(repo, frescos);
      final pagosFrescos = pagosPorAlumno(frescos, crudosFrescos);
      // El plano se vuelve a pedir a la nube: si la otra PC fijó una mesa con
      // el diálogo abierto, todavía puede no haber bajado, y sortear con el de
      // esta PC le pisaría el cambio (el plano sube como una fila entera).
      final lecturaFresca = await _leerPlano(eventoId, nube: hayRed);
      if (!mounted) return;
      setState(() => _isLoading = false);
      final problemaFresco = lecturaFresca.problemaParaSortear;
      if (problemaFresco != null) {
        await _avisarSorteo('No se sorteó nada', problemaFresco);
        return;
      }
      final planoFresco = lecturaFresca.plano;
      // Sin plano, las divisiones no deciden nada: se mira lo de siempre.
      final conPlano = plano != null || planoFresco != null;
      final cambioElPlano = conPlano &&
          (SorteoConPlano.firmaDivisiones(frescos) !=
                  SorteoConPlano.firmaDivisiones(alumnos) ||
              planoFresco?.huella != plano?.huella);
      if (SorteoMesasMotor.firma(frescos) != SorteoMesasMotor.firma(alumnos) ||
          firmaPagos(frescos, pagosFrescos) != firmaPagos(alumnos, pagos) ||
          cambioElPlano) {
        elegido = config;
        plano = planoFresco;
        novedad = conPlano
            ? 'La lista cambió mientras el sorteo estaba abierto (por '
                'ejemplo, la otra PC cargó un alumno, un cobro o tocó el '
                'plano). Estos son los datos actualizados: revisalos y volvé '
                'a tocar SORTEAR.'
            : 'La lista cambió mientras el sorteo estaba abierto (por '
                'ejemplo, la otra PC cargó un alumno o un cobro). Estos son '
                'los datos actualizados: revisalos y volvé a tocar SORTEAR.';
        continue;
      }
      await _ejecutarSorteo(
        frescos,
        config,
        pagosFrescos,
        planoFresco,
        crudosFrescos,
      );
      return;
    }
  }

  /// Después de un cobro: si con ese pago a la familia le toca una mesa y el
  /// sorteo ya pasó, el programa se la da sola ([MesaNuevaSola], 6.5.1) y lo
  /// dice. No es del jefe ni pregunta por el modo jefe: todo lo que decide y
  /// lo angosto que es está en ese servicio. Corre detrás de la subida, sin
  /// frenar el cobro ni el recibo.
  Future<void> _darMesaNuevaSiToca(MesaNuevaSola sola) async {
    final r = await mirarMesaNueva(sola, widget.evento.id);
    if (!mounted) return;
    if (r.estado == EstadoMesaNueva.dio) {
      await _fetchDatos(cargaSilenciosa: true);
      if (!mounted) return;
    }
    final aviso = r.aviso;
    if (aviso == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 10),
        content: Text(aviso),
      ),
    );
  }

  /// El plano de la fiesta para sortear, deshacer o restaurar (ver
  /// [leerPlanoParaSortear]): la nube primero y, sin red, el de esta PC.
  Future<LecturaPlano> _leerPlano(String eventoId, {required bool nube}) {
    final planos = ref.read(planosEventoRepositoryProvider);
    return leerPlanoParaSortear(
      deLaNube: () => planos.traerDeLaNube(eventoId),
      deEstaPc: () => planos.obtener(eventoId),
      consultarNube: nube,
    );
  }

  bool get _hayConexion =>
      ref.read(connectivityServiceProvider).currentStatus ==
      AppConnectivity.online;

  Future<void> _ejecutarSorteo(
    List<ContratoAlumno> alumnos,
    SorteoMesasDialogResult config,
    Map<String, PagoAlumno> pagos,
    PlanoEvento? plano,
    Map<String, List<Map<String, dynamic>>> pagosCrudos,
  ) async {
    if (_frenaSinModoJefe()) return;
    final repo = ref.read(contratosRepositoryProvider);
    final autoSyncCheckpoint = DateTime.now().toUtc();
    setState(() => _isLoading = true);
    try {
      // Lo mismo que mostró el diálogo, con los datos recién leídos.
      final exclusion = exclusionSorteo(
        candidatos: candidatosPorPago(alumnos, pagos),
        soloPagado: config.soloPagado,
        incluirBase: config.incluirBase,
        incluirExtras: config.incluirExtras,
      );
      if (plano != null && config.modo != null) {
        await _ejecutarSorteoConPlano(
          alumnos,
          config,
          exclusion,
          plano,
          autoSyncCheckpoint,
          pagos,
          pagosCrudos,
        );
        return;
      }
      final pedidos = SorteoMesasMotor.pedidos(
        alumnos,
        separaciones: config.separaciones,
        sinMesa: exclusion.sinMesa,
        soloBase: exclusion.soloBase,
      );
      final ocupadas = SorteoMesasMotor.ocupadas(alumnos);
      final asignaciones = SorteoMesasMotor.sortear(
        pedidos: pedidos,
        ocupadas: ocupadas,
        capacidad: config.capacidadSalon,
        ordenLejos: SorteoMesasMotor.ordenPorNumero(config.distancias),
      );
      // Red de seguridad: no debería encontrar nada nunca. Si encuentra algo,
      // no se guarda ni un número.
      final problema = SorteoMesasMotor.validar(
        pedidos: pedidos,
        ocupadas: ocupadas,
        capacidad: config.capacidadSalon,
        asignaciones: asignaciones,
      );
      if (problema != null) {
        debugPrint('Sorteo frenado por la validación final: $problema');
        if (mounted) {
          await _avisarSorteo(
            'No se guardó nada',
            'El control final encontró un problema y el sorteo no se guardó: '
                '$problema',
          );
        }
        return;
      }

      final numeros = {
        for (final e in asignaciones.entries)
          e.key: MesasExtraUtils.formatearAsignacionMesas(e.value),
      };
      await repo.asignarNumerosMesa(
        numeros,
        registro: _registroSorteo(
          TipoRegistroSorteo.sorteo,
          numeros,
          antes: UltimosSorteados.antesDe(alumnos, numeros),
          lejos: _lejosParaElRegistro(config, numeros),
          lugares: LugaresAlSorteo.sacar(alumnos),
        ),
      );
      // La puerta sigue al sorteo. Antes de subir, para que viaje junto.
      final puerta =
          await ref.read(puertaAlDiaProvider).trasElSalon(widget.evento.id);
      await ref
          .read(cajaAutoSyncServiceProvider)
          .afterMassiveMutation(
            startedAt: autoSyncCheckpoint,
            isPayment: false,
          );
      await _fetchDatos(cargaSilenciosa: true);

      if (mounted) {
        final separadas = pedidos.where((p) => p.separadas > 0).length;
        final conSillas = alumnos
            .where(
              (a) =>
                  asignaciones.containsKey(a.id) &&
                  SalonMesas.sillasExtra(a) > 0,
            )
            .length;
        final sinMesa = exclusion.sinMesa.length;
        final soloBase = exclusion.soloBase.length;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 12),
            action: SnackBarAction(
              label: 'PLANILLA',
              onPressed: () =>
                  _generarPlanillaSorteo(sugerirUltimos: true),
            ),
            content: Text(
              'Sorteo listo: ${asignaciones.length} alumno(s) con mesa'
              '${separadas > 0 ? ' · $separadas con mesas separadas' : ''}'
              '${conSillas > 0 ? ' · $conSillas con sillas extra' : ''}'
              '${sinMesa > 0 ? ' · $sinMesa sin mesa por no tener nada pagado' : ''}'
              '${soloBase > 0 ? ' · $soloBase con mesas extra sin pagar: solo mesa base' : ''}'
              '${_renglonPuerta(puerta)}.',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error en sorteo: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se guardó nada. Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// El sorteo sobre el plano de la fiesta (por bloques o entero). El motor es
  /// el mismo; [SorteoConPlano] le arma las entradas. Los números, el renglón
  /// del registro y los bloques del plano van en **una sola transacción**, y
  /// suben en el momento para que la otra PC los vea en segundos.
  Future<void> _ejecutarSorteoConPlano(
    List<ContratoAlumno> alumnos,
    SorteoMesasDialogResult config,
    ExclusionSorteo exclusion,
    PlanoEvento plano,
    DateTime checkpoint,
    Map<String, PagoAlumno> pagos,
    Map<String, List<Map<String, dynamic>>> pagosCrudos,
  ) async {
    if (_frenaSinModoJefe()) return;
    final repo = ref.read(contratosRepositoryProvider);
    // De lo elegido en el cartel a lo que se sortea: el mismo camino que usan
    // la ventana de prueba y las pruebas de punta a punta (16-nov-2026).
    final delCartel = SorteoDelCartel.armar(
      eventoId: widget.evento.id,
      plano: plano,
      alumnos: alumnos,
      config: config,
      exclusion: exclusion,
      pagos: pagos,
      pagosCrudos: pagosCrudos,
      hoyAr: ArTime.nowAr(),
      ahora: ArTime.nowUtc(),
      por: quienOpera(ref),
    );
    if (!delCartel.sePuede) {
      if (mounted) {
        await _avisarSorteo('No se guardó nada', delCartel.problema!);
      }
      return;
    }
    final orden = delCartel.orden;
    final nuevas = delCartel.nuevas;
    final configDelPlano = delCartel.configDelPlano!;
    final entrada = delCartel.entrada!;
    final ResultadoSorteoPlano resultado;
    try {
      resultado = delCartel.sortear();
    } on StateError catch (e) {
      // El diálogo no deja llegar acá si no entra; si igual pasa, que se lea.
      debugPrint('Sorteo con plano: no entra. ${e.message}');
      if (mounted) {
        await _avisarSorteo(
          'No se guardó nada',
          'No se pudo sortear sobre el plano: ${e.message} Volvé a abrir el '
              'sorteo y revisá el salón.',
        );
      }
      return;
    }
    if (resultado.asignaciones.isEmpty) {
      // Sin esto se avisaba "Sorteo listo: 0 familias" sin haber guardado nada.
      if (mounted) {
        await _avisarSorteo(
          'No había nada para sortear',
          'Ninguna familia quedó para recibir mesa sobre el plano.'
              '${resultado.avisos.isEmpty ? '' : '\n\n${resultado.avisos.join('\n')}'}',
        );
      }
      return;
    }
    // Red de seguridad: no debería encontrar nada nunca. Si encuentra algo, no
    // se guarda ni un número. Con "Cumplimiento debido", además: cada familia
    // en la mesa que le tocó.
    final problema = delCartel.controlFinal(resultado);
    if (problema != null) {
      debugPrint('Sorteo con plano frenado por la validación final: $problema');
      if (mounted) {
        await _avisarSorteo(
          'No se guardó nada',
          'El control final encontró un problema y el sorteo no se guardó: '
              '$problema',
        );
      }
      return;
    }

    final numeros = {
      for (final e in resultado.asignaciones.entries)
        e.key: MesasExtraUtils.formatearAsignacionMesas(e.value),
    };
    final registro = _registroSorteo(
      TipoRegistroSorteo.sorteo,
      numeros,
      antes: UltimosSorteados.antesDe(alumnos, numeros),
      lejos: _lejosParaElRegistro(config, numeros),
      zonas: _zonasParaElRegistro(config, numeros),
      alFinal: _alFinalParaElRegistro(entrada, resultado),
      // Con familias ya sentadas, el tilde las cambió de lugar: queda dicho,
      // para que deshacer solo este sorteo las devuelva a donde estaban.
      reacomodo: orden != null && orden.cambian > 0,
      unaMesaPrimero: config.unaMesaPrimero,
      lugares: LugaresAlSorteo.sacar(alumnos),
      nuevas: nuevas == null
          ? null
          : {
              for (final e in nuevas.porAlumno.entries)
                if (numeros.containsKey(e.key)) e.key: e.value.join(', '),
            },
    );
    final planoNuevo = plano.copyWith(
      // Con mesas nuevas, el salón también cambia: viaja en la misma
      // transacción que los números.
      armado: nuevas?.armado,
      modoSorteo: config.modo,
      config: configDelPlano.copyWith(
        bloques: resultado.bloques.isNotEmpty
            ? resultado.bloques
            : configDelPlano.bloques,
        ordenDivisiones: config.ordenDivisiones,
      ),
      hechoPor: quienOpera(ref),
      ahora: ArTime.nowUtc(),
    );
    await repo.asignarNumerosMesa(
      numeros,
      registro: registro,
      plano: planoNuevo,
    );
    // La puerta sigue al sorteo. Antes de subir, para que viaje junto.
    final puerta =
        await ref.read(puertaAlDiaProvider).trasElSalon(widget.evento.id);
    // El aviso de "quedó en esta PC" mira todo lo del sorteo, no solo su
    // renglón: los números y el plano también tienen que haber subido.
    final subio = await subirYa(
          ref.read(syncEngineProvider),
          tabla: 'sorteos_mesas',
          registroId: registro.id,
          desde: checkpoint,
        ) &&
        !await quedaEnCola({
          'planos_evento': [planoNuevo.id],
          'contratos_alumnos': numeros.keys,
        });
    await _fetchDatos(cargaSilenciosa: true);
    if (!mounted) return;
    if (resultado.avisosLejos.isNotEmpty) {
      await _avisarSorteo(
        'Las mesas "lejos"',
        resultado.avisosLejos.join('\n'),
      );
      if (!mounted) return;
    }

    final bloques = resultado.bloques.isEmpty
        ? ''
        : ' · ${[
            for (final b in resultado.bloques) b.texto(),
          ].join(', ')}';
    final sinMesa = exclusion.sinMesa.length;
    final soloBase = exclusion.soloBase.length;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 12),
        action: SnackBarAction(
          label: 'PLANILLA',
          onPressed: () => _generarPlanillaSorteo(sugerirUltimos: true),
        ),
        content: Text(
          'Sorteo listo: ${resultado.asignaciones.length} familia(s) con mesa'
          '$bloques'
          '${nuevas == null ? '' : ' · ${nuevas.mesas.length == 1 ? 'mesa nueva al fondo' : 'mesas nuevas al fondo'}: ${nuevas.mesas.map((m) => m.numero).join(', ')}'}'
          '${sinMesa > 0 ? ' · $sinMesa sin mesa por no tener nada pagado' : ''}'
          '${soloBase > 0 ? ' · $soloBase con mesas extra sin pagar: solo mesa base' : ''}'
          '${resultado.avisos.isEmpty ? '' : ' · ${resultado.avisos.length} aviso(s)'}'
          '${_renglonPuerta(puerta)}'
          '${subio ? '' : ' · guardado en esta PC; sube cuando vuelva la conexión'}.',
        ),
      ),
    );
  }

  /// Las mesas de hoy y los últimos sorteados, recién leídos: lo que muestra el
  /// aviso de deshacer, y contra lo que se compara antes de guardar.
  Future<({List<ContratoAlumno> conMesa, UltimosSorteados? ultimos})>
      _paraDeshacer(String eventoId) async {
    final alumnos =
        await ref.read(contratosRepositoryProvider).getByEvento(eventoId);
    final registros =
        await ref.read(sorteosMesasRepositoryProvider).delEvento(eventoId);
    final movimientos =
        await ref.read(mesasMovimientosRepositoryProvider).delEvento(eventoId);
    return (
      conMesa: [
        for (final a in alumnos)
          if (a.numeroMesa?.trim().isNotEmpty ?? false) a,
      ],
      ultimos: UltimosSorteados.de(
        registros,
        alumnos,
        movimientos: movimientos,
      ),
    );
  }

  /// Deshacer el sorteo. Antes pregunta qué ([mostrarDeshacerSorteoDialog]):
  /// **todo** —el número de mesa de todos los alumnos del evento, también los
  /// de baja— o **solo los últimos sorteados** ([UltimosSorteados]), que
  /// vuelven a como estaban antes de ese sorteo sin tocar a nadie más. Siempre
  /// guarda antes una copia local ([RespaldoSorteo]) para poder restaurarlo.
  Future<void> _deshacerSorteoMesas() async {
    if (_frenaSinModoJefe()) return;
    final repo = ref.read(contratosRepositoryProvider);
    final eventoId = widget.evento.id;

    setState(() => _isLoading = true);
    int? distintos;
    ({List<ContratoAlumno> conMesa, UltimosSorteados? ultimos})? visto;
    try {
      // Si la otra PC sorteó o cambió mesas y todavía no bajó, los "últimos
      // sorteados" de esta PC no son los últimos.
      distintos = await repo.mesasDeOtraPcSinBajar(eventoId);
      visto = await _paraDeshacer(eventoId);
    } catch (e) {
      debugPrint('Error al leer las mesas para deshacer: $e');
    }
    if (!mounted) return;
    setState(() => _isLoading = false);
    if (visto == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudieron leer las mesas. Probá de nuevo.'),
        ),
      );
      return;
    }
    if (distintos != null && distintos > 0) {
      await _avisarSorteo(
        'La otra PC tiene mesas sin bajar',
        'En la nube hay números de mesa de $distintos alumno(s) que todavía no '
            'llegaron a esta PC. Esperá unos segundos a que sincronice y volvé '
            'a abrir Deshacer sorteo.',
      );
      return;
    }
    final conMesa = visto.conMesa;
    if (conMesa.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay alumnos con mesa asignada para deshacer.'),
        ),
      );
      return;
    }

    // Al deshacer todo se vacía la lista de la puerta, y con ella los ingresos
    // que alguien haya marcado: el aviso lo dice antes, con el número.
    final adentro = await ref.read(puertaAlDiaProvider).adentro(eventoId);
    if (!mounted) return;
    final alcance = await mostrarDeshacerSorteoDialog(
      context: context,
      conMesa: conMesa.length,
      ultimos: visto.ultimos,
      adentroEnLaPuerta: adentro,
    );
    if (alcance == null || !mounted) return;
    final parcial = alcance == AlcanceDeshacer.ultimos;
    // Lo que se guardaría con lo que se leyó: lo que mostró el aviso, y después
    // lo mismo con los datos recién leídos.
    LoQueSeDeshace? loQueSeDeshace(
      ({List<ContratoAlumno> conMesa, UltimosSorteados? ultimos}) leido,
    ) {
      if (!parcial) return LoQueSeDeshace.todo(leido.conMesa);
      final ultimos = leido.ultimos;
      return ultimos == null ? null : LoQueSeDeshace.soloUltimos(ultimos);
    }

    final mostrado = loQueSeDeshace(visto)!;

    final autoSyncCheckpoint = DateTime.now().toUtc();
    setState(() => _isLoading = true);
    try {
      // Se guarda lo que mostró el aviso. Si mientras estaba abierto cambió una
      // mesa (la otra PC, o algo que bajó), no se guarda nada.
      final fresco = await _paraDeshacer(eventoId);
      final aGuardar = loQueSeDeshace(fresco);
      if (aGuardar == null || !aGuardar.mismoQue(mostrado)) {
        if (mounted) {
          await _avisarSorteo(
            'No se deshizo nada',
            'Las mesas cambiaron mientras este aviso estaba abierto (por '
                'ejemplo, la otra PC guardó algo). Volvé a abrir Deshacer '
                'sorteo para ver cómo quedaron.',
          );
        }
        return;
      }

      // El plano, de la nube si hay red: se reescribe entero, y con el de esta
      // PC se pisaría una mesa que la otra acaba de fijar. Si no se puede leer,
      // el plano no se toca y los números se deshacen igual.
      final plano = (await _leerPlano(eventoId, nube: _hayConexion)).plano;
      // Con plano, los bloques del sorteo deshecho dejan de valer: el próximo
      // sorteo los vuelve a armar (en el orden que se elija ese día). Al
      // deshacer solo a los últimos se quedan, porque son del sorteo anterior,
      // salvo que los últimos fueran el único sorteo en pie. Las mesas fijas y
      // libres se conservan siempre.
      final bloques = aGuardar.seVanLosBloques
          ? plano?.config.bloques ?? const <BloqueDivision>[]
          : const <BloqueDivision>[];
      // La copia primero: sin copia a salvo no se borra nada. Lleva también los
      // bloques que se van, para que Restaurar los devuelva.
      await RespaldoSorteo.guardar(
        eventoId,
        aGuardar.tenian,
        bloques: bloques,
        quedaron: aGuardar.quedan ?? const {},
      );
      // El registro guarda lo que había: queda en la nube quién deshizo, y qué.
      await repo.asignarNumerosMesa(
        aGuardar.numeros,
        registro: _registroSorteo(
          TipoRegistroSorteo.deshacer,
          aGuardar.tenian,
          quedan: aGuardar.quedan,
        ),
        plano: plano == null || bloques.isEmpty
            ? null
            : plano.copyWith(
                config: plano.config.copyWith(bloques: const []),
                hechoPor: quienOpera(ref),
                ahora: ArTime.nowUtc(),
              ),
      );
      // La puerta sigue al sorteo: si ya nadie tiene mesa, la lista de esta
      // fiesta se vacía; si quedan, se corrige. Antes de subir.
      final puerta = await ref.read(puertaAlDiaProvider).trasElSalon(eventoId);
      await ref
          .read(cajaAutoSyncServiceProvider)
          .afterMassiveMutation(
            startedAt: autoSyncCheckpoint,
            isPayment: false,
          );
      await _fetchDatos(cargaSilenciosa: true);
      if (mounted) {
        setState(() => _hayRespaldoSorteo = true);
        final n = aGuardar.numeros.length;
        final sinTocar = parcial ? fresco.ultimos!.noSeTocan.length : 0;
        final hecho = parcial
            ? '$n familia(s) volvieron a como estaban antes del último sorteo'
                '${sinTocar > 0 ? ' · $sinTocar no se tocaron' : ''}'
            : 'Mesas desasignadas ($n)';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(
              '$hecho${_renglonPuerta(puerta)}. Si fue un error: SORTEO → '
              'Restaurar sorteo anterior.',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error al deshacer mesas: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se deshizo nada. Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Devuelve los números de la copia guardada al deshacer, solo a quienes
  /// siguen sin mesa y sin pisar ningún número que hoy esté ocupado.
  /// El nombre con el que la fiesta sale en el Excel del delegado y en su link.
  String _institucionParaElDelegado(List<ContratoAlumno> alumnos) =>
      EventoPresentacion.institucionOEventoParaPdf(
        evento: widget.evento,
        institucionAlumno: [
          for (final a in alumnos)
            if (!a.esBajaTemporal && (a.institucion ?? '').trim().isNotEmpty)
              a.institucion,
        ].firstOrNull,
      );

  /// PLANILLAS → "Link para los delegados" (6.9.2): la ventana del link de
  /// esta fiesta. Se llega también desde la alerta del Centro de Comando.
  ///
  /// Solo el jefe: el renglón ya llega apagado sin modo jefe, y acá está la
  /// segunda llave. **Es el único lugar que lee `linkDelDelegadoProvider`**
  /// (`test/solo_modo_jefe_test.dart`). La ventana no guarda nada en la
  /// grilla: TRAER LO CARGADO abre el "Antes de guardar" de siempre, con sus
  /// llaves.
  Future<void> _abrirLinkDeLosDelegados() async {
    if (!ref.read(esRolJefeProvider)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '$kSoloEnModoJefe: el link de los delegados lo maneja el jefe.',
          ),
        ),
      );
      return;
    }
    final link = ref.read(linkDelDelegadoProvider);
    final List<ContratoAlumno> alumnos;
    try {
      alumnos =
          await ref.read(contratosRepositoryProvider).getByEvento(widget.evento.id);
    } catch (e) {
      debugPrint('No se pudieron leer los alumnos para el link: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudieron leer los alumnos. Probá de nuevo.'),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => LinkDelDelegadoVentana(
        link: link,
        eventoId: widget.evento.id,
        fiesta: _institucionParaElDelegado(alumnos),
        urlDelLink: urlDelLinkDelDelegado,
        onTraer: () => _abrirAcompanantesYMusica(traerDe: link),
      ),
    );
    ref.invalidate(avisosDelDelegadoProvider);
  }

  /// PLANILLAS → "Acompañantes y música": el Excel que completa el delegado
  /// de esta institución, para exportar y para importar de vuelta. Con
  /// [traerDe] (desde la ventana del link) abre ya en la revisión de lo que
  /// cargaron los delegados.
  ///
  /// Lo carga solo el jefe. El renglón ya llega apagado sin modo jefe; acá
  /// están las otras dos llaves: al abrir y, otra vez, justo antes de guardar.
  /// Lo que decide —qué se carga y qué no— está en `planilla_delegado.dart`.
  Future<void> _abrirAcompanantesYMusica({LinkDelDelegado? traerDe}) async {
    void soloJefe() {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '$kSoloEnModoJefe: los acompañantes y la música los carga el jefe.',
          ),
        ),
      );
    }

    if (!ref.read(esRolJefeProvider)) return soloJefe();
    final eventoId = widget.evento.id;
    final contratos = ref.read(contratosRepositoryProvider);
    final List<ContratoAlumno> alumnos;
    try {
      alumnos = await contratos.getByEvento(eventoId);
    } catch (e) {
      debugPrint('No se pudieron leer los alumnos para el Excel: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudieron leer los alumnos. Probá de nuevo.'),
          ),
        );
      }
      return;
    }
    if (!mounted) return;

    final importo = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AcompanantesMusicaDialog(
        eventoId: eventoId,
        institucion: _institucionParaElDelegado(alumnos),
        alumnos: alumnos,
        onGuardarArchivo: guardarPlanillaDelegado,
        onElegirArchivo: elegirPlanillaDelegado,
        // Desde la ventana del link (6.9.2): abre en la revisión de lo cargado.
        link: traerDe,
        traerAlAbrir: traerDe != null,
        onTrajo: () => ref.invalidate(avisosDelDelegadoProvider),
        onImportar: (cambios) async {
          if (!ref.read(esRolJefeProvider)) {
            throw StateError(kSoloEnModoJefe);
          }
          final desde = DateTime.now().toUtc();
          await contratos.cargarAcompanantesYMusica({
            for (final c in cambios) c.alumno.id: c.datos,
          });
          // Con la fiesta sorteada, los acompañantes entran a la lista de la
          // puerta. Antes de subir, para que viaje junto.
          final puerta = await ref.read(puertaAlDiaProvider).trasLosAlumnos(
            eventoId,
            [for (final c in cambios) c.alumno.id],
          );
          await ref
              .read(cajaAutoSyncServiceProvider)
              .afterMassiveMutation(startedAt: desde, isPayment: false);
          return puerta.fallo || !puerta.sinSorteo ? '${puerta.renglon}.' : null;
        },
      ),
    );
    if (importo == true && mounted) await _fetchDatos(cargaSilenciosa: true);
  }

  /// PLANILLAS → "Para el DJ" (22-nov-2026): la hoja con cada egresado, sus
  /// acompañantes y su música, y nada más (`PlanillaDjPdf`). Solo lee, así
  /// que no pide modo jefe. Se relee la base para que salga lo último que
  /// se cargó, también lo que trajo el link de los delegados.
  Future<void> _imprimirParaElDj() async {
    final List<ContratoAlumno> alumnos;
    try {
      alumnos = await ref
          .read(contratosRepositoryProvider)
          .getByEvento(widget.evento.id);
    } catch (e) {
      debugPrint('No se pudieron leer los alumnos para el DJ: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudieron leer los alumnos. Probá de nuevo.'),
          ),
        );
      }
      return;
    }
    try {
      final institucion = _institucionParaElDelegado(alumnos);
      final fuentes = await PdfService.fuentesOutfit();
      final bytes = await PlanillaDjPdf.construir(
        institucion: institucion,
        alumnos: alumnos,
        fechaFiesta: widget.evento.fechaEvento,
        regular: fuentes?.$1,
        negrita: fuentes?.$2,
      );
      if (!mounted) return;
      await PdfService.entregarPdf(
        bytes,
        PlanillaDjPdf.nombreDelArchivo(institucion),
        context: context,
      );
    } catch (e) {
      debugPrint('No se pudo armar la hoja para el DJ: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo armar la hoja para el DJ. Probá de nuevo.'),
        ),
      );
    }
  }

  /// Lo que se suma al aviso de un cambio del salón sobre la lista de la
  /// puerta, ya con su separador. Vacío si no hay nada para decir.
  String _renglonPuerta(PuertaAlDiaResultado puerta) =>
      puerta.renglon.isEmpty ? '' : ' · ${puerta.renglon}';

  /// Pone al día, a mano, la lista de la puerta (`invitados`) de esta fiesta:
  /// los alumnos y sus acompañantes con nombre, con la mesa sorteada, para que
  /// Recepción y el tótem digan dónde sentarse.
  ///
  /// La lista ya sigue sola al sorteo ([PuertaAlDia]); esto queda para lo que
  /// no pasa por el salón, como un nombre que corrigió el operario. Muestra
  /// antes lo que va a cambiar. No toca a quien ya ingresó, y solo saca las
  /// filas que salieron de los alumnos y ya no corresponden.
  Future<void> _pasarListaPuerta() async {
    // Segunda traba, por si se llega acá sin pasar por el menú.
    if (!kListaPuertaHabilitada) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('La lista de la puerta todavía no se pasa'),
          content: const SizedBox(
            width: 440,
            child: Text(
              '$kListaPuertaTrabadaLeyenda.\n\n'
              'Hasta entonces la lista de la puerta se podría leer y cambiar '
              'desde afuera, y lleva el nombre de cada alumno y de sus '
              'acompañantes.',
            ),
          ),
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
    final eventoId = widget.evento.id;
    final invitadosRepo = ref.read(invitadosRepositoryProvider);
    final online = ref.read(connectivityServiceProvider).currentStatus ==
        AppConnectivity.online;
    setState(() => _isLoading = true);
    PlanListaPuerta plan;
    try {
      // Baja primero lo que cargó la otra PC, para comparar contra la lista
      // real.
      plan = await ref.read(puertaAlDiaProvider).comoQuedaria(eventoId);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo armar la lista: $e')),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() => _isLoading = false);

    final lineas = renglonesPlanPuerta(plan, conConexion: online);

    if (!plan.hayCambios) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            plan.sinSorteo
                ? 'Esta fiesta todavía no está sorteada'
                : 'La lista de la puerta ya está al día',
          ),
          content: Text(
            plan.sinSorteo
                ? 'La lista de la puerta se arma sola cuando se sortean las '
                    'mesas. Hasta entonces Recepción y el tótem no muestran a '
                    'esta institución.'
                : lineas.join('\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pasar a la lista de la puerta'),
        content: SizedBox(
          width: 440,
          child: Text(
            '${plan.sinSorteo ? 'Esta fiesta ya no tiene mesas sorteadas: '
                    'Recepción y el tótem dejan de mostrarla.' : 'Recepción y '
                    'el tótem de ${widget.evento.tipo} van a mostrar a cada '
                    'alumno y sus acompañantes con la mesa sorteada.'}\n\n'
            '${lineas.join('\n')}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('PASAR'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    try {
      await invitadosRepo.aplicarListaPuerta(eventoId, plan);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Lista de la puerta al día: ${plan.personas} persona(s).',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo pasar la lista: $e')),
      );
    }
  }

  /// El renglón de `sorteos_mesas` para un sorteo, un deshacer o una
  /// restauración: qué quedó (o qué se sacó), quién y cuándo. Un sorteo y una
  /// restauración anotan además lo que ya tenía cada uno ([antes]), para poder
  /// deshacer solo ese renglón.
  SorteoMesasRegistro _registroSorteo(
    TipoRegistroSorteo tipo,
    Map<String, String> numeros, {
    Map<String, String>? antes,
    Map<String, String>? quedan,
    Map<String, String>? lejos,
    Map<String, String>? zonas,
    Map<String, String>? nuevas,
    Map<String, String>? alFinal,
    bool reacomodo = false,
    bool unaMesaPrimero = false,

    /// Lo que cada familia tenía cargado en ese momento (`LugaresAlSorteo`):
    /// las entradas de eso van con descuento; las de lo que agregue después,
    /// no. [lugaresEl], solo al restaurar: de cuándo son.
    Map<String, String>? lugares,
    DateTime? lugaresEl,
  }) =>
      SorteoMesasRegistro(
        id: UuidUtils.generate(),
        eventoId: widget.evento.id,
        tipo: tipo,
        lugares: lugares,
        lugaresEl: lugaresEl,
        resultado: numeros,
        antes: antes,
        quedan: quedan,
        lejos: lejos,
        zonas: zonas,
        nuevas: nuevas == null || nuevas.isEmpty ? null : nuevas,
        alFinal: alFinal == null || alFinal.isEmpty ? null : alFinal,
        reacomodo: reacomodo,
        unaMesaPrimero: unaMesaPrimero,
        hechoPor: quienOpera(ref),
        createdAt: ArTime.nowUtc(),
      );

  /// Qué tan lejos se pidió cada mesa de este sorteo: queda escrito en el renglón
  /// y de ahí lo lee la planilla. Null si nadie tildó "lejos".
  Map<String, String>? _lejosParaElRegistro(
    SorteoMesasDialogResult config,
    Map<String, String> numeros,
  ) {
    final lejos = {
      for (final e in config.distancias.entries)
        if (numeros.containsKey(e.key)) e.key: e.value.name,
    };
    return lejos.isEmpty ? null : lejos;
  }

  /// Dónde eligió el jefe las "lejos" de cada familia de este sorteo (6.5.0):
  /// queda escrito en el renglón ("45, 46"). Null si nadie eligió.
  Map<String, String>? _zonasParaElRegistro(
    SorteoMesasDialogResult config,
    Map<String, String> numeros,
  ) {
    final zonas = {
      for (final e in config.zonas.entries)
        if (numeros.containsKey(e.key) && e.value.isNotEmpty)
          e.key: (e.value.toList()..sort()).join(', '),
    };
    return zonas.isEmpty ? null : zonas;
  }

  /// Con "Las mesas adicionales: Al final" (6.6.1): qué mesas de cada familia
  /// fueron al final en este sorteo ("68, 69"). Queda escrito en el renglón.
  /// Null si no se eligió o ninguna fue.
  Map<String, String>? _alFinalParaElRegistro(
    EntradaSorteoPlano entrada,
    ResultadoSorteoPlano resultado,
  ) {
    final r = SorteoConPlano.delFinal(entrada, resultado);
    if (r.isEmpty) return null;
    return {for (final e in r.entries) e.key: e.value.join(', ')};
  }

  Future<void> _restaurarSorteoAnterior() async {
    if (_frenaSinModoJefe()) return;
    final repo = ref.read(contratosRepositoryProvider);
    final eventoId = widget.evento.id;
    final respaldo = await RespaldoSorteo.leer(eventoId);
    if (!mounted) return;
    if (respaldo == null) {
      setState(() => _hayRespaldoSorteo = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay una copia guardada para restaurar.'),
        ),
      );
      return;
    }
    final alumnos = await repo.getByEvento(eventoId);
    final plan = RespaldoSorteo.planRestauracion(respaldo, alumnos);
    if (!mounted) return;
    if (plan.aRestaurar.isEmpty) {
      await _avisarSorteo(
        'Nada para restaurar',
        'Los ${respaldo.numeros.length} alumno(s) de la copia ya tienen mesa o '
            'su número está ocupado. No se cambió nada.',
      );
      return;
    }

    final omitidos = plan.omitidos > 0
        ? '\n\n${plan.omitidos} no se restauran porque ya tienen mesa o su '
            'número está ocupado.'
        : '';
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restaurar sorteo anterior'),
        content: Text(
          'Se van a devolver los números de mesa de '
          '${plan.aRestaurar.length} alumno(s), tal como estaban el '
          '${ArTime.formatFechaHora(respaldo.fecha)}.$omitidos',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCELAR'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('RESTAURAR'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    final autoSyncCheckpoint = DateTime.now().toUtc();
    setState(() => _isLoading = true);
    try {
      // Con plano, vuelven también los bloques del sorteo restaurado: sin
      // ellos, los que llegan tarde ya no irían al bloque de su división.
      final planoHoy = (await _leerPlano(eventoId, nube: _hayConexion)).plano;
      final bloques = RespaldoSorteo.bloquesARestaurar(respaldo, planoHoy);
      // Restaurar no es sortear de nuevo: si con esto la fiesta vuelve a tener
      // sorteo, lo que cada familia tenía cargado sigue siendo lo de aquel día.
      final deAquelSorteo = LugaresAlSorteo.paraRestaurar(
        await ref.read(sorteosMesasRepositoryProvider).delEvento(eventoId),
      );
      await repo.asignarNumerosMesa(
        plan.aRestaurar,
        registro: _registroSorteo(
          TipoRegistroSorteo.restaurar,
          plan.aRestaurar,
          antes: UltimosSorteados.antesDe(alumnos, plan.aRestaurar),
          lugares: deAquelSorteo?.lugares,
          lugaresEl: deAquelSorteo?.del,
        ),
        plano: bloques == null
            ? null
            : planoHoy!.copyWith(
                config: planoHoy.config.copyWith(bloques: bloques),
                hechoPor: quienOpera(ref),
                ahora: ArTime.nowUtc(),
              ),
      );
      // La puerta sigue al sorteo: vuelve la lista con las mesas restauradas.
      final puerta = await ref.read(puertaAlDiaProvider).trasElSalon(eventoId);
      await ref
          .read(cajaAutoSyncServiceProvider)
          .afterMassiveMutation(
            startedAt: autoSyncCheckpoint,
            isPayment: false,
          );
      await _fetchDatos(cargaSilenciosa: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sorteo restaurado: ${plan.aRestaurar.length} alumno(s) con su '
              'mesa de antes${_renglonPuerta(puerta)}.',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error al restaurar mesas: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se restauró nada. Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _mostrarDialogContratosFirmados() async {
    final activos = _alumnos
        .where((a) => !a.nombreAlumno.startsWith('[BAJA]'))
        .toList();
    if (activos.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay alumnos activos para gestionar contratos.'),
        ),
      );
      return;
    }
    final repo = ref.read(contratosRepositoryProvider);
    final tituloEvento =
        widget.evento.cliente?.nombreCompleto.trim().isNotEmpty == true
        ? widget.evento.cliente!.nombreCompleto.trim()
        : 'Evento masivo';
    final autoSyncCheckpoint = DateTime.now().toUtc();
    final guardado = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContratosFirmadosBulkDialog(
        alumnos: activos,
        repository: repo,
        eventoTitulo: tituloEvento,
      ),
    );
    if (mounted && guardado == true) {
      await ref
          .read(cajaAutoSyncServiceProvider)
          .afterMassiveMutation(
            startedAt: autoSyncCheckpoint,
            isPayment: false,
          );
      await _fetchDatos(cargaSilenciosa: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Contratos firmados actualizados.')),
        );
      }
    }
  }

  Future<void> _aplicarContratoFirmadoSeleccionTabla(bool firmado) async {
    if (_idsSeleccionContratos.isEmpty) return;
    final ids = List<String>.from(_idsSeleccionContratos);
    final n = ids.length;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          firmado ? 'Marcar contrato firmado' : 'Quitar firma del contrato',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          firmado
              ? '¿Confirmás marcar como firmado el contrato de $n alumno(s) seleccionado(s)? '
                    'Se guardará de inmediato.'
              : '¿Querés quitar la marca de contrato firmado en $n alumno(s) seleccionado(s)? '
                    'Se guardará de inmediato.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: firmado
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: Colors.deepOrange.shade800,
                    foregroundColor: Colors.white,
                  ),
            child: Text(firmado ? 'Confirmar firma' : 'Quitar marca'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;

    final map = {for (final id in ids) id: firmado};
    final autoSyncCheckpoint = DateTime.now().toUtc();
    try {
      await ref
          .read(contratosRepositoryProvider)
          .actualizarContratoFirmadoBulk(map);
      await ref
          .read(cajaAutoSyncServiceProvider)
          .afterMassiveMutation(
            startedAt: autoSyncCheckpoint,
            isPayment: false,
          );
      if (!mounted) return;
      setState(() {
        for (final id in ids) {
          final idx = _alumnos.indexWhere((x) => x.id == id);
          if (idx != -1) {
            _alumnos[idx] = _alumnos[idx].copyWith(contratoFirmado: firmado);
          }
        }
        _idsSeleccionContratos.clear();
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              firmado
                  ? 'Contratos marcados como firmados.'
                  : 'Se quitó la marca de contrato firmado.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo actualizar: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _toggleContratoFirmado(ContratoAlumno alumno) async {
    if (alumno.nombreAlumno.startsWith('[BAJA]')) return;
    final nuevo = !alumno.contratoFirmado;
    final confirmar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(
          nuevo ? 'Confirmar contrato firmado' : 'Quitar firma del contrato',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          nuevo
              ? '¿Confirmás que ${alumno.nombreAlumno} firmó el contrato? '
                    'Esta acción se guarda de inmediato en el sistema.'
              : '¿Querés quitar la marca de contrato firmado para ${alumno.nombreAlumno}? '
                    'Esta acción se guarda de inmediato.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: nuevo
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: Colors.deepOrange.shade800,
                    foregroundColor: Colors.white,
                  ),
            child: Text(nuevo ? 'Confirmar firma' : 'Quitar marca'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    final repo = ref.read(contratosRepositoryProvider);
    final autoSyncCheckpoint = DateTime.now().toUtc();
    try {
      await repo.actualizarContrato(alumno.id, {'contrato_firmado': nuevo});
      await ref
          .read(cajaAutoSyncServiceProvider)
          .afterMassiveMutation(
            startedAt: autoSyncCheckpoint,
            isPayment: false,
          );
      if (!mounted) return;
      final idx = _alumnos.indexWhere((x) => x.id == alumno.id);
      if (idx != -1) {
        setState(() => _alumnos[idx] = alumno.copyWith(contratoFirmado: nuevo));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo actualizar el contrato: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  /// La sección Retiro de entradas. Cobrar y editar al alumno se hacen con las
  /// pantallas de siempre, que viven acá. Con [imprimir], abre preguntando
  /// cómo se imprime la planilla de entrega (PLANILLAS → Planilla de entrega).
  Future<void> _abrirRetiroEntradas({bool imprimir = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RetiroEntradasScreen(
          evento: widget.evento,
          onCobrar: _mostrarModalPagoAlumno,
          onEditarAlumno: _mostrarModalEditarAlumno,
          imprimirAlAbrir: imprimir,
        ),
      ),
    );
    if (mounted) await _refreshAlumnos();
  }

  Future<void> _mostrarModalRegistrarAlumno() async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ModalAlumnoPremium(
        evento: widget.evento,
        precios: PreciosHabituales.de(_alumnos),
        // Desde el sorteo, las sillas extra se piden la noche de la fiesta.
        fiestaSorteada: hayMesasSorteadas(_alumnos),
      ),
    );
    if (mounted && result == true) {
      _refreshAlumnos();
    }
  }

  Future<void> _mostrarModalEditarAlumno(ContratoAlumno alumno) async {
    var aQuien = alumno;
    while (mounted) {
      final result = await showDialog<Object?>(
        context: context,
        barrierDismissible: false,
        builder: (context) => ModalAlumnoPremium(
          evento: widget.evento,
          alumno: aQuien,
          precios: PreciosHabituales.de(_alumnos),
          fiestaSorteada: hayMesasSorteadas(_alumnos),
          sumadasEnLaPuerta: _sumadasEnLaPuerta(aQuien.id),
        ),
      );
      if (!mounted) return;
      // Después de SACAR (6.9.13) la ficha se vuelve a abrir con lo nuevo.
      if (result is FichaParaReabrir) {
        await _refreshAlumnos();
        aQuien = result.ficha;
        continue;
      }
      if (result == true) await _refreshAlumnos();
      return;
    }
  }

  /// REIMPRIMIR de una devolución del Estado de cuenta (6.9.13): su
  /// COMPROBANTE DE DEVOLUCIÓN, con COPIA.
  Future<void> _reimprimirDevolucion(
    ContratoAlumno alumno,
    Map<String, dynamic> renglon,
  ) async {
    final filas = await DevolucionesRepository().delContrato(alumno.id);
    final acto = filas
        .where((d) => d.renglonId == renglon['id']?.toString())
        .firstOrNull
        ?.acto;
    final datos = acto == null
        ? null
        : await ref.read(sacarMesasProvider).comprobanteDe(
              acto,
              contratoId: alumno.id,
              fiesta: fiestaParaElComprobante(
                widget.evento,
                institucion: alumno.institucion,
              ),
              copia: true,
            );
    if (!mounted) return;
    if (datos == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Esa devolución todavía no bajó entera de la otra PC: probá en un '
            'momento.',
          ),
        ),
      );
      return;
    }
    await ref.read(abrirComprobanteDeDevolucionProvider)(datos, context: context);
  }

  Future<void> _mostrarPerdonarMora(ContratoAlumno alumno) async {
    final fresco =
        await ref.read(contratosRepositoryProvider).getContratoById(alumno.id) ??
        alumno;
    if (!mounted) return;
    await showDialog<bool>(
      context: context,
      builder: (context) => PerdonarMoraAlumnoDialog(contrato: fresco),
    );
  }

  /// El copo de nieve de la fila (6.2.1, solo modo jefe): Congelar, o Mora
  /// congelada si ya tiene algo. Lee el contrato fresco, como el perdón.
  Future<void> _mostrarCongelarMora(ContratoAlumno alumno) async {
    if (!ref.read(esRolJefeProvider)) return;
    final fresco =
        await ref.read(contratosRepositoryProvider).getContratoById(alumno.id) ??
        alumno;
    if (!mounted) return;
    final cambio = await showDialog<bool>(
      context: context,
      builder: (context) => CongelarMoraDialog(
        contrato: fresco,
        moraCobradaHistorial: _moraCobradaPorContrato[alumno.id] ?? 0.0,
      ),
    );
    if (mounted && cambio == true) await _refreshAlumnos();
  }

  Future<void> _mostrarModalPagoAlumno(ContratoAlumno alumno) async {
    final appRole = ref.read(appRoleProvider);
    if (appRole.esCaja && !appRole.tieneSesionCaja) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Abrí caja antes de cobrar.'),
            backgroundColor: Colors.orangeAccent,
          ),
        );
      }
      return;
    }
    final cRepo = ref.read(contratosRepositoryProvider);
    // Antes de leer la ficha: si en otra PC le borraron un pago, que no se
    // cuente acá. Con el pago adentro, el cobro le pisaba el saldo a la nube.
    _avisarPagosSacados(await cRepo.revisarPagosEnLaNube(alumno.id));
    var alumnoFresco = await cRepo.getContratoById(alumno.id) ?? alumno;
    // Reconciliar mesas antes de abrir el modal para que el JSON por mesa
    // esté al día (corrige contratos con pagos legacy sin número de mesa).
    if (alumnoFresco.mesaExtraPrecio > 0.01) {
      await cRepo.reconciliarMesasEstadoContrato(alumnoFresco.id);
      alumnoFresco =
          await cRepo.getContratoById(alumnoFresco.id) ?? alumnoFresco;
    }
    alumno = alumnoFresco;

    // La mora se lee ANTES de la guarda, y la guarda mira las dos cosas.
    //
    // Terminar de pagar el plan no salda la mora: al cobrar la última cuota sin
    // el interés, el arrastre queda en ficha (`mora_pendiente_tracked`) y el
    // saldo llega a cero. Con la guarda mirando solo el saldo, esa mora se
    // quedaba sin ninguna pantalla capaz de cobrarla —la grilla la cuenta en el
    // chip y la planilla manda a llamar al alumno, pero acá la puerta no abría—.
    // El modal ya sabe funcionar en modo solo-mora: con saldo cero las deudas de
    // base, mesa y sillas dan cero y queda en pie el bloque de interés.
    //
    // La verificación de caja va antes que todo esto y no se toca.
    final moraYaCobradaHist = await cRepo.sumMoraCobradaHistorial(alumno.id);
    final double moraPendienteEfectivo =
        MoraCuotaCalculator.moraPendienteOperativa(
          contrato: alumno,
          moraCobradaHistorial: moraYaCobradaHist,
        );
    if (alumno.saldoDeudor <= 0 && moraPendienteEfectivo <= 0.01) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Este alumno no tiene saldo pendiente.'),
            backgroundColor: Colors.green,
          ),
        );
      }
      return;
    }

    final prefsMedio = await SharedPreferences.getInstance();
    final pagosAlumno = await cRepo.getHistorialPagosAlumno(alumno.id);
    final historicoGrossPorClave = grossHistoricoPorConceptoKeyExtended(
      pagosAlumno,
    );
    final moraResumen = MoraCuotaCalculator.calcular(alumno);

    String modoMedioPago =
        prefsMedio.getString('medio_pago_cobro_masivo') ?? 'Efectivo';
    if (modoMedioPago != 'Efectivo' &&
        modoMedioPago != 'Transferencia' &&
        modoMedioPago != 'Mixto') {
      modoMedioPago = 'Efectivo';
    }

    final int tCuotas = alumno.totalCuotas ?? 9;
    final int cPagadas = alumno.cuotasPagadas ?? 0;
    final int mCuotas = alumno.mesaExtraCuotas ?? 1;
    final int mPagadas = alumno.mesaExtraCuotasPagadas ?? 0;
    final int sCuotas = alumno.sillasExtraCuotas ?? 1;
    final int sPagadas = alumno.sillasExtraCuotasPagadas ?? 0;

    final List<MesaExtraItem> mesasEstadoList =
        MesasExtraUtils.estadoDesdeContrato(alumno);
    final List<MesaExtraItem> mesasActivasCobro = MesasExtraUtils.mesasActivas(
      mesasEstadoList,
    );
    final int cantMesas = MesasExtraUtils.cantidadMesasContrato(
      alumno,
      mesasEstadoList,
    );
    final double precioUnitMesa = alumno.precioUnitarioMesaExtra;
    String mesaCobroKey(int n) => MesasExtraUtils.claveCobro(n);

    final double deudaMesaTotal = mesasActivasCobro.isEmpty
        ? (alumno.mesaExtraPrecio - (alumno.mesaExtraPagado)).clamp(
            0.0,
            double.infinity,
          )
        : mesasActivasCobro.fold<double>(0, (s, m) => s + m.deuda);
    final double deudaSillasTotal =
        (alumno.sillasExtraPrecioTotal - (alumno.sillasExtraPagado ?? 0)).clamp(
          0.0,
          double.infinity,
        );
    final double totalBase =
        (alumno.montoTotalPactado -
        alumno.mesaExtraPrecio -
        alumno.sillasExtraPrecioTotal);
    final double cuotaPura = tCuotas > 0
        ? double.parse((totalBase / tCuotas).toStringAsFixed(2))
        : totalBase;

    final double deudaBaseTotal =
        (totalBase -
                (alumno.montoTotalPactado -
                    alumno.saldoDeudor -
                    (alumno.mesaExtraPagado ?? 0) -
                    (alumno.sillasExtraPagado ?? 0)))
            .clamp(0.0, double.infinity);

    final montoPagarCtrl = TextEditingController();
    final porcentajeDescuentoCtrl = TextEditingController();
    final moraMontoCobroCtrl = TextEditingController();
    final efectivoMixCtrl = TextEditingController();
    final transferMixCtrl = TextEditingController();
    final pctTransferInfoCtrl = TextEditingController(
      text: prefsMedio.getString('cobro_masivo_pct_transfer_info') ?? '0',
    );
    String transferCargoModoInit =
        prefsMedio.getString('cobro_masivo_transfer_cargo_modo') ?? 'pct';
    if (transferCargoModoInit != 'pct' && transferCargoModoInit != 'pesos') {
      transferCargoModoInit = 'pct';
    }
    final transferCargoMontoCtrl = TextEditingController(
      text: prefsMedio.getString('cobro_masivo_transfer_cargo_monto') ?? '',
    );
    final bool informarPctTransferExternoInit =
        prefsMedio.getBool('cobro_masivo_informar_pct_transfer') ?? false;

    final moraDesgloseBruto = MoraCuotaCalculator.calcularDesglose(alumno);
    final moraCobradaAjustada = MoraCuotaCalculator.moraCobradaParaFifo(
      moraCobradaHistorial: moraYaCobradaHist,
      moraCobradaOffset: alumno.moraCobradaOffset,
    );
    final moraDesglose = MoraCuotaCalculator.desglosePendiente(
      moraDesgloseBruto,
      moraCobradaAjustada,
    );
    final moraTotalDesglose = moraDesglose.fold<double>(
      0,
      (s, d) => s + d.interesBruto,
    );
    final double remanenteMora = alumno.moraPendienteTracked.clamp(
      0.0,
      double.infinity,
    );
    final List<MoraPendientePreviaDetalle> origenTracked =
        remanenteMora > 0.01
            ? MoraTrackedOrigen.inferir(
                contratoBase: alumno,
                pagos: pagosAlumno,
                trackedMonto: remanenteMora,
                recorte: MoraOrigenRecorte.loQueQueda,
              )
            : const <MoraPendientePreviaDetalle>[];
    Set<int> moraCuotasSeleccionadas = {};
    // `moraPendienteEfectivo` ya se calculó arriba: es el mismo número con el
    // que la guarda decidió abrir este modal.
    final cronogramaModal = CronogramaCuotasUtils.lineasInformativas(
      alumno,
      moraPendientePesos: moraPendienteEfectivo,
    );
    final cuotasAtrasadasModal =
        CronogramaCuotasUtils.cuotasImpagasVencidas(alumno) > 0;

    bool pagarBase = false;
    bool pagarMesa = false;
    bool pagarSillas = false;
    bool incluirInteresCuota = false;
    Map<String, double> montosManuales = {};
    Map<String, ModoPagoConcepto> modosPagoPorClave = {};
    List<Map<String, dynamic>> previewConceptos = [];

    // Arrastre de mora: una entrada por cuota ya liquidada, cada una con su
    // check propio. El operador puede cobrar una y dejar la otra pendiente.
    // Sin desglose reconstruible cae a una sola entrada genérica (cuota 0).
    final List<MoraPendientePreviaDetalle> arrastreItems =
        origenTracked.isNotEmpty
            ? origenTracked
            : (remanenteMora > 0.01
                ? [
                    MoraPendientePreviaDetalle(
                      numeroCuota: 0,
                      mesLabel: '',
                      montoAtribuido: remanenteMora,
                    ),
                  ]
                : const <MoraPendientePreviaDetalle>[]);
    final Set<int> arrastreSeleccionado = <int>{};

    List<MoraPendientePreviaDetalle> arrastreSeleccionadoList() => arrastreItems
        .where((d) => arrastreSeleccionado.contains(d.numeroCuota))
        .toList();

    double remanenteMoraSeleccionado() => double.parse(
          arrastreSeleccionadoList()
              .fold<double>(0, (s, d) => s + d.montoAtribuido)
              .clamp(0.0, remanenteMora)
              .toStringAsFixed(2),
        );

    bool esLineaInteresMora(Map<String, dynamic> c) =>
        c['lineKind'] == kLineKindInteresMora;

    bool esLineaCargoCanal(Map<String, dynamic> c) =>
        c['lineKind'] == 'cargo_canal_ref';

    Map<String, dynamic> lineaPreviewInteresMora(
      double monto, [
      List<MoraCuotaDetalle>? cuotasSel,
    ]) {
      final g = double.parse(
        monto.clamp(0.0, double.infinity).toStringAsFixed(2),
      );
      final detalles = cuotasSel ?? <MoraCuotaDetalle>[];
      final sumDetalles = detalles.fold<double>(
        0,
        (s, d) => s + d.interesBruto,
      );
      // Pendiente de cuotas ya pagadas: lo tildado, o excedente sobre el desglose.
      final seleccionArrastre = arrastreSeleccionadoList();
      double montoPendiente = remanenteMoraSeleccionado();
      var detalleArrastre = seleccionArrastre;
      if (montoPendiente <= 0.01 &&
          g > sumDetalles + 0.01 &&
          remanenteMora > 0.01) {
        // Monto escrito a mano por encima de lo tildado. El excedente va al
        // arrastre —el bucket más viejo— y adentro se reparte de la cuota más
        // vieja a la más nueva, igual que el libro mayor.
        montoPendiente = double.parse(
          (g - sumDetalles)
              .clamp(0.0, remanenteMora)
              .toStringAsFixed(2),
        );
        detalleArrastre = arrastreItems;
      }
      // La entrada genérica (cuota 0) es solo para el check: no puede llegar al
      // rótulo, o el recibo diría "Mora pendiente cuota 0".
      final detalleConCuota =
          detalleArrastre.where((d) => d.numeroCuota > 0).toList();
      return MoraConceptoRotulo.construirPreviewMora(
        montoTotal: g,
        detallesCalendario: detalles,
        montoPendientePrevias: montoPendiente,
        lineKind: kLineKindInteresMora,
        detallePendiente: montoPendiente > 0.01
            ? detalleConCuota
            : const <MoraPendientePreviaDetalle>[],
      );
    }

    Map<String, dynamic> lineaPreviewCargoCanal(double monto) {
      final g = double.parse(
        monto.clamp(0.0, double.infinity).toStringAsFixed(2),
      );
      return {
        'concepto': 'Cargo canal / operador (ref. MP u otro)',
        'monto': g,
        'gross': g,
        'cuotas': 0,
        'lineKind': 'cargo_canal_ref',
      };
    }

    await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        bool informarPctTransferExterno = informarPctTransferExternoInit;
        String transferCargoModo = transferCargoModoInit;
        bool mesasGrupoExpandido = false;
        bool desgloseMesasExpandido = false;
        bool confirmandoCobro = false;
        return StatefulBuilder(
          builder: (context, setModalState) {
            List<MoraCuotaDetalle> moraCuotasSeleccionadasList() {
              return moraDesglose
                  .where((d) => moraCuotasSeleccionadas.contains(d.numeroCuota))
                  .toList();
            }

            double moraMontoDesdeSeleccion() {
              double total = 0;
              final sel = moraCuotasSeleccionadasList();
              if (sel.isNotEmpty) {
                total += sel.fold<double>(0, (s, d) => s + d.interesBruto);
              }
              total += remanenteMoraSeleccionado();
              return double.parse(total.toStringAsFixed(2));
            }

            void recalcMoraMontoDesdeSeleccion() {
              final total = moraMontoDesdeSeleccion();
              if (total > 0.01) {
                moraMontoCobroCtrl.text = total.toFormattedNumber();
                incluirInteresCuota = true;
              } else {
                moraMontoCobroCtrl.text = '';
                incluirInteresCuota = false;
              }
            }

            /// La mora se cobra de la más vieja a la más nueva, así que los
            /// checks van por prefijo sobre **una sola cola**: primero el
            /// arrastre (cuotas ya liquidadas) y después el calendario (cuotas
            /// todavía impagas).
            ///
            /// Tildar un ítem tilda todos los anteriores; destildar uno destilda
            /// todos los siguientes. Es la misma forma que el diálogo de perdón
            /// usa para las cuotas vencidas.
            void aplicarSeleccionPrefijo({
              required bool esArrastre,
              required int numeroCuota,
              required bool marcar,
            }) {
              final arr = arrastreItems.map((d) => d.numeroCuota).toList()
                ..sort();
              final cal = moraDesglose.map((d) => d.numeroCuota).toList()
                ..sort();
              // Índice del ítem tocado dentro de la cola combinada.
              final tocado = esArrastre
                  ? arr.indexOf(numeroCuota)
                  : arr.length + cal.indexOf(numeroCuota);

              arrastreSeleccionado.clear();
              moraCuotasSeleccionadas.clear();
              if (marcar) {
                for (var i = 0; i <= tocado; i++) {
                  if (i < arr.length) {
                    arrastreSeleccionado.add(arr[i]);
                  } else {
                    moraCuotasSeleccionadas.add(cal[i - arr.length]);
                  }
                }
              } else {
                for (var i = 0; i < tocado; i++) {
                  if (i < arr.length) {
                    arrastreSeleccionado.add(arr[i]);
                  } else {
                    moraCuotasSeleccionadas.add(cal[i - arr.length]);
                  }
                }
              }
              recalcMoraMontoDesdeSeleccion();
            }

            void aplicarSeleccionArrastre(int numeroCuota, bool? v) {
              aplicarSeleccionPrefijo(
                esArrastre: true,
                numeroCuota: numeroCuota,
                marcar: v == true,
              );
            }

            double montoMoraLineaIngresado() {
              double v = CurrencyInputFormatter.parse(moraMontoCobroCtrl.text);
              if (v < 0) v = 0;
              if (moraPendienteEfectivo > 0.01 &&
                  v > moraPendienteEfectivo + 0.01) {
                v = moraPendienteEfectivo;
              }
              return double.parse(v.toStringAsFixed(2));
            }

            bool puedeCobrarMora() => moraPendienteEfectivo > 0.01;

            void sincronizarIncluirInteresCuota() {
              if (!puedeCobrarMora()) {
                incluirInteresCuota = false;
                arrastreSeleccionado.clear();
                moraCuotasSeleccionadas.clear();
                moraMontoCobroCtrl.text = '';
                return;
              }
              incluirInteresCuota = montoMoraLineaIngresado() > 0.01;
            }

            void aplicarSeleccionMoraCuota(int numeroCuota, bool? v) {
              aplicarSeleccionPrefijo(
                esArrastre: false,
                numeroCuota: numeroCuota,
                marcar: v == true,
              );
            }

            double pctCargoInformeDesdeCampo() {
              final s = pctTransferInfoCtrl.text.replaceAll(',', '.').trim();
              return double.tryParse(s) ?? 0.0;
            }

            double montoCargoInformeDesdeCampo() {
              return CurrencyInputFormatter.parse(transferCargoMontoCtrl.text);
            }

            /// Cargo del operador sobre la parte líquida transferida (MP/comisión ref.).
            double cargoSobreLiquidoTransferencia(double liquido) {
              if (!informarPctTransferExterno || liquido <= 0.001) {
                return 0;
              }
              if (transferCargoModo == 'pesos') {
                final c = montoCargoInformeDesdeCampo();
                return double.parse(
                  c.clamp(0.0, double.infinity).toStringAsFixed(2),
                );
              }
              final pct = pctCargoInformeDesdeCampo();
              if (pct <= 0.001) return 0;
              return double.parse((liquido * pct / 100.0).toStringAsFixed(2));
            }

            /// Total mostrado en Transferencia (mixto) incluye cargo; esto recupera la parte líquida.
            double liquidoTransferenciaDesdeTotalMixto(
              double transferTotalMostrado,
            ) {
              final T = double.parse(
                transferTotalMostrado
                    .clamp(0.0, double.infinity)
                    .toStringAsFixed(2),
              );
              if (!informarPctTransferExterno) return T;
              if (transferCargoModo == 'pesos') {
                final cFix = double.parse(
                  montoCargoInformeDesdeCampo()
                      .clamp(0.0, double.infinity)
                      .toStringAsFixed(2),
                );
                return double.parse(
                  (T - cFix).clamp(0.0, double.infinity).toStringAsFixed(2),
                );
              }
              final pct = pctCargoInformeDesdeCampo();
              if (pct <= 0.001) return T;
              final denom = 1.0 + pct / 100.0;
              return double.parse(
                (T / denom).clamp(0.0, double.infinity).toStringAsFixed(2),
              );
            }

            double sumPreviewLiquidoConceptos() {
              return previewConceptos
                  .where((c) => !esLineaCargoCanal(c))
                  .fold<double>(
                    0,
                    (s, c) => s + (c['monto'] as num).toDouble(),
                  );
            }

            double liquidoTransferenciaBaseParaCargoInforme() {
              final sumL = sumPreviewLiquidoConceptos();
              if (sumL <= 0.01) return 0;
              if (modoMedioPago == 'Transferencia') return sumL;
              if (modoMedioPago == 'Mixto') {
                var e = CurrencyInputFormatter.parse(efectivoMixCtrl.text);
                if (e > sumL + 0.01) {
                  e = sumL;
                }
                return (sumL - e).clamp(0.0, double.infinity);
              }
              return 0;
            }

            void syncMixFieldsDesdeTotal() {
              if (modoMedioPago != 'Mixto') return;
              final sumL = sumPreviewLiquidoConceptos();
              if (sumL <= 0.01) {
                efectivoMixCtrl.clear();
                transferMixCtrl.clear();
                return;
              }
              var e = CurrencyInputFormatter.parse(efectivoMixCtrl.text);
              if (e > sumL + 0.01) {
                e = sumL;
              }
              final liquidoTr = (sumL - e).clamp(0.0, double.infinity);
              final cargo = informarPctTransferExterno
                  ? cargoSobreLiquidoTransferencia(liquidoTr)
                  : 0.0;
              transferMixCtrl.text = double.parse(
                (liquidoTr + cargo).toStringAsFixed(2),
              ).toFormattedNumber();
              montoPagarCtrl.text = double.parse(
                (sumL + cargo).toStringAsFixed(2),
              ).toFormattedNumber();
            }

            /// Inserta línea de cargo en preview y actualiza MONTO DE ENTREGA (y mixto).
            void finalizarPreviewConCargoCanal() {
              previewConceptos.removeWhere(esLineaCargoCanal);

              final double sumL = previewConceptos.fold<double>(
                0,
                (s, c) => s + (c['monto'] as num).toDouble(),
              );

              if (sumL <= 0.01) {
                montoPagarCtrl.clear();
                if (modoMedioPago == 'Mixto') {
                  efectivoMixCtrl.clear();
                  transferMixCtrl.clear();
                }
                return;
              }

              double liquidoTrParaCargo = sumL;
              if (modoMedioPago == 'Mixto') {
                var e = CurrencyInputFormatter.parse(efectivoMixCtrl.text);
                if (e > sumL + 0.01) {
                  e = sumL;
                }
                liquidoTrParaCargo = (sumL - e).clamp(0.0, double.infinity);
              } else if (modoMedioPago != 'Transferencia') {
                montoPagarCtrl.text = sumL.toFormattedNumber();
                return;
              }

              final cargo = informarPctTransferExterno
                  ? cargoSobreLiquidoTransferencia(liquidoTrParaCargo)
                  : 0.0;

              if (cargo > 0.01) {
                previewConceptos.add(lineaPreviewCargoCanal(cargo));
              }

              final totalMostrar = double.parse(
                (sumL + cargo).toStringAsFixed(2),
              );
              montoPagarCtrl.text = totalMostrar.toFormattedNumber();

              if (modoMedioPago == 'Mixto') {
                syncMixFieldsDesdeTotal();
              }
            }

            void aplicarEdicionTransferenciaMixto() {
              if (modoMedioPago != 'Mixto') return;
              final sumL = sumPreviewLiquidoConceptos();
              if (sumL <= 0.01) return;
              final T = CurrencyInputFormatter.parse(
                transferMixCtrl.text,
              ).clamp(0.0, double.infinity);
              final L = liquidoTransferenciaDesdeTotalMixto(T);
              final newE = (sumL - L).clamp(0.0, double.infinity);
              efectivoMixCtrl.text = newE.toFormattedNumber();
              final cargoSync = cargoSobreLiquidoTransferencia(L);
              final totalEsperadoCanal = double.parse(
                (L + cargoSync).toStringAsFixed(2),
              );
              if ((totalEsperadoCanal - T).abs() > 0.03) {
                transferMixCtrl.text = totalEsperadoCanal.toFormattedNumber();
              }
              finalizarPreviewConCargoCanal();
            }

            double montoTransferenciaParaCargoInforme() {
              return liquidoTransferenciaBaseParaCargoInforme();
            }

            int? mesaNumeroDesdeConceptoKey(String conceptoKey) {
              return MesasExtraUtils.mesaNumeroDesdeClave(conceptoKey) ??
                  (conceptoKey == 'Mesa' && cantMesas <= 1 ? 1 : null);
            }

            int totalCuotasParaClave(String conceptoKey) {
              if (conceptoKey == 'Base') return tCuotas;
              if (conceptoKey == 'Sillas') return sCuotas;
              return mCuotas;
            }

            double grossHistoricoParaClave(String conceptoKey) {
              return historicoGrossPorClave[conceptoKey] ??
                  (conceptoKey == 'Mesa'
                      ? historicoGrossPorClave['Mesa'] ?? 0.0
                      : 0.0);
            }

            List<Map<String, dynamic>> buildPreviewLineasConcepto({
              required String conceptoKey,
              required String label,
              required double gross,
              required double net,
              required double qPura,
            }) {
              final modo = modosPagoPorClave[conceptoKey];
              final tipo = modo?.tipo ?? ModoPagoConceptoTipo.cuotas;
              final lineas = lineasPreviewDesglosePlan(
                modo: tipo,
                cuotasSeleccionadas: modo?.cuotasSeleccionadas,
                grossTotal: gross,
                cuotaPura: qPura,
                totalCuotas: totalCuotasParaClave(conceptoKey),
                grossHistorico: grossHistoricoParaClave(conceptoKey),
                etiqueta: label,
              );

              if (lineas.isEmpty) {
                return [
                  {
                    'concepto': label,
                    'monto': double.parse(net.toStringAsFixed(2)),
                    'gross': double.parse(gross.toStringAsFixed(2)),
                    'cuotas': 0,
                  },
                ];
              }

              if (lineas.length == 1) {
                final l = lineas.first;
                final mesaN = mesaNumeroDesdeConceptoKey(conceptoKey);
                return [
                  {
                    'concepto': l.concepto,
                    if (l.subtexto != null) 'subtexto': l.subtexto,
                    'monto': double.parse(net.toStringAsFixed(2)),
                    'gross': double.parse(gross.toStringAsFixed(2)),
                    'cuotas': l.cuotasLiquidadas,
                    if (mesaN != null) 'mesaN': mesaN,
                  },
                ];
              }

              var netAcum = 0.0;
              final out = <Map<String, dynamic>>[];
              for (var i = 0; i < lineas.length; i++) {
                final l = lineas[i];
                double netLine;
                if (i == lineas.length - 1) {
                  netLine = double.parse((net - netAcum).toStringAsFixed(2));
                } else if (gross > 0.011) {
                  netLine = double.parse(
                    (net * (l.gross / gross)).toStringAsFixed(2),
                  );
                  netAcum += netLine;
                } else {
                  netLine = 0;
                }
                final mesaN = mesaNumeroDesdeConceptoKey(conceptoKey);
                out.add({
                  'concepto': l.concepto,
                  if (l.subtexto != null) 'subtexto': l.subtexto,
                  'monto': netLine,
                  'gross': l.gross,
                  'cuotas': l.cuotasLiquidadas,
                  if (mesaN != null) 'mesaN': mesaN,
                });
              }
              return out;
            }

            Future<double?> preguntarMontoParcial(
              String titulo,
              double deudaMax,
            ) async {
              final ctrl = TextEditingController();
              return showDialog<double>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(
                    'Entrega Parcial: $titulo',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Deuda pendiente: ${deudaMax.toCurrency()}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: ctrl,
                        autofocus: true,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [CurrencyInputFormatter()],
                        decoration: const InputDecoration(
                          labelText: 'Monto a entregar',
                          prefixText: r'$ ',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('CANCELAR'),
                    ),
                    ElevatedButton(
                      onPressed: () {
                        final val = CurrencyInputFormatter.parse(ctrl.text);
                        if (val > 0 &&
                            (val <= (deudaMax + 0.01) || deudaMax == 0)) {
                          Navigator.pop(ctx, val);
                        } else {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('Monto inválido')),
                          );
                        }
                      },
                      child: const Text('ACEPTAR'),
                    ),
                  ],
                ),
              );
            }

            void recalcularDesdeMonto(double monto, {bool manually = false}) {
              previewConceptos.clear();
              if (!manually) {
                montosManuales.clear();
                modosPagoPorClave.clear();
              }

              final double dtoPerc =
                  double.tryParse(porcentajeDescuentoCtrl.text) ?? 0.0;

              if (manually && montosManuales.isNotEmpty) {
                montosManuales.forEach((key, gross) {
                  final double net = CalculadoraFinanciera.brutoANeto(
                    gross,
                    dtoPerc,
                  );
                  double qPura = 0;
                  String label = key;

                  if (key == 'Base') {
                    qPura = cuotaPura;
                    label = 'Cuota Base';
                  } else if (key.startsWith('Mesa:')) {
                    final n = int.tryParse(key.split(':').last) ?? 1;
                    MesaExtraItem item;
                    try {
                      item = mesasActivasCobro.firstWhere((m) => m.n == n);
                    } catch (_) {
                      item = mesasEstadoList.firstWhere(
                        (m) => m.n == n,
                        orElse: () => MesaExtraItem(
                          n: n,
                          precio: alumno.precioUnitarioMesaExtra,
                        ),
                      );
                    }
                    qPura = item.cuotaPura(mCuotas);
                    label = MesasExtraUtils.labelCobro(n, cantMesas);
                  } else if (key == 'Mesa') {
                    qPura =
                        alumno.mesaExtraPrecio / (mCuotas > 0 ? mCuotas : 1);
                    label = MesasExtraUtils.labelCobro(1, cantMesas);
                  } else if (key == 'Sillas') {
                    qPura =
                        alumno.sillasExtraPrecioTotal /
                        (sCuotas > 0 ? sCuotas : 1);
                    label = 'Sillas Extras';
                  }

                  previewConceptos.addAll(
                    buildPreviewLineasConcepto(
                      conceptoKey: key,
                      label: label,
                      gross: gross,
                      net: net,
                      qPura: qPura,
                    ),
                  );
                });
                final bool cobrandoBaseManual =
                    montosManuales.containsKey('Base') &&
                    ((montosManuales['Base'] ?? 0) > 0.01);
                if (incluirInteresCuota &&
                    (cobrandoBaseManual || deudaBaseTotal <= 0.01) &&
                    moraPendienteEfectivo > 0.01) {
                  final mm = montoMoraLineaIngresado();
                  if (mm > 0.01) {
                    previewConceptos.add(
                      lineaPreviewInteresMora(
                        mm,
                        moraCuotasSeleccionadasList(),
                      ),
                    );
                  }
                }
              }

              pagarSillas = previewConceptos.any(
                (c) =>
                    !esLineaInteresMora(c) &&
                    !esLineaCargoCanal(c) &&
                    c['concepto'].toString().contains('Sillas'),
              );
              pagarMesa = previewConceptos.any(
                (c) =>
                    !esLineaInteresMora(c) &&
                    !esLineaCargoCanal(c) &&
                    c['concepto'].toString().contains('Mesa'),
              );
              pagarBase = previewConceptos.any(
                (c) =>
                    !esLineaInteresMora(c) &&
                    !esLineaCargoCanal(c) &&
                    c['concepto'].toString().contains('Cuota'),
              );

              if (!puedeCobrarMora()) {
                incluirInteresCuota = false;
                arrastreSeleccionado.clear();
                moraCuotasSeleccionadas.clear();
                moraMontoCobroCtrl.text = '';
              } else {
                sincronizarIncluirInteresCuota();
              }
              finalizarPreviewConCargoCanal();
            }

            void recalcularDesdeChecks() {
              previewConceptos.clear();
              double totalAcumuladoNeto = 0;
              final double dtoPerc =
                  double.tryParse(porcentajeDescuentoCtrl.text) ?? 0.0;

              void procesarConcepto(
                String key,
                String label,
                double deudaTotal,
                double qPura,
              ) {
                double gross = montosManuales[key] ?? deudaTotal;
                double net = CalculadoraFinanciera.brutoANeto(gross, dtoPerc);

                previewConceptos.addAll(
                  buildPreviewLineasConcepto(
                    conceptoKey: key,
                    label: label,
                    gross: gross,
                    net: net,
                    qPura: qPura,
                  ),
                );
                totalAcumuladoNeto += net;
              }

              if (pagarBase && deudaBaseTotal > 0.01) {
                procesarConcepto(
                  'Base',
                  'Cuota Base',
                  deudaBaseTotal,
                  cuotaPura,
                );
              }
              if (mesasActivasCobro.isEmpty &&
                  pagarMesa &&
                  deudaMesaTotal > 0.01) {
                procesarConcepto(
                  'Mesa',
                  MesasExtraUtils.labelCobro(1, cantMesas),
                  deudaMesaTotal,
                  alumno.mesaExtraPrecio / (mCuotas > 0 ? mCuotas : 1),
                );
              } else {
                for (final mesa in mesasActivasCobro) {
                  final key = mesaCobroKey(mesa.n);
                  if (!montosManuales.containsKey(key)) continue;
                  final label = MesasExtraUtils.labelCobro(mesa.n, cantMesas);
                  procesarConcepto(
                    key,
                    label,
                    mesa.deuda,
                    mesa.cuotaPura(mCuotas),
                  );
                }
              }
              if (pagarSillas && deudaSillasTotal > 0.01) {
                procesarConcepto(
                  'Sillas',
                  'Sillas Extras',
                  deudaSillasTotal,
                  alumno.sillasExtraPrecioTotal / (sCuotas > 0 ? sCuotas : 1),
                );
              }

              if (puedeCobrarMora() && moraPendienteEfectivo > 0.01) {
                final mm = montoMoraLineaIngresado();
                if (mm > 0.01) {
                  previewConceptos.add(
                    lineaPreviewInteresMora(mm, moraCuotasSeleccionadasList()),
                  );
                  totalAcumuladoNeto += mm;
                }
              }

              sincronizarIncluirInteresCuota();
              finalizarPreviewConCargoCanal();
            }

            Future<void> emitirResumenAbonarPdf() async {
              finalizarPreviewConCargoCanal();

              if (previewConceptos.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Seleccioná al menos un concepto antes de generar el resumen.',
                    ),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }

              final double sumLiquido = sumPreviewLiquidoConceptos();
              final double cargoPreview = previewConceptos
                  .where(esLineaCargoCanal)
                  .fold<double>(
                    0,
                    (s, c) => s + (c['monto'] as num).toDouble(),
                  );
              final double totalEsperado = double.parse(
                (sumLiquido + cargoPreview).toStringAsFixed(2),
              );
              final double totalCampo = CurrencyInputFormatter.parse(
                montoPagarCtrl.text,
              );

              if (sumLiquido <= 0.01) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'El resumen necesita al menos un monto de liquidación.',
                    ),
                    backgroundColor: Colors.orangeAccent,
                  ),
                );
                return;
              }

              if ((totalEsperado - totalCampo).abs() > 0.03) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Los montos no cierran (liquidación ${sumLiquido.toCurrency()} '
                      '+ cargo ${cargoPreview.toCurrency()} ≠ total '
                      '${totalCampo.toCurrency()}). Revisá el desglose.',
                    ),
                    backgroundColor: Colors.redAccent,
                  ),
                );
                return;
              }

              final conceptosFinales = conceptosFinalesDesdePreviewMasivo(
                previewConceptos: previewConceptos,
                esLineaCargoCanal: esLineaCargoCanal,
                esLineaInteresMora: esLineaInteresMora,
                cPagadas: cPagadas,
                tCuotas: tCuotas,
                mPagadas: mPagadas,
                mCuotas: mCuotas,
                sPagadas: sPagadas,
                sCuotas: sCuotas,
                cantMesas: cantMesas,
              );

              final double moraIncluida = previewConceptos
                  .where(esLineaInteresMora)
                  .fold<double>(
                    0,
                    (s, c) => s + (c['monto'] as num).toDouble(),
                  );
              // Siempre informado (aunque dé 0): el PDF tiene que poder decir
              // "queda debiendo tanto" cuando el operador no tildó la mora.
              final double moraNoIncluida = double.parse(
                (moraPendienteEfectivo - moraIncluida)
                    .clamp(0.0, double.infinity)
                    .toStringAsFixed(2),
              );

              final double pctCargoInforme =
                  double.tryParse(
                    pctTransferInfoCtrl.text.replaceAll(',', '.').trim(),
                  ) ??
                  0;
              final double montoCargoInformeParsed =
                  CurrencyInputFormatter.parse(transferCargoMontoCtrl.text);

              double? efDet;
              double? trDet;
              double? trCanal;
              if (modoMedioPago == 'Mixto') {
                efDet = CurrencyInputFormatter.parse(efectivoMixCtrl.text);
                trCanal = CurrencyInputFormatter.parse(
                  transferMixCtrl.text,
                ).clamp(0.0, double.infinity);
                trDet = trCanal;
              } else if (modoMedioPago == 'Transferencia' &&
                  cargoPreview > 0.01) {
                trCanal = totalEsperado;
              }

              final double pctDescuentoResumen =
                  double.tryParse(
                    porcentajeDescuentoCtrl.text.replaceAll(',', '.').trim(),
                  ) ??
                  0;

              try {
                await PdfService.generarResumenAbonarAlumno(
                  alumno: alumno,
                  evento: widget.evento,
                  subtotalLiquidacion: sumLiquido,
                  totalAbonar: totalEsperado,
                  conceptosLineas: conceptosFinales,
                  medioPago: modoMedioPago,
                  montoEfectivoDetalle: efDet,
                  montoTransferenciaDetalle: trDet,
                  montoTransferenciaCanal: trCanal,
                  informarCargoTransferenciaExterno: informarPctTransferExterno,
                  porcentajeCargoTransferenciaExterno:
                      informarPctTransferExterno &&
                          transferCargoModo == 'pct' &&
                          pctCargoInforme > 0.01
                      ? pctCargoInforme
                      : null,
                  montoCargoTransferenciaInformado:
                      informarPctTransferExterno &&
                          transferCargoModo == 'pesos' &&
                          montoCargoInformeParsed > 0.01
                      ? montoCargoInformeParsed
                      : null,
                  moraPendienteNoIncluida: moraNoIncluida,
                  porcentajeDescuentoLiquidacion: pctDescuentoResumen,
                );
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error al generar resumen PDF: $e'),
                    backgroundColor: Colors.redAccent,
                  ),
                );
              }
            }

            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.payments_outlined, color: Color(0xFFD4AF37)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Cobro: ${alumno.nombreAlumno}',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.blue.withValues(alpha: 0.1),
                              Colors.blue.withValues(alpha: 0.02),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.blue.withValues(alpha: 0.1),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'SALDO GLOBAL PENDIENTE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.blue,
                                    letterSpacing: 1,
                                  ),
                                ),
                                Text(
                                  alumno.saldoDeudor.toCurrency(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 24,
                                  ),
                                ),
                              ],
                            ),
                            const Icon(
                              Icons.account_balance_wallet_rounded,
                              color: Colors.blue,
                              size: 32,
                            ),
                          ],
                        ),
                      ),
                      if (cronogramaModal.tieneAlguna)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: cuotasAtrasadasModal
                                  ? Colors.red.withValues(alpha: 0.06)
                                  : Colors.blueGrey.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: cuotasAtrasadasModal
                                    ? Colors.red.withValues(alpha: 0.25)
                                    : Colors.blueGrey.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (cuotasAtrasadasModal)
                                  Text(
                                    'CUOTAS ATRASADAS EN EL PLAN',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.red.shade800,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                if (cuotasAtrasadasModal &&
                                    cronogramaModal.cuotaPendiente != null)
                                  const SizedBox(height: 6),
                                if (cronogramaModal.cuotaPendiente != null)
                                  Text(
                                    cronogramaModal.cuotaPendiente!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey.shade800,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if (cronogramaModal.proximoVencimiento != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      cronogramaModal.proximoVencimiento!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade800,
                                      ),
                                    ),
                                  ),
                                if (cronogramaModal.moraCongeladaHasta != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      cronogramaModal.moraCongeladaHasta!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.blueGrey.shade700,
                                      ),
                                    ),
                                  ),
                                // La mora congelada, en celeste (6.2.1).
                                AvisoMoraCongelada(contratoId: alumno.id, tamano: 11),
                              ],
                            ),
                          ),
                        ),
                      if (moraPendienteEfectivo > 0.01)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.orange.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.orange.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  remanenteMora > 0.01 &&
                                          moraTotalDesglose <= 0.01
                                      ? 'MORA NO COBRADA AL PAGAR'
                                      : moraTotalDesglose > 0.01 &&
                                            remanenteMora <= 0.01
                                      ? 'MORA DE CUOTAS VENCIDAS'
                                      : 'MORA PENDIENTE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.orange.shade900,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Total: ${moraPendienteEfectivo.toCurrency()}${moraYaCobradaHist > 0.01 ? ' · Cobrado antes (historial): ${moraYaCobradaHist.toCurrency()}' : ''}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.orange.shade900,
                                  ),
                                ),
                                if (moraTotalDesglose > 0.01 ||
                                    remanenteMora > 0.01)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      [
                                        if (moraTotalDesglose > 0.01)
                                          'Cuotas vencidas: ${moraTotalDesglose.toCurrency()}',
                                        if (remanenteMora > 0.01)
                                          MoraConceptoRotulo.resumenPendientePrevias(
                                            remanenteMora.toCurrency(),
                                            detalle: origenTracked,
                                          ),
                                      ].join(' · '),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                  ),
                                // Arrastre abierto por cuota: de dónde sale
                                // cada peso del remanente en ficha.
                                if (remanenteMora > 0.01 &&
                                    origenTracked.length > 1)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      MoraConceptoRotulo.desgloseArrastre(
                                        origenTracked,
                                        formatoMonto: (v) => v.toCurrency(),
                                      ),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: Colors.orange.shade800,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                if (moraDesglose.isNotEmpty &&
                                    moraResumen.diasMora > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Días de atraso (cuotas vencidas): ${moraResumen.diasMora}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade800,
                                      ),
                                    ),
                                  )
                                else if (moraDesglose.isEmpty &&
                                    remanenteMora > 0.01 &&
                                    moraResumen.fechaVencimientoProximaCuota !=
                                        null &&
                                    moraResumen.proximaCuotaNumero != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      'Próx. venc. cuota base: ${ArTime.formatFechaCorta(moraResumen.fechaVencimientoProximaCuota!)} (${moraResumen.proximaCuotaNumero}/$tCuotas)',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 4),
                                Text(
                                  'Según ficha e historial del alumno. No forma parte del saldo del plan. Podés abonar un monto parcial.',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontStyle: FontStyle.italic,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (puedeCobrarMora()) ...[
                                  if (moraDesglose.isNotEmpty) ...[
                                    Text(
                                      'POR CUOTA VENCIDA',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.orange.shade900,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    ...moraDesglose.map((d) {
                                      final sel = moraCuotasSeleccionadas
                                          .contains(d.numeroCuota);
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 2,
                                        ),
                                        child: CheckboxListTile(
                                          dense: true,
                                          contentPadding: EdgeInsets.zero,
                                          controlAffinity:
                                              ListTileControlAffinity.leading,
                                          value: sel,
                                          onChanged: (v) {
                                            setModalState(() {
                                              aplicarSeleccionMoraCuota(
                                                d.numeroCuota,
                                                v,
                                              );
                                              recalcularDesdeChecks();
                                            });
                                          },
                                          title: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Cuota ${d.numeroCuota} (${d.mesLabel}) — vto. ${ArTime.formatFechaCorta(d.vencimiento)} — ${d.diasMora} días',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        Colors.orange.shade900,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                d.interesBruto.toCurrency(),
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w900,
                                                  color: sel
                                                      ? Colors.orange.shade900
                                                      : Colors.grey,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }),
                                  ],
                                  // Un check por cuota arrastrada: se puede
                                  // cobrar una y dejar la otra pendiente.
                                  if (arrastreItems.isNotEmpty) ...[
                                    if (moraDesglose.isNotEmpty)
                                      const SizedBox(height: 4),
                                    ...arrastreItems.map((d) {
                                      final generica = d.numeroCuota <= 0;
                                      final titulo = generica
                                          ? 'Mora no cobrada al pagar (cuotas ya pagadas)'
                                          : 'Mora no cobrada al pagar la cuota '
                                              '${d.numeroCuota}'
                                              '${d.mesLabel.isEmpty ? '' : ' (${d.mesLabel.split(' ').first})'}';
                                      final dias = d.diasMora > 0
                                          ? '${d.diasMora} '
                                              '${d.diasMora == 1 ? 'día' : 'días'} de atraso · '
                                          : '';
                                      return CheckboxListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        controlAffinity:
                                            ListTileControlAffinity.leading,
                                        value: arrastreSeleccionado
                                            .contains(d.numeroCuota),
                                        onChanged: (v) {
                                          setModalState(() {
                                            aplicarSeleccionArrastre(
                                              d.numeroCuota,
                                              v,
                                            );
                                            recalcularDesdeChecks();
                                          });
                                        },
                                        title: Text(
                                          'Incluir $titulo '
                                          '(${d.montoAtribuido.toCurrency()})',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.orange.shade900,
                                          ),
                                        ),
                                        subtitle: Text(
                                          generica
                                              ? MoraConceptoRotulo
                                                  .checkboxSubtitle
                                              : '$dias${d.subtextoDetalle}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      );
                                    }),
                                  ],
                                  if (incluirInteresCuota) ...[
                                    const SizedBox(height: 4),
                                    TextField(
                                      controller: moraMontoCobroCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        CurrencyInputFormatter(),
                                      ],
                                      decoration: InputDecoration(
                                        labelText: 'Monto mora a cobrar ahora',
                                        helperText:
                                            'Máx. ${moraPendienteEfectivo.toCurrency()} — pago parcial permitido',
                                        prefixIcon: Icon(
                                          Icons.attach_money_rounded,
                                          color: Colors.orange.shade800,
                                          size: 20,
                                        ),
                                        filled: true,
                                        fillColor: Colors.orange.withValues(
                                          alpha: 0.05,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                      onChanged: (_) => setModalState(() {
                                        sincronizarIncluirInteresCuota();
                                        recalcularDesdeChecks();
                                      }),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 18),
                      _buildConceptoTile(
                        titulo: 'CUOTA BASE (Mensualidad)',
                        deuda: deudaBaseTotal,
                        isDark: Theme.of(context).brightness == Brightness.dark,
                        selected: pagarBase,
                        montoManual: montosManuales['Base'],
                        onChanged: (v) async {
                          if (v == true) {
                            final choice = await _mostrarOpcionesPago(
                              context,
                              'Cuota Base',
                              deudaBaseTotal,
                              cuotaPura: cuotaPura,
                              totalCuotas: tCuotas,
                              grossHistorico:
                                  historicoGrossPorClave['Base'] ?? 0.0,
                            );
                            await _aplicarResultadoOpcionPago(
                              context: context,
                              setModalState: setModalState,
                              montosManuales: montosManuales,
                              modosPagoPorClave: modosPagoPorClave,
                              mapKey: 'Base',
                              tituloParcial: 'Cuota Base',
                              deuda: deudaBaseTotal,
                              resultado: choice,
                              onSelected: (sel) => pagarBase = sel,
                              preguntarMontoParcial: preguntarMontoParcial,
                              recalcular: recalcularDesdeChecks,
                            );
                          } else {
                            setModalState(() {
                              pagarBase = false;
                              incluirInteresCuota = false;
                              arrastreSeleccionado.clear();
                              moraCuotasSeleccionadas.clear();
                              moraMontoCobroCtrl.text = '';
                              modosPagoPorClave.remove('Base');
                              montosManuales['Base'] = deudaBaseTotal;
                            });
                          }
                          recalcularDesdeChecks();
                        },
                      ),
                      if (deudaMesaTotal > 0.01)
                        ...(mesasActivasCobro.isEmpty
                            ? [
                                _buildConceptoTile(
                                  titulo: 'MESA EXTRA',
                                  deuda: deudaMesaTotal,
                                  isDark:
                                      Theme.of(context).brightness ==
                                      Brightness.dark,
                                  selected: pagarMesa,
                                  montoManual: montosManuales['Mesa'],
                                  onChanged: (v) async {
                                    await _onMesaExtraCobroChanged(
                                      context: context,
                                      v: v,
                                      mesa: null,
                                      mesaLabel: 'Mesa Extra',
                                      mesaKeyStr: 'Mesa',
                                      deuda: deudaMesaTotal,
                                      cuotaPura:
                                          alumno.mesaExtraPrecio /
                                          (mCuotas > 0 ? mCuotas : 1),
                                      totalCuotasPlan: mCuotas,
                                      grossHistorico:
                                          historicoGrossPorClave['Mesa'] ?? 0.0,
                                      setModalState: setModalState,
                                      montosManuales: montosManuales,
                                      modosPagoPorClave: modosPagoPorClave,
                                      onPagarMesaChanged: (val) =>
                                          pagarMesa = val,
                                      recalcular: recalcularDesdeChecks,
                                      preguntarMontoParcial:
                                          preguntarMontoParcial,
                                      mostrarOpcionesPago: _mostrarOpcionesPago,
                                    );
                                  },
                                ),
                              ]
                            : MesasExtraUtils.usarUiCompactaMesasCobro(
                                mesasActivasCobro.length,
                              )
                            ? [
                                _buildMesasExtraGrupoCompacto(
                                  context: context,
                                  isDark:
                                      Theme.of(context).brightness ==
                                      Brightness.dark,
                                  mesas: mesasActivasCobro,
                                  cantMesas: cantMesas,
                                  deudaMesaTotal: deudaMesaTotal,
                                  montosManuales: montosManuales,
                                  expandido: mesasGrupoExpandido,
                                  onToggleExpandido: () => setModalState(
                                    () => mesasGrupoExpandido =
                                        !mesasGrupoExpandido,
                                  ),
                                  onElegirMesas: () => _mostrarDialogoElegirMesasExtra(
                                    context: context,
                                    mesas: mesasActivasCobro,
                                    cantMesas: cantMesas,
                                    montosManuales: montosManuales,
                                    setModalState: setModalState,
                                    onMesaChanged: (mesa, v) =>
                                        _onMesaExtraCobroChanged(
                                          context: context,
                                          v: v,
                                          mesa: mesa,
                                          mesaLabel: MesasExtraUtils.labelCobro(
                                            mesa.n,
                                            cantMesas,
                                          ),
                                          mesaKeyStr: mesaCobroKey(mesa.n),
                                          deuda: mesa.deuda,
                                          cuotaPura: mesa.cuotaPura(mCuotas),
                                          totalCuotasPlan: mCuotas,
                                          grossHistorico:
                                              historicoGrossPorClave[mesaCobroKey(
                                                mesa.n,
                                              )] ??
                                              historicoGrossPorClave['Mesa'] ??
                                              0.0,
                                          setModalState: setModalState,
                                          montosManuales: montosManuales,
                                          modosPagoPorClave: modosPagoPorClave,
                                          onPagarMesaChanged: (val) =>
                                              pagarMesa = val,
                                          recalcular: recalcularDesdeChecks,
                                          preguntarMontoParcial:
                                              preguntarMontoParcial,
                                          mostrarOpcionesPago:
                                              _mostrarOpcionesPago,
                                        ),
                                  ),
                                  onMesaChanged: (mesa, v) =>
                                      _onMesaExtraCobroChanged(
                                        context: context,
                                        v: v,
                                        mesa: mesa,
                                        mesaLabel: MesasExtraUtils.labelCobro(
                                          mesa.n,
                                          cantMesas,
                                        ),
                                        mesaKeyStr: mesaCobroKey(mesa.n),
                                        deuda: mesa.deuda,
                                        cuotaPura: mesa.cuotaPura(mCuotas),
                                        totalCuotasPlan: mCuotas,
                                        grossHistorico:
                                            historicoGrossPorClave[mesaCobroKey(
                                              mesa.n,
                                            )] ??
                                            historicoGrossPorClave['Mesa'] ??
                                            0.0,
                                        setModalState: setModalState,
                                        montosManuales: montosManuales,
                                        modosPagoPorClave: modosPagoPorClave,
                                        onPagarMesaChanged: (val) =>
                                            pagarMesa = val,
                                        recalcular: recalcularDesdeChecks,
                                        preguntarMontoParcial:
                                            preguntarMontoParcial,
                                        mostrarOpcionesPago:
                                            _mostrarOpcionesPago,
                                      ),
                                ),
                              ]
                            : mesasActivasCobro.map((mesa) {
                                final key = mesaCobroKey(mesa.n);
                                final label = MesasExtraUtils.tituloCobro(
                                  mesa.n,
                                  cantMesas,
                                );
                                return _buildConceptoTile(
                                  titulo: label,
                                  deuda: mesa.deuda,
                                  isDark:
                                      Theme.of(context).brightness ==
                                      Brightness.dark,
                                  selected: montosManuales.containsKey(key),
                                  montoManual: montosManuales[key],
                                  onChanged: (v) async {
                                    await _onMesaExtraCobroChanged(
                                      context: context,
                                      v: v,
                                      mesa: mesa,
                                      mesaLabel: MesasExtraUtils.labelCobro(
                                        mesa.n,
                                        cantMesas,
                                      ),
                                      mesaKeyStr: key,
                                      deuda: mesa.deuda,
                                      cuotaPura: mesa.cuotaPura(mCuotas),
                                      totalCuotasPlan: mCuotas,
                                      grossHistorico:
                                          historicoGrossPorClave[key] ??
                                          historicoGrossPorClave['Mesa'] ??
                                          0.0,
                                      setModalState: setModalState,
                                      montosManuales: montosManuales,
                                      modosPagoPorClave: modosPagoPorClave,
                                      onPagarMesaChanged: (val) =>
                                          pagarMesa = val,
                                      recalcular: recalcularDesdeChecks,
                                      preguntarMontoParcial:
                                          preguntarMontoParcial,
                                      mostrarOpcionesPago: _mostrarOpcionesPago,
                                    );
                                  },
                                );
                              })),
                      if (deudaSillasTotal > 0.01)
                        _buildConceptoTile(
                          titulo: 'SILLAS EXTRAS',
                          deuda: deudaSillasTotal,
                          isDark:
                              Theme.of(context).brightness == Brightness.dark,
                          selected: pagarSillas,
                          montoManual: montosManuales['Sillas'],
                          onChanged: (v) async {
                            if (v == true) {
                              final pureSilla =
                                  alumno.sillasExtraPrecioTotal /
                                  (sCuotas > 0 ? sCuotas : 1);
                              final choice = await _mostrarOpcionesPago(
                                context,
                                'Sillas Extras',
                                deudaSillasTotal,
                                cuotaPura: pureSilla,
                                totalCuotas: sCuotas,
                                grossHistorico:
                                    historicoGrossPorClave['Sillas'] ?? 0.0,
                              );
                              await _aplicarResultadoOpcionPago(
                                context: context,
                                setModalState: setModalState,
                                montosManuales: montosManuales,
                                modosPagoPorClave: modosPagoPorClave,
                                mapKey: 'Sillas',
                                tituloParcial: 'Sillas Extras',
                                deuda: deudaSillasTotal,
                                resultado: choice,
                                onSelected: (sel) => pagarSillas = sel,
                                preguntarMontoParcial: preguntarMontoParcial,
                                recalcular: recalcularDesdeChecks,
                              );
                            } else {
                              setModalState(() {
                                pagarSillas = false;
                                modosPagoPorClave.remove('Sillas');
                                montosManuales.remove('Sillas');
                              });
                            }
                            recalcularDesdeChecks();
                          },
                        ),
                      const SizedBox(height: 16),
                      const Divider(),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'MONTO DE ENTREGA:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11,
                                    color: Colors.grey,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: montoPagarCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: [CurrencyInputFormatter()],
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFD4AF37),
                                  ),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(
                                      Icons.attach_money_rounded,
                                      color: Color(0xFFD4AF37),
                                    ),
                                    hintText: '0,00',
                                    filled: true,
                                    fillColor: const Color(
                                      0xFFD4AF37,
                                    ).withValues(alpha: 0.05),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                  onChanged: (val) {
                                    final m = CurrencyInputFormatter.parse(val);
                                    setModalState(() {
                                      recalcularDesdeMonto(m);
                                      pagarBase = previewConceptos.any(
                                        (c) =>
                                            !esLineaInteresMora(c) &&
                                            !esLineaCargoCanal(c) &&
                                            c['concepto'].toString().contains(
                                              'Cuota',
                                            ),
                                      );
                                      pagarMesa = previewConceptos.any(
                                        (c) =>
                                            !esLineaInteresMora(c) &&
                                            !esLineaCargoCanal(c) &&
                                            c['concepto'].toString().contains(
                                              'Mesa',
                                            ),
                                      );
                                      pagarSillas = previewConceptos.any(
                                        (c) =>
                                            !esLineaInteresMora(c) &&
                                            !esLineaCargoCanal(c) &&
                                            c['concepto'].toString().contains(
                                              'Sillas',
                                            ),
                                      );
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'DESC. LIQUIDACIÓN:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11,
                                    color: Colors.blue,
                                    letterSpacing: 1.2,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: porcentajeDescuentoCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                  ),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(
                                      Icons.percent_rounded,
                                      color: Colors.blue,
                                    ),
                                    hintText: '0',
                                    filled: true,
                                    fillColor: Colors.blue.withValues(
                                      alpha: 0.05,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                  onChanged: (val) {
                                    setModalState(() {
                                      recalcularDesdeChecks();
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (modoMedioPago == 'Transferencia' &&
                          informarPctTransferExterno)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Builder(
                            builder: (ctx) {
                              final liq = sumPreviewLiquidoConceptos();
                              if (liq <= 0.01) {
                                return const SizedBox.shrink();
                              }
                              final cargo = cargoSobreLiquidoTransferencia(liq);
                              if (cargo <= 0.01) {
                                return const SizedBox.shrink();
                              }
                              final canal = double.parse(
                                (liq + cargo).toStringAsFixed(2),
                              );
                              return Text(
                                'Transferencia total canal: ${canal.toCurrency()} '
                                '(liquidación ${liq.toCurrency()} + cargo '
                                '${cargo.toCurrency()}). Mismo total que MONTO DE ENTREGA.',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.blue.shade800,
                                ),
                              );
                            },
                          ),
                        ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        value: modoMedioPago,
                        decoration: InputDecoration(
                          labelText: 'Medio de pago',
                          prefixIcon: const Icon(
                            Icons.account_balance_wallet_rounded,
                          ),
                          filled: true,
                          fillColor:
                              Theme.of(context).brightness == Brightness.dark
                              ? Colors.black26
                              : Colors.grey.shade50,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Efectivo',
                            child: Text('Efectivo'),
                          ),
                          DropdownMenuItem(
                            value: 'Transferencia',
                            child: Text('Transferencia'),
                          ),
                          DropdownMenuItem(
                            value: 'Mixto',
                            child: Text('Mixto (efectivo + transferencia)'),
                          ),
                        ],
                        onChanged: (v) async {
                          if (v == null) return;
                          await prefsMedio.setString(
                            'medio_pago_cobro_masivo',
                            v,
                          );
                          setModalState(() {
                            modoMedioPago = v;
                            if (v == 'Mixto') {
                              previewConceptos.removeWhere(esLineaCargoCanal);
                              final sumL = previewConceptos.fold<double>(
                                0,
                                (s, c) => s + (c['monto'] as num).toDouble(),
                              );
                              if (sumL > 0.01) {
                                final mitad = sumL / 2;
                                efectivoMixCtrl.text = mitad
                                    .toFormattedNumber();
                              } else {
                                final t = CurrencyInputFormatter.parse(
                                  montoPagarCtrl.text,
                                );
                                if (t > 0.01) {
                                  final mitad = t / 2;
                                  efectivoMixCtrl.text = mitad
                                      .toFormattedNumber();
                                } else {
                                  efectivoMixCtrl.clear();
                                  transferMixCtrl.clear();
                                }
                              }
                              finalizarPreviewConCargoCanal();
                            } else {
                              efectivoMixCtrl.clear();
                              transferMixCtrl.clear();
                              finalizarPreviewConCargoCanal();
                            }
                          });
                        },
                      ),
                      if (modoMedioPago == 'Mixto') ...[
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: efectivoMixCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [CurrencyInputFormatter()],
                                decoration: InputDecoration(
                                  labelText: 'Efectivo',
                                  prefixIcon: const Icon(
                                    Icons.payments_rounded,
                                    color: Color(0xFFD4AF37),
                                  ),
                                  filled: true,
                                  fillColor: const Color(
                                    0xFFD4AF37,
                                  ).withValues(alpha: 0.06),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                onChanged: (_) => setModalState(
                                  finalizarPreviewConCargoCanal,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextField(
                                controller: transferMixCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [CurrencyInputFormatter()],
                                decoration: InputDecoration(
                                  labelText: 'Transferencia (total canal)',
                                  prefixIcon: const Icon(
                                    Icons.account_balance_rounded,
                                    color: Colors.blue,
                                  ),
                                  filled: true,
                                  fillColor: Colors.blue.withValues(
                                    alpha: 0.06,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                onChanged: (_) {
                                  setModalState(
                                    aplicarEdicionTransferenciaMixto,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Liquidación: efectivo + transferencia líquida = monto de entrega. '
                            'El campo Transferencia muestra el total por canal (líquido + cargo operador si aplica).',
                            style: TextStyle(
                              fontSize: 10,
                              fontStyle: FontStyle.italic,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                      if (modoMedioPago == 'Transferencia' ||
                          modoMedioPago == 'Mixto') ...[
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: informarPctTransferExterno,
                          onChanged: (v) => setModalState(() {
                            informarPctTransferExterno = v ?? false;
                            recalcularDesdeChecks();
                          }),
                          title: const Text(
                            'Mostrar costo estimado del operador sobre transferencia',
                            style: TextStyle(fontSize: 12),
                          ),
                          subtitle: Text(
                            'En mixto, Transferencia = líquido + cargo ref. La liquidación sigue siendo el monto de entrega.',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                        if (informarPctTransferExterno) ...[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: SegmentedButton<String>(
                                segments: const [
                                  ButtonSegment<String>(
                                    value: 'pct',
                                    label: Text('Por %'),
                                    icon: Icon(Icons.percent_rounded, size: 18),
                                  ),
                                  ButtonSegment<String>(
                                    value: 'pesos',
                                    label: Text(r'Por $'),
                                    icon: Icon(
                                      Icons.payments_outlined,
                                      size: 18,
                                    ),
                                  ),
                                ],
                                selected: {transferCargoModo},
                                onSelectionChanged: (Set<String> sel) {
                                  if (sel.isEmpty) return;
                                  setModalState(() {
                                    transferCargoModo = sel.first;
                                    recalcularDesdeChecks();
                                  });
                                },
                              ),
                            ),
                          ),
                          if (transferCargoModo == 'pct')
                            TextField(
                              controller: pctTransferInfoCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: InputDecoration(
                                labelText: '% informativo (p. ej. comisión MP)',
                                prefixIcon: const Icon(
                                  Icons.price_change_outlined,
                                  size: 20,
                                ),
                                filled: true,
                                fillColor:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? Colors.black26
                                    : Colors.grey.shade50,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                              onChanged: (_) =>
                                  setModalState(recalcularDesdeChecks),
                            )
                          else
                            TextField(
                              controller: transferCargoMontoCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              inputFormatters: [CurrencyInputFormatter()],
                              decoration: InputDecoration(
                                labelText:
                                    'Monto estimado del cargo (referencia)',
                                hintText: '0,00',
                                prefixText: r'$ ',
                                prefixIcon: const Icon(
                                  Icons.attach_money_rounded,
                                  size: 20,
                                ),
                                filled: true,
                                fillColor:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? Colors.black26
                                    : Colors.grey.shade50,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                              onChanged: (_) =>
                                  setModalState(recalcularDesdeChecks),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Builder(
                              builder: (ctx) {
                                final mt = double.parse(
                                  montoTransferenciaParaCargoInforme()
                                      .clamp(0.0, double.infinity)
                                      .toStringAsFixed(2),
                                );
                                if (mt <= 0.01) {
                                  return Text(
                                    modoMedioPago == 'Mixto'
                                        ? 'Completá el monto en transferencia para ver la referencia en tiempo real.'
                                        : 'Completá el monto de entrega para ver la referencia en tiempo real.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontStyle: FontStyle.italic,
                                      color: Colors.grey.shade700,
                                    ),
                                  );
                                }
                                if (transferCargoModo == 'pct') {
                                  final pctRaw = pctCargoInformeDesdeCampo();
                                  final pct = double.parse(
                                    pctRaw
                                        .clamp(0.0, 1000.0)
                                        .toStringAsFixed(4),
                                  );
                                  if (pct <= 0.001) {
                                    return Text(
                                      'Ingresá el % arriba para ver cuánto representa sobre ${mt.toCurrency()} en transferencia.',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontStyle: FontStyle.italic,
                                        color: Colors.grey.shade700,
                                      ),
                                    );
                                  }
                                  final estimado = double.parse(
                                    (mt * pct / 100.0).toStringAsFixed(2),
                                  );
                                  final pctStr =
                                      (pct - pct.round()).abs() < 0.001
                                      ? pct.round().toString()
                                      : pct.toStringAsFixed(2);
                                  return Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.withValues(
                                        alpha: 0.06,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: Colors.blue.withValues(
                                          alpha: 0.2,
                                        ),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Costo estimado sobre transferencia',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.4,
                                            color: Colors.blue.shade800,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '$pctStr% de ${mt.toCurrency()} ≈ ${estimado.toCurrency()}',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.blue.shade900,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Incluido en MONTO DE ENTREGA y en el desglose. '
                                          'Al confirmar, solo la liquidación actualiza saldos; el cargo es referencia de canal.',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                final montoFijo = double.parse(
                                  montoCargoInformeDesdeCampo()
                                      .clamp(0.0, double.infinity)
                                      .toStringAsFixed(2),
                                );
                                if (montoFijo <= 0.01) {
                                  return Text(
                                    'Ingresá el monto en pesos arriba para fijar la referencia (equivale a un % sobre ${mt.toCurrency()}).',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontStyle: FontStyle.italic,
                                      color: Colors.grey.shade700,
                                    ),
                                  );
                                }
                                final eqPct = mt > 0.01
                                    ? (100.0 * montoFijo / mt)
                                    : 0.0;
                                final eqStr = eqPct > 0.01 && eqPct <= 999.0
                                    ? '~${eqPct.toStringAsFixed(1)}% de ${mt.toCurrency()}'
                                    : '';
                                return Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.blue.withValues(alpha: 0.2),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Costo estimado sobre transferencia',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.4,
                                          color: Colors.blue.shade800,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        eqStr.isNotEmpty
                                            ? '${montoFijo.toCurrency()} ($eqStr)'
                                            : montoFijo.toCurrency(),
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.blue.shade900,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Incluido en MONTO DE ENTREGA y en el desglose. '
                                        'Al confirmar, solo la liquidación actualiza saldos; el cargo es referencia de canal.',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                      if (montoPagarCtrl.text.isNotEmpty &&
                          CurrencyInputFormatter.parse(montoPagarCtrl.text) >
                              0.01)
                        Container(
                          margin: const EdgeInsets.only(top: 16),
                          padding: const EdgeInsets.all(16),
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.02),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.black.withValues(alpha: 0.05),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'DESGLOSE LIMPIO',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 10,
                                      color: Colors.grey,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () async {
                                      final total =
                                          CurrencyInputFormatter.parse(
                                            montoPagarCtrl.text,
                                          );
                                      final double interesDist =
                                          (incluirInteresCuota &&
                                              moraPendienteEfectivo > 0.01)
                                          ? montoMoraLineaIngresado()
                                          : 0.0;
                                      final capitalParaDialogo =
                                          (total - interesDist).clamp(
                                            0.0,
                                            double.infinity,
                                          );
                                      final montosMesasActuales =
                                          MesasExtraUtils.montosManualesMesasDesde(
                                            montosManuales,
                                          );
                                      final result =
                                          await _mostrarDialogoDistribucionManual(
                                            context: context,
                                            total: capitalParaDialogo,
                                            deudaBase: deudaBaseTotal,
                                            deudaMesa: deudaMesaTotal,
                                            deudaSillas: deudaSillasTotal,
                                            currentBase: montosManuales['Base'],
                                            currentMesa:
                                                montosManuales['Mesa'] ??
                                                (montosMesasActuales.isEmpty
                                                    ? null
                                                    : MesasExtraUtils.sumaBrutaMesasSeleccionadasCobro(
                                                        montosManuales,
                                                      )),
                                            currentSillas:
                                                montosManuales['Sillas'],
                                            mesasParaReparto:
                                                cantMesas > 1 &&
                                                    mesasActivasCobro.isNotEmpty
                                                ? mesasActivasCobro
                                                : null,
                                            cantMesas: cantMesas,
                                            montosMesasActuales:
                                                montosMesasActuales,
                                          );
                                      if (result != null) {
                                        setModalState(() {
                                          modosPagoPorClave.clear();
                                          _aplicarResultadoDistribucionManual(
                                            montosManuales: montosManuales,
                                            result: result,
                                            deudaBaseTotal: deudaBaseTotal,
                                            deudaSillasTotal: deudaSillasTotal,
                                            mesasActivasCobro:
                                                mesasActivasCobro,
                                            cantMesas: cantMesas,
                                          );
                                          recalcularDesdeMonto(
                                            total,
                                            manually: true,
                                          );
                                        });
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.edit_note_rounded,
                                      size: 14,
                                    ),
                                    label: const Text(
                                      'EDITAR',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      foregroundColor: const Color(0xFFD4AF37),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ..._buildFilasDesglosePreview(
                                previewConceptos: previewConceptos,
                                usarCompactoMesas:
                                    MesasExtraUtils.usarUiCompactaMesasCobro(
                                      mesasActivasCobro.length,
                                    ),
                                desgloseMesasExpandido: desgloseMesasExpandido,
                                onToggleDesgloseMesas: () => setModalState(
                                  () => desgloseMesasExpandido =
                                      !desgloseMesasExpandido,
                                ),
                              ),
                              (() {
                                final double sum = previewConceptos.fold(
                                  0,
                                  (s, c) => s + (c['monto'] as num).toDouble(),
                                );
                                final double totalTotal =
                                    CurrencyInputFormatter.parse(
                                      montoPagarCtrl.text,
                                    );
                                final double diff = totalTotal - sum;
                                if (diff.abs() > 0.01) {
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Text(
                                          'REMANENTE:',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                        Text(
                                          diff.toCurrency(),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return const SizedBox.shrink();
                              })(),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: confirmandoCobro
                      ? null
                      : () => Navigator.pop(context, false),
                  child: const Text('CANCELAR'),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('RESUMEN PDF'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFD4AF37),
                    side: const BorderSide(color: Color(0xFFD4AF37)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: confirmandoCobro ? null : emitirResumenAbonarPdf,
                ),
                ElevatedButton.icon(
                  icon: confirmandoCobro
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD4AF37),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: confirmandoCobro
                      ? null
                      : () async {
                          final montoIngresado = CurrencyInputFormatter.parse(
                            montoPagarCtrl.text,
                          );
                          if (montoIngresado <= 0) return;
                          final double sumLiquidoCobro = previewConceptos
                              .where((c) => !esLineaCargoCanal(c))
                              .fold<double>(
                                0,
                                (s, c) => s + (c['monto'] as num).toDouble(),
                              );
                          final double interesIncluido = previewConceptos
                              .where(esLineaInteresMora)
                              .fold(
                                0.0,
                                (s, c) => s + (c['monto'] as num).toDouble(),
                              );
                          final double topePermitido =
                              alumno.saldoDeudor + interesIncluido;
                          if (sumLiquidoCobro > topePermitido + 0.01) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'ERROR: El monto excede lo permitido (${topePermitido.toCurrency()} = saldo ${alumno.saldoDeudor.toCurrency()}'
                                  '${interesIncluido > 0.01 ? ' + interés ${interesIncluido.toCurrency()}' : ''}).',
                                ),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return;
                          }

                          if (previewConceptos.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Seleccioná al menos un concepto de pago.',
                                ),
                                backgroundColor: Colors.orangeAccent,
                              ),
                            );
                            return;
                          }

                          double parteEfectivo = montoIngresado;
                          double parteTransferencia = 0;
                          double transferCanalMixtoPdf = 0;
                          if (modoMedioPago == 'Mixto') {
                            parteEfectivo = CurrencyInputFormatter.parse(
                              efectivoMixCtrl.text,
                            );
                            transferCanalMixtoPdf =
                                CurrencyInputFormatter.parse(
                                  transferMixCtrl.text,
                                ).clamp(0.0, double.infinity);
                            parteTransferencia =
                                liquidoTransferenciaDesdeTotalMixto(
                                  transferCanalMixtoPdf,
                                );
                            if ((parteEfectivo +
                                        parteTransferencia -
                                        sumLiquidoCobro)
                                    .abs() >
                                0.03) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'La parte liquidada — efectivo (${parteEfectivo.toCurrency()}) '
                                    '+ transferencia líquida (${parteTransferencia.toCurrency()}) — debe '
                                    'coincidir con el desglose (${sumLiquidoCobro.toCurrency()}). '
                                    'Monto total (con canal): ${montoIngresado.toCurrency()}; '
                                    'transferencia canal: ${transferCanalMixtoPdf.toCurrency()}.',
                                  ),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                              return;
                            }
                          } else if (modoMedioPago == 'Transferencia') {
                            parteEfectivo = 0;
                            parteTransferencia = sumLiquidoCobro;
                          }

                          // 1. CALCULOS MATEMÁTICOS EXACTOS Y BLINDADOS
                          int nuevasBase = 0;
                          int nuevasMesa = 0;
                          int nuevasSillas = 0;
                          double totalDeducidoBruto = 0.0;

                          double grossMesaPagado = 0.0;
                          double grossSillasPagado = 0.0;

                          for (var conc in previewConceptos) {
                            if (esLineaCargoCanal(conc)) continue;
                            if (esLineaInteresMora(conc)) continue;
                            final String cTexto = conc['concepto'] as String;
                            final int cCuotas =
                                ((conc['cuotas'] as num?)?.toInt() ?? 0).clamp(
                                  0,
                                  99,
                                );
                            final double cGross = (conc['gross'] as num)
                                .toDouble();
                            if (cTexto.toUpperCase().contains('BASE'))
                              nuevasBase += cCuotas;
                            if (cTexto.toUpperCase().contains('MESA')) {
                              nuevasMesa += cCuotas;
                              grossMesaPagado += cGross;
                            }
                            if (cTexto.toUpperCase().contains('SILLA')) {
                              nuevasSillas += cCuotas;
                              grossSillasPagado += cGross;
                            }

                            totalDeducidoBruto += cGross;
                          }

                          // Saldo desde historial gross (no desde saldo_deudor incremental):
                          // evita arrastrar fantasmas cuando hubo adelantos/parciales previos.
                          final grossHistoricoPlan =
                              (historicoGrossPorClave['Base'] ?? 0.0) +
                              (historicoGrossPorClave['Mesa'] ?? 0.0) +
                              (historicoGrossPorClave['Sillas'] ?? 0.0);
                          double saldoRestanteCalculado =
                              alumno.montoTotalPactado -
                              grossHistoricoPlan -
                              totalDeducidoBruto;
                          double saldoRestante = double.parse(
                            saldoRestanteCalculado.toStringAsFixed(2),
                          ).clamp(0.0, double.infinity);

                          int currentBasePagadas = (cPagadas + nuevasBase)
                              .clamp(0, tCuotas);
                          int currentMesaPagadas = (mPagadas + nuevasMesa)
                              .clamp(0, mCuotas > 0 ? mCuotas : 1);
                          int currentSillasPagadas = (sPagadas + nuevasSillas)
                              .clamp(0, sCuotas > 0 ? sCuotas : 1);

                          if (saldoRestante <= 0.01) {
                            currentBasePagadas = tCuotas;
                            currentMesaPagadas =
                                (alumno.mesaExtraPrecio > 0 && mCuotas > 0)
                                ? mCuotas
                                : 0;
                            currentSillasPagadas =
                                (alumno.sillasExtraPrecioTotal > 0 &&
                                    sCuotas > 0)
                                ? sCuotas
                                : 0;
                          }

                          final conceptosFinales =
                              conceptosFinalesDesdePreviewMasivo(
                                previewConceptos: previewConceptos,
                                esLineaCargoCanal: esLineaCargoCanal,
                                esLineaInteresMora: esLineaInteresMora,
                                cPagadas: cPagadas,
                                tCuotas: tCuotas,
                                mPagadas: mPagadas,
                                mCuotas: mCuotas,
                                sPagadas: sPagadas,
                                sCuotas: sCuotas,
                                cantMesas: cantMesas,
                              );

                          final mesasPatchOptimista =
                              grossMesaPagado > 0.01 &&
                                  mesasEstadoList.isNotEmpty
                              ? MesasExtraUtils.aplicarCobroPreviewAEstado(
                                  estado: mesasEstadoList,
                                  lineasPreview: previewConceptos,
                                  cuotasPlan: mCuotas,
                                )
                              : mesasEstadoList;

                          final alumnoFresco = alumno.copyWith(
                            saldoDeudor: saldoRestante,
                            cuotasPagadas: currentBasePagadas,
                            mesaExtraCuotasPagadas: currentMesaPagadas,
                            sillasExtraCuotasPagadas: currentSillasPagadas,
                            mesaExtraPagado:
                                (alumno.mesaExtraPagado) + grossMesaPagado,
                            sillasExtraPagado:
                                (alumno.sillasExtraPagado) + grossSillasPagado,
                            mesasExtraEstadoRaw:
                                grossMesaPagado > 0.01 &&
                                    mesasPatchOptimista.isNotEmpty
                                ? mesasPatchOptimista
                                      .map((e) => e.toJson())
                                      .toList()
                                : alumno.mesasExtraEstadoRaw,
                          );

                          final moraEsteCobro = previewConceptos
                              .where(esLineaInteresMora)
                              .fold<double>(
                                0,
                                (s, c) => s + (c['monto'] as num).toDouble(),
                              );

                          final cuotasLiquidadasEnCobro =
                              (currentBasePagadas - cPagadas).clamp(0, tCuotas);

                          // Ficha, recibo y UI salen todos de acá: una sola
                          // pasada, un solo estado. Está afuera del modal para
                          // que lo cubra un test — ver cobro_mora_resolver.dart.
                          final moraResuelta = resolverMoraDeCobro(
                            contratoPre: alumno,
                            contratoPost: alumnoFresco,
                            moraCobradaHistorial: moraYaCobradaHist,
                            moraEsteCobro: moraEsteCobro,
                            cuotasBaseLiquidadasEnCobro: cuotasLiquidadasEnCobro,
                            cuotasBasePagadasPostCobro: currentBasePagadas,
                            saldoDeudorPost: saldoRestante,
                            fechaCobroAr: ArTime.nowAr(),
                            formatoMonto: (v) => v.toCurrency(),
                          );

                          final postTrackedOffset = moraResuelta.estado;
                          final moraRestantePost =
                              moraResuelta.moraPendientePost;
                          final moraOrigenPost =
                              moraResuelta.moraPendienteOrigen;
                          final limpiarMoraRef =
                              moraResuelta.limpiarMoraReferencia;
                          final alumnoPatchLocal = moraResuelta.contratoPatch;

                          // Capturar valores del modal antes de cerrarlo (evita usar
                          // controllers tras dispose en el microtask de persistencia).
                          final descStrPersist = porcentajeDescuentoCtrl.text;
                          final prefsPctStr = pctTransferInfoCtrl.text.trim();
                          final prefsCargoMontoStr = transferCargoMontoCtrl.text
                              .trim();
                          final previewSnapshot = previewConceptos
                              .map((c) => Map<String, dynamic>.from(c))
                              .toList();
                          final mesasEstadoPatchCaptura =
                              grossMesaPagado > 0.01 &&
                                  mesasPatchOptimista.isNotEmpty
                              ? List<MesaExtraItem>.from(mesasPatchOptimista)
                              : <MesaExtraItem>[];
                          final trackedNuevoPersist = postTrackedOffset.tracked;
                          final offsetNuevoPersist = postTrackedOffset.offset;
                          final limpiarMoraRefPersist = limpiarMoraRef;
                          final exencionIsoPersist =
                              postTrackedOffset.exentaHastaIso;
                          final exencionReiniciaPersist =
                              postTrackedOffset.reinicia;

                          // Bloqueo ANTES de la primera espera. Todo lo de
                          // arriba es sincrónico, así que hasta acá un segundo
                          // clic no puede entrar; de acá en adelante sí. Antes
                          // el bloqueo se activaba recién después del diálogo
                          // de abrir caja y de dos await más, y en esa ventana
                          // el botón seguía vivo: un doble clic arrancaba un
                          // cobro paralelo y la familia terminaba pagando dos
                          // veces (ENEBRO, 03/08 23:23, cobro completo
                          // duplicado medio segundo después).
                          setModalState(() => confirmandoCobro = true);

                          // El modal del cobro, para cerrar ese y no otro
                          // (`cerrarRuta`), y la subida, que corre después de
                          // cerrarlo: se toman ahora, mientras el modal existe.
                          final rutaDelCobro = ModalRoute.of(context);
                          final autoSync = ref.read(cajaAutoSyncServiceProvider);
                          var cobroGuardado = false;

                          // Jefe con caja cerrada: avisar antes de abrir sesión automática.
                          final appRoleCobro = ref.read(appRoleProvider);
                          if (appRoleCobro.esJefe &&
                              appRoleCobro.sesionActiva == null) {
                            if (!context.mounted) return;
                            final abrirCaja = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Abrir caja'),
                                content: const Text(
                                  'La caja de modo jefe está cerrada. '
                                  'Para atribuir este cobro se abrirá la caja. '
                                  '¿Continuar?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(ctx, false),
                                    child: const Text('Cancelar'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(ctx, true),
                                    child: const Text('Abrir caja y cobrar'),
                                  ),
                                ],
                              ),
                            );
                            if (abrirCaja != true) {
                              // Canceló: hay que devolver el botón o el modal
                              // queda con "GUARDANDO..." para siempre.
                              setModalState(() => confirmandoCobro = false);
                              return;
                            }
                            await ref
                                .read(appRoleProvider.notifier)
                                .iniciarCajaJefe();
                          }

                          // Sin caja a la que atribuir el cobro se frena acá.
                          // Guardarlo huérfano sería peor: no aparecería en el
                          // cierre de nadie y recién se notaría en el arqueo,
                          // cuando ya no se sabe de quién era.
                          final String sesionCajaIdCobro;
                          try {
                            sesionCajaIdCobro = await ref
                                .read(appRoleProvider.notifier)
                                .sesionCajaIdParaCobro();
                          } on SinCajaAbiertaException catch (e) {
                            setModalState(() => confirmandoCobro = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(e.mensaje),
                                  backgroundColor: Colors.redAccent,
                                  duration: const Duration(seconds: 5),
                                ),
                              );
                            }
                            return;
                          }
                          final double pctCargoInforme =
                              double.tryParse(
                                prefsPctStr.replaceAll(',', '.'),
                              ) ??
                              0;
                          final double montoCargoInformeParsed =
                              CurrencyInputFormatter.parse(prefsCargoMontoStr);

                          // (el bloqueo ya se activó antes de la primera espera)
                          final autoSyncCheckpoint = DateTime.now().toUtc();

                          try {
                            final repo = ref.read(contratosRepositoryProvider);
                            final pulled = await ref
                                .read(cajaAutoSyncServiceProvider)
                                .refreshBeforePayment();
                            if (!pulled && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Sin conexión con la nube: el cobro se guardará '
                                    'localmente, pero no se puede descartar un cobro '
                                    'simultáneo hasta reconectar.',
                                  ),
                                  backgroundColor: Colors.orange,
                                ),
                              );
                            }
                            if (pulled) {
                              final remoto = await repo.getContratoById(
                                alumno.id,
                              );
                              final base = alumno;
                              final cambioRemoto =
                                  remoto != null &&
                                  ((remoto.saldoDeudor - base.saldoDeudor)
                                              .abs() >
                                          0.01 ||
                                      remoto.cuotasPagadas !=
                                          base.cuotasPagadas ||
                                      (remoto.mesaExtraPagado -
                                                  base.mesaExtraPagado)
                                              .abs() >
                                          0.01 ||
                                      (remoto.sillasExtraPagado -
                                                  base.sillasExtraPagado)
                                              .abs() >
                                          0.01);
                              if (cambioRemoto) {
                                throw StateError(
                                  'Este alumno recibió cambios desde otra caja. '
                                  'Cerrá el cobro, revisá el saldo actualizado y '
                                  'volvé a intentarlo.',
                                );
                              }
                            }
                            final descStr = descStrPersist;
                            final tIng = parteEfectivo + parteTransferencia;
                            final sumNetas = previewSnapshot
                                .where((c) => !esLineaCargoCanal(c))
                                .fold<double>(
                                  0,
                                  (s, c) => s + (c['monto'] as num).toDouble(),
                                );
                            final loteHistAcum = Map<String, double>.from(
                              historicoGrossPorClave,
                            );

                            // El cobro se arma entero en memoria y se persiste
                            // de una sola vez. Antes era un `registrarPago` por
                            // línea —cada uno con su transacción— más dos
                            // `actualizarContrato` sueltos: si algo fallaba a
                            // mitad quedaban líneas escritas, el cartel decía
                            // "Reintentá" y, como no hay deduplicación en
                            // ninguna parte, el reintento las duplicaba.
                            final lineasLote = <PagoLoteLinea>[];

                            void agregarLineasDe(Map<String, dynamic> conc) {
                              final cTexto = conc['concepto'] as String;
                              final conceptoPersistido =
                                  MesasExtraUtils.conceptoPagoPersistido(
                                    previewLinea: conc,
                                    conceptoOriginal: cTexto,
                                    cantidadMesas: cantMesas,
                                  );
                              final monto = (conc['monto'] as num).toDouble();
                              final gross =
                                  (conc['gross'] as num?)?.toDouble() ?? monto;
                              final cCuotas =
                                  ((conc['cuotas'] as num?)?.toInt() ?? 0)
                                      .clamp(0, 99);
                              final lineKind = conc['lineKind'] as String?;

                              if (lineKind == 'cargo_canal_ref') {
                                if (monto > 0.004) {
                                  lineasLote.add(
                                    PagoLoteLinea(
                                      monto: monto,
                                      concepto: cTexto,
                                      montoADescontarDeSaldo: 0,
                                      descuentoPorcentaje: 0,
                                      cuotasLiquidadas: 0,
                                      medioPago: 'Transferencia',
                                      lineKind: lineKind,
                                    ),
                                  );
                                }
                                return;
                              }

                              // Mixto se registra agregado más abajo (no por línea).
                              if (modoMedioPago == 'Mixto') return;

                              if (tIng < 0.01 || sumNetas < 0.01) return;

                              final mE = modoMedioPago == 'Efectivo'
                                  ? monto
                                  : 0.0;
                              final mT = modoMedioPago == 'Transferencia'
                                  ? monto
                                  : 0.0;
                              final gE = modoMedioPago == 'Efectivo'
                                  ? gross
                                  : 0.0;
                              final gT = modoMedioPago == 'Transferencia'
                                  ? gross
                                  : 0.0;

                              void uno(
                                double m,
                                double mg,
                                String med,
                                int cq,
                              ) {
                                if (m <= 0.004) return;
                                lineasLote.add(
                                  PagoLoteLinea(
                                    monto: m,
                                    concepto: conceptoPersistido,
                                    montoADescontarDeSaldo: mg,
                                    descuentoPorcentaje:
                                        double.tryParse(descStr) ?? 0,
                                    cuotasLiquidadas: cq,
                                    medioPago: med,
                                    lineKind: lineKind,
                                    moraPendienteAntesDeLote:
                                        lineKind == kLineKindInteresMora
                                        ? moraPendienteEfectivo
                                        : null,
                                  ),
                                );
                              }

                              final esPlanLinea =
                                  lineKind != kLineKindCargoCanal &&
                                  lineKind != kLineKindInteresMora &&
                                  !esLineaCargoCanal(conc) &&
                                  !esLineaInteresMora(conc);

                              if (mE <= 0.004 && mT > 0.004) {
                                uno(mT, gT, 'Transferencia', cCuotas);
                              } else if (mT <= 0.004 && mE > 0.004) {
                                uno(mE, gE, 'Efectivo', cCuotas);
                              }

                              if (esPlanLinea) {
                                ConceptoPagoDisplay.acumularGrossLoteEnHistorial(
                                  loteHistAcum,
                                  conc,
                                  gross,
                                );
                              }
                            }

                            if (modoMedioPago == 'Mixto') {
                              // Cargo canal primero (siempre transferencia).
                              for (final conc in previewSnapshot) {
                                if (!esLineaCargoCanal(conc)) continue;
                                final monto = (conc['monto'] as num).toDouble();
                                if (monto <= 0.004) continue;
                                lineasLote.add(
                                  PagoLoteLinea(
                                    monto: monto,
                                    concepto: conc['concepto'] as String,
                                    montoADescontarDeSaldo: 0,
                                    descuentoPorcentaje: 0,
                                    cuotasLiquidadas: 0,
                                    medioPago: 'Transferencia',
                                    lineKind: kLineKindCargoCanal,
                                  ),
                                );
                              }

                              final partes =
                                  ConceptoPagoDisplay.armarRegistroMixtoAgregado(
                                    contrato: alumno,
                                    previewLineas: previewSnapshot,
                                    parteEfectivo: parteEfectivo,
                                    parteTransferencia: parteTransferencia,
                                    historicoGrossPorClave: loteHistAcum,
                                    esLineaCargoCanal: esLineaCargoCanal,
                                    esLineaInteresMora: esLineaInteresMora,
                                  );
                              for (final part in partes) {
                                if (part.net <= 0.004) continue;
                                lineasLote.add(
                                  PagoLoteLinea(
                                    monto: part.net,
                                    concepto: part.concepto,
                                    montoADescontarDeSaldo: part.gross,
                                    descuentoPorcentaje:
                                        double.tryParse(descStr) ?? 0,
                                    cuotasLiquidadas: part.cuotasLiquidadas,
                                    medioPago: part.medio,
                                    lineKind: part.lineKind,
                                    moraPendienteAntesDeLote:
                                        part.lineKind == kLineKindInteresMora
                                        ? moraPendienteEfectivo
                                        : null,
                                  ),
                                );
                              }
                            } else {
                              for (final conc in previewSnapshot) {
                                agregarLineasDe(conc);
                              }
                            }

                            // Mesas y mora iban en dos `actualizarContrato`
                            // seguidos; las claves son disjuntas, así que van
                            // juntas en el mismo patch del lote.
                            final contratoPatchLote = <String, dynamic>{
                              if (mesasEstadoPatchCaptura.isNotEmpty) ...{
                                'mesas_extra_estado': mesasEstadoPatchCaptura
                                    .map((e) => e.toJson())
                                    .toList(),
                                'mesa_extra_pagado': double.parse(
                                  MesasExtraUtils.totalPagado(
                                    mesasEstadoPatchCaptura,
                                  ).toStringAsFixed(2),
                                ),
                                'mesa_extra_cuotas_pagadas':
                                    MesasExtraUtils.maxCuotasPagadas(
                                      mesasEstadoPatchCaptura,
                                    ),
                              },
                              'mora_pendiente_tracked': double.parse(
                                trackedNuevoPersist.toStringAsFixed(2),
                              ),
                              'mora_cobrada_offset': offsetNuevoPersist,
                              if (limpiarMoraRefPersist)
                                'mora_fecha_referencia': null,
                              if (exencionIsoPersist != null)
                                'mora_exenta_hasta': exencionIsoPersist,
                              'mora_exencion_reinicia': exencionReiniciaPersist
                                  ? 1
                                  : 0,
                            };

                            final double pctDescuentoConfirm =
                                double.tryParse(
                                  descStrPersist.replaceAll(',', '.').trim(),
                                ) ??
                                0;

                            // Todo el cobro, en una transacción. El recálculo de
                            // progreso corre adentro y termina reconciliando las
                            // mesas, así que la llamada suelta que había acá
                            // antes ya no hace falta.
                            await repo.registrarPagosLote(
                              contratoId: alumno.id,
                              lineas: lineasLote,
                              contratoPatch: contratoPatchLote,
                              sesionCajaId: sesionCajaIdCobro,
                            );

                            // El cobro ya está guardado en esta PC: el modal se
                            // cierra en este mismo instante (6.5.0). Antes
                            // esperaba la subida a la nube y, con internet
                            // lento, quedaba en GUARDANDO con el pago hecho; y
                            // si algo de lo de después fallaba decía
                            // "Reintentá", y reintentar cobraba dos veces.
                            // `test/cobro_cierra_al_guardar_test.dart` falla si
                            // vuelve una espera entre el guardado y el cierre.
                            cobroGuardado = true;
                            cerrarRuta(rutaDelCobro, resultado: true);

                            // Lo de después, cada paso por su lado: uno que
                            // falla o tarda no frena a los otros ni dice que el
                            // cobro no se guardó. Lo que falla queda escrito en
                            // `cobros_despues_de_guardar.txt`.
                            //
                            // La subida, aparte y sin esperarla: es la que
                            // depende de internet. Detrás de ella, la mesa
                            // nueva (6.5.1): si con este pago a la familia le
                            // toca una mesa y el sorteo ya pasó, el programa
                            // se la da sola. Se pide ahora, antes de cualquier
                            // espera, para no usar `ref` con la pantalla ya
                            // cerrada.
                            final mesaSola = ref.read(mesaNuevaSolaProvider);
                            // La entrega por excepción (2-dic-2026): si se le
                            // entregó algo debiendo y con este cobro ya no debe
                            // nada, queda anotado quién cobró (la marca pasa a
                            // verde). Antes de la subida: así sube con el cobro.
                            final excepciones = ref.read(excepcionesDeLaAppProvider);
                            final quienCobra = quienOpera(ref);
                            unawaited(
                              DespuesDeGuardarCobro.correr(
                                alumno: alumno.nombreAlumno,
                                pasos: [
                                  PasoDespuesDeGuardar(
                                    'la entrega por excepción',
                                    () => excepciones.anotarSiSeSaldo(
                                      contratoAlumnoId: alumno.id,
                                      quien: quienCobra,
                                    ),
                                  ),
                                  PasoDespuesDeGuardar(
                                    'la subida a la nube',
                                    () => autoSync.afterMassiveMutation(
                                      startedAt: autoSyncCheckpoint,
                                      isPayment: true,
                                    ),
                                  ),
                                  PasoDespuesDeGuardar(
                                    'la mesa nueva',
                                    () => _darMesaNuevaSiToca(mesaSola),
                                  ),
                                ],
                              ),
                            );

                            ContratoAlumno? fresco;
                            await DespuesDeGuardarCobro.correr(
                              alumno: alumno.nombreAlumno,
                              pasos: [
                                PasoDespuesDeGuardar(
                                  'releer la ficha',
                                  () async => fresco = await repo
                                      .getContratoById(alumno.id),
                                ),
                                PasoDespuesDeGuardar(
                                  'recordar el medio de pago',
                                  () async {
                                    await prefsMedio.setString(
                                      'medio_pago_cobro_masivo',
                                      modoMedioPago,
                                    );
                                    await prefsMedio.setString(
                                      'cobro_masivo_pct_transfer_info',
                                      prefsPctStr,
                                    );
                                    await prefsMedio.setString(
                                      'cobro_masivo_transfer_cargo_modo',
                                      transferCargoModo,
                                    );
                                    await prefsMedio.setString(
                                      'cobro_masivo_transfer_cargo_monto',
                                      prefsCargoMontoStr,
                                    );
                                    await prefsMedio.setBool(
                                      'cobro_masivo_informar_pct_transfer',
                                      informarPctTransferExterno,
                                    );
                                  },
                                ),
                                PasoDespuesDeGuardar('la ficha en pantalla', () {
                                  if (!mounted) return;
                                  _patchAlumnoLocal(
                                    alumno.id,
                                    fresco ?? alumnoPatchLocal,
                                    moraCobradaExtra: moraEsteCobro,
                                  );
                                }),
                                // PDF solo tras lote OK; mismos conceptos que se
                                // persistieron.
                                PasoDespuesDeGuardar('el recibo', () async {
                                  if (!mounted) return;
                                  await _imprimirReciboAlumno(
                                    fresco ?? alumnoFresco,
                                    montoPagado: montoIngresado,
                                    saldoPendiente:
                                        fresco?.saldoDeudor ?? saldoRestante,
                                    conceptosPagados: conceptosFinales,
                                    fechaManual: DateTime.now(),
                                    // Es el cobro original, no una
                                    // reimpresión: el recibo tiene que afirmar
                                    // la mora de hoy.
                                    esReimpresion: false,
                                    moraPendientePost: moraRestantePost,
                                    moraPendienteOrigenPost: moraOrigenPost,
                                    porcentajeDescuentoLiquidacion:
                                        pctDescuentoConfirm,
                                    medioPago: modoMedioPago == 'Mixto'
                                        ? 'Mixto'
                                        : modoMedioPago,
                                    montoEfectivoDetalle:
                                        modoMedioPago == 'Mixto'
                                        ? parteEfectivo
                                        : null,
                                    montoTransferenciaDetalle:
                                        modoMedioPago == 'Mixto'
                                        ? transferCanalMixtoPdf
                                        : null,
                                    informarCargoTransferenciaExterno:
                                        informarPctTransferExterno,
                                    porcentajeCargoTransferenciaExterno:
                                        informarPctTransferExterno &&
                                            transferCargoModo == 'pct' &&
                                            pctCargoInforme > 0.01
                                        ? pctCargoInforme
                                        : null,
                                    montoCargoTransferenciaInformado:
                                        informarPctTransferExterno &&
                                            transferCargoModo == 'pesos' &&
                                            montoCargoInformeParsed > 0.01
                                        ? montoCargoInformeParsed
                                        : null,
                                    skipDbRefresh: true,
                                  );
                                }),
                                PasoDespuesDeGuardar('refrescar la lista', () {
                                  if (!mounted) return;
                                  ref
                                      .read(
                                        contratosMutationTickProvider.notifier,
                                      )
                                      .bump();
                                }),
                              ],
                            );
                          } catch (e) {
                            if (cobroGuardado) {
                              // No debería pasar: lo de después va por su lado.
                              // Si pasa, el cobro está guardado: nunca decir
                              // "Reintentá", que lo cobraría dos veces.
                              unawaited(
                                DespuesDeGuardarCobro.correr(
                                  alumno: alumno.nombreAlumno,
                                  pasos: [
                                    PasoDespuesDeGuardar(
                                      'después del guardado',
                                      () => throw e,
                                    ),
                                  ],
                                ),
                              );
                              cerrarRuta(rutaDelCobro, resultado: true);
                              return;
                            }
                            debugPrint('Error al registrar cobro masivo: $e');
                            if (context.mounted) {
                              setModalState(() => confirmandoCobro = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'No se pudo guardar el cobro. Reintentá. ($e)',
                                  ),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            } else if (mounted) {
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'No se pudo guardar el cobro. Reintentá. ($e)',
                                  ),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            }
                          }
                        },
                  label: Text(
                    confirmandoCobro ? 'GUARDANDO...' : 'CONFIRMAR PAGO',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    _deferDisposeTextControllers([
      montoPagarCtrl,
      porcentajeDescuentoCtrl,
      moraMontoCobroCtrl,
      efectivoMixCtrl,
      transferMixCtrl,
      pctTransferInfoCtrl,
      transferCargoMontoCtrl,
    ]);
  }

  /// Avisa que se sacaron pagos que se borraron en otra PC
  /// (`ContratosRepository.revisarPagosEnLaNube`).
  void _avisarPagosSacados(int sacados) {
    if (sacados <= 0 || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sacados == 1
              ? 'Se sacó un pago que se borró en otra PC. Lo que ves ahora es '
                  'lo de la nube.'
              : 'Se sacaron $sacados pagos que se borraron en otra PC. Lo que '
                  'ves ahora es lo de la nube.',
        ),
        backgroundColor: Colors.orangeAccent,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  Future<void> _mostrarHistorialPagosAlumno(ContratoAlumno alumno) async {
    final repo = ref.read(contratosRepositoryProvider);
    // Antes de leer la ficha, así el saldo de arriba ya es el bueno.
    _avisarPagosSacados(await repo.revisarPagosEnLaNube(alumno.id));
    final alumnoUi = await repo.getContratoById(alumno.id) ?? alumno;
    final mesasResumen = MesasExtraUtils.estadoDesdeContrato(alumnoUi);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: repo.getHistorialPagosAlumno(alumno.id),
        builder: (context, snapshot) {
          final pagos = (snapshot.data ?? [])
              .where((p) => ((p['anulado'] as num?)?.toInt() ?? 0) == 0)
              .toList();
          final bool cargando =
              snapshot.connectionState == ConnectionState.waiting;
          final listaFinal = pagos.isEmpty
              ? <Map<String, dynamic>>[]
              : ConceptoPagoDisplay.enriquecerPagosHistorial(alumnoUi, pagos);
          // La mora y el costo por transferencia no bajan el saldo del plan:
          // se cuentan aparte para no inflar el "abonado en cuotas".
          double totalPlanAbonado = 0;
          double totalMoraCobrada = 0;
          double totalCargoCanal = 0;
          for (final p in listaFinal) {
            final m = (p['monto'] as num).toDouble();
            if (ConceptoPagoDisplay.esMora(p)) {
              totalMoraCobrada += m;
            } else if (ConceptoPagoDisplay.esCargoCanal(p)) {
              totalCargoCanal += m;
            } else {
              totalPlanAbonado += m;
            }
          }

          final screen = MediaQuery.sizeOf(context);
          final fs = (screen.width / 1440).clamp(0.82, 1.0);
          final dialogW = (screen.width * 0.92).clamp(320.0, 560.0);
          final dialogH = (screen.height * 0.72).clamp(360.0, 640.0);
          double s(double base) => base * fs;

          return AlertDialog(
            insetPadding: EdgeInsets.symmetric(
              horizontal: screen.width * 0.04,
              vertical: screen.height * 0.06,
            ),
            backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(
                color: const Color(0xFFD4AF37).withValues(alpha: 0.3),
              ),
            ),
            titlePadding: EdgeInsets.zero,
            title: Container(
              padding: EdgeInsets.all(s(24)),
              decoration: BoxDecoration(
                color: const Color(0xFFD4AF37).withValues(alpha: 0.1),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_rounded,
                        color: const Color(0xFFD4AF37),
                        size: s(22),
                      ),
                      SizedBox(width: s(12)),
                      Text(
                        'ESTADO DE CUENTA',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: s(14),
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: s(4)),
                  Text(
                    alumnoUi.nombreAlumno.toUpperCase(),
                    style: TextStyle(
                      fontSize: s(11),
                      color: isDark ? Colors.white70 : Colors.black54,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (mesasResumen.isNotEmpty) ...[
                    SizedBox(height: s(8)),
                    ...mesasResumen.map((m) {
                      final cuotas = alumnoUi.mesaExtraCuotas;
                      final linea = m.liquidada
                          ? 'Mesa ${m.n} · Liquidada · ${m.precio.toCurrency()}'
                          : 'Mesa ${m.n} · Cuota ${m.cuotasPagadas}/$cuotas · Deuda ${m.deuda.toCurrency()}';
                      return Padding(
                        padding: EdgeInsets.only(top: s(2)),
                        child: Text(
                          linea,
                          style: TextStyle(
                            fontSize: s(10),
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
            content: SizedBox(
              width: dialogW,
              height: dialogH,
              child: cargando
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFD4AF37),
                      ),
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: pagos.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.history_rounded,
                                        size: s(40),
                                        color: Colors.grey.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                      SizedBox(height: s(12)),
                                      Text(
                                        'No hay pagos registrados aún.',
                                        style: TextStyle(
                                          color: Colors.grey,
                                          fontStyle: FontStyle.italic,
                                          fontSize: s(12),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  itemCount: listaFinal.length,
                                  itemBuilder: (context, index) {
                                    final p = listaFinal[index];
                                    final fecha = DateTime.parse(
                                      p['fecha_pago'],
                                    );
                                    final monto = double.parse(
                                      (p['monto'] as num)
                                          .toDouble()
                                          .toStringAsFixed(2),
                                    );
                                    final concepto =
                                        p['concepto_detallado'] as String;
                                    // Lo que se muestra: para mora, el rótulo de
                                    // ficha. `concepto` (crudo) sigue siendo el
                                    // que viaja al reimprimir.
                                    final conceptoFicha =
                                        (p['concepto_ficha'] as String?)
                                                ?.trim()
                                                .isNotEmpty ==
                                            true
                                        ? p['concepto_ficha'] as String
                                        : concepto;
                                    final subtextoFicha =
                                        (p['subtexto_ficha'] as String?)
                                            ?.trim();
                                    final bool esLineaMora =
                                        ConceptoPagoDisplay.esMora(p);
                                    final bool esLineaCargo =
                                        ConceptoPagoDisplay.esCargoCanal(p);

                                    return Container(
                                      margin: EdgeInsets.only(bottom: s(12)),
                                      padding: EdgeInsets.all(s(10)),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.03,
                                              )
                                            : Colors.black.withValues(
                                                alpha: 0.02,
                                              ),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: esLineaMora
                                              ? Colors.orange.withValues(
                                                  alpha: 0.45,
                                                )
                                              : esLineaCargo
                                              ? Colors.blue.withValues(
                                                  alpha: 0.35,
                                                )
                                              : isDark
                                              ? Colors.white10
                                              : Colors.black12,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: EdgeInsets.all(s(7)),
                                            decoration: BoxDecoration(
                                              color:
                                                  (esLineaMora
                                                          ? Colors.orange
                                                          : Colors.green)
                                                      .withValues(alpha: 0.1),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              // Tilde también en mora: este
                                              // historial es de plata cobrada, y
                                              // el reloj la hacía leer como
                                              // pendiente. Lo que la distingue es
                                              // el naranja (círculo, borde y chip
                                              // MORA), no el ícono.
                                              Icons.check_rounded,
                                              color: esLineaMora
                                                  ? Colors.orange.shade800
                                                  : Colors.green,
                                              size: s(14),
                                            ),
                                          ),
                                          SizedBox(width: s(12)),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        conceptoFicha,
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: s(12),
                                                        ),
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                    if (esLineaMora) ...[
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 6,
                                                              vertical: 2,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: Colors.orange
                                                              .withValues(
                                                                alpha: 0.15,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                        child: Text(
                                                          'MORA',
                                                          style: TextStyle(
                                                            fontSize: 9,
                                                            color: Colors
                                                                .orange
                                                                .shade900,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                    if (p['label_descuento'] !=
                                                        null) ...[
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 6,
                                                              vertical: 2,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: Colors.orange
                                                              .withValues(
                                                                alpha: 0.15,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                        child: Text(
                                                          p['label_descuento'],
                                                          style:
                                                              const TextStyle(
                                                                fontSize: 9,
                                                                color: Colors
                                                                    .orange,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                    if (p['es_liquidacion_mesa'] ==
                                                        true) ...[
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 6,
                                                              vertical: 2,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: Colors.green
                                                              .withValues(
                                                                alpha: 0.15,
                                                              ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                        child: const Text(
                                                          'Liquidada',
                                                          style: TextStyle(
                                                            fontSize: 9,
                                                            color: Colors.green,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                if (subtextoFicha != null &&
                                                    subtextoFicha.isNotEmpty)
                                                  Padding(
                                                    padding: EdgeInsets.only(
                                                      top: s(2),
                                                      bottom: s(1),
                                                    ),
                                                    child: Text(
                                                      subtextoFicha,
                                                      style: TextStyle(
                                                        fontSize: s(9),
                                                        color: isDark
                                                            ? Colors.white60
                                                            : Colors
                                                                  .black54,
                                                      ),
                                                    ),
                                                  ),
                                                Text(
                                                  ArTime.formatFechaHora(fecha),
                                                  style: TextStyle(
                                                    fontSize: s(10),
                                                    color: Colors.grey,
                                                  ),
                                                ),
                                                if (p['subtitulo_medio'] !=
                                                        null &&
                                                    (p['subtitulo_medio']
                                                            as String)
                                                        .isNotEmpty)
                                                  Text(
                                                    p['subtitulo_medio']
                                                        as String,
                                                    style: TextStyle(
                                                      fontSize: s(9),
                                                      color:
                                                          Colors.grey.shade600,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                monto.toCurrency(),
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: s(12),
                                                  // Una devolución (6.9.13)
                                                  // va en rojo, en negativo.
                                                  color:
                                                      p['es_devolucion'] == true
                                                          ? Colors.red
                                                          : Colors.green,
                                                ),
                                              ),
                                              InkWell(
                                                onTap: () {
                                                  // Una devolución: su
                                                  // comprobante, con COPIA.
                                                  if (p['es_devolucion'] ==
                                                      true) {
                                                    _reimprimirDevolucion(
                                                      alumno,
                                                      p,
                                                    );
                                                    return;
                                                  }
                                                  final fechaOrig =
                                                      DateTime.tryParse(
                                                        p['fecha_pago'] ?? '',
                                                      ) ??
                                                      DateTime.now();
                                                  // El cobro entero al que
                                                  // pertenece este renglón, con
                                                  // su medio, su descuento y la
                                                  // mora nombrada por cuota
                                                  // (`ReciboDeUnCobro`). Con
                                                  // solo el renglón, un cobro de
                                                  // cuota y mora salía con una
                                                  // línea (aviso del 14-nov). El
                                                  // saldo y las cuotas de aquel
                                                  // día los cuenta la
                                                  // reimpresión desde los pagos.
                                                  _imprimirReciboAlumno(
                                                    alumno,
                                                    filaDelCobro: p,
                                                    fechaManual: fechaOrig,
                                                    esReimpresion: true,
                                                  );
                                                },
                                                child: const Padding(
                                                  padding: EdgeInsets.only(
                                                    top: 4,
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons.print_rounded,
                                                        size: 10,
                                                        color:
                                                            Colors.blueAccent,
                                                      ),
                                                      SizedBox(width: 4),
                                                      Text(
                                                        'REIMPRIMIR',
                                                        style: TextStyle(
                                                          fontSize: 9,
                                                          color:
                                                              Colors.blueAccent,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                        ),
                        const Divider(height: 32),
                        Container(
                          padding: EdgeInsets.all(s(14)),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFD4AF37,
                            ).withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              if (totalMoraCobrada > 0.01)
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Mora cobrada (fuera de término):',
                                      style: TextStyle(
                                        fontSize: s(10),
                                        color: Colors.grey,
                                      ),
                                    ),
                                    Text(
                                      totalMoraCobrada.toCurrency(),
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: s(11),
                                        color: Colors.redAccent,
                                      ),
                                    ),
                                  ],
                                ),
                              if (totalCargoCanal > 0.01)
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Costo por transferencia:',
                                      style: TextStyle(
                                        fontSize: s(10),
                                        color: Colors.grey,
                                      ),
                                    ),
                                    Text(
                                      totalCargoCanal.toCurrency(),
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: s(11),
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              if (totalMoraCobrada > 0.01 ||
                                  totalCargoCanal > 0.01)
                                SizedBox(height: s(6)),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'ABONADO EN CUOTAS:',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: s(11),
                                      color: Colors.grey,
                                    ),
                                  ),
                                  Text(
                                    totalPlanAbonado.toCurrency(),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: s(15),
                                      color: const Color(0xFFD4AF37),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'CERRAR',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: cargando
                    ? null
                    : () => _imprimirEstadoCuentaAlumno(
                        alumnoUi,
                        listaFinal,
                        totalPlanAbonado: totalPlanAbonado,
                        totalMoraCobrada: totalMoraCobrada,
                        totalCargoCanal: totalCargoCanal,
                      ),
                icon: const Icon(
                  Icons.picture_as_pdf_outlined,
                  size: 18,
                  color: Color(0xFFD4AF37),
                ),
                label: const Text(
                  'PDF',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFD4AF37),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Estado de cuenta imprimible: historial + saldo + de dónde viene la mora.
  Future<void> _imprimirEstadoCuentaAlumno(
    ContratoAlumno alumno,
    List<Map<String, dynamic>> pagosEnriquecidos, {
    required double totalPlanAbonado,
    required double totalMoraCobrada,
    required double totalCargoCanal,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = ref.read(contratosRepositoryProvider);
      final moraHist = await repo.sumMoraCobradaHistorial(alumno.id);
      final moraPendiente = MoraCuotaCalculator.moraPendienteOperativa(
        contrato: alumno,
        moraCobradaHistorial: moraHist,
      );
      final tracked = alumno.moraPendienteTracked.clamp(0.0, double.infinity);
      final arrastre = tracked > 0.01
          ? MoraTrackedOrigen.inferir(
              contratoBase: alumno,
              pagos: await repo.getHistorialPagosAlumno(alumno.id),
              trackedMonto: tracked,
              recorte: MoraOrigenRecorte.loQueQueda,
            )
          : const <MoraPendientePreviaDetalle>[];

      await PdfService.generarEstadoCuentaAlumno(
        alumno: alumno,
        evento: widget.evento,
        pagos: pagosEnriquecidos,
        totalPlanAbonado: totalPlanAbonado,
        totalMoraCobrada: totalMoraCobrada,
        totalCargoCanal: totalCargoCanal,
        moraPendiente: moraPendiente,
        arrastreMora: arrastre,
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo generar el estado de cuenta: $e')),
      );
    }
  }

  Future<void> _imprimirReciboAlumno(
    ContratoAlumno alumno, {
    double? montoPagado,
    double? saldoPendiente,
    String? conceptoCuotas,
    List<Map<String, dynamic>>? conceptosPagados,
    DateTime? fechaManual,
    String? medioPago,
    double? montoEfectivoDetalle,
    double? montoTransferenciaDetalle,
    bool informarCargoTransferenciaExterno = false,
    double? porcentajeCargoTransferenciaExterno,
    double? montoCargoTransferenciaInformado,
    double porcentajeDescuentoLiquidacion = 0,
    bool skipDbRefresh = false,

    /// Mora que sigue debiendo tras este cobro, ya calculada por el modal.
    double? moraPendientePost,

    /// Línea de "de dónde viene" esa mora, ya armada por el modal.
    String? moraPendienteOrigenPost,

    /// `null` la infiere de [fechaManual]. El cobro original también manda
    /// fecha, así que sin este flag se lo confundía con una reimpresión.
    bool? esReimpresion,

    /// Un renglón del cobro a reimprimir (REIMPRIMIR del Estado de cuenta). Se
    /// imprime **el cobro entero** al que pertenece, no solo ese renglón: así
    /// salía con una sola línea y el recuadro de la mora sin cuotas (aviso del
    /// jefe del 14-nov). Sin esto y sin [conceptosPagados], el último cobro.
    Map<String, dynamic>? filaDelCobro,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Generando Recibo...'),
        duration: Duration(seconds: 2),
      ),
    );

    double valPago = montoPagado ?? 0;
    double valSaldo = saldoPendiente ?? alumno.saldoDeudor;
    String? valConcepto = conceptoCuotas;
    ContratoAlumno alumnoParaPdf = alumno;
    double pctDescuentoPdf = porcentajeDescuentoLiquidacion;

    try {
      final repo = ref.read(contratosRepositoryProvider);

      if (conceptosPagados == null || conceptosPagados.isEmpty) {
        final historial = await repo.getHistorialPagosAlumno(alumno.id);
        // Las anuladas no van: el último lote del repositorio las traía y el
        // recibo sumaba plata que se devolvió.
        final lote = filaDelCobro != null
            ? ReciboDeUnCobro.lineasDelCobro(historial, filaDelCobro)
            : (await repo.getUltimosPagosLote(alumno.id))
                .where((p) => !ConceptoPagoDisplay.esAnulado(p))
                .toList();

        if (lote.isNotEmpty) {
          // La misma regla para los tres caminos (`ReciboDeUnCobro.armar`).
          final cobro = ReciboDeUnCobro.armar(
            contrato: alumno,
            lote: lote,
            historial: historial,
          );
          medioPago = cobro.medioPago ?? medioPago;
          montoEfectivoDetalle = cobro.montoEfectivo;
          montoTransferenciaDetalle = cobro.montoTransferencia;
          if (cobro.porcentajeDescuento > pctDescuentoPdf) {
            pctDescuentoPdf = cobro.porcentajeDescuento;
          }
          conceptosPagados = cobro.conceptos;
          valPago = cobro.montoPagado;

          // El recibo reproduce un cobro que ya pasó: tiene que llevar la fecha
          // de ese cobro, no la de hoy. Y si no es de hoy, va rotulado como
          // reimpresión, porque tampoco puede afirmar la mora de hoy.
          final fechaLote = cobro.fecha;
          if (fechaLote != null) {
            final loteAr = ArTime.toAr(fechaLote);
            final hoyAr = ArTime.nowAr();
            final mismoDia = loteAr.year == hoyAr.year &&
                loteAr.month == hoyAr.month &&
                loteAr.day == hoyAr.day;
            fechaManual ??= fechaLote;
            esReimpresion ??= !mismoDia;
          }
        } else {
          valPago = 0;
        }
      }

      if (!skipDbRefresh) {
        final alumnosFrescos = await repo.getByEvento(alumno.eventoId);
        final fresco = alumnosFrescos.cast<ContratoAlumno?>().firstWhere(
          (a) => a!.id == alumno.id,
          orElse: () => null,
        );
        if (fresco != null) {
          if (saldoPendiente == null) valSaldo = fresco.saldoDeudor;
          alumnoParaPdf = fresco;
        }
      }

      // Mora que sigue debiendo tras este cobro, para que quede escrita en el
      // recibo aunque el operador no la haya tildado. En reimpresiones se
      // omite: el papel reproduce un cobro pasado, no la deuda de hoy.
      final bool reimpresion = esReimpresion ?? (fechaManual != null);
      // Una reimpresión muestra las cuotas y el saldo de aquel día, contados
      // desde los pagos hasta esa fecha. El contrato ya avanzó, y deducirlos
      // del saldo mezclaba la cuota base con mesas y sillas: CANELO, EMMA
      // tenía 6 cuotas pagadas y el recibo reimpreso decía 4/9.
      int? cuotasAlDia;
      final fechaRecibo = fechaManual;
      if (reimpresion && fechaRecibo != null) {
        final progreso = progresoAlDia(
          contrato: alumnoParaPdf,
          pagos: await repo.getHistorialPagosAlumno(alumnoParaPdf.id),
          hasta: fechaRecibo,
        );
        cuotasAlDia = progreso.cuotasBase;
        valSaldo = progreso.saldoDeudor;
      }
      double? moraRestantePdf = moraPendientePost;
      String? moraOrigenPdf = moraPendienteOrigenPost;
      // En una reimpresión el número es el de HOY, no el del día del recibo, así
      // que se imprime fechado. Callárselo no era más honesto: el papel mostraba
      // los $25.000 que entraron y nada de los $22.200 que seguían debiéndose,
      // y se leía como si el pago hubiera saldado la mora.
      DateTime? moraMedidaEl;
      // Desglose por cuota para el aviso rojo. La línea en prosa
      // (`moraOrigenPdf`) queda de red: el recibo la usa solo si esto viene
      // vacío.
      var moraDesglosePdf = const <MoraCuotaDetalle>[];
      var moraArrastrePdf = const <MoraPendientePreviaDetalle>[];
      {
        // Sin monto del modal hay que calcularlo sí o sí: un recibo que se come
        // el aviso de mora es peor que un recibo que no sale. Con monto ya
        // resuelto, todo esto es cosmético y no puede tumbar la impresión.
        final bool montoExigido = moraRestantePdf == null && !reimpresion;
        try {
          final moraHistPdf = await repo.sumMoraCobradaHistorial(
            alumnoParaPdf.id,
          );
          // La misma cuenta que usa Mi Empresa → Finanzas al reimprimir.
          final hoy = ReciboDeUnCobro.moraDeHoy(
            contrato: alumnoParaPdf,
            historial: await repo.getHistorialPagosAlumno(alumnoParaPdf.id),
            moraCobradaHistorial: moraHistPdf,
          );
          if (reimpresion) {
            moraRestantePdf = hoy.total;
            moraMedidaEl = ArTime.nowAr();
          }
          moraRestantePdf ??= hoy.total;
          // El "viene de" tiene que nombrar las cuotas. El tracked es un solo
          // número en la ficha: de qué cuotas salió se reconstruye del
          // historial, y recién acá el cobro ya está guardado (el modal todavía
          // no lo tenía). Si el recálculo no coincide con el monto que trae el
          // modal, se deja la línea del modal: manda el número que se imprime.
          if ((hoy.total - moraRestantePdf).abs() < 0.02) {
            if (hoy.origen.isNotEmpty) moraOrigenPdf = hoy.origen;
            moraDesglosePdf = hoy.desglose;
            moraArrastrePdf = hoy.arrastre;
          }
        } catch (e) {
          if (montoExigido) rethrow;
          debugPrint('⚠️ No se pudo reconstruir el origen de la mora: $e');
        }
      }

      // La nota de la cuota pagada en partes, salvo con un perdón en la ficha.
      var notasMora = false;
      try {
        notasMora = ReciboDeUnCobro.conNotas(
          contrato: alumnoParaPdf,
          historial: await repo.getHistorialPagosAlumno(alumnoParaPdf.id),
        );
      } catch (e) {
        debugPrint('⚠️ No se pudo saber si la ficha tiene un perdón: $e');
      }

      await PdfService.generarReciboAlumno(
        alumno: alumnoParaPdf,
        evento: widget.evento,
        montoPagado: valPago,
        saldoPendiente: double.parse(valSaldo.toStringAsFixed(2)),
        conceptoCuotas: valConcepto,
        conceptosPagados: conceptosPagados,
        fechaManual: fechaManual,
        moraPendienteRestante: moraRestantePdf,
        moraPendienteOrigen: moraOrigenPdf,
        moraPendienteDesglose: moraDesglosePdf,
        moraPendienteArrastre: moraArrastrePdf,
        moraRestanteMedidaEl: moraMedidaEl,
        esReimpresion: reimpresion,
        cuotasPagadasAlDia: cuotasAlDia,
        medioPago: medioPago,
        montoEfectivoDetalle: montoEfectivoDetalle,
        montoTransferenciaDetalle: montoTransferenciaDetalle,
        informarCargoTransferenciaExterno: informarCargoTransferenciaExterno,
        porcentajeCargoTransferenciaExterno:
            porcentajeCargoTransferenciaExterno,
        montoCargoTransferenciaInformado: montoCargoTransferenciaInformado,
        porcentajeDescuentoLiquidacion: pctDescuentoPdf,
        notasMoraPorCuota: notasMora,
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Error al generar PDF: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  void _aplicarResultadoDistribucionManual({
    required Map<String, double> montosManuales,
    required Map<String, double> result,
    required double deudaBaseTotal,
    required double deudaSillasTotal,
    required List<MesaExtraItem> mesasActivasCobro,
    required int cantMesas,
  }) {
    final base = result['Base'] ?? 0;
    if (base > 0.01) {
      montosManuales['Base'] = base;
    } else {
      montosManuales['Base'] = deudaBaseTotal;
    }

    MesasExtraUtils.limpiarClavesMesasEnMontosManuales(montosManuales);

    final bool repartoPorMesa = cantMesas > 1 && mesasActivasCobro.length > 1;

    if (repartoPorMesa) {
      for (final mesa in mesasActivasCobro) {
        final key = MesasExtraUtils.claveCobro(mesa.n);
        final val = result[key] ?? 0;
        if (val > 0.01) {
          montosManuales[key] = double.parse(val.toStringAsFixed(2));
        }
      }
    } else if (cantMesas > 1 && mesasActivasCobro.length == 1) {
      final mesa = result['Mesa'] ?? 0;
      if (mesa > 0.01) {
        montosManuales[MesasExtraUtils.claveCobro(mesasActivasCobro.first.n)] =
            double.parse(mesa.toStringAsFixed(2));
      }
    } else {
      final mesa = result['Mesa'] ?? 0;
      if (mesa > 0.01) {
        montosManuales['Mesa'] = mesa;
      }
    }

    final sillas = result['Sillas'] ?? 0;
    if (sillas > 0.01) {
      montosManuales['Sillas'] = sillas;
    } else {
      montosManuales.remove('Sillas');
    }
  }

  Future<Map<String, double>?> _mostrarDialogoDistribucionManual({
    required BuildContext context,
    required double total,
    required double deudaBase,
    required double deudaMesa,
    required double deudaSillas,
    double? currentBase,
    double? currentMesa,
    double? currentSillas,
    List<MesaExtraItem>? mesasParaReparto,
    int cantMesas = 1,
    Map<String, double>? montosMesasActuales,
  }) {
    final bool repartoPorMesa =
        mesasParaReparto != null && mesasParaReparto.length > 1;

    final baseCtrl = TextEditingController(
      text: currentBase?.toFormattedNumber() ?? '',
    );
    final mesaCtrl = TextEditingController(
      text: !repartoPorMesa && (currentMesa ?? 0) > 0.01
          ? currentMesa!.toFormattedNumber()
          : '',
    );
    final sillasCtrl = TextEditingController(
      text: currentSillas?.toFormattedNumber() ?? '',
    );

    final Map<String, TextEditingController> mesaCtrlsPorClave = {};
    if (repartoPorMesa) {
      final actuales = montosMesasActuales ?? {};
      for (final mesa in mesasParaReparto) {
        final key = MesasExtraUtils.claveCobro(mesa.n);
        final prev = actuales[key];
        mesaCtrlsPorClave[key] = TextEditingController(
          text: prev != null && prev > 0.01 ? prev.toFormattedNumber() : '',
        );
      }
    }

    void disposeCtrls() {
      baseCtrl.dispose();
      mesaCtrl.dispose();
      sillasCtrl.dispose();
      for (final c in mesaCtrlsPorClave.values) {
        c.dispose();
      }
    }

    return showDialog<Map<String, double>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setInternalState) {
          double sumMesasIndividuales() {
            var s = 0.0;
            for (final c in mesaCtrlsPorClave.values) {
              s += CurrencyInputFormatter.parse(c.text);
            }
            return s;
          }

          double getSum() {
            var s =
                CurrencyInputFormatter.parse(baseCtrl.text) +
                CurrencyInputFormatter.parse(sillasCtrl.text);
            if (repartoPorMesa) {
              s += sumMesasIndividuales();
            } else {
              s += CurrencyInputFormatter.parse(mesaCtrl.text);
            }
            return s;
          }

          final double currentSum = getSum();
          final double diff = total - currentSum;
          final bool isValid = diff.abs() < 0.01;

          void autoCompletar() {
            double rem = total;
            double b = rem >= deudaBase ? deudaBase : rem;
            rem = double.parse((rem - b).toStringAsFixed(2));

            if (repartoPorMesa) {
              for (final mesa in mesasParaReparto) {
                final key = MesasExtraUtils.claveCobro(mesa.n);
                final ctrl = mesaCtrlsPorClave[key]!;
                if (rem <= 0.01) {
                  ctrl.text = '';
                  continue;
                }
                final assign = rem >= mesa.deuda ? mesa.deuda : rem;
                ctrl.text = assign > 0.01 ? assign.toFormattedNumber() : '';
                rem = double.parse((rem - assign).toStringAsFixed(2));
              }
            } else {
              final m = rem >= deudaMesa ? deudaMesa : rem;
              rem = double.parse((rem - m).toStringAsFixed(2));
              mesaCtrl.text = m > 0.01 ? m.toFormattedNumber() : '';
            }

            final s = rem >= deudaSillas ? deudaSillas : rem;
            setInternalState(() {
              baseCtrl.text = b > 0.01 ? b.toFormattedNumber() : '';
              sillasCtrl.text = s > 0.01 ? s.toFormattedNumber() : '';
            });
          }

          Map<String, double> buildResult() {
            final out = <String, double>{
              'Base': CurrencyInputFormatter.parse(baseCtrl.text),
              'Sillas': CurrencyInputFormatter.parse(sillasCtrl.text),
            };
            if (repartoPorMesa) {
              for (final entry in mesaCtrlsPorClave.entries) {
                out[entry.key] = CurrencyInputFormatter.parse(entry.value.text);
              }
              out['Mesa'] = 0;
            } else {
              out['Mesa'] = CurrencyInputFormatter.parse(mesaCtrl.text);
            }
            return out;
          }

          return AlertDialog(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'REPARTO MANUAL DE PAGO',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Total a distribuir: ${total.toCurrency()}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: autoCompletar,
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 14,
                          ),
                          label: const Text(
                            'AUTO-COMPLETAR',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    _buildManualField(
                      label: 'CUOTA BASE (Máx: ${deudaBase.toCurrency()})',
                      ctrl: baseCtrl,
                      onCh: (_) => setInternalState(() {}),
                    ),
                    const SizedBox(height: 12),
                    if (repartoPorMesa) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'MESAS EXTRA (${mesasParaReparto.length})',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Colors.grey.shade700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...mesasParaReparto.map((mesa) {
                        final key = MesasExtraUtils.claveCobro(mesa.n);
                        final label = MesasExtraUtils.tituloCobro(
                          mesa.n,
                          cantMesas,
                        );
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _buildManualField(
                            label: '$label (Máx: ${mesa.deuda.toCurrency()})',
                            ctrl: mesaCtrlsPorClave[key]!,
                            onCh: (_) => setInternalState(() {}),
                          ),
                        );
                      }),
                    ] else
                      _buildManualField(
                        label: 'MESA EXTRA (Máx: ${deudaMesa.toCurrency()})',
                        ctrl: mesaCtrl,
                        onCh: (_) => setInternalState(() {}),
                      ),
                    const SizedBox(height: 12),
                    _buildManualField(
                      label: 'SILLAS EXTRAS (Máx: ${deudaSillas.toCurrency()})',
                      ctrl: sillasCtrl,
                      onCh: (_) => setInternalState(() {}),
                    ),
                    const Divider(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'REMANENTE:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          diff.toCurrency(),
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: isValid ? Colors.green : Colors.redAccent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('CANCELAR'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isValid ? Colors.green : Colors.grey,
                  foregroundColor: Colors.white,
                ),
                onPressed: () {
                  if (!isValid) return;
                  Navigator.pop(ctx, buildResult());
                },
                child: const Text('CONFIRMAR REPARTO'),
              ),
            ],
          );
        },
      ),
    ).whenComplete(disposeCtrls);
  }

  Widget _buildManualField({
    required String label,
    required TextEditingController ctrl,
    required Function(String) onCh,
  }) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [CurrencyInputFormatter()],
      onChanged: onCh,
      decoration: InputDecoration(
        labelText: label,
        prefixText: r'$ ',
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Future<({String tipo, double? monto, Set<int>? cuotasSeleccionadas})?>
  _mostrarOpcionesPago(
    BuildContext context,
    String titulo,
    double deuda, {
    required double cuotaPura,
    required int totalCuotas,
    required double grossHistorico,
  }) {
    final desglose = desgloseCuotasPlan(
      grossHistorico: grossHistorico,
      cuotaPura: cuotaPura,
      totalCuotas: totalCuotas,
    );
    CuotaPlanDetalle? primeraIncompleta;
    for (final c in desglose) {
      if (c.seleccionable) {
        primeraIncompleta = c;
        break;
      }
    }
    final haySeleccionables =
        primeraIncompleta != null && cuotaPura > 0.01 && totalCuotas > 0;
    final subCuotas = primeraIncompleta != null
        ? '${primeraIncompleta.faltante.toCurrency()} (cuota ${primeraIncompleta.numero}/$totalCuotas)'
        : '';

    return showDialog<
      ({String tipo, double? monto, Set<int>? cuotasSeleccionadas})
    >(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
                letterSpacing: 1,
              ),
            ),
            const Text(
              'TIPO DE PAGO',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildOpcionPagoItem(
              icon: Icons.check_circle_outline_rounded,
              label: 'LIQUIDAR EL TOTAL',
              sub: deuda.toCurrency(),
              color: Colors.green,
              onTap: () => Navigator.pop(ctx, (
                tipo: 'TOTAL',
                monto: null,
                cuotasSeleccionadas: null,
              )),
            ),
            if (haySeleccionables) ...[
              const SizedBox(height: 8),
              _buildOpcionPagoItem(
                icon: Icons.checklist_rounded,
                label: 'SELECCIONAR CUOTAS',
                sub: subCuotas,
                color: const Color(0xFFD4AF37),
                onTap: () async {
                  final sel = await mostrarDialogoSeleccionCuotasPlan(
                    ctx,
                    titulo: titulo,
                    cuotaPura: cuotaPura,
                    totalCuotas: totalCuotas,
                    grossHistorico: grossHistorico,
                    deudaMaxima: deuda,
                  );
                  if (ctx.mounted && sel != null) {
                    Navigator.pop(ctx, (
                      tipo: 'CUOTAS',
                      monto: sel.monto,
                      cuotasSeleccionadas: sel.cuotasSeleccionadas,
                    ));
                  }
                },
              ),
            ],
            const SizedBox(height: 8),
            _buildOpcionPagoItem(
              icon: Icons.edit_note_rounded,
              label: 'ENTREGA PARCIAL',
              sub: 'Monto a elección',
              color: Colors.white60,
              onTap: () => Navigator.pop(ctx, (
                tipo: 'PARTE',
                monto: null,
                cuotasSeleccionadas: null,
              )),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCELAR', style: TextStyle(color: Colors.grey)),
          ),
        ],
      ),
    );
  }

  Future<void> _aplicarResultadoOpcionPago({
    required BuildContext context,
    required StateSetter setModalState,
    required Map<String, double> montosManuales,
    required Map<String, ModoPagoConcepto> modosPagoPorClave,
    required String mapKey,
    required String tituloParcial,
    required double deuda,
    required ({String tipo, double? monto, Set<int>? cuotasSeleccionadas})?
    resultado,
    required void Function(bool selected) onSelected,
    required Future<double?> Function(String titulo, double maximo)
    preguntarMontoParcial,
    required VoidCallback recalcular,
  }) async {
    if (resultado == null) return;
    switch (resultado.tipo) {
      case 'TOTAL':
        setModalState(() {
          onSelected(true);
          montosManuales[mapKey] = deuda;
          modosPagoPorClave[mapKey] = const ModoPagoConcepto(
            tipo: ModoPagoConceptoTipo.total,
          );
        });
      case 'CUOTAS':
        final m = resultado.monto;
        if (m != null && m > 0.01) {
          setModalState(() {
            onSelected(true);
            montosManuales[mapKey] = m;
            modosPagoPorClave[mapKey] = ModoPagoConcepto(
              tipo: ModoPagoConceptoTipo.cuotas,
              cuotasSeleccionadas: resultado.cuotasSeleccionadas,
            );
          });
        }
      case 'PARTE':
        final m = await preguntarMontoParcial(tituloParcial, deuda);
        if (m != null) {
          setModalState(() {
            onSelected(true);
            montosManuales[mapKey] = m;
            modosPagoPorClave[mapKey] = const ModoPagoConcepto(
              tipo: ModoPagoConceptoTipo.parcialLibre,
            );
          });
        }
    }
    recalcular();
  }

  Future<void> _onMesaExtraCobroChanged({
    required BuildContext context,
    required bool? v,
    required MesaExtraItem? mesa,
    required String mesaLabel,
    required String mesaKeyStr,
    required double deuda,
    required double cuotaPura,
    required int totalCuotasPlan,
    required double grossHistorico,
    required StateSetter setModalState,
    required Map<String, double> montosManuales,
    required Map<String, ModoPagoConcepto> modosPagoPorClave,
    required void Function(bool) onPagarMesaChanged,
    required VoidCallback recalcular,
    required Future<double?> Function(String titulo, double maximo)
    preguntarMontoParcial,
    required Future<
      ({String tipo, double? monto, Set<int>? cuotasSeleccionadas})?
    >
    Function(
      BuildContext context,
      String titulo,
      double deuda, {
      required double cuotaPura,
      required int totalCuotas,
      required double grossHistorico,
    })
    mostrarOpcionesPago,
  }) async {
    if (v == true) {
      final choice = await mostrarOpcionesPago(
        context,
        mesaLabel,
        deuda,
        cuotaPura: cuotaPura,
        totalCuotas: totalCuotasPlan,
        grossHistorico: grossHistorico,
      );
      await _aplicarResultadoOpcionPago(
        context: context,
        setModalState: setModalState,
        montosManuales: montosManuales,
        modosPagoPorClave: modosPagoPorClave,
        mapKey: mesaKeyStr,
        tituloParcial: mesaLabel,
        deuda: deuda,
        resultado: choice,
        onSelected: onPagarMesaChanged,
        preguntarMontoParcial: preguntarMontoParcial,
        recalcular: recalcular,
      );
    } else {
      setModalState(() {
        montosManuales.remove(mesaKeyStr);
        modosPagoPorClave.remove(mesaKeyStr);
        onPagarMesaChanged(
          montosManuales.keys.any((k) => k == 'Mesa' || k.startsWith('Mesa:')),
        );
      });
      recalcular();
    }
  }

  Widget _buildOpcionPagoItem({
    required IconData icon,
    required String label,
    required String sub,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border.all(color: color.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(12),
          color: color.withValues(alpha: 0.05),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    sub,
                    style: TextStyle(
                      fontSize: 11,
                      color: color.withValues(alpha: 0.8),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: color.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilaDesglosePreview(
    Map<String, dynamic> c, {
    bool indentada = false,
    bool mostrarBullet = true,
  }) {
    final sub = c['subtexto'] as String?;
    final etiqueta = (c['display'] as String?)?.trim().isNotEmpty == true
        ? c['display'] as String
        : etiquetaDisplayRecibo(c);
    return Padding(
      padding: EdgeInsets.only(bottom: 6, left: indentada ? 16 : 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mostrarBullet ? '• $etiqueta' : etiqueta,
                  style: TextStyle(
                    fontSize: indentada ? 12 : 13,
                    fontWeight: FontWeight.w600,
                    color: indentada ? Colors.grey.shade700 : null,
                  ),
                ),
                if (sub != null && sub.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2, left: 12),
                    child: Text(
                      sub,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            ((c['monto'] as num?)?.toDouble() ?? 0).toCurrency(),
            style: TextStyle(
              fontSize: indentada ? 12 : 13,
              fontWeight: FontWeight.w900,
              color: Colors.green.shade700,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFilasDesglosePreview({
    required List<Map<String, dynamic>> previewConceptos,
    required bool usarCompactoMesas,
    required bool desgloseMesasExpandido,
    required VoidCallback onToggleDesgloseMesas,
  }) {
    if (previewConceptos.isEmpty) return const [];

    final lineasMesas = previewConceptos
        .where(MesasExtraUtils.esLineaPreviewMesa)
        .toList();
    final agruparMesas = usarCompactoMesas && lineasMesas.isNotEmpty;

    if (!agruparMesas) {
      final widgets = <Widget>[];
      for (final c in previewConceptos) {
        if (c['lineKind'] == kLineKindInteresMora &&
            (c['moraDesglose'] != null ||
                ((c['moraPendientePrevias'] as num?)?.toDouble() ?? 0) > 0.01)) {
          for (final fila in MoraConceptoRotulo.filasPreviewDesdeMora(c)) {
            widgets.add(_buildFilaDesglosePreview(fila));
          }
        } else {
          for (final fila in expandirRangosCortosCuotasBase([c])) {
            widgets.add(_buildFilaDesglosePreview(fila));
          }
        }
      }
      return widgets;
    }

    final widgets = <Widget>[];
    var grupoMesasEmitido = false;

    for (final c in previewConceptos) {
      if (MesasExtraUtils.esLineaPreviewMesa(c)) {
        if (grupoMesasEmitido) continue;
        grupoMesasEmitido = true;

        final titulo = MesasExtraUtils.tituloGrupoDesgloseMesas(lineasMesas);
        final total = MesasExtraUtils.sumaMontosPreview(lineasMesas);

        widgets.add(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        '• $titulo',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      total.toCurrency(),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: Colors.green,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      tooltip: desgloseMesasExpandido
                          ? 'Ocultar detalle'
                          : 'Ver detalle',
                      onPressed: onToggleDesgloseMesas,
                      icon: Icon(
                        desgloseMesasExpandido
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              if (desgloseMesasExpandido)
                ...lineasMesas.map(
                  (linea) => _buildFilaDesglosePreview(
                    linea,
                    indentada: true,
                    mostrarBullet: false,
                  ),
                ),
            ],
          ),
        );
      } else if (c['lineKind'] == kLineKindInteresMora &&
          (c['moraDesglose'] != null ||
              ((c['moraPendientePrevias'] as num?)?.toDouble() ?? 0) > 0.01)) {
        for (final fila in MoraConceptoRotulo.filasPreviewDesdeMora(c)) {
          widgets.add(_buildFilaDesglosePreview(fila));
        }
      } else {
        for (final fila in expandirRangosCortosCuotasBase([c])) {
          widgets.add(_buildFilaDesglosePreview(fila));
        }
      }
    }

    return widgets;
  }

  Widget _buildMesasExtraFilaCompacta({
    required MesaExtraItem mesa,
    required int cantMesas,
    required bool isDark,
    required bool selected,
    required double? montoManual,
    required Future<void> Function(bool? v) onChanged,
  }) {
    final label = MesasExtraUtils.tituloCobro(mesa.n, cantMesas);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged(!selected),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: selected,
                  onChanged: onChanged,
                  activeColor: const Color(0xFFD4AF37),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Deuda: ${mesa.deuda.toCurrency()}',
                      style: TextStyle(
                        fontSize: 10,
                        color: selected ? const Color(0xFFD4AF37) : Colors.grey,
                      ),
                    ),
                    if (montoManual != null)
                      Text(
                        'ENTREGA: ${montoManual.toCurrency()}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: Colors.green,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMesasExtraGrupoCompacto({
    required BuildContext context,
    required bool isDark,
    required List<MesaExtraItem> mesas,
    required int cantMesas,
    required double deudaMesaTotal,
    required Map<String, double> montosManuales,
    required bool expandido,
    required VoidCallback onToggleExpandido,
    required Future<void> Function() onElegirMesas,
    required Future<void> Function(MesaExtraItem mesa, bool? v) onMesaChanged,
  }) {
    final seleccionadas = MesasExtraUtils.contarMesasSeleccionadasCobro(
      montosManuales,
    );
    final cobrandoBruto = MesasExtraUtils.sumaBrutaMesasSeleccionadasCobro(
      montosManuales,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: seleccionadas > 0
            ? const Color(0xFFD4AF37).withValues(alpha: 0.1)
            : (isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : Colors.black.withValues(alpha: 0.02)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: seleccionadas > 0
              ? const Color(0xFFD4AF37).withValues(alpha: 0.3)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggleExpandido,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.table_bar_rounded,
                    color: seleccionadas > 0
                        ? const Color(0xFFD4AF37)
                        : Colors.grey.shade600,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MESAS EXTRA ($cantMesas)',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Deuda total: ${deudaMesaTotal.toCurrency()}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        if (seleccionadas > 0) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Cobrando: $seleccionadas mesa(s) · ${cobrandoBruto.toCurrency()}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    expandido
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: Colors.grey.shade600,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: onElegirMesas,
                icon: const Icon(Icons.checklist_rounded, size: 16),
                label: const Text(
                  'ELEGIR MESAS…',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD4AF37),
                  side: const BorderSide(color: Color(0xFFD4AF37)),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
              ),
            ),
          ),
          if (expandido)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: mesas.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color: Colors.black.withValues(alpha: 0.06),
                  ),
                  itemBuilder: (context, index) {
                    final mesa = mesas[index];
                    final key = MesasExtraUtils.claveCobro(mesa.n);
                    final selected = montosManuales.containsKey(key);
                    return _buildMesasExtraFilaCompacta(
                      mesa: mesa,
                      cantMesas: cantMesas,
                      isDark: isDark,
                      selected: selected,
                      montoManual: montosManuales[key],
                      onChanged: (v) => onMesaChanged(mesa, v),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _mostrarDialogoElegirMesasExtra({
    required BuildContext context,
    required List<MesaExtraItem> mesas,
    required int cantMesas,
    required Map<String, double> montosManuales,
    required StateSetter setModalState,
    required Future<void> Function(MesaExtraItem mesa, bool? v) onMesaChanged,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text(
              'Elegir mesas extra',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 420,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: mesas.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final mesa = mesas[index];
                    final key = MesasExtraUtils.claveCobro(mesa.n);
                    final selected = montosManuales.containsKey(key);
                    return _buildMesasExtraFilaCompacta(
                      mesa: mesa,
                      cantMesas: cantMesas,
                      isDark: Theme.of(context).brightness == Brightness.dark,
                      selected: selected,
                      montoManual: montosManuales[key],
                      onChanged: (v) async {
                        await onMesaChanged(mesa, v);
                        if (ctx.mounted) {
                          setDialogState(() {});
                          setModalState(() {});
                        }
                      },
                    );
                  },
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('LISTO'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildConceptoTile({
    required String titulo,
    required double deuda,
    required bool isDark,
    required bool selected,
    required Function(bool?) onChanged,
    double? montoManual,
  }) {
    if (deuda <= 0.01) return const SizedBox.shrink();

    final bool esParcial = montoManual != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: selected
            ? const Color(0xFFD4AF37).withValues(alpha: 0.1)
            : (isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : Colors.black.withValues(alpha: 0.02)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? const Color(0xFFD4AF37).withValues(alpha: 0.3)
              : Colors.transparent,
        ),
      ),
      child: CheckboxListTile(
        value: selected,
        onChanged: onChanged,
        activeColor: const Color(0xFFD4AF37),
        title: Text(
          titulo,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Deuda: ${deuda.toCurrency()}',
              style: TextStyle(
                fontSize: 11,
                color: selected ? const Color(0xFFD4AF37) : Colors.grey,
              ),
            ),
            if (esParcial)
              Text(
                'ENTREGA: ${montoManual.toCurrency()}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: Colors.green,
                ),
              ),
          ],
        ),
        secondary: Icon(
          titulo.contains('BASE')
              ? Icons.calendar_month_rounded
              : (titulo.contains('MESA')
                    ? Icons.table_bar_rounded
                    : Icons.chair_rounded),
          color: selected ? const Color(0xFFD4AF37) : Colors.grey.shade600,
          size: 20,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
