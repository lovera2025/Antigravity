// La sesión de quien vende entradas (1-dic-2026): el cierre de caja va afuera de
// las fiestas y engloba todo lo vendido en la sesión, como cobros. Por debajo
// sigue habiendo una caja por fiesta: acá, cómo se reparte lo contado entre
// ellas, y que los tres repositorios cierran todas juntas o ninguna.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/features/entradas/cuentas/cierre_de_entradas.dart';
import 'package:arguello_events/features/entradas/cuentas/sesiones_de_entradas.dart';
import 'package:arguello_events/features/entradas/datos/entradas_local.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';

import '../tool/venta_entradas_prueba.dart';
import 'helpers/entradas_en_memoria.dart';

const _f1 = 'e0000000-0000-4000-8000-000000000001';
const _f2 = 'e0000000-0000-4000-8000-000000000002';
const _f3 = 'e0000000-0000-4000-8000-000000000003';
const _carla = 'a0000000-0000-4000-8000-000000000001';

CajaEntradas _caja(String fiesta, {double cambio = 0, DateTime? ahora}) =>
    CajaEntradas.abrir(
      eventoId: fiesta,
      operadorId: _carla,
      operadorNombre: 'Carla',
      cambioInicial: cambio,
      ahora: ahora ?? DateTime.utc(2026, 12, 1, 13),
    );

void main() {
  group('cómo se reparte lo contado entre las cajas de la sesión', () {
    final a = _caja(_f1, cambio: 5000);
    final b = _caja(_f2);
    final c = _caja(_f3);
    final cajas = [
      (caja: a, esperado: 100000.0),
      (caja: b, esperado: 50000.0),
      (caja: c, esperado: 20000.0),
    ];

    void cierra(List<ParteDelCierre> partes, double contado) {
      expect(partes.fold<double>(0, (s, p) => s + p.contado!), contado,
          reason: 'la suma de lo contado es lo contado');
      expect(partes.fold<double>(0, (s, p) => s + p.diferencia!), contado - 170000,
          reason: 'la suma de las diferencias es la de la sesión');
      for (final p in partes) {
        expect(p.contado! - p.diferencia!, p.esperado,
            reason: 'en cada caja, contado − diferencia es lo que tenía que haber');
        expect(p.contado, greaterThanOrEqualTo(0));
      }
    }

    test('sin contar, ninguna lleva contado ni diferencia', () {
      final partes = SesionDeEntradas.repartir(cajas);
      expect(partes.map((p) => p.contado), everyElement(isNull));
      expect(partes.map((p) => p.diferencia), everyElement(isNull));
      expect(partes.map((p) => p.esperado), [100000, 50000, 20000]);
    });

    test('justo: a cada una lo suyo, sin diferencia', () {
      final partes = SesionDeEntradas.repartir(cajas, contado: 170000);
      expect(partes.map((p) => p.contado), [100000, 50000, 20000]);
      expect(partes.map((p) => p.diferencia), [0, 0, 0]);
      cierra(partes, 170000);
    });

    test('lo que sobra va entero a la principal', () {
      final partes = SesionDeEntradas.repartir(cajas, contado: 173000);
      expect(partes.map((p) => p.contado), [103000, 50000, 20000]);
      expect(partes.map((p) => p.diferencia), [3000, 0, 0]);
      cierra(partes, 173000);
    });

    test('lo que falta baja en cascada: ninguna queda con lo contado en negativo', () {
      final poco = SesionDeEntradas.repartir(cajas, contado: 160000);
      expect(poco.map((p) => p.contado), [90000, 50000, 20000]);
      expect(poco.map((p) => p.diferencia), [-10000, 0, 0]);
      cierra(poco, 160000);
      // Falta más que lo de la principal: sigue en la que sigue.
      final mucho = SesionDeEntradas.repartir(cajas, contado: 40000);
      expect(mucho.map((p) => p.contado), [0, 20000, 20000]);
      expect(mucho.map((p) => p.diferencia), [-100000, -30000, 0]);
      cierra(mucho, 40000);
      final nada = SesionDeEntradas.repartir(cajas, contado: 0);
      expect(nada.map((p) => p.contado), [0, 0, 0]);
      cierra(nada, 0);
    });

    test('una sola caja: lo de siempre', () {
      final p = SesionDeEntradas.repartir([(caja: a, esperado: 100000.0)], contado: 99000).single;
      expect(p.contado, 99000);
      expect(p.diferencia, -1000);
    });

    test('con centavos no se pierde ninguno', () {
      final partes = SesionDeEntradas.repartir(
        [(caja: a, esperado: 100.10), (caja: b, esperado: 200.20)],
        contado: 300.35,
      );
      expect(partes.map((p) => p.contado), [100.15, 200.20]);
      expect(partes.first.diferencia, closeTo(0.05, 1e-9));
    });
  });

  group('cuál es la sesión', () {
    test('la principal es la que se abrió primero', () {
      final tarde = _caja(_f2, ahora: DateTime.utc(2026, 12, 1, 15));
      final temprano = _caja(_f1, ahora: DateTime.utc(2026, 12, 1, 12));
      expect(SesionDeEntradas.enOrden([tarde, temprano]).map((c) => c.eventoId), [_f1, _f2]);
      expect(SesionDeEntradas.desde([tarde, temprano]), DateTime.utc(2026, 12, 1, 12));
      expect(SesionDeEntradas.desde(const []), isNull);
    });

    test('una caja de hoy hace que la de otra fiesta se abra sola; la de anoche, no', () {
      // Hoy es el 2-dic en Argentina.
      final hoy = DateTime.utc(2026, 12, 2, 10);
      // Abierta el 2-dic a las 9 de Argentina (12 UTC).
      final deHoy = _caja(_f1, ahora: DateTime.utc(2026, 12, 2, 12));
      // Abierta el 1-dic a las 22 de Argentina (el 2 a la 1 UTC): la de la noche.
      final deAnoche = _caja(_f2, ahora: DateTime.utc(2026, 12, 2, 1));
      expect(SesionDeEntradas.hayUnaDeHoy([deHoy], hoy), isTrue);
      expect(SesionDeEntradas.hayUnaDeHoy([deAnoche], hoy), isFalse);
      expect(SesionDeEntradas.hayUnaDeHoy([deAnoche, deHoy], hoy), isTrue);
      expect(SesionDeEntradas.hayUnaDeHoy(const [], hoy), isFalse);
    });
  });

  group('cerrar la sesión, en los tres repositorios', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory docs;
    late DateTime ahora;

    setUp(() {
      docs = Directory.systemTemp.createTempSync('sesion_entradas');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (call) async => docs.path,
          );
      ahora = DateTime.utc(2026, 12, 1, 13);
    });

    tearDown(() async {
      await LocalDatabase.close();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    final repositorios = <String, EntradasDeLaCaja Function(String equipo)>{
      'EntradasLocal (la base del equipo)': (equipo) => EntradasLocal(
            equipo: () async => equipo,
            reloj: () => ahora = ahora.add(const Duration(seconds: 1)),
          ),
      'EntradasEnMemoria': (equipo) => EntradasEnMemoria(equipo: equipo),
      'EntradasDeUnEquipo (la ventana de prueba, sin nube)': (equipo) =>
          EntradasDeUnEquipo(equipo: equipo),
    };

    for (final MapEntry(key: nombre, value: armar) in repositorios.entries) {
      group(nombre, () {
        late EntradasDeLaCaja repo;

        Future<VentaEntradas> vender(CajaEntradas caja, int cuantas) => repo.vender(
              caja: caja,
              compradorNombre: 'AFUERA, UNO',
              renglones: [
                RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: cuantas),
              ],
              medio: MedioBarra.efectivo,
              efectivo: 10000.0 * cuantas,
              quien: 'Carla',
            );

        setUp(() => repo = armar('pc-1'));

        // El equipo de la ventana de prueba usa el reloj de verdad: dos cajas
        // abiertas en el mismo milisegundo se ordenan por el id.
        Future<void> unMomento() => Future<void>.delayed(const Duration(milliseconds: 4));

        test('la sesión son las cajas abiertas de esa persona en este equipo, de '
            'cualquier fiesta', () async {
          expect(await repo.cajasAbiertasDeEsteEquipo(operadorId: _carla), isEmpty);
          final a = await repo.abrirCaja(
              eventoId: _f1, operadorId: _carla, operadorNombre: 'Carla', cambioInicial: 5000);
          await unMomento();
          final b =
              await repo.abrirCaja(eventoId: _f2, operadorId: _carla, operadorNombre: 'Carla');
          // La de otra persona y la del jefe no son de su sesión.
          await repo.abrirCaja(eventoId: _f1, operadorId: 'maxi', operadorNombre: 'Maxi');
          await repo.abrirCaja(eventoId: _f3, operadorNombre: 'Jefe');
          expect(
            [for (final c in await repo.cajasAbiertasDeEsteEquipo(operadorId: _carla)) c.id],
            [a.id, b.id],
          );
          expect((await repo.cajasAbiertasDeEsteEquipo()).single.eventoId, _f3,
              reason: 'sin operador, las del jefe');
        });

        test('cierra todas juntas, con la misma hora, y reparte lo contado', () async {
          final a = await repo.abrirCaja(
              eventoId: _f1, operadorId: _carla, operadorNombre: 'Carla', cambioInicial: 5000);
          await unMomento();
          final b =
              await repo.abrirCaja(eventoId: _f2, operadorId: _carla, operadorNombre: 'Carla');
          final deMaxi =
              await repo.abrirCaja(eventoId: _f1, operadorId: 'maxi', operadorNombre: 'Maxi');
          await vender(a, 2); // tiene que haber 5.000 + 20.000
          await vender(b, 3); // tiene que haber 30.000
          final cerradas = await repo.cerrarSesion(
            operadorId: _carla,
            efectivoContado: 54000,
            nota: 'faltó un billete',
            quien: 'Carla',
          );
          expect(cerradas.map((c) => c.id), [a.id, b.id]);
          expect(cerradas.map((c) => c.cerradaAt).toSet(), hasLength(1),
              reason: 'la misma hora: así se reconoce la sesión');
          expect(cerradas.map((c) => c.efectivoContado), [24000, 30000]);
          expect(cerradas.map((c) => c.diferencia), [-1000, 0]);
          expect(cerradas.map((c) => c.notaCierre).toSet(), {'faltó un billete'});
          for (final c in cerradas) {
            expect(c.abierta, isFalse);
            expect(CierreDeEntradas.esperadoAlCerrar(c), c.efectivoContado! - c.diferencia!);
          }
          // Lo guardado es eso mismo, y la caja de otra persona sigue abierta.
          expect(await repo.cajasAbiertasDeEsteEquipo(operadorId: _carla), isEmpty);
          expect((await repo.cajasAbiertasDeEsteEquipo(operadorId: 'maxi')).single.id,
              deMaxi.id);
          final guardadas = {for (final c in await repo.cajas(_f1)) c.id: c};
          expect(guardadas[a.id]!.efectivoContado, 24000);
          expect(guardadas[deMaxi.id]!.abierta, isTrue);
        });

        test('sin contar: todas cerradas, sin contado ni diferencia', () async {
          await repo.abrirCaja(eventoId: _f1, operadorId: _carla, operadorNombre: 'Carla');
          await repo.abrirCaja(eventoId: _f2, operadorId: _carla, operadorNombre: 'Carla');
          final cerradas = await repo.cerrarSesion(operadorId: _carla, quien: 'Carla');
          expect(cerradas, hasLength(2));
          expect(cerradas.map((c) => c.efectivoContado), everyElement(isNull));
          expect(cerradas.map((c) => c.diferencia), everyElement(isNull));
        });

        test('sin ninguna caja abierta no escribe nada; cerrar dos veces tampoco', () async {
          expect(await repo.cerrarSesion(operadorId: _carla, quien: 'Carla'), isEmpty);
          await repo.abrirCaja(eventoId: _f1, operadorId: _carla, operadorNombre: 'Carla');
          expect(await repo.cerrarSesion(operadorId: _carla, quien: 'Carla'), hasLength(1));
          expect(await repo.cerrarSesion(operadorId: _carla, quien: 'Carla'), isEmpty);
        });

        test('no cierra una caja que se abrió en otro equipo', () async {
          // Otra instancia sobre lo mismo, en otro equipo, abre la suya.
          final otro = repo is EntradasEnMemoria ? null : armar('tablet-2');
          if (otro == null) return; // En memoria cada repositorio tiene su lista.
          final deLaTablet = await otro.abrirCaja(
              eventoId: _f2, operadorId: _carla, operadorNombre: 'Carla');
          await repo.abrirCaja(eventoId: _f1, operadorId: _carla, operadorNombre: 'Carla');
          final cerradas = await repo.cerrarSesion(operadorId: _carla, quien: 'Carla');
          expect(cerradas.map((c) => c.eventoId), [_f1]);
          expect((await otro.cajasAbiertasDeEsteEquipo(operadorId: _carla)).single.id,
              deLaTablet.id);
        });
      });
    }
  });
}
