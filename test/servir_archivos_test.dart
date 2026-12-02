// La página del celular, la segunda vez (2-dic-2026): el celular pregunta si cambió y, si es
// el mismo archivo, la tele contesta "igual" (304) sin mandarlo. Antes cada escaneo bajaba la
// página entera (3,75 MB). Un archivo nuevo (otro APK) se baja de nuevo.
import 'dart:convert';
import 'dart:io';

import 'package:arguello_events/core/red/servir_archivos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory carpeta;
  late HttpServer servidor;
  late HttpClient cliente;

  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('pagina_');
    await File('${carpeta.path}${Platform.pathSeparator}main.dart.js').writeAsString('var a = 1;');
    servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    servidor.listen((p) => ServirArchivos.servir(p, carpeta));
    cliente = HttpClient();
  });

  tearDown(() async {
    cliente.close(force: true);
    await servidor.close(force: true);
    await carpeta.delete(recursive: true);
  });

  Future<(int, String?, String)> pedir({String? siNoEs}) async {
    final r = await cliente.get('127.0.0.1', servidor.port, '/main.dart.js');
    if (siNoEs != null) r.headers.set(HttpHeaders.ifNoneMatchHeader, siNoEs);
    final res = await r.close();
    final cuerpo = await res.transform(utf8.decoder).join();
    return (res.statusCode, res.headers.value(HttpHeaders.etagHeader), cuerpo);
  }

  test('la primera vez se manda con su marca; la segunda, "igual" y sin el archivo', () async {
    final (estado, marca, cuerpo) = await pedir();
    expect(estado, HttpStatus.ok);
    expect(marca, isNotNull);
    expect(cuerpo, 'var a = 1;');
    final (estado2, _, cuerpo2) = await pedir(siNoEs: marca);
    expect(estado2, HttpStatus.notModified);
    expect(cuerpo2, isEmpty);
  });

  test('un archivo nuevo (otro APK) cambia la marca y se baja de nuevo', () async {
    final (_, marca, _) = await pedir();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await File('${carpeta.path}${Platform.pathSeparator}main.dart.js').writeAsString('var a = 22;');
    final (estado, marcaNueva, cuerpo) = await pedir(siNoEs: marca);
    expect(estado, HttpStatus.ok);
    expect(marcaNueva, isNot(marca));
    expect(cuerpo, 'var a = 22;');
  });

  test('con la pregunta en dos líneas no se rompe: si una es la marca, "igual"', () async {
    final (_, marca, _) = await pedir();
    // A mano, para que vayan en dos líneas de verdad (el cliente de Dart las junta en una).
    final s = await Socket.connect('127.0.0.1', servidor.port);
    s.write('GET /main.dart.js HTTP/1.1\r\nHost: 127.0.0.1\r\n'
        'If-None-Match: "otra"\r\nIf-None-Match: $marca\r\nConnection: close\r\n\r\n');
    await s.flush();
    final respuesta = await utf8.decoder.bind(s).join();
    s.destroy();
    expect(respuesta.split('\r\n').first, contains('304'));
  });

  test('con otra marca, o sin preguntar, se manda entero', () async {
    final (estado, _, cuerpo) = await pedir(siNoEs: '"otra"');
    expect(estado, HttpStatus.ok);
    expect(cuerpo, 'var a = 1;');
  });
}
