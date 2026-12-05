// Quién ocupa cada tele (2-dic-2026, para la Técnica del 4-dic): el que escanea el QR de una
// tele la ocupa; el último que escanea manda; volver a conectarse no le saca la tele a nadie;
// una pestaña vieja no roba; LIBERAR desde la tele y DESVINCULARME desde el celular. Y lo que
// más importa: con las tomas en medio, ningún ingreso se pierde ni se duplica, y cada uno se
// saluda en la tele de quien lo marcó.
//
// La cuenta sola, y después el celular de verdad contra la central de verdad de una tele, por
// la red de esta PC (como `celular_tu_tele_test`).
import 'dart:convert';
import 'dart:io';

import 'package:arguello_events/features/recepcion/central/central_puerta.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/ocupacion_de_las_teles.dart';
import 'package:arguello_events/features/recepcion/central/pantalla_puesto.dart';
import 'package:arguello_events/features/recepcion/central/pedidos_de_la_puerta.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/models/invitado.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/celular_de_prueba.dart';
import 'helpers/central_en_memoria.dart';
import 'helpers/cliente_de_prueba.dart';

const _a = eventoDeLaCentral;

class _Navegador implements GuardadoDelCelular {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> guardar(String clave, String? valor) async {
    if (valor == null) {
      datos.remove(clave);
    } else {
      datos[clave] = valor;
    }
  }
}

Future<void> _hasta(bool Function() listo, [String que = '']) async {
  final limite = DateTime.now().add(const Duration(seconds: 5));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) throw StateError('no pasó: $que');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

final _las21 = DateTime(2026, 12, 4, 21, 40);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('la cuenta', () {
    test('la tele libre la ocupa el que llega; el mismo celular la conserva desde la misma hora', () {
      final o = OcupacionDeLasTeles();
      final r = o.ocupar(celular: 'a', nombre: 'Juli', tele: 1, tomar: false, ahora: _las21);
      expect(r.quedo, [1]);
      expect(r.sacadas, isEmpty);
      final despues = _las21.add(const Duration(minutes: 30));
      o.ocupar(celular: 'a', nombre: 'Juli', tele: 1, tomar: false, ahora: despues);
      expect(o.de(1)!.desde, _las21, reason: 'volver a conectarse no cambia desde cuándo la ocupa');
    });

    test('el último que escanea manda: se la saca al de antes', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: true, ahora: _las21);
      final r = o.ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: true, ahora: _las21);
      expect(r.quedo, [1]);
      expect(r.sacadas[1]!.nombre, 'Prueba');
      expect(o.de(1)!.nombre, 'Juli');
    });

    test('volver a conectarse no le saca la tele a nadie', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: true, ahora: _las21);
      final r = o.ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: false, ahora: _las21);
      expect(r.quedo, isEmpty);
      expect(r.deOtro[1]!.nombre, 'Juli');
      expect(o.de(1)!.nombre, 'Juli');
    });

    test('"Las dos" ocupa las dos; si una la tiene otro, se queda con la otra', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'caro', nombre: 'Caro', tele: 2, tomar: true, ahora: _las21);
      final r = o.ocupar(celular: 'juli', nombre: 'Juli', tele: kLasDosTeles, tomar: false, ahora: _las21);
      expect(r.quedo, [1]);
      expect(r.deOtro.keys, [2]);
    });

    test('dejar, soltar, liberar y vaciar', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'juli', nombre: 'Juli', tele: kLasDosTeles, tomar: true, ahora: _las21);
      expect(o.dejar(2, 'otro'), isFalse, reason: 'solo deja la suya');
      expect(o.dejar(2, 'juli'), isTrue);
      expect(o.de(2), isNull);
      o.ocupar(celular: 'caro', nombre: 'Caro', tele: 2, tomar: true, ahora: _las21);
      expect(o.liberar(2)!.nombre, 'Caro');
      expect(o.liberar(2), isNull);
      expect(o.soltar('juli'), [1]);
      expect(o.todas, isEmpty);
      o
        ..ocupar(celular: 'x', nombre: 'X', tele: 1, tomar: true, ahora: _las21)
        ..vaciar();
      expect(o.todas, isEmpty);
    });

    test('el cartel es solo para aquel a quien se la sacaron; otro que llega sin escanear marca '
        'sin quedársela (revisión del 2-dic)', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: true, ahora: _las21)
        ..ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: true, ahora: _las21);
      expect(o.sacadas('prueba'), {1});
      // Prueba se vuelve a conectar: sigue con el cartel.
      final r = o.ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: false, ahora: _las21);
      expect(r.quedo, isEmpty);
      expect(r.perdidas[1]!.nombre, 'Juli');
      // Caro llega sin escanear (el salto a la Tele 2): marca, sin cartel y sin quedársela.
      final caro = o.ocupar(celular: 'caro', nombre: 'Caro', tele: 1, tomar: false, ahora: _las21);
      expect(caro.quedo, isEmpty);
      expect(caro.perdidas, isEmpty);
      expect(o.de(1)!.nombre, 'Juli');
      // VOLVER A TOMAR: Prueba la toma y ya no tiene nada sacado; ahora a Juli sí.
      o.ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: true, ahora: _las21);
      expect(o.sacadas('prueba'), isEmpty);
      expect(o.sacadas('juli'), {1});
    });

    test('LIBERAR: el liberado que vuelve no la vuelve a ocupar solo; otro sí', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: true, ahora: _las21);
      expect(o.liberar(1)!.nombre, 'Prueba');
      final r = o.ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: false, ahora: _las21);
      expect(r.quedo, isEmpty);
      expect(r.perdidas.containsKey(1), isTrue);
      expect(r.perdidas[1], isNull, reason: 'la liberó la tele: nadie la tiene');
      expect(o.de(1), isNull);
      final juli = o.ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: false, ahora: _las21);
      expect(juli.quedo, [1]);
    });

    test('escanear el QR de la otra tele suelta la de antes', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: true, ahora: _las21);
      final r = o.ocupar(celular: 'juli', nombre: 'Juli', tele: 2, tomar: true, ahora: _las21);
      expect(r.dejadas, [1]);
      expect(o.de(1), isNull);
      expect(o.de(2)!.nombre, 'Juli');
    });

    test('lo sacado se guarda y se lee; DESVINCULARME y otro código lo olvidan', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'prueba', nombre: 'Prueba', tele: 1, tomar: true, ahora: _las21)
        ..ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: true, ahora: _las21);
      final leida = OcupacionDeLasTeles.fromJson(jsonDecode(jsonEncode(o.toJson())));
      expect(leida.sacadas('prueba'), {1});
      expect(leida.de(1)!.nombre, 'Juli');
      // Una versión anterior lee lo guardado igual (la clave no es un número).
      expect(OcupacionDeLasTeles.fromJson({'sacadas': 'roto', '1': o.de(1)!.toJson()}).de(1)!.nombre, 'Juli');
      leida.soltar('prueba');
      expect(leida.sacadas('prueba'), isEmpty);
      o.vaciar();
      expect(o.sacadas('prueba'), isEmpty);
    });

    test('se guarda y se lee (con la pestaña); lo que no se entiende queda libre', () {
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: true, ahora: _las21, pestana: 'p1');
      final leida = OcupacionDeLasTeles.fromJson(jsonDecode(jsonEncode(o.toJson())));
      expect(leida.de(1)!.nombre, 'Juli');
      expect(leida.de(1)!.pestana, 'p1');
      expect(leida.de(1)!.desde, _las21);
      expect(OcupacionDeLasTeles.fromJson({'1': {'nombre': ''}, '9': {}, 'x': 1}).todas, isEmpty);
      expect(OcupacionDeLasTeles.fromJson('cualquier cosa').todas, isEmpty);
    });

    test('lo que se dice, igual en la tele y en el celular', () {
      expect(textoDeLaTele(1, null), 'Tele 1 · libre');
      final juli = TeleOcupada(nombre: 'Juli', desde: _las21, conectado: true);
      expect(textoDeLaTele(1, juli), 'Tele 1 · Juli · desde las 21:40');
      final sinSenal = TeleOcupada(
        nombre: 'Prueba',
        desde: _las21,
        conectado: false,
        sinSenalDesde: DateTime(2026, 12, 4, 21, 52),
      );
      expect(textoDeLaTele(2, sinSenal), 'Tele 2 · Prueba · sin señal desde las 21:52');
      expect(textoDeLaQueOcupo(1, juli), 'Ocupás la Tele 1 desde las 21:40');
    });

    test('guardada por noche: otra noche, nada', () async {
      SharedPreferences.setMockInitialValues({});
      final o = OcupacionDeLasTeles()
        ..ocupar(celular: 'juli', nombre: 'Juli', tele: 1, tomar: true, ahora: _las21);
      await OcupacionGuardada.guardar('tele-2026-12-04', o);
      expect((await OcupacionGuardada.leer('tele-2026-12-04'))!.de(1)!.nombre, 'Juli');
      expect(await OcupacionGuardada.leer('tele-2026-12-05'), isNull);
    });
  });

  group('el celular de verdad, con la central de una tele', () {
    late PcEnMemoria pc;
    late CentralPuerta central;
    late int puerto;
    final clientes = <ClienteCentral>[];
    final abiertos = <CelularDePrueba>[];
    OcupacionDeLasTeles? guardada;

    Future<void> prender({OcupacionDeLasTeles? ocupacion}) async {
      central = CentralPuerta(eventoId: _a, codigo: '4821', pc: pc, esTele: true, ocupacion: ocupacion)
        ..alCambiarOcupacion = (o) => guardada = OcupacionDeLasTeles.fromJson(o.toJson());
      puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
      central.ponerPuerta(pc.lista());
      // Como en la app: lo que cambia en la base de la tele vuelve a la central.
      pc.alCambiar = () => central.ponerPuerta(pc.lista());
    }

    setUp(() async {
      pc = PcEnMemoria()
        ..filas['p1'] = filaDePrueba('p1', 'CEIBO, JUAN')
        ..filas['p2'] = filaDePrueba('p2', 'ULMO, CELIA')
        ..filas['p3'] = filaDePrueba('p3', 'TALA, ROSA');
      guardada = null;
      await prender();
    });

    tearDown(() async {
      for (final c in clientes) {
        c.dispose();
      }
      clientes.clear();
      for (final c in abiertos) {
        try {
          await c.ws.close();
        } catch (_) {}
      }
      abiertos.clear();
      await central.cerrar();
    });

    /// Un celular que escanea el QR de la tele [tele] ([tomar], como la página al escanear).
    Future<ClienteCentral> escanea(
      String nombre, {
      String tele = '1',
      _Navegador? navegador,
      bool tomar = true,
      bool esperarLista = true,
    }) async {
      final c = ClienteCentral(
        servidor: Uri.parse('http://127.0.0.1:$puerto/'),
        guardado: navegador ?? _Navegador(),
        latido: const Duration(milliseconds: 40),
        pausa: const Duration(milliseconds: 40),
      );
      clientes.add(c);
      await c.iniciar(codigoDelEnlace: '4821', teleDelEnlace: tele, nombreDelEnlace: nombre, tomar: tomar);
      if (esperarLista) await _hasta(() => c.puerta != null && c.teles.isNotEmpty, 'la lista de $nombre');
      return c;
    }

    test('el que escanea la ocupa; el que escanea después la toma en el momento', () async {
      final prueba = await escanea('Prueba');
      await _hasta(() => prueba.laOcupo(1), 'Prueba la ocupa');
      expect(central.ocupadas[1]!.nombre, 'Prueba');

      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1), 'Juli la toma');
      expect(central.ocupadas[1]!.nombre, 'Juli');
      await _hasta(() => prueba.teleQuePerdio == 1, 'a Prueba le sale el cartel');
      expect(prueba.quienLaTomo, 'Juli');
      expect(prueba.estado, EstadoDelPuesto.conectado, reason: 'sigue conectado: lo que tenía sin mandar llega');
      // Los dos ven que la tiene Juli.
      await _hasta(() => prueba.ocupadaDe(1)?.nombre == 'Juli', 'Prueba ve a Juli');
    });

    test('volver a conectarse no le saca la tele a nadie; VOLVER A TOMAR sí', () async {
      final prueba = await escanea('Prueba');
      final juli = await escanea('Juli');
      await _hasta(() => prueba.teleQuePerdio == 1, 'el cartel');
      // A Prueba se le corta el wifi y vuelve: no se la saca a Juli.
      prueba.reconectar();
      await _hasta(() => prueba.estado == EstadoDelPuesto.conectado, 'vuelve');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(central.ocupadas[1]!.nombre, 'Juli');
      expect(prueba.teleQuePerdio, 1);
      // Toca VOLVER A TOMAR: ahora es suya.
      prueba.volverATomar();
      await _hasta(() => prueba.teleQuePerdio == null && prueba.laOcupo(1), 'Prueba la retoma');
      await _hasta(() => juli.teleQuePerdio == 1, 'a Juli le sale el cartel');
    });

    test('una pestaña vieja que se despierta no le saca la tele a la que se usa', () async {
      final navegador = _Navegador();
      final vieja = await escanea('Juli', navegador: navegador);
      final nueva = await escanea('Juli', navegador: navegador);
      await _hasta(() => vieja.estado == EstadoDelPuesto.otraPestana, 'la vieja queda afuera');
      // La vieja se despierta y se vuelve a conectar sola: no saca a la nueva.
      vieja.reconectar();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(vieja.estado, EstadoDelPuesto.otraPestana);
      expect(nueva.estado, EstadoDelPuesto.conectado);
      // USAR ESTA, en la vieja: queda esa.
      vieja.usarEsta();
      await _hasta(() => vieja.estado == EstadoDelPuesto.conectado, 'USAR ESTA');
      await _hasta(() => nueva.estado == EstadoDelPuesto.otraPestana, 'la nueva queda afuera');
    });

    test('LIBERAR desde el menú de la Tele 1: queda libre y el celular lo sabe', () async {
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1));
      expect(central.liberarTele(1), isTrue);
      expect(central.ocupadas, isEmpty);
      await _hasta(() => juli.teleQuePerdio == 1, 'el cartel');
      expect(juli.quienLaTomo, isNull, reason: 'la liberó la tele, no otro celular');
      expect(central.liberarTele(1), isFalse, reason: 'ya estaba libre');
    });

    test('LIBERAR desde el menú de la Tele 2: se lo pide a la Tele 1', () async {
      final t = await CelularDePrueba.conectarTele(puerto, evento: _a);
      abiertos.add(t);
      await t.espera('central');
      final caro = await escanea('Caro', tele: '2');
      await _hasta(() => caro.laOcupo(2));
      final m = await t.espera('maneja', cumple: (m) => m['ocupa'] != null);
      expect((m['ocupa'] as Map)['nombre'], 'Caro');
      t.mandar({'t': 'liberar'});
      await _hasta(() => caro.teleQuePerdio == 2, 'Caro desvinculada');
      expect(central.ocupadas[2], isNull);
    });

    test('DESVINCULARME: la tele queda libre y el celular se olvida de todo y no vuelve solo', () async {
      final navegador = _Navegador();
      final juli = await escanea('Juli', navegador: navegador);
      await _hasta(() => juli.laOcupo(1));
      expect(await juli.desvincularme(), isNull);
      expect(juli.estado, EstadoDelPuesto.desvinculado);
      expect(juli.teles, isEmpty, reason: 'nada de las teles queda a la vista');
      expect(juli.puerta, isNull);
      await _hasta(() => central.ocupadas[1] == null, 'libre');
      expect(navegador.datos.containsKey('puesto_codigo'), isFalse);
      expect(navegador.datos.containsKey('puesto_nombre'), isFalse);
      expect(navegador.datos.containsKey('puesto_tele'), isFalse);
      juli.reconectar();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(juli.estado, EstadoDelPuesto.desvinculado);
      expect(central.puestos.where((p) => p.conectado), isEmpty);
    });

    test('DESVINCULARME con algo sin mandar no se hace: no se pierde nada', () async {
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1));
      pc.demora = const Duration(milliseconds: 600);
      await juli.ingresar(juli.puerta!.personas.firstWhere((p) => p.id == 'p1'));
      expect(await juli.desvincularme(), contains('sin mandar'));
      expect(juli.estado, EstadoDelPuesto.conectado);
      await _hasta(() => pc.ingresos.isNotEmpty, 'el ingreso llega');
      await _hasta(() => juli.pendientes.isEmpty);
      expect(await juli.desvincularme(), isNull);
    });

    test('los datos con la toma en medio: nada se pierde, nada se duplica, cada uno saluda en '
        'la tele de quien lo marcó, y los dos ven lo mismo', () async {
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1));
      // Juli ingresa a CEIBO y la central tarda: queda sin contestar.
      pc.demora = const Duration(milliseconds: 500);
      await juli.ingresar(juli.puerta!.personas.firstWhere((p) => p.id == 'p1'));
      // Mientras tanto Caro escanea la Tele 1 y se la toma.
      final caro = await escanea('Caro');
      await _hasta(() => juli.teleQuePerdio == 1, 'Juli desvinculada');
      // Lo de Juli llega igual, una sola vez, y se saluda en la Tele 1.
      await _hasta(() => pc.ingresos.any((i) => i.$1 == 'p1'), 'CEIBO adentro');
      await _hasta(() => juli.pendientes.isEmpty, 'Juli sin nada por mandar');
      expect(central.marcasDe(_a)!.bienvenida('p1')!.tele, 1);
      // Caro ingresa a ULMO.
      pc.demora = Duration.zero;
      await caro.ingresar(caro.puerta!.personas.firstWhere((p) => p.id == 'p2'));
      await _hasta(() => pc.ingresos.any((i) => i.$1 == 'p2'), 'ULMO adentro');
      expect(central.marcasDe(_a)!.bienvenida('p2')!.tele, 1);
      expect(pc.ingresos.where((i) => i.$1 == 'p1'), hasLength(1));
      expect(pc.ingresos.where((i) => i.$1 == 'p2'), hasLength(1));
      // Los dos ven lo mismo: CEIBO y ULMO adentro, TALA afuera.
      bool adentro(ClienteCentral c, String id) => c.puerta!.personas.firstWhere((p) => p.id == id).ingresado;
      await _hasta(
        () => [juli, caro].every((c) => adentro(c, 'p1') && adentro(c, 'p2') && !adentro(c, 'p3')),
        'los dos ven lo mismo',
      );
      expect(juli.marca('p2'), 'Caro');
      expect(caro.marca('p1'), 'Juli');
    });

    test('reiniciada la Tele 1 esa noche, la tele sigue de quien la tenía', () async {
      final navegadorDePrueba = _Navegador();
      final prueba = await escanea('Prueba', navegador: navegadorDePrueba);
      await _hasta(() => prueba.laOcupo(1));
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1) && prueba.teleQuePerdio == 1);
      expect(guardada!.de(1)!.nombre, 'Juli');
      for (final c in [juli, prueba]) {
        c.dispose();
        clientes.remove(c);
      }
      await central.cerrar();
      await prender(ocupacion: guardada);
      // El celular de la prueba se vuelve a conectar (sin escanear): sigue con el cartel.
      final otraVez = await escanea('Prueba', navegador: navegadorDePrueba, tomar: false);
      await _hasta(() => otraVez.teleQuePerdio == 1, 'Prueba sigue desvinculada');
      expect(otraVez.quienLaTomo, 'Juli');
      // Otro que llega sin escanear (a ese no se la sacó nadie): marca sin quedársela.
      final otro = await escanea('Caro', tomar: false);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(otro.teleQuePerdio, isNull);
      expect(otro.laOcupo(1), isFalse);
      expect(central.ocupadas[1]!.nombre, 'Juli');
    });

    test('el salto a la Tele 2 con la misma escuela: las dos recepcionistas siguen marcando '
        '(revisión del 2-dic)', () async {
      // Llegan sin escanear (el salto no toma) a la misma tele: ninguna queda trabada.
      final caro = await escanea('Caro', tomar: false);
      final juli = await escanea('Juli', tomar: false);
      await _hasta(() => caro.laOcupo(1), 'Caro la ocupa');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(juli.teleQuePerdio, isNull, reason: 'sin cartel');
      expect(caro.teleQuePerdio, isNull);
      await juli.ingresar(juli.puerta!.personas.firstWhere((p) => p.id == 'p1'));
      await caro.ingresar(caro.puerta!.personas.firstWhere((p) => p.id == 'p2'));
      await _hasta(() => pc.ingresos.any((i) => i.$1 == 'p1') && pc.ingresos.any((i) => i.$1 == 'p2'));
      // En la tele saluda solo la que la tiene (5-dic-2026): lo de Caro, sí; lo de Juli entra
      // igual y todos lo ven, pero ninguna tele lo saluda.
      final deCaro = central.marcasDe(_a)!.bienvenida('p2')!;
      expect(deCaro.tele, 1);
      expect(deCaro.saludar, isTrue);
      final deJuli = central.marcasDe(_a)!.bienvenida('p1')!;
      expect(deJuli.saludar, isFalse);
      expect(seSaludaEnLaTele(deJuli, miTele: 1), isFalse);
    });

    test('LIBERAR: el celular liberado que se corta y vuelve sigue con el cartel; no la retoma '
        'solo (revisión del 2-dic)', () async {
      final prueba = await escanea('Prueba');
      await _hasta(() => prueba.laOcupo(1));
      expect(central.liberarTele(1), isTrue);
      await _hasta(() => prueba.teleQuePerdio == 1, 'el cartel');
      prueba.reconectar();
      await _hasta(() => prueba.estado == EstadoDelPuesto.conectado, 'vuelve');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(central.ocupadas[1], isNull, reason: 'sigue libre');
      expect(prueba.teleQuePerdio, 1, reason: 'sigue con el cartel');
      // El próximo que escanea la toma.
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1), 'Juli la toma');
    });

    test('perdió la Tele 1 y elige la 2 en TU TELE: el cartel se va (revisión del 2-dic)', () async {
      final t = await CelularDePrueba.conectarTele(puerto, evento: _a);
      abiertos.add(t);
      await t.espera('central');
      final caro = await escanea('Caro');
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1) && caro.teleQuePerdio == 1);
      await caro.elegirTele(2);
      expect(caro.teleQuePerdio, isNull, reason: 'el cartel no tapa más la lista');
      await _hasta(() => caro.laOcupo(2), 'Caro ocupa la 2');
      expect(caro.teleQuePerdio, isNull);
      expect(central.ocupadas[1]!.nombre, 'Juli');
    });

    test('escanear el QR de la otra tele suelta la primera (revisión del 2-dic)', () async {
      final t = await CelularDePrueba.conectarTele(puerto, evento: _a);
      abiertos.add(t);
      await t.espera('central');
      final navegador = _Navegador();
      final juli = await escanea('Juli', navegador: navegador);
      await _hasta(() => juli.laOcupo(1));
      juli.dispose();
      clientes.remove(juli);
      final otraVez = await escanea('Juli', tele: '2', navegador: navegador);
      await _hasta(() => otraVez.laOcupo(2), 'Juli en la 2');
      await _hasta(() => central.ocupadas[1] == null, 'la Tele 1 quedó libre');
      expect(guardada!.de(1), isNull, reason: 'y queda guardado así');
    });

    test('DESVINCULARME sin conexión no se hace: la tele no se enteraría (revisión del 2-dic)',
        () async {
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1));
      await central.cerrar();
      await _hasta(() => juli.estado != EstadoDelPuesto.conectado, 'se corta');
      expect(await juli.desvincularme(), contains('Sin conexión'));
      expect(juli.estado, isNot(EstadoDelPuesto.desvinculado));
      await prender(ocupacion: guardada);
    });

    test('otro código: ninguna tele queda ocupada y la Tele 2 deja de mostrarlo', () async {
      final t = await CelularDePrueba.conectarTele(puerto, evento: _a);
      abiertos.add(t);
      await t.espera('central');
      final caro = await escanea('Caro', tele: '2');
      await _hasta(() => caro.laOcupo(2));
      await t.espera('maneja', cumple: (m) => m['ocupa'] != null);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      t.darPorMiradoLoQueLlego();
      await central.cambiarCodigo('5555');
      expect(central.ocupadas, isEmpty);
      expect(guardada!.todas, isEmpty);
      await t.espera('maneja', cumple: (m) => m['ocupa'] == null);
    });

    test('"Las dos": si otra la toma, se queda con la otra tele y se le avisa', () async {
      final t = await CelularDePrueba.conectarTele(puerto, evento: _a);
      abiertos.add(t);
      await t.espera('central');
      final juli = await escanea('Juli', tele: '$kLasDosTeles');
      await _hasta(() => juli.laOcupo(1) && juli.laOcupo(2), 'Juli ocupa las dos');
      final avisos = <String>[];
      final sub = juli.avisos.listen(avisos.add);
      final caro = await escanea('Caro', tele: '2');
      await _hasta(() => caro.laOcupo(2), 'Caro toma la 2');
      await _hasta(() => juli.tele == 1, 'Juli sigue con la 1');
      expect(juli.teleQuePerdio, isNull, reason: 'no queda desvinculada: tiene la Tele 1');
      await _hasta(() => avisos.isNotEmpty, 'el aviso');
      expect(avisos.single, 'Caro tomó la Tele 2: seguís con la Tele 1.');
      await sub.cancel();
    });

    test('elegir otra tele en TU TELE la toma y deja libre la de antes', () async {
      final t = await CelularDePrueba.conectarTele(puerto, evento: _a);
      abiertos.add(t);
      await t.espera('central');
      final caro = await escanea('Caro', tele: '2');
      final juli = await escanea('Juli');
      await _hasta(() => juli.laOcupo(1) && caro.laOcupo(2));
      await juli.elegirTele(2);
      await _hasta(() => juli.laOcupo(2), 'Juli toma la 2');
      expect(central.ocupadas[1], isNull, reason: 'la Tele 1 quedó libre');
      await _hasta(() => caro.teleQuePerdio == 2, 'Caro desvinculada');
    });
  });

  group('la página del celular', () {
    late ClienteDePrueba cliente;

    Future<void> abrir(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        home: PantallaPuesto(cliente: cliente),
      ));
      await tester.pump(const Duration(milliseconds: 50));
    }

    setUp(() {
      cliente = ClienteDePrueba()
        ..p = PuertaDelEvento.particular([
          Invitado(
            id: 'p1',
            eventoId: _a,
            nombreCompleto: 'CEIBO, JUAN',
            dni: '',
            estadoIngreso: EstadoIngreso.pendiente,
          ),
        ])
        ..tel = [
          TeleDelCelular(
            numero: 1,
            conectada: true,
            evento: _a,
            titulo: 'ESCUELA A',
            ocupada: TeleOcupada(nombre: 'Juli', celular: 'cel-yo', desde: _las21, conectado: true),
          ),
          TeleDelCelular(
            numero: 2,
            conectada: true,
            evento: _a,
            titulo: 'ESCUELA A',
            ocupada: TeleOcupada(nombre: 'Caro', celular: 'cel-caro', desde: _las21, conectado: true),
          ),
        ]
        ..miTele = 1
        ..centralTele = 'Tele 1';
    });

    testWidgets('dice qué tele ocupa y quién tiene la otra', (tester) async {
      await abrir(tester);
      expect(find.text('Ocupás la Tele 1 desde las 21:40'), findsOneWidget);
      expect(find.text('Tele 2 (la tiene Caro)'), findsOneWidget);
    });

    testWidgets('si le tomaron la tele, la lista sigue a la vista con el cartel arriba; VOLVER A '
        'TOMAR (5-dic-2026: que no la excluyan)', (tester) async {
      cliente
        ..perdio = 1
        ..perdioPor = 'Caro';
      await abrir(tester);
      expect(find.byKey(const ValueKey('celular_desvinculado')), findsOneWidget);
      expect(find.text('Caro tomó la Tele 1 desde otro celular.'), findsOneWidget);
      expect(find.textContaining('Seguís conectada y viendo todo.'), findsOneWidget);
      expect(find.text('INGRESAR'), findsWidgets, reason: 'la lista sigue a la vista');
      await tester.tap(find.byKey(const ValueKey('celular_volver_a_tomar')));
      await tester.pump();
      expect(cliente.vueltasATomar, 1);
    });

    testWidgets('con el código cambiado, la lista sigue a la vista con el cartel rojo; ESCRIBIR EL '
        'CÓDIGO abre el formulario (5-dic-2026: nunca a ciegas)', (tester) async {
      cliente.e = EstadoDelPuesto.codigoMal;
      await abrir(tester);
      expect(find.byKey(const ValueKey('celular_codigo_cambio')), findsOneWidget);
      expect(find.text('Cambió el código de la central.'), findsOneWidget);
      expect(find.text('INGRESAR'), findsWidgets, reason: 'la lista sigue a la vista');
      await tester.tap(find.byKey(const ValueKey('celular_escribir_codigo')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('El código no es el de la PC.'), findsOneWidget);
      expect(find.text('INGRESAR'), findsNothing);
    });

    testWidgets('sacado desde la tele: lo dice, con lo que queda sin mandar (5-dic-2026)', (tester) async {
      cliente.e = EstadoDelPuesto.sacado;
      await abrir(tester);
      expect(find.byKey(const ValueKey('celular_sacado')), findsOneWidget);
      expect(find.text('Te sacaron desde la tele.'), findsOneWidget);
      expect(find.text('INGRESAR'), findsNothing);
    });

    testWidgets('liberada desde la tele lo dice así', (tester) async {
      cliente.perdio = 1;
      await abrir(tester);
      expect(find.text('La Tele 1 te desvinculó.'), findsOneWidget);
    });

    testWidgets('TU TELE: las teles con quién las ocupa, y DESVINCULARME con un cartel', (tester) async {
      await abrir(tester);
      await tester.tap(find.byKey(const ValueKey('tu_tele_hoja')));
      await tester.pumpAndSettle();
      expect(find.text('Ocupás la Tele 1 desde las 21:40'), findsWidgets);
      expect(find.text('Tele 2 · Caro · desde las 21:40'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('desvincularme')));
      await tester.tap(find.byKey(const ValueKey('desvincularme')));
      await tester.pumpAndSettle();
      expect(find.text('¿Desvincularte de la Tele 1?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('desvincular_no')));
      await tester.pumpAndSettle();
      expect(cliente.desvinculaciones, 0);
      await tester.tap(find.byKey(const ValueKey('desvincularme')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('desvincular_si')));
      await tester.pumpAndSettle();
      expect(cliente.desvinculaciones, 1);
      expect(find.text('Te desvinculaste de la tele.'), findsOneWidget);
    });

    testWidgets('DESVINCULARME con algo sin mandar: lo dice y no se va', (tester) async {
      cliente.desvincularDice = 'Hay 2 cosas sin mandar a la tele: esperá que se manden.';
      await abrir(tester);
      await tester.tap(find.byKey(const ValueKey('tu_tele_hoja')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('desvincularme')));
      await tester.tap(find.byKey(const ValueKey('desvincularme')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('desvincular_si')));
      await tester.pumpAndSettle();
      expect(find.text('Hay 2 cosas sin mandar a la tele: esperá que se manden.'), findsOneWidget);
      expect(cliente.e, EstadoDelPuesto.conectado);
    });

    testWidgets('otra pestaña: USAR ESTA saca a la otra', (tester) async {
      cliente.e = EstadoDelPuesto.otraPestana;
      await abrir(tester);
      expect(find.text('Seguí en esa, o tocá abajo para usar esta.'), findsOneWidget);
      await tester.tap(find.text('USAR ESTA'));
      await tester.pump();
      expect(cliente.pestanasUsadas, 1);
    });

    testWidgets('otra pestaña con algo sin mandar: lo dice (revisión del 2-dic)', (tester) async {
      cliente
        ..e = EstadoDelPuesto.otraPestana
        ..pend = [
          for (final id in ['p1', 'p2'])
            PedidoPendiente(
              PedidoPuerta(id: 'x$id', que: QuePide.ingresar, personaId: id),
              marcado: DateTime.utc(2026, 12, 5, 0, 40),
            ),
        ];
      await abrir(tester);
      expect(find.text('En esta quedaron 2 cosas sin mandar: tocá USAR ESTA para mandarlas.'), findsOneWidget);
    });

    testWidgets('"Las dos": el botón dice que vuelve a tomar las dos (revisión del 2-dic)', (tester) async {
      cliente
        ..miTele = kLasDosTeles
        ..perdio = 1
        ..perdioPor = 'Caro';
      await abrir(tester);
      expect(find.text('RETOMAR LAS DOS'), findsOneWidget);
    });
  });
}
