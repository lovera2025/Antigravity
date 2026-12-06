// **La noche simulada de la central que no se corta** (5-dic-2026, después de la Técnica). La
// central de verdad del programa (`CentralDeLaPuerta`, la misma de la tele y de Recepción), sin
// pantalla, sin la base ni la nube (Recepción en memoria), sirviendo la página del celular de
// `build/puesto`. Los celulares se abren en un navegador: uno en 127.0.0.1 y otro en localhost
// (cada dirección guarda lo suyo, como dos celulares).
//
//   flutter build web -t lib/puesto_main.dart --no-web-resources-cdn -o <ruta absoluta>\build\puesto
//   flutter test tool/central_sin_cortes_sandbox_test.dart --dart-define=minutos=30
//
// Arranca como "Sumar un celular" de Recepción (la central común). El QR sale en la salida.
// Lo que haría el jefe, con un archivo en build/sandbox_central/:
//   totem       → pasa la tele al TÓTEM (Tele 1): la central se convierte, sin cortar a nadie
//   recepcion   → sale del tótem y abre "Sumar un celular" en Recepción
//   sacar_Caro  → "Celulares de la puerta" → SACAR a Caro (por el nombre)
//   sacar_idos  → SACAR LOS QUE NO ESTÁN
//   reiniciar   → la tele se apaga y se prende esa noche (vuelve como Tele 1, con lo guardado)
//   cortar      → se corta el internet de la tele (la red del salón sigue)
//   volver      → vuelve el internet de la tele
// Todo lo que pasa se escribe en la salida: los celulares, quién tiene la tele y cada ingreso
// con si la tele lo saluda.
import 'dart:io';

import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/eventos/repositories/contratos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/sillas_reparto_repository.dart';
import 'package:arguello_events/features/recepcion/central/central_provider.dart';
import 'package:arguello_events/features/recepcion/central/pedidos_de_la_puerta.dart';
import 'package:arguello_events/features/recepcion/providers/recepcion_provider.dart';
import 'package:arguello_events/features/recepcion/repositories/como_lo_nombran_repository.dart';
import 'package:arguello_events/features/recepcion/repositories/invitados_repository.dart';
import 'package:arguello_events/features/recepcion/repositories/sillas_puerta_repository.dart';
import 'package:arguello_events/features/tele/modo_tele.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test/helpers/puerta_en_memoria.dart';

const _minutos = int.fromEnvironment('minutos', defaultValue: 30);
const _puerto = int.fromEnvironment('puerto', defaultValue: 8811);

class _NadieMas extends BuscaCentral {
  _NadieMas(String eventoId) : super(eventoId: eventoId);
  @override
  Future<void> buscar(void Function(DondeEstaLaCentral) encontrada) async {}
  @override
  void parar() {}
}

void decir(String s) {
  // ignore: avoid_print
  print('${DateTime.now().toIso8601String().substring(11, 19)}  $s');
}

void main() {
  test('la noche simulada de la central que no se corta', () async {
    SharedPreferences.setMockInitialValues({});
    await ModoTeleGuardado.cargar();
    final sep = Platform.pathSeparator;
    final pagina = Directory('build${sep}puesto');
    final ordenes = Directory('build${sep}sandbox_central')..createSync(recursive: true);
    for (final f in ordenes.listSync()) {
      f.deleteSync();
    }
    final puerta = PuertaEnMemoria(
      SupabaseClient('http://localhost:1', 'anon-de-sandbox'),
      alumnos: [
        alumnoDePrueba('c1000000-0000-4000-8000-000000000001', 'CEIBO, JUAN', mesas: [3], acomp: ['CEIBO, MARTA']),
        alumnoDePrueba('c1000000-0000-4000-8000-000000000002', 'ULMO, CELIA', mesas: [7]),
        alumnoDePrueba('c1000000-0000-4000-8000-000000000003', 'TALA, ROSA', mesas: [12]),
        alumnoDePrueba('c1000000-0000-4000-8000-000000000004', 'PINO, ANA', mesas: [15]),
        alumnoDePrueba('c1000000-0000-4000-8000-000000000005', 'ZORZAL, LUCAS', mesas: [21]),
      ],
    );
    final container = ProviderContainer(overrides: [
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
      puertoCentralProvider.overrideWithValue(_puerto),
      direccionesDeEstaPcProvider.overrideWithValue(() async => ['127.0.0.1']),
      paginaDelCelularProvider.overrideWithValue(pagina.existsSync() ? pagina : null),
      buscaLaOtraTele1Provider.overrideWithValue(_NadieMas.new),
      esperaParaVerLaOtraTele1Provider.overrideWith((ref) => Duration.zero),
    ]);
    final central = container.read(centralDeLaPuertaProvider.notifier);
    EstadoCentral estado() => container.read(centralDeLaPuertaProvider);

    void comoEsta(String que) {
      final e = estado();
      decir('$que · ${e.esTele ? 'CENTRAL DE LA TELE (Tele 1)' : 'CENTRAL DE RECEPCIÓN'} · '
          'código ${e.codigo} · puerto ${e.puerto}');
      decir('   QR: http://127.0.0.1:${e.puerto}/?c=${e.codigo}&p=<nombre>'
          '${e.esTele ? '   (el de la tele: &t=1)' : ''}');
    }

    await central.prender(eventoMasivo);
    comoEsta('RECEPCIÓN → SUMAR UN CELULAR');
    if (!pagina.existsSync()) decir('OJO: sin build/puesto no hay página para el celular');

    var celularesAntes = '';
    var ocupaAntes = '';
    var ingresos = 0;
    final fin = DateTime.now().add(const Duration(minutes: _minutos));
    while (DateTime.now().isBefore(fin)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final e = estado();
      final celulares = [
        for (final p in e.puestos) '${p.nombre}${p.conectado ? '' : ' (sin señal)'}',
      ].join(', ');
      if (celulares != celularesAntes) {
        celularesAntes = celulares;
        decir('CELULARES: ${celulares.isEmpty ? 'ninguno' : celulares}');
      }
      final ocupa = [for (final o in e.ocupadas.entries) 'Tele ${o.key}: ${o.value.nombre}'].join(' · ');
      if (ocupa != ocupaAntes) {
        ocupaAntes = ocupa;
        decir('LA TELE: ${ocupa.isEmpty ? 'nadie la tomó' : ocupa}');
      }
      final hechos = [...puerta.invitados.creados, ...puerta.invitados.marcados];
      if (hechos.length != ingresos) {
        for (final id in hechos.skip(ingresos)) {
          final b = central.bienvenidaDe(eventoMasivo, id);
          final quien = central.quienMarco(id) ?? '?';
          decir('INGRESÓ $id (marcó $quien) · '
              '${seSaludaEnLaTele(b, miTele: 1) ? 'la Tele 1 lo SALUDA' : 'la tele NO lo saluda (VER EN EL PLANO)'}');
        }
        ingresos = hechos.length;
      }
      for (final f in ordenes.listSync().whereType<File>()) {
        final orden = f.uri.pathSegments.last;
        f.deleteSync();
        switch (orden) {
          case 'totem':
            await central.prender(eventoMasivo, comoTele: true);
            comoEsta('EL JEFE PASA LA TELE AL TÓTEM');
          case 'recepcion':
            await central.prender(eventoMasivo);
            comoEsta('SALE DEL TÓTEM Y ABRE "SUMAR UN CELULAR"');
          case 'cortar':
            puerta.conexion.poner(AppConnectivity.offline);
            decir('SE CORTÓ EL INTERNET DE LA TELE (la central sigue marcando por el wifi)');
          case 'volver':
            puerta.conexion.poner(AppConnectivity.online);
            decir('VOLVIÓ EL INTERNET DE LA TELE');
          case 'sacar_idos':
            decir('SACAR LOS QUE NO ESTÁN: ${central.sacarLosQueNoEstan()}');
          case 'reiniciar':
            await central.apagar();
            decir('LA TELE SE APAGÓ');
            await Future<void>.delayed(const Duration(seconds: 3));
            await central.prender(eventoMasivo, comoTele: true);
            comoEsta('LA TELE SE PRENDIÓ ESA NOCHE');
          default:
            if (orden.startsWith('sacar_')) {
              final nombre = orden.substring('sacar_'.length);
              final p = estado().puestos.where((p) => p.nombre == nombre).firstOrNull;
              decir('SACAR A $nombre: ${p != null && central.sacarCelular(p.celular) ? 'hecho' : 'no está'}');
            }
        }
      }
    }
    await central.apagar();
    container.dispose();
  }, timeout: const Timeout(Duration(minutes: _minutos + 1)));
}
