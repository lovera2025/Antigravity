import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Cómo se ven las pantallas de la barra en este aparato. Los eligió el usuario con
/// las maquetas (3-nov y 27-nov): **Noche** (negro y dorado, la foto grande con el
/// nombre encima) y **Blanco** (claro, tarjetas blancas, el precio enorme: se lee mejor
/// con luz de salón o al aire libre). Cada aparato recuerda el suyo, y vale para
/// **todas** sus pantallas de la barra (28-nov-2026): VENDER y lo que abre, LAS CAJAS,
/// STOCK, BARRA del jefe, CATÁLOGO Y PRECIOS y la página del iPhone.
enum DisenioBarra {
  nocheDorada('noche_dorada', 'Noche'),
  blanco('blanco', 'Blanco');

  const DisenioBarra(this.clave, this.nombre);

  /// Lo que se guarda en el equipo.
  final String clave;
  final String nombre;

  /// Una clave vacía o que esta versión no conoce va a Noche: nunca una pantalla rota.
  /// **"mostrador" es Blanco**: así se llamaba hasta el 28-nov-2026 (tarjetas blancas
  /// sobre fondo oscuro), y el aparato que lo eligió sigue en el claro.
  static DisenioBarra deClave(String? clave) {
    if (clave == 'mostrador') return blanco;
    return values.firstWhere((d) => d.clave == clave, orElse: () => nocheDorada);
  }
}

/// Los colores de VENDER que el tema de Material no tiene: la tarjeta, el precio, la
/// marca del stock, los tres pagos. Los valores salen de la maqueta aprobada
/// (`build/maquetas/barra_disenios.html`).
@immutable
class TemaBarra extends ThemeExtension<TemaBarra> {
  final DisenioBarra disenio;

  /// El fondo de la pantalla: Noche dorada tiene un brillo arriba a la izquierda.
  final Gradient fondo;

  /// El costado de la cuenta (tablet y PC) y la cuenta de abajo (celular).
  final Color panel;
  final Color tarjeta;
  final Color tarjetaBorde;

  /// El borde (Noche) o el halo (Blanco) de un producto que está en la cuenta.
  final Color elegida;
  final Color nombre;
  final Color precio;
  final double precioTam;

  /// El − n + de la tarjeta.
  final Color pasoFondo;
  final Color pasoTexto;

  /// Sin foto: la inicial sobre este degradé.
  final Color inicialDesde;
  final Color inicialHasta;
  final Color inicialTexto;

  /// "Quedan 4" sobre la foto.
  final Color marcaFondo;
  final Color marcaTexto;

  /// "Agotado", "Sin stock" y el aviso de que quedan pocos.
  final Color marcaAviso;
  final Color total;
  final Color efectivo;
  final Color transferencia;
  final Color mixto;
  final Color mixtoTexto;

  /// Mixto sin relleno, con el borde del acento (Noche dorada).
  final bool mixtoConBorde;

  /// En la tablet y la PC, los tres pagos como barras anchas, una debajo de otra
  /// (Blanco). En el celular van siempre en fila.
  final bool pagosApilados;

  // Los colores de las demás pantallas de la barra (28-nov-2026). Antes estaban fijos
  // en cada pantalla, pensados para el fondo negro: en Noche dan exactamente lo mismo
  // que entonces; en Blanco, los de la maqueta del 27-nov, que se leen sobre claro.
  // **Una pantalla de la barra no escribe un color a mano: lo toma de acá**
  // (`test/barra_noche_y_blanco_test.dart` lo vigila).

  /// La letra de siempre, la de un dato que acompaña y la de una aclaración.
  final Color texto;
  final Color textoMedio;
  final Color textoSuave;

  /// El fondo de una tarjeta o un recuadro, y su borde o la raya entre renglones.
  final Color superficie;
  final Color linea;

  /// Un borde que se tiene que ver (un botón sin elegir) y la raya del total.
  final Color lineaFuerte;
  final Color lineaTotal;

  /// Bien (abierta, justo, guardado), atención (queda poco, sobra) y mal (sin stock,
  /// falta, error).
  final Color bien;
  final Color atencion;
  final Color mal;

  /// El acento del diseño (dorado en Noche): un total, lo elegido, un botón principal.
  final Color acento;

  /// La letra sobre un botón del acento.
  final Color sobreAcento;

  /// Una letra de aviso que no es un error (falta la lista, sin elegir).
  final Color acentoTexto;

  /// El recuadro de un aviso: fondo y borde.
  final Color alertaFondo;
  final Color alertaBorde;

  /// Donde va una foto que no está.
  final Color fotoVacia;

  const TemaBarra({
    required this.disenio,
    required this.fondo,
    required this.panel,
    required this.tarjeta,
    required this.tarjetaBorde,
    required this.elegida,
    required this.nombre,
    required this.precio,
    required this.precioTam,
    required this.pasoFondo,
    required this.pasoTexto,
    required this.inicialDesde,
    required this.inicialHasta,
    required this.inicialTexto,
    required this.marcaFondo,
    required this.marcaTexto,
    required this.marcaAviso,
    required this.total,
    required this.efectivo,
    required this.transferencia,
    required this.mixto,
    required this.mixtoTexto,
    required this.mixtoConBorde,
    required this.pagosApilados,
    required this.texto,
    required this.textoMedio,
    required this.textoSuave,
    required this.superficie,
    required this.linea,
    required this.lineaFuerte,
    required this.lineaTotal,
    required this.bien,
    required this.atencion,
    required this.mal,
    required this.acento,
    required this.sobreAcento,
    required this.acentoTexto,
    required this.alertaFondo,
    required this.alertaBorde,
    required this.fotoVacia,
  });

  static const dorado = Color(0xFFD4AF37);
  static const doradoClaro = Color(0xFFE2BF55);

  static const nocheDorada = TemaBarra(
    disenio: DisenioBarra.nocheDorada,
    fondo: RadialGradient(
      center: Alignment(-0.6, -1.2),
      radius: 1.4,
      colors: [Color(0xFF1D1A12), Color(0xFF0C0C0D)],
      stops: [0, 0.55],
    ),
    panel: Color(0xFF121214),
    tarjeta: Color(0xFF151517),
    tarjetaBorde: Color(0x0FFFFFFF),
    elegida: dorado,
    nombre: Colors.white,
    precio: doradoClaro,
    precioTam: 16,
    pasoFondo: dorado,
    pasoTexto: Color(0xFF141108),
    inicialDesde: Color(0xFF2B2412),
    inicialHasta: Color(0xFF4A3C16),
    inicialTexto: Color(0xFFECD07A),
    marcaFondo: Color(0x8C000000),
    marcaTexto: Color(0xFFF0E6C8),
    marcaAviso: Color(0xD9D64838),
    total: doradoClaro,
    efectivo: Color(0xFF2D8A55),
    transferencia: Color(0xFF0A87CC),
    mixto: Colors.transparent,
    mixtoTexto: doradoClaro,
    mixtoConBorde: true,
    pagosApilados: false,
    texto: Color(0xFFF3EFE4),
    textoMedio: Color(0xFFC9C4BA),
    textoSuave: Color(0xFFA7A29A),
    superficie: Color(0xFF17161A),
    linea: Color(0xFF2A2830),
    lineaFuerte: Color(0xFF4A4752),
    lineaTotal: Color(0xFF6A6470),
    bien: Color(0xFF59D38A),
    atencion: Color(0xFFF2B84B),
    mal: Color(0xFFFF8F82),
    acento: dorado,
    sobreAcento: Color(0xFF141108),
    acentoTexto: Color(0xFFF2D77C),
    alertaFondo: Color(0xFF1D1910),
    alertaBorde: Color(0xFF4A3F1C),
    fotoVacia: Color(0xFF241F12),
  );

  /// Blanco (28-nov-2026; antes Mostrador, con el fondo oscuro): todo claro, como la
  /// maqueta del 27-nov. Cada letra se lee sobre su fondo (la cuenta del contraste está
  /// en `test/barra_noche_y_blanco_test.dart`).
  static const blanco = TemaBarra(
    disenio: DisenioBarra.blanco,
    fondo: LinearGradient(colors: [Color(0xFFF4F3EF), Color(0xFFF4F3EF)]),
    panel: Colors.white,
    tarjeta: Colors.white,
    tarjetaBorde: Color(0xFFE2DFD6),
    elegida: Color(0xFFD99A1E),
    nombre: Color(0xFF15141A),
    precio: Color(0xFF15141A),
    precioTam: 22,
    pasoFondo: Color(0xFFF1F0EC),
    pasoTexto: Color(0xFF15141A),
    inicialDesde: Color(0xFFECEBE6),
    inicialHasta: Color(0xFFE2E0D8),
    inicialTexto: Color(0xFF55534C),
    marcaFondo: Color(0xEBFFFFFF),
    marcaTexto: Color(0xFF333333),
    marcaAviso: Color(0xFFC2362B),
    total: Color(0xFF15141A),
    efectivo: Color(0xFF1A8F4E),
    transferencia: Color(0xFF0080C0),
    mixto: Color(0xFF3B3D43),
    mixtoTexto: Colors.white,
    mixtoConBorde: false,
    pagosApilados: true,
    texto: Color(0xFF15141A),
    textoMedio: Color(0xFF55534C),
    textoSuave: Color(0xFF6B6960),
    superficie: Colors.white,
    linea: Color(0xFFE2DFD6),
    lineaFuerte: Color(0xFFB9B6AD),
    lineaTotal: Color(0xFF8A877F),
    bien: Color(0xFF11733A),
    atencion: Color(0xFF8A5A00),
    mal: Color(0xFFB3261E),
    acento: Color(0xFF7A6000),
    sobreAcento: Colors.white,
    acentoTexto: Color(0xFF7A5A00),
    alertaFondo: Color(0xFFFFFAEB),
    alertaBorde: Color(0xFFF0D98E),
    fotoVacia: Color(0xFFECEBE6),
  );


  static TemaBarra de(DisenioBarra d) => switch (d) {
        DisenioBarra.nocheDorada => nocheDorada,
        DisenioBarra.blanco => blanco,
      };

  /// El de la pantalla. Si se pide desde más arriba del tema de la pantalla (el
  /// `context` de un `State` que arma su tema en el `build`: así quedaban colores de
  /// Noche en STOCK con Blanco, 28-nov-2026), el diseño elegido en este aparato. Sin
  /// nada de eso (un test suelto), Noche.
  static TemaBarra of(BuildContext context) {
    final t = Theme.of(context).extension<TemaBarra>();
    if (t != null) return t;
    try {
      return de(ProviderScope.containerOf(context, listen: false).read(disenioDeLaBarraProvider));
    } catch (_) {
      return nocheDorada;
    }
  }

  /// Un diseño no se mezcla con el otro: se cambia de una vez.
  @override
  TemaBarra copyWith() => this;

  @override
  TemaBarra lerp(TemaBarra? other, double t) => other == null || t < 0.5 ? this : other;
}

/// El tema de Material de las pantallas de la barra con cada diseño, con [TemaBarra]
/// adentro: Noche oscuro con el dorado; Blanco claro, con la letra casi negra (28-nov-
/// 2026; hasta ahí Mostrador era oscuro con tarjetas blancas). Lo usan VENDER y lo que
/// abre (la hoja de cobro, los vales, VENTAS, cerrar caja), LAS CAJAS, STOCK, BARRA del
/// jefe, CATÁLOGO Y PRECIOS y la página del iPhone. De [base] (el tema de la app) toma
/// solo las letras: los colores de los botones y las casillas de la app son otros.
ThemeData temaDeVender(DisenioBarra d, {ThemeData? base}) {
  final barra = TemaBarra.de(d);
  final noche = d == DisenioBarra.nocheDorada;
  final brillo = noche ? Brightness.dark : Brightness.light;
  final acento = noche ? TemaBarra.dorado : const Color(0xFF15141A);
  final esquema = ColorScheme.fromSeed(
    seedColor: noche ? TemaBarra.dorado : const Color(0xFF8A6D00),
    brightness: brillo,
  ).copyWith(
    primary: acento,
    onPrimary: noche ? const Color(0xFF141108) : Colors.white,
    surface: noche ? const Color(0xFF161618) : Colors.white,
    onSurface: barra.texto,
    error: noche ? const Color(0xFFFF6B5E) : barra.mal,
  );
  // En Noche, el esquema de siempre (que no cambie nada de lo que ya se veía); en
  // Blanco, lo que el esquema claro de Material sacaría del color semilla, a mano.
  final esquemaFinal = noche
      ? esquema
      : esquema.copyWith(
          secondary: barra.acento,
          onSecondary: barra.sobreAcento,
          onSurfaceVariant: barra.textoMedio,
          outline: barra.lineaFuerte,
          outlineVariant: barra.linea,
        );
  final letras = (base ?? ThemeData(brightness: brillo)).textTheme;
  // Las de los chips salen de las letras de la app: un TextStyle suelto (solo el
  // color) dejaba los chips sin la familia de la app.
  final letraChip = letras.labelLarge ?? const TextStyle();
  final fondoPantalla = noche ? const Color(0xFF0C0C0D) : const Color(0xFFF4F3EF);
  final tema = ThemeData(
    useMaterial3: true,
    brightness: brillo,
    colorScheme: esquemaFinal,
    // Sólido: la pantalla de los vales es otra ruta y no tiene el degradé detrás.
    // VENDER pinta el suyo y deja el Scaffold transparente.
    scaffoldBackgroundColor: fondoPantalla,
    canvasColor: esquema.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: noche ? Colors.transparent : fondoPantalla,
      foregroundColor: noche ? TemaBarra.doradoClaro : barra.texto,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: noche ? Colors.transparent : Colors.white,
      selectedColor: acento,
      labelStyle: letraChip.copyWith(color: noche ? const Color(0xFFCBC6B8) : barra.texto),
      secondaryLabelStyle: letraChip.copyWith(color: esquema.onPrimary, fontWeight: FontWeight.bold),
      side: BorderSide(color: noche ? const Color(0x1AFFFFFF) : const Color(0xFFD9D6CD)),
      showCheckmark: false,
      shape: const StadiumBorder(),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: noche ? const Color(0x0DFFFFFF) : Colors.white,
      hintStyle: TextStyle(color: noche ? const Color(0xFF8F8B80) : barra.textoSuave),
      prefixIconColor: noche ? const Color(0xFF8F8B80) : barra.textoSuave,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: noche ? const Color(0x14FFFFFF) : const Color(0xFFD9D6CD)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: noche ? const Color(0x14FFFFFF) : const Color(0xFFD9D6CD)),
      ),
    ),
    cardTheme: noche ? null : CardThemeData(color: barra.superficie, surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(backgroundColor: esquema.surface),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: esquema.surface),
    dividerColor: noche ? const Color(0x1AFFFFFF) : barra.linea,
    // La raya de un texto tachado (una venta anulada) con el color de la letra: si no,
    // queda la del tema de la app y sobre el fondo no se ve.
    textTheme: letras.apply(
      bodyColor: esquema.onSurface,
      displayColor: esquema.onSurface,
      decorationColor: esquema.onSurface,
    ),
    extensions: [barra],
  );
  return tema;
}

/// El diseño que eligió este equipo, en `SharedPreferences` (clave `barra.disenio`).
/// Nunca tira: si no se puede leer, Noche.
class DisenioRecordado {
  static const _clave = 'barra.disenio';

  const DisenioRecordado();

  Future<DisenioBarra> leer() async {
    try {
      final p = await SharedPreferences.getInstance();
      return DisenioBarra.deClave(p.getString(_clave));
    } catch (_) {
      return DisenioBarra.nocheDorada;
    }
  }

  Future<void> guardar(DisenioBarra d) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_clave, d.clave);
    } catch (_) {}
  }
}

final disenioRecordadoProvider = Provider<DisenioRecordado>((ref) => const DisenioRecordado());

/// El diseño de las pantallas de la barra en este equipo: arranca en Noche y se pone el
/// recordado apenas se lee. Elegir otro lo guarda.
class DisenioDeLaBarra extends Notifier<DisenioBarra> {
  @override
  DisenioBarra build() {
    ref.read(disenioRecordadoProvider).leer().then((d) {
      if (ref.mounted) state = d;
    });
    return DisenioBarra.nocheDorada;
  }

  Future<void> elegir(DisenioBarra d) async {
    state = d;
    await ref.read(disenioRecordadoProvider).guardar(d);
  }
}

final disenioDeLaBarraProvider =
    NotifierProvider<DisenioDeLaBarra, DisenioBarra>(DisenioDeLaBarra.new);
