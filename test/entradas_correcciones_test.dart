// Las correcciones de los números de una venta de entradas (v87, 1-dic-2026).
// La venta no se toca: la corrección es otra fila, vale la última, y los tres
// repositorios (la base del equipo, el de las pantallas en memoria y el de la
// ventana de prueba) hacen lo mismo. Sobre una base temporal y sin red.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/entradas/cuentas/cierre_por_bloques.dart';
import 'package:arguello_events/features/entradas/cuentas/numeros_de_entradas.dart';
import 'package:arguello_events/features/entradas/datos/entradas_local.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/pdf/historial_entradas_pdf.dart';
import 'package:arguello_events/models/entradas_retiro.dart' show TramoTalonario;

import '../tool/venta_entradas_prueba.dart';
import 'helpers/entradas_en_memoria.dart';

const _fiesta = 'e0000000-0000-4000-8000-000000000001';
const _otraFiesta = 'e0000000-0000-4000-8000-000000000002';
const _familia = 'c0000000-0000-4000-8000-000000000001';
final _ahora = DateTime.utc(2026, 11, 30, 22, 40);

/// Una venta a una familia: [bon] con descuento y [ant] sin descuento.
VentaEntradas _venta({int bon = 0, String? numBon, int ant = 0, String? numAnt}) =>
    VentaEntradas.nueva(
      cajaEntradasId: 'caja',
      eventoId: _fiesta,
      numero: 1,
      contratoAlumnoId: _familia,
      compradorNombre: 'CEIBO, MARCOS',
      renglones: [
        if (bon > 0)
          RenglonEntradas.lugar(
            nombre: 'Entrada de lugar adicional (50 %)',
            precioLista: 10000,
            descuentoPct: 50,
            cantidad: bon,
          ).conNumeros(numBon),
        if (ant > 0)
          RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: ant)
              .conNumeros(numAnt),
      ],
      medio: MedioBarra.efectivo,
      efectivo: 5000.0 * bon + 10000.0 * ant,
      numeros: [?numBon, ?numAnt].join(','),
      ahora: _ahora,
    );

const _aBonificados =
    NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '114-122');

void main() {
  group('la corrección, sin base', () {
    final venta = _venta(ant: 9, numAnt: '13-21');

    test('tiene que cerrar: un renglón por cada uno de la venta, con sus números justos', () {
      CorreccionEntradas de(List<NumerosCorregidos> r, {String motivo = 'mal anotado'}) =>
          CorreccionEntradas.de(venta, renglones: r, motivo: motivo, ahora: _ahora);
      expect(de(const [_aBonificados]).renglones.single, _aBonificados);
      expect(() => de(const [_aBonificados], motivo: '  '), throwsArgumentError,
          reason: 'corregir lleva motivo');
      expect(() => de(const []), throwsArgumentError);
      expect(() => de(const [_aBonificados, _aBonificados]), throwsArgumentError);
      expect(
        () => de(const [
          NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '114-121'),
        ]),
        throwsArgumentError,
        reason: 'son 8 números y lleva 9',
      );
      expect(
        () => de(const [NumerosCorregidos(talonario: 'otro', numeros: '114-122')]),
        throwsArgumentError,
      );
      expect(
        () => de(const [
          NumerosCorregidos(
              talonario: NumerosCorregidos.bonificada, numeros: '114-118,118-121'),
        ]),
        throwsArgumentError,
        reason: 'los tramos se pisan',
      );
    });

    test('se guarda y se lee igual; unos renglones ilegibles no la aplican', () {
      final c = CorreccionEntradas.de(venta,
          renglones: const [_aBonificados], motivo: 'mal anotado', ahora: _ahora);
      final leida = CorreccionEntradas.fromMap(c.toMap());
      expect(leida.toMap(), c.toMap());
      expect(leida.valeEn(venta), isTrue);
      final rota = CorreccionEntradas.fromMap({...c.toMap(), 'renglones': 'no es json'});
      expect(rota.valeEn(venta), isFalse);
      expect(venta.conCorreccion(rota).correccion, isNull,
          reason: 'la venta se lee como se vendió');
    });

    test('la venta no cambia: lo que se guarda de ella es lo mismo', () {
      final c = CorreccionEntradas.de(venta,
          renglones: const [_aBonificados], motivo: 'mal anotado', ahora: _ahora);
      final corregida = venta.conCorreccion(c);
      expect(corregida.toMap(), venta.toMap());
      expect(corregida.numeros, '13-21', reason: 'lo anotado al vender queda');
      expect(corregida.total, venta.total);
    });

    test('vale la última, y una vuelta deja lo anotado al vender', () {
      final una = CorreccionEntradas.de(venta,
          renglones: const [_aBonificados], motivo: 'uno', ahora: _ahora);
      final otra = CorreccionEntradas.de(
        venta,
        renglones: const [
          NumerosCorregidos(talonario: NumerosCorregidos.anticipadas, numeros: '40-48'),
        ],
        motivo: 'dos',
        ahora: _ahora.add(const Duration(minutes: 5)),
      );
      expect(CorreccionEntradas.vigentes([una, otra])[venta.id]!.motivo, 'dos');
      expect(CorreccionEntradas.vigentes([otra, una])[venta.id]!.motivo, 'dos',
          reason: 'no depende del orden en que bajan');
      final vuelta = CorreccionEntradas.vuelta(venta,
          motivo: 'estaba bien', ahora: _ahora.add(const Duration(minutes: 9)));
      expect(vuelta.esVuelta, isTrue);
      final vigente = CorreccionEntradas.vigentes([una, otra, vuelta])[venta.id]!;
      final vuelve = venta.conCorreccion(vigente);
      expect(vuelve.correccion, isNull);
      expect(NumerosDeEntradas.deLaVenta(vuelve, TalonarioDeEntradas.anticipadas),
          [const TramoTalonario(13, 21)]);
    });

    test('una venta con los dos talonarios: cada renglón con lo suyo', () {
      final dos = _venta(bon: 8, numBon: '56-63', ant: 2, numAnt: '13-14');
      final corregida = dos.conCorreccion(CorreccionEntradas.de(
        dos,
        renglones: const [
          NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '56-63'),
          NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '64-65'),
        ],
        motivo: 'las 2 sin descuento salieron de bonificados',
        ahora: _ahora,
      ));
      expect(NumerosDeEntradas.deLaVenta(corregida, TalonarioDeEntradas.bonificada), const [
        TramoTalonario(56, 63),
        TramoTalonario(64, 65),
      ]);
      expect(NumerosDeEntradas.deLaVenta(corregida, TalonarioDeEntradas.anticipadas), isEmpty);
      expect(NumerosDeEntradas.delRenglon(corregida, 1), [const TramoTalonario(64, 65)]);
      expect(NumerosDeEntradas.talonarioDelRenglon(corregida, 1),
          TalonarioDeEntradas.bonificada);
      expect(NumerosDeEntradas.todosDeLaVenta(corregida), hasLength(2));
      expect(NumerosDeEntradas.llevaDeLosDos(corregida), isFalse);
      expect(NumerosDeEntradas.legibleDeLaVenta(corregida),
          'Bonificada 56 al 63 y 64 al 65 (corregido)');
    });

    test('los papeles y el cierre dicen lo corregido', () {
      final corregida = venta.conCorreccion(CorreccionEntradas.de(venta,
          renglones: const [_aBonificados], motivo: 'mal anotado', ahora: _ahora));
      expect(HistorialEntradasPdf.talonario(corregida), 'Bonificada 114-122 (corregido)');
      expect(HistorialEntradasPdf.talonario(venta), '13-21', reason: 'sin corregir, como siempre');
      // En el cierre sigue siendo "precio entero" (es lo que pagó), con los
      // números que tiene de verdad.
      final linea = CierrePorBloques.lineasDeLaVenta(corregida).single;
      expect(linea.bloque, BloqueDeEntradas.precioEntero);
      expect(linea.numeros, [const TramoTalonario(114, 122)]);
      expect(CierrePorBloques.lineasDeLaVenta(venta).single.numeros,
          [const TramoTalonario(13, 21)]);
    });
  });

  group('en los tres repositorios', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory docs;
    late DateTime ahora;

    setUp(() {
      docs = Directory.systemTemp.createTempSync('entradas_correcciones');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => docs.path,
          );
      ahora = DateTime.utc(2026, 11, 30, 15);
    });

    tearDown(() async {
      await LocalDatabase.close();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    final repositorios = <String, Object Function()>{
      'EntradasLocal (la base del equipo)': () => EntradasLocal(
            equipo: () async => 'pc-1',
            reloj: () => ahora = ahora.add(const Duration(seconds: 1)),
          ),
      'EntradasEnMemoria': () => EntradasEnMemoria(),
      'EntradasDeUnEquipo (la ventana de prueba, sin nube)': () =>
          EntradasDeUnEquipo(equipo: 'pc-1'),
    };

    for (final MapEntry(key: nombre, value: armar) in repositorios.entries) {
      group(nombre, () {
        late EntradasDeLaCaja vende;
        late EntradasDelJefe jefe;
        late CajaEntradas caja;
        late VentaEntradas venta;

        setUp(() async {
          final repo = armar();
          vende = repo as EntradasDeLaCaja;
          jefe = repo as EntradasDelJefe;
          caja = await vende.abrirCaja(eventoId: _fiesta, operadorNombre: 'Carla');
          venta = await vende.vender(
            caja: caja,
            contratoAlumnoId: _familia,
            compradorNombre: 'CEIBO, MARCOS',
            renglones: [
              RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: 9)
                  .conNumeros('13-21'),
            ],
            medio: MedioBarra.efectivo,
            efectivo: 90000,
            numeros: '13-21',
            quien: 'Carla',
          );
        });

        test('corregir no toca la venta: la lectura la trae con su corrección', () async {
          final c = await jefe.corregirNumeros(
            venta,
            renglones: const [_aBonificados],
            motivo: 'El papel salió del talonario de bonificados',
            quien: 'Jefe',
          );
          expect(c.ventaId, venta.id);
          expect(c.hechoPor, 'Jefe');
          for (final leida in [
            (await vende.ventas(_fiesta)).single,
            (await vende.ventasDeLaCaja(caja.id)).single,
            (await vende.ventasDeTodasLasFiestas()).single,
          ]) {
            expect(leida.toMap(), venta.toMap(), reason: 'la fila de la venta es la misma');
            expect(leida.correccion!.id, c.id);
            expect(NumerosDeEntradas.deLaVenta(leida, TalonarioDeEntradas.bonificada),
                [const TramoTalonario(114, 122)]);
            expect(NumerosDeEntradas.deLaVenta(leida, TalonarioDeEntradas.anticipadas), isEmpty);
          }
          expect((await jefe.correcciones(_fiesta)).single.id, c.id);
          expect(await jefe.correcciones(_otraFiesta), isEmpty);
        });

        test('se corrige las veces que haga falta: vale la última, y queda el historial',
            () async {
          await jefe.corregirNumeros(venta,
              renglones: const [_aBonificados], motivo: 'uno', quien: 'Jefe');
          // El equipo de la ventana de prueba usa el reloj de verdad: dos
          // correcciones en el mismo milisegundo se desempatan por el id.
          await Future<void>.delayed(const Duration(milliseconds: 5));
          await jefe.corregirNumeros(
            venta,
            renglones: const [
              NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '115-123'),
            ],
            motivo: 'dos',
            quien: 'Jefe',
          );
          final leida = (await vende.ventas(_fiesta)).single;
          expect(leida.correccion!.motivo, 'dos');
          expect(NumerosDeEntradas.deLaVenta(leida, TalonarioDeEntradas.bonificada),
              [const TramoTalonario(115, 123)]);
          expect([for (final c in await jefe.correcciones(_fiesta)) c.motivo], ['uno', 'dos']);
        });

        test('volver a lo anotado deja la venta como se vendió', () async {
          await jefe.corregirNumeros(venta,
              renglones: const [_aBonificados], motivo: 'uno', quien: 'Jefe');
          await Future<void>.delayed(const Duration(milliseconds: 5));
          final vuelta =
              await jefe.volverALoAnotado(venta, motivo: 'estaba bien', quien: 'Jefe');
          expect(vuelta.esVuelta, isTrue);
          final leida = (await vende.ventas(_fiesta)).single;
          expect(leida.correccion, isNull);
          expect(NumerosDeEntradas.deLaVenta(leida, TalonarioDeEntradas.anticipadas),
              [const TramoTalonario(13, 21)]);
          expect(await jefe.correcciones(_fiesta), hasLength(2));
        });

        test('una corrección que no cierra no guarda nada', () async {
          await expectLater(
            jefe.corregirNumeros(
              venta,
              renglones: const [
                NumerosCorregidos(talonario: NumerosCorregidos.bonificada, numeros: '114-115'),
              ],
              motivo: 'mal',
              quien: 'Jefe',
            ),
            throwsArgumentError,
          );
          await expectLater(
            jefe.corregirNumeros(venta,
                renglones: const [_aBonificados], motivo: '', quien: 'Jefe'),
            throwsArgumentError,
          );
          expect(await jefe.correcciones(_fiesta), isEmpty);
          expect((await vende.ventas(_fiesta)).single.correccion, isNull);
        });

        test('espera subir: "Todo subido" no puede decirse con una corrección en la cola',
            () async {
          final antes = await vende.cambiosSinSubir();
          await jefe.corregirNumeros(venta,
              renglones: const [_aBonificados], motivo: 'uno', quien: 'Jefe');
          expect(await vende.cambiosSinSubir(), greaterThan(antes));
        }, skip: nombre.startsWith('EntradasDeUnEquipo') ? 'sin nube no encola' : null);
      });
    }

    test('en la base: la corrección va a la cola con su tabla, y nada se borra ni se pisa',
        () async {
      final entradas = EntradasLocal(
        equipo: () async => 'pc-1',
        reloj: () => ahora = ahora.add(const Duration(seconds: 1)),
      );
      final caja = await entradas.abrirCaja(eventoId: _fiesta, operadorNombre: 'Carla');
      final venta = await entradas.vender(
        caja: caja,
        compradorNombre: 'AFUERA, UNO',
        renglones: [
          RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: 2)
              .conNumeros('13-14'),
        ],
        medio: MedioBarra.efectivo,
        efectivo: 20000,
        numeros: '13-14',
        quien: 'Carla',
      );
      final db = await LocalDatabase.instance;
      final filaAntes = (await db.query('entradas_ventas')).single;
      final c = await entradas.corregirNumeros(
        venta,
        renglones: const [
          NumerosCorregidos(talonario: NumerosCorregidos.anticipadas, numeros: '22-23'),
        ],
        motivo: 'mal anotado',
        quien: 'Jefe',
      );
      expect((await db.query('entradas_ventas')).single, filaAntes,
          reason: 'la fila de la venta no se toca');
      final enCola = await db.query('_sync_queue',
          where: 'tabla = ?', whereArgs: ['entradas_correcciones']);
      expect(enCola.single['registro_id'], c.id);
      expect((await db.query('entradas_correcciones')).single['venta_id'], venta.id);
    });
  });
}
