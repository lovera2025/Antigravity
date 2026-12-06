import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';
import 'package:arguello_events/features/barra/widgets/linea_sin_internet_barra.dart';

/// **"Lista para trabajar sin internet" en BARRA, con los PIN** (5-dic-2026, etapa 3d): sin
/// los PIN de las cajeras en el equipo, sin internet nadie entra; la línea lo dice en rojo,
/// y tocándola se ve qué tiene el equipo.
void main() {
  final ahora = DateTime(2026, 12, 12, 21);
  final alDia = DateTime(2026, 12, 12, 18, 30);

  group('la línea', () {
    test('sin internet y sin los PIN: en rojo, que lo conecten', () {
      final e = EstadoSinInternetBarra.de(
        DatosSinInternetBarra(hayInternet: false, alDia: alDia, fiestas: 2, operadores: 0),
        ahora: ahora,
      );
      expect(e.tipo, TipoSinInternet.sinLista);
      expect(e.texto, contains('no tiene los PIN de las cajeras'));
    });

    test('con internet, al día pero sin los PIN: todavía no está lista', () {
      final e = EstadoSinInternetBarra.de(
        DatosSinInternetBarra(hayInternet: true, alDia: alDia, fiestas: 2, operadores: 0),
        ahora: ahora,
      );
      expect(e.tipo, TipoSinInternet.falta);
      expect(e.texto, contains('PIN de las cajeras'));
    });

    test('con los PIN (o sin contarlos) queda como siempre', () {
      for (final op in [null, 6]) {
        final e = EstadoSinInternetBarra.de(
          DatosSinInternetBarra(hayInternet: true, alDia: alDia, fiestas: 2, operadores: op),
          ahora: ahora,
        );
        expect(e.tipo, TipoSinInternet.lista, reason: '$op');
      }
    });
  });

  test('los renglones: lo que tiene, y en rojo lo que falta', () {
    final todo = RenglonesSinInternet.de(
      DatosSinInternetBarra(hayInternet: false, alDia: alDia, fiestas: 2, operadores: 6, contado: true),
      ahora: ahora,
    );
    expect(todo.map((r) => r.texto), [
      'Los precios de 2 fiestas',
      'Los PIN de 6 personas',
      'Al día ${todo[2].texto.substring('Al día '.length)}',
      'Nada por subir',
    ]);
    expect(todo.any((r) => r.falta), isFalse);

    final falta = RenglonesSinInternet.de(
      const DatosSinInternetBarra(hayInternet: false, fiestas: 0, operadores: 0, sinSubir: 3, contado: true),
      ahora: DateTime(2026, 12, 12, 21),
    );
    expect(falta.where((r) => r.falta).map((r) => r.texto), [
      'Sin los precios de la barra: conectalo un momento a internet',
      'Sin los PIN de las cajeras: se cargan en OPERADORES',
      'Nunca se puso al día con internet',
    ]);
    expect(falta.last.texto, 'Sin internet · 3 por subir: se suben cuando vuelva');

    // Sin la cuenta, nunca "Nada por subir" (6-dic-2026).
    final sinContar = RenglonesSinInternet.de(
      const DatosSinInternetBarra(hayInternet: true, fiestas: 1, noSePudoContar: true, contado: true),
      ahora: ahora,
    );
    expect(sinContar.last.texto, 'No se pudo contar lo que falta subir');
    expect(sinContar.last.falta, isTrue);
  });

  test('si no se puede contar lo que espera subir, la línea lo dice y nunca "Todo subido"', () async {
    final puesta = PuestaAlDiaBarra(
      accesos: AccesosBarra(
        bajar: () async => true,
        contarFiestas: () async => 1,
        contarSinSubir: () async => throw StateError('la base no contesta (prueba)'),
        leerAlDia: () async => alDia,
        anotarAlDia: (_) async {},
        ahora: () => ahora,
      ),
      hayInternet: true,
    );
    addTearDown(puesta.dispose);
    await puesta.recontar();
    expect(puesta.datos.noSePudoContar, isTrue);
    expect(puesta.datos.palabras(ahora: ahora).texto, 'No se pudo contar lo que falta subir');
  });

  testWidgets('la puesta al día cuenta los PIN, y tocar la línea muestra qué tiene el equipo', (tester) async {
    final puesta = PuestaAlDiaBarra(
      accesos: AccesosBarra(
        bajar: () async => true,
        contarFiestas: () async => 1,
        contarSinSubir: () async => 0,
        contarOperadores: () async => 0,
        leerAlDia: () async => alDia,
        anotarAlDia: (_) async {},
        ahora: () => ahora,
      ),
      hayInternet: false,
    );
    addTearDown(puesta.dispose);
    await puesta.recontar();
    expect(puesta.datos.operadores, 0);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: LineaSinInternetBarra(puesta: puesta, ahora: () => ahora))));
    expect(find.textContaining('no tiene los PIN de las cajeras'), findsOneWidget);
    await tester.tap(find.byKey(const Key('barra_sin_internet')));
    await tester.pumpAndSettle();
    expect(find.text('Para trabajar sin internet'), findsOneWidget);
    expect(find.text('Los precios de 1 fiesta'), findsOneWidget);
    expect(find.text('Sin los PIN de las cajeras: se cargan en OPERADORES'), findsOneWidget);
  });
}
