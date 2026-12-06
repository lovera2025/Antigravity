import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/connectivity_service.dart';
import '../../../core/services/sync_engine.dart';
import '../../../models/contrato_alumno.dart';
import '../../../models/entradas_retiro.dart';
import '../../../models/entrega_entradas.dart';
import '../../../models/evento.dart';
import '../../barra/cuentas/cobro_barra.dart';
import '../../barra/cuentas/pesos.dart';
import '../../barra/widgets/cobrar_hoja.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/services/imprimir_planilla_de_entrega.dart';
import '../../common/utils/cortes_pantalla.dart';
import '../../common/utils/quien_opera.dart';
import '../../common/utils/solo_jefe.dart';
import '../../eventos/repositories/contratos_repository.dart';
import '../../eventos/repositories/entradas_entregas_repository.dart';
import '../../eventos/repositories/entradas_retiro_repository.dart';
import '../../eventos/repositories/entregar_parte_de_la_app.dart';
import '../../eventos/repositories/entregas_por_excepcion_repository.dart';
import '../../eventos/repositories/sorteos_mesas_repository.dart';
import '../../eventos/services/agregaron_despues.dart';
import '../../eventos/services/entrega_por_excepcion.dart';
import '../../eventos/services/entrega_por_partes.dart';
import '../../eventos/services/entregar_parte.dart';
import '../../eventos/services/lugares_pagos.dart';
import '../../eventos/services/retiro_entradas.dart';
import '../../eventos/services/salon_mesas.dart';
import '../../eventos/widgets/carteles_de_la_entrega.dart';
import '../../eventos/widgets/marca_de_excepcion.dart';
import '../../../models/excepcion_de_entrega.dart';
import '../../common/providers/admin_provider.dart';
import 'autorizar_excepcion_dialog.dart';
import '../cuentas/linea_de_subida.dart';
import '../cuentas/lugares_de_la_familia.dart';
import '../cuentas/numeros_de_entradas.dart';
import '../cuentas/para_rendir.dart';
import '../cuentas/pedido_de_entradas.dart';
import '../cuentas/sesiones_de_entradas.dart';
import '../datos/entradas_repositorio.dart';
import '../pdf/comprobante_entradas_pdf.dart';
import '../pdf/papeles_de_entradas.dart';
import '../providers/entradas_providers.dart';
import '../services/agregaron_vistos.dart';
import '../services/en_caja.dart';
import '../services/nombre_de_la_fiesta.dart';
import 'abrir_caja_entradas_dialog.dart';
import 'agregaron_despues_dialog.dart';
import 'cerrar_caja_entradas_screen.dart';
import 'cerrar_sesion_entradas_screen.dart';
import 'historial_de_las_familias_screen.dart';
import 'numero_repetido_dialog.dart';
import 'rendir_entradas_dialog.dart';
import 'vender_a_pagar.dart';
import 'vender_gratis.dart';
import 'vender_lista.dart';
import 'vender_para_rendir.dart';
import 'ventas_de_entradas_screen.dart';

/// Lo que quedó de la última rendición guardada, para su aviso de arriba.
typedef _Rendida = ({
  String bloqueId,
  String persona,
  int vendidas,
  int devueltas,
  List<TramoTalonario> numerosDevueltos,
  // La venta con la plata, si vendió algo (solo devolver no deja venta).
  VentaEntradas? venta,
  // Cómo quedó lo que se llevó **justo después de esta rendición**, leído una
  // vez al guardarla (`_comoQuedo`): de acá salen "le quedan" del aviso y el
  // renglón del comprobante, también el de la COPIA. Null si no se pudo leer:
  // sin ese número, nunca uno viejo ni uno de después.
  BloqueParaRendir? comoQuedo,
});

/// VENDER: la pantalla de quien vende entradas en una fiesta (6.9.0; rehecha
/// el 20-nov-2026 con las maquetas que aprobó el usuario). **Quien tiene "Vende
/// entradas" entra solo por acá**: es la única puerta de la fiesta.
///
/// - Arriba, la línea de la caja y **el total de la fiesta**: cuántas pulseras
///   VIP y cuántas generales tienen que llegar, y cuántas se entregaron.
/// - **Un alumno de la fiesta**: la lista a la vista, con el buscador y el
///   filtro (abre en "Pagó todo: puede retirar"). Elegido, su tarjeta tiene:
///   - **GRATIS · SE ENTREGA** ([BloqueGratis]): las 8 de la mesa del contrato,
///     en dos partes (pulseras y generales), cada una cuando llega su material.
///     **Solo a quien pagó todo su contrato** (cuotas, extras y mora, de los
///     pagos: `RetiroEntradas.bloqueo`); quien debe va a la caja ("En caja", y
///     "pagó todo: ya podés entregar" cuando el pago baja). Se guarda por
///     `EntregarParte` ([_entregar]), sin caja ni precio.
///   - **A PAGAR** ([LineasAPagar]): cada mesa adicional y las sillas extra,
///     **solo lo que ya está pago entero**, con descuento lo que tenía al
///     sorteo y al precio del día lo agregado después. Se cobra en esta caja.
/// - **Alguien de afuera**: entradas al precio del día, como siempre.
/// - **Entradas para rendir** (21-nov-2026): si alguien se llevó entradas para
///   venderlas por su cuenta y le queda algo, arriba sale el aviso con
///   RENDIR ([_rendir]), **sin plata a la vista**. Lo vendido se cobra en esta
///   caja como una venta más; los números de esas entradas no se venden acá
///   ([_ocupados]).
///
/// **No cobra cuotas ni toca la cuenta de ningún alumno**: del alumno solo lee.
/// Lo que escribe es la venta (`PedidoDeEntradas.guardarEn`) y la entrega
/// (`EntregarParte`) (`test/venta_entradas_no_toca_test.dart`). **VENDER no
/// anula entregas**: eso es del jefe, desde ENTRADAS de la fiesta.
///
/// Las cuentas no están acá: el precio, lo que le queda a la familia, los
/// números y por qué todavía no se puede confirmar los decide
/// [PedidoDeEntradas]; qué está pago, [APagarDeLaFamilia]; quién puede
/// retirar, `RetiroEntradas` y `EntregaPorPartes`.
///
/// La llave es `puedeVenderEntradasProvider` (`test/solo_modo_jefe_test.dart`).
class VenderEntradasScreen extends ConsumerStatefulWidget {
  final Evento evento;

  /// La familia ya elegida, cuando se llega desde la entrega.
  final String? familiaId;

  const VenderEntradasScreen({super.key, required this.evento, this.familiaId});

  @override
  ConsumerState<VenderEntradasScreen> createState() =>
      _VenderEntradasScreenState();
}

class _VenderEntradasScreenState extends ConsumerState<VenderEntradasScreen> {
  bool _cargando = true;
  String? _errorCarga;
  ConfigEntradas? _config;
  CajaEntradas? _caja;

  /// Los alumnos de la fiesta, sin las bajas: los de la lista.
  List<ContratoAlumno> _alumnos = [];

  /// Todos, **también los de baja temporal**: sus números entregados siguen
  /// teniendo dueño.
  List<ContratoAlumno> _todos = [];
  Map<String, DeudaAlumno> _deudas = {};
  Map<String, EntradasRetiro> _retiros = {};
  Map<String, List<EntregaEntradas>> _renglones = {};
  List<VentaEntradas> _ventas = [];
  List<AnulacionEntradas> _anulaciones = [];

  /// Lo vendido en **las otras fiestas** de la temporada, con sus anulaciones
  /// y los nombres de las fiestas (1-dic-2026): la entrada bonificada es un
  /// solo talonario para todas. Si no se pudo leer, vacío: queda como antes,
  /// mirando solo esta fiesta.
  List<VentaEntradas> _ventasDeOtras = const [];
  List<AnulacionEntradas> _anulacionesDeOtras = const [];
  Map<String, String> _nombresDeFiestas = const {};

  /// La firma de los números repetidos que quien vende aceptó vender igual
  /// (`PedidoDeEntradas.firmaDeLosRepetidos`). Cambiar un número la deja sin
  /// efecto sola; una venta guardada la borra.
  String? _repetidosAceptados;

  /// ENTREGAR POR EXCEPCIÓN (2-dic-2026): lo que autorizó el jefe con su PIN
  /// **para esta visita**, atado a la familia y a lo que debía. Solo en
  /// memoria: cambiar de familia, o que cambie lo que debe, la borra; otro día
  /// se pide de nuevo.
  AutorizacionDeExcepcion? _autorizacion;

  /// Las entradas para rendir de la fiesta (21-nov-2026): quién tiene algo sin
  /// rendir (el aviso de arriba) y qué números tiene cada uno (no se venden).
  ParaRendir? _paraRendir;

  /// La última rendición guardada: su aviso queda arriba hasta la siguiente.
  _Rendida? _ultimaRendicion;

  /// Lo de este equipo que espera subir: ventas, entregas y cambios de la caja.
  /// Lo que espera subir; null: todavía no se contó, o no se pudo
  /// ([_noSePudoContar]). Nunca se toma por "nada" (6-dic-2026).
  PendientesDeEntradas? _sinSubir;
  bool _noSePudoContar = false;

  /// Cada alumno de la lista, con lo que se ve de él ya contado.
  Map<String, AlumnoDeVender> _info = {};

  /// Pulseras y generales de toda la fiesta.
  ResumenPorPartes? _resumen;

  /// Las familias que cargaron una mesa adicional o sillas después del sorteo:
  /// pagan sin descuento. El programa lo sabe solo (lo de hoy contra lo anotado
  /// al sortear) y acá **solo se avisa** (27-nov-2026).
  AgregaronDespues _agregaron = AgregaronDespues.nadie;

  /// La primera lectura ya pasó: el aviso de quienes agregaron después sale
  /// **una vez, al entrar**. Si después baja otra familia, cambia el número del
  /// renglón de arriba: no salta una ventana en medio de una venta.
  bool _yaEntro = false;

  /// Las familias de las que a esta persona todavía no se le avisó en este
  /// equipo (`AgregaronVistos`, 1-dic-2026): **el aviso de entrada sale solo si
  /// hay alguna**, y en la ventana van primero, marcadas NUEVO.
  Set<String> _sinAvisar = const {};

  // Lo que se está por vender.
  bool _aUnaFamilia = true;
  late String? _familiaId = widget.familiaId;
  FiltroDeVender _filtro = FiltroDeVender.puede;

  /// Cuántas lleva de cada línea de A PAGAR (por `claveDeLinea`). Sin la
  /// clave: todas las que le quedan de esa línea.
  final _cantidades = <String, int>{};

  /// Cuántas lleva alguien de afuera.
  int? _sueltas;

  /// La parte de GRATIS cuyo formulario está abierto, o null.
  ParteEntrega? _parteAbierta;

  /// Los casilleros de cada talonario (30-nov-2026): el de las anticipadas (lo
  /// sin descuento, con las claves de siempre) y el de la entrada bonificada
  /// (lo que una familia compra con descuento).
  final _anticipadas = _Casilleros('vender');
  final _bonificada = _Casilleros('vender_bon');
  final _busqueda = TextEditingController();
  final _comprador = TextEditingController();
  final _dni = TextEditingController();
  final _descuento = TextEditingController(text: '0');

  bool _guardando = false;
  bool _entregando = false;
  bool _pidiendoCaja = false;

  /// La caja se pide **una vez**, al entrar. Si se vuelve sin abrirla, VENDER
  /// se queda (lo sin cargo se entrega sin caja) y no vuelve a preguntar.
  bool _cajaPreguntada = false;

  /// La pantalla de cerrar la caja está abierta encima: no se pide caja.
  bool _cerrandoCaja = false;

  /// Si ya se miró, al entrar, si había una caja de otro día para cerrar.
  bool _yaMiroLaDeOtroDia = false;

  /// La última venta guardada: su aviso queda arriba hasta la siguiente.
  VentaEntradas? _ultima;

  /// Las ventas (y rendiciones) cuyo comprobante ya se sacó desde su aviso.
  /// **Ningún papel sale solo** (pedido del usuario, 22-nov-2026): el aviso
  /// lleva IMPRIMIR EL COMPROBANTE, que la primera vez saca el original y
  /// después, VER DE NUEVO, la COPIA. Solo en memoria: VENTAS → REIMPRIMIR
  /// saca siempre la COPIA.
  final Set<String> _comprobantesQueSalieron = {};

  /// Mientras se arma el comprobante pedido: un segundo toque no saca otro
  /// original (revisión del 22-nov-2026).
  bool _sacandoComprobante = false;
  StreamSubscription<Set<String>>? _cambiosSub;
  StreamSubscription<int>? _pendienteSub;

  /// Las familias a las que ya se les intentó poner al día la fila de
  /// `entradas_retiro`, con cómo estaba lo suyo (`_firmaDeLaFila`). Si no se
  /// pudo mirar la nube, se saca y se vuelve a intentar en la próxima lectura.
  final _completadas = <String, String>{};

  /// Lo que, si baja de otro equipo, cambia lo que se ve acá: el precio, lo
  /// vendido, lo entregado, el sorteo y **lo que pagó cada familia** (con eso
  /// se habilita lo de A PAGAR y se destraba lo sin cargo). La tabla de los
  /// pagos no se nombra acá: viene en [tablasQueCambianLoPagado].
  static const _tablasQueMiro = {
    'entradas_config',
    'entradas_ventas',
    'entradas_anulaciones',
    // Las correcciones de los números de una venta (v87, 1-dic-2026): cambian
    // qué números tiene cada una.
    'entradas_correcciones',
    'entradas_retiro',
    'entradas_entregas',
    // La entrega por excepción (v88, 2-dic-2026): la marca de la familia.
    'entregas_por_excepcion',
    // Las entradas para rendir (21-nov-2026): un bloque dado o rendido en otro
    // equipo cambia el aviso de arriba y los números que no se venden.
    'entradas_para_rendir',
    // El sorteo (o el jefe, al aceptar la lista de PRECIOS) anota qué tenía
    // cada familia: cambia a quién le va el descuento.
    'sorteos_mesas',
    // Lo que se le bajó a una familia después del sorteo (v86, 30-nov-2026):
    // lo vuelto a poner va sin descuento.
    'lugares_vistos',

    ...tablasQueCambianLoPagado,
  };

  bool get _ocupado => _guardando || _entregando;

  /// Algo bajó mientras se guardaba o se entregaba: se relee apenas termina
  /// ([_releerSiQuedoPendiente]). Si no, un pago que bajaba con el cartel de la
  /// entrega abierto se perdía hasta la próxima bajada, y "pagó todo: ya podés
  /// entregar" no salía (revisión del 20-nov-2026).
  bool _hayQueReleer = false;

  void _releerSiQuedoPendiente() {
    if (_hayQueReleer && mounted && !_ocupado) _cargar(silencioso: true);
  }

  @override
  void initState() {
    super.initState();
    _cargar();
    _cambiosSub =
        ref.read(syncEngineProvider).cambiosBajadosStream.listen((tablas) {
      if (!tablas.any(_tablasQueMiro.contains)) return;
      if (_ocupado) {
        _hayQueReleer = true;
      } else {
        _cargar(silencioso: true);
      }
    });
    // El aviso de arriba sale al bajar, no al subir: cuando el motor termina de
    // subir, la línea vuelve a contar lo que falta (etapa 7: quedaba en "1 venta
    // subiendo" con la venta ya en la nube, hasta la próxima venta o bajada).
    _pendienteSub =
        ref.read(syncEngineProvider).pendingStream.listen((_) => _contarSinSubir());
  }

  /// Solo lo que espera subir, para la línea de arriba: no relee nada más.
  Future<void> _contarSinSubir() async {
    try {
      final n = await _pendientes();
      if (mounted && (n != _sinSubir || _noSePudoContar)) {
        setState(() {
          _sinSubir = n;
          _noSePudoContar = false;
        });
      }
    } catch (e) {
      // Si no se puede contar, se dice (6-dic-2026): antes quedaba lo último que se
      // contó, y al abrir eso era "Todo subido".
      debugPrint('VENDER no pudo contar lo que falta subir: $e');
      if (mounted) {
        setState(() {
          _sinSubir = null;
          _noSePudoContar = true;
        });
      }
    }
  }

  /// Todo lo de este equipo que espera subir, no solo las ventas: **"Todo
  /// subido" es que no queda nada** (pedido del usuario, 20-nov-2026: con una
  /// entrega hecha sin internet en la cola, decía "Todo subido").
  Future<PendientesDeEntradas> _pendientes() async {
    final entradas = ref.read(entradasDeLaCajaProvider);
    return PendientesDeEntradas(
      ventas: await entradas.ventasSinSubir(),
      entregas: await ref.read(entradasEntregasRepositoryProvider).familiasSinSubir(),
      otros: await entradas.cambiosSinSubir(),
    );
  }

  @override
  void dispose() {
    _cambiosSub?.cancel();
    _pendienteSub?.cancel();
    for (final c in [
      _busqueda,
      _comprador,
      _dni,
      _descuento,
    ]) {
      c.dispose();
    }
    _anticipadas.dispose();
    _bonificada.dispose();
    super.dispose();
  }

  String get _fiesta => nombreDeLaFiesta(widget.evento);

  /// A nombre de quién va la caja: el operador, o el jefe (sin operador).
  ({String? id, String nombre}) get _quienVende {
    final operador = ref.read(appRoleProvider).operador;
    if (ref.read(esRolJefeProvider) || operador == null) {
      return (id: null, nombre: quienOpera(ref));
    }
    return (id: operador.id, nombre: operador.nombre);
  }

  Future<void> _cargar({bool silencioso = false}) async {
    // Esta lectura ya trae lo que haya bajado.
    _hayQueReleer = false;
    try {
      final id = widget.evento.id;
      final entradas = ref.read(entradasDeLaCajaProvider);
      final repo = ref.read(contratosRepositoryProvider);
      final config = await entradas.config(id);
      final todos = await repo.getByEvento(id);
      final alumnos = todos.where((a) => !a.esBajaTemporal).toList()
        ..sort((x, y) => x.nombreAlumno.compareTo(y.nombreAlumno));
      final ids = [for (final a in alumnos) a.id];
      final pagos = <String, List<Map<String, dynamic>>>{};
      for (final p in await repo.getPagosForContratoIds(ids)) {
        final alumno = p['contrato_alumno_id'] as String?;
        if (alumno != null) pagos.putIfAbsent(alumno, () => []).add(p);
      }
      final mora = await repo.sumMoraCobradaHistorialPorContratos(ids);
      final deudas = {
        for (final a in alumnos)
          a.id: RetiroEntradas.deudaDe(
            a,
            pagos: pagos[a.id] ?? const [],
            moraCobradaHistorial: mora[a.id] ?? 0,
          ),
      };
      // La entrega de todos, también de las bajas: sus números tienen dueño.
      final idsDeTodos = [for (final a in todos) a.id];
      final retiros = await ref
          .read(entradasRetiroRepositoryProvider)
          .obtenerPorContratoIds(idsDeTodos);
      final renglones = await ref
          .read(entradasEntregasRepositoryProvider)
          .deContratos(idsDeTodos);
      // Lo entregado por excepción (v88): la marca de cada familia. Si no se
      // puede leer, sin marcas: no frena nada.
      var excepciones = const <String, List<ExcepcionDeEntrega>>{};
      try {
        excepciones =
            await ref.read(entregasPorExcepcionRepositoryProvider).deContratos(ids);
      } catch (_) {}
      final ventas = await entradas.ventas(id);
      final anulaciones = await entradas.anulaciones(id);
      // La entrada bonificada es un solo talonario para todas las fiestas:
      // lo vendido en las otras, de esta temporada. Si no se puede leer, se
      // sigue mirando solo esta fiesta, como antes.
      var ventasDeOtras = const <VentaEntradas>[];
      var anulacionesDeOtras = const <AnulacionEntradas>[];
      var nombresDeFiestas = const <String, String>{};
      try {
        final hoyAr = ref.read(hoyEnArgentinaProvider)();
        final desde = TemporadaDeEntradas.desde(hoyAr);
        ventasDeOtras = [
          for (final v in await entradas.ventasDeTodasLasFiestas(desde: desde))
            if (v.eventoId != id && TemporadaDeEntradas.esDeEsta(v.createdAt, hoyAr))
              v,
        ];
        anulacionesDeOtras = [
          for (final a
              in await entradas.anulacionesDeTodasLasFiestas(desde: desde))
            if (a.eventoId != id) a,
        ];
        nombresDeFiestas = await ref.read(nombresDeLasFiestasProvider)();
      } catch (_) {}
      // Las entradas para rendir, con las mismas ventas: la plata de lo rendido
      // es una venta, y anularla le devuelve las entradas a quien las llevó.
      final paraRendir = ParaRendir.de(
        movimientos: await entradas.paraRendir(id),
        ventas: ventas,
        anulaciones: anulaciones,
      );
      // La caja de otro día se cierra sola, como en cobros (6.9.10): hoy se
      // abre la de hoy (la noche de la fiesta sigue hasta el mediodía:
      // `CajaDeOtroDia`). **Solo al entrar**: nunca con VENDER en uso, ni con
      // una venta o un cierre a medio hacer (lo contado se perdía). Si no se
      // puede, se sigue como siempre.
      if (!_yaMiroLaDeOtroDia && !_cerrandoCaja && !_ocupado) {
        _yaMiroLaDeOtroDia = true;
        try {
          await entradas.cerrarCajasDeOtroDia();
        } catch (_) {}
      }
      final caja = await entradas.cajaAbierta(
        eventoId: id,
        operadorId: _quienVende.id,
      );
      PendientesDeEntradas? sinSubir;
      var noSePudoContar = false;
      try {
        sinSubir = await _pendientes();
      } catch (e) {
        debugPrint('VENDER no pudo contar lo que falta subir: $e');
        noSePudoContar = true;
      }
      // Lo que cada familia tenía al sorteo: el descuento es solo para eso.
      // Solo se lee: la venta no escribe el registro.
      final foto = await ref.read(fotoDeLosLugaresProvider)(id);
      // Quién agregó después del sorteo: sin las bajas, como la lista.
      final agregaron = AgregaronDespues.de(foto: foto, alumnos: alumnos);
      // De cuáles todavía no se le avisó a esta persona en este equipo: el aviso
      // de entrada sale una sola vez (1-dic-2026). Se lee solo si puede salir.
      final puede = ref.read(puedeVenderEntradasProvider);
      var sinAvisar = const <String>{};
      if (!_yaEntro && widget.familiaId == null && agregaron.hay && puede) {
        final visto = await ref.read(agregaronVistosProvider).leer(
              eventoId: id,
              persona: _quienVende.id ?? 'jefe',
            );
        sinAvisar = agregaron.nuevasContra(visto.familias, sorteoVisto: visto.sorteo);
      }
      final info = <String, AlumnoDeVender>{};
      for (final a in alumnos) {
        final deuda = deudas[a.id]!;
        final estado = EstadoDeLaEntrega.deAlumno(
          a,
          retiro: retiros[a.id],
          renglones: renglones[a.id] ?? const [],
        );
        final aPagar = APagarDeLaFamilia.de(
          a,
          pagos: pagos[a.id] ?? const [],
          foto: foto,
        );
        final bloqueo = RetiroEntradas.bloqueo(a, deuda);
        info[a.id] = AlumnoDeVender(
          alumno: a,
          deuda: deuda,
          bloqueo: bloqueo,
          grupo: EntregaPorPartes.grupoDe(a, deuda: deuda, estado: estado),
          estado: estado,
          aPagar: aPagar,
          // Con la cuenta para revisar no se le vende nada: la misma regla que
          // el diálogo de la entrega (`APagarDeLaFamilia.porQueNoSeVendeCon`),
          // con el bloqueo de la venta: la deuda no tapa los otros frenos.
          lugares: LugaresDeLaFamilia.de(
            a,
            ventas: ventas,
            anulaciones: anulaciones,
            aPagar: aPagar,
            bloqueo: RetiroEntradas.bloqueoDeLaVenta(a, deuda),
            todoEntregado: estado.todoEntregado,
          ),
          excepcion: EntregarPorExcepcion.estadoDe(
            excepciones[a.id] ?? const [],
            deuda: deuda,
          ),
        );
      }
      final resumen = ResumenPorPartes.de(
        alumnos: alumnos,
        retiros: retiros,
        renglones: [for (final l in renglones.values) ...l],
        deudas: deudas,
      );
      if (!mounted) return;
      setState(() {
        // La última venta anulada ya no es "guardada": se va su aviso verde.
        if (_ultima != null && anulaciones.any((a) => a.ventaId == _ultima!.id)) {
          _ultima = null;
        }
        final rendida = _ultimaRendicion?.venta?.id;
        if (rendida != null && anulaciones.any((a) => a.ventaId == rendida)) {
          _ultimaRendicion = null;
        }
        _config = config;
        _alumnos = alumnos;
        _todos = todos;
        _deudas = deudas;
        _retiros = retiros;
        _renglones = renglones;
        _ventas = ventas;
        _anulaciones = anulaciones;
        _ventasDeOtras = ventasDeOtras;
        _anulacionesDeOtras = anulacionesDeOtras;
        _nombresDeFiestas = nombresDeFiestas;
        _paraRendir = paraRendir;
        _caja = caja;
        _sinSubir = sinSubir;
        _noSePudoContar = noSePudoContar;
        _info = info;
        _resumen = resumen;
        _agregaron = agregaron;
        // La autorización del jefe deja de valer si cambió lo que debe (pagó
        // algo, le subió la mora) o si ya se le entregó todo.
        final aut = _autorizacion;
        if (aut != null) {
          final suya = info[aut.contratoAlumnoId];
          if (suya == null ||
              suya.estado.todoEntregado ||
              !EntregarPorExcepcion.sigueValiendo(
                aut,
                alumnoId: suya.id,
                deuda: suya.deuda,
              )) {
            _autorizacion = null;
          }
        }
        if (!_yaEntro) _sinAvisar = sinAvisar;
        _cargando = false;
        _errorCarga = null;
        _proponerNumero();
      });
      _despuesDeLeer(deudas);
      _completarLasFilas();
      // Al entrar, **una vez**: el aviso de quienes agregaron después del
      // sorteo. No cuando se llega para una familia puntual (desde la entrega).
      final avisaAlEntrar =
          !_yaEntro && widget.familiaId == null && agregaron.hay && puede;
      // Y solo si hay algo que esta persona no vio todavía en este equipo: una
      // vez puesto ENTENDIDO, no vuelve hasta que haya una familia nueva.
      final avisa = avisaAlEntrar && sinAvisar.isNotEmpty;
      _yaEntro = true;
      // Sin caja abierta, VENDER la pide **una vez**. Sin precio no: no hay
      // nada que cobrar (lo sin cargo se entrega igual).
      final pideCaja = caja == null &&
          (config?.tienePrecio ?? false) &&
          puede &&
          !_cajaPreguntada &&
          !_pidiendoCaja &&
          !_cerrandoCaja;
      // Anotado ya: una relectura que llegue con el aviso abierto no la pide
      // encima.
      if (pideCaja) _cajaPreguntada = true;
      if (avisa || pideCaja) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _alEntrar(avisar: avisa, pedirCaja: pideCaja),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        if (!silencioso) {
          _errorCarga = 'No se pudo leer la fiesta. Volvé a entrar.';
        }
      });
    }
  }

  /// Con las cuentas recién leídas: quién de "En caja" ya pagó todo, con un
  /// sonido corto la primera vez (como el mostrador).
  void _despuesDeLeer(Map<String, DeudaAlumno> deudas) {
    final recien =
        ref.read(enCajaProvider(widget.evento.id).notifier).conDeudas(deudas);
    if (recien.isNotEmpty) unawaited(SystemSound.play(SystemSoundType.alert));
  }

  /// Una familia cuya fila de `entradas_retiro` no dice lo mismo que sus
  /// partes (`EntregaPorPartes.filaParaPonerAlDia`): tiene las dos partes y la
  /// fila no dice "entregado" (cada parte la dio un equipo distinto y uno estaba
  /// sin internet), o la fila dice "entregado" y el jefe anuló una parte. Con
  /// internet se pone al día ahora, para que el plano, Recepción y una PC con
  /// la 6.9.x vean lo mismo. Lo decide `EntregarParte.completarLaFila`, que
  /// mira la nube antes. Una vez por familia mientras lo suyo no cambie, salvo
  /// que no haya podido mirar la nube.
  void _completarLasFilas() {
    if (!ref.read(puedeVenderEntradasProvider)) return;
    if (ref.read(connectivityServiceProvider).currentStatus ==
        AppConnectivity.offline) {
      return;
    }
    for (final a in _alumnos) {
      final estado = _info[a.id]?.estado;
      if (estado == null ||
          !EntregaPorPartes.filaParaPonerAlDia(
            retiro: _retiros[a.id],
            estado: estado,
          )) {
        continue;
      }
      final firma = _firmaDeLaFila(a);
      if (_completadas[a.id] == firma) continue;
      _completadas[a.id] = firma;
      unawaited(_completarLaFila(a));
    }
  }

  /// Cómo está lo suyo: cuántos renglones tiene y cómo está su fila. Si cambia,
  /// se vuelve a intentar.
  String _firmaDeLaFila(ContratoAlumno a) {
    final retiro = _retiros[a.id];
    return '${(_renglones[a.id] ?? const <EntregaEntradas>[]).length}'
        '|${retiro?.estado.name}|${retiro?.updatedAt.toIso8601String()}';
  }

  /// Pone al día la fila de [a]. Es automático (lo llama la lectura), así que
  /// la llave va callada: sin el permiso de vender no se guarda nada, sin
  /// cartel.
  Future<void> _completarLaFila(ContratoAlumno a) async {
    if (!ref.read(puedeVenderEntradasProvider)) return;
    try {
      final r = await ref.read(entregarParteProvider).completarLaFila(
            eventoId: widget.evento.id,
            contratoAlumnoId: a.id,
          );
      switch (r) {
        case ResultadoDeLaFila.escrita:
          if (mounted && !_ocupado) {
            await _cargar(silencioso: true);
          } else {
            _hayQueReleer = true;
          }
        case ResultadoDeLaFila.sinNube:
          // No se pudo mirar la nube: se vuelve a intentar en la próxima
          // lectura (la tablet queda abierta toda la noche).
          _completadas.remove(a.id);
        case ResultadoDeLaFila.alDia:
          break;
      }
    } catch (e) {
      // Se vuelve a intentar en la próxima lectura.
      _completadas.remove(a.id);
      debugPrint('No se puso al día la fila de la entrega de ${a.nombreAlumno}: $e');
    }
  }

  // ── Las llaves ───────────────────────────────────────────────────────────

  /// Sin el permiso de vender (o el modo jefe) no se abre una caja, ni se
  /// guarda una venta o una entrega, aunque alguien llegue hasta acá.
  bool _frenaSinPermiso() {
    if (ref.read(puedeVenderEntradasProvider)) return false;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(kSinPermisoParaVender)),
      );
    }
    return true;
  }

  Future<void> _pedirCaja() async {
    if (!mounted || _pidiendoCaja || _caja != null) return;
    if (_frenaSinPermiso()) return;
    _pidiendoCaja = true;
    _cajaPreguntada = true;
    final quien = _quienVende;
    // La misma sesión (1-dic-2026): si hoy ya abrió la caja en otra fiesta, la
    // de esta se abre sola, con cambio 0: el cambio ya se dijo una vez. La caja
    // de la noche de una fiesta de ayer no cuenta (`SesionDeEntradas`).
    // **Solo para quien vende** (decisión del usuario): la caja del jefe queda
    // como siempre, una por fiesta, y se cierra sola a la medianoche.
    CajaEntradas? caja;
    var seAbrioSola = false;
    try {
      final entradas = ref.read(entradasDeLaCajaProvider);
      final abiertas = quien.id == null
          ? const <CajaEntradas>[]
          : await entradas.cajasAbiertasDeEsteEquipo(operadorId: quien.id);
      if (SesionDeEntradas.hayUnaDeHoy(abiertas, ref.read(hoyEnArgentinaProvider)())) {
        caja = await entradas.abrirCaja(
          eventoId: widget.evento.id,
          operadorId: quien.id,
          operadorNombre: quien.nombre,
        );
        seAbrioSola = true;
      }
    } catch (_) {
      // Si no se puede, se pregunta como siempre.
    }
    if (!mounted) {
      _pidiendoCaja = false;
      return;
    }
    caja ??= await abrirCajaDeEntradas(
      context,
      eventoId: widget.evento.id,
      fiesta: _fiesta,
      operadorId: quien.id,
      operadorNombre: quien.nombre,
    );
    _pidiendoCaja = false;
    if (seAbrioSola && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          key: const Key('vender_caja_sola'),
          content: Text(
            'La caja de $_fiesta se abrió sola: es la misma sesión, sin otro cambio.',
          ),
        ),
      );
    }
    // Volvió sin abrirla: VENDER se queda (lo sin cargo se entrega sin caja) y
    // A PAGAR ofrece ABRIR LA CAJA.
    if (!mounted || caja == null) return;
    avisarQueCambioLaVenta(ref, widget.evento.id);
    setState(() {
      _caja = caja;
      _proponerNumero();
    });
  }

  /// Lo que sale solo al entrar, **de a una ventana**: primero el aviso de
  /// quienes agregaron después del sorteo y, recién cuando se cierra, la caja.
  /// Las dos a la vez quedaban una encima de la otra.
  Future<void> _alEntrar({required bool avisar, required bool pedirCaja}) async {
    if (avisar) await _verQuienesAgregaron();
    if (pedirCaja) await _pedirCaja();
  }

  /// El aviso de quienes agregaron después del sorteo (al entrar, y con VER).
  /// **Solo avisa**: no guarda nada de la venta. Al cerrarlo con ENTENDIDO
  /// queda anotado, en este equipo, que esta persona ya lo vio
  /// (`AgregaronVistos`): al entrar no vuelve a salir hasta que haya una
  /// familia nueva. Con VER se abre siempre.
  Future<void> _verQuienesAgregaron() async {
    if (!mounted || !_agregaron.hay) return;
    final mostrado = _agregaron;
    await avisarQuienesAgregaronDespues(
      context,
      agregaron: mostrado,
      fiesta: _fiesta,
      faltan: {
        for (final f in mostrado.familias)
          if (_info[f.id] != null) f.id: _info[f.id]!.lugares.faltanSinDescuento,
      },
      nuevas: _sinAvisar,
    );
    if (!mounted) return;
    setState(() => _sinAvisar = const {});
    await ref.read(agregaronVistosProvider).anotar(
          eventoId: widget.evento.id,
          persona: _quienVende.id ?? 'jefe',
          agregaron: mostrado,
        );
  }

  // ── Lo que se está por vender ────────────────────────────────────────────

  ContratoAlumno? get _familia {
    if (!_aUnaFamilia) return null;
    for (final a in _alumnos) {
      if (a.id == _familiaId) return a;
    }
    return null;
  }

  /// El descuento de PRECIOS para lo que tenía al sorteo (viene en 50).
  double get _descuentoPct =>
      _config?.descuentoLugaresPct ?? ConfigEntradas.kDescuentoDeLosLugares;

  /// Los números de las anticipadas que figuran en otra venta de esta fiesta.
  /// **Avisan, no frenan** (1-dic-2026): el papel en la mano manda. La entrada
  /// bonificada es otro talonario (30-nov-2026), y lo entregado sin cargo no
  /// se mira.
  Map<String, List<TramoTalonario>> get _ocupados =>
      NumerosDeEntradas.ocupadosDeLaVenta(_ventas, _anulaciones);

  /// Los números de las anticipadas que alguien se llevó **para rendir**
  /// (21-nov-2026: "El 1205 ya se le dio a PÉREZ, JUAN, para rendir"). **Estos
  /// sí frenan**: es una reserva con dueño.
  Map<String, List<TramoTalonario>> get _reservados =>
      NumerosDeEntradas.ocupadosParaRendir(_paraRendir?.bloques ?? const []);

  /// El nombre de la fiesta de una venta, o null si es la de acá.
  String? _fiestaDe(String eventoId) => eventoId == widget.evento.id
      ? null
      : (_nombresDeFiestas[eventoId] ?? 'otra fiesta');

  /// Los números de la entrada bonificada que figuran en otra venta, **de
  /// cualquier fiesta de la temporada**: es un solo talonario (1-dic-2026).
  /// También avisan, con el nombre de la fiesta.
  Map<String, List<TramoTalonario>> get _ocupadosBonificada =>
      NumerosDeEntradas.ocupadosDeLaBonificada(
        [..._ventas, ..._ventasDeOtras],
        [..._anulaciones, ..._anulacionesDeOtras],
        fiesta: _fiestaDe,
      );

  /// Cuántas le quedan de cada línea de A PAGAR de [info], cuántas siguen "a
  /// confirmar" y cuántas lleva.
  ({List<int> quedan, List<int> aConfirmar, List<int> lleva}) _lineasDe(
    AlumnoDeVender info,
  ) {
    final lineas = info.aPagar.lineas;
    final (:quedan, :aConfirmar) = info.lugares.porLinea(lineas);
    return (
      quedan: quedan,
      aConfirmar: aConfirmar,
      lleva: [
        for (var i = 0; i < lineas.length; i++)
          (_cantidades[claveDeLinea(lineas[i])] ?? quedan[i]).clamp(0, quedan[i]),
      ],
    );
  }

  /// El pedido sin los números: de acá sale cuántas entradas son.
  ///
  /// A una familia: lo de cada línea con descuento va a sus lugares adicionales
  /// y lo sin descuento a las sueltas; **los topes y el porqué los pone
  /// [PedidoDeEntradas]**. A una familia no se le pone descuento a mano.
  PedidoDeEntradas get _sinNumeros {
    var p = PedidoDeEntradas.nuevo(
      config: _config,
      hoyAr: ref.read(hoyEnArgentinaProvider)(),
      esJefe: ref.read(esRolJefeProvider),
      ocupados: _ocupados,
      ocupadosBonificada: _ocupadosBonificada,
      reservados: _reservados,
    );
    final familia = _familia;
    final info = familia == null ? null : _info[familia.id];
    if (familia != null && info != null) {
      final lineas = info.aPagar.lineas;
      final cuantas = _lineasDe(info).lleva;
      var conDescuento = 0;
      var sinDescuento = 0;
      for (var i = 0; i < lineas.length; i++) {
        if (lineas[i].conDescuento) {
          conDescuento += cuantas[i];
        } else {
          sinDescuento += cuantas[i];
        }
      }
      p = p
          .paraLaFamilia(familia.id, info.lugares)
          .conDeLugar(conDescuento)
          .conSueltas(sinDescuento);
    } else if (!_aUnaFamilia) {
      p = p
          .conSueltas(_sueltas ?? 0)
          .conDescuento(double.tryParse(_descuento.text.replaceAll(',', '.')) ?? 0);
    }
    return p.conComprador(_comprador.text).conDni(_dni.text);
  }

  /// El pedido con los números de cada casillero: los de la bonificada solo
  /// si lleva entradas con descuento, y los de las anticipadas si lleva sin
  /// descuento (o si es de afuera). Un casillero que no se ve no manda nada.
  PedidoDeEntradas get _pedido {
    final p = _sinNumeros;
    final conBonificada = p.deLugarQueVan > 0;
    final conAnticipadas = p.familiaId == null || p.sueltasQueVan > 0;
    final conNumeros = p
        .conTramos(conAnticipadas ? _anticipadas.tramos(p.sueltasQueVan) : const [])
        .conTramosBonificada(
            conBonificada ? _bonificada.tramos(p.deLugarQueVan) : const []);
    // Lo que quien vende aceptó vender igual: vale mientras los repetidos
    // sigan siendo los mismos (lo compara el pedido, por la firma).
    final aceptados = _repetidosAceptados;
    return aceptados == null
        ? conNumeros
        : conNumeros.conRepetidosAceptados(aceptados);
  }

  /// Propone en "del" de cada talonario el número que sigue al último que
  /// esta caja anotó en ese talonario (20-nov-2026; cada talonario el suyo
  /// desde el 30-nov), salvo que quien vende ya haya escrito o borrado algo.
  ///
  /// **En las anticipadas, si ese número (o los que siguen, para las que
  /// lleva) lo tiene alguien para rendir, propone el primero libre después**
  /// (21-nov-2026): si no, VENDER propondría un número que ella misma no deja
  /// vender. Por eso se vuelve a proponer cuando cambia cuántas lleva. La
  /// bonificada no tiene bloques para rendir.
  void _proponerNumero() {
    final caja = _caja;
    final p = _sinNumeros;
    final siguiente = caja == null
        ? null
        : NumerosDeEntradas.siguienteDeLaCaja(caja.id, _ventas, _anulaciones);
    _anticipadas.proponer(
      siguiente,
      siguiente == null
          ? null
          : NumerosDeEntradas.primeroLibreDesde(
              siguiente,
              NumerosDeEntradas.ocupadosParaRendir(_paraRendir?.bloques ?? const []),
              cantidad: p.sueltasQueVan < 1 ? 1 : p.sueltasQueVan,
            ),
    );
    // La bonificada es un solo talonario para todas las fiestas (1-dic-2026):
    // sigue a la última que se vendió, en cualquiera y por cualquier caja.
    final siguienteBon = caja == null
        ? null
        : NumerosDeEntradas.siguienteDeLaBonificada(
            [..._ventas, ..._ventasDeOtras],
            [..._anulaciones, ..._anulacionesDeOtras],
          );
    _bonificada.proponer(siguienteBon, siguienteBon);
  }

  void _elegirFamilia(String? id) => setState(() {
        // La autorización del jefe es para esa familia y esa visita: cambiar
        // de familia la borra.
        if (id != _familiaId) _autorizacion = null;
        _familiaId = id;
        _cantidades.clear();
        _parteAbierta = null;
        _busqueda.clear();
        _proponerNumero();
      });

  /// Desde "En caja": abre la tarjeta de esa familia.
  void _abrirLaFamilia(String id) {
    _aUnaFamilia = true;
    _elegirFamilia(id);
  }

  /// Después de una venta: la pantalla queda lista para la siguiente. La
  /// familia elegida se queda (puede faltarle retirar lo sin cargo).
  void _limpiar() {
    _cantidades.clear();
    _sueltas = null;
    _comprador.clear();
    _dni.clear();
    _descuento.text = '0';
    _anticipadas.limpiar();
    _bonificada.limpiar();
    _repetidosAceptados = null;
  }

  // ── Entregar lo sin cargo ────────────────────────────────────────────────

  /// Entrega una parte por `EntregarParte`, el único camino para guardar una
  /// entrega: mira la nube, pregunta si no hay internet, relee y frena si algo
  /// cambió. Acá solo se muestran los carteles, los mismos que la entrega de
  /// ENTRADAS (`carteles_de_la_entrega.dart`).
  Future<void> _entregar(ContratoAlumno alumno, DatosDeLaParte datos) async {
    if (_frenaSinPermiso()) return;
    if (_ocupado) return;
    setState(() => _entregando = true);
    // Lo que autorizó el jefe, si es de esta familia: `EntregarParte` mira
    // otra vez que lo único que frene sea la deuda y que sea la misma.
    final aut = _autorizacion?.contratoAlumnoId == alumno.id ? _autorizacion : null;
    try {
      final r = await ref.read(entregarParteProvider).entregar(
            eventoId: widget.evento.id,
            contratoAlumnoId: alumno.id,
            datos: datos,
            quien: quienOpera(ref),
            seguirSinInternet: () => seguirSinInternetEnLaEntrega(context, datos.parte),
            excepcion: aut,
          );
      if (!mounted) return;
      // Si estaba en "En caja", ya está: se le entregó.
      if (r is Entregada) {
        ref.read(enCajaProvider(widget.evento.id).notifier).sacar(alumno.id);
      }
      // Sin internet y sin SEGUIR, el formulario queda con lo escrito.
      if (r is! Cancelada) setState(() => _parteAbierta = null);
      await _cargar(silencioso: true);
      if (!mounted) return;
      // Ya se guardó: mientras se lee el cartel, lo que baje se muestra.
      setState(() => _entregando = false);
      await mostrarComoTerminoLaEntrega(context, r, alumno: alumno, datos: datos);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se guardó la entrega. Probá de nuevo.')),
        );
      }
    } finally {
      if (mounted && _entregando) setState(() => _entregando = false);
      _releerSiQuedoPendiente();
    }
  }

  /// MANDAR A CAJA: la familia que debe va a pagar y queda en "En caja"; cuando
  /// el pago baja, salta "pagó todo: ya podés entregar". Se vuelve a la lista.
  void _mandarACaja(ContratoAlumno a) {
    final deuda = _deudas[a.id];
    if (deuda == null) return;
    ref.read(enCajaProvider(widget.evento.id).notifier).mandar(a, deuda);
    _elegirFamilia(null);
  }

  /// ENTREGAR POR EXCEPCIÓN (2-dic-2026): pide el PIN del jefe (sin él si este
  /// equipo está en modo jefe) y, con su OK, las partes de esta familia se
  /// entregan con su ENTREGAR de siempre, **en esta visita**. No guarda nada:
  /// la fila de la excepción la anota `EntregarParte` con cada entrega.
  Future<void> _pedirExcepcion(AlumnoDeVender info) async {
    if (_frenaSinPermiso()) return;
    if (_ocupado) return;
    if (!EntregarPorExcepcion.sePuede(info.alumno, info.deuda)) return;
    final admin = ref.read(adminAuthProvider.notifier);
    final aut = await pedirAutorizacionDeExcepcion(
      context,
      alumnoId: info.id,
      nombre: info.alumno.nombreAlumno.trim(),
      debe: info.deuda.total,
      enModoJefe: ref.read(esRolJefeProvider),
      esElPinDelJefe: admin.esPinMaestro,
      ahora: () => DateTime.now().toUtc(),
    );
    if (aut == null || !mounted) return;
    // Segunda llave: con la ventana abierta pudo cambiar la familia elegida.
    if (_familiaId != info.id || _frenaSinPermiso()) return;
    setState(() => _autorizacion = aut);
  }

  /// PASAR A CAJA: quien vende también tiene Cobros. La familia queda en "En
  /// caja" y se va a la caja de cuotas sin volver a poner el PIN.
  Future<void> _pasarACaja(ContratoAlumno a) async {
    final app = ref.read(appRoleProvider);
    if (!app.esEntradas || !app.permisos.cobros) return;
    final deuda = _deudas[a.id];
    if (deuda != null) {
      ref.read(enCajaProvider(widget.evento.id).notifier).mandar(a, deuda);
    }
    final rol = ref.read(appRoleProvider.notifier);
    Navigator.of(context).popUntil((r) => r.isFirst);
    await rol.pasarACaja();
  }

  bool get _puedePasarACaja {
    final app = ref.watch(appRoleProvider);
    return app.esEntradas && app.permisos.cobros;
  }

  // ── Cobrar y guardar ─────────────────────────────────────────────────────

  Future<void> _cobrar(MedioBarra medio) async {
    if (_frenaSinPermiso()) return;
    final caja = _caja;
    var pedido = _pedido;
    if (caja == null || _ocupado || pedido.falta != null) return;

    // Un número que figura en otra venta no frena: se avisa y se pregunta
    // (1-dic-2026). Lo aceptado vale para estos números; el pedido se vuelve a
    // armar, y si en el medio cambió algo, no se cobra.
    if (pedido.repetidosSinAceptar) {
      final firma = pedido.firmaDeLosRepetidos;
      final igual = await confirmarNumeroRepetido(context, pedido.repetidos);
      if (igual != true || !mounted) return;
      setState(() => _repetidosAceptados = firma);
      pedido = _pedido;
      if (_caja?.id != caja.id ||
          _ocupado ||
          pedido.falta != null ||
          pedido.repetidosSinAceptar) {
        return;
      }
    }

    final CobroBarra? cobro;
    if (pedido.esSinCargo) {
      // Con el 100 % de descuento no hay nada que cobrar: se pregunta y queda
      // anotada, con el descuento.
      final si = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Venta sin cargo'),
          content: Text(
            '${pedido.cantidad == 1 ? 'Es 1 entrada' : 'Son ${pedido.cantidad} entradas'} '
            'con el 100 % de descuento: no se cobra nada. Queda anotada, con '
            'el descuento.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('VOLVER'),
            ),
            FilledButton(
              key: const Key('vender_sin_cargo_confirmar'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('GUARDAR'),
            ),
          ],
        ),
      );
      cobro = si == true ? pedido.cobroPor(MedioBarra.efectivo) : null;
    } else {
      cobro = await pedirCobro(
        context,
        total: pedido.total,
        medio: medio,
        recargoPrendido: pedido.recargoPrendido,
        recargoPct: pedido.recargoPct,
      );
    }
    if (cobro == null || !mounted) return;

    setState(() => _guardando = true);
    VentaEntradas? venta;
    try {
      // La venta se guarda sola; el comprobante, solo si se pide (22-nov-2026).
      venta = await pedido.guardarEn(
        ref.read(entradasDeLaCajaProvider),
        caja: caja,
        cobro: cobro,
        quien: _quienVende.nombre,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se guardó la venta. Probá de nuevo.')),
        );
      }
    }
    if (!mounted) return;
    if (venta == null) {
      setState(() => _guardando = false);
      _releerSiQuedoPendiente();
      return;
    }
    final guardada = venta;
    avisarQueCambioLaVenta(ref, widget.evento.id);
    // El comprobante no se abre solo: lo saca IMPRIMIR EL COMPROBANTE del
    // aviso, si hace falta (22-nov-2026).
    setState(() {
      _ultima = guardada;
      _ultimaRendicion = null;
      _limpiar();
      _guardando = false;
    });
    await _cargar(silencioso: true);
  }

  DatosDelComprobante _datosDelComprobante(VentaEntradas v, {bool copia = false}) {
    ContratoAlumno? alumno;
    for (final a in _alumnos) {
      if (a.id == v.contratoAlumnoId) alumno = a;
    }
    // Si la anularon (desde VENTAS, o el jefe desde otro equipo), la copia
    // sale con ANULADA, como la de VENTAS.
    AnulacionEntradas? anulacion;
    for (final a in _anulaciones) {
      if (a.ventaId == v.id) anulacion = a;
    }
    return DatosDelComprobante(
      venta: v,
      fiesta: _fiesta,
      fechaFiesta: widget.evento.fechaEvento,
      alumno: alumno?.nombreAlumno.trim(),
      mesa: alumno == null ? null : SalonMesas.textoMesasPuerta(alumno),
      copia: copia,
      anulacion: anulacion,
    );
  }

  /// El comprobante de la venta [ventaId], desde su aviso: el original la
  /// primera vez y la COPIA después. [datos] lo arma con o sin COPIA.
  Future<void> _sacarComprobante(
    String ventaId,
    DatosDelComprobante Function({required bool copia}) datos,
  ) async {
    if (_sacandoComprobante) return;
    final copia = _comprobantesQueSalieron.contains(ventaId);
    final d = datos(copia: copia);
    _sacandoComprobante = true;
    try {
      await ref.read(abrirComprobanteDeEntradasProvider)(d, context: context);
      if (mounted) setState(() => _comprobantesQueSalieron.add(ventaId));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${d.rendicion == null ? 'La venta' : 'La rendición'} está guardada. '
            'No se pudo abrir el comprobante: probá de nuevo.',
          ),
        ),
      );
    } finally {
      _sacandoComprobante = false;
    }
  }

  /// El texto del botón del aviso: IMPRIMIR EL COMPROBANTE hasta que salga, y
  /// después VER DE NUEVO (la COPIA).
  String _textoDelComprobante(String ventaId) =>
      _comprobantesQueSalieron.contains(ventaId)
          ? 'VER DE NUEVO'
          : 'IMPRIMIR EL COMPROBANTE';

  /// El comprobante de la rendición [r]: el de su venta, con quién rinde y
  /// cómo quedó lo que se llevó **en ese acto** (`comoQuedo` de [r], no lo
  /// de ahora de `_paraRendir`): el original y la COPIA del aviso dicen lo
  /// mismo, aunque después el jefe anule lo devuelto o marque NO VOLVIERON
  /// (22-nov-2026). Si la anularon, sale con ANULADA, como la de VENTAS.
  DatosDelComprobante _datosDeLaRendicion(
    _Rendida r,
    VentaEntradas v, {
    bool copia = false,
  }) {
    AnulacionEntradas? anulacion;
    for (final a in _anulaciones) {
      if (a.ventaId == v.id) anulacion = a;
    }
    return DatosDelComprobante(
      venta: v,
      fiesta: _fiesta,
      fechaFiesta: widget.evento.fechaEvento,
      copia: copia,
      anulacion: anulacion,
      rendicion: RendicionDelComprobante.alRendir(
        persona: r.persona,
        bloque: r.comoQuedo,
        devolvio: r.devueltas,
        numerosDevueltos: r.numerosDevueltos,
      ),
    );
  }

  /// Cómo quedó lo que se llevó [bloqueId] **justo después de la rendición
  /// recién guardada**, leído una vez de la base de este equipo, con la cuenta
  /// de siempre (`ParaRendir.de`). No depende de que la relectura de VENDER
  /// (`_cargar`, que no avisa si falla) haya andado. Null si no se pudo leer:
  /// el aviso sale sin "le quedan" y el papel sin el renglón del bloque, nunca
  /// con el número de antes de rendir.
  Future<BloqueParaRendir?> _comoQuedo(String bloqueId) async {
    try {
      final id = widget.evento.id;
      final entradas = ref.read(entradasDeLaCajaProvider);
      final movimientos = await entradas.paraRendir(id);
      final ventas = await entradas.ventas(id);
      final anulaciones = await entradas.anulaciones(id);
      return ParaRendir.de(
        movimientos: movimientos,
        ventas: ventas,
        anulaciones: anulaciones,
      ).bloque(bloqueId);
    } catch (_) {
      return null;
    }
  }

  // ── Rendir las entradas para rendir ──────────────────────────────────────

  /// RENDIR, desde el aviso de arriba (21-nov-2026, sección 5 de la SPEC):
  /// quien se llevó entradas para vender por su cuenta trae la plata de lo que
  /// vendió y las que no vendió. La ventana no escribe; acá se guarda, con la
  /// llave de vender, **todo junto o nada** (la venta, si vendió algo, en esta
  /// caja; lo vendido y lo devuelto): lo hace el repositorio en una sola
  /// transacción, y si otro equipo rindió en el medio, no guarda nada.
  ///
  /// Si se vuelve del cobro sin confirmar, la ventana se abre otra vez con lo
  /// que se había cargado.
  ///
  /// **Con plata, el aviso ofrece el comprobante de la rendición** (el de la
  /// venta, con "Recibió" y "Rinde"), como después de una venta: no sale solo
  /// (22-nov-2026). Si solo devolvió, no hay plata ni comprobante: queda el
  /// aviso de arriba.
  Future<void> _rendir() async {
    if (_frenaSinPermiso()) return;
    if (_ocupado) return;
    PedidoDeRendicion? inicial;
    late final PedidoDeRendicion pedido;
    CobroBarra? cobro;
    while (true) {
      final cuenta = _paraRendir;
      if (cuenta == null || !mounted) return;
      final elegido = await mostrarRendirEntradas(
        context,
        cuenta: cuenta,
        hayCaja: _caja != null,
        abrirLaCaja: _abrirCajaParaRendir,
        divisiones: {
          for (final a in _todos)
            if ((a.cursoDivision ?? '').trim().isNotEmpty) a.id: a.cursoDivision!.trim(),
        },
        config: _config,
        hoyAr: ref.read(hoyEnArgentinaProvider)(),
        inicial: inicial,
      );
      if (elegido == null || !mounted || _ocupado) return;
      if (elegido.vendidas > 0 && _caja == null) {
        // La ventana no deja cobrar sin caja; por si se cerró en el medio.
        await _pedirCaja();
        if (!mounted || _caja == null) return;
        inicial = elegido;
        continue;
      }
      if (elegido.vendidas > 0) {
        // La hoja del cobro de siempre, con el recargo apagado: se puede
        // prender si paga por transferencia.
        cobro = await pedirCobro(
          context,
          total: elegido.aCobrar,
          medio: elegido.medio ?? MedioBarra.efectivo,
          recargoPrendido: false,
          recargoPct: _config?.recargoPct ?? 0,
        );
        if (!mounted) return;
        if (cobro == null) {
          inicial = elegido;
          continue;
        }
      }
      pedido = elegido;
      break;
    }
    // Otra vez la llave: el permiso pudo cambiar con la ventana abierta.
    if (_frenaSinPermiso()) return;
    setState(() => _guardando = true);
    _Rendida? rendida;
    try {
      final rendicion = await ref.read(entradasDeLaCajaProvider).rendir(
            caja: _caja,
            bloque: pedido.bloque.dio,
            vendidas: pedido.vendidas,
            devueltas: pedido.devueltas,
            numerosDevueltos: pedido.numerosDevueltos,
            medio: cobro?.medio ?? MedioBarra.efectivo,
            efectivo: cobro?.efectivo ?? 0,
            transferencia: cobro?.transfiere ?? 0,
            recibe: cobro?.recibeQueCuenta,
            recargo: cobro?.recargo ?? 0,
            recargoPct: cobro?.recargoPctQueQueda,
            quien: _quienVende.nombre,
          );
      avisarQueCambioLaVenta(ref, widget.evento.id);
      final hecha = (
        bloqueId: pedido.bloque.id,
        persona: pedido.bloque.persona,
        vendidas: pedido.vendidas,
        devueltas: pedido.devueltas,
        numerosDevueltos: pedido.numerosDevueltos,
        venta: rendicion.venta,
        // Cómo quedó, una sola vez y ahora: el aviso y los dos papeles (el de
        // ahora y la COPIA) dicen lo de este acto. No tira: si no se puede
        // leer, null.
        comoQuedo: mounted ? await _comoQuedo(pedido.bloque.id) : null,
      );
      rendida = hecha;
      if (!mounted) return;
      setState(() {
        _ultima = null;
        _ultimaRendicion = hecha;
        _guardando = false;
      });
      await _cargar(silencioso: true);
    } on StateError {
      // Si ya quedó guardada, lo que falló fue después: no se dice que no.
      if (mounted && rendida == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se guardó: cambió algo mientras cargabas la rendición (otro '
              'equipo rindió o anuló). Revisá y probá de nuevo.',
            ),
          ),
        );
        setState(() => _guardando = false);
        await _cargar(silencioso: true);
      }
    } catch (_) {
      if (mounted && rendida == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se guardó la rendición. Probá de nuevo.')),
        );
      }
    } finally {
      if (mounted && _guardando) setState(() => _guardando = false);
      _releerSiQuedoPendiente();
    }
    // El comprobante de la rendición no se abre solo (22-nov-2026): lo saca
    // IMPRIMIR EL COMPROBANTE del aviso. Si solo devolvió, no hay venta ni
    // comprobante.
  }

  /// ABRIR LA CAJA desde RENDIR: la de VENDER, la misma que se pide al entrar.
  /// Dice si quedó abierta.
  Future<bool> _abrirCajaParaRendir() async {
    await _pedirCaja();
    return _caja != null;
  }

  /// VENTAS: las de esta caja (el jefe ve todas las de la fiesta). Al volver se
  /// relee todo: una venta anulada cambia lo que le queda a esa familia y los
  /// números que están libres.
  Future<void> _abrirVentas() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            VentasDeEntradasScreen(evento: widget.evento, caja: _caja),
      ),
    );
    if (mounted) await _cargar(silencioso: true);
  }

  Future<void> _abrirHistorial() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HistorialDeLasFamiliasScreen(evento: widget.evento, familiaId: _familiaId),
      ),
    );
  }

  /// CERRAR CAJA: como el cierre de cobros (6.9.10: ya no a ciegas). Cerrada, VENDER también se
  /// va (si se quedara, pediría abrir otra caja). Mientras tanto VENDER no pide
  /// caja aunque relea: el cartel de abrir saldría encima del cierre.
  Future<void> _cerrarCaja() async {
    final caja = _caja;
    if (caja == null) return;
    _cerrandoCaja = true;
    bool? cerrada;
    try {
      // Para quien vende, el cierre es de la sesión entera (1-dic-2026): con la
      // caja abierta en una sola fiesta, el de siempre; con varias, todas
      // juntas. **La del jefe queda como siempre**: la de esta fiesta.
      final operadorId = _quienVende.id;
      cerrada = operadorId == null
          ? await Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) =>
                    CerrarCajaEntradasScreen(caja: caja, evento: widget.evento),
              ),
            )
          : await cerrarLaCajaDeEntradas(
              context,
              ref,
              operadorId: operadorId,
              eventos: [widget.evento],
              volver: 'VOLVER A VENDER',
            );
    } finally {
      // Cerrada, VENDER se va: hasta desaparecer no vuelve a pedir caja.
      if (cerrada != true) _cerrandoCaja = false;
    }
    if (!mounted) return;
    if (cerrada == true) {
      await Navigator.of(context).maybePop();
      return;
    }
    await _cargar(silencioso: true);
  }

  /// La planilla de entrega en papel, **una por material** (las pulseras VIP y
  /// las generales llegan y se entregan en tandas distintas).
  Future<void> _imprimirPlanilla(ParteEntrega material, bool blancoYNegro) async {
    try {
      await ref.read(imprimirPlanillaDeEntregaProvider)(
        widget.evento,
        _alumnos,
        material: material,
        retiros: _retiros,
        renglones: [for (final l in _renglones.values) ...l],
        deudas: _deudas,
        blancoYNegro: blancoYNegro,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo armar la planilla. Probá de nuevo.')),
      );
    }
  }

  // ── Pantalla ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final puede = ref.watch(puedeVenderEntradasProvider);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En un celular, corto: al lado van VENTAS y CERRAR CAJA.
            Text(
              MediaQuery.sizeOf(context).width < kVenderAngosto
                  ? 'Vender'
                  : 'Vender entradas',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              _fiesta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          // HISTORIAL (6.9.10): lo que retiró y compró cada familia, también
          // para quien vende (sin las sumas de plata). No pide caja. En un
          // celular no entra acá (con VENTAS y CERRAR CAJA se desbordaba): va
          // como ícono al lado de la planilla.
          if (puede && !_esCelular)
            TextButton(
              key: const Key('vender_historial'),
              onPressed: _ocupado ? null : _abrirHistorial,
              child: const Text('HISTORIAL'),
            ),
          if (puede && _caja != null) ...[
            TextButton(
              key: const Key('vender_ventas'),
              onPressed: _ocupado ? null : _abrirVentas,
              child: const Text('VENTAS'),
            ),
            TextButton(
              key: const Key('vender_cerrar'),
              onPressed: _ocupado ? null : _cerrarCaja,
              child: const Text('CERRAR CAJA'),
            ),
          ],
          const SizedBox(width: 8),
        ],
      ),
      body: !puede
          ? const _Aviso(
              clave: 'vender_sin_permiso',
              texto: kSinPermisoParaVender,
            )
          : _cargando
              ? const Center(child: CircularProgressIndicator())
              : _errorCarga != null
                  ? _Aviso(clave: 'vender_error', texto: _errorCarga!)
                  : _cuerpo(),
    );
  }

  /// PLANILLA, al lado del total de la fiesta: la de entrega en papel, una por
  /// material.
  Widget _menuDeLaPlanilla() => PopupMenuButton<(ParteEntrega, bool)>(
        key: const Key('vender_planilla'),
        tooltip: 'Planilla de entrega',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.print_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 4),
              Text(
                'PLANILLA',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
        onSelected: (e) => _imprimirPlanilla(e.$1, e.$2),
        itemBuilder: (_) => [
          for (final material in ParteEntrega.values)
            for (final bn in const [true, false])
              PopupMenuItem(
                key: Key('vender_planilla_${material.clave}_${bn ? 'bn' : 'color'}'),
                value: (material, bn),
                child: Text(
                  'Planilla de ${material == ParteEntrega.pulseras ? 'pulseras VIP' : 'generales'}'
                  ' (${bn ? 'blanco y negro' : 'color'})',
                ),
              ),
        ],
      );

  bool get _tienePrecio => _config?.tienePrecio ?? false;

  Widget _cuerpo() {
    final familia = _familia;
    final info = familia == null ? null : _info[familia.id];
    final lista = <Widget>[];
    if (_aUnaFamilia && info == null) {
      final todos = [
        for (final a in _alumnos)
          if (_info[a.id] != null) _info[a.id]!,
      ];
      lista
        ..add(FiltrosDeVender(
          todos: todos,
          filtro: _filtro,
          busqueda: _busqueda,
          alBuscar: () => setState(() {}),
          alFiltrar: (f) => setState(() => _filtro = f),
        ))
        ..add(const SizedBox(height: 4));
      final visibles = alumnosQueSeVen(todos, filtro: _filtro, busqueda: _busqueda.text);
      for (var i = 0; i < visibles.length; i++) {
        if (i > 0) lista.add(const Divider(height: 1));
        final a = visibles[i];
        lista.add(RenglonDeVender(
          info: a,
          descuentoPct: _descuentoPct,
          alElegir: () => _elegirFamilia(a.id),
        ));
      }
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _linea(),
            _totalDeLaFiesta(),
            // Solo si alguien tiene entradas sin rendir, y sin plata a la vista.
            if ((_paraRendir?.personas ?? 0) > 0)
              AvisoParaRendirEnVender(
                personas: _paraRendir!.personas,
                alRendir: _ocupado ? null : _rendir,
              ),
            // Quiénes agregaron después del sorteo: el aviso de la entrada, a
            // mano para volver a mirarlo.
            if (_agregaron.hay)
              RenglonAgregaronDespues(
                familias: _agregaron.familias.length,
                alVer: _ocupado ? null : _verQuienesAgregaron,
              ),
            // No tiene que pasar (todos los equipos anotan al sortear). Si pasa,
            // quien vende lo sabe: hasta hoy quedaba en silencio.
            if (_agregaron.sinAnotar)
              const _AvisoEnLinea(
                clave: 'vender_sin_anotar',
                texto: 'No está anotado lo que tenía cada familia al sorteo',
                detalle: 'Por eso hoy todo sale con descuento, también lo que se '
                    'agregó después. Avisale al jefe: lo anota en ENTRADAS → '
                    'PRECIOS, en modo jefe.',
              ),
            if (!_tienePrecio)
              const _AvisoEnLinea(
                clave: 'vender_sin_precio',
                texto: kLaFiestaNoTienePrecio,
                detalle: 'Hasta que lo ponga (ENTRADAS → PRECIOS, en modo jefe) no '
                    'se vende. Lo sin cargo se entrega igual.',
              ),
            ..._enCajaArriba(),
            if (_ultimaRendicion != null) _avisoDeRendicion(_ultimaRendicion!),
            if (_ultima != null) _avisoDeGuardada(_ultima!),
            const SizedBox(height: 10),
            _aQuien(),
            const SizedBox(height: 10),
            if (_aUnaFamilia && info != null) _tarjeta(info),
            ...lista,
            if (!_aUnaFamilia) ..._afuera(),
          ],
        ),
      ),
    );
  }

  /// "Caja abierta · Romi · Todo subido".
  Widget _linea() {
    final conexion = ref.watch(connectivityServiceProvider);
    return StreamBuilder<AppConnectivity>(
      stream: conexion.stream,
      initialData: conexion.currentStatus,
      builder: (context, snap) {
        final linea = lineaDeSubidaDeEntradas(
          hayInternet: snap.data == AppConnectivity.online,
          pendientes: _sinSubir,
          noSePudoContar: _noSePudoContar,
        );
        final sinCaja = _caja == null;
        final color = linea.atencion || sinCaja
            ? Colors.orange.shade800
            : Colors.green.shade700;
        return Row(
          key: const Key('vender_linea'),
          children: [
            Icon(Icons.circle, size: 10, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                sinCaja
                    ? 'Sin caja abierta · ${_quienVende.nombre} · ${linea.texto}'
                    : 'Caja abierta · ${_caja?.operadorNombre ?? _quienVende.nombre} · '
                        '${linea.texto}',
                key: const Key('vender_linea_texto'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// "Pulseras VIP: 24 (entregadas 3) · Generales: 40 (entregadas 0)": cuántas
  /// tienen que llegar de cada material, y cuántas ya se dieron.
  Widget _totalDeLaFiesta() {
    final r = _resumen;
    if (r == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.confirmation_number_outlined, size: 16, color: Colors.grey.shade700),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Total de la fiesta · ',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: r.texto),
                ],
              ),
              key: const Key('vender_total_fiesta'),
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade800),
            ),
          ),
          if (_esCelular && ref.watch(puedeVenderEntradasProvider))
            IconButton(
              key: const Key('vender_historial'),
              tooltip: 'Historial de las familias',
              icon: const Icon(Icons.history),
              onPressed: _ocupado ? null : _abrirHistorial,
            ),
          _menuDeLaPlanilla(),
        ],
      ),
    );
  }

  bool get _esCelular => CortesPantalla.esCelular(MediaQuery.sizeOf(context).width);

  /// Las familias que se mandaron a la caja: las que ya pagaron todo (con
  /// ENTREGAR) y las que todavía deben.
  List<Widget> _enCajaArriba() {
    final enCaja = ref.watch(enCajaProvider(widget.evento.id));
    if (enCaja.vacia) return const [];
    final verde = Colors.green.shade700;
    final ambar = Colors.orange.shade800;
    final notifier = ref.read(enCajaProvider(widget.evento.id).notifier);
    return [
      for (final f in enCaja.pagaron)
        Builder(builder: (context) {
          final info = _info[f.alumnoId];
          final libre = info != null && info.bloqueo == BloqueoRetiro.ninguno;
          return Container(
            key: Key('vender_pago_${f.alumnoId}'),
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            decoration: BoxDecoration(
              color: verde.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: verde.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle, color: verde),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    libre
                        ? '${f.nombre} pagó todo: ya podés entregar'
                        : '${f.nombre} pagó, pero todavía no se puede entregar: '
                            'abrila para ver por qué',
                    key: Key('vender_pago_texto_${f.alumnoId}'),
                    style: TextStyle(fontWeight: FontWeight.w700, color: verde),
                  ),
                ),
                // En el celular el texto llegaba pegado al botón (muestras del
                // 20-nov-2026).
                const SizedBox(width: 8),
                if (info != null)
                  FilledButton(
                    key: Key('vender_pago_abrir_${f.alumnoId}'),
                    style: FilledButton.styleFrom(backgroundColor: verde),
                    onPressed: _ocupado ? null : () => _abrirLaFamilia(f.alumnoId),
                    child: Text(libre ? 'ENTREGAR' : 'ABRIR'),
                  ),
                IconButton(
                  tooltip: 'Sacar el aviso',
                  onPressed: () => notifier.sacar(f.alumnoId),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          );
        }),
      if (enCaja.esperando.isNotEmpty)
        Container(
          key: const Key('vender_en_caja'),
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ambar.withValues(alpha: 0.6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'En caja: cuando paguen, avisa acá',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ambar),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final f in enCaja.esperando)
                    InputChip(
                      key: Key('vender_en_caja_${f.alumnoId}'),
                      label: Text(
                        f.pagoUnaParte
                            ? '${f.nombre} · pagó una parte · faltan ${pesos(f.debe)}'
                            : '${f.nombre} · debe ${pesos(f.debe)}',
                      ),
                      onPressed: () => _abrirLaFamilia(f.alumnoId),
                      onDeleted: () => notifier.sacar(f.alumnoId),
                    ),
                ],
              ),
            ],
          ),
        ),
    ];
  }

  Widget _avisoDeGuardada(VentaEntradas v) {
    final verde = Colors.green.shade700;
    return Container(
      key: const Key('vender_guardada'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: verde.withValues(alpha: 0.1),
        border: Border.all(color: verde.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, color: verde),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Venta ${ComprobanteEntradasPdf.numero(v)} guardada · '
                  '${v.cantidad == 1 ? '1 entrada' : '${v.cantidad} entradas'} · '
                  '${pesos(v.cobrado)}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: verde),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                key: const Key('vender_ver_comprobante'),
                onPressed: () => _sacarComprobante(
                  v.id,
                  ({required copia}) => _datosDelComprobante(v, copia: copia),
                ),
                child: Text(_textoDelComprobante(v.id)),
              ),
              IconButton(
                tooltip: 'Sacar el aviso',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _ultima = null),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// "Rendición guardada · PÉREZ, JUAN · vendió 15 · devolvió 5 · le quedan 0 ·
  /// $ 120.000", con IMPRIMIR EL COMPROBANTE si hubo plata (nada sale solo). Si
  /// solo devolvió, "Devolución guardada" y nada más: no hay comprobante. Lo
  /// que le quedó es el de ese acto (`comoQuedo` de [r]), como en el papel:
  /// lo de ahora lo dice el aviso de las entradas para rendir.
  Widget _avisoDeRendicion(_Rendida r) {
    final verde = Colors.green.shade700;
    final quedan = r.comoQuedo?.sinRendir;
    final venta = r.venta;
    final texto = [
      r.vendidas > 0 ? 'Rendición guardada' : 'Devolución guardada',
      r.persona,
      if (r.vendidas > 0) 'vendió ${r.vendidas}',
      if (r.devueltas > 0) 'devolvió ${r.devueltas}',
      if (quedan != null) 'le quedan $quedan',
      if (venta != null) pesos(venta.cobrado),
    ].join(' · ');
    return Container(
      key: const Key('vender_rendicion_guardada'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: verde.withValues(alpha: 0.1),
        border: Border.all(color: verde.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: verde),
          const SizedBox(width: 8),
          Expanded(
            // Un Wrap: en un celular el botón baja de renglón en vez de
            // apretar el texto.
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                Text(
                  texto,
                  key: const Key('vender_rendicion_guardada_texto'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: verde),
                ),
                if (venta != null)
                  TextButton(
                    key: const Key('vender_ver_comprobante_rendicion'),
                    onPressed: () => _sacarComprobante(
                      venta.id,
                      ({required copia}) =>
                          _datosDeLaRendicion(r, venta, copia: copia),
                    ),
                    child: Text(_textoDelComprobante(venta.id)),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sacar el aviso',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() => _ultimaRendicion = null),
          ),
        ],
      ),
    );
  }

  Widget _aQuien() => SegmentedButton<bool>(
        key: const Key('vender_a_quien'),
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: true, label: Text('Un alumno de la fiesta')),
          ButtonSegment(value: false, label: Text('Alguien de afuera')),
        ],
        selected: {_aUnaFamilia},
        onSelectionChanged: (s) => setState(() {
          _aUnaFamilia = s.first;
          _cantidades.clear();
          _sueltas = null;
          _parteAbierta = null;
          _proponerNumero();
        }),
      );

  // ── La tarjeta del alumno ────────────────────────────────────────────────

  Widget _tarjeta(AlumnoDeVender info) {
    final a = info.alumno;
    final chip = info.chip;
    final enCaja = ref.watch(enCajaProvider(widget.evento.id)).contiene(a.id);
    return Card(
      key: const Key('vender_familia_elegida'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: a.nombreAlumno.trim(),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            TextSpan(
                              text: ' · ${info.divisionYMesa}',
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                        key: const Key('vender_familia_nombre'),
                      ),
                      if (!info.marcaEnLugarDelChip)
                        ChipDeVender(
                          chip.texto,
                          key: const Key('vender_familia_estado'),
                          color: chip.color,
                          icono: chip.icono,
                        ),
                      if (info.excepcion.hay)
                        MarcaDeExcepcion(
                          key: const Key('vender_familia_excepcion'),
                          excepcion: info.excepcion,
                          alumno: a.nombreAlumno.trim(),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('vender_cambiar_familia'),
                  onPressed: _ocupado ? null : () => _elegirFamilia(null),
                  child: const Text('CAMBIAR'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            BloqueGratis(
              alumno: a,
              estado: info.estado,
              deuda: info.deuda,
              bloqueo: info.bloqueo,
              abierta: _parteAbierta,
              ocupado: _ocupado,
              deOtros: EntregaPorPartes.numerosDeOtros(
                _todos,
                _retiros,
                [for (final l in _renglones.values) ...l],
                salvo: a.id,
              ),
              retiro: _retiros[a.id],
              renglones: _renglones[a.id] ?? const [],
              enCaja: enCaja,
              puedePasarACaja: _puedePasarACaja,
              porExcepcion: _autorizacion?.contratoAlumnoId == a.id &&
                      EntregarPorExcepcion.sigueValiendo(
                        _autorizacion,
                        alumnoId: a.id,
                        deuda: info.deuda,
                      )
                  ? _autorizacion
                  : null,
              sePuedePorExcepcion: EntregarPorExcepcion.sePuede(a, info.deuda),
              porQueNoPorExcepcion: EntregarPorExcepcion.porQueNo(a, info.deuda),
              alPedirExcepcion: () => _pedirExcepcion(info),
              alAbrir: (p) => setState(() => _parteAbierta = p),
              alCancelar: () => setState(() => _parteAbierta = null),
              alConfirmar: (datos) => _entregar(a, datos),
              alMandarACaja: () => _mandarACaja(a),
              alPasarACaja: () => _pasarACaja(a),
            ),
            const SizedBox(height: 12),
            _aPagar(info),
          ],
        ),
      ),
    );
  }

  /// A PAGAR: lo de su mesa adicional y sus sillas extra que ya pagó entero,
  /// con su precio, y el cobro.
  Widget _aPagar(AlumnoDeVender info) {
    final gris = Colors.grey.shade700;
    final lineas = info.aPagar.lineas;
    final hijos = <Widget>[
      Row(
        children: [
          const Expanded(
            child: Text(
              'A PAGAR',
              key: Key('vender_a_pagar_titulo'),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
              ),
            ),
          ),
          Text('Se cobra en esta caja', style: TextStyle(fontSize: 12.5, color: gris)),
        ],
      ),
    ];
    if (lineas.isEmpty) {
      hijos.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Nada: no tiene mesa adicional ni sillas extra.',
          key: const Key('vender_nada_a_pagar'),
          style: TextStyle(color: gris),
        ),
      ));
    } else if (!_tienePrecio) {
      hijos.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('$kLaFiestaNoTienePrecio.', style: TextStyle(color: gris)),
      ));
    } else {
      final p = _pedido;
      final cuentas = _lineasDe(info);
      // Con la cuenta para revisar (la misma regla que el diálogo de la
      // entrega), las líneas se ven apagadas y no se vende nada: el porqué va
      // abajo, sin quién compra ni cobro.
      final frenadas = info.lugares.frenada != null;
      hijos.add(LineasAPagar(
        aPagar: info.aPagar,
        quedan: cuentas.quedan,
        aConfirmar: cuentas.aConfirmar,
        cantidades: cuentas.lleva,
        alCambiar: (i, n) => setState(() {
          _cantidades[claveDeLinea(lineas[i])] = n;
          _proponerNumero();
        }),
        precioConDescuento: p.precioDeLugar ?? 0,
        precioEntero: _config?.valorEntrada ?? 0,
        precioDelDia: p.precioDeHoy ?? 0,
        rigeLaAnticipada: p.rigeLaAnticipada,
        descuentoPct: _descuentoPct,
        frenadas: frenadas,
      ));
      // Cada línea ya dice "Ya compró las de esta línea": abajo no se repite
      // (revisión del 20-nov-2026).
      final todasDicenYaCompro = !frenadas &&
          lineas.any((l) => l.entradas > 0) &&
          [
            for (var i = 0; i < lineas.length; i++)
              lineas[i].entradas <= 0 ||
                  (cuentas.quedan[i] <= 0 && cuentas.aConfirmar[i] <= 0),
          ].every((b) => b);
      final porQueNo = info.lugares.porQueNoSeVende;
      if (porQueNo != null) {
        // Sin nada para comprar hoy no se pide quién compra ni se cobra. Lo que
        // espera el pago ya lo dice cada línea ("A confirmar: falta pagarla en
        // caja"): no se repite abajo.
        if (porQueNo != info.lugares.textoAConfirmar && !todasDicenYaCompro) {
          hijos.add(Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              porQueNo,
              key: const Key('vender_a_pagar_motivo'),
              style: TextStyle(fontWeight: FontWeight.w600, color: gris),
            ),
          ));
        }
      } else {
        hijos.addAll([
          const Divider(height: 20),
          _quienCompra(),
          const SizedBox(height: 12),
          ..._talonariosDeLaFamilia(p),
          const SizedBox(height: 12),
          _total(p),
        ]);
      }
    }
    return Container(
      key: const Key('vender_a_pagar'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0x80D4AF37)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: hijos,
      ),
    );
  }

  // ── Alguien de afuera ────────────────────────────────────────────────────

  List<Widget> _afuera() {
    if (!_tienePrecio) return const [];
    final p = _pedido;
    return [
      _quienCompra(),
      const SizedBox(height: 8),
      const Divider(height: 1),
      _renglonDeAfuera(p),
      if (!p.puedeDescontar)
        Text(
          'El descuento a mano: $kSoloEnModoJefe, o si el jefe lo permite en '
          'PRECIOS.',
          key: const Key('vender_descuento_motivo'),
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
      const SizedBox(height: 12),
      _talonario(p, _anticipadas),
      const SizedBox(height: 12),
      _total(p),
    ];
  }

  Widget _quienCompra() => LayoutBuilder(
        builder: (context, caja) {
          final angosto = caja.maxWidth < kVenderAngosto;
          final comprador = TextField(
            key: const Key('vender_comprador'),
            controller: _comprador,
            textCapitalization: TextCapitalization.characters,
            // En un celular el rótulo largo se cortaba ("…de quien co…", muestras
            // del 20-nov): va corto, y lo que se pide abajo, como ayuda.
            decoration: InputDecoration(
              labelText: angosto ? 'Quien compra' : 'Nombre y apellido de quien compra',
              hintText: angosto ? 'Nombre y apellido' : null,
            ),
            onChanged: (_) => setState(() {}),
          );
          final dni = TextField(
            key: const Key('vender_dni'),
            controller: _dni,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'DNI (opcional)'),
          );
          // En un celular, uno debajo del otro: lado a lado los rótulos no
          // entran.
          if (angosto) {
            return Column(
              children: [comprador, const SizedBox(height: 8), dni],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: comprador),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: dni),
            ],
          );
        },
      );

  /// Las entradas de alguien de afuera: al precio del día, con el descuento a
  /// mano si se puede.
  Widget _renglonDeAfuera(PedidoDeEntradas p) {
    final titulo = p.rigeLaAnticipada ? 'Entradas (anticipada)' : 'Entradas';
    final detalle = p.descuentoQueVa > 0
        ? '${pesos(p.precioDeHoy ?? 0)} c/u · con el descuento, '
            '${pesos(RenglonEntradas.precioCon(p.precioDeHoy ?? 0, p.descuentoQueVa))}'
        : '${pesos(p.precioDeHoy ?? 0)} c/u';
    final descuento = SizedBox(
        width: 120,
        child: Tooltip(
          message: p.puedeDescontar
              ? 'Descuento a mano sobre estas entradas'
              : kSoloEnModoJefe,
          child: TextField(
            key: const Key('vender_descuento'),
            controller: _descuento,
            enabled: p.puedeDescontar,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],
            decoration: const InputDecoration(
              labelText: 'Descuento',
              suffixText: '%',
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
      );
    // En un celular el descuento va en su propio renglón: al lado de la
    // cantidad y el subtotal, en 360 px se salía del ancho (revisión del
    // 20-nov-2026).
    ControlDeCantidad controles({required bool conDescuento}) => ControlDeCantidad(
          clave: 'vender_sueltas',
          cantidad: p.sueltasQueVan,
          subtotal: p.sueltasQueVan *
              RenglonEntradas.precioCon(p.precioDeHoy ?? 0, p.descuentoQueVa),
          alCambiar: (n) => setState(() {
            _sueltas = n < 0 ? 0 : n;
            _proponerNumero();
          }),
          antes: conDescuento ? descuento : null,
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, caja) {
          final nombre = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(detalle, style: TextStyle(color: Colors.grey.shade700)),
            ],
          );
          // En la PC, el nombre a la izquierda y la cantidad y el subtotal
          // contra el borde derecho. En un celular, los controles debajo.
          if (caja.maxWidth < kVenderAngosto) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                nombre,
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerLeft, child: descuento),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: controles(conDescuento: false),
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: nombre),
              const SizedBox(width: 12),
              controles(conDescuento: true),
            ],
          );
        },
      ),
    );
  }

  // ── El talonario y el total ──────────────────────────────────────────────

  /// Los casilleros de una venta a una familia (30-nov-2026): **la app
  /// reconoce sola qué lleva descuento**. Lo que tenía al sorteo (con
  /// descuento) sale del talonario de la entrada bonificada; lo que agregó
  /// después (sin descuento), del de las anticipadas. Si lleva de los dos,
  /// los dos casilleros; si todavía no lleva nada, el de las anticipadas.
  List<Widget> _talonariosDeLaFamilia(PedidoDeEntradas p) {
    final bon = p.deLugarQueVan > 0;
    final ant = p.sueltasQueVan > 0 || !bon;
    return [
      if (bon) _talonario(p, _bonificada),
      if (bon && ant) const SizedBox(height: 12),
      if (ant) _talonario(p, _anticipadas),
    ];
  }

  /// El talonario [c]: el de las anticipadas (lo sin descuento) o el de la
  /// entrada bonificada (lo con descuento de una familia). Viene propuesto el
  /// número que sigue al último que esta caja anotó en ese talonario; se puede
  /// cambiar. **Sin número no se vende** (22-nov-2026: lo dice
  /// `PedidoDeEntradas.falta`).
  Widget _talonario(PedidoDeEntradas p, _Casilleros c) {
    final esBonificada = identical(c, _bonificada);
    final k = c.prefijo;
    Widget campo(String clave, TextEditingController control, String rotulo) =>
        SizedBox(
          width: 120,
          child: TextField(
            key: Key(clave),
            controller: control,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: rotulo, isDense: true),
            onChanged: (_) => setState(() => c.delTocado = true),
          ),
        );
    final tramos = esBonificada ? p.tramosBonificada : p.tramos;
    final ultimo = tramos.isEmpty ? null : tramos.last;
    final alCalculado = Text(
      // Como en la entrega: el "al" del último tramo sale solo.
      ultimo == null ||
              ultimo.hasta < ultimo.desde ||
              (c.dosTramos && tramos.length < 2)
          ? 'al …'
          : 'al ${ultimo.hasta}',
      key: Key('${k}_al_calculado'),
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    );
    final n = esBonificada ? p.deLugarQueVan : p.sueltasQueVan;
    // El título nombra el talonario de papel (1-dic-2026): el de anticipadas
    // es de esta fiesta; el de bonificados, uno solo para todas.
    final nombre = esBonificada
        ? 'Talonario de BONIFICADOS (uno solo, para todas las fiestas)'
        : 'Talonario de ANTICIPADAS de $_fiesta';
    final String ayuda;
    if (!c.hayPropuesta) {
      ayuda = esBonificada
          ? 'Obligatorio: escribí el primer número de las entradas bonificadas que '
              'entregás.'
          : 'Obligatorio: escribí el primer número de las anticipadas que '
              'entregás.';
    } else if (c.propuestaSaltoUnBloque) {
      ayuda = 'Obligatorio. Viene el primer número libre después del último que '
          'vendió esta caja (los del medio los tiene alguien para rendir): '
          'revisalo con el talonario.';
    } else {
      ayuda = esBonificada
          ? 'Obligatorio. Viene el número que sigue a la última entrada bonificada '
              'que se vendió, en cualquier fiesta: revisalo con el talonario.'
          : 'Obligatorio. Viene el número que sigue al último que vendió esta '
              'caja: revisalo con el talonario.';
    }
    final repetidos = p.repetidosDe(
      esBonificada ? TalonarioDeEntradas.bonificada : TalonarioDeEntradas.anticipadas,
    );
    final rojo = Theme.of(context).colorScheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n > 0 ? '$nombre · ${n == 1 ? 'la que paga' : 'las $n que paga'}' : nombre,
          key: Key('${k}_talonario_titulo'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        // A una familia, lo sin descuento sale del talonario de anticipadas de
        // su fiesta, no del de bonificados: se dice, porque el papel se sacaba
        // del otro y quedaba anotado el número propuesto.
        if (!esBonificada && p.familiaId != null && p.sueltasQueVan > 0)
          Text(
            'Sin descuento: el papel sale del talonario de anticipadas de '
            '$_fiesta, no del de bonificados.',
            key: const Key('vender_sin_descuento_talonario'),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
        Text(
          ayuda,
          key: Key('${k}_talonario_ayuda'),
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
        // Un número que figura en otra venta no frena (1-dic-2026): se avisa
        // acá y, al cobrar, se pregunta.
        if (repetidos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${repetidos.map((r) => r.texto).join(' ')} Si tenés ese papel en '
              'la mano, lo podés vender igual: queda para revisar y lo corrige '
              'el jefe.',
              key: Key('${k}_repetido'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: rojo,
              ),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            campo('${k}_del', c.del, 'Del'),
            if (!c.dosTramos) alCalculado,
            if (c.dosTramos) ...[
              campo('${k}_al', c.al, 'Al'),
              campo('${k}_del_2', c.del2, 'Del'),
              alCalculado,
            ],
            TextButton(
              key: Key('${k}_dos_tramos'),
              onPressed: () => setState(() {
                c.dosTramos = !c.dosTramos;
                c.delTocado = true;
                c.al.clear();
                c.del2.clear();
              }),
              child: Text(
                c.dosTramos ? 'Un solo tramo' : 'El talonario salta: dos tramos',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _total(PedidoDeEntradas p) {
    final falta = p.falta;
    final apagado = falta != null || _ocupado;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(thickness: 2, color: Color(0x80D4AF37)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                'Total a pagar · ${p.cantidad == 1 ? '1 entrada' : '${p.cantidad} entradas'}',
                key: const Key('vender_cantidad'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            Text(
              pesos(p.total),
              key: const Key('vender_total'),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        if (falta != null)
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 6),
            child: Text(
              falta,
              key: const Key('vender_falta'),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                // Mientras falta quién compra es una guía, no un error: en rojo,
                // apenas se elige una familia (que viene con sus entradas
                // cargadas) o justo después de una venta, asusta.
                color: _comprador.text.trim().isEmpty
                    ? Colors.grey.shade700
                    : Theme.of(context).colorScheme.error,
              ),
            ),
          )
        else
          const SizedBox(height: 8),
        if (_caja == null)
          FilledButton.icon(
            key: const Key('vender_abrir_caja'),
            onPressed: _ocupado ? null : _pedirCaja,
            icon: const Icon(Icons.point_of_sale),
            label: const Text('ABRIR LA CAJA'),
          )
        else if (p.esSinCargo)
          FilledButton(
            key: const Key('vender_sin_cargo'),
            onPressed: apagado ? null : () => _cobrar(MedioBarra.efectivo),
            child: const Text('GUARDAR SIN CARGO'),
          )
        else
          LayoutBuilder(
            builder: (context, caja) {
              final medios = [
                ('vender_efectivo', 'EFECTIVO', MedioBarra.efectivo),
                ('vender_transferencia', 'TRANSFERENCIA', MedioBarra.transferencia),
                ('vender_mixto', 'MIXTO', MedioBarra.mixto),
              ];
              Widget boton(String clave, String texto, MedioBarra medio) => FilledButton(
                    key: Key(clave),
                    onPressed: apagado ? null : () => _cobrar(medio),
                    child: Text(texto),
                  );
              // En un celular, uno debajo del otro: lado a lado
              // "TRANSFERENCIA" no entra y se parte en dos renglones.
              if (caja.maxWidth < kVenderAngosto) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (clave, texto, medio) in medios)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: boton(clave, texto, medio),
                      ),
                  ],
                );
              }
              return Row(
                children: [
                  for (final (clave, texto, medio) in medios)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: boton(clave, texto, medio),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

/// Un aviso a pantalla entera: sin permiso, o si no se pudo leer.
class _Aviso extends StatelessWidget {
  final String clave;
  final String texto;

  const _Aviso({required this.clave, required this.texto});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            texto,
            key: Key(clave),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
      );
}

/// Un aviso en la pantalla, arriba: la fiesta sin precio.
class _AvisoEnLinea extends StatelessWidget {
  final String clave;
  final String texto;
  final String detalle;

  const _AvisoEnLinea({required this.clave, required this.texto, required this.detalle});

  @override
  Widget build(BuildContext context) {
    final color = Colors.amber.shade900;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        border: Border.all(color: Colors.amber.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            texto,
            key: Key(clave),
            style: TextStyle(color: color, fontWeight: FontWeight.w800),
          ),
          Text(detalle, style: TextStyle(color: color)),
        ],
      ),
    );
  }
}

/// Los casilleros de un talonario en VENDER (30-nov-2026: las anticipadas y la
/// entrada bonificada tienen los suyos). [prefijo] arma las claves: `vender`
/// son las de siempre (`vender_del`, `vender_al`, ...), las de las anticipadas.
class _Casilleros {
  final String prefijo;
  final del = TextEditingController();
  final al = TextEditingController();
  final del2 = TextEditingController();
  bool dosTramos = false;

  /// Quien vende escribió el número: ya no se le propone otro.
  bool delTocado = false;

  /// En "Del" vino propuesto el número que sigue al último que esta caja anotó
  /// en este talonario. Sin ventas con número (la primera), no hay propuesta y
  /// el casillero viene vacío: el texto de abajo no dice que trae uno.
  bool hayPropuesta = false;

  /// El "del" propuesto saltó los números que alguien tiene para rendir.
  bool propuestaSaltoUnBloque = false;

  _Casilleros(this.prefijo);

  /// Los números escritos. Con un solo tramo, el "al" se calcula solo, como en
  /// la entrega.
  List<TramoTalonario> tramos(int cantidad) {
    final d = int.tryParse(del.text.trim());
    if (d == null) return const [];
    if (!dosTramos) return [TramoTalonario(d, d + cantidad - 1)];
    final a = int.tryParse(al.text.trim());
    if (a == null) return [TramoTalonario(d, d)];
    final primero = TramoTalonario(d, a);
    final resto = cantidad - primero.cantidad;
    final d2 = int.tryParse(del2.text.trim());
    if (d2 == null || resto < 1) return [primero];
    return [primero, TramoTalonario(d2, d2 + resto - 1)];
  }

  /// Pone [n] en "del", salvo que quien vende ya haya escrito o borrado algo.
  /// [siguiente] es el que sigue al último de la caja: si [n] es otro, saltó
  /// un bloque para rendir.
  void proponer(int? siguiente, int? n) {
    if (delTocado || dosTramos) return;
    del.text = n?.toString() ?? '';
    hayPropuesta = n != null;
    propuestaSaltoUnBloque = n != null && n != siguiente;
  }

  void limpiar() {
    dosTramos = false;
    delTocado = false;
    del.clear();
    al.clear();
    del2.clear();
  }

  void dispose() {
    del.dispose();
    al.dispose();
    del2.dispose();
  }
}
