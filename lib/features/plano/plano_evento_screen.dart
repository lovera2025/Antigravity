import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/connectivity_service.dart';
import '../../core/services/sync_engine.dart';
import '../../core/utils/uuid_utils.dart';
import '../../models/contrato_alumno.dart';
import '../../models/evento.dart';
import '../../models/movimiento_mesas.dart';
import '../../models/plano_evento.dart';
import '../../models/predio.dart';
import '../../models/sillas_reparto.dart';
import '../../models/sorteo_mesas_registro.dart';
import '../caja_sesiones/providers/app_role_provider.dart';
import '../common/services/pdf_service.dart';
import '../common/utils/quien_opera.dart';
import '../common/utils/solo_jefe.dart';
import '../common/utils/subir_ya.dart';
import '../eventos/repositories/contratos_repository.dart';
import '../eventos/repositories/entradas_entregas_repository.dart';
import '../eventos/repositories/entradas_retiro_repository.dart';
import '../eventos/repositories/lugares_vistos_repository.dart';
import '../eventos/repositories/sillas_reparto_repository.dart';
import '../eventos/repositories/sorteos_mesas_repository.dart';
import '../eventos/services/adicional_a_confirmar.dart';
import '../eventos/services/edicion_de_alumno.dart';
import '../eventos/services/entrega_por_partes.dart';
import '../eventos/services/pagos_por_contrato.dart';
import '../eventos/services/registro_sorteo.dart';
import '../eventos/services/salon_mesas.dart';
import '../mi_empresa/providers/finanzas_provider.dart'
    show contratosMutationTickProvider;
import '../recepcion/services/puerta_al_dia.dart';
import 'estilos/estilo_plano.dart';
import 'modelo/armado_salon.dart';
import 'modelo/medidas_salon.dart';
import 'modelo/numeracion.dart';
import 'modelo/reserva_de_mesa.dart';
import 'repositories/mesas_movimientos_repository.dart';
import 'repositories/planos_evento_repository.dart';
import 'repositories/predios_repository.dart';
import 'services/aplicar_eleccion.dart';
import 'services/armar_a_medida.dart';
import 'services/cambios_de_mesa.dart';
import 'services/colores_y_textos.dart';
import 'services/editar_armado.dart';
import 'services/historial_sorteo.dart';
import 'services/plano_de_la_fiesta.dart';
import 'services/numeracion_recordada.dart';
import 'services/predios_del_salon.dart';
import 'widgets/cambio_de_mesa_dialogs.dart';
import 'widgets/elegir_plano_dialog.dart';
import 'widgets/imprimir_plano_dialog.dart';
import 'widgets/nombre_predio_dialog.dart';
import 'widgets/plano_evento_cuerpo.dart';
import 'widgets/reserva_de_mesa_dialog.dart';
import 'widgets/ver_el_orden_dialog.dart';

/// Lo que el plano le devuelve a la fiesta al cerrarse por COBRAR de una mesa
/// adicional "a confirmar" (6.9.2): a quién cobrarle. El cobro lo abre la
/// fiesta, y es el de siempre.
class CobrarDesdeElPlano {
  final String alumnoId;

  const CobrarDesdeElPlano(this.alumnoId);
}

/// El plano del salón de una fiesta: el armado con sus medidas, las familias
/// en sus mesas y lo que hay que revisar.
///
/// Lee siempre los datos del momento (las fichas, el reparto de sillas y el
/// plano), y se refresca sola cuando baja un cambio de la otra PC.
///
/// IMPRIMIR arma el plano en papel con lo mismo que se ve: no lee ni guarda
/// nada.
///
/// Lee también los pagos de las familias, de la base de esta PC: de ahí sale
/// qué mesa adicional está "a confirmar" (6.9.2). En modo jefe se la cobra
/// (el plano se cierra y devuelve [CobrarDesdeElPlano]) o se la anula.
///
/// Escribe tres cosas, y antes de escribir relee de la nube:
/// - `planos_evento`: el armado, el estilo, las mesas fijas y las libres;
/// - el número de mesa de las familias que se cambian o se mueven, igual que
///   el sorteo (`ContratosRepository.asignarNumerosMesa`);
/// - un renglón en `mesas_movimientos` por cada cambio, con su motivo, en la
///   misma transacción que los números.
///
/// Y una cuarta, solo al ANULAR una adicional "a confirmar": la baja de esa
/// mesa del contrato, por el mismo camino que Editar alumno
/// (`guardarEdicionDeAlumno`), después de soltar su número.
class PlanoEventoScreen extends ConsumerStatefulWidget {
  final Evento evento;

  /// La familia que se abre resaltada, cuando se llega desde su renglón.
  final String? resaltarAlumnoId;

  /// Se llegó desde PLANILLAS → "Plano impreso": apenas carga, pregunta cómo
  /// se imprime. Si la fiesta no tiene plano no pregunta nada.
  final bool imprimirAlAbrir;

  const PlanoEventoScreen({
    super.key,
    required this.evento,
    this.resaltarAlumnoId,
    this.imprimirAlAbrir = false,
  });

  @override
  ConsumerState<PlanoEventoScreen> createState() => _PlanoEventoScreenState();
}

class _PlanoEventoScreenState extends ConsumerState<PlanoEventoScreen> {
  bool _cargando = true;
  bool _ocupado = false;
  String? _errorCarga;
  List<ContratoAlumno> _alumnos = [];
  Map<String, SillasReparto> _repartos = {};

  /// Los pagos de cada familia, de la base de esta PC. Null si no se pudieron
  /// leer: entonces ninguna mesa se marca "a confirmar".
  Map<String, List<Map<String, dynamic>>>? _pagos;
  PlanoEvento? _plano;

  /// Los predios con nombre (6.1.0), sin los borrados: para Estilo y armado y
  /// para volver al original de un salón que salió de uno.
  List<Predio> _predios = const [];

  /// Los sorteos y los cambios de mesa registrados, para el Historial.
  List<SorteoMesasRegistro> _registros = [];
  List<MovimientoMesas> _movimientos = [];

  /// Las familias que ya retiraron algo de sus entradas sin cargo: si se les
  /// cambia la mesa hay que avisarles. **Basta con una parte** (las pulseras o
  /// las generales, que llevan la mesa escrita): desde el 20-nov-2026 la fila de
  /// `entradas_retiro` se escribe recién con las dos, y entre una tanda y la
  /// otra pueden pasar días (`EstadoDeLaEntrega.algoEntregado`).
  Set<String> _yaRetiraron = {};

  /// Lo que se muestra, ya calculado. Null si la fiesta no tiene plano o si su
  /// armado no se puede leer.
  PlanoDeLaFiesta? _vista;
  bool _yaOfrecioArmar = false;

  /// Bajó algo de la otra PC mientras se guardaba un cambio: se relee al
  /// terminar. Si se descartara, la pantalla quedaría mostrando mesas viejas
  /// justo después de decir "esperá a que llegue lo de la otra PC".
  bool _llegoAlgoMientrasGuardaba = false;
  StreamSubscription<Set<String>>? _cambiosSub;

  /// Para cerrar el aviso con DESHACER al salir: si quedara a la vista en la
  /// pantalla de atrás, el botón no haría nada y parecería que deshizo.
  ScaffoldMessengerState? _mensajes;

  /// Lo que, si baja de la otra PC, cambia lo que se ve acá.
  static const _tablasQueMiro = {
    'planos_evento',
    'contratos_alumnos',
    'sillas_reparto',
    'mesas_movimientos',
    'sorteos_mesas',
    'entradas_retiro',
    // Una parte de la entrega (pulseras o generales) que dio otro equipo.
    'entradas_entregas',
    'predios',
    // Un cobro que bajó de la otra PC: la mesa adicional que estaba "a
    // confirmar" deja de estarlo.
    'pagos_contrato_alumno',
  };

  @override
  void initState() {
    super.initState();
    _cargar(nube: true).then((_) {
      _ofrecerArmar();
      if (mounted && widget.imprimirAlAbrir) _imprimir();
    });
    _cambiosSub = ref.read(syncEngineProvider).cambiosBajadosStream.listen((
      tablas,
    ) {
      if (!tablas.any(_tablasQueMiro.contains)) return;
      // Lo que bajó ya está en la base de esta PC: alcanza con releerla.
      if (_ocupado) {
        _llegoAlgoMientrasGuardaba = true;
      } else {
        _cargar(silencioso: true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mensajes = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    _cambiosSub?.cancel();
    _relojDelAviso?.cancel();
    final mensajes = _mensajes;
    if (mensajes != null) {
      // Después de este cuadro: cerrar el aviso en medio del desmontaje no se
      // puede.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mensajes.mounted) mensajes.hideCurrentSnackBar();
      });
    }
    super.dispose();
  }

  bool get _hayConexion =>
      ref.read(connectivityServiceProvider).currentStatus ==
      AppConnectivity.online;

  /// El plano de la fiesta: con [nube], primero el de la nube (por si la otra
  /// PC lo tocó hace un momento) y, si no se pudo, el de esta PC. [deLaNube]
  /// dice si se pudo consultar: sin eso no se sabe si la otra PC lo cambió.
  Future<({PlanoEvento? plano, bool deLaNube})> _leerPlano({
    required bool nube,
  }) async {
    final planos = ref.read(planosEventoRepositoryProvider);
    final id = widget.evento.id;
    if (nube && _hayConexion) {
      try {
        final plano = await planos.traerDeLaNube(id);
        // Si la nube no lo tiene puede estar acá, esperando subir.
        return (plano: plano ?? await planos.obtener(id), deLaNube: true);
      } catch (_) {
        // Sin red, o la tabla todavía no existe en la nube: manda esta PC.
      }
    }
    return (plano: await planos.obtener(id), deLaNube: false);
  }

  /// La última numeración que se eligió en Acomodar, en cualquier fiesta: sale
  /// de los planos que esta PC tiene en su base, sin pedirle nada a la nube.
  /// Si no se puede leer, no se recuerda nada y Acomodar arranca como siempre.
  NumeracionRecordada? _numeracionRecordada;

  Future<NumeracionRecordada?> _leerNumeracionRecordada() async {
    try {
      return NumeracionRecordada.de(
        await ref.read(planosEventoRepositoryProvider).configsDeLasFiestas(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _cargar({bool nube = false, bool silencioso = false}) async {
    try {
      final alumnos = await ref
          .read(contratosRepositoryProvider)
          .getByEvento(widget.evento.id);
      final ids = [for (final a in alumnos) a.id];
      final repartos = await ref
          .read(sillasRepartoRepositoryProvider)
          .obtenerPorContratoIds(ids);
      // Los pagos no frenan el plano: si no se pueden leer, sin "a confirmar".
      Map<String, List<Map<String, dynamic>>>? pagos;
      try {
        pagos = await pagosPorContrato(
          ref.read(contratosRepositoryProvider),
          ids,
        );
      } catch (e) {
        debugPrint('⚠️ Plano: no se pudieron leer los pagos ($e)');
      }
      final retiros = await ref
          .read(entradasRetiroRepositoryProvider)
          .obtenerPorContratoIds(ids);
      // La entrega por partes: una familia con solo las generales (o solo las
      // pulseras) ya retiró algo, y la fila de siempre todavía no lo dice.
      final renglones = await ref
          .read(entradasEntregasRepositoryProvider)
          .deContratos(ids);
      final registros = await ref
          .read(sorteosMesasRepositoryProvider)
          .delEvento(widget.evento.id);
      final movimientos = await ref
          .read(mesasMovimientosRepositoryProvider)
          .delEvento(widget.evento.id);
      final plano = (await _leerPlano(nube: nube)).plano;
      final predios = (await _leerPredios(nube: nube)).predios;
      final recordada = await _leerNumeracionRecordada();
      final armado = plano?.armadoONull;
      final vista = plano == null || armado == null
          ? null
          : PlanoDeLaFiesta.desde(
              armado: armado,
              config: plano.config,
              alumnos: alumnos,
              repartos: repartos,
              pagos: pagos,
            );
      if (!mounted) return;
      setState(() {
        _alumnos = alumnos;
        _repartos = repartos;
        _pagos = pagos;
        _registros = registros;
        _movimientos = movimientos;
        _yaRetiraron = {
          for (final a in alumnos)
            if (EstadoDeLaEntrega.deAlumno(
              a,
              retiro: retiros[a.id],
              renglones: renglones[a.id] ?? const [],
            ).algoEntregado)
              a.id,
        };
        _plano = plano;
        _predios = predios;
        _numeracionRecordada = recordada;
        _vista = vista;
        _cargando = false;
        _errorCarga = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        if (!silencioso) _errorCarga = '$e';
      });
    }
  }

  /// Termina un guardado: suelta la pantalla y, si mientras tanto bajó algo de
  /// la otra PC, lo relee.
  void _terminar() {
    if (!mounted) return;
    setState(() => _ocupado = false);
    if (_llegoAlgoMientrasGuardaba) {
      _llegoAlgoMientrasGuardaba = false;
      _cargar(silencioso: true);
    }
  }

  /// La primera vez que se entra, la fiesta no tiene plano: se abren los tres
  /// pasos sin que haya que buscar el botón. Sin modo jefe no se ofrece nada:
  /// la pantalla dice que lo arma el jefe.
  void _ofrecerArmar() {
    if (!mounted || _yaOfrecioArmar || _errorCarga != null) return;
    _yaOfrecioArmar = true;
    if (_plano == null && ref.read(esRolJefeProvider)) _elegir();
  }

  /// Armar y personalizar el plano, y cambiar o mudar familias, lo hace solo
  /// el jefe. Los botones ya llegan apagados sin modo jefe; esta es la segunda
  /// llave, en cada función que guarda, por si algún camino llega igual.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    _decir('$kSoloEnModoJefe: el plano lo cambia el jefe.');
    return true;
  }

  bool get _hayFamiliasConMesa =>
      _alumnos.any((a) => !a.esBajaTemporal && SalonMesas.tieneNumeros(a));

  // ── Avisos y preguntas ──────────────────────────────────────────────────

  /// Lo último que pasó, al lado de los botones del pie.
  AvisoDelPlano? _aviso;
  Timer? _relojDelAviso;

  /// Dice lo que pasó. Va al lado de los botones del pie, donde no tapa nada,
  /// y se va solo. [accion] es lo que se puede hacer al respecto (DESHACER).
  /// Con [error], va en rojo y el error tal cual vino queda para quien lo
  /// busque (al pasar el mouse, y en el registro): a quien usa la pantalla se
  /// le dice qué hacer, no el texto de la excepción.
  ///
  /// Una fiesta sin plano no tiene pie: ahí va en el aviso de abajo de siempre.
  void _decir(
    String texto, {
    String? accion,
    VoidCallback? onAccion,
    Object? error,
  }) {
    if (!mounted) return;
    if (error != null) debugPrint('⚠️ Plano: $texto ($error)');
    _relojDelAviso?.cancel();
    if (_plano == null || _vista == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(texto)));
      return;
    }
    setState(() {
      _aviso = AvisoDelPlano(
        texto,
        accion: accion,
        onAccion: onAccion == null
            ? null
            : () {
                _quitarAviso();
                onAccion();
              },
        esError: error != null,
        detalle: error?.toString(),
      );
    });
    _relojDelAviso = Timer(
      AvisoDelPlano.duracion(texto, conAccion: accion != null),
      _quitarAviso,
    );
  }

  void _quitarAviso() {
    _relojDelAviso?.cancel();
    if (mounted && _aviso != null) setState(() => _aviso = null);
  }

  Future<void> _avisar(String titulo, String texto) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('ENTENDIDO'),
          ),
        ],
      ),
    );
  }

  Future<bool> _preguntar(String titulo, String texto) async {
    if (!mounted) return false;
    final seguir = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('SEGUIR'),
          ),
        ],
      ),
    );
    return seguir == true;
  }

  /// El plano sube como una fila entera: si no se pudo leer el de la nube,
  /// guardar desde acá puede pisar lo que la otra PC hizo recién. Se pregunta,
  /// nombrando el riesgo.
  /// Lo que el plano tiene sin guardar en Personalizar, para preguntar antes
  /// de salir.
  final _pendiente = PendienteDelPlano();

  Future<bool> _salirSinGuardar() async {
    if (!mounted) return false;
    final salir = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hay cambios sin guardar'),
        content: const Text(
          'Si salís ahora se pierde lo que acomodaste o corregiste en '
          'Personalizar.',
        ),
        actions: [
          TextButton(
            key: const Key('salir_sin_guardar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('SALIR SIN GUARDAR'),
          ),
          FilledButton(
            key: const Key('seguir_aca'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('SEGUIR ACÁ'),
          ),
        ],
      ),
    );
    return salir ?? false;
  }

  Future<bool> _seguirSinLaNube() => _preguntar(
        'Sin conexión',
        'No se pudo leer el plano de la nube. Si la otra PC lo cambió hace un '
            'momento (fijó o liberó una mesa), al guardar desde acá se pierde '
            'lo que hizo. Seguí solo si el plano se toca únicamente desde esta '
            'PC.',
      );

  static String _textoOtraPc(int familias) =>
      'La otra PC cambió mesas de $familias '
      '${familias == 1 ? 'familia' : 'familias'} y todavía no llegaron acá. '
      'Esperá unos segundos y probá de nuevo.';

  String _apellidoDe(String id, [List<ContratoAlumno>? alumnos]) {
    for (final a in alumnos ?? _alumnos) {
      if (a.id == id) return CambiosDeMesa.apellido(a);
    }
    return 'La familia';
  }

  // ── Estilo y armado ─────────────────────────────────────────────────────

  /// [rearmar]: se llega desde el aviso de Medidas, para armar el salón de
  /// nuevo con las medidas recién guardadas.
  Future<void> _elegir({bool rearmar = false}) async {
    if (_ocupado || _frenaSinModoJefe()) return;
    final actual = _plano;
    final tieneArmado = actual?.armadoONull != null;
    final eleccion = await mostrarElegirPlano(
      context: context,
      mesasNecesarias: PlanoDeLaFiesta.mesasQueNecesita(_alumnos),
      medidas: actual?.config.medidas ?? const MedidasPlano(),
      actual: actual,
      ocupantes: PlanoDeLaFiesta.ocupantes(_alumnos, _repartos),
      armadoTrabado: tieneArmado && _hayFamiliasConMesa
          ? 'Ya hay familias con mesa: para cambiar el armado hay que deshacer '
              'el sorteo. El estilo se cambia siempre.'
          : null,
      rearmar: rearmar,
      predios: _predios,
      accionesPredios: AccionesPredios(
        onRenombrar: _renombrarPredio,
        onBorrar: _borrarPredio,
      ),
    );
    if (eleccion == null || !mounted) return;
    await _guardar(eleccion);
  }

  Future<void> _guardar(EleccionPlano eleccion) async {
    if (_frenaSinModoJefe()) return;
    setState(() => _ocupado = true);
    try {
      final planos = ref.read(planosEventoRepositoryProvider);
      final subida = ref.read(subidaInmediataProvider);
      final quien = quienOpera(ref);
      final desde = DateTime.now().toUtc();
      // Antes de escribir, lo que diga la nube: sube la fila entera, y con la
      // de esta PC se pisaría lo que la otra acaba de cambiar.
      final lectura = await _leerPlano(nube: true);
      if (!lectura.deLaNube && !await _seguirSinLaNube()) return;
      final resultado = aplicarEleccionAlPlano(
        eventoId: widget.evento.id,
        fresco: lectura.plano,
        armado: eleccion.armado,
        estilo: eleccion.estilo,
        modo: eleccion.modo,
        hayFamiliasConMesa: _hayFamiliasConMesa,
        hechoPor: quien,
        ahora: DateTime.now().toUtc(),
        playon: eleccion.playon,
      );
      final nuevo = resultado.plano;
      // El diálogo ya no dejaba cambiar el armado si acá se veía el plano. Si
      // se conservó sin que se viera, es que lo armó la otra PC.
      final aviso = resultado.conservoArmado && _plano?.armadoONull == null
          ? 'La otra PC ya había armado el plano: se conservó su armado.'
          : null;
      await planos.guardar(nuevo);
      await _cargar();
      final subio = await subida.subir(
        tabla: 'planos_evento',
        registroId: nuevo.id,
        desde: desde,
      );
      _decir(
        '${aviso ?? 'Plano guardado.'}'
        '${subio ? '' : ' Quedó en esta PC; sube cuando vuelva la conexión.'}',
      );
    } catch (e) {
      _decir(
        'No se pudo guardar el plano. Tocá Actualizar para ver cómo quedó y '
        'probá de nuevo.',
        error: e,
      );
    } finally {
      _terminar();
    }
  }

  // ── Los predios con nombre (6.1.0) ──────────────────────────────────────

  /// Los predios: con [nube], primero los de la nube (por si la otra PC
  /// guardó o renombró uno hace un momento) y, si no se pudo, los de esta PC.
  /// Si no se pueden leer, ninguno: el plano de la fiesta anda igual.
  Future<({List<Predio> predios, bool deLaNube})> _leerPredios({
    required bool nube,
  }) async {
    final prediosRepo = ref.read(prediosRepositoryProvider);
    if (nube && _hayConexion) {
      try {
        return (predios: await prediosRepo.traerDeLaNube(), deLaNube: true);
      } catch (_) {
        // Sin red, o la tabla todavía no existe en la nube: manda esta PC.
      }
    }
    try {
      return (predios: await prediosRepo.todos(), deLaNube: false);
    } catch (e) {
      debugPrint('⚠️ Plano: no se pudieron leer los predios ($e)');
      return (predios: const <Predio>[], deLaNube: false);
    }
  }

  /// GUARDAR COMO PREDIO…: el espacio que se ve en Acomodar, con nombre, para
  /// arrancar otra fiesta desde ahí. Lo de esta fiesta no cambia: ni lo
  /// guarda ni lo descarta.
  ///
  /// Sin la nube se guarda igual en esta PC: los predios los cambia solo el
  /// jefe, y lo guardado sube cuando vuelve la conexión.
  Future<void> _guardarComoPredio(ArmadoSalon base, ArmadoSalon actual) async {
    final plano = _plano;
    if (_ocupado || plano == null || _frenaSinModoJefe()) return;
    final problemaDelSalon = PrediosDelSalon.problemaDelSalon(actual);
    if (problemaDelSalon != null) {
      await _avisar('No se puede', problemaDelSalon);
      return;
    }
    // Si el salón salió de un predio, se sugiere el mismo: lo común es
    // corregirlo y guardarlo de nuevo.
    final origen = ArmarAMedida.idDePredio(actual);
    final vistos = _predios;
    final sugerido =
        vistos.where((p) => p.id == origen).map((p) => p.nombre).firstOrNull;
    final nombre = await pedirNombreDePredio(
      context: context,
      guardados: vistos,
      sugerido: sugerido ?? '',
    );
    if (nombre == null || !mounted) return;

    setState(() => _ocupado = true);
    try {
      final prediosRepo = ref.read(prediosRepositoryProvider);
      final subida = ref.read(subidaInmediataProvider);
      final quien = quienOpera(ref);
      final desde = DateTime.now().toUtc();
      final frescos = (await _leerPredios(nube: true)).predios;
      // Lo que se avisó en la ventana (nuevo, o cuál se reemplaza) tiene que
      // seguir siendo cierto con lo que dice la nube.
      final seVio = PrediosDelSalon.conElNombre(nombre, vistos)?.id;
      final hay = PrediosDelSalon.conElNombre(nombre, frescos)?.id;
      if (seVio != hay) {
        if (mounted) setState(() => _predios = frescos);
        await _avisar(
          'Los predios cambiaron recién',
          'La otra PC guardó, renombró o borró un predio "$nombre" mientras '
              'escribías. No se guardó nada: probá de nuevo.',
        );
        return;
      }
      final playon = EditarArmado.conMedidasDelPlayon(
        plano.config,
        base: base,
        nuevo: actual,
      ).medidas.playon;
      final r = PrediosDelSalon.guardarComo(
        nombre: nombre,
        armado: actual,
        playon: playon,
        guardados: frescos,
        hechoPor: quien,
        ahora: DateTime.now().toUtc(),
      );
      final predio = r.predio;
      if (predio == null) {
        await _avisar('No se puede', r.problema ?? 'No se puede.');
        return;
      }
      await prediosRepo.guardar(predio);
      final despues = (await _leerPredios(nube: false)).predios;
      if (mounted) setState(() => _predios = despues);
      final subio = await subida.subir(
        tabla: 'predios',
        registroId: predio.id,
        desde: desde,
      );
      final sinGuardar =
          EditarArmado.firma(base) != EditarArmado.firma(actual);
      _decir(
        '${r.reemplaza != null ? 'Predio "${predio.nombre}" reemplazado: las '
            'fiestas que lo usaron no cambian.' : 'Predio "${predio.nombre}" '
            'guardado: ya se puede elegir en Estilo y armado de otra fiesta.'}'
        '${sinGuardar ? ' El salón de esta fiesta sigue sin guardar.' : ''}'
        '${subio ? '' : ' Quedó en esta PC; sube cuando vuelva la conexión.'}',
      );
    } catch (e) {
      _decir('No se pudo guardar el predio. Probá de nuevo.', error: e);
    } finally {
      _terminar();
    }
  }

  /// Renombrar o borrar un predio, desde el menú ⋯ de su tarjeta en Estilo y
  /// armado: relee los predios de la nube, hace la cuenta sobre el que hay de
  /// verdad y guarda. Contesta la lista como quedó y qué pasó, que el diálogo
  /// muestra debajo de las tarjetas.
  Future<CambioDePredios> _cambiarPredio(
    Predio visto, {
    required ({Predio? predio, String? problema}) Function(
      Predio fresco,
      List<Predio> frescos,
      String? quien,
      DateTime ahora,
    ) calcular,
    required String Function(Predio predio) hecho,
  }) async {
    if (_frenaSinModoJefe()) {
      return (predios: _predios, texto: '$kSoloEnModoJefe: los predios los '
          'cambia el jefe.');
    }
    try {
      final prediosRepo = ref.read(prediosRepositoryProvider);
      final subida = ref.read(subidaInmediataProvider);
      final quien = quienOpera(ref);
      final desde = DateTime.now().toUtc();
      final frescos = (await _leerPredios(nube: true)).predios;
      final fresco = frescos.where((p) => p.id == visto.id).firstOrNull;
      if (fresco == null) {
        if (mounted) setState(() => _predios = frescos);
        return (
          predios: frescos,
          texto: 'El predio "${visto.nombre}" ya no está: lo borraron desde '
              'otra PC.',
        );
      }
      final r = calcular(fresco, frescos, quien, DateTime.now().toUtc());
      final predio = r.predio;
      if (predio == null) {
        return (predios: frescos, texto: r.problema ?? 'No se puede.');
      }
      await prediosRepo.guardar(predio);
      final despues = (await _leerPredios(nube: false)).predios;
      if (mounted) setState(() => _predios = despues);
      final subio = await subida.subir(
        tabla: 'predios',
        registroId: predio.id,
        desde: desde,
      );
      return (
        predios: despues,
        texto: '${hecho(predio)}'
            '${subio ? '' : ' Quedó en esta PC; sube cuando vuelva la conexión.'}',
      );
    } catch (e) {
      debugPrint('⚠️ Plano: no se pudo cambiar el predio ($e)');
      return (
        predios: _predios,
        texto: 'No se pudo guardar el cambio del predio. Probá de nuevo.',
      );
    }
  }

  Future<CambioDePredios> _renombrarPredio(Predio predio, String nombre) =>
      _cambiarPredio(
        predio,
        calcular: (fresco, frescos, quien, ahora) => PrediosDelSalon.renombrar(
          fresco,
          nombre,
          guardados: frescos,
          hechoPor: quien,
          ahora: ahora,
        ),
        hecho: (p) => 'Predio renombrado: ahora es "${p.nombre}". Las fiestas '
            'que lo usaron no cambian.',
      );

  Future<CambioDePredios> _borrarPredio(Predio predio) => _cambiarPredio(
        predio,
        calcular: (fresco, _, quien, ahora) => (
          predio: PrediosDelSalon.borrar(fresco, hechoPor: quien, ahora: ahora),
          problema: null,
        ),
        hecho: (p) => 'Predio "${p.nombre}" borrado: ya no aparece acá. Las '
            'fiestas que lo usaron siguen con su copia.',
      );

  // ── Personalizar: fijar y dejar libres ──────────────────────────────────

  /// La última lectura de [_cambiarConfig] vino de la nube. Sin ella no se
  /// ordenan los números del salón: esta PC no puede saber si la otra sorteó.
  bool _leidoDeLaNube = true;

  /// Cambia lo configurado del plano (fijar, dejar libre): relee el plano de
  /// la nube y las familias, vuelve a hacer la cuenta sobre eso y recién ahí
  /// guarda.
  Future<void> _cambiarConfig(
    CambioDeConfig Function(PlanoEvento plano, List<ContratoAlumno> alumnos)
        calcular, {
    required String Function(CambioDeConfig cambio) hecho,
  }) async {
    if (_ocupado || _frenaSinModoJefe()) return;
    setState(() => _ocupado = true);
    try {
      final contratos = ref.read(contratosRepositoryProvider);
      final planos = ref.read(planosEventoRepositoryProvider);
      final subida = ref.read(subidaInmediataProvider);
      final quien = quienOpera(ref);
      final eventoId = widget.evento.id;
      final desde = DateTime.now().toUtc();
      // Si la otra PC sorteó o movió mesas y todavía no bajaron, fijar o dejar
      // libre sobre lo que se ve acá puede caer en una mesa que ya se dio.
      final distintos = await contratos.mesasDeOtraPcSinBajar(eventoId);
      if (distintos != null && distintos > 0) {
        await _avisar('Todavía no', _textoOtraPc(distintos));
        return;
      }
      final lectura = await _leerPlano(nube: distintos != null);
      if (!lectura.deLaNube && !await _seguirSinLaNube()) return;
      final fresco = lectura.plano;
      if (fresco == null || fresco.armadoONull == null) {
        await _avisar(
          'No se puede',
          'El plano de la fiesta ya no se puede leer. Tocá Actualizar y probá '
              'de nuevo.',
        );
        await _cargar();
        return;
      }
      final alumnos = await contratos.getByEvento(eventoId);
      _leidoDeLaNube = lectura.deLaNube;
      final cambio = calcular(fresco, alumnos);
      final config = cambio.config;
      if (config == null) {
        await _avisar('No se puede', cambio.problema ?? 'No se puede.');
        await _cargar();
        return;
      }
      final nuevo = fresco.copyWith(
        config: config,
        armado: cambio.armado,
        hechoPor: quien,
        ahora: DateTime.now().toUtc(),
      );
      await planos.guardar(nuevo);
      await _cargar();
      final subio = await subida.subir(
        tabla: 'planos_evento',
        registroId: nuevo.id,
        desde: desde,
      );
      _decir(
        '${hecho(cambio)}'
        '${subio ? '' : ' Quedó en esta PC; sube cuando vuelva la conexión.'}',
      );
    } catch (e) {
      _decir(
        'No se pudo guardar. Tocá Actualizar para ver cómo quedó y probá de '
        'nuevo.',
        error: e,
      );
    } finally {
      _terminar();
    }
  }

  void _verElOrden() {
    final orden = _plano?.config.frente;
    if (orden == null || orden.lugares.isEmpty) return;
    mostrarElOrden(context, orden: orden, alumnos: _alumnos);
  }

  CambioDeConfig _calcularFijar(
    PlanoEvento plano,
    List<ContratoAlumno> alumnos,
    String alumnoId,
    int desdeMesa,
    String motivo,
    String? por,
  ) =>
      CambiosDeMesa.fijar(
        armado: plano.armado,
        config: plano.config,
        alumnos: alumnos,
        alumnoId: alumnoId,
        desdeMesa: desdeMesa,
        motivo: motivo,
        por: por,
        ahora: DateTime.now().toUtc(),
      );

  String _hechoFijar(CambioDeConfig c, String alumnoId) =>
      '${c.mesas.length == 1 ? 'Quedó fijada' : 'Quedaron fijadas'} '
      '${CambiosDeMesa.textoMesas(c.mesas)} para ${_apellidoDe(alumnoId)}.';

  /// Una familia sin mesa eligió, en el plano, dónde empiezan sus mesas.
  Future<void> _fijar(String alumnoId, int desdeMesa) async {
    final plano = _plano;
    if (_ocupado || plano == null || plano.armadoONull == null) return;
    final quien = quienOpera(ref);
    // Antes de pedir el motivo, que se pueda: si no, se dice por qué.
    final previa =
        _calcularFijar(plano, _alumnos, alumnoId, desdeMesa, '-', quien);
    if (!previa.sePuede) {
      await _avisar('No se puede fijar ahí', previa.problema!);
      return;
    }
    final motivo = await confirmarCambioDeMesa(
      context: context,
      titulo: 'Fijar ${CambiosDeMesa.textoMesas(previa.mesas)} para '
          '${_apellidoDe(alumnoId)}',
      renglones: const ['El sorteo le va a dar esas mesas.'],
      sugerencias: motivosParaFijar,
      textoConfirmar: 'FIJAR',
    );
    if (motivo == null || !mounted) return;
    await _cambiarConfig(
      (p, alumnos) =>
          _calcularFijar(p, alumnos, alumnoId, desdeMesa, motivo, quien),
      hecho: (c) => _hechoFijar(c, alumnoId),
    );
  }

  /// Desde una mesa vacía: falta elegir para qué familia.
  Future<void> _fijarEnMesa(int mesa) async {
    final plano = _plano;
    if (_ocupado || plano == null || plano.armadoONull == null) return;
    final quien = quienOpera(ref);
    final eleccion = await elegirFamiliaParaFijar(
      context: context,
      mesa: mesa,
      candidatos: [
        for (final a in _alumnos)
          if (!a.esBajaTemporal && (a.numeroMesa ?? '').trim().isEmpty) a,
      ],
      resultadoDe: (id) {
        final r = _calcularFijar(plano, _alumnos, id, mesa, '-', quien);
        return (mesas: r.mesas, problema: r.problema);
      },
    );
    if (eleccion == null || !mounted) return;
    await _cambiarConfig(
      (p, alumnos) => _calcularFijar(
        p,
        alumnos,
        eleccion.alumnoId,
        mesa,
        eleccion.motivo,
        quien,
      ),
      hecho: (c) => _hechoFijar(c, eleccion.alumnoId),
    );
  }

  /// Quitar una fijada pierde su motivo y deja la mesa para cualquiera: se
  /// confirma, diciendo qué se pierde.
  Future<void> _quitarFijadas(String alumnoId) async {
    final plano = _plano;
    if (_ocupado || plano == null) return;
    final mesas = plano.config.fijadasPorAlumno[alumnoId] ?? const <int>[];
    if (mesas.isEmpty) return;
    final motivo = plano.config.fijadas[mesas.first]?.motivo?.trim() ?? '';
    final quien = _apellidoDe(alumnoId);
    final ok = await confirmarCambioDeMesa(
      context: context,
      titulo: 'Quitarle a $quien sus mesas fijadas',
      renglones: [
        '${mesas.length == 1 ? 'Era' : 'Eran'} '
            '${CambiosDeMesa.textoMesas(mesas)}'
            '${motivo.isEmpty ? '' : ' ($motivo)'}.',
        'El sorteo se las puede dar a otra familia.',
      ],
      pedirMotivo: false,
      textoConfirmar: 'QUITAR',
    );
    if (ok == null || !mounted) return;
    await _cambiarConfig(
      (p, _) => CambiosDeMesa.quitarFijadas(p.config, alumnoId),
      hecho: (_) => 'Se quitaron las mesas fijadas de $quien.',
    );
  }

  Future<void> _quitarFijadaDeMesa(int mesa) => _cambiarConfig(
        (p, _) => CambiosDeMesa.quitarFijadaDeMesa(p.config, mesa),
        hecho: (_) => 'Se quitó la fijada de la mesa $mesa.',
      );

  Future<void> _dejarLibre(int mesa) async {
    final plano = _plano;
    if (_ocupado || plano == null || plano.armadoONull == null) return;
    final quien = quienOpera(ref);
    CambioDeConfig calcular(
      PlanoEvento p,
      List<ContratoAlumno> alumnos,
      String? motivo,
    ) =>
        CambiosDeMesa.dejarLibre(
          armado: p.armado,
          config: p.config,
          alumnos: alumnos,
          mesa: mesa,
          motivo: motivo,
          por: quien,
          ahora: DateTime.now().toUtc(),
        );

    final previa = calcular(plano, _alumnos, null);
    if (!previa.sePuede) {
      await _avisar('No se puede dejar libre', previa.problema!);
      return;
    }
    // Porque no se usa, o porque es para alguien que no es alumno (los
    // profes), con quiénes se sientan (`ReservaDeMesa`, 6.5.0).
    final motivo = await pedirReservaDeMesa(context: context, mesa: mesa);
    if (motivo == null || !mounted) return;
    final reserva = ReservaDeMesa.deMotivo(motivo);
    await _cambiarConfig(
      (p, alumnos) => calcular(p, alumnos, motivo),
      hecho: (_) => reserva == null
          ? 'La mesa $mesa quedó libre.'
          : 'La mesa $mesa quedó reservada para ${reserva.para}.',
    );
  }

  /// Cambia para quién es una mesa libre y quiénes se sientan, o por qué no se
  /// usa. Sigue libre.
  Future<void> _editarLibre(int mesa) async {
    final plano = _plano;
    if (_ocupado || plano == null || plano.armadoONull == null) return;
    final actual = plano.config.libres[mesa];
    if (actual == null) return;
    final quien = quienOpera(ref);
    final motivo = await pedirReservaDeMesa(
      context: context,
      mesa: mesa,
      motivoActual: actual.motivo,
      yaEstaLibre: true,
    );
    if (motivo == null || !mounted) return;
    final reserva = ReservaDeMesa.deMotivo(motivo);
    await _cambiarConfig(
      (p, _) => CambiosDeMesa.cambiarMotivoDeLibre(
        config: p.config,
        mesa: mesa,
        motivo: motivo,
        por: quien,
        ahora: DateTime.now().toUtc(),
      ),
      hecho: (_) => reserva == null
          ? 'La mesa $mesa sigue libre.'
          : 'La mesa $mesa quedó reservada para ${reserva.para}.',
    );
  }

  Future<void> _volverAUsar(int mesa) => _cambiarConfig(
        (p, _) => CambiosDeMesa.volverAUsar(p.config, mesa),
        hecho: (_) => 'La mesa $mesa vuelve a entrar en el sorteo.',
      );

  // ── Personalizar: medidas ───────────────────────────────────────────────

  /// Las medidas del playón y de las mesas. En un salón armado a medida, con
  /// otro playón se redibuja el borde del hormigón; las mesas no se mueven.
  /// Si la otra PC las cambió mientras se corregían, no se guarda nada.
  Future<void> _guardarMedidas(MedidasPlano medidas, MedidasPlano vistas) =>
      _cambiarConfig(
        (p, _) => ArmarAMedida.medidasParaGuardar(
          armado: p.armado,
          config: p.config,
          vistas: vistas,
          nuevas: medidas,
        ),
        hecho: (c) => c.armado == null
            ? 'Medidas guardadas.'
            : 'Medidas guardadas. Se redibujó el borde del hormigón.',
      );

  // ── Personalizar: acomodar el salón ─────────────────────────────────────

  /// El salón acomodado a mano. Antes de escribir se relee la nube y las
  /// familias: si la otra PC cambió el salón mientras tanto, o una mesa que se
  /// sacó ya tiene familia o quedó fijada, o las familias ya no tienen las
  /// mesas que se veían al acomodar ([enUso]), no se guarda nada y se dice.
  /// [rehecho]: el salón salió de ACOMODAR LAS MESAS o VACIAR EL SALÓN (6.1.0):
  /// se guarda sin las fijadas ni las libres, que cambiaron de lugar.
  Future<void> _guardarSalon(
    ArmadoSalon base,
    ArmadoSalon nuevo,
    Map<int, String> enUso,
    bool rehecho,
    double? lugarBarraM,
    FinNumeracion fin,
    DateTime? finEl,
  ) {
    final fijadasOLibres = (_plano?.config.fijadas.length ?? 0) +
        (_plano?.config.libres.length ?? 0);
    return _cambiarConfig(
      (p, alumnos) => EditarArmado.paraGuardar(
        base: base,
        nuevo: nuevo,
        fresco: p.armado,
        config: p.config,
        alumnos: alumnos,
        enUsoVisto: enUso,
        rehecho: rehecho,
        leidoDeLaNube: _leidoDeLaNube,
        lugarBarraM: lugarBarraM,
        fin: fin,
        finEl: finEl,
      ),
      // Con la escuela ya sorteada, las mesas que se suman son para quien
      // todavía no tiene: se dice cómo sigue.
      hecho: (c) {
        if (_hayFamiliasConMesa &&
            (c.armado?.mesas.length ?? 0) > base.mesas.length) {
          return 'El salón quedó guardado. Para darle mesa a quien todavía no '
              'tiene, tocá SORTEO en la fiesta: los que ya tienen no se '
              'mueven.';
        }
        final guardado = c.armado;
        final ordenado =
            guardado != null && EditarArmado.seRenumero(nuevo, guardado);
        final texto = ordenado
            ? 'El salón quedó guardado, con los números en orden.'
            : 'El salón quedó guardado.';
        final sinFijadas = rehecho && fijadasOLibres > 0
            ? ' Sin las mesas fijadas ni las libres.'
            : '';
        final falta = !_leidoDeLaNube &&
                !_hayFamiliasConMesa &&
                !ordenado &&
                EditarArmado.conBordeDelPlayon(nuevo) &&
                ArmarAMedida.ordenarNumeros(nuevo, fin: fin).cambio.isNotEmpty
            ? ' Los números se ordenan la próxima vez que lo guardes con '
                'internet.'
            : '';
        return '$texto$sinFijadas$falta';
      },
    );
  }

  // ── Personalizar: colores y textos ──────────────────────────────────────

  /// El color de cada división, el título y los textos de los sectores. Los
  /// textos van en el armado: si la otra PC acomodó el salón mientras tanto y
  /// un sector ya no está como se veía, o cambió los colores o el título, no
  /// se guarda nada.
  Future<void> _guardarColoresYTextos(
    ColoresYTextos cambio,
    ConfigPlano visto,
  ) =>
      _cambiarConfig(
        (p, _) => cambio.aplicar(p.armado, p.config, visto: visto),
        hecho: (_) => 'Colores y textos guardados.',
      );

  // ── Personalizar: cambiar y mover familias ──────────────────────────────

  /// Cambia los números de mesa de una o dos familias y deja el renglón con el
  /// motivo, todo junto.
  ///
  /// [calcular] se llama dos veces: con lo que se ve, para mostrar cómo queda
  /// antes de confirmar; y después de releer la nube y la base, para guardar
  /// sobre lo que hay de verdad. **Si la segunda cuenta no da lo mismo que se
  /// mostró, no se guarda**: se avisa y se vuelve a mostrar.
  Future<void> _cambiarMesas(
    CambioDeMesas Function(
      PlanoEvento plano,
      List<ContratoAlumno> alumnos,
      List<MovimientoMesas> movimientos,
    ) calcular, {
    required String titulo,
    String? motivoFijo,
    String textoConfirmar = 'CONFIRMAR',

    /// Sin poder mirar la nube no se pregunta "¿seguir igual?": se frena, y
    /// se dice esto.
    String? sinInternetNoSeHace,

    /// Corre después de confirmar y antes de releer las familias: baja de la
    /// nube lo que el cambio necesita mirar. Devuelve por qué no se puede
    /// seguir, o null.
    Future<String?> Function()? antesDeLeer,

    /// Corre con las mesas ya guardadas y antes de subir: lo que el cambio
    /// arrastra fuera del salón. Devuelve lo que hay que decir, y si falló.
    Future<({String texto, bool fallo})> Function()? despues,

    /// Ofrecer DESHACER en el aviso de lo hecho. LIBERAR (6.9.13) no lo
    /// ofrece: esas mesas no vuelven solas.
    bool conDeshacer = true,
  }) async {
    final plano = _plano;
    if (!mounted || _ocupado || plano == null || plano.armadoONull == null) {
      return;
    }
    if (_frenaSinModoJefe()) return;
    final previa = calcular(plano, _alumnos, _movimientos);
    if (!previa.sePuede) {
      await _avisar('No se puede', previa.problema!);
      return;
    }
    final escrito = await confirmarCambioDeMesa(
      context: context,
      titulo: titulo,
      renglones: previa.renglones(_apellidoDe),
      avisos: previa.avisos,
      pedirMotivo: motivoFijo == null,
      sugerencias: motivosParaCambiar,
      hayQueAvisarALaFamilia: previa.hayQueAvisarALaFamilia,
      textoConfirmar: textoConfirmar,
    );
    if (escrito == null || !mounted) return;

    setState(() => _ocupado = true);
    try {
      final contratos = ref.read(contratosRepositoryProvider);
      final movimientosRepo = ref.read(mesasMovimientosRepositoryProvider);
      final subida = ref.read(subidaInmediataProvider);
      final quien = quienOpera(ref);
      final eventoId = widget.evento.id;
      final desde = DateTime.now().toUtc();
      // Si la otra PC cambió mesas y todavía no bajaron, escribir encima sería
      // darle a dos familias la misma mesa.
      final distintos = await contratos.mesasDeOtraPcSinBajar(eventoId);
      if (distintos != null && distintos > 0) {
        await _avisar('Todavía no', _textoOtraPc(distintos));
        return;
      }
      if (distintos == null && sinInternetNoSeHace != null) {
        await _avisar('Sin conexión', sinInternetNoSeHace);
        return;
      }
      if (distintos == null &&
          !await _preguntar(
            'Sin conexión',
            'No se puede verificar si la otra PC cambió mesas o el plano de '
                'esta fiesta. Seguí solo si las mesas se tocan únicamente '
                'desde esta PC.',
          )) {
        return;
      }
      final lectura = await _leerPlano(nube: distintos != null);
      // Había conexión para las mesas pero el plano no se pudo leer.
      if (!lectura.deLaNube && sinInternetNoSeHace != null) {
        await _avisar('Sin conexión', sinInternetNoSeHace);
        return;
      }
      if (distintos != null &&
          !lectura.deLaNube &&
          !await _seguirSinLaNube()) {
        return;
      }
      final fresco = lectura.plano;
      if (fresco == null || fresco.armadoONull == null) {
        await _avisar(
          'No se puede',
          'El plano de la fiesta ya no se puede leer. Tocá Actualizar y probá '
              'de nuevo.',
        );
        return;
      }
      final noSigue = await antesDeLeer?.call();
      if (noSigue != null) {
        await _avisar('No se puede', noSigue);
        return;
      }
      final alumnos = await contratos.getByEvento(eventoId);
      final movimientos = await movimientosRepo.delEvento(eventoId);
      final cambio = calcular(fresco, alumnos, movimientos);
      if (!cambio.sePuede) {
        await _avisar('Ya no se puede', cambio.problema!);
        await _cargar();
        return;
      }
      if (!cambio.esElMismoQue(previa)) {
        await _avisar(
          'Las mesas cambiaron recién',
          'Las mesas de estas familias cambiaron en la otra PC mientras '
              'confirmabas. No se guardó nada: mirá cómo quedaron y hacé el '
              'cambio de nuevo.',
        );
        await _cargar();
        return;
      }
      final ahora = DateTime.now().toUtc();
      final renglon = cambio.movimiento(
        id: UuidUtils.generate(),
        eventoId: eventoId,
        motivo: motivoFijo ?? escrito,
        hechoPor: quien,
        ahora: ahora,
      );
      final config = cambio.config;
      final planoNuevo = config == null
          ? null
          : fresco.copyWith(config: config, hechoPor: quien, ahora: ahora);
      // Los números, el renglón y el plano, en una sola transacción.
      await contratos.asignarNumerosMesa(
        cambio.despues,
        movimiento: renglon,
        plano: planoNuevo,
      );
      // La puerta sigue al salón: Recepción y el tótem pasan a decir la mesa
      // nueva. Antes de subir, para que viaje junto.
      final puerta = await ref.read(puertaAlDiaProvider).trasElSalon(eventoId);
      // Antes de subir, para que viaje todo junto.
      final luego = await despues?.call();
      await _cargar();
      final subio = await subida.subir(
            tabla: 'mesas_movimientos',
            registroId: renglon.id,
            desde: desde,
          ) &&
          !await subida.queda({
            'contratos_alumnos': cambio.despues.keys,
            if (planoNuevo != null) 'planos_evento': [planoNuevo.id],
          });
      // Lo que arrastró fuera del salón no vuelve con DESHACER: no se ofrece.
      final ofrecerDeshacer = conDeshacer &&
          cambio.tipo != TipoMovimientoMesas.deshacer &&
          luego == null;
      _decir(
        '${cambio.textoHecho((id) => _apellidoDe(id, alumnos))}'
        '${luego == null ? '' : ' ${luego.texto}'}'
        '${puerta.fallo ? ' ${puerta.renglon}.' : ''}'
        '${subio ? '' : ' Quedó en esta PC; sube cuando vuelva la conexión.'}',
        accion: ofrecerDeshacer ? 'DESHACER' : null,
        onAccion: ofrecerDeshacer
            ? () {
                if (mounted) _deshacer(renglon);
              }
            : null,
        error: luego != null && luego.fallo ? luego.texto : null,
      );
    } catch (e) {
      _decir(
        'No se pudo guardar el cambio. Tocá Actualizar para ver cómo quedó y '
        'probá de nuevo.',
        error: e,
      );
    } finally {
      _terminar();
    }
  }

  Future<void> _cambiar(String alumnoId, String otroId) => _cambiarMesas(
        (plano, alumnos, _) => CambiosDeMesa.intercambiar(
          armado: plano.armado,
          config: plano.config,
          alumnos: alumnos,
          alumnoId: alumnoId,
          otroId: otroId,
          yaRetiraron: _yaRetiraron,
        ),
        titulo: '${_apellidoDe(alumnoId)} y ${_apellidoDe(otroId)} cambian '
            'de lugar',
        textoConfirmar: 'CAMBIAR',
      );

  Future<void> _mover(String alumnoId, int desdeMesa) => _cambiarMesas(
        (plano, alumnos, _) => CambiosDeMesa.mover(
          armado: plano.armado,
          config: plano.config,
          alumnos: alumnos,
          alumnoId: alumnoId,
          desdeMesa: desdeMesa,
          yaRetiraron: _yaRetiraron,
        ),
        titulo: '${_apellidoDe(alumnoId)} pasa a otras mesas',
        textoConfirmar: 'MOVER',
      );

  /// Una sola mesa de la familia pasa a una vacía (11-nov-2026): las otras
  /// quedan donde están. Va por [_cambiarMesas], como todo cambio de mesas.
  Future<void> _moverUna(String alumnoId, int mesa, int aMesa) => _cambiarMesas(
        (plano, alumnos, _) => CambiosDeMesa.moverUna(
          armado: plano.armado,
          config: plano.config,
          alumnos: alumnos,
          alumnoId: alumnoId,
          mesa: mesa,
          aMesa: aMesa,
          yaRetiraron: _yaRetiraron,
        ),
        titulo: '${_apellidoDe(alumnoId)}: la $mesa pasa a la $aMesa',
        textoConfirmar: 'MOVER',
      );

  /// Una mesa de una familia se cambia por la de otra: cada una conserva las
  /// demás.
  Future<void> _cambiarUna(String alumnoId, int mesa, int otraMesa) {
    final otro = CambiosDeMesa.duenios(_alumnos)[otraMesa];
    return _cambiarMesas(
      (plano, alumnos, _) => CambiosDeMesa.intercambiarUna(
        armado: plano.armado,
        config: plano.config,
        alumnos: alumnos,
        alumnoId: alumnoId,
        mesa: mesa,
        otraMesa: otraMesa,
        yaRetiraron: _yaRetiraron,
      ),
      titulo: otro == null
          ? '${_apellidoDe(alumnoId)} cambia la $mesa por la $otraMesa'
          : '${_apellidoDe(alumnoId)} y ${CambiosDeMesa.apellido(otro)} '
              'cambian la $mesa por la $otraMesa',
      textoConfirmar: 'CAMBIAR',
    );
  }

  /// Vuelve atrás un cambio. El renglón nuevo guarda como motivo el del
  /// cambio que se deshace: el Historial lo muestra como "El cambio era por…".
  Future<void> _deshacer(MovimientoMesas movimiento) => _cambiarMesas(
        (plano, alumnos, movimientos) => CambiosDeMesa.deshacer(
          movimiento: movimiento,
          movimientos: movimientos,
          alumnos: alumnos,
          config: plano.config,
          yaRetiraron: _yaRetiraron,
        ),
        titulo: 'Deshacer el cambio',
        motivoFijo: movimiento.motivo,
        textoConfirmar: 'DESHACER',
      );

  // ── La mesa adicional "a confirmar" (6.9.2) ─────────────────────────────

  /// COBRAR: el plano se cierra y le dice a la fiesta a quién cobrarle. El
  /// cobro es el de siempre, y lo abre ella.
  Future<void> _cobrarAConfirmar(String alumnoId) async {
    if (!mounted || _ocupado || _frenaSinModoJefe()) return;
    final navegador = Navigator.of(context);
    if (_pendiente.sinGuardar != null && !await _salirSinGuardar()) return;
    if (mounted) navegador.pop(CobrarDesdeElPlano(alumnoId));
  }

  /// ANULAR una adicional sin nada pagado: la familia deja esa mesa, que
  /// queda vacía, y la adicional se baja de su contrato.
  ///
  /// Son dos pasos, en este orden: primero la mesa, por [_cambiarMesas] (con
  /// su renglón en el Historial); después el contrato, por el camino de Editar
  /// alumno. Si lo segundo falla, la mesa ya quedó vacía y se dice qué falta.
  ///
  /// **Solo con internet**: antes de guardar se bajan las fichas y los pagos,
  /// y se vuelve a mirar que esa mesa siga sin pagos. Sin poder mirarlo, no se
  /// anula.
  Future<void> _anularAConfirmar(String alumnoId, int mesa) async {
    if (!mounted || _ocupado || _frenaSinModoJefe()) return;
    const sinInternet =
        'Para anular una mesa hace falta internet: antes hay que mirar en '
        'la nube que nadie la haya pagado recién. Probá de nuevo cuando '
        'vuelva.';
    final contratos = ref.read(contratosRepositoryProvider);
    final motor = ref.read(syncEngineProvider);
    final lista = ref.read(contratosMutationTickProvider.notifier);
    // Los pagos de esa familia: al mostrar, los que se ven; al guardar, los
    // recién bajados.
    var pagos = _pagos?[alumnoId];
    await _cambiarMesas(
      (plano, alumnos, _) {
        final cambio = CambiosDeMesa.soltarUna(
          config: plano.config,
          alumnos: alumnos,
          alumnoId: alumnoId,
          mesa: mesa,
          yaRetiraron: _yaRetiraron,
        );
        if (!cambio.sePuede) return cambio;
        final a = alumnos.firstWhere((a) => a.id == alumnoId);
        final x = AdicionalesDeLaFamilia.aConfirmar(a, pagos)
            .where((x) => x.mesa == mesa)
            .firstOrNull;
        if (x == null) {
          return CambioDeMesas.noSePuede(
            cambio.tipo,
            'La mesa $mesa ya no está a confirmar.',
          );
        }
        if (!x.sePuedeAnular) {
          return CambioDeMesas.noSePuede(
            cambio.tipo,
            textoNoSeAnula(x),
          );
        }
        // Si después no se va a poder bajar del contrato, la mesa no se
        // suelta.
        final baja = BajaDeAdicional.de(a);
        return baja.sePuede
            ? cambio
            : CambioDeMesas.noSePuede(cambio.tipo, baja.problema!);
      },
      titulo: 'Anular la mesa $mesa de ${_apellidoDe(alumnoId)}',
      motivoFijo: CambiosDeMesa.motivoAnulada,
      textoConfirmar: 'ANULAR',
      sinInternetNoSeHace: sinInternet,
      antesDeLeer: () async {
        if (!await motor.bajarParaLosLugares()) return sinInternet;
        pagos = (await pagosPorContrato(contratos, [alumnoId]))[alumnoId] ??
            const [];
        return null;
      },
      despues: () async {
        try {
          final fresco = await contratos.getContratoById(alumnoId);
          final baja = fresco == null ? null : BajaDeAdicional.de(fresco);
          final editado = baja?.editado;
          if (fresco == null || editado == null) {
            return (
              texto: 'Pero la mesa adicional sigue en su contrato: bajala '
                  'en Editar alumno.',
              fallo: true,
            );
          }
          await guardarEdicionDeAlumno(
            contratos,
            antes: fresco,
            editado: editado,
            // La mesa ya la soltó el plano: acá no se escribe ninguna.
            numeroMesaEscrito: fresco.numeroMesa ?? '',
            vistos: ref.read(lugaresVistosRepositoryProvider),
          );

          lista.bump();
          return (
            texto: 'La mesa adicional se bajó de su contrato.',
            fallo: false,
          );
        } catch (e) {
          debugPrint('⚠️ Plano: no se pudo bajar la adicional ($e)');
          return (
            texto: 'Pero no se pudo bajar la mesa adicional de su contrato: '
                'bajala en Editar alumno.',
            fallo: true,
          );
        }
      },
    );
  }

  // ── Una familia de baja (6.9.13) ────────────────────────────────────────

  /// LIBERAR SUS MESAS: una familia de baja deja todas sus mesas, que quedan
  /// vacías para el sorteo o para DAR MESA. Va por [_cambiarMesas] (su renglón
  /// en el Historial y la puerta al día), con el motivo fijo y **sin
  /// DESHACER**: si la familia vuelve, se le da mesa con DAR MESA.
  ///
  /// **Solo con internet**: antes de guardar se baja lo último de la otra PC.
  Future<void> _liberarDeBaja(String alumnoId) async {
    if (!mounted || _ocupado || _frenaSinModoJefe()) return;
    const sinInternet =
        'Para liberar sus mesas hace falta internet: antes hay que mirar en '
        'la nube que la otra PC no las haya tocado recién. Probá de nuevo '
        'cuando vuelva.';
    final motor = ref.read(syncEngineProvider);
    await _cambiarMesas(
      (plano, alumnos, _) => CambiosDeMesa.liberarDeBaja(
        config: plano.config,
        alumnos: alumnos,
        alumnoId: alumnoId,
      ),
      titulo: 'Liberar las mesas de ${_apellidoDe(alumnoId)}',
      motivoFijo: CambiosDeMesa.motivoBaja,
      textoConfirmar: 'LIBERAR',
      sinInternetNoSeHace: sinInternet,
      antesDeLeer: () async =>
          await motor.bajarParaLosLugares() ? null : sinInternet,
      conDeshacer: false,
    );
  }

  /// El plano en papel, con lo que la pantalla muestra en este momento. Lleva
  /// arriba quién sorteó y cuándo, como la planilla del sorteo.
  Future<void> _imprimir() async {
    final plano = _plano;
    final vista = _vista;
    if (_ocupado || plano == null || vista == null) return;
    final estilo = plano.estiloPlano ?? EstiloPlano.arquitecto;
    final lineaSorteo = RegistroSorteo.lineaParaPlanilla(
      RegistroSorteo.resumir(
        _registros,
        _alumnos,
        movimientos: _movimientos,
      ),
    );
    final como = await elegirComoImprimirPlano(
      context,
      hojas: vista.armado.hojas.length,
      hayFamilias: vista.familias.hayAlguna,
      // La hoja tal como va a salir, horizontal o vertical (3-dic-2026).
      vistaPrevia: ({required vertical, required familias}) =>
          PdfService.vistaDelPlano(
        widget.evento,
        vista,
        estilo: estilo,
        lineaSorteo: lineaSorteo,
        familias: familias,
        vertical: vertical,
      ),
    );
    if (como == null || !mounted) return;
    try {
      await PdfService.generarPlanoPdf(
        widget.evento,
        vista,
        estilo: estilo,
        lineaSorteo: lineaSorteo,
        blancoYNegro: como.blancoYNegro,
        familias: como.familias,
        vertical: como.vertical,
      );
    } catch (e) {
      _decir('No se pudo armar el plano para imprimir.', error: e);
    }
  }

  Future<void> _abrirHistorial() => mostrarHistorialSorteo(
        context: context,
        historial: HistorialSorteo.armar(
          registros: _registros,
          movimientos: _movimientos,
          config: _plano?.config ?? ConfigPlano.vacia,
          alumnos: _alumnos,
          yaRetiraron: _yaRetiraron,
        ),
        onDeshacer: ref.read(esRolJefeProvider) ? _deshacer : null,
        // El porqué de cada familia lo ve solo el jefe.
        onVerElPorque: ref.read(esRolJefeProvider) ? _verElOrden : null,
        soloJefe: !ref.read(esRolJefeProvider),
      );

  @override
  Widget build(BuildContext context) {
    final institucion = widget.evento.cliente?.nombreCompleto ?? 'Evento';
    // Mientras se guarda no se sale: lo confirmado tiene que terminar de
    // escribirse y de avisar cómo quedó.
    //
    // Con algo sin guardar en Personalizar tampoco se sale sin preguntar: la
    // flecha de volver se llevaba lo acomodado sin una palabra.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (salio, _) async {
        if (salio || _ocupado) return;
        final navegador = Navigator.of(context);
        final pendiente = _pendiente.sinGuardar;
        if (pendiente != null && !await _salirSinGuardar()) return;
        if (mounted) navegador.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Plano del salón'),
              Text(
                institucion,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Actualizar',
              onPressed: _ocupado ? null : () => _cargar(nube: true),
              icon: const Icon(Icons.refresh),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: _cargando
            ? const Center(child: CircularProgressIndicator())
            : _errorCarga != null
                ? Center(child: Text('No se pudo cargar: $_errorCarga'))
                : _cuerpo(),
      ),
    );
  }

  Widget _cuerpo() {
    final plano = _plano;
    final vista = _vista;
    // Lo que cambia el salón, solo en modo jefe: sin él la pantalla muestra,
    // imprime y abre el Historial, y lo demás queda apagado con el motivo.
    final esJefe = ref.watch(esRolJefeProvider);
    if (plano == null || vista == null) {
      return _SinPlano(
        ilegible: plano != null,
        soloJefe: !esJefe,
        onArmar: _ocupado || !esJefe ? null : _elegir,
      );
    }
    return PlanoEventoCuerpo(
      // Con otro armado se arranca de cero: hoja, zoom y selección. Va por la
      // clave del armado y no por su contenido: acomodar el salón o redibujar
      // el hormigón cambia el contenido, y no tiene que sacar a nadie de
      // Personalizar.
      key: ValueKey(plano.armadoClave),
      plano: vista,
      estilo: plano.estiloPlano ?? EstiloPlano.arquitecto,
      alumnos: _alumnos,
      repartos: _repartos,
      resaltarAlumnoId: widget.resaltarAlumnoId,
      ocupado: _ocupado,
      onEstiloYArmado: esJefe ? _elegir : null,
      onRearmar: esJefe ? () => _elegir(rearmar: true) : null,
      acciones: esJefe
          ? AccionesPlano(
              onFijarEnMesa: _fijarEnMesa,
              onFijar: _fijar,
              onQuitarFijadas: _quitarFijadas,
              onQuitarFijadaDeMesa: _quitarFijadaDeMesa,
              onDejarLibre: _dejarLibre,
              onEditarLibre: _editarLibre,
              onVolverAUsar: _volverAUsar,
              onCambiar: _cambiar,
              onMover: _mover,
              onMoverUna: _moverUna,
              onCambiarUna: _cambiarUna,
              onGuardarMedidas: _guardarMedidas,
              onGuardarColoresYTextos: _guardarColoresYTextos,
              onGuardarArmado: _guardarSalon,
              onGuardarComoPredio: _guardarComoPredio,
              onCobrarAConfirmar: _cobrarAConfirmar,
              onAnularAConfirmar: _anularAConfirmar,
              onLiberarDeBaja: _liberarDeBaja,
            )
          : null,
      onImprimir: _imprimir,
      onHistorial: _abrirHistorial,
      soloJefe: !esJefe,
      aviso: _aviso,
      pendiente: _pendiente,
      predios: _predios,
      numeracionRecordada: _numeracionRecordada,
    );
  }
}

/// La fiesta todavía no tiene plano (o el que tiene no se puede leer).
class _SinPlano extends StatelessWidget {
  final bool ilegible;

  /// Sin modo jefe: el botón queda apagado y el texto dice quién lo arma.
  final bool soloJefe;
  final VoidCallback? onArmar;

  const _SinPlano({
    required this.ilegible,
    required this.soloJefe,
    required this.onArmar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.table_restaurant_outlined,
                size: 56, color: tema.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              ilegible
                  ? 'El armado de esta fiesta no se puede leer'
                  : 'Esta fiesta todavía no tiene plano',
              style: tema.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              soloJefe
                  ? (ilegible
                      ? 'Hay que elegir el armado de nuevo. Lo hace el jefe: '
                          '${kSoloEnModoJefe.toLowerCase()}.'
                      : 'Lo arma el jefe: ${kSoloEnModoJefe.toLowerCase()}.')
                  : ilegible
                      ? 'Elegí el armado de nuevo. Lo demás del plano se '
                          'conserva.'
                      : 'Se arma en tres pasos y ya viene todo elegido: el '
                          'armado del salón, el estilo y cómo se sortea.',
              key: const Key('sin_plano_texto'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('armar_plano'),
              onPressed: onArmar,
              icon: const Icon(Icons.dashboard_customize_outlined),
              label: Text(ilegible ? 'ELEGIR EL ARMADO' : 'ARMAR EL PLANO'),
            ),
          ],
        ),
      ),
    );
  }
}
