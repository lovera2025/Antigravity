// La conectividad se entera sola de que la nube volvió (6-dic-2026, "que no se trabe y
// que suba"): en "la nube no contesta" prueba sola cada 30 s; con la nube bien no le
// pide nada (el sync en reposo de la 6.3.3). El estado lo decide siempre una prueba
// chica de la nube, nunca un error suelto.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/services/connectivity_service.dart';

import 'helpers/reloj_de_prueba.dart';

void main() {
  late RelojDePrueba reloj;
  late bool contesta;
  late int pruebas;
  late Completer<void>? freno;

  ConnectivityService conectividad() {
    final c = ConnectivityService(
      ping: () async {
        pruebas++;
        final f = freno;
        if (f != null) await f.future;
        return contesta;
      },
      reloj: reloj,
      repruebaSola: true,
    );
    c.arrancarParaLaPrueba();
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    reloj = RelojDePrueba();
    contesta = true;
    pruebas = 0;
    freno = null;
  });

  test('con la nube bien, ninguna prueba en media hora', () async {
    final c = conectividad();
    c.laNubeContesto();
    await reloj.avanzar(const Duration(minutes: 30));
    expect(pruebas, 0);
    expect(c.currentStatus, AppConnectivity.online);
    expect(c.repruebaArmada, isFalse);
  });

  test('algo no contestó: una prueba decide, y si la nube no está prueba sola cada 30 s', () async {
    final c = conectividad();
    contesta = false;
    await c.verificarLaNube();
    expect(pruebas, 1);
    expect(c.currentStatus, AppConnectivity.cloudUnavailable);
    expect(c.repruebaArmada, isTrue);

    await reloj.avanzar(const Duration(seconds: 29));
    expect(pruebas, 1);
    await reloj.avanzar(const Duration(seconds: 1));
    await Future<void>.delayed(Duration.zero);
    expect(pruebas, 2);

    // Vuelve la nube: a la próxima prueba se entera, y deja de probar.
    contesta = true;
    final cambios = <AppConnectivity>[];
    final sub = c.stream.listen(cambios.add);
    addTearDown(sub.cancel);
    await reloj.avanzar(const Duration(seconds: 30));
    await Future<void>.delayed(Duration.zero);
    expect(pruebas, 3);
    expect(c.currentStatus, AppConnectivity.online);
    expect(cambios, [AppConnectivity.online]);
    expect(c.repruebaArmada, isFalse);
    await reloj.avanzar(const Duration(minutes: 10));
    expect(pruebas, 3, reason: 'con la nube bien no prueba más');
  });

  test('una fila que tarda no hace creer que no hay internet: si la prueba contesta, sigue en línea',
      () async {
    final c = conectividad();
    contesta = true;
    await c.verificarLaNube();
    expect(c.currentStatus, AppConnectivity.online);
    expect(c.repruebaArmada, isFalse);
  });

  test('pedidos seguidos esperan la misma prueba', () async {
    final c = conectividad();
    contesta = false;
    freno = Completer<void>();
    final a = c.verificarLaNube();
    final b = c.verificarLaNube();
    final d = c.verificarLaNube();
    freno!.complete();
    await Future.wait([a, b, d]);
    expect(pruebas, 1);
  });

  test('"la nube contestó" solo sube el estado; nunca lo baja', () async {
    final c = conectividad();
    contesta = false;
    await c.verificarLaNube();
    expect(c.currentStatus, AppConnectivity.cloudUnavailable);
    c.laNubeContesto();
    expect(c.currentStatus, AppConnectivity.online);
    expect(c.repruebaArmada, isFalse);
  });

  test('sin arrancar (los dobles de prueba), nada corre', () async {
    final c = ConnectivityService(
      ping: () async {
        pruebas++;
        return false;
      },
      reloj: reloj,
      repruebaSola: true,
    );
    addTearDown(c.dispose);
    await c.verificarLaNube();
    c.laNubeContesto();
    await reloj.avanzar(const Duration(minutes: 5));
    expect(pruebas, 0);
    expect(c.repruebaArmada, isFalse);
  });

  test('en la web no prueba sola', () async {
    final c = ConnectivityService(
      ping: () async {
        pruebas++;
        return false;
      },
      reloj: reloj,
      repruebaSola: false,
    );
    c.arrancarParaLaPrueba();
    addTearDown(c.dispose);
    await c.verificarLaNube();
    expect(c.currentStatus, AppConnectivity.cloudUnavailable);
    await reloj.avanzar(const Duration(minutes: 5));
    expect(pruebas, 1);
  });

  test('cerrada, no prueba ni avisa', () async {
    final c = conectividad();
    contesta = false;
    await c.verificarLaNube();
    c.dispose();
    await reloj.avanzar(const Duration(minutes: 5));
    expect(pruebas, 1);
  });
}
