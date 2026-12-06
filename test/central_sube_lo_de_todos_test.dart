import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/central/linea_de_la_caja.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/nube_de_la_subida_en_memoria.dart';

/// **La central sube lo de todas las cajas, y cada tablet saca de su cola lo que ya subió**
/// (5-dic-2026, después de la Técnica). De punta a punta: la central de verdad y una tablet
/// por la red de esta PC (loopback), la tablet **sin internet** y la central con o sin.
/// Sin base ni nube de verdad: barras y nube en memoria.
const _fiesta = 'e0000000-0000-4000-8000-000000000001';

Future<void> hasta(bool Function() listo, {String? que}) async {
  final limite = DateTime.now().add(const Duration(seconds: 6));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  late QuienEsQuienEnMemoria personas;
  late BarraEnMemoria notebook;
  late NubeDeLaSubidaEnMemoria nube;
  late MarcaDeLoDeOtrosEnMemoria marca;
  late bool internetEnLaCentral;
  late SubidorDeLoDeOtros subidor;
  late CentralBarra central;
  late StreamSubscription<String> avisa;
  late DondeEstaLaCentral donde;
  final aCerrar = <ClienteDeLaCentral>[];

  setUp(() async {
    personas = QuienEsQuienEnMemoria();
    notebook = BarraEnMemoria()..equipo = 'notebook';
    notebook.reloj = () => DateTime.now().toUtc();
    nube = NubeDeLaSubidaEnMemoria();
    marca = MarcaDeLoDeOtrosEnMemoria();
    internetEnLaCentral = true;
    subidor = SubidorDeLoDeOtros(
      barra: notebook,
      nube: nube,
      marca: marca,
      hayInternet: () => internetEnLaCentral,
      demora: const Duration(milliseconds: 20),
      esperas: const [Duration(milliseconds: 50)],
    );
    // Como lo arma la app (`CentralDeLaBarra.prender`).
    central = CentralBarra(
      eventoId: _fiesta,
      barra: notebook,
      quienEsQuien: personas,
      alGuardar: () => subidor.pedir(_fiesta),
      confirmadasEnLaNube: subidor.confirmadasDe,
      alPreguntarPorLaNube: () => subidor.pedirSiHayInternet(_fiesta),
    );
    avisa = subidor.subio.listen((e) {
      if (e == _fiesta) central.avisarQueSubio();
    });
    final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    donde = DondeEstaLaCentral('127.0.0.1', puerto);
  });

  tearDown(() async {
    for (final c in aCerrar) {
      c.dispose();
    }
    aCerrar.clear();
    await avisa.cancel();
    subidor.cerrar();
    await central.cerrar();
  });

  /// Una tablet sin internet, con su caja abierta y conectada a la central.
  Future<({BarraEnMemoria barra, BarraConLaRed caja, ClienteDeLaCentral cliente})> tablet(
    String equipo, {
    Duration preguntaCada = const Duration(milliseconds: 300),
  }) async {
    final barra = BarraEnMemoria()..equipo = equipo;
    barra.reloj = () => DateTime.now().toUtc();
    final cred = personas.persona('op-$equipo', 'Marta', rol: RolEnLaBarra.cajera);
    final cliente = ClienteDeLaCentral(
      credencial: () async => cred,
      eventoId: _fiesta,
      equipo: equipo,
      nombreCaja: 'Caja 1 · Marta',
      barra: barra,
      aMano: donde,
      latido: const Duration(milliseconds: 100),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 50),
      preguntaCada: preguntaCada,
    );
    aCerrar.add(cliente);
    final aviso = AvisoALaRed()..salida = cliente.mandar;
    cliente.arrancar();
    await hasta(() => cliente.conectada, que: 'la tablet conectada');
    return (barra: barra, caja: BarraConLaRed(caja: barra, jefe: barra, red: barra, aviso: aviso), cliente: cliente);
  }

  Future<VentaBarra> vender(BarraConLaRed caja, CajaBarra c) => caja.vender(
        caja: c,
        renglones: [RenglonVenta(productoId: 'p', nombre: 'Cerveza lata', precio: 3500, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 3500,
        quien: 'Marta',
      );

  test('la tablet sin internet vende; la central la sube y la tablet queda "Todo subido · por la central"', () async {
    final t = await tablet('tablet-a');
    final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
    final ventas = [for (var i = 0; i < 3; i++) await vender(t.caja, c)];
    expect(t.barra.sinSubir, hasLength(3));

    await hasta(() => nube.de('barra_ventas').length == 3, que: 'las tres ventas en la nube');
    expect(nube.de('barra_cajas').keys, [c.id]);
    await hasta(() => t.barra.sinSubir.isEmpty && t.barra.otrosSinSubir.isEmpty, que: 'la cola de la tablet vacía');
    expect(t.cliente.subioPorLaCentral, isTrue);
    expect(t.barra.ventasGuardadas.map((v) => v.id), containsAll(ventas.map((v) => v.id)),
        reason: 'las ventas siguen en la tablet: solo salen de la cola');

    final linea = TextosDeLaCaja.de(
      DatosSinInternetBarra(hayInternet: false, pendientes: await t.barra.pendientesDeLaBarra(), contado: true),
      central: t.cliente.estado,
      porLaCentral: t.cliente.subioPorLaCentral,
    );
    expect(linea.subida, 'Todo subido · por la central');
    expect(linea.tonoSubida, TonoDeLaLinea.bien);
    expect(await marca.fiestas(), isEmpty);
    expect(subidor.estadoDe(_fiesta)!.enPalabras, 'Lo de las cajas: todo en la nube');
  });

  test('la central sin internet guarda todo; cuando vuelve internet, sube y la tablet se entera', () async {
    internetEnLaCentral = false;
    final t = await tablet('tablet-a');
    final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
    await vender(t.caja, c);
    await hasta(() => subidor.estadoDe(_fiesta)?.sinNube == true, que: 'la central lo dice');
    expect(subidor.estadoDe(_fiesta)!.faltan, 2);
    expect(await marca.fiestas(), {_fiesta}, reason: 'anotado: sube aunque la central se reinicie');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(nube.pedidos, isEmpty);
    expect(t.barra.sinSubir, hasLength(1), reason: 'sin internet, la tablet no saca nada de su cola');
    expect(t.cliente.subioPorLaCentral, isFalse);

    internetEnLaCentral = true;
    await subidor.alVolverInternet();
    await hasta(() => t.barra.sinSubir.isEmpty && t.barra.otrosSinSubir.isEmpty, que: 'la cola de la tablet vacía');
    expect(nube.de('barra_ventas'), hasLength(1));
  });

  test('una central nueva (se reinició) vuelve a confirmar lo que ya estaba en la nube', () async {
    final t = await tablet('tablet-a');
    final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
    // Llegó a la nube antes, pero la tablet no se enteró (se cortó el wifi).
    internetEnLaCentral = false;
    final v = await vender(t.caja, c);
    await hasta(() => notebook.ventasGuardadas.any((x) => x.id == v.id));
    nube.yaTiene('barra_ventas', notebook.ventasGuardadas.single.toMap());
    nube.yaTiene('barra_cajas', notebook.cajasGuardadas.single.toMap());
    internetEnLaCentral = true;
    subidor.pedir(_fiesta);
    await hasta(() => t.barra.sinSubir.isEmpty && t.barra.otrosSinSubir.isEmpty, que: 'la cola de la tablet vacía');
    expect(nube.de('barra_ventas'), hasLength(1), reason: 'sin duplicar');
  });

  test('la app la prende de verdad: el reemplazo en main.dart y la vuelta al arrancar', () {
    // Sin el reemplazo, la central anda como antes y no sube nada (así las pruebas y las
    // ventanas de prueba no le piden nada a la nube); sin la vuelta al arrancar, la central
    // de anoche no sube al abrir la app con internet.
    final main = File('lib/main.dart').readAsStringSync();
    expect(main, contains('subidorDeLoDeOtrosProvider.overrideWith(subidorDeLaApp)'));
    final coordinador = File('lib/features/common/widgets/operational_sync_coordinator.dart').readAsStringSync();
    expect(coordinador, contains('ref.read(subidorDeLoDeOtrosProvider)?.alArrancar()'));
    final provider = File('lib/features/barra/central/central_barra_provider.dart').readAsStringSync();
    expect(provider, contains('confirmadasEnLaNube: subidor?.confirmadasDe'));
    expect(provider, contains('subidor?.pedir(eventoId)'));
  });

  /// La tablet vende con la central sin internet, y ya preguntó una vez (sin respuesta).
  Future<({BarraEnMemoria barra, BarraConLaRed caja, ClienteDeLaCentral cliente})> yaPregunto({
    Duration preguntaCada = const Duration(milliseconds: 300),
  }) async {
    internetEnLaCentral = false;
    final t = await tablet('tablet-a', preguntaCada: preguntaCada);
    final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
    await vender(t.caja, c);
    await hasta(() => subidor.estadoDe(_fiesta)?.sinNube == true);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(t.barra.sinSubir, hasLength(1));
    return t;
  }

  test('cuando la central avisa que subió, la tablet pregunta al toque (sin esperar su vuelta)', () async {
    final t = await yaPregunto(preguntaCada: const Duration(hours: 1));
    internetEnLaCentral = true;
    await subidor.alVolverInternet();
    await hasta(() => t.barra.sinSubir.isEmpty && t.barra.otrosSinSubir.isEmpty, que: 'la cola de la tablet vacía');
  });

  test('aunque no le llegue el aviso, la tablet pregunta sola cada tanto', () async {
    final t = await yaPregunto();
    await avisa.cancel();
    avisa = subidor.subio.listen((_) {});
    internetEnLaCentral = true;
    await subidor.alVolverInternet();
    await hasta(() => t.barra.sinSubir.isEmpty && t.barra.otrosSinSubir.isEmpty, que: 'la cola de la tablet vacía');
  });

  test('"por la central" se apaga cuando la tablet vuelve a tener algo esperando', () async {
    final t = await tablet('tablet-a');
    final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
    await vender(t.caja, c);
    await hasta(() => t.cliente.subioPorLaCentral, que: 'la central lo subió');
    internetEnLaCentral = false;
    await vender(t.caja, c);
    await hasta(() => !t.cliente.subioPorLaCentral, que: 'con algo nuevo, ya no es "por la central"');
  });

  test('lo que la tablet hizo después de lo confirmado no sale de su cola', () async {
    final t = await tablet('tablet-a');
    final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
    await vender(t.caja, c);
    await hasta(() => t.barra.sinSubir.isEmpty && t.barra.otrosSinSubir.isEmpty);
    // Una venta nueva con la central sin internet: queda en la cola.
    internetEnLaCentral = false;
    final otra = await vender(t.caja, c);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(t.barra.sinSubir, {otra.id});
  });
}
