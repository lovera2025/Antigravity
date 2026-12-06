import 'dart:async';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/utils/uuid_utils.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/subida_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/nube_de_la_subida_en_memoria.dart';

/// **La central sube lo de todas las cajas** (5-dic-2026, después de la Técnica: lo de cada
/// tablet llegó a la nube recién a las 6 de la mañana). Sin cola "de paso": la central
/// compara con la nube. Lo que solo agrega va sin pisar; una caja, solo si la nube no la
/// tiene o la tiene abierta y acá está cerrada; el reparto del jefe, solo si no está.
const _fiesta = 'e0000000-0000-4000-8000-000000000001';
const _otra = 'e0000000-0000-4000-8000-000000000002';

Map<String, Object?> _venta({String evento = _fiesta, String? id, String hora = '2026-12-05T01:00:00.000Z', int total = 3500}) => {
      'id': id ?? UuidUtils.generate(),
      'evento_id': evento,
      'total': total,
      'updated_at': hora,
    };

Map<String, Object?> _caja({
  String? id,
  String? cerrada,
  num? contado,
  num? diferencia,
  String? nota,
  num cambio = 20000,
  String hora = '2026-12-05T01:00:00.000Z',
}) =>
    {
      'id': id ?? UuidUtils.generate(),
      'evento_id': _fiesta,
      'cerrada_at': cerrada,
      'efectivo_contado': contado,
      'diferencia': diferencia,
      'nota_cierre': nota,
      'cambio_inicial': cambio,
      'updated_at': hora,
    };

Map<String, Object?> _reparto({String? id, int arranque = 24, int? aviso, Object activo = 1}) => {
      'id': id ?? UuidUtils.generate(),
      'evento_id': _fiesta,
      'arranque': arranque,
      'aviso': aviso,
      'activo': activo,
      'updated_at': '2026-12-04T20:00:00.000Z',
    };

Map<String, List<Map<String, Object?>>> _filas({
  List<Map<String, Object?>> cajas = const [],
  List<Map<String, Object?>> ventas = const [],
  List<Map<String, Object?>> repartos = const [],
  List<Map<String, Object?>> anulaciones = const [],
}) =>
    {
      'barra_cajas': cajas,
      'barra_ventas': ventas,
      'barra_anulaciones': anulaciones,
      'barra_stock_barras': repartos,
    };

void main() {
  late NubeDeLaSubidaEnMemoria nube;
  late SubidaDeLoDeOtros subida;

  setUp(() {
    nube = NubeDeLaSubidaEnMemoria();
    subida = SubidaDeLoDeOtros(nube: nube);
  });

  group('lo que solo agrega', () {
    test('se sube sin pisar lo que la nube ya tiene; lo que la nube tiene distinto no se confirma', () async {
      // Hasta el 6-dic se confirmaban las dos: "agregar sin pisar" no avisa que no agregó,
      // y la tablet sacaba de su cola una fila que la nube tenía distinta.
      final vieja = _venta(total: 3500);
      final igual = _venta(total: 4000);
      final nueva = _venta();
      nube.yaTiene('barra_ventas', {...vieja, 'total': 999});
      nube.yaTiene('barra_ventas', {...igual});
      final r = await subida.subir(_fiesta, filas: _filas(ventas: [vieja, igual, nueva]), propias: const {});
      expect(nube.de('barra_ventas')[vieja['id']]!['total'], 999, reason: 'sin pisar: la nube no cambia');
      expect(nube.de('barra_ventas')[nueva['id']], isNotNull);
      expect(r.enLaNube.map((e) => e.id).toSet(), {igual['id'], nueva['id']},
          reason: 'la igual ya estaba; la distinta no');
      expect(r.subidas, 1, reason: 'la nube agregó solo la nueva');
      expect(r.sinConfirmar, 1);
      final falta = subida.loQueFalta(filas: _filas(ventas: [vieja, igual, nueva]), propias: const {});
      expect(falta.lasSubeSuTablet, 1);
      expect(falta.nada, isFalse, reason: 'no es "todo en la nube"');
    });

    test('lo que otro equipo pisa en la nube después de subir no se confirma', () async {
      final v = _venta();
      nube.despuesDeGuardar = () => nube.de('barra_ventas')[v['id']]!['total'] = 1;
      final r = await subida.subir(_fiesta, filas: _filas(ventas: [v]), propias: const {});
      // La agregó la nube: confirmada por el alta (la relectura es para las que ya estaban).
      expect(r.enLaNube.map((e) => e.id), [v['id']]);
      final c = _caja(cerrada: '2026-12-05T06:00:00.000Z', contado: 1000);
      nube.despuesDeGuardar = () => nube.de('barra_cajas')[c['id']]!['efectivo_contado'] = 5;
      final r2 = await subida.subir(_fiesta, filas: _filas(cajas: [c]), propias: const {});
      expect(r2.enLaNube, isEmpty, reason: 'se relee lo que quedó: no es lo que se mandó');
    });

    test('lo que este equipo tiene en su cola no se sube ni se confirma: lo sube su motor', () async {
      final mia = _venta();
      final deOtra = _venta();
      final r = await subida.subir(_fiesta, filas: _filas(ventas: [mia, deOtra]), propias: {mia['id'] as String});
      expect(nube.de('barra_ventas').keys, [deOtra['id']]);
      expect(r.enLaNube.map((e) => e.id), isNot(contains(mia['id'])));
    });

    test('en tandas: 450 ventas son tres pedidos', () async {
      final ventas = [for (var i = 0; i < 450; i++) _venta()];
      await subida.subir(_fiesta, filas: _filas(ventas: ventas), propias: const {});
      expect(nube.pedidos, ['agregar barra_ventas 200', 'agregar barra_ventas 200', 'agregar barra_ventas 50']);
      expect(nube.de('barra_ventas'), hasLength(450));
    });

    test('la segunda vuelta no manda nada; lo nuevo, sí', () async {
      final ventas = [_venta(), _venta()];
      await subida.subir(_fiesta, filas: _filas(ventas: ventas), propias: const {});
      nube.pedidos.clear();
      final r = await subida.subir(_fiesta, filas: _filas(ventas: ventas), propias: const {});
      expect(nube.pedidos, isEmpty);
      expect(r.subidas, 0);
      final otra = _venta();
      await subida.subir(_fiesta, filas: _filas(ventas: [...ventas, otra]), propias: const {});
      expect(nube.pedidos, ['agregar barra_ventas 1']);
    });

    test('si la nube se cae a mitad, lo subido queda confirmado y la próxima vuelta sigue desde ahí', () async {
      final ventas = [for (var i = 0; i < 450; i++) _venta()];
      nube.contestaHasta = 1;
      await expectLater(subida.subir(_fiesta, filas: _filas(ventas: ventas), propias: const {}), throwsA(isA<TimeoutException>()));
      expect(nube.de('barra_ventas'), hasLength(200));
      expect(subida.faltan(filas: _filas(ventas: ventas), propias: const {}), 250);
      nube.contestaHasta = null;
      nube.pedidos.clear();
      await subida.subir(_fiesta, filas: _filas(ventas: ventas), propias: const {});
      expect(nube.pedidos, ['agregar barra_ventas 200', 'agregar barra_ventas 50']);
      expect(nube.de('barra_ventas'), hasLength(450));
      expect(subida.faltan(filas: _filas(ventas: ventas), propias: const {}), 0);
    });
  });

  group('una caja', () {
    test('la nube no la tiene: se sube', () async {
      final c = _caja();
      final r = await subida.subir(_fiesta, filas: _filas(cajas: [c]), propias: const {});
      expect(nube.de('barra_cajas')[c['id']], isNotNull);
      expect(r.enLaNube.single.id, c['id']);
    });

    test('en la nube está abierta y acá cerrada: se sube la cerrada', () async {
      final abierta = _caja();
      nube.yaTiene('barra_cajas', abierta);
      final cerrada = {...abierta, 'cerrada_at': '2026-12-05T06:00:00.000Z', 'efectivo_contado': 120000, 'updated_at': '2026-12-05T06:00:00.000Z'};
      final r = await subida.subir(_fiesta, filas: _filas(cajas: [cerrada]), propias: const {});
      expect(nube.de('barra_cajas')[abierta['id']]!['cerrada_at'], isNotNull);
      expect(nube.de('barra_cajas')[abierta['id']]!['efectivo_contado'], 120000);
      expect(r.enLaNube.single.actualizada, '2026-12-05T06:00:00.000Z');
    });

    test('en la nube está cerrada y acá abierta: no se toca ni se confirma', () async {
      final abierta = _caja();
      nube.yaTiene('barra_cajas', {...abierta, 'cerrada_at': '2026-12-05T06:00:00+00:00', 'efectivo_contado': 120000});
      final r = await subida.subir(_fiesta, filas: _filas(cajas: [abierta]), propias: const {});
      expect(nube.de('barra_cajas')[abierta['id']]!['cerrada_at'], isNotNull, reason: 'la abierta no pisa la cerrada');
      expect(nube.pedidos, ['leer barra_cajas']);
      expect(r.enLaNube, isEmpty);
      expect(r.sinConfirmar, 1);
      // No es de la central (la sube su tablet), **pero no está en la nube así**: no es
      // "todo en la nube" (6-dic-2026; antes contaba como hecha).
      final falta = subida.loQueFalta(filas: _filas(cajas: [abierta]), propias: const {});
      expect(falta.faltan, 0);
      expect(falta.lasSubeSuTablet, 1);
      expect(subida.faltan(filas: _filas(cajas: [abierta]), propias: const {}), 1);
    });

    test('cerrada igual en los dos lados (la fecha y los números escritos distinto): ya está', () async {
      final aca = _caja(cerrada: '2026-12-05T06:00:00.000Z', contado: 120000.0, diferencia: 0, nota: 'Aceptó: Romi');
      nube.yaTiene('barra_cajas', {...aca, 'cerrada_at': '2026-12-05T06:00:00+00:00', 'efectivo_contado': 120000, 'diferencia': 0.0});
      final r = await subida.subir(_fiesta, filas: _filas(cajas: [aca]), propias: const {});
      expect(nube.pedidos, ['leer barra_cajas'], reason: 'no se sube');
      expect(r.enLaNube.single.id, aca['id']);
    });

    test('cerrada en los dos lados pero distinta: no se toca (la tablet la sube)', () async {
      final aca = _caja(cerrada: '2026-12-05T06:00:00.000Z', contado: 120000, nota: 'vieja');
      nube.yaTiene('barra_cajas', {...aca, 'nota_cierre': 'nueva'});
      final r = await subida.subir(_fiesta, filas: _filas(cajas: [aca]), propias: const {});
      expect(nube.de('barra_cajas')[aca['id']]!['nota_cierre'], 'nueva');
      expect(r.enLaNube, isEmpty);
    });

    test('si la caja cambia después (se cierra), se vuelve a mirar', () async {
      final abierta = _caja();
      await subida.subir(_fiesta, filas: _filas(cajas: [abierta]), propias: const {});
      nube.pedidos.clear();
      final cerrada = {...abierta, 'cerrada_at': '2026-12-05T06:00:00.000Z', 'updated_at': '2026-12-05T06:00:00.000Z'};
      await subida.subir(_fiesta, filas: _filas(cajas: [cerrada]), propias: const {});
      expect(nube.pedidos, ['leer barra_cajas', 'poner barra_cajas 1', 'releer barra_cajas'],
          reason: 'después de ponerla se relee: se confirma lo que quedó');
    });
  });

  group('el reparto del jefe', () {
    test('se sube solo si la nube no lo tiene; igual (1 y true) queda confirmado; distinto, no se toca', () async {
      final falta = _reparto();
      final igual = _reparto(arranque: 12);
      final distinto = _reparto(arranque: 30);
      nube.yaTiene('barra_stock_barras', {...igual, 'activo': true});
      nube.yaTiene('barra_stock_barras', {...distinto, 'arranque': 48});
      final r = await subida.subir(_fiesta, filas: _filas(repartos: [falta, igual, distinto]), propias: const {});
      expect(nube.de('barra_stock_barras')[falta['id']], isNotNull);
      expect(nube.de('barra_stock_barras')[distinto['id']]!['arranque'], 48, reason: 'lo del jefe en la nube no se pisa');
      expect(r.enLaNube.map((e) => e.id).toSet(), {falta['id'], igual['id']});
    });
  });

  group('lo que una tablet pregunta, comparado con la nube ahora (6-dic-2026)', () {
    test('igual en la nube: se confirma; distinto, o una tablet de antes sin la fila: no', () async {
      final igual = _venta(total: 3500);
      final distinta = _venta(total: 3500);
      final sinFila = _venta();
      nube.yaTiene('barra_ventas', {...igual, 'updated_at': '2026-12-05T09:00:00+00:00'});
      nube.yaTiene('barra_ventas', {...distinta, 'total': 999});
      nube.yaTiene('barra_ventas', {...sinFila});
      final pedidas = [
        EnLaNube(tabla: 'barra_ventas', id: igual['id'] as String, actualizada: '${igual['updated_at']}', fila: igual),
        EnLaNube(tabla: 'barra_ventas', id: distinta['id'] as String, actualizada: '${distinta['updated_at']}', fila: distinta),
        EnLaNube(tabla: 'barra_ventas', id: sinFila['id'] as String, actualizada: '${sinFila['updated_at']}'),
        EnLaNube(tabla: 'barra_ventas', id: UuidUtils.generate(), actualizada: 'x', fila: _venta()),
      ];
      final ok = await subida.confirmarContraLaNube(pedidas);
      expect(ok.map((e) => e.id), [igual['id']],
          reason: 'la hora de la nube no cuenta; el contenido sí');
    });

    test('una central con una versión anterior no le borra nada a la tablet: la columna nueva '
        'que la nube no tiene igual no se confirma', () async {
      final v = {..._venta(), 'columna_nueva': 'algo'};
      // La central vieja la subió sin la columna: la nube la tiene vacía.
      nube.yaTiene('barra_ventas', {...v, 'columna_nueva': null});
      final ok = await subida.confirmarContraLaNube([
        EnLaNube(tabla: 'barra_ventas', id: v['id'] as String, actualizada: '${v['updated_at']}', fila: v),
      ]);
      expect(ok, isEmpty);
    });

    test('si la nube no contesta, no se confirma nada', () async {
      final v = _venta();
      nube.yaTiene('barra_ventas', v);
      nube.caida = true;
      await expectLater(
        subida.confirmarContraLaNube([
          EnLaNube(tabla: 'barra_ventas', id: v['id'] as String, actualizada: '${v['updated_at']}', fila: v),
        ]),
        throwsA(anything),
      );
    });
  });

  test('lo que una tablet pregunta: solo lo confirmado tal como lo tiene ella', () async {
    final v = _venta(hora: '2026-12-05T01:00:00.000Z');
    final c = _caja(hora: '2026-12-05T01:00:00.000Z');
    await subida.subir(_fiesta, filas: _filas(ventas: [v], cajas: [c]), propias: const {});
    final pedidas = [
      EnLaNube(tabla: 'barra_ventas', id: v['id'] as String, actualizada: '2026-12-05T01:00:00.000Z'),
      // La tablet ya la cerró: la que tiene en la cola es más nueva que la confirmada.
      EnLaNube(tabla: 'barra_cajas', id: c['id'] as String, actualizada: '2026-12-05T06:00:00.000Z'),
      EnLaNube(tabla: 'barra_ventas', id: UuidUtils.generate(), actualizada: '2026-12-05T01:00:00.000Z'),
    ];
    expect(subida.confirmadasDe(pedidas), [pedidas.first]);
  });

  test('EnLaNube viaja y vuelve igual; lo que no se entiende se deja afuera', () {
    const e = EnLaNube(tabla: 'barra_ventas', id: 'a0000000-0000-4000-8000-000000000001', actualizada: 'x');
    expect(EnLaNube.listaDe([e.toJson(), {'tabla': 'barra_costos', 'id': e.id}, {'tabla': 'barra_ventas', 'id': 'corto'}, 3]), [e]);
  });

  group('el subidor', () {
    late BarraEnMemoria central;
    late MarcaDeLoDeOtrosEnMemoria marca;
    late bool hayInternet;
    late SubidorDeLoDeOtros subidor;

    setUp(() {
      central = BarraEnMemoria()..equipo = 'notebook';
      marca = MarcaDeLoDeOtrosEnMemoria();
      hayInternet = true;
      subidor = SubidorDeLoDeOtros(
        barra: central,
        nube: nube,
        marca: marca,
        hayInternet: () => hayInternet,
        demora: const Duration(milliseconds: 10),
        esperas: const [Duration(milliseconds: 30)],
        esperaConLaNubeCaida: const Duration(milliseconds: 30),
      );
    });

    tearDown(() => subidor.cerrar());

    Future<void> hasta(bool Function() listo, {String? que}) async {
      final limite = DateTime.now().add(const Duration(seconds: 3));
      while (!listo()) {
        if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    Future<CajaYVenta> llegaDeUnaTablet() async {
      final tablet = BarraEnMemoria()..equipo = 'tablet-1';
      final caja = await tablet.abrirCaja(eventoId: _fiesta, operadorId: 'op', operadorNombre: 'Marta', numeroCaja: 1);
      final venta = await tablet.vender(
        caja: caja,
        renglones: [RenglonVenta(productoId: 'p', nombre: 'Cerveza lata', precio: 3500, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 3500,
        quien: 'Marta',
      );
      await central.guardarDeOtroEquipo('barra_cajas', caja.toMap());
      await central.guardarDeOtroEquipo('barra_ventas', venta.toMap());
      return (caja: caja.id, venta: venta.id);
    }

    test('llega algo de una tablet: se anota, se sube, se desanota y avisa', () async {
      final subio = <String>[];
      final escucha = subidor.subio.listen(subio.add);
      final r = await llegaDeUnaTablet();
      subidor.pedir(_fiesta);
      expect(await marca.fiestas(), {_fiesta}, reason: 'anotado antes de subir: sobrevive a un reinicio');
      await hasta(() => subidor.estadoDe(_fiesta)?.todoEnLaNube == true && subio.isNotEmpty);
      expect(nube.de('barra_ventas').keys, [r.venta]);
      expect(nube.de('barra_cajas').keys, [r.caja]);
      expect(await marca.fiestas(), isEmpty);
      expect(subidor.estadoDe(_fiesta)!.enPalabras, 'Lo de las cajas: todo en la nube');
      await escucha.cancel();
    });

    test('sin internet queda anotado y lo dice; al volver internet, sube', () async {
      hayInternet = false;
      await llegaDeUnaTablet();
      subidor.pedir(_fiesta);
      await hasta(() => subidor.estadoDe(_fiesta)?.sinNube == true);
      expect(subidor.estadoDe(_fiesta)!.faltan, 2);
      expect(subidor.estadoDe(_fiesta)!.enPalabras,
          'Lo de las cajas: Sin internet · 2 por subir: se suben cuando vuelva');
      expect(nube.pedidos, isEmpty);
      hayInternet = true;
      await subidor.alVolverInternet();
      await hasta(() => subidor.estadoDe(_fiesta)?.todoEnLaNube == true);
      expect(nube.de('barra_ventas'), hasLength(1));
    });

    test('con una tabla sin leer no dice "todo en la nube" ni saca la marca', () async {
      await llegaDeUnaTablet();
      central.fallaAlLeerEntera = true;
      subidor.pedir(_fiesta);
      await hasta(() => subidor.estadoDe(_fiesta)?.noSePudoLeer == true);
      expect(subidor.estadoDe(_fiesta)!.todoEnLaNube, isFalse);
      expect(subidor.estadoDe(_fiesta)!.enPalabras, 'Lo de las cajas: No se pudo contar lo que falta subir');
      expect(await marca.fiestas(), {_fiesta});
      central.fallaAlLeerEntera = false;
      await hasta(() => subidor.estadoDe(_fiesta)?.todoEnLaNube == true, que: 'la vuelta siguiente');
    });

    test('un error que no es de la red se dice como es, no "Sin internet"', () async {
      nube.rechaza = Exception('SIN_PERMISO (prueba)');
      await llegaDeUnaTablet();
      subidor.pedir(_fiesta);
      await hasta(() => subidor.estadoDe(_fiesta)?.noAcepto != null);
      expect(subidor.estadoDe(_fiesta)!.sinNube, isFalse);
      expect(subidor.estadoDe(_fiesta)!.enPalabras, startsWith('Lo de las cajas: La nube no aceptó:'));
      nube.rechaza = null;
      await hasta(() => subidor.estadoDe(_fiesta)?.todoEnLaNube == true, que: 'el reintento');
    });

    test('lo que la nube tiene distinto: "la sube su tablet", y la marca queda', () async {
      final r = await llegaDeUnaTablet();
      nube.yaTiene('barra_cajas', {
        ...(await central.filasDeLaFiesta(_fiesta))['barra_cajas']!.single,
        'cerrada_at': '2026-12-05T06:00:00+00:00',
      });
      subidor.pedir(_fiesta);
      await hasta(() => (subidor.estadoDe(_fiesta)?.lasSubeSuTablet ?? 0) == 1);
      expect(nube.de('barra_ventas').keys, [r.venta]);
      expect(subidor.estadoDe(_fiesta)!.todoEnLaNube, isFalse);
      expect(subidor.estadoDe(_fiesta)!.enPalabras, 'Lo de las cajas: en la nube · 1 la sube su tablet');
      expect(await marca.fiestas(), {_fiesta});
    });

    test('si la nube no contesta, reintenta sola hasta que anda', () async {
      nube.caida = true;
      await llegaDeUnaTablet();
      subidor.pedir(_fiesta);
      await hasta(() => subidor.estadoDe(_fiesta)?.sinNube == true);
      nube.caida = false;
      await hasta(() => subidor.estadoDe(_fiesta)?.todoEnLaNube == true, que: 'el reintento');
      expect(nube.de('barra_ventas'), hasLength(1));
    });

    test('al abrir la app, sube lo que quedó anotado de antes (la central de anoche)', () async {
      await llegaDeUnaTablet();
      await marca.poner(_fiesta);
      await marca.poner(_otra);
      await subidor.alArrancar();
      await hasta(() => subidor.estadoDe(_fiesta)?.todoEnLaNube == true && subidor.estadoDe(_otra)?.todoEnLaNube == true);
      expect(nube.de('barra_ventas'), hasLength(1));
      expect(await marca.fiestas(), isEmpty);
    });

    test('lo de la cola de la central no lo sube: lo sube su motor', () async {
      final caja = await central.abrirCaja(eventoId: _fiesta, operadorId: 'op', operadorNombre: 'Romi', numeroCaja: 7);
      subidor.pedir(_fiesta);
      await hasta(() => subidor.estadoDe(_fiesta)?.todoEnLaNube == true);
      expect(nube.de('barra_cajas'), isNot(contains(caja.id)));
    });
  });
}

typedef CajaYVenta = ({String caja, String venta});
