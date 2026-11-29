import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/recepcion/central/central_puerta.dart';
import 'package:arguello_events/features/recepcion/central/cliente_central.dart';
import 'package:arguello_events/features/recepcion/central/cliente_locutor.dart';
import 'package:arguello_events/features/recepcion/central/salto_a_la_tele_2.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/totem/services/tiempos_a_mano.dart';
import 'package:arguello_events/models/como_lo_nombran.dart';
import 'package:arguello_events/models/invitado.dart';
import 'package:arguello_events/models/silla_puerta.dart';

import 'helpers/celular_de_prueba.dart';

/// **El salto solo a la Tele 2** (29-nov-2026): se apaga la Tele 1, el jefe pasa la Tele 2
/// a principal, y los celulares de las dos escuelas y el locutor vuelven solos, sin
/// escanear: cada celular a su escuela, con su mismo id. Dos centrales de verdad en esta
/// PC, en puertos distintos (en el salón, dos teles con dos direcciones). Nombres
/// inventados.
const _a = 'e0000000-0000-4000-8000-00000000000a';
const _b = 'e0000000-0000-4000-8000-00000000000b';
const _codigo = '4821';
const _codigoLocutor = '7391';

/// La base de una tele, con las dos escuelas.
class _Base implements PuertaDeEstaPc {
  final filas = <String, Invitado>{};
  final ingresos = <(String evento, String id)>[];
  void Function()? alCambiar;

  @override
  Future<ComoLoNombran?> nombresDe(String contratoId) async => null;

  @override
  Future<void> guardarNombres(ComoLoNombran fila) async {}

  void poner(String evento, String id, String nombre, {bool adentro = false}) =>
      filas[id] = Invitado(
        id: id,
        eventoId: evento,
        nombreCompleto: nombre,
        dni: '',
        estadoIngreso: adentro ? EstadoIngreso.ingresado : EstadoIngreso.pendiente,
        updatedAt: adentro ? DateTime.utc(2026, 12, 4, 23) : null,
      );

  PuertaDelEvento lista(String evento) =>
      PuertaDelEvento.particular([for (final f in filas.values) if (f.eventoId == evento) f]);

  @override
  Future<Invitado?> fila(String id) async => filas[id];

  @override
  Future<void> ingresar(String eventoId, PersonaPuerta persona, {required bool saludar}) async {
    ingresos.add((eventoId, persona.id));
    poner(eventoId, persona.id, persona.nombre, adentro: true);
    alCambiar?.call();
  }

  @override
  Future<void> deshacer(String id) async {
    final f = filas[id]!;
    poner(f.eventoId, id, f.nombreCompleto);
    alCambiar?.call();
  }

  @override
  Future<List<SillaPuerta>> sillasDelEvento(String eventoId) async => const [];

  @override
  Future<void> sumarSilla({
    required String eventoId,
    required String contratoId,
    required int mesa,
    required String vale,
    required String anotadoPor,
    String? nota,
  }) async {}

  @override
  Future<void> quitarSilla(String sillaId, {required String por, required String motivo}) async {}

  @override
  Future<void> ponerTiempos(String eventoId, TiemposAMano t, {int? tele}) async {}
}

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

Future<void> _hasta(bool Function() listo, {String que = ''}) async {
  final limite = DateTime.now().add(const Duration(seconds: 8));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: $que');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

_Base _baseDeLaNoche() => _Base()
  ..poner(_a, 'a1', 'CEIBO, JUAN')
  ..poner(_a, 'a2', 'HORNERO, LUCÍA')
  ..poner(_b, 'b1', 'ZORZAL, ANA')
  ..poner(_b, 'b2', 'TALA, PABLO');

/// Una tele principal, como la arma la app: las dos escuelas para elegir y cada una con
/// su lista. [atiendeSinTele]: la escuela de la Tele 1 que se apagó.
Future<(CentralPuerta, int)> _prender(
  _Base base, {
  required String escuela,
  required String codigo,
  String? codigoLocutor,
  String? atiendeSinTele,
  int desde = 0,
}) async {
  final central = CentralPuerta(
    eventoId: escuela,
    codigo: codigo,
    codigoLocutor: codigoLocutor,
    pc: base,
    esTele: true,
  )..ponerEscuelasParaElegir(const [
      EscuelaParaElegir(_a, 'ESCUELA A'),
      EscuelaParaElegir(_b, 'ESCUELA B'),
    ]);
  void avisar() {
    for (final e in central.atiende) {
      central
        ..ponerTitulo(e == _a ? 'ESCUELA A' : 'ESCUELA B', de: e)
        ..ponerPuerta(base.lista(e), de: e)
        ..ponerFilas([for (final f in base.filas.values) if (f.eventoId == e) f], de: e);
    }
  }

  central.alAtender = (_) => avisar();
  base.alCambiar = avisar;
  if (atiendeSinTele != null) central.atenderSinTele(atiendeSinTele);
  avisar();
  final puerto = await central.arrancar(desde: desde, en: InternetAddress.loopbackIPv4);
  return (central, puerto);
}

void main() {
  late _Base base1;
  late _Base base2;
  late CentralPuerta tele1;
  late int puerto1;
  CentralPuerta? tele2;
  var puerto2 = 0;
  var corrida = Duration.zero;
  DateTime reloj() => DateTime.now().add(corrida);
  final abiertos = <CelularDePrueba>[];
  final clientes = <ChangeNotifier>[];

  ClienteCentral celular(_Navegador nav, List<Uri> irA) {
    final c = ClienteCentral(
      servidor: Uri.parse('http://127.0.0.1:$puerto1/'),
      guardado: nav,
      ahora: reloj,
      latido: const Duration(milliseconds: 40),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 40),
      puertosDeLaTele2: () => [puerto2],
      irA: irA.add,
    );
    clientes.add(c);
    return c;
  }

  ClienteLocutor locutor(List<Uri> irA) {
    final c = ClienteLocutor(
      servidor: Uri.parse('http://127.0.0.1:$puerto1/'),
      guardado: _Navegador(),
      ahora: reloj,
      latido: const Duration(milliseconds: 40),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 40),
      puertosDeLaTele2: () => [puerto2],
      irA: irA.add,
    );
    clientes.add(c);
    return c;
  }

  setUp(() async {
    corrida = Duration.zero;
    base1 = _baseDeLaNoche();
    base2 = _baseDeLaNoche();
    (tele1, puerto1) = await _prender(base1, escuela: _a, codigo: _codigo, codigoLocutor: _codigoLocutor);
    tele2 = null;
    puerto2 = 0;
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
    await tele1.cerrar();
    await tele2?.cerrar();
  });

  /// La Tele 2 enganchada a la Tele 1, con la escuela B. Devuelve lo que guardaría
  /// (`CodigoCentral.guardarLosDeLaTele1`): los dos códigos.
  Future<(String, String?)> engancharLaTele2() async {
    final t = await CelularDePrueba.conectarTele(puerto1, evento: _b);
    abiertos.add(t);
    final m = await t.espera('central');
    return (m['codigo'] as String, m['codigoLocutor'] as String?);
  }

  test('la Tele 2 recibe el código del locutor, y la Tele 1 les dice a todos dónde está', () async {
    final juli = await CelularDePrueba.conectar(puerto1, codigo: _codigo, id: 'cel-juli', nombre: 'Juli', tele: 1);
    abiertos.add(juli);
    await juli.espera('puerta');
    expect(juli.tiposLlegados, isNot(contains('respaldo')), reason: 'sin Tele 2, no hay respaldo');
    final (codigo, codigoLocutor) = await engancharLaTele2();
    expect(codigo, _codigo);
    expect(codigoLocutor, _codigoLocutor);
    final r = await juli.espera('respaldo');
    expect(r['dir'], '127.0.0.1');
    expect(tele1.respaldo, '127.0.0.1');
    // Un celular que llega después lo recibe al entrar, y el locutor también.
    final caro = await CelularDePrueba.conectar(puerto1, codigo: _codigo, id: 'cel-caro', nombre: 'Caro', tele: 2);
    abiertos.add(caro);
    expect((await caro.espera('respaldo'))['dir'], '127.0.0.1');
    final l = await CelularDePrueba.conectar(puerto1,
        codigo: _codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
    abiertos.add(l);
    expect((await l.espera('respaldo'))['dir'], '127.0.0.1');
    // Cambiar el código del locutor se lo cuenta a la Tele 2.
    await tele1.cambiarCodigoLocutor('2468');
    final t = abiertos.firstWhere((c) => c.tiposLlegados.contains('central'));
    final nuevo = await t.espera('central');
    expect(nuevo['codigoLocutor'], '2468');
  });

  test('se apaga la Tele 1: cada celular vuelve a su escuela en la Tele 2 y el locutor también, '
      'sin escanear', () async {
    final (codigo, codigoLocutor) = await engancharLaTele2();
    final irJuli = <Uri>[];
    final irCaro = <Uri>[];
    final irLocutor = <Uri>[];
    final juli = celular(_Navegador(), irJuli);
    final caro = celular(_Navegador(), irCaro);
    final loc = locutor(irLocutor);
    await juli.iniciar(codigoDelEnlace: _codigo, teleDelEnlace: '1', nombreDelEnlace: 'Juli');
    await caro.iniciar(codigoDelEnlace: _codigo, teleDelEnlace: '2', nombreDelEnlace: 'Caro');
    await loc.iniciar(codigoDelEnlace: _codigoLocutor);
    // Lo que ve la pantalla del locutor cada vez que se redibuja.
    final loQueVeElLocutor = <bool>[];
    loc.addListener(() => loQueVeElLocutor.add(loc.esperandoALaTele2));
    await _hasta(() => juli.eventoId == _a && caro.eventoId == _b && loc.hayLista, que: 'conectados');
    await _hasta(() => tele1.respaldo != null, que: 'el respaldo');
    await Future<void>.delayed(const Duration(milliseconds: 200));

    // 0:30, se apaga la Tele 1.
    await tele1.cerrar();
    await _hasta(() => !loc.conectado && juli.estado != EstadoDelPuesto.conectado, que: 'el corte');
    expect(juli.esperandoALaTele2, isFalse, reason: 'un corte corto no manda a nadie a otra tele');
    corrida = SaltoALaTele2.espera + const Duration(seconds: 1);
    await _hasta(() => juli.esperandoALaTele2 && caro.esperandoALaTele2 && loc.esperandoALaTele2,
        que: 'esperando a la Tele 2');
    // Y la pantalla del locutor se entera (se redibuja), no solo el cliente.
    await _hasta(() => loQueVeElLocutor.contains(true), que: 'la franja del locutor');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect([...irJuli, ...irCaro, ...irLocutor], isEmpty, reason: 'sin Tele 2 prendida no se va');

    // El jefe aprieta PASAR A PRINCIPAL en la Tele 2: su central, con los códigos de la Tele 1.
    final (central2, p2) = await _prender(base2,
        escuela: _b, codigo: codigo, codigoLocutor: codigoLocutor, atiendeSinTele: _a);
    tele2 = central2;
    puerto2 = p2;

    await _hasta(() => irJuli.isNotEmpty && irCaro.isNotEmpty && irLocutor.isNotEmpty, que: 'el salto');
    // Antes de recargarse, ya estaba conectado a la Tele 2 con su escuela.
    expect(juli.eventoId, _a);
    expect(caro.eventoId, _b);
    // Y su tele dice "Sin tele" (la suya se apagó), no "Tele 2 (apagada)".
    await _hasta(() => juli.teles.any((t) => t.numero == 2 && t.sinTele), que: 'sin tele');
    final j = irJuli.single;
    expect(j.host, '127.0.0.1');
    expect(j.port, p2);
    expect(j.queryParameters['c'], _codigo);
    expect(j.queryParameters['p'], 'Juli');
    expect(j.queryParameters['t'], '2', reason: 'la escuela A en la Tele 2 va "sin tele"');
    expect(j.queryParameters[SaltoALaTele2.marcaDelLink], '1');
    expect(irCaro.single.queryParameters['t'], '1', reason: 'la escuela B es la de la Tele 2');
    expect(irLocutor.single.queryParameters['locutor'], _codigoLocutor);
    expect(irLocutor.single.port, p2);

    // La página nueva, desde la Tele 2: el mismo puesto, y entra sin escanear.
    final idDeJuli = j.queryParameters['id']!;
    final nueva = ClienteCentral(
      servidor: Uri.parse('http://127.0.0.1:$p2/'),
      guardado: _Navegador(),
      latido: const Duration(milliseconds: 40),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 40),
      irA: (_) => fail('ya está en la Tele 2'),
    );
    clientes.add(nueva);
    await nueva.iniciar(
      codigoDelEnlace: j.queryParameters['c'],
      teleDelEnlace: j.queryParameters['t'],
      celularDelEnlace: j.queryParameters['id'],
      nombreDelEnlace: j.queryParameters['p'],
      deLaTele1: true,
    );
    await _hasta(() => nueva.estado == EstadoDelPuesto.conectado && nueva.eventoId == _a,
        que: 'la página nueva, en su escuela');
    expect(nueva.llegoDeLaTele1, isTrue);
    expect(nueva.nombre, 'Juli');
    expect(central2.puestos.map((p) => p.celular), contains(idDeJuli));
    // Es el mismo puesto: la central reemplaza la conexión de la página de antes.
    await _hasta(() => juli.estado == EstadoDelPuesto.otraPestana, que: 'la misma, con el mismo id');
  });

  test('lo marcado sin la Tele 1 se manda a la Tele 2, en su escuela, antes de recargar', () async {
    final (codigo, codigoLocutor) = await engancharLaTele2();
    final irJuli = <Uri>[];
    late ClienteCentral juli;
    int? pendientesAlIrse;
    juli = ClienteCentral(
      servidor: Uri.parse('http://127.0.0.1:$puerto1/'),
      guardado: _Navegador(),
      ahora: reloj,
      latido: const Duration(milliseconds: 40),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 40),
      puertosDeLaTele2: () => [puerto2],
      irA: (u) {
        pendientesAlIrse = juli.pendientes.length;
        irJuli.add(u);
      },
    );
    clientes.add(juli);
    await juli.iniciar(codigoDelEnlace: _codigo, teleDelEnlace: '1', nombreDelEnlace: 'Juli');
    await _hasta(() => juli.eventoId == _a && juli.puerta != null, que: 'la lista');
    await _hasta(() => tele1.respaldo != null);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await tele1.cerrar();
    await _hasta(() => juli.estado != EstadoDelPuesto.conectado, que: 'el corte');
    final juan = juli.puerta!.grupos.expand((g) => [g.titular]).firstWhere((p) => p.id == 'a1');
    await juli.ingresar(juan);
    expect(juli.pendientes, hasLength(1));
    corrida = SaltoALaTele2.espera + const Duration(seconds: 1);
    final (central2, p2) = await _prender(base2,
        escuela: _b, codigo: codigo, codigoLocutor: codigoLocutor, atiendeSinTele: _a);
    tele2 = central2;
    puerto2 = p2;
    await _hasta(() => irJuli.isNotEmpty, que: 'el salto');
    expect(base2.ingresos, [(_a, 'a1')], reason: 'en la escuela A, no en la de la Tele 2');
    expect(pendientesAlIrse, 0, reason: 'recién sin nada por mandar se recarga');
  });

  test('si la Tele 1 vuelve antes, se quedan en la Tele 1', () async {
    await engancharLaTele2();
    final irJuli = <Uri>[];
    final juli = celular(_Navegador(), irJuli);
    await juli.iniciar(codigoDelEnlace: _codigo, teleDelEnlace: '1', nombreDelEnlace: 'Juli');
    await _hasta(() => juli.eventoId == _a);
    await _hasta(() => tele1.respaldo != null);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await tele1.cerrar();
    await _hasta(() => juli.estado != EstadoDelPuesto.conectado);
    corrida = SaltoALaTele2.espera + const Duration(seconds: 1);
    await _hasta(() => juli.esperandoALaTele2);
    (tele1, puerto1) = await _prender(base1,
        escuela: _a, codigo: _codigo, codigoLocutor: _codigoLocutor, desde: puerto1);
    await _hasta(() => juli.estado == EstadoDelPuesto.conectado, que: 'de vuelta en la Tele 1');
    expect(juli.esperandoALaTele2, isFalse);
    expect(irJuli, isEmpty);
  });

  test('sin Tele 2 esa noche no busca otra tele', () async {
    final irJuli = <Uri>[];
    final juli = celular(_Navegador(), irJuli);
    await juli.iniciar(codigoDelEnlace: _codigo, teleDelEnlace: '1', nombreDelEnlace: 'Juli');
    await _hasta(() => juli.eventoId == _a);
    await tele1.cerrar();
    await _hasta(() => juli.estado != EstadoDelPuesto.conectado);
    corrida = const Duration(minutes: 5);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(juli.esperandoALaTele2, isFalse);
    expect(irJuli, isEmpty);
  });

  test('una Tele 2 con otro código (nunca se enganchó): lo dice y sigue buscando, sin pedir el código',
      () async {
    await engancharLaTele2();
    final irJuli = <Uri>[];
    final juli = celular(_Navegador(), irJuli);
    await juli.iniciar(codigoDelEnlace: _codigo, teleDelEnlace: '1', nombreDelEnlace: 'Juli');
    await _hasta(() => juli.eventoId == _a);
    await _hasta(() => tele1.respaldo != null);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await tele1.cerrar();
    await _hasta(() => juli.estado != EstadoDelPuesto.conectado);
    corrida = SaltoALaTele2.espera + const Duration(seconds: 1);
    final (central2, p2) = await _prender(base2, escuela: _b, codigo: '9999', atiendeSinTele: _a);
    tele2 = central2;
    puerto2 = p2;
    await _hasta(() => juli.tele2ConOtroCodigo, que: 'otro código');
    expect(juli.estado, isNot(EstadoDelPuesto.codigoMal), reason: 'su código sigue siendo el de la Tele 1');
    expect(irJuli, isEmpty);
  });

  test('la Tele 2 que tomó la lista ve a la Tele 1 viva y se la devuelve: sus celulares vuelven solos '
      'a la Tele 1 (29-nov)', () async {
    // La página del celular ya servida por la Tele 2 (después del salto), con su respaldo.
    final (central2, p2) = await _prender(base2, escuela: _b, codigo: _codigo, codigoLocutor: _codigoLocutor);
    tele2 = central2;
    central2.anotarQueTomoLaLista(_a);
    final irJuli = <Uri>[];
    final juli = ClienteCentral(
      servidor: Uri.parse('http://127.0.0.1:$p2/'),
      guardado: _Navegador(),
      ahora: reloj,
      latido: const Duration(milliseconds: 40),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 40),
      puertosDeLaTele2: () => [puerto1],
      irA: irJuli.add,
    );
    clientes.add(juli);
    await juli.iniciar(codigoDelEnlace: _codigo, teleDelEnlace: '2', nombreDelEnlace: 'Juli');
    await _hasta(() => juli.eventoId == _a, que: 'en la Tele 2, con su escuela');
    // La Tele 1 nunca se apagó: la Tele 2 se la devuelve y apaga su central.
    central2.devolverLaListaA('127.0.0.1');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await central2.cerrar();
    tele2 = null;
    await _hasta(() => juli.estado != EstadoDelPuesto.conectado, que: 'el corte');
    corrida = SaltoALaTele2.espera + const Duration(seconds: 1);
    await _hasta(() => irJuli.isNotEmpty, que: 'de vuelta a la Tele 1');
    expect(irJuli.single.port, puerto1);
    expect(irJuli.single.queryParameters['c'], _codigo);
  });
}
