// El sandbox de las teles ocupadas (2-dic-2026): la central de verdad de la Tele 1, sin
// pantalla, sin la base ni la nube, sirviendo la página del celular de `build/puesto`. Los
// celulares se abren en un navegador: uno en 127.0.0.1 y otro en localhost (cada dirección
// guarda lo suyo, como dos celulares).
//
//   flutter build web -t lib/puesto_main.dart --no-web-resources-cdn -o <ruta absoluta>\build\puesto
//   flutter test tool/teles_ocupadas_sandbox_test.dart --dart-define=minutos=20
//
// Celular A: http://127.0.0.1:8801/?c=4821&t=1&p=Juli   (como al escanear el QR)
// Celular B: http://localhost:8801/?c=4821&t=1&p=Caro
//
// Lo que haría el control de la tele, con un archivo en build/sandbox_teles/:
//   liberar    → LIBERAR ESTA TELE (la Tele 1)
//   reiniciar  → la Tele 1 se apaga y se prende esa noche, con lo ocupado guardado
// Cada cambio de quién ocupa qué se escribe en la salida ("OCUPA ...").
import 'dart:io';

import 'package:arguello_events/features/recepcion/central/central_puerta.dart';
import 'package:arguello_events/features/recepcion/central/ocupacion_de_las_teles.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/helpers/central_en_memoria.dart';

const _minutos = int.fromEnvironment('minutos', defaultValue: 20);
const _puerto = int.fromEnvironment('puerto', defaultValue: 8801);

void main() {
  test('sandbox de las teles ocupadas', () async {
    final pc = PcEnMemoria()
      ..filas['p1'] = filaDePrueba('p1', 'CEIBO, JUAN')
      ..filas['p2'] = filaDePrueba('p2', 'ULMO, CELIA')
      ..filas['p3'] = filaDePrueba('p3', 'TALA, ROSA')
      ..filas['p4'] = filaDePrueba('p4', 'ZORZAL, ANA');
    final pagina = Directory('build${Platform.pathSeparator}puesto');
    final ordenes = Directory('build${Platform.pathSeparator}sandbox_teles')..createSync(recursive: true);
    for (final f in ordenes.listSync()) {
      f.deleteSync();
    }
    OcupacionDeLasTeles? guardada;
    var antes = '';

    void decir(CentralPuerta c) {
      final ahora = [
        for (final e in c.ocupadas.entries)
          'Tele ${e.key}: ${e.value.nombre}${e.value.conectado ? '' : ' (sin señal)'}',
      ].join(' · ');
      if (ahora == antes) return;
      antes = ahora;
      // ignore: avoid_print
      print('OCUPA ${ahora.isEmpty ? 'nadie' : ahora}');
    }

    Future<CentralPuerta> prender() async {
      final c = CentralPuerta(
        eventoId: eventoDeLaCentral,
        codigo: '4821',
        pc: pc,
        esTele: true,
        ocupacion: guardada,
        paginaDelCelular: pagina.existsSync() ? pagina : null,
      )
        ..ponerTitulo('ESCUELA DE MUESTRA')
        ..alCambiarOcupacion = (o) => guardada = OcupacionDeLasTeles.fromJson(o.toJson());
      final puerto = await c.arrancar(desde: _puerto, en: InternetAddress.loopbackIPv4);
      // ignore: avoid_print
      if (puerto != _puerto) print('OJO: la Tele 1 quedó en el puerto $puerto');
      c.ponerPuerta(pc.lista());
      pc.alCambiar = () => c.ponerPuerta(pc.lista());
      return c;
    }

    var central = await prender();
    // ignore: avoid_print
    print('TELE 1 en http://127.0.0.1:$_puerto/?c=4821&t=1'
        '${pagina.existsSync() ? '' : '  (SIN la página: armar build/puesto)'}');
    final fin = DateTime.now().add(const Duration(minutes: _minutos));
    var ingresos = 0;
    while (DateTime.now().isBefore(fin)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      decir(central);
      if (pc.ingresos.length != ingresos) {
        for (final i in pc.ingresos.skip(ingresos)) {
          // ignore: avoid_print
          print('INGRESÓ ${pc.filas[i.$1]?.nombreCompleto ?? i.$1}');
        }
        ingresos = pc.ingresos.length;
      }
      final liberar = File('${ordenes.path}${Platform.pathSeparator}liberar');
      if (liberar.existsSync()) {
        liberar.deleteSync();
        // ignore: avoid_print
        print('LIBERAR ESTA TELE: ${central.liberarTele(1) ? 'hecho' : 'estaba libre'}');
      }
      final reiniciar = File('${ordenes.path}${Platform.pathSeparator}reiniciar');
      if (reiniciar.existsSync()) {
        reiniciar.deleteSync();
        await central.cerrar();
        // ignore: avoid_print
        print('LA TELE 1 SE APAGÓ');
        await Future<void>.delayed(const Duration(seconds: 3));
        central = await prender();
        // ignore: avoid_print
        print('LA TELE 1 SE PRENDIÓ (con lo ocupado guardado)');
      }
    }
    await central.cerrar();
  }, timeout: const Timeout(Duration(minutes: _minutos + 1)));
}
