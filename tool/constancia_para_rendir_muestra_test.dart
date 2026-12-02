// Muestra de la constancia "ENTRADAS PARA RENDIR", con las letras y el logo de
// la app, para mirarla como sale en la impresora (sin lugar para firmas desde el
// 2-dic-2026). Datos inventados, sin abrir la base.
//
//   flutter test tool/constancia_para_rendir_muestra_test.dart --dart-define=salida=<carpeta>
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/common/services/pdf_service.dart';
import 'package:arguello_events/features/entradas/cuentas/para_rendir.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/entradas/pdf/para_rendir_pdf.dart';
import 'package:arguello_events/models/entradas_retiro.dart' show TramoTalonario;

import '../test/helpers/entradas_en_memoria.dart';

const _fiesta = 'e0000000-0000-4000-8000-000000000001';

void main() {
  const salida = String.fromEnvironment('salida', defaultValue: 'build/muestras_constancia');

  testWidgets('la constancia para rendir, con las letras de la app', (tester) async {
    await tester.runAsync(() async {
      final e = EntradasEnMemoria();
      final dio = await e.darParaRendir(
        eventoId: _fiesta,
        personaNombre: 'ZORZAL, ANA',
        personaContacto: '555-0101',
        contratoAlumnoId: null,
        cantidad: 20,
        numeros: const [TramoTalonario(1201, 1220)],
        precio: 8000,
        nombrePrecio: 'Entrada anticipada',
        nota: 'las vende en el club',
        quien: 'Jefe',
      );
      final cuenta = ParaRendir.de(
        movimientos: e.listaParaRendir,
        ventas: e.listaVentas,
        anulaciones: e.listaAnulaciones,
      );
      final bytes = await ConstanciaParaRendirPdf.armar(
        DatosDeLaConstancia(
          bloque: cuenta.bloque(dio.id)!,
          fiesta: 'PUERTO VIEJO',
          fechaFiesta: DateTime(2026, 12, 4),
        ),
        fuentes: await PdfService.fuentesOutfit(),
        logo: await isotipoDeLosPapeles(),
      );
      Directory(salida).createSync(recursive: true);
      File('$salida${Platform.pathSeparator}Constancia_para_rendir.pdf').writeAsBytesSync(bytes);
      // ignore: avoid_print
      print('── PDF en: $salida');
    });
  });
}
