import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate, Platform;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/local_database.dart';
import '../database/sync_queue.dart';
import '../utils/uuid_utils.dart';
import 'borrados_de_otra_pc.dart';
import 'cambios_que_gano_la_nube.dart';
import 'connectivity_service.dart';
import 'contrato_al_bajar.dart';
import 'cuerpo_del_broadcast.dart';
import 'pulso_entre_equipos.dart';
import 'instalacion_id.dart';
import 'reloj_del_motor.dart';
import 'respuesta_de_la_nube.dart';
import 'subir_sin_pisar.dart';
import '../../features/cierre_caja/cierre_caja_sync_config.dart';
import '../../features/eventos/repositories/contratos_repository.dart';
import '../../features/eventos/repositories/mora_congelada_repository.dart';
import '../../features/mi_empresa/repositories/finanzas_repository.dart';
import '../../features/eventos/services/mora_tracked_recovery.dart';
import '../../features/eventos/services/revision_mora_constancia.dart';
import '../../models/contrato_alumno.dart';

export 'respuesta_de_la_nube.dart' show esCaidaDeLaNube, kSinPermisoParaSubir;

/// Estado del motor de sincronización.
enum SyncStatus { idle, wakingUp, syncing, probing, error, offline }

/// Resultado del último chequeo remoto (sin descargar datos).
class RemoteProbeInfo {
  final int remoteChangeCount;
  final DateTime? lastProbeAt;
  final bool probeSucceeded;
  final String? probeError;

  const RemoteProbeInfo({
    this.remoteChangeCount = 0,
    this.lastProbeAt,
    this.probeSucceeded = false,
    this.probeError,
  });

  bool get hasRemoteChanges => probeSucceeded && remoteChangeCount > 0;
}

/// Hasta dónde puede avanzar el marcador de "última bajada" de una tabla.
///
/// El pull incremental pide `updated_at > marcador`, así que el marcador es una
/// promesa: *todo lo anterior ya está escrito localmente*. Cuando una fila baja
/// pero no se escribe —porque tiene un cambio local sin subir y no se la quiere
/// pisar— esa promesa se rompe, y si el marcador avanza igual la fila queda del
/// otro lado del filtro y **no se vuelve a pedir nunca**.
///
/// Por eso, si hubo alguna retenida, la marca se queda un milisegundo antes de
/// la más vieja: la próxima pasada la vuelve a traer. Cuesta re-bajar unas pocas
/// filas por ciclo y paga no perder ninguna.
String marcadorPullSeguro({
  required String ahora,
  DateTime? pendienteMasVieja,
}) {
  if (pendienteMasVieja == null) return ahora;
  return pendienteMasVieja
      .toUtc()
      .subtract(const Duration(milliseconds: 1))
      .toIso8601String();
}

/// Hasta dónde llegó de verdad una bajada, según el reloj del servidor.
///
/// El marcador se compara contra `updated_at`, que lo sella Postgres con su
/// propio `now()`. Sacarlo del reloj de la PC —`DateTime.now()`— mete la
/// diferencia entre los dos relojes adentro del filtro: una PC adelantada
/// guarda un marcador del futuro y se saltea, para siempre y sin un solo error
/// en el log, las filas que se escriban en esa ventana. Una atrasada re-baja lo
/// mismo indefinidamente.
///
/// La marca correcta es el `updated_at` más alto de lo que se acaba de bajar:
/// sale del mismo reloj contra el que se va a comparar, no cuesta un request
/// extra, y siempre queda por detrás de "ahora" — o sea que en la duda re-pide,
/// nunca saltea.
///
/// Devuelve `null` si ninguna fila trajo una fecha legible. En ese caso el
/// llamador tiene que **dejar el marcador donde estaba**: no hay de dónde
/// sacarlo, y inventarlo es exactamente cómo se pierden filas.
String? marcaDeLoBajado(
  Iterable<Map<String, dynamic>> filas,
  String columnaFecha,
) {
  DateTime? maxima;
  for (final fila in filas) {
    final crudo = fila[columnaFecha];
    if (crudo == null) continue;
    final fecha = DateTime.tryParse(crudo.toString())?.toUtc();
    if (fecha == null) continue;
    if (maxima == null || fecha.isAfter(maxima)) maxima = fecha;
  }
  return maxima?.toIso8601String();
}

/// Si una fila que bajó de la nube trae algo que acá no estaba.
///
/// Decide si vale la pena avisarles a las pantallas (ver `cambiosBajadosStream`).
/// No alcanza con "bajaron filas": con el marcador retenido por un cambio local
/// sin subir (`marcadorPullSeguro`), cada bajada vuelve a traer las mismas
/// filas, y avisar por eso sería refrescar pantallas por nada.
///
/// [existeLocal] en `false` es fila nueva. Las fechas se comparan como instante:
/// la base local y Postgres no escriben el mismo texto para la misma hora.
bool filaEsNovedad({
  required bool existeLocal,
  required Object? versionLocal,
  required Object? versionNube,
}) {
  if (!existeLocal) return true;
  final local = DateTime.tryParse(versionLocal?.toString() ?? '')?.toUtc();
  final nube = DateTime.tryParse(versionNube?.toString() ?? '')?.toUtc();
  if (local == null || nube == null) {
    return versionLocal?.toString() != versionNube?.toString();
  }
  return !local.isAtSameMomentAs(nube);
}

/// Si lo que se sube es solo el latido de una sesión de caja y nada más.
///
/// El latido encola `{id, last_heartbeat, updated_at}`. Si en la cola había un
/// cambio real de esa sesión (apertura, cierre, arqueo), la cola fusiona los dos
/// y el payload trae más columnas: eso sí es novedad y sí lleva pulso.
bool esSoloLatido(
  String tabla,
  SyncOperation operacion,
  Map<String, dynamic> payload,
) {
  if (tabla != 'sesiones_caja' || operacion != SyncOperation.update) {
    return false;
  }
  const delLatido = {'id', 'last_heartbeat', 'updated_at'};
  return payload.containsKey('last_heartbeat') &&
      payload.keys.every(delLatido.contains);
}

/// Cómo se guarda en SQLite un valor que bajó de la nube.
///
/// Las columnas `jsonb` (el detalle por mesa, los acompañantes) llegan como
/// lista o mapa y se guardan como **JSON**. Antes se guardaban con `toString()`
/// —`[{n: 1, precio: 70000.0, …}]`—, que no es JSON: `MesaExtraItem.listFromJson`
/// no lo podía leer, el detalle por mesa quedaba vacío en la PC que lo bajaba, y
/// al volver a subir la fila ese texto roto viajaba a la nube.
dynamic valorParaSqlite(dynamic value) {
  if (value is List || value is Map) return jsonEncode(value);
  if (value is bool) return value ? 1 : 0;
  return value;
}

/// Con cuántos intentos fallidos una entrada de la cola se considera trabada.
const int intentosParaTrabado = 10;

/// Cuánto esperar antes de volver a intentar algo que no salió contra la nube:
/// una subida, o ver si la nube volvió (6.3.3).
///
/// [intento] cuenta desde 0. Crece hasta 5 minutos y se queda ahí **para
/// siempre**: lo que no subió no se abandona nunca, pero una nube caída tampoco
/// se martilla. Lo que reinicia la cuenta es que algo salga bien o que vuelva
/// la red.
Duration esperaCreciente(int intento) {
  const pasos = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];
  if (intento <= 0) return pasos.first;
  return intento < pasos.length ? pasos[intento] : pasos.last;
}

/// Las cajas de la barra que este equipo tiene cerradas (6-dic-2026).
Future<Set<String>> cajasCerradasEnLaBase(DatabaseExecutor db) async {
  try {
    final filas = await db.query('barra_cajas', columns: ['id'], where: 'cerrada_at IS NOT NULL');
    return {for (final f in filas) f['id'] as String};
  } catch (_) {
    return const {};
  }
}

/// Si la fila [enLaNube] de una caja que este equipo tiene cerrada ([cerradasAca]) la
/// volvería a abrir: entonces no se baja (6-dic-2026).
bool cajaQueNoSeReabre(Set<String> cerradasAca, String id, Map<String, dynamic> enLaNube) =>
    cerradasAca.contains(id) && enLaNube['cerrada_at'] == null;

/// Qué entradas de la cola se intentan en esta pasada: las frescas siempre, y
/// las trabadas solo cuando les toca el reintento, **todas juntas**.
List<SyncQueueEntry> entradasDeEstaPasada(
  Iterable<SyncQueueEntry> ordenadas, {
  required bool tocaReintentarTrabados,
}) =>
    [
      for (final e in ordenadas)
        if (e.intentos < intentosParaTrabado || tocaReintentarTrabados) e,
    ];

/// Si una fila de `planos_evento` que bajó de la nube lleva el id fijo de su
/// fiesta (`UuidUtils.planoEventoId`).
///
/// Las dos PCs escriben la misma fila porque el id sale de la fiesta. Una fila
/// con otro id solo puede venir de una carga a mano en la nube: guardarla
/// pisaría el plano de esta PC (la tabla local tiene `UNIQUE(evento_id)`) y
/// después el sorteo no podría guardar el suyo.
bool planoTraeIdFijo(Map<String, dynamic> fila) {
  final id = fila['id'];
  final evento = fila['evento_id'];
  return id is String &&
      evento is String &&
      evento.isNotEmpty &&
      id == UuidUtils.planoEventoId(evento);
}

/// Lo que hay que hacer cuando llega un pulso.
class TrabajoDelPulso {
  /// Tablas a bajar. Solo las conocidas por el motor.
  final Set<String> tablas;

  /// Ids a borrar, por tabla. Vienen de un borrado que hizo una persona.
  final Map<String, Set<String>> borrados;

  /// Lo único que cambió es el latido de una caja (6.3.3): se baja, pero no
  /// hace falta refrescar las pantallas.
  final bool soloLatido;

  const TrabajoDelPulso({
    required this.tablas,
    required this.borrados,
    this.soloLatido = false,
  });

  static const vacio = TrabajoDelPulso(tablas: {}, borrados: {});

  bool get estaVacio => tablas.isEmpty && borrados.isEmpty;
}

/// Lee un pulso y decide qué hacer con él.
///
/// El payload cruzó la red y lo escribió otro proceso, así que se trata como
/// dato y no como instrucción: solo se aceptan tablas que el motor ya conoce
/// —[tablasConocidas]— e ids con forma de UUID. Un mensaje raro produce trabajo
/// vacío, nunca una consulta a una tabla inventada.
///
/// [yo] es el id de esta instalación, para descartar el eco: un broadcast le
/// vuelve también a quien lo mandó, y sin esto cada PC saldría a bajar lo que
/// acaba de subir. Cuando es `null` —el id todavía no se resolvió— **no se
/// descarta nada**: bajar de más es inocuo; tomar un aviso ajeno por propio
/// sería perderse el cambio.
TrabajoDelPulso trabajoDelPulso(
  Object? datos, {
  required String? yo,
  required Set<String> tablasConocidas,
}) {
  if (datos is! Map) return TrabajoDelPulso.vacio;
  if (yo != null && datos['origen'] == yo) return TrabajoDelPulso.vacio;

  // `is List` y no `as List?`: un campo con otra forma —un string donde se
  // esperaba una lista— tiene que dar trabajo vacío, no una excepción adentro
  // del callback del socket, donde nadie la atrapa.
  final tablas = <String>{};
  final crudasTablas = datos['tablas'];
  for (final t in crudasTablas is List ? crudasTablas : const []) {
    final tabla = t?.toString() ?? '';
    if (tablasConocidas.contains(tabla)) tablas.add(tabla);
  }

  final borrados = <String, Set<String>>{};
  final crudos = datos['borrados'];
  if (crudos is Map) {
    for (final e in crudos.entries) {
      final tabla = e.key.toString();
      if (!tablasConocidas.contains(tabla)) continue;
      final ids = e.value;
      for (final id in ids is List ? ids : const []) {
        final s = id?.toString() ?? '';
        // Mismo blindaje que el resto del motor: un id que no es UUID le saca
        // un 22P02 a Supabase, y acá además apuntaría a un `delete` local.
        if (s.length == 36) (borrados[tabla] ??= <String>{}).add(s);
      }
    }
  }

  return TrabajoDelPulso(
    tablas: tablas,
    borrados: borrados,
    // Solo un `true` de verdad; cualquier otra cosa avisa a las pantallas.
    soloLatido: datos['latido'] == true && borrados.isEmpty,
  );
}

/// ¿Es creíble que la nube esté vacía?
///
/// Contar lo que bajó y contrastarlo contra un `count` del servidor detecta una
/// página truncada, pero **no detecta el caso en que no se pudo leer nada**: si
/// la sesión venció, o RLS niega la tabla, PostgREST no tira error — devuelve
/// cero filas, y el `count` también da cero. Los dos números coinciden, el
/// chequeo canta "foto completa", y comparar eso contra la base local dice que
/// sobra **todo**.
///
/// O sea que la protección de contar, sola, convierte un problema de permisos en
/// un borrado total. Es la misma trampa que vació los presupuestos —creer que
/// "no vino" significa "no existe"— una capa más adentro.
///
/// Por eso: si la nube dice cero y acá hay filas, no se toca nada. Vaciar una
/// tabla entera a propósito existe, pero es raro y se resuelve con un pull
/// manual; no vale la pena hacerle lugar automático al mismo camino por el que
/// se pierde todo.
bool fotoDeLaNubeEsCreible({required int enLaNube, required int local}) =>
    !(enLaNube == 0 && local > 0);

/// Qué filas locales se pueden borrar después de una bajada.
///
/// **Nada se borra de la base local, salvo que alguien lo haya borrado a mano.**
/// Un `DELETE` local solo es legítimo si viene con nombre y apellido —una lista
/// explícita de ids que una persona eliminó— o si sale de comparar contra una
/// foto **completa** de la nube, del mismo alcance que se va a recorrer.
///
/// Contra un lote incremental no vale: lo que no vino no está de más, es lo que
/// simplemente no cambió. Así se vaciaron los presupuestos. El pull bajaba las
/// 22 líneas que alguien acababa de tocar en la otra PC, y el prune borraba las
/// otras 203 de la tabla. Como el monto del presupuesto es la suma de sus líneas
/// —no hay columna de total—, todos los demás presupuestos quedaban en $0 sin
/// que nadie avisara.
///
/// Una página que cortó en el límite del servidor tampoco es una foto completa:
/// quien la traiga tiene que verificar que trajo todo antes de pasar
/// `fotoCompleta: true`.
Set<String> filasAPodar({
  required bool fotoCompleta,
  required Set<String> idsLocales,
  required Set<String> idsEnLaNube,
  required Set<String> idsPendientes,
}) {
  if (!fotoCompleta) return const <String>{};
  return idsLocales.difference(idsEnLaNube).difference(idsPendientes);
}

/// Los pagos de un alumno en esta PC, comparados con los de la nube.
class PagosDelAlumnoEnLaNube {
  const PagosDelAlumnoEnLaNube({required this.deMas, required this.faltan});

  /// Están acá y en la nube ya no, y no esperan subir: los borró alguien en la
  /// otra PC. Se sacan.
  final Set<String> deMas;

  /// Están en la nube y acá todavía no bajaron. Mientras falte alguno no se
  /// rehace la cuenta del alumno: daría que debe más, y esa cuenta sube.
  final Set<String> faltan;
}

/// Compara los pagos de un alumno con la foto de la nube **de ese alumno**.
///
/// Es una foto completa y contada del mismo alcance que se recorre (los pagos
/// de un contrato), así que cumple la regla de [filasAPodar], que es quien
/// decide qué sobra. Sin foto completa no sobra ni falta nada.
PagosDelAlumnoEnLaNube compararPagosDelAlumno({
  required Set<String> locales,
  required Set<String> pendientes,
  required Set<String> enLaNube,
  required bool fotoCompleta,
}) =>
    PagosDelAlumnoEnLaNube(
      deMas: filasAPodar(
        fotoCompleta: fotoCompleta,
        idsLocales: locales,
        idsEnLaNube: enLaNube,
        idsPendientes: pendientes,
      ),
      faltan: fotoCompleta ? enLaNube.difference(locales) : const <String>{},
    );

/// Motor de sincronización — local-first, nube manual.
class SyncEngine {
  final ConnectivityService _connectivity;
  final SupabaseClient _supabase;

  /// Con qué reloj programa lo que hace solo (ver [RelojDelMotor]).
  final RelojDelMotor _reloj;

  /// Mapa que define qué columna usar para el filtro incremental en cada tabla.
  /// Todas las tablas usan updated_at para detectar creaciones Y ediciones.
  static const Map<String, String> _incrementalColumns = {
    'clientes': 'updated_at',
    'eventos': 'updated_at',
    'servicios': 'updated_at',
    'eventos_servicios': 'updated_at',
    'presupuestos': 'updated_at',
    'presupuesto_servicios': 'updated_at',
    'transacciones': 'updated_at',
    'egresos': 'updated_at',
    'contratos_alumnos': 'updated_at',
    'notas_operativas_contrato': 'updated_at',
    'pagos_contrato_alumno': 'updated_at',
    'invitados': 'updated_at',
    'solicitudes_cotizacion': 'updated_at',
    'prestamos_alquiler': 'updated_at',
    'prestamo_alquiler_lineas': 'updated_at',
    'pagos_prestamo_alquiler': 'updated_at',
    'calculos_rentabilidad': 'updated_at',
    'obligaciones_pago': 'updated_at',
    'caja_fuerte_movimientos': 'updated_at',
    'rentabilidad_config': 'updated_at',
    'cierre_caja_guia_movimientos': 'updated_at',
    'cierre_caja_anotaciones': 'updated_at',
    'operadores_caja': 'updated_at',
    'sesiones_caja': 'updated_at',
    'compromisos_personal': 'updated_at',
    'sillas_reparto': 'updated_at',
    'entradas_retiro': 'updated_at',
    'sorteos_mesas': 'updated_at',
    'planos_evento': 'updated_at',
    'mesas_movimientos': 'updated_at',
    'predios': 'updated_at',
    'mora_congelada': 'updated_at',
    'permisos_operador': 'updated_at',
    'permisos_operador_cambios': 'updated_at',
    'barra_productos': 'updated_at',
    'barra_precios': 'updated_at',
    'barra_cajas': 'updated_at',
    'barra_ventas': 'updated_at',
    'barra_anulaciones': 'updated_at',
    'sillas_puerta': 'updated_at',
    'como_lo_nombran': 'updated_at',
    'barra_vales': 'updated_at',
    'barra_recargos': 'updated_at',
    'barra_cierres': 'updated_at',
    'barra_stock_barras': 'updated_at',
    'barra_stock_movimientos': 'updated_at',
    'barra_costos': 'updated_at',
    'barra_recetas': 'updated_at',
    'barra_caja_movimientos': 'updated_at',
    'barra_stock_del_dia': 'updated_at',
    'barra_proveedores': 'updated_at',
    'barra_proveedor_de_producto': 'updated_at',
    'barra_pagos_proveedor': 'updated_at',
    'lugares_vistos': 'updated_at',
    'entradas_config': 'updated_at',
    'entradas_cajas': 'updated_at',
    'entradas_ventas': 'updated_at',
    'entradas_anulaciones': 'updated_at',
    'entradas_correcciones': 'updated_at',
    'entradas_verificaciones': 'updated_at',
    'entradas_entregas': 'updated_at',
    'entradas_para_rendir': 'updated_at',
    'entregas_por_excepcion': 'updated_at',
    'devoluciones': 'updated_at',
  };

  /// Tablas con fecha calendario mínima para pull/probe (rollout cierre operativo).
  static const Set<String> _tablasFechaCorteCierre = {
    'cierre_caja_guia_movimientos',
    'cierre_caja_anotaciones',
  };

  SyncStatus _status = SyncStatus.idle;
  SyncStatus get status => _status;

  int _pendingCount = 0;
  int get pendingCount => _pendingCount;

  RemoteProbeInfo _remoteProbe = const RemoteProbeInfo();
  RemoteProbeInfo get remoteProbe => _remoteProbe;
  int get remotePendingCount => _remoteProbe.remoteChangeCount;

  String? _lastError;
  String? get lastError => _lastError;

  /// Tablas cuyo `_pullTable` falló en la tanda actual.
  ///
  /// `_pullTable` se traga sus excepciones a propósito: si una tabla falla, su
  /// watermark no avanza y la próxima bajada vuelve a pedir el mismo rango, así
  /// que un corte pasajero se cura solo y no se pierde nada. El problema era
  /// que, como nunca lanzaba, el `Future.wait` no veía el fallo y el estado
  /// quedaba en `idle`: la app decía "sincronizado" aunque no hubiera bajado
  /// una fila. El mismo silencio que escondió el incidente de la mora.
  final Set<String> _tablasConFalloPull = {};

  /// Pasa el estado a error si alguna tabla no bajó, nombrándolas.
  void _reportarFallosDePull() {
    if (_tablasConFalloPull.isEmpty) {
      _updateStatus(SyncStatus.idle);
      return;
    }
    final fallidas = _tablasConFalloPull.toList()..sort();
    _lastError = 'No bajaron: ${fallidas.join(", ")}';
    debugPrint('  ⚠️ Pull incompleto — $_lastError');
    _updateStatus(SyncStatus.error);
  }

  DateTime? _lastUploadTime;
  DateTime? get lastUploadTime => _lastUploadTime;

  DateTime? _lastPullTime;
  DateTime? get lastPullTime => _lastPullTime;

  // Stream de estado
  final _statusController = StreamController<SyncStatus>.broadcast();
  Stream<SyncStatus> get statusStream => _statusController.stream;

  final _pendingController = StreamController<int>.broadcast();
  Stream<int> get pendingStream => _pendingController.stream;

  final _remoteProbeController = StreamController<RemoteProbeInfo>.broadcast();
  Stream<RemoteProbeInfo> get remoteProbeStream =>
      _remoteProbeController.stream;

  // ── Aviso de lo que bajó ──────────────────────────────────────────────────
  //
  // Las tablas en las que acaba de bajar algo distinto de lo que había acá.
  //
  // Existe por el cierre de caja: el jefe anulaba un cobro, la anulación
  // llegaba a la PC del operario en segundos por el pulso, y la pantalla seguía
  // mostrando la foto vieja hasta el próximo ciclo de 10 s —o, en el diálogo de
  // cerrar caja, hasta volver a abrirlo—. El dato estaba; nadie le avisaba a la
  // pantalla. Solo avisa: no cambia qué ni cómo se sincroniza. Desde la 6.3.3
  // es además lo único que refresca las pantallas tras una bajada (el
  // coordinador lo escucha), y lo que invalida la proyección de Finanzas.
  final _cambiosBajadosController = StreamController<Set<String>>.broadcast();
  Stream<Set<String>> get cambiosBajadosStream =>
      _cambiosBajadosController.stream;

  /// Las fiestas cuya apariencia del tótem se guardó en otro equipo (por el
  /// pulso, `avisoDeLaApariencia`): la tele las vuelve a leer al momento.
  final _aparienciasController = StreamController<Set<String>>.broadcast();
  Stream<Set<String>> get aparienciasCambiadasStream => _aparienciasController.stream;

  final Set<String> _tablasConCambios = {};
  Timer? _timerAvisoCambios;

  /// Un pull baja varias tablas en paralelo: se juntan en un solo aviso.
  static const _esperaAvisoCambios = Duration(milliseconds: 300);

  void _anotarCambioBajado(String tabla) {
    _tablasConCambios.add(tabla);
    _timerAvisoCambios?.cancel();
    _timerAvisoCambios =
        _reloj.programar(_esperaAvisoCambios, _avisarCambiosBajados);
  }

  void _avisarCambiosBajados() {
    if (_tablasConCambios.isEmpty || _cambiosBajadosController.isClosed) return;
    final tablas = Set<String>.unmodifiable(_tablasConCambios);
    _tablasConCambios.clear();
    // La proyección de Finanzas se vuelve a pedir solo si bajó algo nuevo
    // (6.3.3): antes se invalidaba después de cada bajada, cada 10 s.
    FinanzasRepository.invalidateProyeccionCache();
    _cambiosBajadosController.add(tablas);
  }

  StreamSubscription<AppConnectivity>? _connectivitySub;

  /// [conCanalDelPulso] en `false` no abre el socket del pulso ni manda el
  /// aviso: lo usan las pruebas, que no tienen a quién conectarse (lo que se
  /// iba a mandar queda en [ultimoPulsoArmado]).
  SyncEngine({
    required ConnectivityService connectivity,
    SupabaseClient? supabase,
    RelojDelMotor reloj = const RelojDelMotor.real(),
    bool conCanalDelPulso = true,
    bool Function()? haySesion,
  }) : _connectivity = connectivity,
       _supabase = supabase ?? Supabase.instance.client,
       _reloj = reloj,
       _conCanalDelPulso = conCanalDelPulso,
       _haySesionDada = haySesion;

  final bool _conCanalDelPulso;

  /// Si hay una sesión con la que la nube acepta cambios y borrados (6-dic-2026): sin
  /// ella los ignora en silencio. Las pruebas, que no inician sesión, la dan.
  final bool Function()? _haySesionDada;
  bool get _haySesion => _haySesionDada?.call() ?? _supabase.auth.currentSession != null;

  /// Para las pruebas: lo último que esta PC armó para avisarle a la otra.
  @visibleForTesting
  Map<String, dynamic>? ultimoPulsoArmado;

  /// Lo que el motor arrancó solo (un reloj, un aviso) y todavía no terminó.
  final Set<Future<void>> _enCurso = {};

  /// Arranca [trabajo] sin esperarlo, pero anotado: así una prueba puede
  /// esperar a que el motor termine lo que empezó ([aquietar]).
  void _seguir(Future<void> trabajo) {
    _enCurso.add(trabajo);
    unawaited(trabajo.whenComplete(() => _enCurso.remove(trabajo)));
  }

  /// Para las pruebas: espera a que termine todo lo que el motor arrancó solo,
  /// también lo que eso arranque mientras tanto.
  @visibleForTesting
  Future<void> aquietar() async {
    while (_enCurso.isNotEmpty) {
      await Future.wait(_enCurso.toList());
    }
  }

  /// Inicia el motor: la subida a los 2 s de guardar, el pulso entre PCs, la
  /// revisión de borrados y la red de seguridad (6.3.3). Lo que se hace cuando
  /// alguien mira la pantalla (al abrir, al volver a la ventana) lo pide
  /// `OperationalSyncCoordinator`.
  void start() {
    debugPrint('⚡ SyncEngine iniciado (local primero, sync automático)');

    SyncQueue.onChanged = () {
      unawaited(refreshPendingCount());
      _programarSubida();
    };

    _ultimaConectividad = _connectivity.currentStatus;
    _connectivitySub = _connectivity.stream.listen((status) {
      if (status == AppConnectivity.offline) {
        _updateStatus(SyncStatus.offline);
      } else if (_status == SyncStatus.offline) {
        _updateStatus(SyncStatus.idle);
      }
      final antes = _ultimaConectividad;
      _ultimaConectividad = status;
      if (status == AppConnectivity.online && antes != AppConnectivity.online) {
        _seguir(_alVolverLaRed(soloLaNube: antes == AppConnectivity.cloudUnavailable));
      }
    });

    if (_connectivity.currentStatus == AppConnectivity.offline) {
      _updateStatus(SyncStatus.offline);
    } else {
      _updateStatus(SyncStatus.idle);
    }

    unawaited(refreshPendingCount());
    _remoteProbeController.add(_remoteProbe);

    // El pulso vive acá y no en un widget a propósito: no depende del rol
    // elegido ni de que haya una pantalla abierta. Una PC de Asesor tiene que
    // enterarse igual.
    _escucharElPulso();
    _arrancarReconciliacion();
    _arrancarRedDeSeguridad();
  }

  // ── La red de seguridad (6.3.3) ───────────────────────────────────────────
  //
  // Lo que baja aunque nadie avise. Hasta la 6.3.2 eso era un ciclo de 10 s
  // que bajaba 16 tablas haya o no novedades: unas 120 consultas por minuto
  // por PC, el 95 % de lo que la app le pedía a la nube. Ahora lo nuevo llega
  // por el pulso, al arrancar, al volver la red y antes de cobrar; esto cubre
  // lo que ninguno de esos puede garantizar —que el socket estuviera conectado
  // cuando salió el aviso, que el mensaje haya llegado, que esta PC no
  // estuviera apagada— con una vuelta cada 5 minutos para lo del cobro y cada
  // 30 para lo demás. Vive en el motor y no en una pantalla: una pantalla
  // montada dos veces no puede duplicarla.

  static const cadaCuantoLaRedDelCobro = Duration(minutes: 5);
  static const cadaCuantoLaRedDeCarga = Duration(minutes: 30);

  /// Si alguien bajó todo hace menos que esto (antes de cobrar, al mirar la
  /// pantalla, un pulso grande), la vuelta de la red se saltea.
  static const _bajadaReciente = Duration(minutes: 1);

  /// Si la vuelta encuentra al motor ocupado, prueba de nuevo a los 30 s.
  static const _esperaSiEstaOcupado = Duration(seconds: 30);

  Timer? _redDelCobro;
  Timer? _redDeCarga;
  Timer? _reintentoRedDelCobro;
  Timer? _reintentoRedDeCarga;

  /// Cuándo se bajaron enteras las tablas del cobro y las de carga, con el
  /// reloj de esta PC. Solo deciden si hace falta salir a la nube: nunca
  /// entran en un marcador (ver `marcaDeLoBajado`).
  DateTime? _ultimaBajadaDelCobro;
  DateTime? _ultimaBajadaDeCarga;

  AppConnectivity? _ultimaConectividad;

  void _arrancarRedDeSeguridad() {
    if (kIsWeb) return;
    _redDelCobro = _reloj.periodico(
      cadaCuantoLaRedDelCobro,
      () => _seguir(_vueltaDeLaRed(deCarga: false)),
    );
    _redDeCarga = _reloj.periodico(
      cadaCuantoLaRedDeCarga,
      () => _seguir(_vueltaDeLaRed(deCarga: true)),
    );
  }

  Future<void> _vueltaDeLaRed({required bool deCarga}) async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return;
    final ultima = deCarga ? _ultimaBajadaDeCarga : _ultimaBajadaDelCobro;
    if (ultima != null &&
        _reloj.ahora().difference(ultima) < _bajadaReciente) {
      return;
    }
    if (_isBusy) {
      // Una sola espera viva por red: se cancela antes de volver a armarla.
      final reintento = _reloj.programar(
        _esperaSiEstaOcupado,
        () => _seguir(_vueltaDeLaRed(deCarga: deCarga)),
      );
      if (deCarga) {
        _reintentoRedDeCarga?.cancel();
        _reintentoRedDeCarga = reintento;
      } else {
        _reintentoRedDelCobro?.cancel();
        _reintentoRedDelCobro = reintento;
      }
      return;
    }
    await _bajar(
      tablas: deCarga ? _tablasDeCarga : _tablasDelCobro,
      // La cuenta de pagos, alumnos y egresos va con la red del cobro: si en la
      // nube hay menos que acá, algo se borró en otra PC y el aviso no llegó.
      contarBorrados: !deCarga,
    );
  }

  /// Volvió la red (o la nube): primero sube lo que esperaba y después baja lo
  /// del cobro. Es el caso del campo: se cobró todo el día sin internet y al
  /// llegar a la oficina sube solo.
  ///
  /// [soloLaNube]: la red estaba y la que no contestaba era la nube (6-dic-2026). Se
  /// sube igual enseguida, pero lo del cobro se baja solo si nunca bajó o hace más de
  /// [cadaCuantoLaRedDelCobro]: si no, una nube que va y viene haría bajar todo cada
  /// 30 s.
  Future<void> _alVolverLaRed({bool soloLaNube = false}) async {
    debugPrint('🌐 Volvió la red: se sube lo que esperaba y se baja lo del cobro');
    _intentoSubida = 0;
    _caidasSeguidas = 0;
    await _subirSiHayQue();
    final ultima = _ultimaBajadaDelCobro;
    if (soloLaNube &&
        ultima != null &&
        _reloj.ahora().difference(ultima) < cadaCuantoLaRedDelCobro) {
      return;
    }
    // Lo que avisó la otra PC mientras esta no tenía red (o justo antes).
    await _atenderElPulso();
    await _bajar(
      // Si la app abrió sin internet, todavía no bajó nunca lo de carga.
      tablas: [
        ..._tablasDelCobro,
        if (_ultimaBajadaDeCarga == null) ..._tablasDeCarga,
      ],
      contarBorrados: true,
    );
  }

  /// Cada cuánto se revisa si en la nube desapareció algo.
  ///
  /// Diez minutos: en vivo los borrados llegan por el pulso y, si se pierde,
  /// por la cuenta de la red de 5 minutos (`_contarParaVerBorrados`).
  /// Esto es para lo demás y para la PC que estaba apagada cuando pasaron. Son
  /// unas 25 consultas de ids y otros tantos `count` (los pagos, en 5 tandas),
  /// y no tiene sentido pagarlos seguido.
  static const _cadaCuantoSeReconcilia = Duration(minutes: 10);
  Timer? _timerReconciliacion;
  Timer? _primeraReconciliacion;

  /// Cuándo empezó la última revisión de borrados, y cuánto tiene que pasar
  /// para que la del reloj la vuelva a hacer.
  DateTime? _ultimaRevisionDeBorrados;
  static const _revisionReciente = Duration(minutes: 5);

  Timer? _reintentoReconciliacion;

  void _arrancarReconciliacion() {
    if (kIsWeb) return;

    // Sin esto la reconciliación se muere de hambre. El pull corre cada 10
    // segundos, así que `_isBusy` está en true buena parte del tiempo: un
    // intento que cae justo ahí se salteaba y se iba a esperar los diez minutos
    // completos, y el siguiente podía caer igual. En la prueba real no llegó a
    // correr ni una vez.
    //
    // Reintentar a los 30 s cuesta nada y le da al turno una ventana libre.
    Future<void> correr() async {
      if (_connectivity.currentStatus == AppConnectivity.offline) return;
      // La del arranque la hace la primera bajada (antes de la mora): la de los
      // 20 s no la repite. Son unas 40 consultas que no cambian nada.
      final ultima = _ultimaRevisionDeBorrados;
      if (ultima != null &&
          _reloj.ahora().difference(ultima) < _revisionReciente) {
        return;
      }
      if (_isBusy) {
        _reintentoReconciliacion?.cancel();
        _reintentoReconciliacion = _reloj.programar(
          const Duration(seconds: 30),
          () => _seguir(correr()),
        );
        return;
      }
      try {
        await _reconcileDeletes();
      } catch (e) {
        debugPrint('⚠️ Reconciliación de borrados: $e');
      }
    }

    // La primera, apenas arranca: es justo el momento en que esta PC puede venir
    // de estar apagada mientras la otra borraba cosas. Con una espera corta para
    // no pelearse con el pull inicial.
    _primeraReconciliacion = _reloj.programar(
      const Duration(seconds: 20),
      () => _seguir(correr()),
    );
    _timerReconciliacion = _reloj.periodico(
      _cadaCuantoSeReconcilia,
      () => _seguir(correr()),
    );
  }

  /// Espera entre el último encolado y la subida automática.
  ///
  /// Corta pero no cero: un cobro masivo encola decenas de filas seguidas y no
  /// tiene sentido salir a subir con cada una. El timer se reinicia en cada
  /// encolado, así que sube una sola vez, dos segundos después de la última.
  static const _esperaAntesDeSubir = Duration(seconds: 2);
  Timer? _timerSubida;

  /// Vacía la cola poco después de que alguien guarde algo.
  ///
  /// Es lo único que sube solo, para cualquier rol (desde la 6.3.3 el
  /// coordinador ya no sube nada). Si el motor está ocupado bajando, vuelve a
  /// probar a los 3 s; si no hay red, la subida la retoma la vuelta de la red;
  /// si la nube no la toma, la reintenta [_armarReintentosDeSubida].
  void _programarSubida([Duration espera = _esperaAntesDeSubir]) {
    _timerSubida?.cancel();
    _timerSubida = _reloj.programar(
      espera,
      () => _seguir(_subirSiHayQue()),
    );
  }

  /// Si el motor está ocupado cuando toca subir, se vuelve a probar a los 3 s.
  static const _esperaSiOcupadoParaSubir = Duration(seconds: 3);

  Future<void> _subirSiHayQue() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return;
    if (_isBusy) {
      _programarSubida(_esperaSiOcupadoParaSubir);
      return;
    }
    if (!await hayTrabajoDeSubida) {
      await _armarReintentosDeSubida();
      return;
    }
    await flushPending();
  }

  // ── Lo que no subió (6.3.3) ──────────────────────────────────────────────
  //
  // Hasta la 6.3.2, lo que no subía lo reintentaba el ciclo de 10 s (y solo
  // con un rol de caja, jefe, entradas o barra). Ahora lo reintenta el motor,
  // con espera creciente: 30 s, 1, 2 y 5 minutos, y 5 minutos para siempre,
  // hasta que la nube lo confirme. **Nada se saca de la cola por fallar**: la
  // cola vive en la base de la PC y sobrevive a cerrar la app. La cuenta vuelve
  // a cero cuando la cola queda vacía o vuelve la red. Los trabados (10
  // intentos) se reintentan aparte, cada 5 minutos, y ese reloj existe solo
  // mientras haya alguno.

  var _intentoSubida = 0;
  Timer? _reintentoSubida;
  Timer? _reintentoTrabados;

  /// **Con la nube caída, la subida se vuelve a probar cada 30 s** (6-dic-2026,
  /// "la idea es que no se trabe y que suba"): hasta acá la espera crecía a 5
  /// minutos, y cada guardado o pasada a medias la estiraba más.
  static const reintentoConLaNubeCaida = Duration(seconds: 30);

  /// Cuántas veces seguidas: después vuelve la espera creciente (una fila que la
  /// nube no termina de tomar no se martilla para siempre) y la vuelta de la nube
  /// la retoma (`ConnectivityService` prueba sola cada 30 s).
  static const reintentosCadaTreintaSegundos = 10;
  var _caidasSeguidas = 0;

  Future<void> _armarReintentosDeSubida({bool caida = false, bool subioAlgo = false}) async {
    // Una pasada que subió algo vuelve la cuenta a cero: antes las pasadas a medias
    // la estiraban como si no hubiera subido nada.
    if (subioAlgo) _intentoSubida = 0;
    if (!caida) _caidasSeguidas = 0;
    final listos = await SyncQueue.readyCount;
    if (listos > 0) {
      final Duration espera;
      if (caida && _caidasSeguidas < reintentosCadaTreintaSegundos) {
        _caidasSeguidas++;
        espera = reintentoConLaNubeCaida;
      } else {
        espera = esperaCreciente(_intentoSubida++);
      }
      _reintentoSubida?.cancel();
      _reintentoSubida = _reloj.programar(
        espera,
        () => _seguir(_subirSiHayQue()),
      );
      debugPrint('  ⏳ Quedan $listos sin subir: se reintenta en ${espera.inSeconds} s');
    } else {
      _intentoSubida = 0;
      _reintentoSubida?.cancel();
      _reintentoSubida = null;
    }
    final trabados = await SyncQueue.stuckCount;
    if (trabados > 0) {
      if (_reintentoTrabados?.isActive != true) {
        _reintentoTrabados = _reloj.programar(
          _esperaEntreReintentosTrabados,
          () => _seguir(_subirSiHayQue()),
        );
      }
    } else {
      _reintentoTrabados?.cancel();
      _reintentoTrabados = null;
    }
  }

  // ── Bajar cuando alguien mira (6.3.3) ────────────────────────────────────

  /// Al abrir la app: baja todo, revisa lo borrado en otra PC y la mora.
  ///
  /// Si el motor estaba ocupado (subiendo lo que quedó de la vez anterior), lo
  /// vuelve a intentar a los 30 s. Sin internet no: la bajada la hace la
  /// vuelta de la red.
  Future<bool> bajarAlArrancar() async {
    final corrio = await pullOperationalUpdates(incluirTablasDeCarga: true);
    if (corrio) {
      _intentoArranque = 0;
    } else if (_connectivity.currentStatus != AppConnectivity.offline &&
        !kIsWeb) {
      // Ocupado o la nube sin contestar: espera creciente, como la subida.
      _reintentoArranque?.cancel();
      _reintentoArranque = _reloj.programar(
        esperaCreciente(_intentoArranque++),
        () => _seguir(bajarAlArrancar()),
      );
    }
    return corrio;
  }

  Timer? _reintentoArranque;
  var _intentoArranque = 0;

  /// Cuánto tiene que haber pasado desde la última bajada de lo del cobro para
  /// que mirar la pantalla salga a la nube.
  static const _bajarAlMirarSiPasaron = Duration(seconds: 60);

  /// Alguien volvió a la ventana: si lo del cobro se bajó hace más de un
  /// minuto, se baja de nuevo. Es el momento en que alguien va a mirar.
  Future<bool> bajarAlMirar() async {
    final ultima = _ultimaBajadaDelCobro;
    if (ultima != null &&
        _reloj.ahora().difference(ultima) < _bajarAlMirarSiPasaron) {
      return false;
    }
    return _bajar(tablas: _tablasDelCobro);
  }

  bool get _isBusy =>
      _status == SyncStatus.syncing ||
      _status == SyncStatus.wakingUp ||
      _status == SyncStatus.probing;

  /// Sube todos los cambios locales pendientes a la nube.
  Future<void> flushPending({DateTime? createdSince}) async {
    if (_isBusy) {
      // Ocupado bajando: se vuelve a probar enseguida (6-dic-2026). Hasta acá se
      // volvía sin dejar ningún reintento armado, y lo que esperaba quedaba hasta el
      // próximo guardado.
      debugPrint('🔄 Sync ocupado: la subida se vuelve a probar en 3 s');
      _programarSubida(_esperaSiOcupadoParaSubir);
      return;
    }
    if (_connectivity.currentStatus == AppConnectivity.offline) {
      _lastError = 'Sin conexión';
      _updateStatus(SyncStatus.offline);
      return;
    }

    // Cómo terminó esta pasada, anotado **antes** de avisarle a la otra PC: el
    // indicador de la caída lo comparten la subida y la bajada, y con el motor libre
    // una bajada puede ponerlo en false (6-dic-2026).
    var caida = false;
    var subioAlgo = false;
    try {
      // Sin ping antes (6.3.3): si la nube no está, lo dice el primer envío, y
      // ese envío no se le cuenta a la fila (ver `_flushQueue`).
      _updateStatus(SyncStatus.syncing);
      _lastError = null;
      _caidaEnEstaTanda = false;
      _sinPermisoEnEstaTanda = false;

      var rounds = 0;
      const maxRounds = 50;
      while (rounds < maxRounds) {
        final progress = await _flushQueue(
          unlimited: true,
          createdSince: createdSince,
        );
        subioAlgo = subioAlgo || progress;
        if (!progress || _caidaEnEstaTanda || _sinPermisoEnEstaTanda) break;
        rounds++;
      }

      caida = _caidaEnEstaTanda;
      final sinPermiso = _sinPermisoEnEstaTanda;
      _lastUploadTime = _reloj.ahora();
      if (caida) {
        _lastError = 'Nube no disponible';
        _updateStatus(SyncStatus.error);
        debugPrint('⏸️ La nube no contesta: lo que falta se reintenta solo');
      } else if (sinPermiso) {
        _lastError = kSinPermisoParaSubir;
        _updateStatus(SyncStatus.error);
        debugPrint('⏸️ La nube no acepta lo de esta sesión: hay que volver a entrar');
      } else {
        _updateStatus(SyncStatus.idle);
        debugPrint('✅ Subida completada ($_pendingCount pendientes restantes)');
      }

      // Recién acá, con todo arriba: avisarle a la otra PC qué mirar.
      await _emitirPulso();
    } catch (e) {
      debugPrint('❌ Error flushPending: $e');
      caida = caida || esCaidaDeLaNube(e);
      _lastError = e.toString();
      _updateStatus(SyncStatus.error);
    } finally {
      // La nube contestó o no: que la conectividad sepa la verdad (6-dic-2026).
      if (caida) {
        unawaited(_connectivity.verificarLaNube());
      } else if (subioAlgo) {
        _connectivity.laNubeContesto();
      }
      await refreshPendingCount();
      await _armarReintentosDeSubida(caida: caida, subioAlgo: subioAlgo);
    }
  }

  /// Baja cambios remotos a SQLite (no sube pendientes locales).
  ///
  /// Desde la 6.1.1 revisa siempre lo borrado en otra PC, antes de la mora (ver
  /// `_pullFromCloud`): [reconcileDeletes] queda por compatibilidad.
  Future<void> pullRemote({bool reconcileDeletes = false}) async {
    if (_isBusy) return;
    if (_connectivity.currentStatus == AppConnectivity.offline) {
      _lastError = 'Sin conexión';
      _updateStatus(SyncStatus.offline);
      return;
    }

    try {
      _updateStatus(SyncStatus.wakingUp);
      final awake = await _connectivity.wakeUpCloud();
      if (!awake) {
        _lastError = 'Supabase no disponible';
        _updateStatus(SyncStatus.error);
        return;
      }

      _updateStatus(SyncStatus.syncing);
      _lastError = null;
      await _pullFromCloud();

      FinanzasRepository.invalidateProyeccionCache();
      _lastPullTime = _reloj.ahora();
      _updateStatus(SyncStatus.idle);
      debugPrint('✅ Bajada completada');

      await probeRemoteChanges();
    } catch (e) {
      debugPrint('❌ Error pullRemote: $e');
      _lastError = e.toString();
      _updateStatus(SyncStatus.error);
    } finally {
      await refreshPendingCount();
    }
  }

  // ── El pulso ───────────────────────────────────────────────────────────────
  //
  // Un canal de **broadcast** por el que las PCs se avisan qué acaban de
  // cambiar, para no depender del reloj: la que sube manda "toqué presupuestos
  // y sus líneas" y la otra baja **solo esas dos tablas**, en vez de esperar
  // hasta un minuto a que le toque el turno.
  //
  // Broadcast y no `postgres_changes`: los mensajes son WebSocket puro, no
  // consultan el slot de replicación ni disparan `realtime.apply_rls`, que fue
  // lo que agotó el Disk IO del proyecto en septiembre de 2026. **No se agrega
  // ninguna tabla a la publicación de Realtime** — sigue solo `invitados`, que
  // es el tótem. Ver docs/CONTEXTO_v4.9.4_2026-09-02.md.
  //
  // Desde la 6.3.3 (el sync en reposo) el pulso **es el transporte**: ya no
  // hay un ciclo de 10 s que baje todo por las dudas. Un aviso que llega con la
  // PC ocupada se guarda y se atiende a los 3 s; si el canal estuvo caído más
  // de 20 s, al volver se baja lo del cobro; y si igual se pierde (la PC estaba
  // apagada, el mensaje no llegó), lo cubre la red de seguridad de 5 y 30
  // minutos. Por eso no hay acuses: un aviso perdido cuesta minutos, no datos,
  // y antes de cobrar se baja todo igual.
  //
  // **Para los borrados no es así**: el pull trae lo nuevo y lo cambiado, nunca
  // lo que dejó de existir. Un borrado que se pierde lo repone recién la
  // revisión (`_reconcileDeletes`) o la consulta de un alumno al abrirlo
  // (`revisarPagosDelAlumno`). Por eso los borrados del pulso no se tiran
  // cuando la PC está ocupada: se guardan y se aplican a los pocos segundos. El
  // 19-oct-2026 el jefe borró un pago de ARAUCARIA y la PC del operario, prendida
  // y cobrando, se lo quedó: al cobrarle contó los dos y le pisó el saldo a la
  // nube.

  static const String _nombreCanalPulso = kCanalDelPulso;
  static const String _eventoPulso = kEventoDelPulso;

  /// Cuánto se espera antes de reaccionar a un pulso.
  ///
  /// Una subida manda un solo mensaje, pero dos PCs trabajando a la vez pueden
  /// encadenarlos. Agruparlos evita salir a pedir las mismas tablas tres veces
  /// seguidas, y medio segundo no lo nota nadie.
  static const _esperaTrasPulso = Duration(milliseconds: 400);

  RealtimeChannel? _canalPulso;
  Timer? _debouncePulso;

  /// Lo que esta PC subió y todavía no anunció. Se vacía al emitir.
  final Set<String> _tablasSubidas = {};
  final Map<String, Set<String>> _borradosSubidos = {};

  /// Lo que anunciaron las otras y todavía no se aplicó.
  final Set<String> _tablasDelPulso = {};
  final Map<String, Set<String>> _borradosDelPulso = {};

  /// Si entre lo anunciado hay algo más que latidos: entonces lo que baje
  /// refresca las pantallas.
  var _avisarLoDelPulso = false;

  /// Qué se lleva puesto el borrado de un padre.
  ///
  /// Espeja los `ON DELETE CASCADE` que ya tiene Supabase (verificados sobre el
  /// proyecto). Hace falta escribirlos acá porque **en SQLite local no está
  /// `PRAGMA foreign_keys = ON`**: los `CASCADE` declarados en el esquema local
  /// son decorativos y no borran nada.
  ///
  /// Es lo mismo que hace `PresupuestosRepository.eliminar()` a mano — borra las
  /// líneas y después el presupuesto, y encola solo el padre porque de la nube
  /// se encarga el cascade.
  ///
  /// `presupuesto_servicios → servicios` NO está: en la nube es `NO ACTION`.
  static const Map<String, List<(String, String)>> _hijasEnCascada = {
    'clientes': [('eventos', 'cliente_id')],
    'eventos': [
      ('eventos_servicios', 'evento_id'),
      ('contratos_alumnos', 'evento_id'),
    ],
    'contratos_alumnos': [('pagos_contrato_alumno', 'contrato_alumno_id')],
    'presupuestos': [('presupuesto_servicios', 'presupuesto_id')],
    'servicios': [('eventos_servicios', 'servicio_id')],
  };

  /// Si en lo que se va a anunciar hay algo más que latidos de caja.
  var _hayMasQueLatidos = false;

  void _anotarParaElPulso(SyncQueueEntry entry) {
    if (!_incrementalColumns.containsKey(entry.tabla)) return;
    // El latido de la caja también avisa (6.3.3). Hasta la 6.3.2 no: subía cada
    // minuto y con aviso la otra PC bajaba datos una vez por minuto todo el
    // día; le llegaba por el ciclo de 10 s. Ese ciclo ya no está, y el latido
    // es cada 5 minutos: sin aviso, la otra PC lo vería recién con la red de
    // seguridad y pondría la caja en duda sin motivo. Va marcado como "solo
    // latido" para que la otra PC no refresque las pantallas por eso.
    if (!esSoloLatido(entry.tabla, entry.operacion, entry.payload)) {
      _hayMasQueLatidos = true;
    }
    _tablasSubidas.add(entry.tabla);
    if (entry.operacion == SyncOperation.delete) {
      (_borradosSubidos[entry.tabla] ??= <String>{}).add(entry.registroId);
    }
  }

  /// Le avisa a la otra PC qué acaba de cambiar.
  Future<void> _emitirPulso() async {
    if (_tablasSubidas.isEmpty) return;

    final origen = InstalacionId.valor;
    final tablas = _tablasSubidas.toList();
    final borrados = {
      for (final e in _borradosSubidos.entries) e.key: e.value.toList(),
    };
    final soloLatido = !_hayMasQueLatidos;
    _tablasSubidas.clear();
    _borradosSubidos.clear();
    _hayMasQueLatidos = false;

    final payload = <String, dynamic>{
      'origen': origen,
      'tablas': tablas,
      'borrados': borrados,
      if (soloLatido) 'latido': true,
    };
    ultimoPulsoArmado = payload;
    if (!_conCanalDelPulso) return;

    try {
      final canal = _canalPulso ??= _supabase.channel(_nombreCanalPulso);
      await canal.sendBroadcastMessage(event: _eventoPulso, payload: payload);
      debugPrint('  📣 Pulso: ${tablas.join(", ")}');
    } catch (e) {
      // Que no llegue el aviso no rompe nada: lo cubre la red de seguridad.
      debugPrint('  ⚠️ El pulso no salió: $e');
    }
  }

  void _escucharElPulso() {
    // En web no: no hay base local que actualizar —esa rama va directo a
    // Supabase— y suscribir un canal por cada visitante del catálogo o del tótem
    // sería pagar sockets para no hacer nada con ellos.
    if (kIsWeb || !_conCanalDelPulso) return;

    _canalPulso ??= _supabase.channel(_nombreCanalPulso);
    _canalPulso!
      ..onBroadcast(event: _eventoPulso, callback: _alRecibirPulso)
      ..subscribe((estado, _) => _estadoDelCanal(estado));
  }

  // ── Ponerse al día si el canal se cortó (6.3.3) ──────────────────────────
  //
  // Los avisos que salieron mientras el canal estaba caído no llegan nunca:
  // el canal no guarda nada. `supabase_flutter` vuelve a conectar solo; acá
  // se anota cuándo se cortó y, si estuvo caído más de 20 s, al volver se baja
  // lo del cobro. Si estuvo menos, se perdieron segundos, no datos: lo cubre
  // la red de seguridad. Se mide con el reloj de esta PC y no entra en ningún
  // marcador.

  static const _huecoQueMereceBajar = Duration(seconds: 20);
  DateTime? _canalCaidoDesde;
  Timer? _reintentoTrasElCanal;
  var _cerrado = false;

  void _estadoDelCanal(RealtimeSubscribeStatus estado) {
    if (_cerrado) return;
    switch (estado) {
      case RealtimeSubscribeStatus.subscribed:
        final desde = _canalCaidoDesde;
        _canalCaidoDesde = null;
        if (desde != null &&
            _reloj.ahora().difference(desde) > _huecoQueMereceBajar) {
          debugPrint('  🔌 El canal del aviso volvió: se baja lo del cobro');
          _seguir(_bajarTrasElCanal());
        }
      case RealtimeSubscribeStatus.closed:
      case RealtimeSubscribeStatus.channelError:
      case RealtimeSubscribeStatus.timedOut:
        _canalCaidoDesde ??= _reloj.ahora();
    }
  }

  Future<void> _bajarTrasElCanal() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return;
    if (_isBusy) {
      _reintentoTrasElCanal?.cancel();
      _reintentoTrasElCanal = _reloj.programar(
        _esperaReintentoDelPulso,
        () => _seguir(_bajarTrasElCanal()),
      );
      return;
    }
    await _bajar(tablas: _tablasDelCobro, contarBorrados: true);
  }

  /// Para las pruebas: el canal del aviso cambió de estado.
  @visibleForTesting
  void recibirEstadoDelCanal(RealtimeSubscribeStatus estado) =>
      _estadoDelCanal(estado);

  void _alRecibirPulso(Map<String, dynamic> mensaje) {
    // Por el socket llega suelto y por REST envuelto en `payload`: hasta la
    // 6.4.0 se leía solo el envuelto y todo lo del socket se tiraba.
    final cuerpo = cuerpoDelBroadcast(mensaje);
    // La apariencia del tótem que se guardó en otra PC (25-nov-2026): no es
    // una tabla del motor, la vuelve a leer quien la muestra (la tele).
    final apariencias = aparienciasDelPulso(cuerpo, yo: InstalacionId.valor);
    if (apariencias.isNotEmpty && !_aparienciasController.isClosed) {
      _aparienciasController.add(apariencias);
    }
    final trabajo = trabajoDelPulso(
      cuerpo,
      yo: InstalacionId.valor,
      tablasConocidas: _incrementalColumns.keys.toSet(),
    );
    if (trabajo.estaVacio) return;

    if (!trabajo.soloLatido) _avisarLoDelPulso = true;
    _tablasDelPulso.addAll(trabajo.tablas);
    for (final e in trabajo.borrados.entries) {
      (_borradosDelPulso[e.key] ??= <String>{}).addAll(e.value);
    }

    _debouncePulso?.cancel();
    _debouncePulso = _reloj.programar(
      _esperaTrasPulso,
      () => _seguir(_atenderElPulso()),
    );
  }

  /// Cuánto se espera para volver a intentar un aviso que llegó con la PC
  /// ocupada.
  static const _esperaReintentoDelPulso = Duration(seconds: 3);
  Timer? _reintentoDelPulso;

  Future<void> _atenderElPulso() async {
    if (_tablasDelPulso.isEmpty && _borradosDelPulso.isEmpty) return;
    if (_connectivity.currentStatus == AppConnectivity.offline) {
      // Queda guardado: lo atiende la vuelta de la red (`_alVolverLaRed`).
      return;
    }
    if (_isBusy) {
      // Hasta la 6.3.2 las tablas se tiraban acá ("el ciclo de 10 s las baja
      // igual"). Ese ciclo ya no existe (6.3.3): se guardan, como los borrados,
      // y se vuelve a probar a los 3 s. Una sola espera viva: se cancela antes
      // de volver a armarla, así no se arma una tormenta de reintentos. Un
      // aviso que llega mientras tanto se suma a lo guardado.
      _reintentoDelPulso?.cancel();
      _reintentoDelPulso = _reloj.programar(
        _esperaReintentoDelPulso,
        () => _seguir(_atenderElPulso()),
      );
      return;
    }

    final tablas = _tablasDelPulso.toList();
    final borrados = Map<String, Set<String>>.from(_borradosDelPulso);
    final avisar = _avisarLoDelPulso || borrados.isNotEmpty;
    _tablasDelPulso.clear();
    _borradosDelPulso.clear();
    _avisarLoDelPulso = false;

    // Una sola bajada a la vez: mientras se atiende el aviso, el motor está
    // ocupado y la red de seguridad, la subida o antes de cobrar esperan.
    _updateStatus(SyncStatus.syncing);
    try {
      final db = await LocalDatabase.instance;

      // Los borrados primero: si además bajan filas de esas tablas, que no
      // vuelvan a entrar las que alguien acaba de eliminar.
      for (final e in borrados.entries) {
        await _aplicarBorrados(
          db,
          e.key,
          e.value,
          camino: CaminoDelBorrado.aviso,
        );
      }

      _tablasConFalloPull.clear();
      if (tablas.isNotEmpty) {
        await Future.wait([
          for (final tabla in tablas)
            _pullTable(db, tabla, 'updated_at', avisar: avisar),
        ]);
        _lastPullTime = _reloj.ahora();
        debugPrint('  ⚡ Pulso atendido: ${tablas.join(", ")}');
      }
    } catch (e) {
      debugPrint('  ⚠️ Error atendiendo el pulso: $e');
    } finally {
      // Vuelve a "libre" (o a "no bajaron: …" si alguna tabla falló).
      _reportarFallosDePull();
    }
  }

  /// Borra local una lista **explícita** de ids, con su cascada.
  ///
  /// Esto cumple la primera mitad de la regla: el borrado viene con nombre y
  /// apellido, o sea que alguien apretó eliminar. No hay comparación de
  /// conjuntos y por lo tanto no hay forma de que se exceda — es el camino
  /// seguro, al lado del que compara contra la nube entera, que necesita foto
  /// completa (ver `filasAPodar`).
  ///
  /// No se encola nada: en la nube ya está borrado, y encolarlo sería mandarle
  /// de vuelta un DELETE por algo que no pasó acá.
  ///
  /// Lo que se saca queda escrito en `borrados_en_otra_pc.txt`, con el
  /// [camino] por el que esta PC se enteró. Y si entre lo sacado hay pagos, la
  /// cuenta de esos alumnos se rehace ([rehacerCuentas]): con el pago adentro,
  /// esta PC pudo haber subido un saldo armado con él. Devuelve cuántas filas
  /// sacó.
  Future<int> _aplicarBorrados(
    Database db,
    String tabla,
    Set<String> ids, {
    required CaminoDelBorrado camino,
    bool rehacerCuentas = true,
  }) async {
    final sacado = _LoSacado();
    await _borrarConSusHijas(db, tabla, ids, sacado);
    if (sacado.estaVacio) return 0;

    for (final t in sacado.tablas) {
      _anotarCambioBajado(t);
    }
    debugPrint(
      '  🗑️ ${sacado.total} fila(s) que en la nube ya no estaban '
      '(${camino.texto}): ${sacado.tablas.join(", ")}',
    );
    try {
      await BorradosConstancia.anotar(sacado.renglones, camino);
    } catch (e) {
      debugPrint('  ⚠️ No pude anotar lo borrado: $e');
    }
    if (rehacerCuentas) {
      await _rehacerCuentas(db, sacado.contratosARehacer);
    }
    return sacado.total;
  }

  Future<void> _borrarConSusHijas(
    Database db,
    String tabla,
    Set<String> ids,
    _LoSacado sacado, {
    int profundidad = 0,
  }) async {
    if (ids.isEmpty || profundidad > 4) return;

    // Lo que está esperando subir no se toca, igual que en el podado: puede ser
    // trabajo local que la nube todavía no vio.
    final pendientes = (await db.query(
      '_sync_queue',
      columns: ['registro_id'],
      where: 'tabla = ?',
      whereArgs: [tabla],
    )).map((r) => r['registro_id'] as String).toSet();

    final aBorrar = ids.difference(pendientes);
    if (aBorrar.isEmpty) return;

    // Primero las hijas, que en SQLite no caen solas.
    final hijas = _hijasEnCascada[tabla] ?? const <(String, String)>[];
    for (final (hija, columna) in hijas) {
      final huerfanas = <String>{};
      for (final id in aBorrar) {
        final filas = await db.query(
          hija,
          columns: ['id'],
          where: '$columna = ?',
          whereArgs: [id],
        );
        huerfanas.addAll(filas.map((r) => (r['id'] as String?) ?? ''));
      }
      huerfanas.remove('');
      await _borrarConSusHijas(
        db,
        hija,
        huerfanas,
        sacado,
        profundidad: profundidad + 1,
      );
    }

    for (final id in aBorrar) {
      // Se lee antes de borrar: para la constancia y, si es un pago, para saber
      // de qué alumno era y rehacerle la cuenta.
      final filas = await db.query(
        tabla,
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (filas.isEmpty) continue;
      final fila = filas.first;
      String? alumno;
      if (tabla == 'pagos_contrato_alumno') {
        final contrato = await db.query(
          'contratos_alumnos',
          columns: ['nombre_alumno'],
          where: 'id = ?',
          whereArgs: [fila['contrato_alumno_id']],
          limit: 1,
        );
        if (contrato.isNotEmpty) {
          alumno = contrato.first['nombre_alumno'] as String?;
        }
      }
      await db.delete(tabla, where: 'id = ?', whereArgs: [id]);
      sacado.anotar(tabla, fila, alumno: alumno);
    }
  }

  /// Rehace la cuenta de los alumnos a los que se les sacó un pago.
  ///
  /// Solo si sus pagos en esta PC quedaron iguales a los de la nube: si falta
  /// alguno que todavía no bajó, la cuenta daría que debe más, y esa cuenta
  /// sube (es lo que se llevó puesta la auditoría de septiembre, ver el final
  /// de `contratos_repository.dart`). Si la nube ya tenía el saldo bien, el
  /// recálculo da lo mismo y no sube nada; si esta PC lo había pisado, sube el
  /// bueno.
  Future<void> _rehacerCuentas(Database db, Set<String> contratos) async {
    for (final id in contratos) {
      try {
        final comparados = await _compararPagosConLaNube(db, id);
        if (comparados == null) {
          debugPrint(
            '  ⏸️ $id: no pude leer sus pagos en la nube; la cuenta se rehace '
            'la próxima vez que se lo toque',
          );
          continue;
        }
        if (comparados.faltan.isNotEmpty) {
          debugPrint(
            '  ⏸️ $id: le faltan bajar ${comparados.faltan.length} pago(s); '
            'la cuenta se rehace cuando bajen',
          );
          continue;
        }
        await ContratosRepository(_supabase, _connectivity)
            .recalcularProgresoContrato(id, revisarNube: false);
      } catch (e) {
        debugPrint('  ⚠️ No pude rehacer la cuenta de $id: $e');
      }
    }
  }

  /// Cuánto se espera a la nube al consultar los pagos de un alumno. Corto: lo
  /// espera una pantalla que se está abriendo, o un cobro.
  static const _esperaNubeDelAlumno = Duration(seconds: 3);

  /// Los pagos de un alumno, comparados con la nube, o `null` si no se pudo
  /// leer la nube o lo que vino no es una foto creíble.
  Future<PagosDelAlumnoEnLaNube?> _compararPagosConLaNube(
    Database db,
    String contratoId,
  ) async {
    // Primero lo de esta PC y lo que espera subir; recién después la nube. Un
    // pago que sube mientras se consulta ya estaba en la cola al mirarla, así
    // que no se puede tomar por borrado.
    final locales = (await db.query(
      'pagos_contrato_alumno',
      columns: ['id'],
      where: 'contrato_alumno_id = ?',
      whereArgs: [contratoId],
    )).map((r) => (r['id'] as String?) ?? '').where((id) => id.isNotEmpty)
        .toSet();
    final pendientes = (await db.query(
      '_sync_queue',
      columns: ['registro_id'],
      where: 'tabla = ?',
      whereArgs: ['pagos_contrato_alumno'],
    )).map((r) => r['registro_id'] as String).toSet();

    try {
      final respuesta = await _supabase
          .from('pagos_contrato_alumno')
          .select('id')
          .eq('contrato_alumno_id', contratoId)
          .count(CountOption.exact)
          .timeout(_esperaNubeDelAlumno);
      final enLaNube = <String>{
        for (final f in respuesta.data)
          if (((f['id'] as String?) ?? '').isNotEmpty) f['id'] as String,
      };
      if (enLaNube.length != respuesta.count) {
        debugPrint(
          '  ⏸️ pagos de $contratoId: traje ${enLaNube.length} y la nube dice '
          '${respuesta.count} — no se toca nada',
        );
        return null;
      }

      // Cero pagos en la nube contra alguno acá puede ser de verdad (el jefe le
      // borró el único) o una sesión vencida, que también lee cero. Si el alumno
      // se ve, la sesión anda y el cero es de verdad.
      if (enLaNube.isEmpty && locales.isNotEmpty) {
        final alumno = await _supabase
            .from('contratos_alumnos')
            .select('id')
            .eq('id', contratoId)
            .limit(1)
            .timeout(_esperaNubeDelAlumno);
        if (alumno.isEmpty) {
          debugPrint(
            '  ⏸️ pagos de $contratoId: la nube no devuelve ni el alumno — '
            'eso es sesión o permisos, no un borrado',
          );
          return null;
        }
      }

      return compararPagosDelAlumno(
        locales: locales,
        pendientes: pendientes,
        enLaNube: enLaNube,
        fotoCompleta: true,
      );
    } catch (e) {
      debugPrint('  ⏸️ pagos de $contratoId: no pude leer la nube ($e)');
      return null;
    }
  }

  /// Cuándo se le preguntó a la nube por cada alumno. Una pantalla que se
  /// redibuja vuelve a pedir el historial: no tiene sentido salir a la nube
  /// cada vez.
  final Map<String, DateTime> _revisionDelAlumno = {};
  static const _cadaCuantoSeRevisaUnAlumno = Duration(seconds: 15);

  /// Saca de esta PC los pagos de un alumno que en la nube ya no están.
  ///
  /// Es lo que hace que lo borrado en otra PC desaparezca **al instante** donde
  /// importa: lo llaman el historial de pagos del alumno (la ventana de cobro,
  /// el estado de cuenta, el recibo, perdonar la mora) y el recálculo de su
  /// cuenta, antes de hacerla. No depende del aviso: le pregunta a la nube en
  /// ese momento.
  ///
  /// Sin internet no hace nada y no demora nada: se cobra igual, con lo de la
  /// PC. Con internet espera a la nube como mucho [_esperaNubeDelAlumno].
  ///
  /// Con [rehacerCuenta], si sacó algo y no le falta bajar ningún pago, rehace
  /// la cuenta del alumno. Devuelve cuántos pagos sacó.
  Future<int> revisarPagosDelAlumno(
    String contratoId, {
    CaminoDelBorrado camino = CaminoDelBorrado.alumno,
    bool rehacerCuenta = true,
  }) async {
    if (kIsWeb || contratoId.length != 36) return 0;
    if (_connectivity.currentStatus == AppConnectivity.offline) return 0;
    final ahora = _reloj.ahora();
    final antes = _revisionDelAlumno[contratoId];
    if (antes != null && ahora.difference(antes) < _cadaCuantoSeRevisaUnAlumno) {
      return 0;
    }
    _revisionDelAlumno[contratoId] = ahora;

    try {
      final db = await LocalDatabase.instance;
      final comparados = await _compararPagosConLaNube(db, contratoId);
      if (comparados == null || comparados.deMas.isEmpty) return 0;

      final sacados = await _aplicarBorrados(
        db,
        'pagos_contrato_alumno',
        comparados.deMas,
        camino: camino,
        rehacerCuentas: false,
      );
      if (sacados > 0 && rehacerCuenta && comparados.faltan.isEmpty) {
        await ContratosRepository(_supabase, _connectivity)
            .recalcularProgresoContrato(contratoId, revisarNube: false);
      }
      return sacados;
    } catch (e) {
      debugPrint('  ⚠️ Revisando los pagos de $contratoId: $e');
      return 0;
    }
  }

  /// Lo que se mueve durante un cobro. Llega por el pulso al instante; la red
  /// de seguridad lo baja cada 5 minutos y se baja entero antes de cobrar y al
  /// volver a la ventana (6.3.3; hasta la 6.3.2, cada 10 s).
  ///
  /// Acá llegar tarde se ve: dos personas cobrando a la vez sobre el mismo
  /// evento, un cierre de caja que tiene que cuadrar contra lo que hizo la otra
  /// PC.
  static const List<String> _tablasDelCobro = [
    'operadores_caja',
    'sesiones_caja',
    'contratos_alumnos',
    'pagos_contrato_alumno',
    // Las devoluciones (v89, 6.9.13): van con su renglón en negativo de los
    // pagos, y la caja de aquel día las muestra.
    'devoluciones',
    'notas_operativas_contrato',
    'egresos',
    'cierre_caja_guia_movimientos',
    'cierre_caja_anotaciones',
    // La entrega de entradas y el reparto de sillas también son de mostrador:
    // si las dos PCs atienden a la vez, cada una tiene que ver en segundos lo
    // que hizo la otra. El pulso los trae en menos de un segundo; esto es la red
    // de seguridad si el aviso no llega.
    'entradas_retiro',
    'sillas_reparto',
    // La entrega en dos partes (v81): cada parte que entrega un equipo, el otro
    // tiene que verla en segundos para no entregarla de nuevo.
    'entradas_entregas',
    // La entrega por excepción (v88, 2-dic-2026): va con su renglón de la
    // entrega, y la marca de la familia tiene que verse en el otro equipo.
    'entregas_por_excepcion',
    // La mora congelada cambia lo que se cobra: la otra PC tiene que verla en
    // segundos, como un cobro (6.2.1).
    'mora_congelada',
    // Junto con los operadores: un PIN recién dado en otra PC tiene que entrar con
    // sus permisos, también desde la pantalla de entrada.
    'permisos_operador',
    // La barra en la fiesta (v77): el jefe mira las cajas en vivo y una anulación
    // tiene que llegar enseguida a la tablet que vendió.
    'barra_cajas',
    'barra_ventas',
    'barra_anulaciones',
    // Las sillas que se suman la noche de la fiesta (v78): con dos notebooks en
    // el salón, la otra tiene que ver en segundos que esa mesa ya está en el tope.
    'sillas_puerta',
    // Cómo lo nombran (v85, el locutor): con dos notebooks, lo que nombra una le llega
    // a la otra, y al tótem, en segundos.
    'como_lo_nombran',
    // Los vales que salieron de cada venta, y sus copias (v78): el jefe mira en
    // vivo quién reimprimió qué.
    'barra_vales',
    // El pedido de cierre de una caja de barra y el OK de la encargada (v79):
    // mientras no cruza, la cajera espera con la caja abierta.
    'barra_cierres',
    // El stock por barra (v83, 25-nov-2026): sin stock no se vende, así que una
    // reposición o el reparto del jefe tienen que llegar enseguida a las cajas.
    'barra_stock_barras',
    'barra_stock_movimientos',
    // Los retiros y el cambio de la encargada (v84): es plata, y entra en lo que tiene
    // que haber al cerrar cada caja.
    'barra_caja_movimientos',
    // Si el jefe dividió el stock entre las fiestas del día (v90): las dos fiestas lo
    // miran para saber si comparten el total.
    'barra_stock_del_dia',
    // Lo que se le pagó a un proveedor (v90): es plata, va con su egreso. Solo del jefe.
    'barra_pagos_proveedor',
    // La venta de entradas (v80): es plata, y dos PCs vendiendo la misma fiesta
    // tienen que verse en segundos (los números del talonario, las de los
    // lugares que ya compró una familia) y una anulación tiene que llegar a
    // quien vendió.
    'entradas_cajas',
    'entradas_ventas',
    'entradas_anulaciones',
    // Las correcciones de los números de una venta (v87, 1-dic-2026): cambian
    // qué números están ocupados en cada talonario, como una anulación.
    'entradas_correcciones',
    // Las entradas para rendir (v82, 21-nov-2026): es plata, como la venta. El
    // bloque que dio el jefe tiene que llegar en segundos a la tablet que vende
    // (sus números ya tienen dueño), y lo que rindió o devolvió alguien en un
    // equipo, al otro, para que nadie le cobre dos veces lo mismo.
    'entradas_para_rendir',
    // El precio de la entrada de cada fiesta (v80) y el registro de sorteos:
    // decide qué se cobra y con qué descuento. Hasta el 22-nov-2026 iban con lo
    // de carga (30 min): un precio puesto en la oficina tardaba en llegar a la
    // tablet que vende si el aviso no llegaba (auditoría del 21/22-nov).
    'entradas_config',
    'sorteos_mesas',
    // Lo que se le bajó a una familia después del sorteo (v86, 30-nov-2026):
    // junto con el registro de sorteos decide qué va con descuento.
    'lugares_vistos',
  ];

  /// El resto. La red de seguridad lo baja cada 30 minutos (6.3.3).
  ///
  /// Son datos que cambian cuando alguien se sienta a cargar algo, no en el
  /// mostrador: un presupuesto, un evento, el catálogo de servicios, un
  /// alquiler. Llegan al instante por el pulso; los 30 minutos son para cuando
  /// el pulso no llegó, y antes de cobrar o abrir caja se baja todo igual.
  ///
  /// Las últimas ocho cruzaban **solo a mano** hasta ahora: se habían dejado
  /// afuera en septiembre de 2026 porque ninguna estaba en la ruta del cobro y
  /// todas tenían entre 0 y 3 filas. Sumarlas acá cuesta un request por minuto
  /// cada una, que es menos de lo que costaba cualquiera de ellas cuando se
  /// bajaba la tabla entera al apretar sincronizar.
  ///
  /// `invitados` no está: se queda con su camino de Realtime, que es el tótem —
  /// el único lugar donde alguien está parado en la puerta esperando.
  static const List<String> _tablasDeCarga = [
    'eventos',
    'clientes',
    'eventos_servicios',
    'transacciones',
    'servicios',
    'presupuestos',
    'presupuesto_servicios',
    'solicitudes_cotizacion',
    'prestamos_alquiler',
    'prestamo_alquiler_lineas',
    'pagos_prestamo_alquiler',
    'calculos_rentabilidad',
    'obligaciones_pago',
    'caja_fuerte_movimientos',
    'rentabilidad_config',
    'compromisos_personal',
    // El plano de cada fiesta y los cambios de mesa: el pulso los trae en un
    // segundo; esto es la red de seguridad si el aviso no llega.
    'planos_evento',
    'mesas_movimientos',
    // Los predios con nombre (6.1.0): se guardan de vez en cuando, desde la
    // oficina. Un minuto de demora no molesta.
    'predios',
    // El registro de quién dio qué permiso: se lee para seguir qué pasó.
    'permisos_operador_cambios',
    // El catálogo y los precios de la barra (v77): los carga el jefe en la oficina.
    // La tablet los baja al prepararse ([bajarParaLaBarra]).
    'barra_productos',
    'barra_precios',
    // El recargo de cada fiesta (v78): lo pone el jefe con los precios.
    'barra_recargos',
    // El precio de lista y las recetas de los tragos (v84): los pone el jefe con los
    // precios. El precio de lista no baja en una tablet ([_bajaLoDelJefe]).
    'barra_costos',
    'barra_recetas',
    // Los proveedores y el de cada producto (v90): los pone el jefe con los precios.
    // Solo del jefe: no bajan a una tablet ([bajaLoDelJefe]).
    'barra_proveedores',
    'barra_proveedor_de_producto',
    // "Pago verificado" (v80): lo marca el jefe en la oficina. El precio de la
    // entrada pasó a lo del cobro el 22-nov-2026.
    'entradas_verificaciones',
  ];

  /// Si ya corrió [revisarMora] en esta sesión del programa.
  bool _moraRevisadaEnEstaSesion = false;

  /// La revisión de la mora: rehace la ficha, lo ya usado (offset) y la
  /// eximición de cada alumno desde sus pagos, **sube** lo que corrige y lo
  /// anota en `revision_mora.txt`. No toca pagos, saldos ni cuotas, ni los
  /// perdones (ver [MoraTrackedRecovery.reconciliarTodos]).
  ///
  /// Corre sola una vez por sesión, después de la primera bajada que sale
  /// bien, y cada vez que alguien aprieta "Bajar" en el menú. Nunca tira: si
  /// falla, la mora queda como estaba.
  ///
  /// [soloContratos]: revisa solo esos alumnos, en el momento. Lo usa
  /// reincorporar una baja temporal (ver [MoraTrackedRecovery.reconciliarTodos]).
  Future<void> revisarMora({Set<String>? soloContratos}) async {
    try {
      final db = await LocalDatabase.instance;
      // La mora congelada, al día con lo que se acaba de bajar (6.2.1): si no,
      // la revisión rehace las fichas sin las pausas. Esperar el aviso de cambios
      // bajados no alcanza: llega 300 ms después y esto corre enseguida.
      await MoraCongeladaRepository.cargarRegistroEn(db);
      final recalibrados = await MoraTrackedRecovery.reconciliarTodos(
        db: db,
        encolarSync: true,
        constancia: RevisionMoraConstancia.anotar,
        soloContratos: soloContratos,
      );
      if (recalibrados > 0) {
        debugPrint(
          '  🔧 Revisión de la mora: $recalibrados contrato(s) corregidos desde los pagos',
        );
      }
      // La eximición de un alumno solo ya la resuelve la revisión de arriba.
      final exenciones = soloContratos != null
          ? 0
          : await MoraTrackedRecovery.repararExencionDesdeHistorial(
              db: db,
              encolarSync: true,
            );
      if (exenciones > 0) {
        debugPrint(
          '  🔧 Revisión de la mora: $exenciones contrato(s) con eximición reparada',
        );
      }
      if (recalibrados > 0 || exenciones > 0) {
        await refreshPendingCount();
      }
      // Lo que quedó sin explicar cuota por cuota, después de corregir: solo
      // en la revisión de todos, no en la de un alumno que se reincorpora.
      if (soloContratos == null) {
        final sinExplicar = await MoraTrackedRecovery.fichasSinExplicar(db);
        await RevisionMoraConstancia.anotar(
          sinExplicar,
          queHizo: MoraTrackedRecovery.queHizoFichasSinExplicar,
        );
      }
    } catch (e) {
      debugPrint('  ⚠️ Revisión de la mora: $e');
    }
  }

  /// Pull corto para la operación simultánea de cajas. Nunca sube la cola
  /// local: el jefe conserva sus pendientes manuales.
  ///
  /// Con [incluirTablasDeCarga] en false baja solo las de [_tablasDelCobro].
  /// Lo usan el arranque, antes de cobrar y de abrir caja
  /// (`CajaAutoSyncService`), y el coordinador.
  ///
  /// `eventos` y `clientes` viven en las tablas de carga, pero son las que
  /// sostienen el desplegable de Cobros masivos (`eventos LEFT JOIN
  /// clientes`). Hasta septiembre de 2026 `eventos` no bajaba sola nunca: sus
  /// contratos y cobros sí, pero colgados de un evento_id que localmente no
  /// existía. Por eso las de carga no se saltean: tienen su propia red.
  Future<bool> pullOperationalUpdates({
    bool incluirTablasDeCarga = true,
  }) =>
      _bajar(
        tablas: [
          ..._tablasDelCobro,
          if (incluirTablasDeCarga) ..._tablasDeCarga,
        ],
      );

  /// Baja [tablas] y, una vez por sesión, revisa los borrados y la mora.
  ///
  /// Una sola bajada a la vez: si el motor está ocupado, devuelve `false` sin
  /// hacer nada y quien la pidió decide si vuelve a probar. Devuelve `true` si
  /// corrió, aunque alguna tabla no haya bajado (eso queda en el estado).
  ///
  /// [contarBorrados]: después de bajar, cuenta pagos, alumnos y egresos en la
  /// nube (la red del cobro, ver `_contarParaVerBorrados`).
  Future<bool> _bajar({
    required List<String> tablas,
    bool contarBorrados = false,
  }) async {
    if (_isBusy || _connectivity.currentStatus == AppConnectivity.offline) {
      return false;
    }
    if (tablas.isEmpty) return true;
    try {
      // Sin ping antes (6.3.3): la primera tabla hace de ping. Hasta la 6.3.2
      // cada bajada y cada subida empezaban con un pedido de prueba a la nube
      // (`wakeUpCloud`), uno de cada veinte pedidos de la app.
      _updateStatus(SyncStatus.syncing);
      _lastError = null;
      final db = await LocalDatabase.instance;
      _tablasConFalloPull.clear();
      _caidaEnEstaTanda = false;

      await _pullTable(db, tablas.first, 'updated_at');
      if (_caidaEnEstaTanda) {
        // La nube no está: no se le piden las otras. Lo vuelve a intentar la
        // próxima vuelta (la red de seguridad, un aviso, antes de cobrar).
        _lastError = 'Nube no disponible';
        _updateStatus(SyncStatus.error);
        unawaited(_connectivity.verificarLaNube());
        return false;
      }
      // La primera tabla bajó: la nube contesta (6-dic-2026).
      _connectivity.laNubeContesto();
      await Future.wait([
        for (final tabla in tablas.skip(1)) _pullTable(db, tabla, 'updated_at'),
      ]);
      final ahora = _reloj.ahora();
      _lastPullTime = ahora;
      if (tablas.toSet().containsAll(_tablasDelCobro)) {
        _ultimaBajadaDelCobro = ahora;
      }
      if (tablas.toSet().containsAll(_tablasDeCarga)) {
        _ultimaBajadaDeCarga = ahora;
      }
      // Una vez por sesión, con los cobros recién bajados: la revisión de la
      // mora. Antes corría solo si alguien apretaba "Bajar" en el menú, así
      // que lo que corregía podía no correr nunca. Ahora corre sola al abrir
      // el programa (también la primera vez, al instalar una versión nueva).
      // Si la primera bajada no pudo (sin internet al abrir), la hace la
      // primera que salga bien, venga de donde venga.
      if (!_moraRevisadaEnEstaSesion && _tablasConFalloPull.isEmpty) {
        _moraRevisadaEnEstaSesion = true;
        // Antes, lo que se borró en otra PC mientras esta estaba cerrada: la
        // mora se rehace desde los pagos, y con un pago borrado adentro saldría
        // mal y subiría.
        await _reconcileDeletes();
        await revisarMora();
      } else if (contarBorrados) {
        // Si en la nube hay menos que acá, algo se borró en otra PC y el aviso
        // no llegó.
        await _contarParaVerBorrados(db);
      }
      // Lo que sí bajó tiene que refrescar igual la pantalla, así que esto
      // devuelve true de todos modos: lo único que cambia es dejar de informar
      // "sincronizado" cuando alguna tabla no llegó.
      _reportarFallosDePull();
      return true;
    } catch (e) {
      debugPrint('❌ Error pull operativo: $e');
      _lastError = e.toString();
      _updateStatus(SyncStatus.error);
      return false;
    } finally {
      await refreshPendingCount();
    }
  }

  /// Chequeo liviano: cuántos cambios hay en la nube que aún no bajaste.
  Future<RemoteProbeInfo> probeRemoteChanges() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) {
      _remoteProbe = RemoteProbeInfo(
        remoteChangeCount: _remoteProbe.remoteChangeCount,
        lastProbeAt: _remoteProbe.lastProbeAt,
        probeSucceeded: false,
        probeError: 'Sin conexión',
      );
      _remoteProbeController.add(_remoteProbe);
      return _remoteProbe;
    }

    if (_isBusy) return _remoteProbe;

    try {
      _updateStatus(SyncStatus.probing);
      final awake = await _connectivity.wakeUpCloud();
      if (!awake) {
        _remoteProbe = RemoteProbeInfo(
          remoteChangeCount: _remoteProbe.remoteChangeCount,
          lastProbeAt: _reloj.ahora(),
          probeSucceeded: false,
          probeError: 'Nube no disponible',
        );
        _remoteProbeController.add(_remoteProbe);
        _updateStatus(SyncStatus.error);
        return _remoteProbe;
      }

      final db = await LocalDatabase.instance;
      var total = 0;
      for (final table in _incrementalColumns.keys) {
        total += await _probeTable(db, table);
      }

      _remoteProbe = RemoteProbeInfo(
        remoteChangeCount: total,
        lastProbeAt: _reloj.ahora(),
        probeSucceeded: true,
      );
      _remoteProbeController.add(_remoteProbe);
      _updateStatus(SyncStatus.idle);
      debugPrint('🔍 Probe remoto: $total cambios disponibles para bajar');
      return _remoteProbe;
    } catch (e) {
      debugPrint('❌ Error probeRemoteChanges: $e');
      _remoteProbe = RemoteProbeInfo(
        remoteChangeCount: _remoteProbe.remoteChangeCount,
        lastProbeAt: _reloj.ahora(),
        probeSucceeded: false,
        probeError: e.toString(),
      );
      _remoteProbeController.add(_remoteProbe);
      _updateStatus(SyncStatus.error);
      return _remoteProbe;
    }
  }

  /// Borra todos los timestamps de último pull para forzar pull completo
  /// en la próxima sincronización. Útil para recuperar datos faltantes
  /// cuando se cambió de PC o se detectaron registros perdidos.
  Future<void> resetPullTimestamps() async {
    final db = await LocalDatabase.instance;
    await db.delete('_sync_meta');
    debugPrint(
      '🔄 Timestamps de pull reseteados — el próximo pull será completo',
    );
  }

  /// Resetea timestamps y hace pull completo de inmediato.
  Future<void> forceFullPull() async {
    await resetPullTimestamps();
    await pullRemote();
  }

  Future<int> _probeTable(Database db, String table) async {
    final dateColumn = _incrementalColumns[table];
    if (dateColumn == null) return 0;

    try {
      final claveMeta = 'last_pull_$table';
      final metaRows = await db.query(
        '_sync_meta',
        where: 'clave = ?',
        whereArgs: [claveMeta],
      );
      final lastPullStr = metaRows.isNotEmpty
          ? metaRows.first['valor'] as String?
          : null;

      final countRes = await db.rawQuery('SELECT COUNT(*) as c FROM $table');
      final localCount = (countRes.first['c'] as int?) ?? 0;

      dynamic query = _supabase.from(table).select('id');

      if (lastPullStr != null) {
        query = query.gt(dateColumn, lastPullStr);
      } else if (localCount > 0) {
        final maxRes = await db.rawQuery(
          'SELECT MAX($dateColumn) as m FROM $table',
        );
        final maxLocal = maxRes.first['m'] as String?;
        if (maxLocal != null && maxLocal.isNotEmpty) {
          query = query.gt(dateColumn, maxLocal);
        } else {
          return 0;
        }
      }

      if (_tablasFechaCorteCierre.contains(table)) {
        query = query.gte('fecha', kCierreCajaSyncFechaCorte);
      }

      // `planned` en vez de `exact`: esto corre sobre las 24 tablas de una, y
      // con `exact` cada una era un scan completo de conteo — el pico más caro
      // del sistema. Acá el número solo alimenta un "hay N cambios para bajar",
      // así que la estimación del planner alcanza y sobra.
      final response = await query.count(CountOption.planned);
      return response.count;
    } catch (e) {
      debugPrint('  ⚠️ Error probe $table: $e');
      return 0;
    }
  }

  /// Cada cuánto se reintenta lo trabado. No se abandona nunca —un pago que no
  /// subió no se puede dar por perdido— pero tampoco se martilla la nube.
  static const Duration _esperaEntreReintentosTrabados = Duration(minutes: 5);
  DateTime? _ultimoReintentoTrabados;

  bool get _tocaReintentarTrabados {
    final ultimo = _ultimoReintentoTrabados;
    return ultimo == null ||
        _reloj.ahora().difference(ultimo) >= _esperaEntreReintentosTrabados;
  }

  /// `true` si hay algo que subir ahora: pendientes frescos, o trabados a los
  /// que ya les toca el reintento. Lo consulta la subida automática para no
  /// salir a la nube por nada.
  Future<bool> get hayTrabajoDeSubida async {
    if (await SyncQueue.readyCount > 0) return true;
    return _tocaReintentarTrabados && await SyncQueue.stuckCount > 0;
  }

  /// Envía los cambios locales pendientes a la nube.
  /// Devuelve true si al menos una operación se completó con éxito.
  Future<bool> _flushQueue({
    bool unlimited = false,
    DateTime? createdSince,
  }) async {
    var pending = await SyncQueue.getPending(limit: unlimited ? null : 50);
    if (createdSince != null) {
      pending = pending
          .where((e) => !e.createdAt.isBefore(createdSince))
          .toList();
    }
    if (pending.isEmpty) return false;

    bool anySuccess = false;

    // ── PRIORIZACIÓN JERÁRQUICA ──────────────────────────────────────────
    // Definimos niveles de importancia para procesar primero los "padres"
    int getPriority(SyncQueueEntry entry) {
      final table = entry.tabla;
      final payload = entry.payload;

      if (table == 'clientes') return 0;
      if (table == 'eventos' ||
          table == 'presupuestos' ||
          table == 'prestamos_alquiler')
        return 1;

      // Los servicios globales son prioridad 0, los ad-hoc (con evento_id) son prioridad 2
      if (table == 'servicios') {
        return (payload['evento_id'] != null) ? 2 : 0;
      }

      if (table == 'pagos_contrato_alumno' ||
          table == 'pagos_prestamo_alquiler')
        return 4;
      if (table == 'notas_operativas_contrato') return 4;
      // Cuelgan del alumno, igual que las notas: el contrato tiene que estar
      // arriba antes, o la FK de la nube rechaza la fila.
      if (table == 'sillas_reparto' || table == 'entradas_retiro') return 4;
    if (table == 'mora_congelada') return 4;
      // Cuelga del alumno: el contrato sube antes.
      if (table == 'sillas_puerta') return 4;
      if (table == 'como_lo_nombran') return 4;
      if (table == 'lugares_vistos') return 4;
      if (table == 'sorteos_mesas') return 2;
      // Cuelgan del evento, como el registro del sorteo.
      if (table == 'planos_evento' || table == 'mesas_movimientos') return 2;
      if (table == 'eventos_servicios' ||
          table == 'presupuesto_servicios' ||
          table == 'prestamo_alquiler_lineas') {
        return 3;
      } // Depende de padre y servicio / préstamo

      // Análisis de rentabilidad: opcionalmente referencia evento/presupuesto; va al final
      if (table == 'calculos_rentabilidad') return 5;
      // Caja fuerte (Mi empresa PERSONAL): sin FK a eventos; cola estable
      if (table == 'caja_fuerte_movimientos') return 5;
      if (table == 'cierre_caja_guia_movimientos' ||
          table == 'cierre_caja_anotaciones')
        return 5;
      if (table == 'operadores_caja') return 1;
      // Después de su operador, como una hija.
      if (table == 'permisos_operador' ||
          table == 'permisos_operador_cambios') {
        return 2;
      }
      // Antes que los egresos (que caen en el 2 por defecto): el egreso lleva
      // `compromiso_id`, así que la cuenta tiene que existir arriba primero.
      if (table == 'compromisos_personal') return 1;
      // Los predios no cuelgan de nada: son de todas las fiestas.
      if (table == 'predios') return 1;
      // La barra (v77), de padres a hijas. En la nube no hay claves foráneas, así
      // que el orden no traba nada: es para que el jefe vea primero lo que cuelga.
      if (table == 'barra_productos') return 1;
      if (table == 'barra_precios' || table == 'barra_cajas') return 2;
      if (table == 'barra_ventas') return 4;
      if (table == 'barra_anulaciones') return 5;
      // Cuelga de la venta, como la anulación.
      if (table == 'barra_vales') return 5;
      // Cuelga de la caja: después de ella y de sus ventas.
      if (table == 'barra_cierres') return 5;
      // Cuelga de la fiesta, como el precio.
      if (table == 'barra_recargos') return 2;
      // El stock por barra (v83) cuelga de la fiesta y del producto, como el precio.
      if (table == 'barra_stock_barras' || table == 'barra_stock_movimientos') return 2;
      // El precio de lista y las recetas (v84) cuelgan de la fiesta y del producto.
      if (table == 'barra_costos' || table == 'barra_recetas') return 2;
      // Los retiros y el cambio (v84) cuelgan de la caja.
      if (table == 'barra_caja_movimientos') return 5;
      // El stock del día (v90) cuelga del producto, como el precio.
      if (table == 'barra_stock_del_dia') return 2;
      // Los proveedores (v90) no cuelgan de nada; el de cada producto, del producto; un
      // pago nombra su egreso: sube después de él.
      if (table == 'barra_proveedores') return 1;
      if (table == 'barra_proveedor_de_producto') return 2;
      if (table == 'barra_pagos_proveedor') return 5;
      // La venta de entradas (v80), de padres a hijas, como la barra.
      if (table == 'entradas_config' || table == 'entradas_cajas') return 2;
      if (table == 'entradas_ventas') return 4;
      if (table == 'entradas_anulaciones') return 5;
      // Cuelga de la venta, como la anulación.
      if (table == 'entradas_correcciones') return 5;
      if (table == 'entradas_verificaciones') return 5;
      // La entrega en dos partes (v81) cuelga del alumno, como la fila de
      // `entradas_retiro`: el contrato sube antes. Con la misma prioridad que esa
      // fila, sube en el orden en que se encoló: la entrega encola el renglón
      // antes que la fila, que es su reflejo.
      if (table == 'entradas_entregas') return 4;
      // La entrega por excepción (v88) nombra su renglón de la entrega: sube
      // después de él.
      if (table == 'entregas_por_excepcion') return 5;
      // Las devoluciones (v89) nombran su renglón en negativo de los pagos:
      // suben después de él.
      if (table == 'devoluciones') return 5;
      // Las entradas para rendir (v82): el renglón de lo rendido nombra su
      // venta, así que la venta (4) sube antes. En la nube no hay claves
      // foráneas: es para que quien mira no vea un "vendió" sin su plata.
      if (table == 'entradas_para_rendir') return 5;
      if (table == 'sesiones_caja') {
        return entry.operacion == SyncOperation.delete ? 6 : 2;
      }

      // Resto de tablas (transacciones, egresos, invitados, etc) dependen de evento
      return 2;
    }

    // Ordenamos la cola: primero por prioridad, luego por fecha (FIFO dentro de la prioridad)
    final sortedPending = List<SyncQueueEntry>.from(pending);
    sortedPending.sort((a, b) {
      final pA = getPriority(a);
      final pB = getPriority(b);
      if (pA != pB) return pA.compareTo(pB);
      return a.createdAt.compareTo(b.createdAt);
    });

    debugPrint(
      '📤 Procesando ${sortedPending.length} operaciones (Orden Jerárquico)...',
    );

    // Mantenemos un set de los IDs que están en esta cola para detectar dependencias pendientes
    final pendingIdsInQueue = pending.map((e) => e.registroId).toSet();

    // Un registro que falló mucho NO se abandona: se reintenta espaciado.
    // Antes se salteaba para siempre y, como el contador de pendientes
    // tampoco lo mostraba, el cobro moría en el disco de esa PC sin que
    // nadie se enterara (caso BENTEVEO 07/07, caso VALENTINA 18/04).
    //
    // Si toca o no se decide **una vez por pasada**, antes de recorrer. Cuando
    // se miraba adentro del bucle, el primer trabado sellaba la hora y los
    // demás ya no entraban: se reintentaba uno solo cada cinco minutos, y como
    // van por prioridad, uno que no puede subir nunca (una tabla que todavía no
    // existe en la nube) le sacaba el turno para siempre a un pago trabado.
    final aProcesar = entradasDeEstaPasada(
      sortedPending,
      tocaReintentarTrabados: _tocaReintentarTrabados,
    );
    if (aProcesar.any((e) => e.intentos >= intentosParaTrabado)) {
      _ultimoReintentoTrabados = _reloj.ahora();
    }

    // Las tablas en las que esta pasada encontró una fila que otro equipo borró a mano:
    // cada una se revisa una sola vez ([SeBorroEnLaNube]).
    final tablasBorradasEnLaNube = <String>{};

    // **Subir sin pisar** (8-dic-2026, `subir_sin_pisar.dart`): lo que la nube tiene de esas
    // filas se lee de a tandas, un pedido por tabla; la hora de la nube se mide una vez por
    // pasada y solo si hace falta comparar fechas.
    final idsSinPisar = <String, Set<String>>{};
    for (final e in aProcesar) {
      if (_vaSinPisar(e)) (idsSinPisar[e.tabla] ??= <String>{}).add(e.registroId);
    }
    final leidoDeLaNube = idsSinPisar.isEmpty ? null : await leerAntesDeSubir(_supabase, idsSinPisar);
    final armadasPorOtro = await _fiestasArmadasPorOtroEquipo(aProcesar);
    Future<Duration?>? corrimientoDeLaPasada;
    final ganoLaNube = <CambioQueGanoLaNube>[];

    pasada:
    for (final entry in aProcesar) {
      if (entry.intentos >= intentosParaTrabado) {
        debugPrint(
          '  ↻ Reintentando trabado: ${entry.tabla}/${entry.registroId} '
          '(${entry.intentos} intentos, último error: ${entry.ultimoError})',
        );
      }

      // BLOQUEO REFERENCIAL: Si el padre de este registro está en la MISMA cola pendiente,
      // posponemos este registro para la siguiente vuelta del motor.
      final payload = entry.payload;
      bool hasPendingParent = false;
      String? parentTable;
      String? parentId;

      if (payload['evento_id'] != null &&
          pendingIdsInQueue.contains(payload['evento_id'])) {
        hasPendingParent = true;
        // Detectar si el ID es de un evento o presupuesto en la cola
        final isPresupuesto = sortedPending.any(
          (e) =>
              e.tabla == 'presupuestos' && e.registroId == payload['evento_id'],
        );
        parentTable = isPresupuesto ? 'presupuestos' : 'eventos';
        parentId = payload['evento_id'];
      } else if (payload['presupuesto_id'] != null &&
          pendingIdsInQueue.contains(payload['presupuesto_id'])) {
        hasPendingParent = true;
        parentTable = 'presupuestos';
        parentId = payload['presupuesto_id'];
      } else if (payload['cliente_id'] != null &&
          pendingIdsInQueue.contains(payload['cliente_id'])) {
        hasPendingParent = true;
        parentTable = 'clientes';
        parentId = payload['cliente_id'];
      } else if (payload['contrato_alumno_id'] != null &&
          pendingIdsInQueue.contains(payload['contrato_alumno_id'])) {
        hasPendingParent = true;
        parentTable = 'contratos_alumnos';
        parentId = payload['contrato_alumno_id'];
      } else if (payload['prestamo_id'] != null &&
          pendingIdsInQueue.contains(payload['prestamo_id'])) {
        hasPendingParent = true;
        parentTable = 'prestamos_alquiler';
        parentId = payload['prestamo_id'];
      } else if (entry.tabla == 'eventos_servicios' &&
          payload['servicio_id'] != null &&
          pendingIdsInQueue.contains(payload['servicio_id'])) {
        // Caso especial: línea de servicio cuyo servicio (catálogo o ad-hoc) aún no subió.
        hasPendingParent = true;
        parentTable = 'servicios';
        parentId = payload['servicio_id'];
      }

      if (hasPendingParent) {
        debugPrint(
          '  ⏳ Posponiendo ${entry.tabla}/${entry.registroId}: esperando a $parentTable/$parentId',
        );
        continue;
      }

      try {
        if (_vaSinPisar(entry)) {
          final r = await _subirSinPisar(
            entry,
            leidoDeLaNube,
            () => corrimientoDeLaPasada ??= _medirElReloj(entry.tabla),
            otraPcLaArmo: entry.tabla == 'barra_precios' &&
                armadasPorOtro.contains('${entry.payload['evento_id']}'),
          );
          if (r.que == QuePasoAlSubir.sobraLoArmado) {
            final c = await _sacarLoArmado(entry);
            if (c != null) ganoLaNube.add(c);
            anySuccess = true;
            continue;
          }
          if (r.que == QuePasoAlSubir.ganoLaNube) {
            // Otro equipo la cambió después: este equipo se queda con lo de allá.
            final c = await _quedaLoDeLaNube(entry, r);
            if (c != null) ganoLaNube.add(c);
            anySuccess = true;
            continue;
          }
          final salio = await SyncQueue.markCompleted(
            entry.id!,
            leidaCon: entry.createdAt,
            confirmadaEn: entry.tabla,
          );
          if (salio) await _quedaConLaHoraDeLaNube(entry, r.updatedAt);
          anySuccess = true;
          if (r.que == QuePasoAlSubir.subio) _anotarParaElPulso(entry);
          continue;
        }
        await _executeSyncOperation(entry);
        final salio = await SyncQueue.markCompleted(
          entry.id!,
          leidaCon: entry.createdAt,
          confirmadaEn: entry.tabla,
        );
        debugPrint(
          salio
              ? '  √ ${entry.operacion.name} ${entry.tabla}/${entry.registroId}'
              : '  ↻ ${entry.tabla}/${entry.registroId} cambió mientras subía: '
                  'queda en la cola para subir lo nuevo',
        );
        anySuccess = true;
        _anotarParaElPulso(entry);

        // ACELERACIÓN TURBO: Si acabamos de subir un "padre", notificamos al loop
        // para que re-intente procesar hijos pausados en esta misma vuelta si es posible.
      } catch (e) {
        debugPrint('  ✗ Error sync ${entry.tabla}/${entry.registroId}: $e');

        if (e is SeBorroEnLaNube) {
          // Otro equipo la borró a mano: el cambio de acá no se sube y gana el borrado
          // (la regla de la 6.1.1). Sale de la cola —si no cambió mientras tanto— y la
          // revisión de esa tabla saca la fila de este equipo, con su constancia en
          // `borrados_en_otra_pc.txt` y la cuenta del alumno rehecha.
          await SyncQueue.markCompleted(entry.id!, leidaCon: entry.createdAt, confirmadaEn: entry.tabla);
          anySuccess = true;
          if (tablasBorradasEnLaNube.add(entry.tabla)) {
            await _revisarBorradosDe(await LocalDatabase.instance, entry.tabla, camino: CaminoDelBorrado.cuenta);
          }
          continue;
        }

        // **Qué quiso decir la nube, por el código del error** (6-dic-2026). Nada sale
        // de la cola por un error: solo cuando la nube devolvió la fila (arriba).
        switch (queDijoLaNube(e)) {
          case QueDijoLaNube.noEsta:
            // La nube no está (6.3.3): no es culpa de la fila. No se le suma un
            // intento —si no, un corte largo dejaba cobros "trabados" sin que
            // tuvieran nada malo— y no se sigue con las demás: se reintenta todo
            // junto.
            _caidaEnEstaTanda = true;
            break pasada;
          case QueDijoLaNube.sinPermiso:
            // La sesión vencida o cerrada: todas van a fallar igual. No es culpa de
            // la fila (no se le cuenta) y no se toca nada más: antes esto entraba
            // por "violates" al camino del padre y volvía a subir el padre con la
            // copia vieja de esta PC.
            await SyncQueue.markPaused(entry.id!, 'SIN_PERMISO: $e');
            _sinPermisoEnEstaTanda = true;
            break pasada;
          case QueDijoLaNube.faltaElPadre:
            debugPrint(
              '  ⏳ Pausa Referencial (${entry.tabla}/${entry.registroId}): Esperando integridad en la nube.',
            );
            // Solo acá se vuelve a subir el padre: la nube dijo que no lo tiene.
            final healed = await _attemptSelfHealing(entry);
            if (healed) {
              await SyncQueue.markPaused(entry.id!, 'ESPERANDO_PADRE: $e');
            } else {
              // Si el padre no existe localmente, es un error referencial insalvable
              // localmente. Incrementa los intentos: a los 10 queda trabada, contada.
              final isPermanent = entry.intentos >= 9;
              final errorMsg = isPermanent
                  ? 'ERROR_PERMANENTE: Padre no encontrado localmente'
                  : 'ESPERANDO_PADRE: Padre no encontrado localmente';
              await SyncQueue.markFailed(entry.id!, errorMsg);
            }
          case QueDijoLaNube.rechazo:
            // La nube no la aceptó por una regla suya, o no la confirmó: queda en la
            // cola, contada y a la vista, reintentando. **Nunca se saca por el texto
            // del error**: hasta el 6-dic, uno que dijera "unique" o "duplicate" se
            // sacaba como si ya estuviera arriba (un 23505 por otro único, o un
            // 42P10, son justo lo contrario).
            await SyncQueue.markFailed(entry.id!, e.toString());
        }
      }
    }
    if (ganoLaNube.isNotEmpty) {
      CambiosQueGanoLaNube.sumar(ganoLaNube);
      await CambiosQueGanoLaNube.anotar(ganoLaNube);
    }
    return anySuccess;
  }

  // ── Subir sin pisar (8-dic-2026) ─────────────────────────────────────────────

  /// Si esta entrada sube comparando con la nube ([tablasSinPisar]).
  bool _vaSinPisar(SyncQueueEntry e) =>
      tablasSinPisar.contains(e.tabla) &&
      e.operacion != SyncOperation.delete &&
      e.registroId.length == 36;

  Future<ResultadoSinPisar> _subirSinPisar(
    SyncQueueEntry entry,
    LoLeidoDeLaNube? leido,
    Future<Duration?> Function() corrimiento, {
    bool otraPcLaArmo = false,
  }) async {
    final (sabe, fila) = leido?.usar(entry.tabla, entry.registroId) ?? (false, null);
    return subirSinPisar(
      _supabase,
      tabla: entry.tabla,
      id: entry.registroId,
      payload: _cleanForRemote(entry.tabla, entry.payload),
      editadoAca: () async {
        final aca = cuandoSeEditoAca(entry.payload, entry.createdAt);
        final c = await corrimiento();
        return c == null ? aca : aca.add(c);
      },
      soloSiNoEsta: entry.payload[kSoloSiNoEsta] == true,
      esteEquipo: InstalacionId.valor,
      otraPcLaArmo: otraPcLaArmo,
      sabe: sabe,
      leida: fila,
    );
  }

  /// **Cuánto está corrido el reloj de este equipo del de la nube**: la hora del servidor
  /// (el encabezado `Date` de una respuesta) menos la de acá. El `updated_at` de la nube lo
  /// pone el servidor y el de acá la PC: antes de compararlos se corrige lo de acá. Menos de
  /// 2 s es la precisión del encabezado: no se corrige. Más de 2 minutos se anota. Sin poder
  /// medirla, null: se compara sin corregir.
  Future<Duration?> _medirElReloj(String tabla) async {
    if (kIsWeb) return null;
    try {
      final rest = _supabase.rest;
      final cliente = rest.httpClient ?? http.Client();
      final antes = DateTime.now();
      final r = await cliente
          .head(Uri.parse('${rest.url}/$tabla?select=id&limit=1'), headers: rest.headers)
          .timeout(const Duration(seconds: 5));
      final despues = DateTime.now();
      final fecha = r.headers['date'];
      if (fecha == null) return null;
      final medio = antes.add(despues.difference(antes) ~/ 2);
      final c = HttpDate.parse(fecha).difference(medio);
      if (c.abs() < const Duration(seconds: 2)) return Duration.zero;
      if (c.abs() > const Duration(minutes: 2)) {
        await CambiosQueGanoLaNube.anotarLinea(
          'La hora de esta PC está corrida ${c.inMinutes} minutos de la de la nube: '
          'se corrige al comparar lo que se sube.',
        );
      }
      return c;
    } catch (e) {
      debugPrint('⚠️ No se pudo medir la hora de la nube: $e');
      return null;
    }
  }

  /// Las fiestas que **otra PC ya armó en la nube** (alguna fila de `barra_precios` de otro
  /// equipo), de las que esta pasada tiene precios armados por la app sola: esos no se mezclan
  /// con lo de la otra (revisión del 9-dic). Sin saber quién es este equipo, o sin poder
  /// leer, ninguna: se sube como siempre, sin pisar.
  Future<Set<String>> _fiestasArmadasPorOtroEquipo(List<SyncQueueEntry> entradas) async {
    final yo = InstalacionId.valor;
    if (yo == null || yo.isEmpty) return const {};
    final eventos = {
      for (final e in entradas)
        if (e.tabla == 'barra_precios' && e.payload[kSoloSiNoEsta] == true && e.payload['evento_id'] != null)
          '${e.payload['evento_id']}',
    };
    if (eventos.isEmpty) return const {};
    try {
      final filas = await _supabase.from('barra_precios').select('evento_id, device_id').inFilter('evento_id', eventos.toList());
      return {for (final f in filas) if ('${f['device_id']}' != yo) '${f['evento_id']}'};
    } catch (_) {
      return const {};
    }
  }

  /// **Lo que armó la app sola y sobra**: otra PC ya armó esa fiesta. En una transacción, la
  /// entrada sale de la cola —si no cambió mientras tanto— y la fila se saca de este equipo
  /// (nunca la escribió una persona: la marca `_solo_si_no_esta` sigue puesta).
  Future<CambioQueGanoLaNube?> _sacarLoArmado(SyncQueueEntry entry) async {
    final db = await LocalDatabase.instance;
    var saco = false;
    await db.transaction((txn) async {
      final salio = await SyncQueue.markCompleted(entry.id!, leidaCon: entry.createdAt, executor: txn);
      if (!salio) return;
      await txn.delete(entry.tabla, where: 'id = ?', whereArgs: [entry.registroId]);
      saco = true;
    });
    if (!saco) return null;
    _anotarCambioBajado(entry.tabla);
    final (fiesta, producto) = await _nombresParaLaConstancia(db, entry.tabla, entry.payload);
    return CambioQueGanoLaNube(
      tabla: entry.tabla,
      aca: entry.payload,
      quedo: const {},
      cuando: DateTime.now().toUtc(),
      fiesta: fiesta,
      producto: producto,
      nota: 'lo había armado este equipo solo y otra PC ya armó esa fiesta: quedó lo de la otra',
    );
  }

  /// Después de subir: la fila de este equipo queda con el `updated_at` que devolvió la
  /// nube, sin encolar. Solo si sigue siendo la que se subió (no se editó mientras subía).
  Future<void> _quedaConLaHoraDeLaNube(SyncQueueEntry entry, String? updatedAt) async {
    if (updatedAt == null || updatedAt.isEmpty) return;
    try {
      final db = await LocalDatabase.instance;
      final local = entry.payload['updated_at'];
      await db.update(
        entry.tabla,
        {'updated_at': updatedAt},
        where: local == null ? 'id = ?' : 'id = ? AND updated_at = ?',
        whereArgs: local == null ? [entry.registroId] : [entry.registroId, '$local'],
      );
    } catch (e) {
      debugPrint('⚠️ ${entry.tabla}/${entry.registroId} sin la hora de la nube: $e');
    }
  }

  /// **Ganó la nube**: en una transacción, la entrada sale de la cola —si no cambió mientras
  /// subía— y la fila de la nube se guarda en este equipo sin encolar. Así la bajada deja de
  /// saltearla y la pantalla muestra lo que vale. Devuelve lo que se anota y se avisa.
  Future<CambioQueGanoLaNube?> _quedaLoDeLaNube(SyncQueueEntry entry, ResultadoSinPisar r) async {
    final fila = r.fila;
    if (fila == null) return null;
    final db = await LocalDatabase.instance;
    var guardo = false;
    await db.transaction((txn) async {
      final salio = await SyncQueue.markCompleted(entry.id!, leidaCon: entry.createdAt, executor: txn);
      if (!salio) return; // Se volvió a editar: la próxima pasada compara lo nuevo.
      final limpia = _cleanForSqlite(entry.tabla, Map<String, dynamic>.from(fila));
      if (limpia['id'] == null) return;
      await txn.insert(entry.tabla, limpia, conflictAlgorithm: ConflictAlgorithm.replace);
      guardo = true;
    });
    if (!guardo) return null;
    _anotarCambioBajado(entry.tabla);
    final (fiesta, producto) = await _nombresParaLaConstancia(db, entry.tabla, fila);
    return CambioQueGanoLaNube(
      tabla: entry.tabla,
      aca: r.leida ?? const {},
      quedo: fila,
      cuando: DateTime.now().toUtc(),
      fiesta: fiesta,
      producto: producto,
      editadoAca: cuandoSeEditoAca(entry.payload, entry.createdAt),
      enLaNubeAt: DateTime.tryParse('${fila['updated_at'] ?? ''}'),
    );
  }

  /// La fiesta y el producto de una fila de la barra, con lo que tiene este equipo.
  Future<(String?, String?)> _nombresParaLaConstancia(
    DatabaseExecutor db,
    String tabla,
    Map<String, dynamic> fila,
  ) async {
    String? fiesta, producto;
    try {
      final productoId = tabla == 'barra_productos' ? fila['id'] : fila['producto_id'];
      if (productoId != null) {
        final p = await db.query('barra_productos', columns: ['nombre'], where: 'id = ?', whereArgs: ['$productoId'], limit: 1);
        if (p.isNotEmpty) producto = p.first['nombre'] as String?;
      }
      final eventoId = fila['evento_id'];
      if (eventoId != null) {
        final e = await db.rawQuery(
          'SELECT c.nombre_completo AS institucion, e.nombre_festejado AS nombre '
          'FROM eventos e LEFT JOIN clientes c ON c.id = e.cliente_id WHERE e.id = ? LIMIT 1',
          ['$eventoId'],
        );
        if (e.isNotEmpty) {
          final i = (e.first['institucion'] as String?)?.trim() ?? '';
          fiesta = i.isNotEmpty ? i : (e.first['nombre'] as String?);
        }
      }
    } catch (_) {
      // Sin los nombres, el renglón dice qué es igual.
    }
    return (fiesta, producto);
  }

  /// **Antes de pagarle a un proveedor** (8-dic-2026): baja lo vendido, lo perdido, el precio
  /// de lista y lo ya pagado, para que lo que se le debe esté completo y el número del
  /// comprobante siga al último. Sin internet, false: no se paga.
  Future<bool> bajarParaPagar() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return false;
    try {
      final db = await LocalDatabase.instance;
      const tablas = [
        'barra_precios',
        'barra_cajas',
        'barra_ventas',
        'barra_anulaciones',
        'barra_stock_barras',
        'barra_stock_movimientos',
        'barra_costos',
        'barra_recetas',
        'barra_proveedores',
        'barra_proveedor_de_producto',
        'barra_pagos_proveedor',
      ];
      final bien = await Future.wait([for (final t in tablas) _pullTable(db, t, 'updated_at')]);
      return bien.every((b) => b);
    } catch (e) {
      debugPrint('⚠️ No bajó lo de la barra antes de pagar: $e');
      return false;
    }
  }

  /// **Antes de que BARRA arme sola una fiesta** (el arranque, lo que le falta): con
  /// internet baja lo de la barra y el precio de lista, para decidir con lo que tiene la nube
  /// y no con lo de este equipo (8-dic-2026). Sin internet, nada: se decide con lo de acá y
  /// la marca "solo si la nube no la tiene" alcanza para que no pise.
  Future<bool> bajarParaElArranque() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return false;
    try {
      final db = await LocalDatabase.instance;
      final tablas = [...tablasDeLaBarra, if (bajaLoDelJefe) 'barra_costos'];
      final bien = await Future.wait([for (final t in tablas) _pullTable(db, t, 'updated_at')]);
      return bien.every((b) => b);
    } catch (e) {
      debugPrint('⚠️ No bajó lo de la barra antes del arranque: $e');
      return false;
    }
  }

  /// Intenta sanar la integridad referencial re-encolando registros padre faltantes.
  /// Devuelve true si encontró y re-encoló al menos un padre localmente.
  Future<bool> _attemptSelfHealing(SyncQueueEntry childEntry) async {
    final payload = childEntry.payload;
    final parentDependencies = {
      'evento_id': 'eventos',
      'presupuesto_id': 'presupuestos',
      'cliente_id': 'clientes',
      'contrato_alumno_id': 'contratos_alumnos',
      'servicio_id': 'servicios',
      'prestamo_id': 'prestamos_alquiler',
    };

    final db = await LocalDatabase.instance;
    bool anyParentHealed = false;
    bool hasAnyFkToCheck = false;

    for (final entry in parentDependencies.entries) {
      final fkField = entry.key;
      final parentTable = entry.value;

      final parentId = payload[fkField] as String?;
      if (parentId == null || parentId.isEmpty) continue;

      hasAnyFkToCheck = true;

      // SOPORTE CASCADA: Si es evento_id, también podría estar en 'presupuestos'
      final potentialTables = (fkField == 'evento_id')
          ? ['eventos', 'presupuestos']
          : [parentTable];

      bool parentFound = false;
      for (final table in potentialTables) {
        final parentRows = await db.query(
          table,
          where: 'id = ?',
          whereArgs: [parentId],
        );
        if (parentRows.isNotEmpty) {
          debugPrint(
            '  [Self-Healing] Re-encolando padre $table/$parentId para desbloquear ${childEntry.tabla}',
          );
          await SyncQueue.enqueue(
            tabla: table,
            operacion: SyncOperation.insert,
            registroId: parentId,
            payload: parentRows.first,
          );
          parentFound = true;
          anyParentHealed = true;
          break;
        }
      }

      if (!parentFound) {
        debugPrint(
          '  [Self-Healing] Padre $parentId no encontrado en ${potentialTables.join('/')} localmente.',
        );
      }
    }

    return hasAnyFkToCheck ? anyParentHealed : false;
  }

  /// Valida que todos los campos UUID en el payload tengan formato correcto (36 chars).
  String? _validateUuidFields(Map<String, dynamic> payload) {
    const uuidFields = [
      'id',
      'evento_id',
      'presupuesto_id',
      'cliente_id',
      'servicio_id',
      'contrato_alumno_id',
      'invitado_id',
      'prestamo_id',
    ];
    for (final field in uuidFields) {
      if (payload.containsKey(field)) {
        final val = payload[field];
        if (val is String && val.isNotEmpty && val.length != 36) {
          return field;
        }
      }
    }
    return null;
  }

  /// Ejecuta una operación individual contra Supabase.
  Future<void> _executeSyncOperation(SyncQueueEntry entry) async {
    final payload = _cleanForRemote(entry.tabla, entry.payload);

    // Pre-validación: rechazar cualquier operación con UUID malformado
    final badField = _validateUuidFields(payload);
    if (badField != null) {
      throw Exception(
        'UUID_INVALIDO: El campo "$badField" contiene un valor no-UUID en ${entry.tabla}',
      );
    }

    // **Subida solo si la nube la confirma** (6-dic-2026): ver `subirConfirmando`. Una
    // entrada de antes con el id armado "evento_servicio" se confirma por el id de la
    // fila; su borrado va por el camino de siempre (abajo).
    if (entry.registroId.length == 36 || entry.operacion != SyncOperation.delete) {
      final id = entry.registroId.length == 36 ? entry.registroId : '${payload['id'] ?? ''}';
      await subirConfirmando(
        _supabase,
        tabla: entry.tabla,
        operacion: entry.operacion,
        id: id,
        payload: payload,
        haySesion: _haySesion,
        filaEntera: () => _filaEnteraParaLaNube(entry.tabla, id),
        // Lo que se borra a mano no se vuelve a crear con un cambio pendiente: gana el
        // borrado del otro equipo (ver `SeBorroEnLaNube`).
        seBorraAMano: _tablasAReconciliar.contains(entry.tabla),
      );
      return;
    }
    switch (entry.operacion) {
      case SyncOperation.insert:
      case SyncOperation.update:
        break; // Arriba.
      case SyncOperation.delete:
        if (!_haySesion) throw const SinSesionParaSubir();
        if (entry.tabla == 'eventos_servicios' ||
            entry.tabla == 'presupuesto_servicios') {
          // Legado: eventoId_servicioId
          final parts = entry.registroId.split('_');
          if (parts.length == 2) {
            final parentField = entry.tabla == 'eventos_servicios'
                ? 'evento_id'
                : 'presupuesto_id';
            await _supabase
                .from(entry.tabla)
                .delete()
                .eq(parentField, parts[0])
                .eq('servicio_id', parts[1]);
          }
        } else {
          await _supabase.from(entry.tabla).delete().eq('id', entry.registroId);
        }
        break;
    }
  }

  /// La fila entera de este equipo, lista para la nube: la sube un cambio que no
  /// encontró la fila allá ([subirConfirmando]). Null si este equipo no la tiene.
  Future<Map<String, dynamic>?> _filaEnteraParaLaNube(String tabla, String id) async {
    if (id.length != 36) return null;
    try {
      final db = await LocalDatabase.instance;
      final filas = await db.query(tabla, where: 'id = ?', whereArgs: [id], limit: 1);
      if (filas.isEmpty) return null;
      return _cleanForRemote(tabla, Map<String, dynamic>.from(filas.first));
    } catch (e) {
      debugPrint('No se pudo leer $tabla/$id entera para subirla: $e');
      return null;
    }
  }

  Future<void> _pullFromCloud() async {
    final db = await LocalDatabase.instance;

    debugPrint('📥 Pull Cloud → Local (En Paralelo)...');

    _tablasConFalloPull.clear();
    await Future.wait([
      _pullTable(db, 'clientes', 'updated_at'),
      _pullTable(db, 'servicios', 'updated_at'),
      _pullTable(db, 'eventos', 'updated_at'),
      _pullTable(db, 'eventos_servicios', 'updated_at', primaryKey: 'id'),
      _pullTable(db, 'presupuestos', 'updated_at'),
      _pullTable(db, 'presupuesto_servicios', 'updated_at', primaryKey: 'id'),
      _pullTable(db, 'transacciones', 'updated_at'),
      _pullTable(db, 'egresos', 'updated_at'),
      _pullTable(db, 'contratos_alumnos', 'updated_at'),
      _pullTable(db, 'notas_operativas_contrato', 'updated_at'),
      _pullTable(db, 'pagos_contrato_alumno', 'updated_at'),
      _pullTable(db, 'invitados', 'updated_at'),
      _pullTable(db, 'solicitudes_cotizacion', 'updated_at'),
      _pullTable(db, 'prestamos_alquiler', 'updated_at'),
      _pullTable(db, 'prestamo_alquiler_lineas', 'updated_at'),
      _pullTable(db, 'pagos_prestamo_alquiler', 'updated_at'),
      _pullTable(db, 'calculos_rentabilidad', 'updated_at'),
      _pullTable(db, 'obligaciones_pago', 'updated_at'),
      _pullTable(db, 'caja_fuerte_movimientos', 'updated_at'),
      _pullTable(db, 'compromisos_personal', 'updated_at'),
      _pullTable(db, 'rentabilidad_config', 'updated_at'),
      _pullTable(db, 'cierre_caja_guia_movimientos', 'updated_at'),
      _pullTable(db, 'cierre_caja_anotaciones', 'updated_at'),
      _pullTable(db, 'operadores_caja', 'updated_at'),
      _pullTable(db, 'sesiones_caja', 'updated_at'),
      _pullTable(db, 'sillas_reparto', 'updated_at'),
      _pullTable(db, 'entradas_retiro', 'updated_at'),
      _pullTable(db, 'sorteos_mesas', 'updated_at'),
      _pullTable(db, 'planos_evento', 'updated_at'),
      _pullTable(db, 'mesas_movimientos', 'updated_at'),
      _pullTable(db, 'predios', 'updated_at'),
      _pullTable(db, 'mora_congelada', 'updated_at'),
      _pullTable(db, 'permisos_operador', 'updated_at'),
      _pullTable(db, 'permisos_operador_cambios', 'updated_at'),
      _pullTable(db, 'barra_productos', 'updated_at'),
      _pullTable(db, 'barra_precios', 'updated_at'),
      _pullTable(db, 'barra_cajas', 'updated_at'),
      _pullTable(db, 'barra_ventas', 'updated_at'),
      _pullTable(db, 'barra_anulaciones', 'updated_at'),
      _pullTable(db, 'sillas_puerta', 'updated_at'),
      _pullTable(db, 'como_lo_nombran', 'updated_at'),
      _pullTable(db, 'barra_vales', 'updated_at'),
      _pullTable(db, 'barra_recargos', 'updated_at'),
      _pullTable(db, 'barra_cierres', 'updated_at'),
      _pullTable(db, 'barra_stock_barras', 'updated_at'),
      _pullTable(db, 'barra_stock_movimientos', 'updated_at'),
      _pullTable(db, 'barra_costos', 'updated_at'),
      _pullTable(db, 'barra_recetas', 'updated_at'),
      _pullTable(db, 'barra_caja_movimientos', 'updated_at'),
      _pullTable(db, 'barra_stock_del_dia', 'updated_at'),
      _pullTable(db, 'barra_proveedores', 'updated_at'),
      _pullTable(db, 'barra_proveedor_de_producto', 'updated_at'),
      _pullTable(db, 'barra_pagos_proveedor', 'updated_at'),
      _pullTable(db, 'lugares_vistos', 'updated_at'),
      _pullTable(db, 'entradas_config', 'updated_at'),
      _pullTable(db, 'entradas_cajas', 'updated_at'),
      _pullTable(db, 'entradas_ventas', 'updated_at'),
      _pullTable(db, 'entradas_anulaciones', 'updated_at'),
      _pullTable(db, 'entradas_correcciones', 'updated_at'),
      _pullTable(db, 'entradas_verificaciones', 'updated_at'),
      _pullTable(db, 'entradas_entregas', 'updated_at'),
      _pullTable(db, 'entradas_para_rendir', 'updated_at'),
      _pullTable(db, 'entregas_por_excepcion', 'updated_at'),
      _pullTable(db, 'devoluciones', 'updated_at'),
    ]);

    // Lo borrado en otra PC, antes de la mora: la mora se rehace desde los
    // pagos, y con un pago borrado adentro saldría mal y subiría.
    await _reconcileDeletes();
    _moraRevisadaEnEstaSesion = true;
    await revisarMora();

    if (_tablasConFalloPull.isNotEmpty) {
      final fallidas = _tablasConFalloPull.toList()..sort();
      _lastError = 'No bajaron: ${fallidas.join(", ")}';
      debugPrint('📥 Pull incompleto — $_lastError');
    } else {
      debugPrint('📥 Pull completado');
    }
  }

  /// `id → updated_at` local de las filas que acaban de bajar.
  ///
  /// Solo sirve para decidir si avisar (ver [filaEsNovedad]); por eso nunca
  /// lanza: si la consulta falla devuelve `null` y todo cuenta como novedad, que
  /// en el peor caso es un refresco de pantalla de más, no un pull caído.
  Future<Map<String, Object?>?> _versionesLocales(
    Database db,
    String table,
    String dateColumn,
    List<Map<String, dynamic>> rows,
  ) async {
    try {
      final ids = [
        for (final r in rows)
          if (r['id'] is String) r['id'] as String,
      ];
      final out = <String, Object?>{};
      const lote = 500;
      for (var i = 0; i < ids.length; i += lote) {
        final parte = ids.sublist(
          i,
          i + lote > ids.length ? ids.length : i + lote,
        );
        final filas = await db.query(
          table,
          columns: ['id', dateColumn],
          where: 'id IN (${List.filled(parte.length, '?').join(',')})',
          whereArgs: parte,
        );
        for (final f in filas) {
          out[f['id'] as String] = f[dateColumn];
        }
      }
      return out;
    } catch (_) {
      return null;
    }
  }

  /// Descarga y upsert de una tabla. Soporta pull incremental mediante _sync_meta.
  ///
  /// Devuelve si bajó bien (también si no había nada nuevo). Si falló, además
  /// la anota en [_tablasConFalloPull].
  Future<bool> _pullTable(
    Database db,
    String table,
    String? orderBy, {
    String primaryKey = 'id',

    /// En `false`, lo nuevo que baje no refresca las pantallas: es el latido
    /// de una caja de la otra PC (6.3.3).
    bool avisar = true,
  }) async {
    // El precio de lista es solo del jefe: una tablet no lo baja (v84).
    if (table == 'barra_costos' && !bajaLoDelJefe) return true;
    // Los proveedores y lo que se les pagó (v90): solo del jefe, como el precio de lista.
    if (tablasSoloDelJefe.contains(table) && !bajaLoDelJefe) return true;
    try {
      final String claveMeta = 'last_pull_$table';
      // Consultar última fecha de sincronización exitosa
      final metaRows = await db.query(
        '_sync_meta',
        where: 'clave = ?',
        whereArgs: [claveMeta],
      );
      final String? lastSyncStr = metaRows.isNotEmpty
          ? metaRows.first['valor'] as String
          : null;

      final String? dateColumn = _incrementalColumns[table];
      dynamic query = _supabase.from(table).select();

      // El reloj de la PC ya no participa del marcador: la marca sale del
      // `updated_at` más alto que devuelva esta consulta (ver `marcaDeLoBajado`,
      // más abajo). Por eso acá no se toma ninguna hora local.

      if (lastSyncStr != null && dateColumn != null) {
        // Pull Incremental: traer solo lo nuevo/modificado
        query = query.gt(dateColumn, lastSyncStr);
        debugPrint(
          '  📥 $table: Solicitando cambios incremental desde $lastSyncStr (usando $dateColumn)...',
        );
      } else {
        debugPrint('  📥 $table: Solicitando pull completo...');
      }

      if (_tablasFechaCorteCierre.contains(table)) {
        query = query.gte('fecha', kCierreCajaSyncFechaCorte);
      }

      if (orderBy != null) {
        query = query.order(orderBy, ascending: false);
      }

      // Paginación: Supabase devuelve máx. 1000 filas por request.
      // Iteramos en páginas hasta agotar los registros disponibles.
      const int kPageSize = 1000;
      final allData = <Map<String, dynamic>>[];
      int fromIdx = 0;
      while (true) {
        final List<dynamic> page = await query.range(
          fromIdx,
          fromIdx + kPageSize - 1,
        );
        final pageRows = page.cast<Map<String, dynamic>>();
        allData.addAll(pageRows);
        if (pageRows.length < kPageSize) break;
        fromIdx += kPageSize;
      }
      final rows = allData;

      if (rows.isEmpty) {
        // El marcador se queda donde estaba. Antes se lo empujaba a "ahora" con
        // el reloj de la PC, que es justo lo que no hay que hacer: no bajó nada,
        // así que no hay nada nuevo que prometer, y adelantarlo puede dejar del
        // otro lado del filtro a las filas escritas en la diferencia entre los
        // dos relojes. No mover nada no cuesta un request de más: la próxima
        // pasada pide el mismo rango y vuelve a venir vacía.
        return true;
      }

      // No pisar registros con cambios locales pendientes de subir.
      final pendingRows = await db.query(
        '_sync_queue',
        columns: ['registro_id'],
        where: 'tabla = ?',
        whereArgs: [table],
      );
      final pendingIds = pendingRows
          .map((r) => r['registro_id'] as String)
          .toSet();

      // **Una caja cerrada acá no vuelve a abierta por una bajada** (6-dic-2026). La
      // central tiene la caja que le pasó la tablet (cerrada) sin tenerla en su cola; si la
      // nube todavía la tiene abierta, la bajada la reabría acá y la central decía "todo en
      // la nube". La cerrada sube por la tablet o por la central; la abierta de la nube
      // queda vieja.
      final cajasCerradasAca = table == 'barra_cajas'
          ? await cajasCerradasEnLaBase(db)
          : const <String>{};

      // Qué versión de cada fila hay acá, para avisar solo si algo cambió.
      final versionesLocales = dateColumn == null
          ? null
          : await _versionesLocales(db, table, dateColumn, rows);
      var novedades = 0;

      const fkFields = [
        'evento_id',
        'cliente_id',
        'contrato_alumno_id',
        'servicio_id',
        'invitado_id',
        'prestamo_id',
      ];

      Map<String, double?>? preservedBonifPctByEventoId;
      // El vínculo al presupuesto se rellena hacia atrás en la migración v69,
      // local en cada PC. Si la nube todavía no lo tiene (la migración de
      // Supabase se corre a mano), un pull lo pisaría con null y el evento
      // volvería a quedar huérfano. Se conserva el local cuando la nube no trae.
      Map<String, String?>? preservedPresupuestoIdByEventoId;
      if (table == 'eventos') {
        final localPctRows = await db.query(
          'eventos',
          columns: ['id', 'bonificacion_global_pct', 'presupuesto_id'],
        );
        preservedBonifPctByEventoId = {
          for (final r in localPctRows)
            r['id'] as String: r['bonificacion_global_pct'] != null
                ? (r['bonificacion_global_pct'] as num).toDouble()
                : null,
        };
        preservedPresupuestoIdByEventoId = {
          for (final r in localPctRows)
            r['id'] as String: (r['presupuesto_id'] as String?)?.trim(),
        };
      }

      Map<String, MoraLocalDelContrato>? preservedContratoMoraLocal;
      if (table == 'contratos_alumnos') {
        final localMoraRows = await db.query(
          'contratos_alumnos',
          columns: [
            'id',
            'mora_exenta_hasta',
            'mora_fecha_referencia',
            'mora_exencion_reinicia',
            'mora_tracked_ajuste',
          ],
        );
        preservedContratoMoraLocal = {
          for (final r in localMoraRows)
            r['id'] as String: MoraLocalDelContrato.deFila(r),
        };
      }
      // Ajustes de la mora que esta PC tenía y que la nube trae en 0: quedan
      // escritos en `revision_mora.txt` (ver [ajusteQueSeVa]).
      final ajustesQueSeFueron = <String>[];

      final batch = db.batch();
      int skipped = 0;

      // Fila más vieja que bajó de la nube y NO se pudo escribir por tener un
      // cambio local sin subir. El marcador de esta tanda no puede pasarla.
      //
      // Sin esto se pierden datos en silencio: el pull pide
      // `updated_at > marcador`, así que una fila salteada mientras el marcador
      // avanza queda del otro lado y no se vuelve a pedir nunca. Le pegaba justo
      // a la fila más caliente —la que dos personas tocaron a la vez—: el
      // operador cobraba un contrato, el jefe lo modificaba, el pull bajaba la
      // versión del jefe, la salteaba para no pisar el cobro, y movía el
      // marcador igual. Al vaciarse la cola la modificación ya estaba atrás y
      // la otra PC no la veía más.
      //
      // Solo retiene este caso. Un id o una FK malformados también saltean, pero
      // arreglarlos en la nube les bumpea el `updated_at` y vuelven a bajar
      // solos; retener por ellos clavaría el marcador para siempre y la tabla se
      // re-descargaría entera en cada bajada. El corte de fecha de cierre es
      // deliberado y permanente, así que tampoco cuenta.
      DateTime? marcaPendienteMasVieja;
      void retenerMarcador(Map<String, dynamic> row) {
        if (dateColumn == null) return;
        final crudo = row[dateColumn]?.toString();
        if (crudo == null || crudo.isEmpty) return;
        final fecha = DateTime.tryParse(crudo)?.toUtc();
        if (fecha == null) return;
        if (marcaPendienteMasVieja == null ||
            fecha.isBefore(marcaPendienteMasVieja!)) {
          marcaPendienteMasVieja = fecha;
        }
      }

      for (var index = 0; index < rows.length; index++) {
        final row = rows[index];
        if (_tablasFechaCorteCierre.contains(table)) {
          final f = row['fecha']?.toString() ?? '';
          if (!cierreCajaFechaElegibleSync(f)) {
            skipped++;
            continue;
          }
        }
        final id = row['id'] as String?;
        if (id != null && pendingIds.contains(id)) {
          skipped++;
          retenerMarcador(row);
          continue;
        }
        if (id != null && id.length != 36) {
          if (table != 'eventos_servicios' &&
              table != 'presupuesto_servicios') {
            skipped++;
            continue;
          }
        }
        // El plano de una fiesta lleva un id fijo. Uno con otro id (cargado a
        // mano en la nube) pisaría el de esta PC por el UNIQUE de `evento_id`,
        // y después el sorteo de esa fiesta no podría guardar: se saltea.
        if (table == 'planos_evento' && !planoTraeIdFijo(row)) {
          skipped++;
          continue;
        }
        if (table == 'barra_cajas' && id != null && cajaQueNoSeReabre(cajasCerradasAca, id, row)) {
          skipped++;
          continue;
        }

        bool hasBadFk = false;
        for (final fk in fkFields) {
          final fkVal = row[fk] as String?;
          if (fkVal != null && fkVal.isNotEmpty && fkVal.length != 36) {
            hasBadFk = true;
            skipped++;
            break;
          }
        }
        if (hasBadFk) continue;

        if (versionesLocales == null ||
            filaEsNovedad(
              existeLocal: id != null && versionesLocales.containsKey(id),
              versionLocal: versionesLocales[id],
              versionNube: row[dateColumn],
            )) {
          novedades++;
        }

        var cleanRow = _cleanForSqlite(table, row);
        if (table == 'eventos_servicios' || table == 'presupuesto_servicios') {
          final insertMap = Map<String, dynamic>.from(cleanRow);
          final rawId = (insertMap['id'] as String?)?.trim() ?? '';
          if (rawId.length != 36) {
            final parentKey = table == 'eventos_servicios'
                ? 'evento_id'
                : 'presupuesto_id';
            final pid = (insertMap[parentKey] as String?)?.trim() ?? '';
            final sid = (insertMap['servicio_id'] as String?)?.trim() ?? '';
            if (pid.isEmpty || sid.isEmpty) {
              skipped++;
              continue;
            }
            final ctx = table == 'eventos_servicios' ? 'es' : 'ps';
            insertMap['id'] = UuidUtils.lineaIdDeterministic(
              ctx,
              pid,
              sid,
              index,
            );
          }
          cleanRow = insertMap;
        }
        if (table == 'eventos' && preservedBonifPctByEventoId != null) {
          final eid = cleanRow['id'] as String;
          final cloudPctRaw = row['bonificacion_global_pct'];
          final insertRow = Map<String, dynamic>.from(cleanRow);
          if (cloudPctRaw != null) {
            insertRow['bonificacion_global_pct'] = double.tryParse(
              cloudPctRaw.toString(),
            );
          } else {
            final preserved = preservedBonifPctByEventoId[eid];
            if (preserved != null) {
              insertRow['bonificacion_global_pct'] = preserved;
            }
          }
          final cloudPresupuestoId =
              (row['presupuesto_id'] as String?)?.trim();
          if (cloudPresupuestoId == null || cloudPresupuestoId.isEmpty) {
            final preservado = preservedPresupuestoIdByEventoId?[eid];
            if (preservado != null && preservado.isNotEmpty) {
              insertRow['presupuesto_id'] = preservado;
            }
          }
          batch.insert(
            table,
            insertRow,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        } else if (table == 'contratos_alumnos' &&
            preservedContratoMoraLocal != null) {
          final cid = cleanRow['id'] as String;
          final preserved = preservedContratoMoraLocal[cid];
          // Qué manda la nube y qué conserva la PC: ver [contratoAlBajar].
          final insertRow = contratoAlBajar(cleanRow, preserved);
          final seVa = ajusteQueSeVa(cleanRow, preserved);
          if (seVa != null) {
            ajustesQueSeFueron.add(renglonAjusteQueSeVa(
              (cleanRow['nombre_alumno'] as String?) ?? cid,
              seVa,
            ));
          }
          batch.insert(
            table,
            insertRow,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        } else {
          batch.insert(
            table,
            cleanRow,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await batch.commit(noResult: true);
      if (novedades > 0 && avisar) _anotarCambioBajado(table);
      // La otra PC congeló o descongeló: la cuenta de la mora lo tiene que ver
      // ya, antes de que la grilla se refresque al final del ciclo (6.2.1).
      if (novedades > 0 && table == 'mora_congelada') {
        await MoraCongeladaRepository.cargarRegistroEn(db);
      }
      if (ajustesQueSeFueron.isNotEmpty) {
        try {
          await RevisionMoraConstancia.anotar(
            ajustesQueSeFueron,
            queHizo: queHizoAjustesQueSeFueron,
          );
        } catch (_) {
          // La constancia es un aviso, no puede frenar la bajada.
        }
      }

      // Guardar última marca de tiempo de sincronización exitosa.
      //
      // Sale del `updated_at` más alto que trajo esta bajada, no del reloj de la
      // PC: es el mismo reloj contra el que después se compara. Si ninguna fila
      // trajo fecha legible, el marcador no se toca.
      //
      // Y si algo quedó sin escribirse por tener un cambio local sin subir, el
      // marcador se queda un milisegundo antes de esa fila: el próximo pull la
      // vuelve a pedir en vez de saltearla para siempre. Cuesta re-bajar unas
      // pocas filas por ciclo y paga no perder ninguna.
      if (dateColumn != null) {
        final marcaDelServidor = marcaDeLoBajado(rows, dateColumn);
        if (marcaDelServidor == null) {
          debugPrint(
            '  ⏸️ $table: ninguna fila trajo $dateColumn legible — marcador sin mover',
          );
        } else {
          final marca = marcadorPullSeguro(
            ahora: marcaDelServidor,
            pendienteMasVieja: marcaPendienteMasVieja,
          );
          if (marcaPendienteMasVieja != null) {
            debugPrint(
              '  ⏸️ $table: marcador retenido en $marca — $skipped fila(s) con cambios locales sin subir',
            );
          }
          await db.insert('_sync_meta', {
            'clave': claveMeta,
            'valor': marca,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }

      // Podar duplicados en las tablas de líneas (eventos_servicios /
      // presupuesto_servicios). La migración v35 reasignó UUIDs locales, así que
      // las filas de la nube llegan con su UUID original y conviven con las que
      // se generaron acá → duplicados.
      //
      // Solo se poda cuando la bajada fue COMPLETA, que es cuando `rows` es toda
      // la tabla y "lo que no vino" de verdad no existe. `filasAPodar` es la
      // autoridad sobre eso; el `fotoCompleta` de este `if` solo evita hacer dos
      // consultas al pedo en cada ciclo incremental.
      final fotoCompleta = lastSyncStr == null;
      if (fotoCompleta &&
          (table == 'eventos_servicios' || table == 'presupuesto_servicios')) {
        final cloudIds = <String>{};
        for (var i = 0; i < rows.length; i++) {
          final rawId = (rows[i]['id'] as String?)?.trim() ?? '';
          if (rawId.length == 36) {
            cloudIds.add(rawId);
          } else {
            final parentKey = table == 'eventos_servicios'
                ? 'evento_id'
                : 'presupuesto_id';
            final pid = (rows[i][parentKey] as String?)?.trim() ?? '';
            final sid = (rows[i]['servicio_id'] as String?)?.trim() ?? '';
            if (pid.isNotEmpty && sid.isNotEmpty) {
              final ctx = table == 'eventos_servicios' ? 'es' : 'ps';
              cloudIds.add(UuidUtils.lineaIdDeterministic(ctx, pid, sid, i));
            }
          }
        }

        final pendingRows = await db.query(
          '_sync_queue',
          columns: ['registro_id'],
          where: "tabla = ?",
          whereArgs: [table],
        );
        final pendingIds = pendingRows
            .map((r) => r['registro_id'] as String)
            .toSet();

        final localRows = await db.query(table, columns: ['id']);
        final localIds = localRows
            .map((r) => (r['id'] as String?) ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();

        final aPodar = filasAPodar(
          fotoCompleta: fotoCompleta,
          idsLocales: localIds,
          idsEnLaNube: cloudIds,
          idsPendientes: pendingIds,
        );
        for (final id in aPodar) {
          await db.delete(table, where: 'id = ?', whereArgs: [id]);
        }
        if (aPodar.isNotEmpty) {
          debugPrint(
            '  🧹 $table: ${aPodar.length} filas huérfanas eliminadas (dedup post-migración)',
          );
        }
      }

      final stored = rows.length - skipped;
      debugPrint(
        '  📥 $table: $stored registros${skipped > 0 ? " ($skipped corruptos omitidos)" : ""}',
      );
      return true;
    } catch (e) {
      // No se relanza: el watermark no avanzó, así que la próxima bajada
      // reintenta el mismo rango y nada se pierde. Pero se anota, para que
      // quien llamó pueda decir que el pull quedó incompleto en vez de
      // informar "sincronizado".
      _tablasConFalloPull.add(table);
      if (esCaidaDeLaNube(e)) _caidaEnEstaTanda = true;
      debugPrint('  ⚠️ Error pull $table: $e');
      return false;
    }
  }

  /// Si en la bajada o la subida en curso la nube no contestó (ver
  /// [esCaidaDeLaNube]).
  var _caidaEnEstaTanda = false;

  /// Si en la última pasada de subida la nube dijo que no hay permiso (la sesión).
  var _sinPermisoEnEstaTanda = false;

  /// Las tablas que Recepción necesita de un evento masivo: el evento, los
  /// alumnos, cómo repartió cada familia sus sillas y el plano.
  static const tablasDeLaPuerta = [
    'eventos',
    'contratos_alumnos',
    'sillas_reparto',
    'planos_evento',
    // La tablet preparada en la oficina se lleva los PIN: en el salón puede no
    // haber internet para ir a buscarlos.
    'operadores_caja',
    'permisos_operador',
    // Las sillas que ya se sumaron esa noche (v78): si la notebook se reinicia
    // sin internet, tiene que saber cuáles mesas ya están en el tope.
    'sillas_puerta',
    // Cómo lo nombran (v85): lo que se nombró en la oficina, para la noche sin internet.
    'como_lo_nombran',
    // La venta de entradas (v80, 6.9.0): la tablet que se prepara en la oficina
    // vende sin internet con el precio y lo vendido (los números de las
    // anticipadas ya vendidas no se repiten). Sin el SQL de la v80 en la nube,
    // "Lista para trabajar sin internet" no queda lista.
    'entradas_config',
    'entradas_cajas',
    'entradas_ventas',
    'entradas_anulaciones',
    'entradas_verificaciones',
    // Las correcciones de los números (v87): sin ellas la tablet avisaría
    // repetido un número que el jefe ya corrigió. Sin el SQL de la v87 en la
    // nube, "Lista para trabajar sin internet" no queda lista.
    'entradas_correcciones',
    // La entrega sin cargo de las 8 juntas (6.9.x): la tablet **entrega sin
    // internet**, y tiene que saber a quién ya se le entregó y qué números de
    // las generales ya tienen dueño. Ya no es para VENDER: desde el 20-nov lo
    // vendido es otro talonario (las anticipadas) y no mira lo entregado.
    'entradas_retiro',
    // La entrega en dos partes (v81): la tablet entrega sin internet una parte
    // que otro equipo pudo haber dado, y los números de las generales ya
    // entregadas no se repiten.
    'entradas_entregas',
    // La entrega por excepción (v88): la marca de quien se llevó algo debiendo,
    // también sin internet. Sin el SQL de la v88 en la nube, "Lista para
    // trabajar sin internet" no queda lista.
    'entregas_por_excepcion',
    // Las entradas para rendir (v82, 21-nov-2026): la tablet que vende sin
    // internet tiene que saber qué números se llevó cada uno (no los vende) y
    // a quién le quedan por rendir (rinde sin internet). Sin el SQL de la v82
    // en la nube, "Lista para trabajar sin internet" no queda lista.
    'entradas_para_rendir',
    // El registro de sorteos (17-nov-2026): de ahí sale qué tenía cada familia
    // al sorteo, que decide qué entradas van con descuento y cuáles sin él.
    // Sin esto la tablet que vende sin internet le daría el descuento a todo.
    'sorteos_mesas',
    // Lo que se le bajó a una familia después del sorteo (v86): sin esto, lo
    // vuelto a poner iría con descuento. Sin el SQL de la v86 en la nube,
    // "Lista para trabajar sin internet" no queda lista.
    'lugares_vistos',
  ];

  /// Lo que tiene que estar al día para aceptar la lista de PRECIOS de una
  /// fiesta sorteada antes de la regla del descuento (`RevisionDeLugares`): los
  /// alumnos, sus pagos, el reparto de sus sillas y el registro de sorteos.
  static const tablasDeLosLugares = [
    'contratos_alumnos',
    'pagos_contrato_alumno',
    'sillas_reparto',
    'sorteos_mesas',
  ];

  /// Lo que SACAR (6.9.13) mira antes de guardar, además de
  /// [tablasDeLosLugares]: lo ya devuelto, las mesas fijadas del plano, las
  /// entradas compradas y si cada caja sigue abierta.
  static const tablasParaSacar = [
    ...tablasDeLosLugares,
    'devoluciones',
    'planos_evento',
    'entradas_ventas',
    'entradas_anulaciones',
    'sesiones_caja',
  ];

  /// Baja ya las [tablasParaSacar]. Devuelve si bajaron todas. Como
  /// [bajarParaLosLugares]: no espera al motor ni cambia su estado.
  Future<bool> bajarParaSacar() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return false;
    try {
      final db = await LocalDatabase.instance;
      final bien = await Future.wait([
        for (final tabla in tablasParaSacar) _pullTable(db, tabla, 'updated_at'),
      ]);
      return bien.every((b) => b);
    } catch (e) {
      debugPrint('⚠️ No bajó lo que hace falta para sacar: $e');
      return false;
    }
  }

  /// Baja ya las [tablasDeLosLugares]. Devuelve si bajaron **todas**: con una
  /// sola que falte, la lista no se acepta. Lo pide el jefe una vez por fiesta,
  /// al apretar ACEPTAR; no corre en reposo. Como [bajarParaLaPuerta]: no
  /// espera al motor ni cambia su estado.
  Future<bool> bajarParaLosLugares() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return false;
    try {
      final db = await LocalDatabase.instance;
      final bien = await Future.wait([
        for (final tabla in tablasDeLosLugares)
          _pullTable(db, tabla, 'updated_at'),
      ]);
      return bien.every((b) => b);
    } catch (e) {
      debugPrint('⚠️ No bajó lo que hace falta para revisar los lugares: $e');
      return false;
    }
  }

  /// Baja ya las [tablasDeLaPuerta], para "Lista para trabajar sin internet"
  /// (sección 5 de la 6.0.0). Devuelve si bajaron todas.
  ///
  /// No espera a que el motor se desocupe ni cambia su estado: si otra bajada
  /// está trayendo las mismas tablas a la vez no pasa nada, porque escribir
  /// dos veces la misma fila deja lo mismo.
  Future<bool> bajarParaLaPuerta() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return false;
    try {
      final db = await LocalDatabase.instance;
      final bien = await Future.wait([
        for (final tabla in tablasDeLaPuerta)
          _pullTable(db, tabla, 'updated_at'),
      ]);
      return bien.every((b) => b);
    } catch (e) {
      debugPrint('⚠️ No bajaron las tablas de la puerta: $e');
      return false;
    }
  }

  /// Lo que una caja de barra necesita para vender sin internet (v77): la fiesta, los
  /// operadores con sus permisos (el PIN anda sin el jefe), el catálogo, los precios y
  /// el recargo de cada fiesta (v78; sin su SQL en la nube, la tablet no queda lista).
  /// Las cajas y las ventas no: cada equipo tiene las suyas, y las de las otras cajas
  /// llegan por el pulso y la red de seguridad cuando hay internet.
  static const tablasDeLaBarra = [
    'eventos',
    'operadores_caja',
    'permisos_operador',
    'barra_productos',
    'barra_precios',
    'barra_recargos',
    // Las recetas (v84, sin plata): el Speed del vodka baja del stock de la tablet.
    'barra_recetas',
    // Si el stock de un producto se dividió entre las fiestas del día (v90).
    'barra_stock_del_dia',
  ];

  /// Las tablas de la barra que son **solo del jefe** (v90), como `barra_costos`: los
  /// proveedores y lo que se les pagó. No bajan a una tablet ([bajaLoDelJefe]).
  static const tablasSoloDelJefe = {
    'barra_proveedores',
    'barra_proveedor_de_producto',
    'barra_pagos_proveedor',
  };

  /// En las pruebas: si el motor corre en una tablet Android.
  @visibleForTesting
  static bool? enAndroidParaLaPrueba;

  /// Si este equipo baja el precio de lista de la barra (`barra_costos`, v84): **no en
  /// una tablet Android** (la cajera, la encargada o el repositor); sí en la PC del jefe.
  /// En la web el jefe lo lee directo de la nube.
  static bool get bajaLoDelJefe => !(enAndroidParaLaPrueba ?? (!kIsWeb && Platform.isAndroid));

  /// Baja ya las [tablasDeLaBarra], para preparar la tablet en la oficina. Devuelve
  /// si bajaron todas. Igual que [bajarParaLaPuerta]: no espera al ciclo ni cambia el
  /// estado del motor.
  Future<bool> bajarParaLaBarra() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return false;
    try {
      final db = await LocalDatabase.instance;
      final bien = await Future.wait([
        for (final tabla in tablasDeLaBarra) _pullTable(db, tabla, 'updated_at'),
      ]);
      return bien.every((b) => b);
    } catch (e) {
      debugPrint('⚠️ No bajaron las tablas de la barra: $e');
      return false;
    }
  }

  /// Baja ya **solo `barra_cierres`**. Lo pide la tablet de la cajera cada unos
  /// segundos **mientras espera el OK de la encargada, y nada más que entonces**
  /// (`CerrarCajaBarraScreen`): el OK dado desde la web llega con un aviso, y un
  /// aviso se puede perder. Sin esto esperaba la red de seguridad de 5 minutos,
  /// y a los 3 ya se ofrece CERRAR SIN ESPERAR (revisión del 13-nov).
  ///
  /// **Y antes, los retiros y el cambio de la encargada** (`barra_caja_movimientos`,
  /// 27-nov-2026): el OK dado desde el iPhone no puede llegar sin el retiro que se
  /// hizo antes, o la caja cerraría con una diferencia que no es. Si los movimientos
  /// no bajan (la nube sin su tabla), el OK baja igual: una caja no se traba por eso,
  /// y LAS CAJAS avisa si un movimiento llegó después del cierre.
  ///
  /// Son dos consultas chicas, incrementales, y no corren en reposo. Como
  /// [bajarParaLaBarra]: no espera al motor ni cambia su estado.
  Future<bool> bajarCierresDeLaBarra() async {
    if (_connectivity.currentStatus == AppConnectivity.offline) return false;
    try {
      final db = await LocalDatabase.instance;
      try {
        await _pullTable(db, 'barra_caja_movimientos', 'updated_at');
      } catch (e) {
        debugPrint('⚠️ No bajaron los retiros de la barra: $e');
      }
      return await _pullTable(db, 'barra_cierres', 'updated_at');
    } catch (e) {
      debugPrint('⚠️ No bajaron los pasos de cierre de la barra: $e');
      return false;
    }
  }

  /// Filtra payload antes de subir: solo columnas de nube, sin campos solo SQLite.
  ///
  /// Los cuatro campos de mora operativa (`mora_exenta_hasta`,
  /// `mora_exencion_reinicia`, `mora_cobrada_offset`, `mora_fecha_referencia`)
  /// se borraban acá porque no existían en Supabase. Eso hacía que el perdón de
  /// mora se guardara bien en la PC del jefe y nunca llegara a la de operarios:
  /// subía `mora_tracked_ajuste` —la única de las cinco que sí existía— y la
  /// exención, que es la que apaga el calendario, se perdía en silencio.
  /// Ya están en la nube, así que viajan como cualquier otra columna.
  /// **Una fila de la base del equipo, lista para la nube**, con la misma limpieza que el
  /// motor usa al subir lo propio. La usa la central de la barra para subir lo de las
  /// otras cajas (5-dic-2026, `subida_de_lo_de_otros.dart`).
  Map<String, dynamic> filaParaLaNube(String tabla, Map<String, dynamic> fila) => _cleanForRemote(tabla, fila);

  Map<String, dynamic> _cleanForRemote(String table, Map<String, dynamic> row) {
    final copy = Map<String, dynamic>.from(row);
    copy.remove('line_kind');

    final cleaned = _cleanForSqlite(table, copy);

    if (table == 'contratos_alumnos') {
      if (cleaned.containsKey('nombres_acompanantes')) {
        cleaned['nombres_acompanantes'] = ContratoAlumno.acompanantesForRemote(
          cleaned['nombres_acompanantes'],
        );
      }
      if (cleaned.containsKey('contrato_firmado')) {
        final v = cleaned['contrato_firmado'];
        if (v is int) cleaned['contrato_firmado'] = v != 0;
      }
    }

    return cleaned;
  }

  /// Limpia un mapa de datos para que solo contenga columnas de la tabla SQLite.
  Map<String, dynamic> _cleanForSqlite(String table, Map<String, dynamic> row) {
    const tableColumns = {
      'clientes': [
        'id',
        'nombre_completo',
        'telefono',
        'email',
        'is_archived',
        'created_at',
        'updated_at',
      ],
      'eventos': [
        'id',
        'cliente_id',
        'tipo',
        'fecha_evento',
        'cantidad_cuotas',
        'modalidad',
        'estado',
        'pin_operador',
        'observaciones',
        'titulo_festejado',
        'nombre_festejado',
        'encabezado_evento',
        'bonificacion_global_pct',
        'presupuesto_id',
        'created_at',
        'updated_at',
      ],
      'servicios': [
        'id',
        'nombre',
        'categoria',
        'costo_base',
        'margen_ganancia',
        'costo_interno',
        'evento_id',
        'is_archived',
        'updated_at',
      ],
      'eventos_servicios': [
        'id',
        'evento_id',
        'servicio_id',
        'precio_final_acordado',
        'cantidad',
        'grupo',
        'detalle_servicio',
        'combo_orden',
        'es_extra',
        'updated_at',
      ],
      'presupuestos': [
        'id',
        'cliente_id',
        'tipo_evento',
        'lugar',
        'detalle_anclaje',
        'fecha_vencimiento',
        'fecha_evento',
        'estado',
        'instagram',
        'telefono',
        'vendedor_nombre',
        'titulo_festejado',
        'nombre_festejado',
        'encabezado_evento',
        'notificado_vencimiento',
        'created_at',
        'updated_at',
      ],
      'presupuesto_servicios': [
        'id',
        'presupuesto_id',
        'servicio_id',
        'precio_final',
        'cantidad',
        'detalle_servicio',
        'grupo',
        'combo_orden',
        'es_extra',
        'updated_at',
      ],
      'transacciones': [
        'id',
        'evento_id',
        'monto',
        'concepto',
        'fecha_pago',
        'created_by',
        'medio_pago',
        'anulado',
        'motivo_anulacion',
        'fecha_anulacion',
        'updated_at',
      ],
      'egresos': [
        'id',
        'evento_id',
        'monto',
        'proveedor',
        'categoria',
        'fecha',
        'created_by',
        'medio_pago',
        'sesion_caja_id',
        // Si estas dos faltaran acá, el pull las descartaría en silencio: el
        // pago seguiría existiendo pero dejaría de descontar de su cuenta, y
        // uno que salió del bolsillo volvería a restar del negocio.
        'compromiso_id',
        'origen_fondos',
        'updated_at',
      ],
      'compromisos_personal': [
        'id',
        'persona',
        'tipo',
        'concepto',
        'monto_total',
        'fecha_inicio',
        'estado',
        'nota',
        'created_at',
        'updated_at',
      ],
      'contratos_alumnos': [
        'id',
        'evento_id',
        'nombre_alumno',
        'institucion',
        'cantidad_acompanantes',
        'monto_total_pactado',
        'saldo_deudor',
        'cuotas_pagadas',
        'total_cuotas',
        'nombres_acompanantes',
        'dia_vencimiento_mensual',
        'mesa_extra_precio',
        'mesa_extra_cuotas',
        'mesa_extra_cuotas_pagadas',
        'mesa_extra_cantidad',
        'mesas_extra_estado',
        'sillas_extra_cantidad',
        'sillas_extra_cuotas',
        'sillas_extra_precio_total',
        'sillas_extra_cuotas_pagadas',
        'mesa_extra_pagado',
        'sillas_extra_pagado',
        'curso_division',
        'musica_elegida',
        'numero_mesa',
        'telefono',
        'created_at',
        'contrato_firmado',
        'mora_pendiente_tracked',
        'mora_cobrada_offset',
        'mora_fecha_referencia',
        'mora_exenta_hasta',
        'mora_exencion_reinicia',
        'mora_tracked_ajuste',
        'updated_at',
      ],
      'notas_operativas_contrato': [
        'id',
        'contrato_alumno_id',
        'texto',
        'resuelto',
        'created_at',
        'updated_at',
      ],
      'pagos_contrato_alumno': [
        'id',
        'contrato_alumno_id',
        'monto',
        'monto_gross',
        'descuento_porcentaje',
        'concepto',
        'fecha_pago',
        'created_at',
        'medio_pago',
        'anulado',
        'motivo_anulacion',
        'fecha_anulacion',
        'sesion_caja_id',
        'updated_at',
      ],
      'operadores_caja': [
        'id',
        'nombre',
        'pin',
        'activo',
        'created_at',
        'updated_at',
      ],
      'sesiones_caja': [
        'id',
        'operador_id',
        'abierta_at',
        'cerrada_at',
        'cambio_inicial',
        'nota_apertura',
        'etiqueta',
        'arqueo_cierre',
        'nota_cierre',
        'device_id',
        'last_heartbeat',
        'created_at',
        'updated_at',
      ],
      'invitados': [
        'id',
        'evento_id',
        'nombre_completo',
        'dni',
        'numero_mesa',
        'estado_ingreso',
        'intentos_fallidos',
        'updated_at',
        'created_at',
      ],
      'solicitudes_cotizacion': [
        'id',
        'cliente_nombre',
        'cliente_celular',
        'servicios_seleccionados',
        'estado',
        'updated_at',
      ],
      'prestamos_alquiler': [
        'id',
        'cliente_id',
        'fecha_inicio',
        'fecha_fin',
        'aplica_iva',
        'alicuota_iva',
        'subtotal_neto',
        'monto_iva',
        'total',
        'texto_redaccion',
        'texto_disclaimer',
        'visible_listado',
        'created_at',
        'updated_at',
      ],
      'prestamo_alquiler_lineas': [
        'id',
        'prestamo_id',
        'descripcion',
        'cantidad',
        'precio_unitario',
        'linea_total',
        'orden',
        'updated_at',
      ],
      'pagos_prestamo_alquiler': [
        'id',
        'prestamo_id',
        'monto',
        'concepto',
        'fecha_pago',
        'created_at',
        'medio_pago',
        'anulado',
        'motivo_anulacion',
        'fecha_anulacion',
        'updated_at',
      ],
      'calculos_rentabilidad': [
        'id',
        'evento_id',
        'presupuesto_id',
        'precio_venta',
        'honorario_adrian_monto',
        'honorario_adrian_pct',
        'honorario_modo',
        'costos_variables_json',
        'costos_fijos_json',
        'resultado',
        'notas',
        'created_at',
        'created_by',
        'updated_at',
      ],
      'obligaciones_pago': [
        'id',
        'titulo',
        'tipo_obligacion',
        'fecha_vencimiento',
        'monto_estimado',
        'estado',
        'fecha_pago',
        'created_at',
        'updated_at',
      ],
      'caja_fuerte_movimientos': [
        'id',
        'tipo',
        'monto',
        'nota',
        'created_at',
        'updated_at',
      ],
      'cierre_caja_guia_movimientos': [
        'id',
        'fecha',
        'tipo',
        'monto',
        'saldo_antes',
        'saldo_despues',
        'nota',
        'sesion_caja_id',
        'fecha_mov',
        'created_at',
        'updated_at',
      ],
      'cierre_caja_anotaciones': [
        'id',
        'fecha',
        'turno',
        'sesion_caja_id',
        'texto',
        'created_at',
        'updated_at',
      ],
      'rentabilidad_config': [
        'id',
        'alquiler_local',
        'sueldos_admin',
        'servicios_oficina',
        'impuestos_fijos',
        'honorario_adrian_default_monto',
        'honorario_adrian_default_pct',
        'honorario_modo_default',
        'eventos_estimados_mes',
        'updated_at',
        'updated_by',
      ],
      // Las tres de la v72. Todas sus columnas tienen que estar acá: la bajada
      // escribe con INSERT OR REPLACE, y una que falte vuelve a su default en
      // silencio en cada pull (ver el comentario de `egresos`).
      'sillas_reparto': [
        'id',
        'contrato_alumno_id',
        'sillas_principal',
        'sillas_extra',
        'mesas',
        'hecho_por',
        'created_at',
        'updated_at',
      ],
      'mora_congelada': [
        'id',
        'contrato_alumno_id',
        'evento_id',
        'pausas',
        'created_at',
        'updated_at',
      ],
      // La v78: las 13 columnas de `SillaPuerta.toMap()`. Una que falte vuelve a
      // su default en cada pull: una silla quitada volvería a estar vigente.
      // La v85: las 10 columnas de `ComoLoNombran.toMap()`.
      // La v86: las 8 columnas de `LugarVisto.toMap()`.
      'lugares_vistos': [
        'id',
        'evento_id',
        'contrato_alumno_id',
        'mesas',
        'sillas',
        'visto_at',
        'created_at',
        'updated_at',
      ],
      'como_lo_nombran': [
        'id',
        'evento_id',
        'contrato_alumno_id',
        'alumno',
        'alumno_cargado',
        'acompanantes',
        'cambiado_por',
        'cambiado_at',
        'created_at',
        'updated_at',
      ],
      'sillas_puerta': [
        'id',
        'evento_id',
        'contrato_alumno_id',
        'mesa',
        'cantidad',
        'vale',
        'anotado_por',
        'nota',
        'quitada_at',
        'quitada_por',
        'quitada_motivo',
        'created_at',
        'updated_at',
      ],
      'permisos_operador': [
        'id',
        'operador_id',
        'cobros',
        'entradas',
        'barra',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'permisos_operador_cambios': [
        'id',
        'operador_id',
        'permiso',
        'dado',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_productos': [
        'id',
        'nombre',
        'categoria',
        'activo',
        'orden',
        'imagen_url',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_precios': [
        'id',
        'evento_id',
        'producto_id',
        'precio',
        'activo',
        'orden',
        'stock_inicial',
        'aviso_stock',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_cajas': [
        'id',
        'evento_id',
        'operador_id',
        'operador_nombre',
        'numero_caja',
        'sede',
        'cambio_inicial',
        'abierta_at',
        'cerrada_at',
        'efectivo_contado',
        'diferencia',
        'nota_cierre',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_ventas': [
        'id',
        'caja_barra_id',
        'evento_id',
        'numero',
        'renglones',
        'total',
        'medio',
        'efectivo',
        'transferencia',
        'recibe',
        'vuelto',
        'recargo',
        'recargo_pct',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_anulaciones': [
        'id',
        'venta_id',
        'caja_barra_id',
        'evento_id',
        'motivo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v78: las 13 columnas de `ValeBarra.toMap()`.
      'barra_vales': [
        'id',
        'venta_id',
        'caja_barra_id',
        'evento_id',
        'numero_vale',
        'bebidas',
        'por_separado',
        'copia_numero',
        'motivo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v79: las 11 columnas de `PasoDelCierre.toMap()`.
      'barra_cierres': [
        'id',
        'caja_barra_id',
        'evento_id',
        'tipo',
        'pedido_id',
        'efectivo_contado',
        'nota',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v83, el stock por barra: exactamente las del `toMap()` de
      // `StockEnLaBarra` y `MovimientoDeStock`, y las del SQL
      // (`test/sync_tablas_v83_test.dart` las compara).
      'barra_stock_barras': [
        'id',
        'evento_id',
        'producto_id',
        'barra',
        'arranque',
        'aviso',
        'activo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v84: exactamente las del `toMap()` de `CostoBarra`, `RecetaBarra` y
      // `MovimientoDeCaja`, y las del SQL (`test/sync_tablas_v84_test.dart`).
      'barra_costos': [
        'id',
        'evento_id',
        'producto_id',
        'precio_lista',
        'contenido_cc',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_recetas': [
        'id',
        'evento_id',
        'producto_id',
        'ingrediente_id',
        'cantidad',
        'unidad',
        'activo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_caja_movimientos': [
        'id',
        'evento_id',
        'caja_barra_id',
        'tipo',
        'monto',
        'motivo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v90: exactamente las del `toMap()` de `StockDelDia`, `ProveedorBarra`,
      // `ProveedorDeProducto` y `PagoAProveedor`, y las del SQL
      // (`test/sync_tablas_v90_test.dart` las compara).
      'barra_stock_del_dia': [
        'id',
        'dia',
        'producto_id',
        'dividido',
        'total',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_proveedores': [
        'id',
        'nombre',
        'marcas',
        'notas',
        'activo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_proveedor_de_producto': [
        'id',
        'producto_id',
        'proveedor_id',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_pagos_proveedor': [
        'id',
        'tipo',
        'numero',
        'proveedor_id',
        'proveedor_nombre',
        'fecha',
        'medio',
        'referencia',
        'total',
        'egreso_id',
        'renglones',
        'anula_a',
        'motivo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'barra_stock_movimientos': [
        'id',
        'evento_id',
        'producto_id',
        'tipo',
        'cantidad',
        'desde',
        'hacia',
        'contadas',
        'ajuste',
        'motivo',
        'nota',
        'conocido',
        'avisos_previos',
        'responde_a',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v80, la venta de entradas: exactamente las del `toMap()` de cada modelo
      // y las del SQL (`test/sync_tablas_v80_test.dart` las compara).
      'entradas_config': [
        'id',
        'evento_id',
        'valor_entrada',
        'precio_anticipada',
        'anticipada_hasta',
        'descuento_lugares_pct',
        'recargo_pct',
        'descuento_a_mano',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'entradas_cajas': [
        'id',
        'evento_id',
        'operador_id',
        'operador_nombre',
        'cambio_inicial',
        'abierta_at',
        'cerrada_at',
        'efectivo_contado',
        'diferencia',
        'nota_cierre',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'entradas_ventas': [
        'id',
        'caja_entradas_id',
        'evento_id',
        'numero',
        'contrato_alumno_id',
        'comprador_nombre',
        'comprador_dni',
        'renglones',
        'cantidad',
        'total',
        'descuento',
        'medio',
        'efectivo',
        'transferencia',
        'recibe',
        'vuelto',
        'recargo',
        'recargo_pct',
        'numeros',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'entradas_anulaciones': [
        'id',
        'venta_id',
        'caja_entradas_id',
        'evento_id',
        'motivo',
        'devueltas',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'entradas_verificaciones': [
        'id',
        'venta_id',
        'evento_id',
        'verificado',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v87: las 9 columnas de `CorreccionEntradas.toMap()`.
      'entradas_correcciones': [
        'id',
        'venta_id',
        'evento_id',
        'renglones',
        'motivo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v78: las 7 columnas de `RecargoBarra.toMap()`.
      'barra_recargos': [
        'id',
        'evento_id',
        'recargo_pct',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v81, la entrega en dos partes: exactamente las de
      // `EntregaEntradas.toMap()` y las del SQL (`test/sync_tablas_v81_test.dart`
      // las compara).
      'entradas_entregas': [
        'id',
        'contrato_alumno_id',
        'evento_id',
        'parte',
        'accion',
        'cantidad',
        'tramos',
        'menores_10',
        'parentesco',
        'retiro_nombre',
        'otra_persona_motivo',
        'autorizacion_firmada',
        'escribio_en_planilla',
        'motivo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v82, las entradas para rendir: exactamente las de
      // `MovimientoParaRendir.toMap()` y las del SQL
      // (`test/sync_tablas_v82_test.dart` las compara). Una que faltara acá
      // no subiría ni bajaría, y el renglón diría otra cosa en cada equipo.
      'entradas_para_rendir': [
        'id',
        'evento_id',
        'bloque_id',
        'que',
        'persona_nombre',
        'persona_contacto',
        'contrato_alumno_id',
        'cantidad',
        'numeros',
        'precio',
        'nombre_precio',
        'con_pulseras',
        'venta_id',
        'caja_entradas_id',
        'anula_id',
        'motivo',
        'nota',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v88, la entrega por excepción: exactamente las de
      // `ExcepcionDeEntrega.toMap()` y las del SQL
      // (`test/sync_tablas_v88_test.dart` las compara).
      'entregas_por_excepcion': [
        'id',
        'contrato_alumno_id',
        'evento_id',
        'accion',
        'entrega_id',
        'parte',
        'deuda_centavos',
        'autorizo',
        'observacion',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      // La v89, las devoluciones: exactamente las de `Devolucion.toMap()` y
      // las del SQL (`test/sync_tablas_v89_test.dart` las compara).
      'devoluciones': [
        'id',
        'acto',
        'evento_id',
        'contrato_alumno_id',
        'que',
        'mesa',
        'cantidad',
        'monto',
        'monto_gross',
        'medio_pago',
        'sesion_caja_id',
        'pago_id',
        'renglon_id',
        'fecha_cobro',
        'motivo',
        'hecho_por',
        'device_id',
        'created_at',
        'updated_at',
      ],
      'entradas_retiro': [
        'id',
        'contrato_alumno_id',
        'estado',
        'vip',
        'generales',
        'tramos',
        'menores_10',
        'parentesco',
        'retiro_nombre',
        'otra_persona_motivo',
        'autorizacion_firmada',
        'escribio_en_planilla',
        'entregado_por',
        'entregado_at',
        'anulado_por',
        'anulado_at',
        'anulado_motivo',
        'created_at',
        'updated_at',
      ],
      'sorteos_mesas': [
        'id',
        'evento_id',
        'tipo',
        'resultado',
        'alumnos',
        'hecho_por',
        'created_at',
        'updated_at',
      ],
      // v73. Todas las columnas, por la misma razón que las de la v72.
      'planos_evento': [
        'id',
        'evento_id',
        'armado',
        'armado_json',
        'estilo',
        'modo_sorteo',
        'config',
        'hecho_por',
        'created_at',
        'updated_at',
      ],
      'mesas_movimientos': [
        'id',
        'evento_id',
        'tipo',
        'antes',
        'despues',
        'motivo',
        'deshace_id',
        'avisos',
        'hecho_por',
        'created_at',
        'updated_at',
      ],
      // v74. Todas las columnas, por la misma razón que las de la v72.
      'predios': [
        'id',
        'nombre',
        'armado_json',
        'medidas',
        'borrado_at',
        'hecho_por',
        'created_at',
        'updated_at',
      ],
    };

    final validCols = tableColumns[table];
    if (validCols == null) return row;

    final clean = <String, dynamic>{};
    for (final col in validCols) {
      if (row.containsKey(col)) {
        clean[col] = valorParaSqlite(row[col]);
      }
    }

    if (table == 'contratos_alumnos' &&
        row.containsKey('cantidad_acompañantes')) {
      clean['cantidad_acompanantes'] = row['cantidad_acompañantes'];
    }
    if (table == 'contratos_alumnos' &&
        row.containsKey('nombres_acompañantes')) {
      final val = row['nombres_acompañantes'];
      clean['nombres_acompanantes'] = val is List
          ? jsonEncode(val)
          : (val ?? '[]');
    }

    return clean;
  }

  /// Las tablas en las que se revisa qué se borró en otra PC: **todas las que
  /// se pueden borrar a mano**.
  ///
  /// Hasta la 6.1.0 eran solo las seis primeras, con la idea de que "las hijas
  /// caen por cascada". Eso vale cuando se borra el padre, no cuando se borra
  /// una hija suelta con el padre vivo. Un pago se borra solo, con su alumno
  /// vivo, y entonces no lo alcanzaba nada: el 19-oct-2026 el jefe borró un
  /// pago de $60.000 de ARAUCARIA, VALERIA, la PC del operario se lo
  /// quedó y, al cobrarle, contó los dos pagos y le pisó el saldo a la nube
  /// ($176.100 en vez de $236.100). Lo mismo dejaba renglones de presupuesto
  /// borrados en la otra PC, que se veía más caro.
  ///
  /// Van primero los padres: si se fue uno, sus hijas se van con él y quedan
  /// anotadas con su nombre.
  static const List<String> _tablasAReconciliar = [
    'clientes',
    'eventos',
    'presupuestos',
    'contratos_alumnos',
    'prestamos_alquiler',
    'servicios',
    'pagos_contrato_alumno',
    'presupuesto_servicios',
    'eventos_servicios',
    'egresos',
    'transacciones',
    'notas_operativas_contrato',
    'obligaciones_pago',
    'compromisos_personal',
    'cierre_caja_anotaciones',
    'solicitudes_cotizacion',
    'prestamo_alquiler_lineas',
    'pagos_prestamo_alquiler',
    'operadores_caja',
    'sesiones_caja',
  ];

  /// Las tablas que se bajan y **no** se revisan, con el motivo. Una tabla
  /// nueva que se baje tiene que entrar en una lista o en la otra:
  /// `test/borrados_de_otra_pc_test.dart` falla si no.
  static const Map<String, String> _tablasSinRevisarBorrados = {
    'invitados':
        'la lista de la puerta tiene su propio camino: el tótem por Realtime, '
            'el salón la arma o la vacía (PuertaAlDia)',
    'calculos_rentabilidad': 'no se borra a mano',
    'caja_fuerte_movimientos': 'no se borra a mano',
    'rentabilidad_config': 'no se borra a mano',
    'cierre_caja_guia_movimientos': 'no se borra a mano',
    'sillas_reparto': 'una fila por alumno, con id fijo: no se borra a mano',
    'entradas_retiro': 'una fila por alumno, con id fijo: no se borra a mano',
    'sorteos_mesas': 'solo se agregan renglones: deshacer es otro renglón',
    'mesas_movimientos': 'solo se agregan renglones',
    'planos_evento': 'una fila por fiesta, con id fijo: no se borra a mano',
    'predios': 'borrar le pone borrado_at: la fila no se saca',
    'mora_congelada':
        'una fila por alumno, con id fijo: descongelar la actualiza, no se borra',
    'permisos_operador':
        'una fila por operador, con id fijo: sacar un permiso la actualiza, no se borra',
    'permisos_operador_cambios': 'solo se agregan renglones',
    'barra_productos': 'dar de baja le pone activo en 0: la fila no se saca',
    'barra_precios':
        'una fila por producto y fiesta, con id fijo: sacarlo de la lista le pone activo en 0',
    'barra_cajas': 'cerrarla la actualiza: una caja no se borra',
    'barra_ventas': 'una venta nunca se edita ni se borra: anularla es otra fila',
    'barra_anulaciones': 'solo se agregan filas, una por venta, con id fijo',
    'sillas_puerta':
        'solo se agregan filas: quitar una silla le pone quitada_at, la fila no se saca',
    'como_lo_nombran':
        'una fila por alumno con id fijo: volver a como estaba la reescribe vacía, no se borra',
    'barra_vales': 'solo se agregan filas: cada papel que salió, y cada copia, es otra',
    'barra_recargos':
        'una fila por fiesta, con id fijo: cambiar el recargo la actualiza, no se borra',
    'barra_cierres':
        'solo se agregan filas: el pedido de cierre de la cajera y cada respuesta son otra',
    'barra_stock_barras':
        'una fila por fiesta, producto y barra con id fijo: sacarla le pone activo en 0, no se borra',
    'barra_stock_movimientos':
        'solo se agregan filas: corregir es otro movimiento',
    'barra_costos':
        'una fila por fiesta y producto con id fijo: cambiar la lista la actualiza, no se borra',
    'barra_recetas':
        'una fila por fiesta, trago e ingrediente con id fijo: sacarlo le pone activo en 0, no se borra',
    'barra_caja_movimientos':
        'solo se agregan filas: corregir un retiro o un cambio es otro movimiento',
    'barra_stock_del_dia':
        'una fila por día y producto con id fijo: volver a compartir le pone dividido en 0, no se borra',
    'barra_proveedores': 'darlo de baja le pone activo en 0: la fila no se saca',
    'barra_proveedor_de_producto':
        'una fila por producto con id fijo: volver a "por la marca" le saca el proveedor, no se borra',
    'barra_pagos_proveedor': 'solo se agregan filas: anular un pago es otra fila',
    'lugares_vistos':
        'solo se agregan filas: lo que tuvo cargada una familia cuando se le bajó algo',

    'entradas_config':
        'una fila por fiesta con id fijo: cambiar el precio la actualiza, no se borra',
    'entradas_cajas': 'una caja se cierra, no se borra',
    'entradas_ventas':
        'una venta nunca se edita ni se borra: anularla es otra fila',
    'entradas_anulaciones': 'solo se agregan filas',
    'entradas_correcciones':
        'solo se agregan filas: corregir de nuevo los números de una venta es otra fila',
    'entradas_verificaciones':
        'una fila por venta con id fijo: destildar la actualiza, no se borra',
    'entradas_entregas':
        'solo se agregan renglones: anular una parte es otro renglón',
    'entradas_para_rendir': 'solo se agregan renglones; anular es otro renglón',
    'entregas_por_excepcion':
        'solo se agregan filas: la autorización del jefe y quién cobró después',
    'devoluciones':
        'solo se agregan filas: cada pedazo de lo devuelto, con su motivo; nunca se borra',
  };

  /// Para los tests: las tablas que se revisan.
  @visibleForTesting
  static List<String> get tablasQueSeRevisan => _tablasAReconciliar;

  /// Para los tests: las que no, con su motivo.
  @visibleForTesting
  static Map<String, String> get tablasSinRevisarBorrados =>
      _tablasSinRevisarBorrados;

  /// Para los tests: todas las que se bajan.
  @visibleForTesting
  static Set<String> get tablasQueSeBajan => _incrementalColumns.keys.toSet();

  /// Para los tests: las del cobro (la red de 5 min) y las de carga (la de 30).
  @visibleForTesting
  static List<String> get tablasDelCobro => _tablasDelCobro;
  @visibleForTesting
  static List<String> get tablasDeCarga => _tablasDeCarga;

  /// Para los tests: las que se cuentan para ver si algo se borró.
  @visibleForTesting
  static List<String> get tablasQueSeCuentan => _tablasQueSeCuentan;

  /// Para los tests: la revisión de cada 10 minutos.
  @visibleForTesting
  Future<void> revisarLoBorradoEnOtraPc() => _reconcileDeletes();

  /// Para los tests: la cuenta de la red de 5 minutos.
  @visibleForTesting
  Future<void> contarParaVerBorrados() async =>
      _contarParaVerBorrados(await LocalDatabase.instance);

  /// Para los tests: un pulso que llega de otra PC.
  @visibleForTesting
  void recibirPulso(Map<String, dynamic> mensaje) => _alRecibirPulso(mensaje);

  /// Trae **todos** los ids de una tabla de la nube, o `null` si no pudo.
  ///
  /// Devolver `null` en vez de una lista incompleta es el punto entero de esta
  /// función. La versión anterior hacía `select('id')` sin paginar: PostgREST
  /// corta en 1000 filas por defecto y devuelve las primeras mil **sin avisar**.
  /// El llamador las tomaba por "todo lo que hay en la nube" y borraba el resto
  /// de la base local. `contratos_alumnos` iba en 643 filas y sube con cada
  /// alumno: era una bomba con fecha.
  ///
  /// Por eso se pagina y además se contrasta contra un `count` exacto. Si los
  /// números no cierran —una fila que entró entre la primera página y la
  /// última, un error de red a mitad de camino—, no hay foto completa y no se
  /// borra nada. La próxima pasada lo intenta de nuevo, diez minutos después.
  Future<Set<String>?> _idsCompletosDeLaNube(String tabla) async {
    const tamanioPagina = 1000;
    try {
      final ids = <String>{};
      var desde = 0;
      while (true) {
        final pagina = await _supabase
            .from(tabla)
            .select('id')
            .range(desde, desde + tamanioPagina - 1);
        final filas = (pagina as List).cast<Map<String, dynamic>>();
        for (final f in filas) {
          final id = (f['id'] as String?)?.trim() ?? '';
          if (id.isNotEmpty) ids.add(id);
        }
        if (filas.length < tamanioPagina) break;
        desde += tamanioPagina;
      }

      // El contraste. `CountOption.exact` cuesta un scan, pero esto corre una
      // vez cada diez minutos sobre seis tablas y es lo único que separa "la
      // nube no tiene esta fila" de "no llegué a leerla".
      final conteo = await _supabase
          .from(tabla)
          .count(CountOption.exact);

      if (ids.length != conteo) {
        debugPrint(
          '  ⏸️ $tabla: traje ${ids.length} ids y la nube dice $conteo — '
          'no es una foto completa, no se borra nada',
        );
        return null;
      }
      return ids;
    } catch (e) {
      debugPrint('  ⏸️ $tabla: no pude leer la nube ($e) — no se borra nada');
      return null;
    }
  }

  /// Propaga a esta PC los borrados que se hicieron en la otra.
  ///
  /// Es la red de seguridad del pulso: cubre a la máquina que estaba **apagada**
  /// cuando alguien borró algo, que es el único caso que un aviso en vivo no
  /// puede alcanzar.
  ///
  /// Cumple la segunda mitad de la regla —comparar contra una foto completa **y
  /// contada**—, y por eso todo el cuidado está en [_idsCompletosDeLaNube]: sin
  /// esa certeza, `filasAPodar` recibe `fotoCompleta: false` y no borra nada.
  Future<void> _reconcileDeletes({
    CaminoDelBorrado camino = CaminoDelBorrado.revision,
  }) async {
    final db = await LocalDatabase.instance;
    _ultimaRevisionDeBorrados = _reloj.ahora();

    debugPrint('🔄 Reconciliación de borrados remotos...');

    for (final table in _tablasAReconciliar) {
      await _revisarBorradosDe(db, table, camino: camino);
    }
  }

  /// La revisión de una tabla: saca de esta PC lo que en la nube ya no está.
  Future<void> _revisarBorradosDe(
    Database db,
    String table, {
    required CaminoDelBorrado camino,
  }) async {
    try {
      // **Primero lo de esta PC y lo que espera subir; recién después la
      // nube.** Al revés —como fue hasta la 6.1.0— un cobro que se carga y
      // sube mientras se leen las páginas de la nube no está en la foto (se
      // leyó antes) ni en la cola (ya salió), y se tomaba por borrado. Así, lo
      // que estaba en la cola al empezar queda protegido aunque suba en el
      // medio, y lo que entra después no está en la lista de esta PC.
      final localRows = await db.query(table, columns: ['id']);
      final localIds = localRows
          .map((r) => (r['id'] as String?) ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();

      // Lo que todavía no subió no está de más: la nube no lo vio nunca.
      final pendingRows = await db.query(
        '_sync_queue',
        columns: ['registro_id'],
        where: "tabla = ?",
        whereArgs: [table],
      );
      final pendingIds = pendingRows
          .map((r) => r['registro_id'] as String)
          .toSet();

      final cloudIds = await _idsCompletosDeLaNube(table);

      // Una nube vacía contra una base local con filas no es un borrado
      // masivo: es una lectura que no funcionó. Ver `fotoDeLaNubeEsCreible`.
      final creible =
          cloudIds != null &&
          fotoDeLaNubeEsCreible(
            enLaNube: cloudIds.length,
            local: localIds.length,
          );
      if (cloudIds != null && !creible) {
        debugPrint(
          '  ⏸️ $table: la nube dice 0 filas y acá hay ${localIds.length} — '
          'eso es sesión o permisos, no un borrado. No se toca nada.',
        );
      }

      // La misma función que usa el podado del pull. Un solo lugar decide qué
      // se borra, y un solo test lo cubre.
      final aBorrar = filasAPodar(
        fotoCompleta: creible,
        idsLocales: localIds,
        idsEnLaNube: cloudIds ?? const {},
        idsPendientes: pendingIds,
      );
      if (aBorrar.isEmpty) return;

      // Por el mismo camino que los borrados del pulso, así se llevan sus
      // hijas: en SQLite local el CASCADE del esquema no borra nada.
      await _aplicarBorrados(db, table, aBorrar, camino: camino);
    } catch (e) {
      debugPrint('  ⚠️ Error reconciliando $table: $e');
    }
  }

  /// Las tablas que se cuentan con la red de 5 minutos (hasta la 6.3.2, cada
  /// 10 s), para enterarse de un borrado aunque el aviso no llegue: lo que se
  /// mueve en el mostrador.
  static const List<String> _tablasQueSeCuentan = [
    'pagos_contrato_alumno',
    'contratos_alumnos',
    'egresos',
  ];

  /// Cuenta en la nube las tablas del mostrador y, si en alguna hay menos que
  /// en esta PC, la revisa en ese momento.
  ///
  /// Es lo que hace que un borrado llegue en 5 minutos como mucho aunque el
  /// aviso se pierda (el aviso que llega con la PC ocupada ya no se pierde: se
  /// reintenta a los 3 s): un `count` por tabla, sin bajar nada. Corre después de
  /// la bajada, cuando esta PC ya tiene todo lo nuevo de la nube: si acá hay
  /// más filas que allá (sin contar lo que espera subir), alguna se borró en
  /// otra PC. Si a la vez entró una fila nueva que todavía no bajó, las cuentas
  /// pueden empatar por un ciclo; el siguiente lo ve.
  Future<void> _contarParaVerBorrados(Database db) async {
    for (final tabla in _tablasQueSeCuentan) {
      try {
        final enLaNube = await _supabase
            .from(tabla)
            .count(CountOption.exact)
            .timeout(_esperaNubeDelAlumno);
        final fila = await db.rawQuery(
          'SELECT COUNT(*) AS n FROM $tabla WHERE id NOT IN '
          '(SELECT registro_id FROM _sync_queue WHERE tabla = ?)',
          [tabla],
        );
        final aca = (fila.first['n'] as num?)?.toInt() ?? 0;
        if (aca > enLaNube) {
          debugPrint(
            '  🔎 $tabla: acá $aca y en la nube $enLaNube — se revisa qué se '
            'borró',
          );
          await _revisarBorradosDe(db, tabla, camino: CaminoDelBorrado.cuenta);
        }
      } catch (e) {
        debugPrint('  ⏸️ $tabla: no pude contar en la nube ($e)');
      }
    }
  }

  /// `true` sólo si el error prueba que el registro YA ESTÁ en la nube. Es la
  /// única razón válida para sacarlo de la cola sin haberlo subido en esta
  /// vuelta. Antes esto también incluía 'not found' y errores de UUID: como el
  /// match es por substring del texto, cualquier error que contuviera esas
  /// palabras hacía desaparecer el registro para siempre. Un payload
  /// malformado no se descarta más: queda en cuarentena para poder verlo.
  Future<void> refreshPendingCount() async {
    _pendingCount = await SyncQueue.pendingCount;
    // Algo que el motor arrancó solo puede terminar después de cerrarlo.
    if (_pendingController.isClosed) return;
    _pendingController.add(_pendingCount);
  }

  void _updateStatus(SyncStatus newStatus) {
    _status = newStatus;
    if (_statusController.isClosed) return;
    _statusController.add(newStatus);
  }

  void dispose() {
    SyncQueue.onChanged = null;
    _timerSubida?.cancel();
    _timerReconciliacion?.cancel();
    _primeraReconciliacion?.cancel();
    _reintentoReconciliacion?.cancel();
    _redDelCobro?.cancel();
    _redDeCarga?.cancel();
    _reintentoRedDelCobro?.cancel();
    _reintentoRedDeCarga?.cancel();
    _reintentoSubida?.cancel();
    _reintentoTrabados?.cancel();
    _reintentoArranque?.cancel();
    _debouncePulso?.cancel();
    _reintentoDelPulso?.cancel();
    _reintentoTrasElCanal?.cancel();
    _cerrado = true;
    _timerAvisoCambios?.cancel();
    unawaited(_canalPulso?.unsubscribe() ?? Future.value());
    _connectivitySub?.cancel();
    _statusController.close();
    _pendingController.close();
    _remoteProbeController.close();
    _cambiosBajadosController.close();
    _aparienciasController.close();
  }
}

/// Lo que sacó una pasada de `_aplicarBorrados`, con su cascada.
class _LoSacado {
  final Map<String, List<Map<String, Object?>>> _filas = {};
  final List<String> renglones = [];
  final Set<String> _contratosConPagosSacados = {};

  void anotar(String tabla, Map<String, Object?> fila, {String? alumno}) {
    (_filas[tabla] ??= []).add(fila);
    renglones.add(renglonDeLoBorrado(tabla, fila, alumno: alumno));
    if (tabla == 'pagos_contrato_alumno') {
      final c = fila['contrato_alumno_id'];
      if (c is String && c.isNotEmpty) _contratosConPagosSacados.add(c);
    }
  }

  bool get estaVacio => _filas.isEmpty;

  int get total => _filas.values.fold(0, (s, l) => s + l.length);

  Iterable<String> get tablas => _filas.keys;

  /// Los alumnos a los que se les sacó un pago y siguen existiendo. Si se fue
  /// el alumno entero, sus pagos se fueron con él y no hay cuenta que rehacer.
  Set<String> get contratosARehacer {
    final sinAlumno = {
      for (final f in _filas['contratos_alumnos'] ?? const [])
        if (f['id'] is String) f['id'] as String,
    };
    return _contratosConPagosSacados.difference(sinAlumno);
  }
}

// ── Providers ────────────────────────────────────────────────────────────────

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final connectivity = ref.watch(connectivityServiceProvider);
  final engine = SyncEngine(connectivity: connectivity);
  engine.start();
  ref.onDispose(() => engine.dispose());
  return engine;
});

final syncStatusProvider = StreamProvider<SyncStatus>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return engine.statusStream;
});

final syncPendingCountProvider = StreamProvider<int>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return engine.pendingStream;
});

final remoteProbeProvider = StreamProvider<RemoteProbeInfo>((ref) {
  final engine = ref.watch(syncEngineProvider);
  return engine.remoteProbeStream;
});
