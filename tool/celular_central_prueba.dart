// **La central de la barra en un celular Android** (5-dic-2026, etapa 3c), de verdad en
// Android: la encargada Romi ya entró, y la pantalla es el panel de la central de la
// app (`PanelCentralDeLaBarra`). Sin base y sin nube: la barra en memoria y una nube de
// mentira (lo que "sube" se cuenta en la franja amarilla). No escribe nada en la nube.
//
//   flutter build apk --debug -t tool/celular_central_prueba.dart
//
// Con `--dart-define=auto=true` la prende sola, de las dos barras, apenas abre (para
// probarla sin tocar la pantalla del emulador). Del otro lado, una tablet en esta PC:
//
//   adb forward tcp:8797 tcp:8797
//   flutter test tool/tablet_contra_el_celular_test.dart --dart-define=central=127.0.0.1:8797
//
// La tablet entra con el PIN de Lucía (3333), abre su caja, vende, y comprueba que el
// celular le mandó el catálogo y que lo subió a la "nube".

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/barra/central/central_barra_provider.dart';
import 'package:arguello_events/features/barra/central/panel_central_barra.dart';
import 'package:arguello_events/features/barra/central/subida_de_lo_de_otros_de_la_app.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/estilos/disenio_barra.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/services/barras_del_salon.dart';

import '../test/helpers/nube_de_la_subida_en_memoria.dart';
import 'salon_de_barra_prueba.dart';

/// Lucía, la cajera de la tablet de esta PC (`tablet_contra_el_celular_test.dart`): el
/// mismo id y PIN en los dos lados.
const idDeLucia = 'a0000000-0000-4000-8000-00000000c1a0';
const pinDeLucia = '3333';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Ninguna ventana de prueba abre la base del equipo: si algo se escapa, falla.
  LocalDatabase.cerrarParaLaPrueba();
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  personasDelSalon.persona(idDeLucia, 'Lucía', pin: pinDeLucia, rol: RolEnLaBarra.cajera);
  final nube = NubeDeLaSubidaEnMemoria();
  var hayInternet = true;
  final celular = armarEquipo(
    id: 'celular-de-romi',
    nombre: 'CELULAR DE ROMI',
    catalogo: catalogoDePrueba(),
    eventos: fiestasDePrueba(),
    red: RedDePrueba.delSalon,
    cajera: 'Romi',
    pin: '7777',
    encargada: true,
    mas: [
      rolEnLaBarraProvider.overrideWithValue(RolEnLaBarra.encargada),
      subidorDeLoDeOtrosProvider.overrideWith((ref) => _subidorDe(ref, nube, () => hayInternet)),
    ],
  );
  runApp(_CelularCentral(
    equipo: celular,
    nube: nube,
    // Como la app (`subida_de_lo_de_otros_de_la_app.dart`): al volver el internet, el
    // subidor sigue solo, sin esperar a que la central reciba algo nuevo.
    cambiarInternet: () {
      hayInternet = !hayInternet;
      if (hayInternet) unawaited(celular.container.read(subidorDeLoDeOtrosProvider)?.alVolverInternet());
    },
    hayInternet: () => hayInternet,
  ));
}

SubidorDeLoDeOtros _subidorDe(Ref ref, NubeDeLaSubidaEnMemoria nube, bool Function() hayInternet) {
  final s = SubidorDeLoDeOtros(
    barra: ref.watch(barraDeLaRedProvider),
    nube: nube,
    marca: MarcaDeLoDeOtrosEnMemoria(),
    hayInternet: hayInternet,
  );
  ref.onDispose(s.cerrar);
  return s;
}

class _CelularCentral extends StatefulWidget {
  const _CelularCentral({
    required this.equipo,
    required this.nube,
    required this.cambiarInternet,
    required this.hayInternet,
  });

  final EquipoDePrueba equipo;
  final NubeDeLaSubidaEnMemoria nube;
  final void Function() cambiarInternet;
  final bool Function() hayInternet;

  @override
  State<_CelularCentral> createState() => _CelularCentralState();
}

class _CelularCentralState extends State<_CelularCentral> {
  Timer? _mirar;

  @override
  void initState() {
    super.initState();
    _mirar = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    if (const bool.fromEnvironment('auto')) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await widget.equipo.container
            .read(centralDeLaBarraProvider.notifier)
            .prender(idPuertoViejo, barra: kLasDosBarras);
        final e = widget.equipo.container.read(centralDeLaBarraProvider);
        debugPrint('PRUEBA CENTRAL: prendida=${e.prendida} puerto=${e.puerto} '
            'lasDos=${e.lasDos} error=${e.error} pagina=${e.hayPagina}');
      });
    }
  }

  @override
  void dispose() {
    _mirar?.cancel();
    widget.equipo.container.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ventas = widget.nube.de('barra_ventas').length;
    final cajas = widget.nube.de('barra_cajas').length;
    return UncontrolledProviderScope(
      container: widget.equipo.container,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Central en el celular',
        home: Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Material(
                  color: const Color(0xFFFFF3CD),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'PRUEBA · Romi, encargada · "nube": $cajas cajas, $ventas ventas',
                          key: const Key('prueba_nube'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextButton(
                          onPressed: () => setState(widget.cambiarInternet),
                          child: Text(widget.hayInternet() ? 'CORTAR INTERNET' : 'VOLVER EL INTERNET'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Con el tema de la barra, como en LAS CAJAS de la app.
                Builder(
                  builder: (context) => Theme(
                    data: temaDeVender(DisenioBarra.nocheDorada, base: Theme.of(context)),
                    // Como el Scaffold de LAS CAJAS: las letras del tema de la barra.
                    child: Builder(
                      builder: (context) => DefaultTextStyle(
                        style: Theme.of(context).textTheme.bodyMedium!,
                        child: PanelCentralDeLaBarra(eventoId: idPuertoViejo, fechaDeLaFiesta: DateTime.now()),
                      ),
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
}
