// **Una tablet de la barra contra la central en un celular Android de verdad** (5-dic-2026,
// etapa 3c): del otro lado está `tool/celular_central_prueba.dart` corriendo en el
// emulador (o en un celular) con la central prendida. No es parte de la suite: necesita
// el emulador.
//
//   adb forward tcp:8797 tcp:8797
//   flutter test tool/tablet_contra_el_celular_test.dart --dart-define=central=127.0.0.1:8797
//
// La tablet (sin internet) entra con el PIN de Lucía, abre su caja y vende tres; el celular
// le manda el catálogo y sube lo vendido a su "nube"; la tablet saca de su cola lo que ya
// subió.

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

import '../test/helpers/barra_en_memoria.dart';
import 'celular_central_prueba.dart' show idDeLucia, pinDeLucia;
import 'salon_de_barra_prueba.dart' show idPuertoViejo;

Future<void> hasta(bool Function() listo, {required String que, Duration limite = const Duration(seconds: 20)}) async {
  final hastaCuando = DateTime.now().add(limite);
  while (!listo()) {
    if (DateTime.now().isAfter(hastaCuando)) fail('no pasó: $que');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  const central = String.fromEnvironment('central');
  // Otra tablet en cada corrida (otro equipo y otra caja), así se puede repetir contra el
  // mismo celular: `--dart-define=caja=8`.
  const numero = int.fromEnvironment('caja', defaultValue: 7);
  final equipo = 'tablet-de-la-pc-$numero';

  test('la tablet vende contra la central del celular: le llega el catálogo, y lo vendido sube por el celular',
      () async {
    final partes = central.split(':');
    final donde = DondeEstaLaCentral(partes.first, int.parse(partes.last));
    final barra = BarraEnMemoria()
      ..equipo = equipo
      ..reloj = () => DateTime.now().toUtc();
    final credencial = QuienEsQuienEnMemoria().persona(idDeLucia, 'Lucía', pin: pinDeLucia);
    final cliente = ClienteDeLaCentral(
      credencial: () async => credencial,
      eventoId: idPuertoViejo,
      equipo: equipo,
      nombreCaja: 'Caja $numero · Lucía',
      barra: barra,
      barraDeLaCaja: 'Barra 2',
      aMano: donde,
      preguntaCada: const Duration(seconds: 2),
    );
    addTearDown(cliente.dispose);
    final aviso = AvisoALaRed()..salida = cliente.mandar;
    final caja = BarraConLaRed(caja: barra, jefe: barra, red: barra, aviso: aviso);
    cliente.arrancar();

    await hasta(() => cliente.conectada, que: 'la tablet conectada al celular');
    // ignore: avoid_print
    print('Conectada a la central del celular.');
    await hasta(() => barra.preciosGuardados.isNotEmpty, que: 'el catálogo del celular en la tablet');
    // ignore: avoid_print
    print('Catálogo del celular: ${barra.productosGuardados.length} productos, ${barra.preciosGuardados.length} precios.');

    final c = await caja.abrirCaja(
      eventoId: idPuertoViejo,
      operadorId: idDeLucia,
      operadorNombre: 'Lucía',
      numeroCaja: numero,
      sede: 'Barra 2',
    );
    final p = barra.preciosGuardados.first;
    final producto = barra.productosGuardados.firstWhere((x) => x.id == p.productoId);
    for (var i = 0; i < 3; i++) {
      await caja.vender(
        caja: c,
        renglones: [RenglonVenta(productoId: producto.id, nombre: producto.nombre, precio: p.precio, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: p.precio,
        quien: 'Lucía',
      );
    }
    expect(barra.sinSubir, hasLength(3));
    await hasta(() => barra.sinSubir.isEmpty && barra.otrosSinSubir.isEmpty,
        que: 'lo vendido subido por el celular (la cola de la tablet vacía)', limite: const Duration(seconds: 40));
    expect(cliente.subioPorLaCentral, isTrue);
    // ignore: avoid_print
    print('Todo subido · por la central.');
    // Un latido más (cada 5 s): la tablet le dice al celular cuánto tiene de su caja, y el
    // celular muestra "todo está en este celular" (etapa 3d) antes de que la tablet se vaya.
    await Future<void>.delayed(const Duration(seconds: 7));
  }, skip: central.isEmpty ? 'Sin --dart-define=central=: necesita el celular o el emulador' : null);
}
