import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'reloj_del_motor.dart';

/// Estado de conectividad de la app.
enum AppConnectivity {
  /// Conexión a internet + Supabase confirmada
  online,
  /// Sin conexión a internet
  offline,
  /// Internet disponible pero Supabase no responde (cold start, caída)
  cloudUnavailable,
}

/// Servicio de monitoreo de conectividad con verificación real a Supabase.
///
/// **El estado lo decide siempre una prueba chica de la nube** ([_pingSupabase]), nunca
/// un error suelto (6-dic-2026): una fila que tarda no puede hacer creer que no hay
/// internet. El motor avisa cómo le fue ([laNubeContesto], [verificarLaNube]); y en
/// "la nube no contesta" **vuelve a probar sola cada [cadaCuantoReprueba]**, así la
/// app se entera sola de que volvió (hasta acá se quedaba en ese estado hasta que
/// Windows o Android avisaran un cambio de wifi, y con el wifi compartido de un
/// celular el wifi no cambia: cambian los datos). Ese reloj existe solo en ese estado:
/// con la nube bien, en reposo, no le pide nada a la nube.
class ConnectivityService {
  ConnectivityService({
    Future<bool> Function()? ping,
    RelojDelMotor reloj = const RelojDelMotor.real(),
    this.cadaCuantoReprueba = const Duration(seconds: 30),
    this.topeDelPing = const Duration(seconds: 10),
    bool? repruebaSola,
  })  : _pingDado = ping,
        _reloj = reloj,
        _repruebaSola = repruebaSola ?? !kIsWeb;

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _sub;

  final _controller = StreamController<AppConnectivity>.broadcast();

  final Future<bool> Function()? _pingDado;
  final RelojDelMotor _reloj;

  /// Cada cuánto se vuelve a probar sola mientras la nube no contesta.
  final Duration cadaCuantoReprueba;

  /// Cuánto se espera la prueba: sin tope, una nube colgada la dejaba esperando.
  final Duration topeDelPing;

  /// En la web no vuelve a probar sola (cada pestaña sería un pedido cada 30 s).
  final bool _repruebaSola;

  AppConnectivity _currentStatus = AppConnectivity.online;
  AppConnectivity get currentStatus => _currentStatus;

  Stream<AppConnectivity> get stream => _controller.stream;

  /// Nada corre antes de [startMonitoring] ni después de [dispose]: hay dobles de
  /// prueba que heredan de esta clase y nunca la arrancan.
  bool _monitoreando = false;
  bool _cerrado = false;

  /// La prueba en curso: los pedidos seguidos esperan esa, no arman otra.
  Future<bool>? _probando;

  /// Cambia cada vez que se va la red: una prueba que salió antes no pisa ese "sin red".
  var _vuelta = 0;

  Timer? _reprueba;

  /// Inicia el monitoreo de red.
  void startMonitoring() {
    if (_monitoreando || _cerrado) return;
    _monitoreando = true;
    _sub = _connectivity.onConnectivityChanged.listen((results) async {
      final hasNetwork = results.any((r) => r != ConnectivityResult.none);

      if (!hasNetwork) {
        _vuelta++;
        _updateStatus(AppConnectivity.offline);
        return;
      }

      // Tenemos red — verificar que Supabase responda
      await _probar();
    });

    // Check inicial
    _checkNow();
  }

  /// Arranca sin mirar el wifi del sistema (las pruebas no lo tienen).
  @visibleForTesting
  void arrancarParaLaPrueba() {
    if (_cerrado) return;
    _monitoreando = true;
  }

  Future<void> _checkNow() async {
    final results = await _connectivity.checkConnectivity();
    final hasNetwork = results.any((r) => r != ConnectivityResult.none);

    if (!hasNetwork) {
      _vuelta++;
      _updateStatus(AppConnectivity.offline);
      return;
    }

    await _probar();
  }

  /// **La nube contestó** (una subida o una bajada salió bien): si se la creía caída,
  /// hay nube. Nunca baja el estado: eso lo decide [verificarLaNube].
  void laNubeContesto() {
    if (!_monitoreando || _cerrado) return;
    if (_currentStatus == AppConnectivity.cloudUnavailable) {
      _updateStatus(AppConnectivity.online);
    }
  }

  /// **Algo no contestó**: una sola prueba decide si la nube está (los pedidos
  /// seguidos esperan la misma). Sin red no hace nada.
  Future<void> verificarLaNube() async {
    if (!_monitoreando || _cerrado) return;
    if (_currentStatus == AppConnectivity.offline) return;
    await _probar();
  }

  Future<bool> _probar() {
    final enCurso = _probando;
    if (enCurso != null) return enCurso;
    final prueba = _unaPrueba();
    _probando = prueba;
    return prueba.whenComplete(() => _probando = null);
  }

  Future<bool> _unaPrueba() async {
    final vuelta = _vuelta;
    var ok = false;
    try {
      ok = await (_pingDado ?? _pingSupabase)().timeout(topeDelPing, onTimeout: () => false);
    } catch (e) {
      debugPrint('⚡ La prueba de la nube falló: $e');
      ok = false;
    }
    // Mientras probaba se fue la red: lo nuevo manda.
    if (_cerrado || vuelta != _vuelta) return ok;
    _updateStatus(ok ? AppConnectivity.online : AppConnectivity.cloudUnavailable);
    return ok;
  }

  /// Ping ligero a Supabase para verificar disponibilidad real.
  /// Sirve también como wake-up para contenedores en cold start.
  Future<bool> _pingSupabase() async {
    try {
      await Supabase.instance.client
          .from('servicios')
          .select('id')
          .limit(1);
      return true;
    } catch (e) {
      debugPrint('⚡ Supabase ping fallido: $e');
      return false;
    }
  }

  /// Ping público para wake-up explícito antes de sincronizar.
  Future<bool> wakeUpCloud() async {
    debugPrint('🔔 Wake-up ping a Supabase...');
    return _pingSupabase();
  }

  void _updateStatus(AppConnectivity newStatus) {
    if (_cerrado) return;
    if (_currentStatus != newStatus) {
      _currentStatus = newStatus;
      _controller.add(newStatus);
      debugPrint('🌐 Connectivity: ${newStatus.name}');
    }
    _armarReprueba();
  }

  /// En "la nube no contesta", una prueba dentro de [cadaCuantoReprueba]; en cualquier
  /// otro estado, ninguna. Se arma de nuevo después de cada prueba.
  void _armarReprueba() {
    final toca = _monitoreando &&
        !_cerrado &&
        _repruebaSola &&
        _currentStatus == AppConnectivity.cloudUnavailable;
    if (!toca) {
      _reprueba?.cancel();
      _reprueba = null;
      return;
    }
    if (_reprueba?.isActive == true) return;
    _reprueba = _reloj.programar(cadaCuantoReprueba, () {
      _reprueba = null;
      unawaited(_probar());
    });
  }

  /// Si hay una prueba sola programada (para las pruebas).
  @visibleForTesting
  bool get repruebaArmada => _reprueba?.isActive == true;

  void dispose() {
    _cerrado = true;
    _reprueba?.cancel();
    _reprueba = null;
    _sub?.cancel();
    _controller.close();
  }
}

// ── Providers ────────────────────────────────────────────────────────────────

/// Servicio singleton de conectividad.
final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = ConnectivityService();
  service.startMonitoring();
  ref.onDispose(() => service.dispose());
  return service;
});

/// Stream reactivo del estado de conectividad.
final connectivityStreamProvider = StreamProvider<AppConnectivity>((ref) {
  final service = ref.watch(connectivityServiceProvider);
  return service.stream;
});

/// Estado actual de conectividad (snapshot).
final connectivityStatusProvider = Provider<AppConnectivity>((ref) {
  final asyncConn = ref.watch(connectivityStreamProvider);
  return asyncConn.when(
    data: (status) => status,
    loading: () => AppConnectivity.online,
    error: (_, _) => AppConnectivity.offline,
  );
});
