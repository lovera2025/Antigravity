import 'dart:convert';
import 'dart:io';

import 'package:arguello_events/features/recepcion/central/central_puerta.dart';
import 'package:arguello_events/features/recepcion/central/pedidos_de_la_puerta.dart';
import 'package:arguello_events/features/recepcion/chat/mensaje_de_puesto.dart';
import 'package:arguello_events/features/recepcion/services/puerta_del_evento.dart';
import 'package:arguello_events/features/totem/services/tiempos_a_mano.dart';
import 'package:arguello_events/models/invitado.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/celular_de_prueba.dart';
import 'helpers/central_en_memoria.dart';
import 'helpers/puerta_en_memoria.dart' show alumnoDePrueba;

/// La central de la puerta de verdad (`CentralPuerta`), escuchando solo en esta
/// PC, con celulares de mentira que se conectan por la red como los de
/// verdad. Lo único en memoria es la base ([PcEnMemoria]).
const _evento = eventoDeLaCentral;
const _codigo = '4821';
final _hora = horaDeLaCentral;

Invitado _fila(String id, String nombre) => filaDePrueba(id, nombre);

void main() {
  late PcEnMemoria pc;
  late CentralPuerta central;
  late int puerto;
  late DateTime ahora;
  final celulares = <CelularDePrueba>[];

  Future<CelularDePrueba> celular({
    String codigo = _codigo,
    String id = 'cel-juli',
    String nombre = 'Juli',
  }) async {
    final c = await CelularDePrueba.conectar(
      puerto,
      codigo: codigo,
      id: id,
      nombre: nombre,
    );
    celulares.add(c);
    return c;
  }

  setUp(() async {
    pc = PcEnMemoria()
      ..filas['p1'] = _fila('p1', 'PÉREZ, JUAN')
      ..filas['p2'] = _fila('p2', 'ACOSTA, LUCÍA');
    ahora = DateTime(2026, 12, 12, 22);
    central = CentralPuerta(
      eventoId: _evento,
      codigo: _codigo,
      pc: pc,
      ahora: () => ahora,
    );
    puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
  });

  tearDown(() async {
    for (final c in celulares) {
      try {
        await c.ws.close();
      } catch (_) {}
    }
    celulares.clear();
    await central.cerrar();
  });

  group('el código', () {
    test('sin el código bueno no entra, y se le dice por qué', () async {
      final c = await celular(codigo: '1111');
      expect((await c.espera('codigo'))['t'], 'codigo');
      expect(await c.cerro(), 4001);
      expect(central.puestos, isEmpty);
    });

    test('cinco errores seguidos lo frenan un minuto, aunque después ponga el '
        'bueno', () async {
      for (var i = 0; i < kErroresDeCodigo; i++) {
        final c = await celular(codigo: '1111');
        expect(await c.cerro(), 4001);
      }
      final frenado = await celular();
      await frenado.espera('espera');
      expect(await frenado.cerro(), 4029);

      ahora = ahora.add(kFrenoPorErrores);
      final despues = await celular();
      // Entró: como la PC todavía no tiene la lista, espera.
      await despues.espera('esperando');
      expect(central.puestos.single.conectado, isTrue);
    });

    test('sin nombre no entra', () async {
      final c = await celular(nombre: '   ');
      await c.espera('nombre');
      expect(await c.cerro(), 4002);
    });

    test('cambiar el código saca a todos; con el viejo ya no entra', () async {
      central.ponerPuerta(pc.lista());
      final juli = await celular();
      await juli.espera('puerta');

      await central.cambiarCodigo('5555');
      await juli.espera('codigo');
      expect(await juli.cerro(), 4001);
      expect(central.puestos, isEmpty);

      final viejo = await celular(id: 'otro');
      expect(await viejo.cerro(), 4001);
      final nuevo = await celular(codigo: '5555', id: 'otro2');
      await nuevo.espera('puerta');
    });
  });

  group('la lista', () {
    test('al entrar recibe la lista de la puerta', () async {
      central.ponerPuerta(pc.lista());
      final c = await celular();
      final m = await c.espera('puerta');
      expect(m['evento'], _evento);
      final lista = PuertaDelEvento.fromJson(
        m['puerta'] as Map<String, dynamic>,
        eventoId: _evento,
      );
      expect(lista.total, 2);
      expect(lista.adentro, 0);
    });

    test('si la PC todavía no la tiene, espera, y le llega apenas está',
        () async {
      final c = await celular();
      await c.espera('esperando');
      central.ponerPuerta(pc.lista());
      await c.espera('puerta');
    });

    test('cada cambio les llega a todos, con quién marcó a cada uno', () async {
      central.ponerPuerta(pc.lista());
      final juli = await celular();
      final pato = await celular(id: 'cel-pato', nombre: 'Pato');
      final v1 = (await juli.espera('puerta'))['v'] as int;
      await pato.espera('puerta');

      await juli.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      central.ponerPuerta(pc.lista());

      for (final c in [juli, pato]) {
        final m = await c.espera('puerta');
        expect(m['v'], greaterThan(v1));
        expect(m['por'], {'p1': 'Juli'});
        final lista = PuertaDelEvento.fromJson(
          m['puerta'] as Map<String, dynamic>,
          eventoId: _evento,
        );
        expect(lista.adentro, 1);
      }
    });
  });

  group('los pedidos', () {
    setUp(() => central.ponerPuerta(pc.lista()));

    test('ingresar: se marca en la PC, se saluda y se contesta', () async {
      final c = await celular();
      final r = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r['ok'], isTrue);
      expect(r['hizo'], 'ingresar');
      expect(r['aviso'], isNull);
      expect(pc.ingresos, [('p1', true)]);
      expect(central.marcas.quien('p1'), 'Juli');
    });

    test('un ingreso que llega tarde se marca sin saludar', () async {
      final c = await celular();
      await c.pedirYEsperar(
        'a1',
        QuePide.ingresar,
        'p1',
        hace: const Duration(minutes: 3),
      );
      expect(pc.ingresos, [('p1', false)]);
    });

    test('un pedido repetido no se hace dos veces, y se contesta igual',
        () async {
      final c = await celular();
      final r1 = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      final r2 = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r2, r1);
      expect(pc.ingresos, hasLength(1));
    });

    test('un pedido viejo repetido no deshace lo que corrigió otro', () async {
      final juli = await celular();
      final pato = await celular(id: 'cel-pato', nombre: 'Pato');
      await juli.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      await pato.pedirYEsperar('b1', QuePide.deshacer, 'p1');
      // A Juli no le llegó la respuesta y lo vuelve a mandar.
      await juli.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(pc.ingresos, hasLength(1));
      expect(pc.filas['p1']!.estadoIngreso, EstadoIngreso.pendiente);
    });

    test('dos celulares ingresan a la misma persona a la vez: entra una vez y '
        'el otro recibe "ya ingresó"', () async {
      pc.demora = const Duration(milliseconds: 80);
      final juli = await celular();
      final pato = await celular(id: 'cel-pato', nombre: 'Pato');
      juli.pedir('a1', QuePide.ingresar, 'p1');
      pato.pedir('b1', QuePide.ingresar, 'p1');
      final rj = await juli.espera('respuesta');
      final rp = await pato.espera('respuesta');

      // Van por dos conexiones: con la PC cargada (la suite entera corriendo)
      // a veces llega primero el de Pato. Gana el que llega primero.
      final ganoJuli = rj['hizo'] == 'ingresar';
      final (gano, perdio) = ganoJuli ? (rj, rp) : (rp, rj);
      final quien = ganoJuli ? 'Juli' : 'Pato';

      expect(pc.ingresos, [('p1', true)]);
      expect(gano['hizo'], 'ingresar');
      expect(perdio['hizo'], 'nada');
      expect(perdio['ok'], isTrue);
      expect(
        perdio['aviso'],
        'PÉREZ, JUAN ya ingresó a las ${horaCorta(_hora)} · $quien.',
      );
    });

    test('deshacer: vuelve a faltar y deja de contarse como de ese puesto',
        () async {
      final c = await celular();
      await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      final r = await c.pedirYEsperar('a2', QuePide.deshacer, 'p1');
      expect(r['hizo'], 'deshacer');
      expect(pc.deshechos, ['p1']);
      expect(central.marcas.quien('p1'), isNull);
    });

    test('la lista que sale apenas se marca ya dice quién lo marcó', () async {
      // Como la base de verdad: avisa el cambio en el momento de marcar.
      pc.alCambiar = () => central.ponerPuerta(pc.lista());
      final pato = await celular(id: 'cel-pato', nombre: 'Pato');
      final juli = await celular();
      await pato.espera('puerta');
      await juli.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      final m = await pato.espera(
        'puerta',
        cumple: (m) => PuertaDelEvento.fromJson(
              m['puerta'] as Map<String, dynamic>,
              eventoId: _evento,
            ).adentro ==
            1,
      );
      expect(m['por'], {'p1': 'Juli'});
    });

    test('si la base falla, no queda anotado quién lo marcó', () async {
      final c = await celular();
      pc.falla = true;
      await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(central.marcas.quien('p1'), isNull);
    });

    test('si la base falla, contesta que no se pudo y no lo guarda: al '
        'reintentarlo se hace', () async {
      final c = await celular();
      pc.falla = true;
      final r1 = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r1['ok'], isFalse);
      expect(pc.ingresos, isEmpty);

      pc.falla = false;
      final r2 = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r2['ok'], isTrue);
      expect(pc.ingresos, [('p1', true)]);
    });

    test('sin lista todavía, contesta que no se pudo (el celular reintenta)',
        () async {
      final sinLista = CentralPuerta(
        eventoId: _evento,
        codigo: _codigo,
        pc: pc,
      );
      final p = await sinLista.arrancar(
        desde: 0,
        en: InternetAddress.loopbackIPv4,
      );
      final c = await CelularDePrueba.conectar(p, codigo: _codigo);
      celulares.add(c);
      final r = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r['ok'], isFalse);
      expect(pc.ingresos, isEmpty);
      await c.irse();
      await sinLista.cerrar();
    });

    test('a quien se sacó de la lista no se lo vuelve a crear', () async {
      final c = await celular();
      // Se eliminó en la PC; la lista nueva todavía no salió.
      pc.filas.remove('p1');
      final r = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r['hizo'], 'nada');
      expect(r['aviso'], 'Esa persona ya no está en la lista de la puerta.');
      expect(pc.ingresos, isEmpty);
    });

    test('lo que no se entiende se ignora y la conexión sigue', () async {
      final c = await celular();
      c.ws
        ..add('no es json')
        ..add(jsonEncode([1, 2]))
        ..add(jsonEncode({'t': 'pedido', 'id': 'z', 'que': 'borrar'}))
        ..add(jsonEncode({'t': 'otra cosa'}));
      final r = await c.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r['id'], 'a1');
      expect(r['ok'], isTrue);
    });

    test('"hola" se contesta (así el celular sabe que sigue conectado)',
        () async {
      final c = await celular();
      c.ws.add(jsonEncode({'t': 'hola'}));
      await c.espera('hola');
    });
  });

  group('los puestos', () {
    setUp(() => central.ponerPuerta(pc.lista()));

    test('se ve quién está conectado y cuántos marcó', () async {
      final juli = await celular();
      await celular(id: 'cel-pato', nombre: 'Pato');
      await juli.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      await juli.pedirYEsperar('a2', QuePide.ingresar, 'p2');

      final puestos = central.puestos;
      expect([for (final p in puestos) p.nombre], ['Juli', 'Pato']);
      expect(puestos.every((p) => p.conectado), isTrue);
      expect(puestos.first.marcados, 2);
      expect(puestos.last.marcados, 0);
    });

    test('al irse queda en la lista, sin señal y con la hora', () async {
      final juli = await celular();
      await juli.espera('puerta');
      final se = central.cambiosDePuestos
          .firstWhere((l) => l.isNotEmpty && !l.single.conectado);
      ahora = ahora.add(const Duration(minutes: 2));
      await juli.irse();
      final puestos = await se.timeout(const Duration(seconds: 5));
      expect(puestos.single.nombre, 'Juli');
      expect(puestos.single.ultimaVez, ahora);
    });

    test('el mismo celular que vuelve reemplaza la conexión vieja', () async {
      final antes = await celular();
      await antes.espera('puerta');
      final despues = await celular();
      await despues.espera('puerta');
      expect(await antes.cerro(), 4003);
      expect(central.puestos, hasLength(1));
      expect(central.puestos.single.conectado, isTrue);

      // Y sigue andando por la nueva.
      final r = await despues.pedirYEsperar('a1', QuePide.ingresar, 'p1');
      expect(r['ok'], isTrue);
    });

    test('al cerrar la central, los celulares se enteran', () async {
      final c = await celular();
      await c.espera('puerta');
      await central.cerrar();
      expect(await c.cerro(), WebSocketStatus.goingAway);
      // Para el tearDown, una nueva que cerrar.
      central = CentralPuerta(eventoId: _evento, codigo: _codigo, pc: pc);
    });
  });

  group('la página del celular', () {
    late Directory pagina;
    late CentralPuerta conPagina;
    late int puertoPagina;
    final cliente = HttpClient();

    setUp(() async {
      pagina = Directory.systemTemp.createTempSync('pagina_celular');
      File('${pagina.path}/index.html').writeAsStringSync('<html>puesto</html>');
      Directory('${pagina.path}/canvaskit').createSync();
      File('${pagina.path}/canvaskit/canvaskit.wasm')
          .writeAsBytesSync([0, 97, 115, 109]);
      File('${pagina.path}/../secreto_central.txt')
          .writeAsStringSync('no se ve');
      conPagina = CentralPuerta(
        eventoId: _evento,
        codigo: _codigo,
        pc: pc,
        paginaDelCelular: pagina,
      );
      puertoPagina =
          await conPagina.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    });

    tearDown(() async {
      await conPagina.cerrar();
      final secreto = File('${pagina.path}/../secreto_central.txt');
      if (secreto.existsSync()) secreto.deleteSync();
      pagina.deleteSync(recursive: true);
    });

    Future<HttpClientResponse> pedir(String camino, {String metodo = 'GET'}) async {
      final r = await cliente.openUrl(
        metodo,
        Uri.parse('http://127.0.0.1:$puertoPagina$camino'),
      );
      return r.close();
    }

    test('la dirección sola abre la página, y se pide de nuevo cada vez',
        () async {
      final r = await pedir('/');
      expect(r.statusCode, 200);
      expect(r.headers.contentType?.mimeType, 'text/html');
      expect(r.headers.value(HttpHeaders.cacheControlHeader), 'no-cache');
      expect(await utf8.decodeStream(r), '<html>puesto</html>');

      // Con el código en el enlace del QR, también.
      final q = await pedir('/?c=4821');
      expect(q.statusCode, 200);
      await q.drain<void>();
    });

    test('el motor de dibujo va como wasm y se guarda en el celular', () async {
      final r = await pedir('/canvaskit/canvaskit.wasm');
      expect(r.statusCode, 200);
      expect(r.headers.contentType?.mimeType, 'application/wasm');
      expect(r.headers.value(HttpHeaders.cacheControlHeader), 'max-age=86400');
      await r.drain<void>();
    });

    test('no se puede salir de la carpeta ni pedir lo que no está', () async {
      for (final camino in [
        '/%2E%2E/secreto_central.txt',
        '/canvaskit/%2E%2E/%2E%2E/secreto_central.txt',
        '/x%5C..%5C..%5Csecreto_central.txt',
        '/C:%5CWindows%5Cwin.ini',
        '/no_existe.js',
      ]) {
        final r = await pedir(camino);
        expect(r.statusCode, 404, reason: camino);
        await r.drain<void>();
      }
    });

    test('solo se lee: lo demás no se acepta', () async {
      final r = await pedir('/', metodo: 'POST');
      expect(r.statusCode, 405);
      await r.drain<void>();
    });

    test('sin página (no está instalada) no hay nada que ver', () async {
      final r = await HttpClient()
          .getUrl(Uri.parse('http://127.0.0.1:$puerto/'))
          .then((q) => q.close());
      expect(r.statusCode, 404);
      await r.drain<void>();
    });
  });
  group('las sillas de la noche', () {
    const juli = 'c1000000-0000-4000-8000-000000000001';
    late String titular;

    setUp(() {
      // Un masivo: PÉREZ, JULIANA en la mesa 12 con 1 silla del contrato. Le
      // entra una sola más.
      pc.filas.clear();
      pc.alumnos.add(
        alumnoDePrueba(juli, 'PÉREZ, JULIANA', mesas: [12], sillas: 1),
      );
      central.ponerPuerta(pc.lista());
      pc.alCambiar = () => central.ponerPuerta(pc.lista());
      titular = pc.lista().grupos.single.titular.id;
    });

    test('dos celulares suman a una familia con un lugar: entra una, el otro '
        'recibe que ya está en el tope', () async {
      pc.demora = const Duration(milliseconds: 80);
      final c1 = await celular();
      final c2 = await celular(id: 'cel-pato', nombre: 'Pato');
      c1.pedir('s1', QuePide.sumarSilla, titular,
          silla: const DatosSilla(mesa: 12, vale: '1 0012'));
      c2.pedir('s2', QuePide.sumarSilla, titular,
          silla: const DatosSilla(mesa: 12, vale: '2 0040'));
      final r1 = await c1.espera('respuesta');
      final r2 = await c2.espera('respuesta');
      final hechas = [r1, r2].where((r) => r['hizo'] == 'sumarSilla').toList();
      final nada = [r1, r2].where((r) => r['hizo'] == 'nada').toList();
      expect(hechas, hasLength(1));
      expect(nada.single['aviso'],
          'PÉREZ, JULIANA ya no puede agregar: 2 extra por mesa. Una silla suelta, sí.');
      expect(pc.sillas, hasLength(1));
    });

    test('la lista que sale lleva la silla con el vale y quién la anotó',
        () async {
      final c = await celular();
      await c.espera('puerta');
      final r = await c.pedirYEsperar('s1', QuePide.sumarSilla, titular,
          silla: const DatosSilla(mesa: 12, vale: '1 0012', nota: 'la abuela'));
      expect(r['hizo'], 'sumarSilla');
      expect(r['mesa'], 12);
      final m = await c.espera('puerta', cumple: (m) {
        final g = (m['puerta']['grupos'] as List).single as Map;
        return g['movimientos'] != null;
      });
      final lista = PuertaDelEvento.fromJson(
        m['puerta'] as Map<String, dynamic>,
        eventoId: _evento,
      );
      final s = lista.grupos.single.movimientos.single;
      expect(s.vale, '1-12');
      expect(s.anotadoPor, 'Juli');
      expect(s.nota, 'la abuela');
      expect(lista.grupos.single.sillasPorMesa.puedeAgregar, isFalse);
      expect(lista.conteoDeLaNoche.texto, 'Esta noche: 1 silla sumada · vale 1-12');
    });

    test('quitar con motivo deja la silla tachada, con quién y por qué',
        () async {
      final c = await celular(nombre: 'Pato', id: 'cel-pato');
      await c.pedirYEsperar('s1', QuePide.sumarSilla, titular,
          silla: const DatosSilla(vale: '1 0012'));
      final sinMotivo = await c.pedirYEsperar('q1', QuePide.quitarSilla, titular,
          silla: DatosSilla(sillaId: pc.sillas.single.id));
      expect(sinMotivo['hizo'], 'nada');
      expect(sinMotivo['aviso'], 'Decí por qué se quita.');
      final r = await c.pedirYEsperar('q2', QuePide.quitarSilla, titular,
          silla: DatosSilla(
              sillaId: pc.sillas.single.id, motivo: 'devolvieron el vale'));
      expect(r['hizo'], 'quitarSilla');
      final s = pc.sillas.single;
      expect(s.vigente, isFalse);
      expect(s.quitadaPor, 'Pato');
      expect(s.quitadaMotivo, 'devolvieron el vale');
    });

    test('si la base falla, no se anota y el celular puede volver a mandarla',
        () async {
      final c = await celular();
      pc.falla = true;
      final r = await c.pedirYEsperar('s1', QuePide.sumarSilla, titular,
          silla: const DatosSilla(vale: '1 0012'));
      expect(r['ok'], isFalse);
      pc.falla = false;
      final otra = await c.pedirYEsperar('s1', QuePide.sumarSilla, titular,
          silla: const DatosSilla(vale: '1 0012'));
      expect(otra['hizo'], 'sumarSilla');
      expect(pc.sillas, hasLength(1));
    });
  });

  group('los segundos del tótem', () {
    test('le llegan al celular con la lista, y el celular los puede cambiar',
        () async {
      central.ponerPuerta(pc.lista());
      central.ponerTiempos(TiemposAMano(nombre: 4, camino: 8));
      final c = await celular();
      final m = await c.espera('puerta', cumple: (m) => m['tiempos'] != null);
      expect(TiemposAMano.fromJson(m['tiempos']), TiemposAMano(nombre: 4, camino: 8));

      final r = await c.pedirYEsperar('t1', QuePide.tiemposTotem, '',
          tiempos: TiemposAMano(nombre: 6, camino: 12));
      expect(r['hizo'], 'tiempos');
      expect(pc.tiempos, [TiemposAMano(nombre: 6, camino: 12)]);
    });
  });

  // ── El locutor (28-nov-2026; docs/SPEC_locutor_2026-11-18.md) ─────────────

  group('el locutor', () {
    const codigoLocutor = '7391';

    setUp(() async {
      await central.cerrar();
      pc.alumnos
        ..add(alumnoDePrueba('a0000000-0000-4000-8000-000000000001', 'CEIBO, ANA',
            acomp: ['ULMO, CELIA'], institucion: 'ESCUELA NORMAL', evento: _evento))
        ..add(alumnoDePrueba('a0000000-0000-4000-8000-000000000002', 'SAUCE, PEDRO',
            institucion: 'ESCUELA NORMAL', evento: _evento));
      central = CentralPuerta(
        eventoId: _evento,
        codigo: _codigo,
        codigoLocutor: codigoLocutor,
        pc: pc,
        ahora: () => ahora,
      );
      puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    });

    test('entra con su código; con el de los celulares no; y su código no abre la puerta', () async {
      central.ponerPuerta(pc.lista());
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      final m = await l.espera('locutor');
      expect(central.locutoresConectados, 1);
      final lista = (m['lista'] as List).first as Map;
      expect(lista['n'], 'ESCUELA NORMAL');

      final conElDeLosCelulares =
          await CelularDePrueba.conectar(puerto, codigo: _codigo, id: 'loc-2', nombre: 'Locutor', rol: 'locutor');
      celulares.add(conElDeLosCelulares);
      expect(await conElDeLosCelulares.cerro(), 4001);

      final sinRol = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'cel-x', nombre: 'Juli');
      celulares.add(sinRol);
      expect(await sinRol.cerro(), 4001, reason: 'el QR del locutor no abre la puerta');
      expect(central.puestos, isEmpty);
    });

    test('solo mira la lista: nunca la de la puerta, y su pedido no hace nada', () async {
      central.ponerPuerta(pc.lista());
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      await l.espera('locutor');
      final juli = await celular();
      await juli.espera('puerta');
      final alumno = pc.lista().grupos.first.titular.id;
      l.mandar({'t': 'pedido', 'id': 'x1', 'que': 'ingresar', 'persona': alumno, 'hace': 0});
      l.mandar({'t': 'hola'});
      await l.espera('hola');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(pc.filas.values.where((f) => f.estadoIngreso == EstadoIngreso.ingresado), isEmpty,
          reason: 'el locutor no ingresa a nadie');
      expect(l.tiposLlegados, isNot(contains('puerta')));
      expect(l.tiposLlegados, isNot(contains('respuesta')));
      expect(central.puestos.map((p) => p.nombre), ['Juli'], reason: 'no figura entre los puestos que marcan');
    });

    // ── El locutor en el chat (29-nov-2026) ──

    test('está en el chat: le llegan la historia y los puestos, y los demás lo ven conectado y después apagado', () async {
      central.ponerPuerta(pc.lista());
      final juli = await celular();
      await juli.espera('puerta');
      juli.mandar({
        't': 'chat',
        'm': {'id': 'm0', 'de': 'cel-1', 'deNombre': 'Juli', 'texto': 'Abrimos la puerta', 'hora': ahora.toIso8601String()},
      });
      await juli.espera('chat', cumple: (m) => m['m'] != null);
      juli.darPorMiradoLoQueLlego();

      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      final historia = await l.espera('chat', cumple: (m) => m['todos'] is List);
      expect((historia['todos'] as List).map((m) => (m as Map)['texto']), ['Abrimos la puerta']);
      final suyos = await l.espera('puestos');
      final nombres = [for (final p in suyos['lista'] as List) (p as Map)['nombre']];
      expect(nombres, containsAll(['PC', 'Juli', 'Locutor']));

      final paraJuli = await juli.espera('puestos', cumple: (m) => jsonEncode(m).contains('Locutor'));
      final elLocutor = (paraJuli['lista'] as List).cast<Map>().singleWhere((p) => p['nombre'] == 'Locutor');
      expect(elLocutor['id'], idDelLocutorEnElChat('loc-1'));
      expect(elLocutor['locutor'], true);
      expect(elLocutor['conectado'], true);
      expect(central.puestosDelChat.where((p) => p.locutor).single.conectado, isTrue);

      await l.irse();
      final sinEl = await juli.espera('puestos', cumple: (m) => jsonEncode(m).contains('"conectado":false'));
      final apagado = (sinEl['lista'] as List).cast<Map>().singleWhere((p) => p['nombre'] == 'Locutor');
      expect(apagado['conectado'], false);
      expect(central.locutoresConectados, 0);
    });

    test('chatea: lo suyo llega con su nombre (no el que dice el mensaje) y lo que es para él llega solo a él', () async {
      central.ponerPuerta(pc.lista());
      final llegaronALaPc = <MensajeDePuesto>[];
      central.alLlegarALaPc = llegaronALaPc.add;
      final juli = await celular();
      await juli.espera('puerta');
      final caro = await celular(id: 'cel-2', nombre: 'Caro');
      await caro.espera('puerta');
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      await l.espera('puestos');
      final yo = idDelLocutorEnElChat('loc-1');

      // Juli le escribe al locutor: le llega a él (y a ella), no a Caro ni a la PC.
      juli.mandar({
        't': 'chat',
        'm': {'id': 'm1', 'de': 'cel-1', 'deNombre': 'Juli', 'para': yo, 'texto': 'Nombrá a la 12', 'hora': ahora.toIso8601String()},
      });
      final alLocutor = await l.espera('chat', cumple: (m) => m['m'] != null);
      expect((alLocutor['m'] as Map)['texto'], 'Nombrá a la 12');
      expect((alLocutor['m'] as Map)['deNombre'], 'Juli');

      // Él contesta haciéndose pasar por otro: la central pone quién es de verdad.
      l.mandar({
        't': 'chat',
        'm': {'id': 'm2', 'de': 'cel-2', 'deNombre': 'Caro', 'para': 'cel-juli', 'texto': 'Ok, la nombro', 'hora': ahora.toIso8601String()},
      });
      final aJuli = await juli.espera('chat', cumple: (m) => (m['m'] as Map?)?['id'] == 'm2');
      expect((aJuli['m'] as Map)['de'], yo);
      expect((aJuli['m'] as Map)['deNombre'], 'Locutor');

      // A todos: les llega a los dos celulares, a la PC y a él.
      l.mandar({
        't': 'chat',
        'm': {'id': 'm3', 'de': 'x', 'deNombre': 'x', 'texto': 'Arranco en 5', 'hora': ahora.toIso8601String()},
      });
      await caro.espera('chat', cumple: (m) => (m['m'] as Map?)?['id'] == 'm3');
      await l.espera('chat', cumple: (m) => (m['m'] as Map?)?['id'] == 'm3');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(caro.tiposLlegados.where((t) => t == 'chat'), hasLength(2),
          reason: 'la historia al entrar y el de todos: lo de Juli con el locutor no');
      expect(llegaronALaPc.map((m) => m.id), ['m3']);
      expect(l.tiposLlegados, isNot(contains('puerta')));
    });

    test('cambiar su código lo saca también del chat', () async {
      central.ponerPuerta(pc.lista());
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      await l.espera('puestos');
      expect(central.puestosDelChat.where((p) => p.locutor), hasLength(1));
      await central.cambiarCodigoLocutor('2468');
      expect(await l.cerro(), 4001);
      expect(central.puestosDelChat.where((p) => p.locutor), isEmpty);
    });

    test('un ingreso no le reenvía la lista; un alumno nuevo sí', () async {
      central.ponerPuerta(pc.lista());
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      await l.espera('locutor');
      final juli = await celular();
      await juli.espera('puerta');
      await juli.pedirYEsperar('a1', QuePide.ingresar, pc.lista().grupos.first.titular.id);
      central.ponerPuerta(pc.lista());
      await juli.espera('puerta');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(l.tiposLlegados.where((t) => t == 'locutor'), hasLength(1));

      pc.alumnos.add(alumnoDePrueba('a0000000-0000-4000-8000-000000000003', 'TALA, LUIS',
          institucion: 'ESCUELA NORMAL', evento: _evento));
      central.ponerPuerta(pc.lista());
      final m = await l.espera('locutor');
      expect(jsonEncode(m['lista']), contains('TALA, LUIS'));
    });

    test('si la PC todavía no tiene la lista, espera, y le llega apenas está', () async {
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      await l.espera('esperando');
      central.ponerPuerta(pc.lista());
      await l.espera('locutor');
    });

    test('cambiar el código de los celulares lo deja; cambiar el suyo lo saca', () async {
      central.ponerPuerta(pc.lista());
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      await l.espera('locutor');
      await central.cambiarCodigo('5555');
      l.mandar({'t': 'hola'});
      await l.espera('hola');
      expect(central.locutoresConectados, 1);
      await central.cambiarCodigoLocutor('2468');
      await l.espera('codigo');
      expect(await l.cerro(), 4001);
      expect(central.locutoresConectados, 0);
      final conElNuevo = await CelularDePrueba.conectar(puerto, codigo: '2468', id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(conElNuevo);
      await conElNuevo.espera('locutor');
    });

    test('la misma página en otra pestaña reemplaza a la vieja (4003)', () async {
      central.ponerPuerta(pc.lista());
      final vieja = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(vieja);
      await vieja.espera('locutor');
      final nueva = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(nueva);
      await nueva.espera('locutor');
      expect(await vieja.cerro(), 4003);
      expect(central.locutoresConectados, 1);
    });

    test('sin código del locutor, nadie entra como locutor', () async {
      await central.cerrar();
      central = CentralPuerta(eventoId: _evento, codigo: _codigo, pc: pc, ahora: () => ahora);
      puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
      final l = await CelularDePrueba.conectar(puerto, codigo: _codigo, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      expect(await l.cerro(), 4001);
    });

    test('al cerrar la central se le corta', () async {
      central.ponerPuerta(pc.lista());
      final l = await CelularDePrueba.conectar(puerto, codigo: codigoLocutor, id: 'loc-1', nombre: 'Locutor', rol: 'locutor');
      celulares.add(l);
      await l.espera('locutor');
      await central.cerrar();
      expect(await l.cerro(), WebSocketStatus.goingAway);
      central = CentralPuerta(eventoId: _evento, codigo: _codigo, pc: pc, ahora: () => ahora);
      puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    });
  });
}
