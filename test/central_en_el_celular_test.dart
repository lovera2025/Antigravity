import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra_provider.dart';
import 'package:arguello_events/features/barra/central/central_en_el_celular.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/barra/services/barras_del_salon.dart';

import 'helpers/barra_en_memoria.dart';

/// **La central de la barra en un celular Android** (5-dic-2026): en el campo la central
/// puede ser el celular del jefe (en modo jefe) o de la encargada. Solo ellos la prenden;
/// mientras está prendida, Android no la duerme (el servicio con su aviso fijo); y puede
/// ser **de las dos barras**. El celular se hace pasar con `esteEquipoEsAndroidProvider`;
/// la red es la de esta PC (loopback).
const _fiesta = 'e0000000-0000-4000-8000-000000000001';

class _GuardadoEnMemoria extends GuardadoDeLaCentral {
  CentralGuardada? central;
  DondeEstaLaCentral? donde;

  @override
  Future<CentralGuardada?> prendida() async => central;

  @override
  Future<void> anotarPrendida(String? eventoId, {String? barra, DateTime? ahora}) async => central =
      eventoId == null ? null : CentralGuardada(eventoId: eventoId, desde: ahora ?? DateTime.now(), barra: barra);

  @override
  Future<DondeEstaLaCentral?> aMano() async => donde;

  @override
  Future<void> anotarAMano(DondeEstaLaCentral? d) async => donde = d;
}

Future<void> hasta(bool Function() listo, {String? que}) async {
  final limite = DateTime.now().add(const Duration(seconds: 6));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('quién ve PRENDER LA CENTRAL', () {
    test('en la notebook, siempre; en la web, nunca', () {
      for (final rol in [null, ...RolEnLaBarra.values]) {
        expect(centralSePrendeEn(web: false, android: false, rol: rol, prendida: false), isTrue, reason: '$rol');
        expect(centralSePrendeEn(web: true, android: false, rol: rol, prendida: false), isFalse, reason: '$rol');
      }
    });

    test('en un celular, solo el jefe y la encargada; prendida, se sigue viendo aunque venza el modo jefe', () {
      bool en(RolEnLaBarra? rol, {bool prendida = false}) =>
          centralSePrendeEn(web: false, android: true, rol: rol, prendida: prendida);
      expect(en(RolEnLaBarra.jefe), isTrue);
      expect(en(RolEnLaBarra.encargada), isTrue);
      expect(en(RolEnLaBarra.cajera), isFalse);
      expect(en(RolEnLaBarra.repositor), isFalse);
      expect(en(null), isFalse);
      expect(en(null, prendida: true), isTrue);
    });
  });

  group('en el celular', () {
    late QuienEsQuienEnMemoria personas;
    late int puertoBusqueda;

    setUp(() async {
      personas = QuienEsQuienEnMemoria();
      SharedPreferences.setMockInitialValues({});
      final s = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
      puertoBusqueda = s.port;
      s.close();
    });

    ({ProviderContainer c, BarraEnMemoria barra, _GuardadoEnMemoria guardado, List<bool> servicio}) equipo(
      String id, {
      bool android = true,
      RolEnLaBarra? rol,
      _GuardadoEnMemoria? guardadoDeAntes,
      List<Override> mas = const [],
    }) {
      final barra = BarraEnMemoria()
        ..equipo = id
        ..reloj = (() => DateTime.now().toUtc());
      final aviso = AvisoALaRed();
      final guardado = guardadoDeAntes ?? _GuardadoEnMemoria();
      final servicio = <bool>[];
      final c = ProviderContainer(overrides: [
        esteEquipoEsAndroidProvider.overrideWithValue(android),
        rolEnLaBarraProvider.overrideWithValue(rol),
        mantenerLaCentralVivaProvider.overrideWithValue((viva, {texto}) async => servicio.add(viva)),
        prepararLaPaginaDeLaBarraProvider.overrideWithValue(() async {}),
        paginaDeLaBarraProvider.overrideWithValue(null),
        avisoALaRedProvider.overrideWithValue(aviso),
        barraDeEsteEquipoProvider.overrideWithValue(BarraConLaRed(caja: barra, jefe: barra, red: barra, aviso: aviso)),
        barraDeLaRedProvider.overrideWithValue(barra),
        escuchaCentralBarraProvider.overrideWithValue(InternetAddress.loopbackIPv4),
        puertoCentralBarraProvider.overrideWithValue(0),
        puertoBusquedaBarraProvider.overrideWithValue(puertoBusqueda),
        destinosBusquedaBarraProvider.overrideWithValue(() async => [InternetAddress.loopbackIPv4]),
        direccionesCentralBarraProvider.overrideWithValue(() async => ['192.168.43.1']),
        equipoDeLaBarraProvider.overrideWithValue(() async => id),
        guardadoDeLaCentralProvider.overrideWithValue(guardado),
        quienEsQuienEnLaBarraProvider.overrideWithValue(personas),
        credencialDeLaBarraProvider.overrideWithValue(
          () async => personas.persona('op-$id', id, rol: RolEnLaBarra.cajera),
        ),
        quienUsaLaBarraProvider.overrideWithValue(() => 'operador:$id'),
        credencialDeLaCentralProvider.overrideWithValue(() async => personas.credencialDelJefe),
        ...mas,
      ]);
      addTearDown(c.dispose);
      return (c: c, barra: barra, guardado: guardado, servicio: servicio);
    }

    test('la cajera no la prende en su tablet (la segunda llave)', () async {
      final tablet = equipo('tablet-cajera', rol: RolEnLaBarra.cajera);
      expect(tablet.c.read(centralSePrendeAcaProvider), isFalse);
      await tablet.c.read(centralDeLaBarraProvider.notifier).prender(_fiesta);
      final estado = tablet.c.read(centralDeLaBarraProvider);
      expect(estado.prendida, isFalse);
      expect(estado.error, contains('el jefe'));
      expect(tablet.servicio, isEmpty);
    });

    test('la encargada la prende: Android no la duerme mientras está prendida, y al apagarla se suelta', () async {
      final celular = equipo('celular-romi', rol: RolEnLaBarra.encargada);
      expect(celular.c.read(centralSePrendeAcaProvider), isTrue);
      await celular.c.read(centralDeLaBarraProvider.notifier).prender(_fiesta, barra: 'Barra 1');
      expect(celular.c.read(centralDeLaBarraProvider).prendida, isTrue);
      expect(celular.servicio, [true]);
      await celular.c.read(centralDeLaBarraProvider.notifier).apagar();
      expect(celular.servicio, [true, false]);
    });

    test('el jefe en modo jefe la prende', () async {
      final celular = equipo('celular-jefe', rol: RolEnLaBarra.jefe);
      await celular.c.read(centralDeLaBarraProvider.notifier).prender(_fiesta, barra: 'Barra 2');
      expect(celular.c.read(centralDeLaBarraProvider).prendida, isTrue);
      expect(celular.c.read(centralDeLaBarraProvider).barra, 'Barra 2');
    });

    test('"las dos": una central para las dos barras; la caja de la Barra 2 se engancha enseguida', () async {
      final celular = equipo('celular-romi', rol: RolEnLaBarra.encargada);
      await celular.c.read(centralDeLaBarraProvider.notifier).prender(_fiesta, barra: kLasDosBarras);
      final estado = celular.c.read(centralDeLaBarraProvider);
      expect(estado.prendida, isTrue);
      expect(estado.lasDos, isTrue);
      expect(estado.barra, isNull, reason: 'no dice de cuál es: sirve a las dos');
      expect(celular.guardado.central?.barra, kLasDosBarras, reason: 'si se reinicia, vuelve de las dos');

      // Una tablet de la Barra 2 que espera 10 s por la de su barra: con esta, no espera.
      final tablet = equipo('tablet-b2', android: false, rol: RolEnLaBarra.cajera);
      final antes = DateTime.now();
      await tablet.c
          .read(clienteDeLaBarraProvider.notifier)
          .arrancar(eventoId: _fiesta, nombreCaja: 'Caja 7 · Tino', barra: 'Barra 2');
      final cliente = tablet.c.read(clienteDeLaBarraProvider)!;
      await hasta(() => cliente.estado == EstadoDeLaCentral.conectada, que: 'la tablet de la Barra 2 conectada');
      expect(DateTime.now().difference(antes), lessThan(const Duration(seconds: 5)));
    });

    test('se reinicia el celular: vuelve sola, de las dos barras, sin pedir el rol de nuevo', () async {
      final guardado = _GuardadoEnMemoria()
        ..central = CentralGuardada(eventoId: _fiesta, desde: DateTime.now(), barra: kLasDosBarras);
      final celular = equipo('celular-romi', rol: null, guardadoDeAntes: guardado);
      await celular.c.read(centralDeLaBarraProvider.notifier).reanudar(_fiesta, fechaDeLaFiesta: DateTime.now());
      final estado = celular.c.read(centralDeLaBarraProvider);
      expect(estado.prendida, isTrue);
      expect(estado.lasDos, isTrue);
      expect(celular.servicio, [true]);
      expect(celular.c.read(centralSePrendeAcaProvider), isTrue,
          reason: 'prendida, el panel se sigue viendo aunque nadie tenga el rol (venció el modo jefe)');
    });
  });

  test('Android: el servicio, sus permisos, el canal y la página del iPhone en el APK', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final p in [
      'FOREGROUND_SERVICE',
      'FOREGROUND_SERVICE_CONNECTED_DEVICE',
      'POST_NOTIFICATIONS',
      'WAKE_LOCK',
      'CHANGE_WIFI_MULTICAST_STATE',
    ]) {
      expect(manifest, contains('android.permission.$p"'), reason: p);
    }
    expect(manifest, contains('android:name=".ServicioDeLaCentral"'));
    expect(manifest, contains('android:foregroundServiceType="connectedDevice"'));
    final servicio = File('android/app/src/main/kotlin/com/example/arguello_events/ServicioDeLaCentral.kt').readAsStringSync();
    expect(servicio, contains('FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE'));
    expect(servicio, contains('PARTIAL_WAKE_LOCK'));
    expect(servicio, contains('createMulticastLock'));
    final actividad = File('android/app/src/main/kotlin/com/example/arguello_events/MainActivity.kt').readAsStringSync();
    expect(actividad, contains('"junior_eventos/central"'));
    expect(actividad, contains('"copiarPagina"'));
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('generated/barra_pagina/barra_pagina'));
    expect(gradle, contains('tasks.named("preBuild") { dependsOn(copiarPaginaDeLaBarra) }'));
    expect(gradle, contains('La página del iPhone de la barra (build/barra_pagina) está a medio armar'));
  });
}
