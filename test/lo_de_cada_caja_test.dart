import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/central_barra_provider.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/lo_de_cada_caja.dart';
import 'package:arguello_events/features/barra/central/panel_central_barra.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/operadores_en_memoria.dart';

/// **"Todo está en este celular"** (5-dic-2026, etapa 3d): antes de irse, la central dice
/// por caja si ya tiene todo lo de esa tablet o cuánto le falta. La tablet cuenta lo de sus
/// cajas y la central lo compara con lo suyo.
const _fiesta = 'e0000000-0000-4000-8000-000000000001';
const _caja1 = 'c0000000-0000-4000-8000-000000000001';
const _caja2 = 'c0000000-0000-4000-8000-000000000002';

Map<String, Object?> _fila(String caja, [String? id]) => {'id': id ?? '$caja-x', 'caja_barra_id': caja};

Future<void> hasta(bool Function() listo, {String? que}) async {
  final limite = DateTime.now().add(const Duration(seconds: 6));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  group('la cuenta', () {
    final filas = <String, List<Map<String, Object?>>>{
      'barra_cajas': [
        {'id': _caja1, 'device_id': 'tablet-a', 'cerrada_at': '2026-12-05T06:00:00Z'},
        {'id': _caja2, 'device_id': 'tablet-b', 'cerrada_at': null},
      ],
      'barra_ventas': [_fila(_caja1), _fila(_caja1), _fila(_caja2)],
      'barra_anulaciones': [_fila(_caja1)],
      'barra_vales': [_fila(_caja1), _fila(_caja1)],
      'barra_cierres': [_fila(_caja1)],
      'barra_caja_movimientos': [_fila(_caja2)],
    };

    test('las cajas de un equipo son las que se abrieron en él', () {
      expect(LoDeCadaCaja.cajasDe(filas, 'tablet-a'), {_caja1});
      expect(LoDeCadaCaja.cajasDe(filas, 'tablet-c'), isEmpty);
    });

    test('por caja: las ventas, y lo demás (también la caja y si está cerrada)', () {
      final c = LoDeCadaCaja.contar(filas, {_caja1, _caja2});
      expect(c[_caja1], const PendientesDeLaBarra(ventas: 2, otros: 1 + 1 + 1 + 2 + 1));
      expect(c[_caja2], const PendientesDeLaBarra(ventas: 1, otros: 1 + 1));
    });

    test('falta lo que la tablet tiene de más; lo que la central tiene de más no cuenta', () {
      final tablet = {
        _caja1: const PendientesDeLaBarra(ventas: 10, otros: 3),
        _caja2: const PendientesDeLaBarra(ventas: 2, otros: 1),
      };
      final central = {
        _caja1: const PendientesDeLaBarra(ventas: 7, otros: 3),
        // La encargada anuló desde su iPhone y le llegó a la central: tiene de más.
        _caja2: const PendientesDeLaBarra(ventas: 5, otros: 4),
      };
      expect(LoDeCadaCaja.faltan(enLaTablet: tablet, enLaCentral: central), const PendientesDeLaBarra(ventas: 3));
      expect(LoDeCadaCaja.faltan(enLaTablet: tablet, enLaCentral: {}), const PendientesDeLaBarra(ventas: 12, otros: 4),
          reason: 'la central no tiene nada de esas cajas');
    });

    test('fila por fila: una anulación de más en la central no tapa un vale que falta (6-dic-2026)', () {
      final tablet = {
        _caja1: (ventas: {'v1', 'v2'}, otros: {'barra_cajas/c@1', 'barra_vales/x'}),
      };
      final central = {
        // La encargada anuló desde su iPhone: tiene una anulación de más, y le falta el vale.
        _caja1: (ventas: {'v1', 'v2'}, otros: {'barra_cajas/c@1', 'barra_anulaciones/a'}),
      };
      // Contando, daba "todo está": dos y dos.
      expect(
        LoDeCadaCaja.faltan(
          enLaTablet: {_caja1: const PendientesDeLaBarra(ventas: 2, otros: 2)},
          enLaCentral: {_caja1: const PendientesDeLaBarra(ventas: 2, otros: 2)},
        ),
        PendientesDeLaBarra.nada,
      );
      expect(LoDeCadaCaja.faltanPorClaves(enLaTablet: tablet, enLaCentral: central),
          const PendientesDeLaBarra(otros: 1));
      // La caja cambiada en la tablet (otra hora) también falta.
      expect(
        LoDeCadaCaja.faltanPorClaves(
          enLaTablet: {_caja1: (ventas: <String>{}, otros: {'barra_cajas/c@2'})},
          enLaCentral: {_caja1: (ventas: <String>{}, otros: {'barra_cajas/c@1'})},
        ),
        const PendientesDeLaBarra(otros: 1),
      );
    });

    // La revisión de la 6.9.14: la central que bajó la caja de la nube tiene otra hora y el
    // cierre escrito de otra forma; con la hora en la clave decía "falta 1" sin faltar nada.
    test('la caja que la central bajó de la nube (otra hora, otro formato) no falta; cerrada en la tablet y '
        'abierta en la central, sí', () {
      Map<String, List<Map<String, Object?>>> conLaCaja(Map<String, Object?> caja) => {
            'barra_cajas': [
              {'id': _caja1, 'device_id': 'tablet-a', ...caja},
            ],
          };
      final enLaTablet = LoDeCadaCaja.claves(
        conLaCaja({
          'cerrada_at': '2026-12-06T03:01:00.000Z',
          'cambio_inicial': 0,
          'efectivo_contado': 2000,
          'diferencia': 0,
          'nota_cierre': null,
          'updated_at': '2026-12-06T03:01:00.000Z',
        }),
        {_caja1},
      );
      final enLaCentral = LoDeCadaCaja.claves(
        conLaCaja({
          'cerrada_at': '2026-12-06T03:01:00+00:00',
          'cambio_inicial': 0.0,
          'efectivo_contado': 2000.0,
          'diferencia': 0.0,
          'nota_cierre': null,
          'updated_at': '2026-12-06T03:05:12.345678+00:00',
        }),
        {_caja1},
      );
      expect(LoDeCadaCaja.faltanPorClaves(enLaTablet: enLaTablet, enLaCentral: enLaCentral), PendientesDeLaBarra.nada);

      final abiertaEnLaCentral = LoDeCadaCaja.claves(
        conLaCaja({'cerrada_at': null, 'cambio_inicial': 0, 'updated_at': '2026-12-05T23:56:00Z'}),
        {_caja1},
      );
      expect(LoDeCadaCaja.faltanPorClaves(enLaTablet: enLaTablet, enLaCentral: abiertaEnLaCentral),
          const PendientesDeLaBarra(otros: 1));
    });

    test('las claves viajan en el mensaje; una tablet de antes no las manda', () {
      final claves = LoDeCadaCaja.claves(filas, {_caja1});
      final m = LoDeCadaCaja.aMensaje(LoDeCadaCaja.contar(filas, {_caja1}), claves: claves);
      final vuelta = LoDeCadaCaja.clavesDeMensaje(m['cajas']);
      expect(vuelta[_caja1]!.ventas, claves[_caja1]!.ventas);
      expect(vuelta[_caja1]!.otros, claves[_caja1]!.otros);
      expect(LoDeCadaCaja.clavesDeMensaje(LoDeCadaCaja.aMensaje(LoDeCadaCaja.contar(filas, {_caja1}))['cajas']),
          isEmpty);
    });

    test('el mensaje va y vuelve; lo que no se entiende se deja afuera', () {
      final m = LoDeCadaCaja.aMensaje({_caja1: const PendientesDeLaBarra(ventas: 3, otros: 2)});
      expect(m['t'], 'tengo');
      final cajas = Map<String, Object?>.from(m['cajas'] as Map)
        ..['corto'] = {'v': 1, 'o': 1}
        ..[_caja2] = {'v': -1, 'o': 0};
      expect(LoDeCadaCaja.deMensaje(cajas), {_caja1: const PendientesDeLaBarra(ventas: 3, otros: 2)});
    });
  });

  group('de punta a punta', () {
    late QuienEsQuienEnMemoria personas;
    late BarraEnMemoria notebook;
    late CentralBarra central;
    late DondeEstaLaCentral donde;
    final aCerrar = <ClienteDeLaCentral>[];

    setUp(() async {
      personas = QuienEsQuienEnMemoria();
      notebook = BarraEnMemoria()..equipo = 'notebook';
      central = CentralBarra(eventoId: _fiesta, barra: notebook, quienEsQuien: personas);
      final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
      donde = DondeEstaLaCentral('127.0.0.1', puerto);
    });

    tearDown(() async {
      for (final c in aCerrar) {
        c.dispose();
      }
      aCerrar.clear();
      await central.cerrar();
    });

    Future<({BarraEnMemoria barra, BarraConLaRed caja, ClienteDeLaCentral cliente})> tablet(
      String equipo, {
      Duration cuentaCada = const Duration(milliseconds: 200),
    }) async {
      final barra = BarraEnMemoria()
        ..equipo = equipo
        ..reloj = () => DateTime.now().toUtc();
      final cliente = ClienteDeLaCentral(
        credencial: () async => personas.persona('op-$equipo', 'Marta', rol: RolEnLaBarra.cajera),
        eventoId: _fiesta,
        equipo: equipo,
        nombreCaja: 'Caja 1 · Marta',
        barra: barra,
        aMano: donde,
        latido: const Duration(milliseconds: 100),
        silencioMaximo: const Duration(seconds: 2),
        pausa: const Duration(milliseconds: 50),
        cuentaCada: cuentaCada,
      );
      aCerrar.add(cliente);
      final aviso = AvisoALaRed()..salida = cliente.mandar;
      cliente.arrancar();
      await hasta(() => cliente.conectada);
      return (barra: barra, caja: BarraConLaRed(caja: barra, jefe: barra, red: barra, aviso: aviso), cliente: cliente);
    }

    Future<VentaBarra> vender(BarraConLaRed caja, CajaBarra c) => caja.vender(
          caja: c,
          renglones: [RenglonVenta(productoId: 'p', nombre: 'Cerveza lata', precio: 3500, cantidad: 1)],
          medio: MedioBarra.efectivo,
          efectivo: 3500,
          quien: 'Marta',
        );

    CajaConectada? enLaCentral(String equipo) => central.cajas.where((c) => c.equipo == equipo).firstOrNull;

    test('la tablet vuelve a contar enseguida después de vender, sin esperar su vuelta', () async {
      final t = await tablet('tablet-b', cuentaCada: const Duration(hours: 1));
      final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-b', operadorNombre: 'Marta', numeroCaja: 2);
      await hasta(() => enLaCentral('tablet-b')?.faltan?.vacio == true, que: 'la primera cuenta');
      // Una que no salió por la red, y después otra que sí: la cuenta nueva tiene que decir
      // que falta la primera, sin esperar la hora.
      await t.barra.vender(
        caja: c,
        renglones: [RenglonVenta(productoId: 'p', nombre: 'Agua', precio: 2000, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 2000,
        quien: 'Marta',
      );
      await vender(t.caja, c);
      await hasta(() => enLaCentral('tablet-b')?.faltan == const PendientesDeLaBarra(ventas: 1),
          que: 'la central sabe enseguida que le falta una');
    });

    test('con todo pasado: "todo está"; lo vendido sin central, "faltan"; al volver, "todo está" otra vez', () async {
      final t = await tablet('tablet-a');
      final c = await t.caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-tablet-a', operadorNombre: 'Marta', numeroCaja: 1);
      await vender(t.caja, c);
      await hasta(() => enLaCentral('tablet-a')?.faltan?.vacio == true, que: 'todo en la central');

      // Lo que la central no recibió (se cortó el wifi justo): se le manda a la barra de la
      // tablet sin avisar a la red, como una venta que no salió.
      final perdida = await t.barra.vender(
        caja: c,
        renglones: [RenglonVenta(productoId: 'p', nombre: 'Agua', precio: 2000, cantidad: 1)],
        medio: MedioBarra.efectivo,
        efectivo: 2000,
        quien: 'Marta',
      );
      await hasta(() => enLaCentral('tablet-a')?.faltan == const PendientesDeLaBarra(ventas: 1),
          que: 'la central dice que le falta una venta');

      t.cliente.mandar('barra_ventas', perdida.id);
      await hasta(() => enLaCentral('tablet-a')?.faltan?.vacio == true, que: 'otra vez todo en la central');
    });

  });

  testWidgets('el panel en un celular: lo dice con palabras, también desconectada, sin salirse', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final prueba = BarraEnPrueba();
    final operadores = OperadoresEnPrueba();
    final estado = EstadoCentralBarra(
      eventoId: _fiesta,
      puerto: kPuertoCentralBarra,
      direcciones: const ['192.168.43.1'],
      contestaBusqueda: true,
      lasDos: true,
      cajas: [
        CajaConectada(
          equipo: 'tablet-a',
          nombre: 'Caja 1 · Marta',
          conectada: true,
          ultimaVez: DateTime(2026, 12, 5, 4),
          faltan: PendientesDeLaBarra.nada,
        ),
        CajaConectada(
          equipo: 'tablet-b',
          nombre: 'Caja 7 · Tino',
          conectada: false,
          ultimaVez: DateTime(2026, 12, 5, 4),
          barra: 'Barra 2',
          faltan: const PendientesDeLaBarra(ventas: 2, otros: 1),
        ),
        CajaConectada(
          equipo: 'tablet-c',
          nombre: 'Caja 8 · Pamela',
          conectada: true,
          ultimaVez: DateTime(2026, 12, 5, 4),
          porSubir: const PendientesDeLaBarra(ventas: 3),
        ),
        CajaConectada(
          equipo: 'tablet-d',
          nombre: 'Caja 2 · Lucía',
          conectada: false,
          ultimaVez: DateTime(2026, 12, 5, 4, 10),
          faltan: PendientesDeLaBarra.nada,
        ),
        CajaConectada(
          equipo: 'tablet-e',
          nombre: 'Caja 3 · Sofía',
          conectada: true,
          ultimaVez: DateTime(2026, 12, 5, 4, 10),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...operadores.reemplazos,
        ...prueba.reemplazos,
        centralDeLaBarraProvider.overrideWith(() => _CentralFija(estado)),
        esteEquipoEsAndroidProvider.overrideWithValue(true),
      ],
      child: const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: PanelCentralDeLaBarra(eventoId: _fiesta))),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    String estadoDe(String equipo) =>
        tester.widget<Text>(find.byKey(Key('central_barra_caja_estado_$equipo'))).data!;
    expect(estadoDe('tablet-a'), 'todo está en este celular');
    expect(estadoDe('tablet-b'), 'desconectada · faltan 2 ventas y 1 cambio por pasar a este celular');
    expect(estadoDe('tablet-c'), '3 ventas por subir', reason: 'una tablet de antes: lo de siempre');
    expect(estadoDe('tablet-d'), 'desconectada · a las 04:10 estaba todo en este celular',
        reason: 'desde ahí pudo seguir vendiendo sin la central');
    expect(estadoDe('tablet-e'), 'esperando su primer aviso', reason: 'nunca "al día" sin saberlo');
    expect(tester.takeException(), isNull, reason: 'nada se sale en un celular');
    await tester.pumpWidget(const SizedBox());
  });
}

class _CentralFija extends CentralDeLaBarra {
  _CentralFija(this.estado);

  final EstadoCentralBarra estado;

  @override
  EstadoCentralBarra build() => estado;

  @override
  Future<void> reanudar(String eventoId, {DateTime? fechaDeLaFiesta}) async {}
}
