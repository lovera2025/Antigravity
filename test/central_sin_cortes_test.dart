// **La central que no se corta** (5-dic-2026, lo que pasó en la Técnica): el jefe abre
// "Sumar un celular" en Recepción, las chicas escanean, y al pasar la tele al TÓTEM la tele
// abría otra central con otro código: a los celulares les quedaba "El código no es el de la
// PC". Ahora la central es una sola por noche y ninguna pantalla la apaga ni la reinicia:
// - de Recepción al TÓTEM, en el lugar: el mismo servidor, el mismo código, nadie se corta;
// - salir del TÓTEM y volver a "Sumar un celular": entran más chicas a la misma central;
// - todas ven lo que marca cualquiera al instante, y el chat es uno solo;
// - en la tele saluda solo la que la tomó (TU TELE o el QR de la tele);
// - desde la tele se saca a un celular viejo: no vuelve solo, y lo que tenía sin mandar
//   llega una sola vez cuando vuelve a escanear.
//
// Los celulares de verdad (`ClienteCentral`) contra la central de verdad (`CentralDeLaPuerta`),
// por la red de esta PC (solo 127.0.0.1), con Recepción en memoria.
import 'dart:async';
import 'dart:io';

import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/eventos/repositories/contratos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/sillas_reparto_repository.dart';
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/central/central_puerta.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/ocupacion_de_las_teles.dart';
import 'package:arguello_events/features/recepcion/central/pedidos_de_la_puerta.dart';
import 'package:arguello_events/features/recepcion/chat/mensaje_de_puesto.dart';
import 'package:arguello_events/features/recepcion/providers/recepcion_provider.dart';
import 'package:arguello_events/features/recepcion/repositories/como_lo_nombran_repository.dart';
import 'package:arguello_events/features/recepcion/repositories/invitados_repository.dart';
import 'package:arguello_events/features/recepcion/repositories/sillas_puerta_repository.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/tele/modo_tele.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/celular_de_prueba.dart';
import 'helpers/central_en_memoria.dart';
import 'helpers/puerta_en_memoria.dart';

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

/// La Tele 1 que arranca no ve a ninguna otra por el wifi.
class _NadieMas extends BuscaCentral {
  _NadieMas(String eventoId) : super(eventoId: eventoId);
  @override
  Future<void> buscar(void Function(DondeEstaLaCentral) encontrada) async {}
  @override
  void parar() {}
}

Future<void> _hasta(bool Function() listo, [String que = '']) async {
  final limite = DateTime.now().add(const Duration(seconds: 5));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) throw TimeoutException('no pasó: $que');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

const _juan = 'c1000000-0000-4000-8000-000000000001';

void main() {
  group('la central del equipo, de Recepción al TÓTEM y de vuelta', () {
    late PuertaEnMemoria puerta;
    late ProviderContainer container;
    final codigosPedidos = <String>[];
    final guardados = <(String, String, String?)>[];
    final clientes = <ClienteCentral>[];

    /// Cada estado por el que pasó cada celular, desde que se conectó.
    final estados = <String, List<EstadoDelPuesto>>{};

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await ModoTeleGuardado.cargar();
      codigosPedidos.clear();
      guardados.clear();
      estados.clear();
      puerta = PuertaEnMemoria(
        SupabaseClient('http://localhost:1', 'anon-de-test'),
        alumnos: [
          alumnoDePrueba(_juan, 'CEIBO, JUAN'),
          alumnoDePrueba('c1000000-0000-4000-8000-000000000002', 'ULMO, CELIA'),
          alumnoDePrueba('c1000000-0000-4000-8000-000000000003', 'TALA, ROSA'),
          alumnoDePrueba('c1000000-0000-4000-8000-000000000004', 'PINO, ANA'),
        ],
      );
      container = ProviderContainer(overrides: [
        eventosActivosProvider.overrideWith((ref) async => [eventoDePrueba(eventoMasivo, 'masivo')]),
        invitadosRepositoryProvider.overrideWithValue(puerta.invitados),
        contratosRepositoryProvider.overrideWithValue(puerta.contratos),
        sillasRepartoRepositoryProvider.overrideWithValue(puerta.sillas),
        sillasPuertaRepositoryProvider.overrideWithValue(puerta.sillasPuerta),
        comoLoNombranRepositoryProvider.overrideWithValue(puerta.comoLoNombran),
        barraDelJefeProvider.overrideWithValue(puerta.barra),
        syncEngineProvider.overrideWithValue(puerta.motor),
        connectivityServiceProvider.overrideWithValue(puerta.conexion),
        escuchaCentralProvider.overrideWithValue(InternetAddress.loopbackIPv4),
        puertoCentralProvider.overrideWithValue(0),
        direccionesDeEstaPcProvider.overrideWithValue(() async => ['192.168.0.10']),
        // El de Recepción es por escuela; el de la tele, por noche: distintos, como en la app.
        codigoCentralProvider.overrideWithValue((clave) async {
          codigosPedidos.add(clave);
          return clave.startsWith('tele-') ? '2222' : '1111';
        }),
        guardarCodigosCentralProvider.overrideWithValue((clave, codigo, locutor) async {
          guardados.add((clave, codigo, locutor));
        }),
        paginaDelCelularProvider.overrideWithValue(null),
        relojDeLaCentralProvider.overrideWithValue(() => DateTime(2026, 12, 4, 22)),
        buscaLaOtraTele1Provider.overrideWithValue(_NadieMas.new),
        esperaParaVerLaOtraTele1Provider.overrideWith((ref) => Duration.zero),
      ]);
    });

    tearDown(() async {
      for (final c in clientes) {
        c.dispose();
      }
      clientes.clear();
      await container.read(centralDeLaPuertaProvider.notifier).apagar();
      container.dispose();
    });

    CentralDeLaPuerta central() => container.read(centralDeLaPuertaProvider.notifier);
    EstadoCentral estado() => container.read(centralDeLaPuertaProvider);

    /// Una chica que escanea el QR que está a la vista (el de Recepción o el de la tele).
    Future<ClienteCentral> escanea(String nombre, {_Navegador? navegador, String? tele}) async {
      final e = estado();
      final c = ClienteCentral(
        servidor: Uri.parse('http://127.0.0.1:${e.puerto}/'),
        guardado: navegador ?? _Navegador(),
        latido: const Duration(milliseconds: 40),
        silencioMaximo: const Duration(seconds: 2),
        pausa: const Duration(milliseconds: 40),
      );
      clientes.add(c);
      final lista = estados[nombre] = [];
      c.addListener(() {
        if (lista.isEmpty || lista.last != c.estado) lista.add(c.estado);
      });
      await c.iniciar(
        codigoDelEnlace: e.codigo,
        nombreDelEnlace: nombre,
        teleDelEnlace: tele,
        tomar: tele != null,
        escaneo: true,
      );
      await _hasta(() => c.estado == EstadoDelPuesto.conectado && c.puerta != null, 'la lista de $nombre');
      return c;
    }

    PersonaPuerta persona(ClienteCentral c, String nombre) =>
        c.puerta!.personas.firstWhere((p) => p.nombre == nombre);

    /// Que ningún celular haya salido de "conectado" desde que se conectó.
    void nadieSeCorto() {
      for (final e in estados.entries) {
        final desde = e.value.skipWhile((x) => x != EstadoDelPuesto.conectado).toSet();
        expect(desde, {EstadoDelPuesto.conectado}, reason: '${e.key} no se tiene que cortar: ${e.value}');
      }
    }

    test('de Recepción al TÓTEM: la misma central, el mismo código, nadie se corta, y todas ven '
        'lo que marca cualquiera al instante', () async {
      await central().prender(eventoMasivo);
      expect(estado().codigo, '1111');
      final puerto = estado().puerto;
      final juli = await escanea('Juli');
      final caro = await escanea('Caro');
      expect(juli.central, 'la PC');
      // Juli marca y Caro lo ve.
      await juli.ingresar(persona(juli, 'CEIBO, JUAN'));
      await _hasta(() => persona(caro, 'CEIBO, JUAN').ingresado, 'Caro ve a CEIBO adentro');

      // El jefe pasa la tele al TÓTEM.
      await central().prender(eventoMasivo, comoTele: true);
      expect(estado().esTele, isTrue);
      expect(estado().codigo, '1111', reason: 'el mismo código: nadie vuelve a escanear');
      expect(estado().puerto, puerto, reason: 'el mismo servidor');
      expect(codigosPedidos, [eventoMasivo], reason: 'no se sacó otro código para la noche');
      expect(guardados.single.$1, 'tele-2026-12-04');
      expect(guardados.single.$2, '1111');
      await _hasta(
        () => juli.central == 'la Tele 1' && caro.central == 'la Tele 1' && juli.teles.isNotEmpty && caro.teles.isNotEmpty,
        'las dos saben que la central es la Tele 1',
      );
      nadieSeCorto();
      expect(juli.tele, isNull, reason: 'sin tele elegida: ven "ELEGÍ TU TELE"');

      // Caro marca sin tener la tele: entra y Juli lo ve, pero ninguna tele lo saluda.
      await caro.ingresar(persona(caro, 'ULMO, CELIA'));
      await _hasta(() => persona(juli, 'ULMO, CELIA').ingresado, 'Juli ve a ULMO adentro');
      final deCaro = central().bienvenidaDe(eventoMasivo, persona(caro, 'ULMO, CELIA').id)!;
      expect(seSaludaEnLaTele(deCaro, miTele: 1), isFalse);

      // Juli toma la tele con TU TELE: lo suyo se saluda; Caro sigue conectada, sin cartel.
      await juli.elegirTele(1);
      await _hasta(() => juli.laOcupo(1), 'Juli tiene la Tele 1');
      expect(estado().ocupadas[1]!.nombre, 'Juli');
      // Queda guardado en la tele, como cualquier noche: reiniciada, sigue siendo de Juli.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await OcupacionGuardada.leer('tele-2026-12-04'))?.de(1)?.nombre, 'Juli');
      await juli.ingresar(persona(juli, 'TALA, ROSA'));
      await _hasta(() => persona(caro, 'TALA, ROSA').ingresado, 'Caro ve a TALA adentro');
      final deJuli = central().bienvenidaDe(eventoMasivo, persona(juli, 'TALA, ROSA').id)!;
      expect(seSaludaEnLaTele(deJuli, miTele: 1), isTrue);
      expect(caro.teleQuePerdio, isNull);
      nadieSeCorto();
    });

    test('salir del TÓTEM y abrir "Sumar un celular": la central de la tele sigue, entran más '
        'chicas a la misma, comparten el chat, y volver al TÓTEM no reinicia nada', () async {
      await central().prender(eventoMasivo, comoTele: true);
      final codigo = estado().codigo;
      final puerto = estado().puerto;
      final juli = await escanea('Juli', tele: '1');
      await _hasta(() => juli.laOcupo(1));

      // Sale del tótem (la central no se apaga) y en Recepción abre "Sumar un celular".
      await central().prender(eventoMasivo);
      expect(estado().esTele, isTrue, reason: 'la de la tele no se baja a la de Recepción');
      expect(estado().codigo, codigo);
      expect(estado().puerto, puerto);
      final caro = await escanea('Caro');
      expect(caro.central, 'la Tele 1');
      expect(juli.laOcupo(1), isTrue, reason: 'Juli sigue con su tele');

      // El chat es uno solo.
      caro.chat.mandar('¿Alguien vio a la familia CEIBO?', kTodos);
      await _hasta(
        () => juli.chat.de(kTodos).any((m) => m.texto == '¿Alguien vio a la familia CEIBO?'),
        'a Juli le llega el mensaje de Caro',
      );

      // Vuelve al TÓTEM: nada se reinicia.
      await central().prender(eventoMasivo, comoTele: true);
      expect(estado().codigo, codigo);
      expect(estado().puerto, puerto);
      await caro.ingresar(persona(caro, 'PINO, ANA'));
      await _hasta(() => persona(juli, 'PINO, ANA').ingresado);
      nadieSeCorto();
    });

    test('SACAR desde la tele: sale de la lista, no vuelve solo (tampoco con la tele '
        'reiniciada), y lo que tenía sin mandar llega una sola vez cuando escanea', () async {
      await central().prender(eventoMasivo, comoTele: true);
      final juli = await escanea('Juli');
      final navCaro = _Navegador();
      final caro = await escanea('Caro', navegador: navCaro);
      await _hasta(() => estado().puestos.where((p) => p.conectado).length == 2);

      expect(central().sacarCelular(caro.celular), isTrue);
      await _hasta(() => caro.estado == EstadoDelPuesto.sacado, 'a Caro le dice que la sacaron');
      expect(estado().puestos.map((p) => p.nombre), ['Juli']);
      expect(await SacadosGuardados.leer('tele-2026-12-04'), {caro.celular});

      // Se vuelve a conectar sola: no entra.
      caro.reconectar();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(caro.estado, EstadoDelPuesto.sacado);
      expect(estado().puestos.map((p) => p.nombre), ['Juli']);

      // Marca afuera: queda guardado en su celular.
      await caro.ingresar(persona(caro, 'PINO, ANA'));
      expect(caro.pendientes, hasLength(1));

      // Vuelve a escanear: entra, y lo pendiente llega una sola vez.
      caro.dispose();
      clientes.remove(caro);
      final otraVez = await escanea('Caro', navegador: navCaro);
      await _hasta(() => persona(juli, 'PINO, ANA').ingresado, 'Juli ve a PINO adentro');
      await _hasta(() => otraVez.pendientes.isEmpty);
      final id = persona(juli, 'PINO, ANA').id;
      final veces = puerta.invitados.creados.where((x) => x == id).length +
          puerta.invitados.marcados.where((x) => x == id).length;
      expect(veces, 1, reason: 'no se duplica');
      expect(await SacadosGuardados.leer('tele-2026-12-04'), isEmpty);
    });

    test('un sacado no vuelve solo aunque la tele se reinicie esa noche', () async {
      await central().prender(eventoMasivo, comoTele: true);
      final navCaro = _Navegador();
      final caro = await escanea('Caro', navegador: navCaro);
      central().sacarCelular(caro.celular);
      await _hasta(() => caro.estado == EstadoDelPuesto.sacado);
      // La tele se reinicia (se apaga y se vuelve a prender esa noche).
      await central().apagar();
      await central().prender(eventoMasivo, comoTele: true);
      final c = ClienteCentral(
        servidor: Uri.parse('http://127.0.0.1:${estado().puerto}/'),
        guardado: navCaro,
        latido: const Duration(milliseconds: 40),
        silencioMaximo: const Duration(seconds: 2),
        pausa: const Duration(milliseconds: 40),
      );
      clientes.add(c);
      await c.iniciar(); // sin escanear: lo guardado en su navegador
      await _hasta(() => c.estado == EstadoDelPuesto.sacado, 'sigue afuera');
    });

    test('SACAR LOS QUE NO ESTÁN: solo los sin señal', () async {
      await central().prender(eventoMasivo, comoTele: true);
      await escanea('Juli');
      final vieja = await escanea('Prueba vieja');
      await _hasta(() => estado().puestos.where((p) => p.conectado).length == 2);
      vieja.dispose();
      clientes.remove(vieja);
      await _hasta(() => estado().puestos.any((p) => p.nombre == 'Prueba vieja' && !p.conectado));
      expect(central().sacarLosQueNoEstan(), 1);
      expect(estado().puestos.map((p) => p.nombre), ['Juli']);
    });

    test('DESVINCULARME sale de la lista, también con la central de Recepción', () async {
      await central().prender(eventoMasivo);
      await escanea('Juli');
      final caro = await escanea('Caro');
      await _hasta(() => estado().puestos.length == 2);
      expect(await caro.desvincularme(), isNull);
      await _hasta(() => estado().puestos.map((p) => p.nombre).toList().join() == 'Juli', 'Caro ya no está');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(estado().puestos.map((p) => p.nombre), ['Juli'], reason: 'no vuelve como "sin señal"');
    });
  });

  group('el celular nunca queda a ciegas', () {
    late PcEnMemoria pc;
    late CentralPuerta central;
    late int puerto;
    final clientes = <ClienteCentral>[];

    Future<CentralPuerta> abrir({int desde = 0, String codigo = '4821', bool conLista = true}) async {
      final c = CentralPuerta(eventoId: eventoDeLaCentral, codigo: codigo, pc: pc);
      puerto = await c.arrancar(desde: desde, en: InternetAddress.loopbackIPv4);
      if (conLista) c.ponerPuerta(pc.lista());
      pc.alCambiar = () => c.ponerPuerta(pc.lista());
      return c;
    }

    Future<ClienteCentral> conectado() async {
      final c = ClienteCentral(
        servidor: Uri.parse('http://127.0.0.1:$puerto/'),
        guardado: _Navegador(),
        latido: const Duration(milliseconds: 40),
        silencioMaximo: const Duration(seconds: 2),
        pausa: const Duration(milliseconds: 40),
      );
      clientes.add(c);
      await c.iniciar(codigoDelEnlace: '4821', nombreDelEnlace: 'Juli', escaneo: true);
      await _hasta(() => c.estado == EstadoDelPuesto.conectado && c.puerta != null);
      return c;
    }

    setUp(() async {
      pc = PcEnMemoria()
        ..filas['p1'] = filaDePrueba('p1', 'PÉREZ, JUAN')
        ..filas['p2'] = filaDePrueba('p2', 'ACOSTA, LUCÍA');
      central = await abrir();
    });

    tearDown(() async {
      for (final c in clientes) {
        c.dispose();
      }
      clientes.clear();
      await central.cerrar();
    });

    test('la central de Recepción que pasa a ser la de la tele, sola (sin el programa alrededor): '
        'el celular no se corta y se entera al momento de que es la Tele 1', () async {
      final juli = await conectado();
      expect(juli.central, 'la PC');
      final estados = <EstadoDelPuesto>[];
      juli.addListener(() => estados.add(juli.estado));
      central.pasarATele();
      await _hasta(() => juli.central == 'la Tele 1' && juli.teles.isNotEmpty, 'sabe que es la Tele 1');
      expect(estados.toSet(), {EstadoDelPuesto.conectado}, reason: 'no se cortó');
      expect(central.esTele, isTrue);
    });

    test('con el código cambiado sigue viendo la lista, marca, y vuelve sola si la central '
        'vuelve con el de antes', () async {
      final juli = await conectado();
      await central.cambiarCodigo('9999');
      await _hasta(() => juli.estado == EstadoDelPuesto.codigoMal);
      expect(juli.puerta, isNotNull, reason: 'la lista sigue a la vista');
      await juli.ingresar(juli.puerta!.personas.firstWhere((p) => p.id == 'p1'));
      expect(juli.pendientes, hasLength(1));
      // La central vuelve con el código de antes: se reconecta sola y manda lo marcado.
      await central.cambiarCodigo('4821');
      await _hasta(() => juli.estado == EstadoDelPuesto.conectado, 'se reconecta sola');
      await _hasta(() => pc.ingresos.any((i) => i.$1 == 'p1'), 'llega lo marcado');
    });

    test('una central nueva que todavía no tiene la lista: la que llega después vale, aunque '
        'cuente desde 1 (la sesión)', () async {
      final juli = await conectado();
      // Varias listas: el celular va por una versión alta.
      for (var i = 0; i < 4; i++) {
        central.ponerPuerta(pc.lista());
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await central.cerrar();
      // Otra central en el mismo lugar, sin la lista todavía.
      central = await abrir(desde: puerto, conLista: false);
      await _hasta(() => juli.estado == EstadoDelPuesto.conectado);
      pc.filas['p2'] = filaDePrueba('p2', 'ACOSTA, LUCÍA', adentro: true);
      central.ponerPuerta(pc.lista());
      await _hasta(
        () => juli.puerta!.personas.firstWhere((p) => p.id == 'p2').ingresado,
        'la lista nueva le llega aunque su versión sea más baja',
      );
    });
  });

  group('la Tele 2, en la tele que esté', () {
    test('ve los celulares de la puerta y saca uno: no vuelve solo', () async {
      final pc = PcEnMemoria()..filas['p1'] = filaDePrueba('p1', 'PÉREZ, JUAN');
      final central = CentralPuerta(eventoId: eventoDeLaCentral, codigo: '4821', pc: pc, esTele: true);
      final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
      central.ponerPuerta(pc.lista());
      final juli = await CelularDePrueba.conectar(puerto, codigo: '4821', id: 'cel-juli', nombre: 'Juli', tele: 1);
      await juli.espera('puerta');
      final tele2 = await CelularDePrueba.conectarTele(puerto, evento: eventoDeLaCentral);
      await tele2.espera('celulares', cumple: (m) => (m['lista'] as List).any((p) => p['nombre'] == 'Juli'));
      tele2.mandar({'t': 'sacar', 'celular': 'cel-juli'});
      expect(await juli.cerro(), 4004);
      await tele2.espera('celulares', cumple: (m) => (m['lista'] as List).isEmpty);
      expect(central.puestos, isEmpty);
      // Se vuelve a conectar sola, sin escanear: no entra.
      final otraVez = await CelularDePrueba.conectar(puerto, codigo: '4821', id: 'cel-juli', nombre: 'Juli', tele: 1);
      expect(await otraVez.cerro(), 4004);
      await tele2.ws.close();
      await central.cerrar();
    });
  });
}
