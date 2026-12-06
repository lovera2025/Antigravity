// **La noche completa de la barra, con el mouse** (6-dic-2026, etapa 5 de la 6.9.14): como
// en Buena Vista. **El celular del jefe es la central** (en modo jefe, "las dos" barras),
// dos tablets por barra y la de la encargada, cada una con su barra en memoria, unidas por
// la central de verdad por la red de esta PC. **Las tablets no tienen internet; el celular
// sí** (CORTAR INTERNET lo corta y lo vuelve a poner). Lo que sube el celular va a una nube
// de prueba en memoria: sin base, sin nube de verdad. Al cerrar se olvida todo.
//
//   flutter run -d windows -t tool/noche_completa_prueba.dart
//
// - En el celular (abajo a la derecha): BARRA → CAJAS → PRENDER LA CENTRAL → "Las dos".
// - Las cajeras entran con su PIN: Marta 1111 y Sofía 2222 (Barra 1), Lucía 3333 y Tino
//   4444 (Barra 2). La encargada Romi 7777 (LAS CAJAS, anular, retiros, el OK).
// - COMPARAR CON LA NUBE (en el celular): lo que hizo cada tablet contra lo que tiene la
//   nube, fila por fila. Al final de la noche tiene que decir "La nube tiene todo".
// Los papeles no salen por la impresora: se guardan en memoria.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/features/barra/central/central_barra_provider.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/subida_de_lo_de_otros_de_la_app.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_screen.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';

import '../test/helpers/barra_en_memoria.dart' show PapelEnMemoria;
import '../test/helpers/nube_de_la_subida_en_memoria.dart';
import 'salon_de_barra_prueba.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Ninguna ventana de prueba abre la base de la PC: si algo se escapa, falla.
  LocalDatabase.cerrarParaLaPrueba();
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  final s = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final puertoBusqueda = s.port;
  s.close();
  runApp(NocheCompleta(armarNoche(puertoBusqueda: puertoBusqueda)));
  unawaited(_agrandarCuandoSeVea());
}

Future<void> _agrandarCuandoSeVea() async {
  try {
    await windowManager.ensureInitialized();
    for (var i = 0; i < 50 && !await windowManager.isVisible(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await windowManager.setTitle('La noche completa · el celular del jefe es la central');
    await windowManager.maximize();
  } catch (_) {}
}

class LaNoche {
  LaNoche(this.cajeras, this.encargada, this.celular, this.nube);

  final List<(EquipoDePrueba, String)> cajeras;
  final EquipoDePrueba encargada;
  final EquipoDePrueba celular;
  final NubeDeLaSubidaEnMemoria nube;
  bool internetEnElCelular = true;

  List<EquipoDePrueba> get tablets => [for (final (e, _) in cajeras) e, encargada];

  void cambiarInternet() {
    internetEnElCelular = !internetEnElCelular;
    celular.conexion.cambiar(internetEnElCelular ? AppConnectivity.online : AppConnectivity.offline);
    // Como la app (`subida_de_lo_de_otros_de_la_app.dart`): al volver, sigue sola.
    if (internetEnElCelular) {
      unawaited(celular.container.read(subidorDeLoDeOtrosProvider)?.alVolverInternet());
    }
  }

  /// Lo que hizo cada tablet contra lo que tiene la nube, fila por fila.
  Future<String> compararConLaNube() async {
    final fiesta = idPuertoViejo;
    final hecho = <String, Map<String, Map<String, Object?>>>{};
    var enCola = 0;
    for (final t in tablets) {
      enCola += t.barra.sinSubir.length + t.barra.otrosSinSubir.length;
      final filas = await t.barra.filasDeLaFiesta(fiesta);
      for (final tabla in tablasDeLaRed) {
        for (final f in filas[tabla] ?? const <Map<String, Object?>>[]) {
          if (f['device_id'] == t.barra.equipo) (hecho[tabla] ??= {})[f['id'] as String] = f;
        }
      }
    }
    final faltan = <String>[];
    final distintas = <String>[];
    final deMas = <String>[];
    var filas = 0;
    for (final tabla in tablasDeLaRed) {
      final enLaNube = nube.de(tabla);
      final deLasTablets = hecho[tabla] ?? const {};
      for (final e in deLasTablets.entries) {
        filas++;
        final arriba = enLaNube[e.key];
        if (arriba == null) {
          faltan.add('$tabla ${e.key.substring(0, 8)}');
        } else if (jsonEncode(arriba) != jsonEncode(e.value)) {
          distintas.add('$tabla ${e.key.substring(0, 8)}');
        }
      }
      for (final id in enLaNube.keys) {
        if (!deLasTablets.containsKey(id)) deMas.add('$tabla ${id.substring(0, 8)}');
      }
    }
    if (faltan.isEmpty && distintas.isEmpty && deMas.isEmpty) {
      final ventas = hecho['barra_ventas']?.length ?? 0;
      final cajas = hecho['barra_cajas']?.length ?? 0;
      return 'La nube tiene todo, fila por fila: $filas filas ($cajas cajas, $ventas ventas). '
          '${enCola == 0 ? 'Ninguna tablet tiene algo en su cola.' : 'OJO: $enCola en la cola de las tablets.'}';
    }
    return [
      if (faltan.isNotEmpty) 'Faltan en la nube (${faltan.length}): ${faltan.take(6).join(', ')}',
      if (distintas.isNotEmpty) 'Distintas (${distintas.length}): ${distintas.take(6).join(', ')}',
      if (deMas.isNotEmpty) 'De más en la nube (${deMas.length}): ${deMas.take(6).join(', ')}',
      'En la cola de las tablets: $enCola',
    ].join('\n');
  }

  void dispose() {
    for (final e in [...tablets, celular]) {
      e.container.dispose();
    }
  }
}

LaNoche armarNoche({required int puertoBusqueda}) {
  final eventos = fiestasDePrueba();
  final catalogo = catalogoDePrueba();
  final red = RedDePrueba.enEstaPc(puertoBusqueda: puertoBusqueda);
  final nube = NubeDeLaSubidaEnMemoria();
  late LaNoche noche;

  EquipoDePrueba tablet(String id, String nombre, String cajera, String pin, String barra, {bool encargada = false}) {
    final e = armarEquipo(
      id: id,
      nombre: nombre,
      catalogo: catalogo,
      eventos: eventos,
      red: red,
      cajera: cajera,
      pin: pin,
      encargada: encargada,
      barraDelEquipo: barra,
      papel: PapelEnMemoria(),
    );
    // Las tablets, sin internet toda la noche: todo lo suyo lo sube el celular.
    e.conexion.cambiar(AppConnectivity.offline);
    return e;
  }

  final celular = armarEquipo(
    id: 'celular-del-jefe',
    nombre: 'CELULAR DEL JEFE',
    catalogo: catalogo,
    eventos: eventos,
    red: red,
    jefe: true,
    papel: PapelEnMemoria(),
    mas: [
      // La central en un celular Android, en esta PC: las dos barras, sin el aviso fijo de
      // Android ni la copia de la página del APK.
      esteEquipoEsAndroidProvider.overrideWithValue(true),
      rolEnLaBarraProvider.overrideWithValue(RolEnLaBarra.jefe),
      mantenerLaCentralVivaProvider.overrideWithValue((viva, {texto}) async {}),
      prepararLaPaginaDeLaBarraProvider.overrideWithValue(() async {}),
      subidorDeLoDeOtrosProvider.overrideWith((ref) {
        final s = SubidorDeLoDeOtros(
          barra: ref.watch(barraDeLaRedProvider),
          nube: nube,
          marca: MarcaDeLoDeOtrosEnMemoria(),
          hayInternet: () => noche.internetEnElCelular,
        );
        ref.onDispose(s.cerrar);
        return s;
      }),
    ],
  );

  noche = LaNoche(
    [
      (tablet('tablet-1a', 'TABLET 1A', 'Marta', '1111', 'Barra 1'), 'Marta 1111 · Barra 1'),
      (tablet('tablet-1b', 'TABLET 1B', 'Sofía', '2222', 'Barra 1'), 'Sofía 2222 · Barra 1'),
      (tablet('tablet-2a', 'TABLET 2A', 'Lucía', '3333', 'Barra 2'), 'Lucía 3333 · Barra 2'),
      (tablet('tablet-2b', 'TABLET 2B', 'Tino', '4444', 'Barra 2'), 'Tino 4444 · Barra 2'),
    ],
    tablet('tablet-romi', 'TABLET DE ROMI', 'Romi', '7777', 'Barra 1', encargada: true),
    celular,
    nube,
  );
  return noche;
}

class NocheCompleta extends StatefulWidget {
  const NocheCompleta(this.noche, {super.key});

  final LaNoche noche;

  @override
  State<NocheCompleta> createState() => _NocheCompletaState();
}

class _NocheCompletaState extends State<NocheCompleta> {
  Timer? _mirar;
  String? _comparado;

  @override
  void initState() {
    super.initState();
    _mirar = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _mirar?.cancel();
    widget.noche.dispose();
    super.dispose();
  }

  Widget _lado(EquipoDePrueba e, Widget home, {required String titulo, List<Widget> botones = const []}) {
    final esCelular = e == widget.noche.celular;
    return UncontrolledProviderScope(
      container: e.container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, nav) => Column(
          children: [
            Material(
              color: esCelular ? const Color(0xFFDCEBFF) : const Color(0xFFFFF3CD),
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ...botones,
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: c.biggest),
                  child: nav!,
                ),
              ),
            ),
          ],
        ),
        home: home,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.noche;
    final enLaNube = '${n.nube.de('barra_cajas').length} cajas, ${n.nube.de('barra_ventas').length} ventas';
    final celular = _lado(
      n.celular,
      const BarraJefeScreen(pestanaInicial: PestanaBarraJefe.cajas),
      titulo: 'CELULAR DEL JEFE (central) · ${n.internetEnElCelular ? 'con internet' : 'SIN INTERNET'} · '
          'nube: $enLaNube',
      botones: [
        TextButton(
          key: const Key('prueba_internet'),
          onPressed: () => setState(n.cambiarInternet),
          child: Text(n.internetEnElCelular ? 'CORTAR INTERNET' : 'VOLVER EL INTERNET'),
        ),
        TextButton(
          key: const Key('prueba_comparar'),
          onPressed: () async {
            final r = await n.compararConLaNube();
            if (mounted) setState(() => _comparado = r);
          },
          child: const Text('COMPARAR CON LA NUBE'),
        ),
      ],
    );
    Widget tablet(int i) => _lado(n.cajeras[i].$1, const CajeraDePrueba(), titulo: 'PIN ${n.cajeras[i].$2} · sin internet');
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: LayoutBuilder(builder: (context, c) {
          final ancho = math.max(300.0, (c.maxWidth - 12) / 3);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_comparado != null)
                Material(
                  color: _comparado!.startsWith('La nube tiene todo') ? const Color(0xFFD4EDDA) : const Color(0xFFF8D7DA),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(child: Text(_comparado!, key: const Key('prueba_resultado'))),
                        TextButton(onPressed: () => setState(() => _comparado = null), child: const Text('OK')),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: ancho, child: tablet(0)),
                    const SizedBox(width: 6),
                    SizedBox(width: ancho, child: tablet(1)),
                    const SizedBox(width: 6),
                    Expanded(child: tablet(2)),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: ancho, child: tablet(3)),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: ancho,
                      child: _lado(n.encargada, const CajeraDePrueba(), titulo: 'PIN Romi 7777 (encargada) · sin internet'),
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: celular),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
