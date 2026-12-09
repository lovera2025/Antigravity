import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:window_manager/window_manager.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'dart:async' show unawaited;
import 'dart:io' show Platform;
import 'dart:convert';

import 'core/services/instalacion_id.dart';
import 'core/services/kiosk_launcher.dart';
import 'core/services/sync_engine.dart' show syncEngineProvider;
import 'features/barra/central/subida_de_lo_de_otros_de_la_app.dart';
import 'features/barra/central/comprobacion_con_la_nube_de_la_app.dart';
import 'features/barra/providers/barra_providers.dart'
    show bajarAntesDelArranqueProvider, bajarAntesDelArranqueDeLaApp, bajarParaPagarProvider, bajarParaPagarDeLaApp;
import 'features/totem/services/totem_sigue_los_nombres.dart';
import 'features/recepcion/repositories/como_lo_nombran_repository.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/sesion_sin_internet.dart';
import 'features/caja_sesiones/providers/app_role_provider.dart';
import 'features/caja_sesiones/widgets/role_gate_screen.dart';
import 'features/barra/widgets/barra_home_screen.dart';
import 'features/entradas/entradas_home_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/splash/splash_screen.dart';
import 'features/cotizacion/public_selection_screen.dart';
import 'features/recepcion/lista_invitados_screen.dart';
import 'features/delegado/pagina/delegado_app.dart';
import 'features/recepcion/repositories/invitados_repository.dart';
import 'features/totem/totem_display.dart';
import 'features/totem/providers/clave_totem_provider.dart';
import 'features/totem/providers/tiempos_a_mano_provider.dart';
import 'features/totem/services/lista_de_la_pc.dart';
import 'core/services/preferencias_de_la_ventana.dart';
import 'features/totem/services/puente_ficha.dart';
import 'features/eventos/repositories/contratos_repository.dart';
import 'features/eventos/repositories/eventos_repository.dart';
import 'features/eventos/repositories/mora_congelada_repository.dart';
import 'features/eventos/repositories/sillas_reparto_repository.dart';
import 'features/plano/repositories/planos_evento_repository.dart';
import 'features/recepcion/providers/recepcion_provider.dart'
    show leerAlumnosDeLaPuerta;
import 'features/recepcion/services/reservados_de_la_puerta.dart'
    show reservadosDeLaPuerta;
import 'features/asesor/asesor_home_screen.dart';
import 'features/tele/giro_de_la_tele.dart';
import 'features/tele/modo_tele.dart';
import 'features/tele/pantalla_tele.dart';
import 'features/tele/puntero_de_la_tele.dart';
import 'features/common/providers/user_role_provider.dart';
import 'features/common/widgets/operational_sync_coordinator.dart';
import 'services/supabase_service.dart';
import 'core/database/backup_service.dart';
import 'core/database/local_database.dart';

// URL base donde está deployada la app web (usada para generar QR de check-in)
const kWebBaseUrl = 'https://arguello-events.vercel.app';

// Supabase credentials
const supabaseUrl = 'https://bucnrydgojyzntgesxqb.supabase.co';
const supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImJ1Y25yeWRnb2p5em50Z2VzeHFiIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzMyNzI1MTQsImV4cCI6MjA4ODg0ODUxNH0.iW08JEDYM7s2SOVIKqHYK05Td-t6GdBNvEdnec5gJQA';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── DETECCIÓN DE MULTI-VENTANA (Desktop) ───────────────────────────────
  if (!kIsWeb && args.isNotEmpty && args.firstOrNull == 'multi_window') {
    final windowId = int.parse(args[1]);
    final String argumentJson = args.length > 2 ? args[2] : '{}';
    final Map<String, dynamic> arguments = jsonDecode(argumentJson);

    // No inicializamos el singleton global de Supabase en la ventana secundaria
    // para evitar el crash del plugin 'app_links' (MissingPluginException).
    // En su lugar, creamos un cliente independiente.
    final standaloneClient = SupabaseClient(supabaseUrl, supabaseAnonKey);

    // Not using windowManager in the secondary window because it crashes on Windows
    // (MissingPluginException) due to lack of multi-window support in window_manager plugin.
    DesktopMultiWindow.setMethodHandler((call, fromWindowId) async {
      return null;
    });

    // Esta ventana no escribe el archivo de preferencias: lo pisaría entero con
    // su copia, que es la del momento en que se abrió, y se llevaría puesta la
    // sesión de la principal. Lo que guarda, se lo pide a la principal.
    PreferenciasDeLaVentana.usarElPuente(
      PuenteFichaTotem.guardarPreferencia,
      leer: PuenteFichaTotem.leerPreferencia,
    );

    runApp(
      ProviderScope(
        overrides: [
          // Podemos sobreescribir el provider si TotemWindowApp lo usa
          supabaseProvider.overrideWithValue(standaloneClient),
        ],
        child: TotemWindowApp(
          windowId: windowId,
          arguments: arguments,
          client: standaloneClient,
        ),
      ),
    );
    return;
  }

  // Activar Path URL Strategy (elimina el # de la URL en web)
  if (kIsWeb) {
    usePathUrlStrategy();
  }

  // DETECCIÓN DE RUTA PÚBLICA (Catálogo QR)
  // Usamos el toString() completo para no depender de cómo procesa Flutter el path/fragment inicialmente
  final String currentUrl = kIsWeb ? Uri.base.toString() : "";
  final bool isCatalog = kIsWeb && currentUrl.contains('cotizar');
  final bool isBuscar = kIsWeb && currentUrl.contains('buscar');
  final bool isLista = kIsWeb && currentUrl.contains('lista');
  final bool isTotem = kIsWeb && currentUrl.contains('totem');
  // El link del delegado (6.8.0). Su clave es hexadecimal: no puede traer
  // ninguna de las palabras de arriba, y ninguna otra ruta dice "delegado".
  final bool isDelegado = kIsWeb && currentUrl.contains('delegado');

  // Initialize Supabase para AMBAS ramas (evita crashes)
  try {
    await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  } catch (e) {
    debugPrint('Error init Supabase: $e');
  }

  // Quién es esta PC. Antes se resolvía perezosamente y solo al abrir caja, así
  // que en una máquina usada nada más que como jefe podía no existir nunca — y
  // el pulso de sincronización lo necesita desde el arranque para no reaccionar
  // a sus propios avisos. Si falla, la app sigue: el pulso baja de más.
  try {
    await InstalacionId.inicializar();
  } catch (e) {
    debugPrint('Error init id de instalación: $e');
  }

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    await windowManager.ensureInitialized();
    WindowOptions windowOptions = const WindowOptions(
      size: Size(1280, 720),
      minimumSize: Size(1024, 700),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
      title: 'Junior Eventos',
    );
    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  if (isDelegado) {
    runApp(
      ProviderScope(
        child: DelegadoApp(clave: Uri.base.queryParameters['clave'] ?? ''),
      ),
    );
  } else if (isCatalog) {
    debugPrint('V4 >>> LANZANDO SECTOR PÚBLICO: URL=$currentUrl');
    runApp(const ProviderScope(child: CatalogApp()));
  } else if (isTotem) {
    final eventoId = Uri.base.queryParameters['evento'] ?? '';
    debugPrint('V4 >>> LANZANDO TÓTEM WEB: eventoId=$eventoId');
    runApp(ProviderScope(child: TotemWebApp(eventoId: eventoId)));
  } else if (isLista) {
    final eventoId = Uri.base.queryParameters['evento'] ?? '';
    debugPrint('V4 >>> LANZANDO LISTA PÚBLICA: eventoId=$eventoId');
    runApp(ProviderScope(child: ListaApp(eventoId: eventoId)));
  } else if (isBuscar) {
    final eventoId = Uri.base.queryParameters['evento'] ?? '';
    debugPrint('V4 >>> LANZANDO BUSCAR CHECK-IN: eventoId=$eventoId');
    runApp(ProviderScope(child: BuscarApp(eventoId: eventoId)));
  } else {
    // ── Desktop Admin: Inicializar SQLite local ────────────────────────────
    if (!kIsWeb) {
      try {
        // Inicializar DB
        final db = await LocalDatabase.instance;
        debugPrint('✅ SQLite local inicializado correctamente');
        // La mora congelada, antes de que se dibuje la primera pantalla: la
        // cuenta de la mora la lee de memoria (6.2.1).
        await MoraCongeladaRepository.cargarRegistroEn(db);
        // Copia semanal. No se espera (que no demore el arranque) y arranca
        // con retraso: al abrir, el sync está escribiendo y VACUUM no corre
        // dentro de una transacción ajena.
        unawaited(
          Future<void>.delayed(
            const Duration(seconds: 45),
            BackupService.ejecutarSiCorresponde,
          ),
        );
      } catch (e) {
        debugPrint(
          '⚠️ Error al inicializar SQLite: $e (continuando sin cache local)',
        );
      }
      // La tele es el tótem (24-nov-2026): una tele en modo tele abre derecho
      // en el tótem, sin PIN.
      if (Platform.isAndroid) {
        await ModoTeleGuardado.cargar();
        // Y girada como quedó (la tele colgada parada, 25-nov-2026).
        await GiroGuardado.cargar();
      }
    }
    debugPrint('V4 >>> LANZANDO SECTOR PRIVADO: Junior Eventos App');
    runApp(ProviderScope(
      overrides: [
        // La central de la barra sube lo de todas las cajas (5-dic-2026). Solo en la app:
        // sin esto (las pruebas, las ventanas de prueba) no le pide nada a la nube.
        subidorDeLoDeOtrosProvider.overrideWith(subidorDeLaApp),
        // La comprobación final con la nube de lo de las cajas de este equipo (6-dic-2026).
        // Solo en la app, por lo mismo.
        comprobacionConLaNubeProvider.overrideWith(comprobacionDeLaApp),
        // Antes de que BARRA arme sola una fiesta, baja lo de la nube (8-dic-2026, subir sin
        // pisar). Solo en la app, por lo mismo.
        bajarAntesDelArranqueProvider.overrideWith(bajarAntesDelArranqueDeLaApp),
        // Antes de pagarle a un proveedor, baja lo vendido y lo pagado (8-dic-2026).
        bajarParaPagarProvider.overrideWith(bajarParaPagarDeLaApp),
      ],
      child: const JuniorEventsApp(),
    ));
  }
}

/// App específica para el Catálogo Público.
/// Al ser independiente, NO tiene SplashScreen ni AuthWrapper.
class CatalogApp extends ConsumerWidget {
  const CatalogApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Catálogo Junior Eventos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'AR')],
      locale: const Locale('es', 'AR'),
      home: const PublicSelectionScreen(),
    );
  }
}

/// App pública para el tótem en pantalla externa (web, inmersivo).
class TotemWebApp extends ConsumerWidget {
  final String eventoId;
  const TotemWebApp({required this.eventoId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Tótem — Argüello Events',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'AR')],
      locale: const Locale('es', 'AR'),
      home: TotemDisplay(
        eventoId: eventoId,
        showExitButton: true,
        svc: SupabaseService(),
      ),
    );
  }
}

/// `?buscar`: el self check-in por DNI. Desde la sección 8 es la misma página
/// que la del QR (busca y anota por las funciones de la nube).
class BuscarApp extends ConsumerWidget {
  final String eventoId;
  const BuscarApp({required this.eventoId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Check-in — Argüello Events',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'AR')],
      locale: const Locale('es', 'AR'),
      home: ListaInvitadosScreen(eventoId: eventoId),
    );
  }
}

/// App pública para consultar la lista de invitados via QR del tótem.
class ListaApp extends ConsumerWidget {
  final String eventoId;
  const ListaApp({required this.eventoId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Lista de Invitados — Argüello Events',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'AR')],
      locale: const Locale('es', 'AR'),
      home: ListaInvitadosScreen(eventoId: eventoId),
    );
  }
}

/// App para la ventana secundaria del Tótem (Desktop).
class TotemWindowApp extends ConsumerWidget {
  final int windowId;
  final Map<String, dynamic> arguments;
  final SupabaseClient client;

  const TotemWindowApp({
    required this.windowId,
    required this.arguments,
    required this.client,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String eventoId = arguments['eventoId'] ?? '';

    return MaterialApp(
      title: 'Tótem — Junior Eventos',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        useMaterial3: true,
      ),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'AR')],
      locale: const Locale('es', 'AR'),
      home: TotemDisplay(
        eventoId: eventoId,
        showExitButton: true,
        svc: SupabaseService(client: client),
        windowId: windowId,
      ),
    );
  }
}

// Global Supabase client provider
final supabaseProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

// Global theme mode provider using Notifier (Riverpod 3.x)
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  void toggleTheme() {
    state = (state == ThemeMode.light) ? ThemeMode.dark : ThemeMode.light;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class JuniorEventsApp extends ConsumerWidget {
  const JuniorEventsApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'Junior Eventos',
      debugShowCheckedModeBanner: false,
      // En modo tele, todo girado como la tele (25-nov-2026); en la PC, el
      // hijo tal cual. En una tele, fuera del tótem, el puntero que mueven las
      // flechas del control (30-nov-2026); en la PC y las tablets, nada.
      builder: (context, child) => OperationalSyncCoordinator(
        child: GiroDeLaApp(child: PunteroDeLaTele(child: child ?? const SizedBox.shrink())),
      ),
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: themeMode,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('es', 'AR')],
      locale: const Locale('es', 'AR'),
      onGenerateRoute: (settings) {
        // La única ruta por nombre es el tótem dentro de la ventana principal.
        // `/operador` y `/recepcion_unified` se sacaron en la 6.2.1: nadie las
        // usaba y, en la web, escribir la segunda en la dirección abría
        // Recepción sin pedir usuario.
        if (settings.name == '/totem_display') {
          final args = settings.arguments as Map<String, dynamic>?;
          final eventoId = args?['eventoId'] as String? ?? '';
          return MaterialPageRoute(
            settings: settings,
            builder: (_) =>
                TotemDisplay(eventoId: eventoId, svc: SupabaseService()),
          );
        }
        // Por defecto usamos SplashScreen para resolver auth/flow normal
        return MaterialPageRoute(
          settings: settings,
          builder: (_) => const SplashScreen(),
        );
      },
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;

    // Paleta Premium Base (Refinamiento Tenue)
    final Color primaryGold = const Color(0xFFD4AF37);
    final Color backgroundDark = const Color(0xFF0A0A0A);
    final Color surfaceDark = const Color(0xFF141414);
    final Color backgroundLight = const Color(
      0xFFF2F0EB,
    ); // Pearl / Warm Gray (Tenue)
    final Color surfaceLight = const Color(0xFFFBFBF9); // Creamy White

    var baseTheme = ThemeData(
      brightness: brightness,
      useMaterial3: true,
      colorSchemeSeed: primaryGold,
      scaffoldBackgroundColor: isDark ? backgroundDark : backgroundLight,
      cardColor: isDark ? surfaceDark : surfaceLight,
    );

    return baseTheme.copyWith(
      textTheme: GoogleFonts.outfitTextTheme(baseTheme.textTheme).copyWith(
        titleLarge: GoogleFonts.outfit(
          textStyle: baseTheme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            color: isDark ? Colors.white : Colors.black,
            letterSpacing: -0.5,
          ),
        ),
        titleMedium: GoogleFonts.outfit(
          textStyle: baseTheme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: isDark ? Colors.white : Colors.black87,
            letterSpacing: 0,
          ),
        ),
        bodyLarge: GoogleFonts.outfit(
          textStyle: baseTheme.textTheme.bodyLarge?.copyWith(
            color: isDark
                ? Colors.white.withValues(alpha: 0.9)
                : Colors.black87,
            fontSize: 16,
          ),
        ),
      ),

      // Top Bar Ultra-Premium (Transparente o Glass)
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: GoogleFonts.outfit(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.2,
          color: isDark ? Colors.white : Colors.black,
        ),
      ),

      // Input Decoration (Minimalist Luxury)
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.03)
            : Colors.black.withValues(alpha: 0.02),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 20,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: isDark ? Colors.white12 : Colors.black12,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(
            color: isDark ? Colors.white12 : Colors.black12,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: primaryGold, width: 1.5),
        ),
        labelStyle: TextStyle(
          color: isDark ? Colors.white54 : Colors.black54,
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          color: primaryGold,
          fontWeight: FontWeight.bold,
        ),
      ),

      // Card Theme (Soft shadows, subtle borders)
      cardTheme: CardThemeData(
        color: isDark ? surfaceDark : surfaceLight,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.black.withValues(alpha: 0.05),
          ),
        ),
      ),

      // Transiciones fluidas
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: ZoomPageTransitionsBuilder(),
        },
      ),
    );
  }
}

class AuthWrapper extends ConsumerStatefulWidget {
  const AuthWrapper({super.key});

  @override
  ConsumerState<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends ConsumerState<AuthWrapper> {
  /// Un solo [Future.delayed] para el failsafe: si se recrea en cada build, el timer nunca termina.
  late final Future<void> _authSplashTimeout = Future.delayed(
    const Duration(seconds: 6),
  );

  /// Evita invalidar el rol en cada rebuild del [StreamBuilder] (podía provocar ciclos de actualización).
  String? _invalidatedRoleForUserId;

  @override
  void initState() {
    super.initState();
    // La ventana del tótem le pide a esta la ficha del evento: quién es
    // alumno, con quién viene, su mesa, sus sillas, su música y el salón del
    // plano. Y, si abre sin poder leer la nube, quién ya entró. Sale de la
    // base de esta PC, así que anda sin internet. También la clave del tótem
    // para leer la lista de la nube: la ventana del tótem no tiene usuario.
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      // Lo que cambian en "Cómo lo nombran" le llega al tótem al instante.
      TotemSigueLosNombres(
        cambios: ref.read(comoLoNombranRepositoryProvider).cambios,
        avisar: KioskLauncher.notifyFichaCambio,
        // Y lo que se nombró en otra PC, cuando baja.
        bajados: ref.read(syncEngineProvider).cambiosBajadosStream,
      ).arrancar();
      PuenteFichaTotem.atenderEnLaVentanaPrincipal(
        (eventoId) => armarFichaTotem(
          eventoId,
          leerEvento: ref.read(eventosRepositoryProvider).getById,
          leerAlumnos: (id) => leerAlumnosDeLaPuerta(
            ref.read(contratosRepositoryProvider),
            ref.read(sillasRepartoRepositoryProvider),
            id,
          ),
          leerPlano: (id) async =>
              (await ref.read(leerPlanoDeLaFiestaProvider)(id))?.armadoONull,
          // Los que se sientan en una mesa reservada (los profes).
          leerReservados: (id) async => reservadosDeLaPuerta(
            id,
            await ref.read(leerPlanoDeLaFiestaProvider)(id),
          ),
          // Los segundos de la llegada cambiados a mano esa noche.
          leerTiempos: (id) => ref.read(tiemposAManoProvider(id)),
          // Cómo los nombran (el locutor): el tótem saluda con lo cambiado.
          leerNombres: (id) => ref.read(comoLoNombranRepositoryProvider).delEvento(id),
        ),
        lista: (eventoId) => armarListaDeLaPc(
          eventoId,
          leerInvitados: ref.read(invitadosRepositoryProvider).getLocalesByEvento,
          leerSinSubir: ref.read(invitadosRepositoryProvider).idsSinSubir,
        ),
        clave: (eventoId) => ref.read(claveTotemProvider).de(eventoId),
        claveMala: (eventoId) => ref.read(claveTotemProvider).olvidar(eventoId),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final supabase = ref.watch(supabaseProvider);

    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        // Sin internet y con la sesión vencida, entra con la guardada.
        final session = sesionParaEntrar(snapshot, supabase.auth.currentSession);

        if (session != null) {
          final uid = session.user.id;
          if (_invalidatedRoleForUserId != uid) {
            _invalidatedRoleForUserId = uid;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              ref.invalidate(userRoleProvider);
            });
          }
          return const _RoleRouter();
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return FutureBuilder<void>(
            future: _authSplashTimeout,
            builder: (context, timerSnapshot) {
              if (timerSnapshot.connectionState == ConnectionState.done) {
                return const LoginScreen();
              }
              return const Scaffold(
                backgroundColor: Color(0xFF0A0A0A),
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: Color(0xFFD4AF37)),
                      SizedBox(height: 24),
                      Text(
                        'Sincronizando con la nube...',
                        style: TextStyle(
                          color: Colors.white30,
                          fontSize: 10,
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        }

        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      color: Colors.red,
                      size: 48,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Error de conexión con Supabase',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute(builder: (_) => const AuthWrapper()),
                      ),
                      child: const Text('REINTENTAR'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        _invalidatedRoleForUserId = null;
        return const LoginScreen();
      },
    );
  }
}

/// Router interno que consulta el rol del usuario y redirige.
class _RoleRouter extends ConsumerWidget {
  const _RoleRouter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Una tele en modo tele va derecho a su tótem, sin PIN y sin el panel
    // (24-nov-2026): desde ahí no hay camino a cobrar.
    if (ref.watch(modoTeleProvider) != null) return const PantallaTele();

    final roleAsync = ref.watch(userRoleProvider);
    final appRole = ref.watch(appRoleProvider);

    return roleAsync.when(
      loading: () => const Scaffold(
        backgroundColor: Color(0xFF0A0A0A),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Color(0xFFD4AF37)),
              SizedBox(height: 24),
              Text(
                'Verificando permisos...',
                style: TextStyle(
                  color: Colors.white30,
                  fontSize: 10,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
      ),
      error: (e, _) {
        // En caso de error, dar acceso mínimo (NUNCA dar admin por error)
        debugPrint('⚠️ Error checking role, showing Asesor view: $e');
        return const AsesorHomeScreen();
      },
      data: (role) {
        if (role.isAdmin) {
          return switch (destinoDeEntrada(appRole)) {
            DestinoDeEntrada.elegir => const RoleGateScreen(),
            DestinoDeEntrada.entradas => const EntradasHomeScreen(),
            DestinoDeEntrada.barra => const BarraHomeScreen(),
            DestinoDeEntrada.panel => const DashboardScreen(),
          };
        }
        return const AsesorHomeScreen();
      },
    );
  }
}
