// Muestra de la hoja "OPERADORES" con el PIN de cada uno (OPERADORES → la
// impresora, solo en modo jefe), con la letra de la app, para mirarla como
// sale en papel. Nombres y PIN inventados, sin abrir la base.
//
//   flutter test tool/lista_de_operadores_muestra_test.dart --dart-define=salida=<carpeta>
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/caja_sesiones/models/operador_caja.dart';
import 'package:arguello_events/features/caja_sesiones/models/permisos_operador.dart';
import 'package:arguello_events/features/caja_sesiones/services/lista_de_operadores_pdf.dart';
import 'package:arguello_events/features/common/services/pdf_service.dart';

OperadorCaja _op(int n, String nombre, String pin) => OperadorCaja(
      id: 'op000000-0000-4000-8000-00000000000$n',
      nombre: nombre,
      pin: pin,
      activo: true,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
    );

void main() {
  const salida = String.fromEnvironment('salida', defaultValue: 'build/capturas_pin_operadores');

  testWidgets('la hoja de los operadores, con la letra de la app', (tester) async {
    await tester.runAsync(() async {
      final bytes = await ListaDeOperadoresPdf.construir(
        operadores: [
          (_op(1, 'Zorzal Ana', '4821'), PermisosEfectivos.soloCobros),
          (_op(2, 'Ceibo Carla', '1357'), const PermisosEfectivos(entradas: true, vendeEntradas: true)),
          (_op(3, 'Ulmo Romi', '7777'), const PermisosEfectivos(encargadaBarra: true)),
          (_op(4, 'Tala Juli', '2468'), const PermisosEfectivos(barra: true)),
          (_op(5, 'Hornero Leo', '9090'), const PermisosEfectivos(repositorBarra: true)),
          (_op(6, 'Benteveo Caro', '3141'), const PermisosEfectivos(cobros: true, entradas: true)),
          (_op(7, 'Calandria Sol', '5050'), const PermisosEfectivos()),
        ],
        fecha: DateTime(2026, 12, 2, 18, 30),
        letras: await PdfService.fuentesOutfit(),
      );
      Directory(salida).createSync(recursive: true);
      File('$salida${Platform.pathSeparator}Lista_de_operadores.pdf').writeAsBytesSync(bytes);
      // ignore: avoid_print
      print('── PDF en: $salida');
    });
  });
}
