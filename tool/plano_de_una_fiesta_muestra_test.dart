// El plano en papel de UNA fiesta de verdad, por el mismo camino que la app
// (`PdfService.construirPlanoPdf` con `PlanoDeLaFiesta.desde`), sobre una COPIA
// de la base: para mirar cómo sale impreso un salón real (2-dic-2026: los
// apellidos largos de la Técnica salían cortados con "…").
//
// Nunca abre la base real ni la nube. El PDF lleva nombres: va a `salida`,
// fuera de git. Sin los pagos (la mesa "a confirmar" no se marca).
//
//   python -I tool/copiar_base_solo_lectura.py <copia>
//   flutter test tool/plano_de_una_fiesta_muestra_test.dart
//     --dart-define=copia=<copia de data.db>
//     --dart-define=evento=<id del evento, o "todos": los masivos que vienen con plano>
//     --dart-define=salida=<carpeta, fuera de git>
//     [--dart-define=nombre=<nombre del archivo>]
//
// Sale cada plano dos veces: en la hoja horizontal y en la vertical.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:arguello_events/features/common/services/pdf_service.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/services/plano_de_la_fiesta.dart';
import 'package:arguello_events/models/cliente.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/evento.dart';
import 'package:arguello_events/models/plano_evento.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _copia = String.fromEnvironment('copia');
const _evento = String.fromEnvironment('evento');
const _salida = String.fromEnvironment('salida');
const _nombre = String.fromEnvironment('nombre');

void main() {
  testWidgets('el plano en papel de una fiesta de verdad', (tester) async {
    if (_copia.isEmpty || _evento.isEmpty || _salida.isEmpty) {
      print('Faltan copia, evento o salida: no se corre.');
      return;
    }
    expect(
      _copia.replaceAll('\\', '/').toLowerCase(),
      isNot(endsWith('junior eventos/data.db')),
      reason: 'esto se corre sobre una copia, nunca sobre la base de verdad',
    );
    await tester.runAsync(() async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        File(_copia).absolute.path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      final ids = _evento == 'todos'
          ? [
              for (final r in await db.rawQuery(
                "select e.id from eventos e join planos_evento p on p.evento_id = e.id "
                "where e.modalidad = 'masivo' and e.fecha_evento >= '2026-11-25' "
                "and e.estado <> 'Cancelado' order by e.fecha_evento",
              ))
                '${r['id']}',
            ]
          : [_evento];
      for (final id in ids) {
        final ev = (await db.rawQuery('select * from eventos where id = ?', [id])).single;
        final cli = (await db.rawQuery(
          'select nombre_completo from clientes where id = ?',
          [ev['cliente_id']],
        ))
            .firstOrNull;
        final filaPlano = (await db.rawQuery(
          'select * from planos_evento where evento_id = ?',
          [id],
        ))
            .single;
        final alumnos = [
          for (final r in await db.rawQuery(
            'select * from contratos_alumnos where evento_id = ?',
            [id],
          ))
            ContratoAlumno.fromJson(Map<String, dynamic>.from(r)),
        ];
        final plano = PlanoEvento.fromMap(Map<String, dynamic>.from(filaPlano));
        final armado = plano.armadoONull;
        if (armado == null) continue;
        final nombreCliente = '${cli?['nombre_completo'] ?? 'FIESTA'}';
        final evento = Evento(
          id: id,
          clienteId: '${ev['cliente_id']}',
          tipo: '${ev['tipo']}',
          fechaEvento: DateTime.parse('${ev['fecha_evento']}'),
          estado: EstadoEvento.confirmado,
          modalidad: 'masivo',
          cliente: Cliente(id: '${ev['cliente_id']}', nombreCompleto: nombreCliente),
        );
        final vista = PlanoDeLaFiesta.desde(
          armado: armado,
          config: plano.config,
          alumnos: alumnos,
        );
        Directory(_salida).createSync(recursive: true);
        final base = _nombre.isNotEmpty ? _nombre : nombreCliente.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
        for (final vertical in [false, true]) {
          final bytes = await PdfService.construirPlanoPdf(
            evento,
            vista,
            estilo: plano.estiloPlano ?? EstiloPlano.arquitecto,
            vertical: vertical,
          );
          final f = File('$_salida${Platform.pathSeparator}${base}_${vertical ? 'vertical' : 'horizontal'}.pdf')
            ..writeAsBytesSync(bytes);
          print('── en: ${f.path} (${alumnos.length} alumnos, estilo ${plano.estiloPlano?.nombre})');
        }
      }
      await db.close();
    });
  });
}
