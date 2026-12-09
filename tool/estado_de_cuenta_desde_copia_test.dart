// El Estado de cuenta de uno o varios alumnos, sacado de una COPIA de la base con el código de esta rama
// (9-dic-2026: para entregar el papel con la explicación de la mora antes de publicar la versión).
//
// Arma el papel por el mismo camino que el botón PDF del plan: los pagos enriquecidos, la mora cobrada, la
// mora pendiente y su arrastre, con la letra de la app.
//
// NUNCA abre la base real: trabaja sobre una copia de la copia. Los PDF llevan nombres de alumnos: <salida>
// va fuera del repositorio (build/ no va a git).
//
//   flutter test tool/estado_de_cuenta_desde_copia_test.dart
//     --dart-define=copia=<data.db copiada con VACUUM INTO>
//     --dart-define=salida=<carpeta fuera del repositorio>
//     --dart-define=alumnos=<id de contrato>;<id de contrato>

// ignore_for_file: avoid_print

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printing/printing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:arguello_events/features/common/services/pdf_service.dart';
import 'package:arguello_events/features/eventos/repositories/mora_congelada_repository.dart';
import 'package:arguello_events/features/eventos/services/concepto_pago_display.dart';
import 'package:arguello_events/features/eventos/services/mora_cuota_calculator.dart';
import 'package:arguello_events/features/eventos/services/mora_tracked_origen.dart';
import 'package:arguello_events/features/eventos/services/recibo_de_un_cobro.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/evento.dart';

const _copia = String.fromEnvironment('copia');
const _salida = String.fromEnvironment('salida');
const _alumnos = String.fromEnvironment('alumnos');

/// La Outfit de la app, en la memoria del paquete (en flutter test no hay red para bajarla).
Future<void> _letrasDeLaApp() async {
  for (final nombre in ['Outfit-Regular', 'Outfit-Bold']) {
    final f = File('assets${Platform.pathSeparator}google_fonts${Platform.pathSeparator}$nombre.ttf');
    await PdfBaseCache.defaultCache.add(nombre, f.readAsBytesSync());
  }
}

String _archivo(String s) =>
    s.replaceAll(RegExp(r'[^A-Za-zÁÉÍÓÚÑáéíóúñ0-9 ,_-]'), '').replaceAll(',', '').replaceAll(' ', '_');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el Estado de cuenta desde una copia', () async {
    expect(_copia, isNotEmpty, reason: 'Falta --dart-define=copia=...');
    expect(_salida, isNotEmpty, reason: 'Falta --dart-define=salida=...');
    expect(_alumnos, isNotEmpty, reason: 'Falta --dart-define=alumnos=...');
    final real = '${Platform.environment['USERPROFILE']}\\Documents\\Junior Eventos\\data.db';
    expect(File(_copia).absolute.path.toLowerCase(), isNot(File(real).absolute.path.toLowerCase()),
        reason: 'Nunca sobre la base real: solo sobre una copia.');

    final temp = Directory.systemTemp.createTempSync('estado_de_cuenta');
    final copia = '${temp.path}${Platform.pathSeparator}copia.db';
    File(_copia).copySync(copia);
    Directory(_salida).createSync(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => temp.path,
    );

    await _letrasDeLaApp();
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(copia);
    try {
      await MoraCongeladaRepository.cargarRegistroEn(db);
      for (final id in _alumnos.split(';').map((s) => s.trim())) {
        if (id.isEmpty) continue;
        final filas = await db.query('contratos_alumnos', where: 'id = ?', whereArgs: [id]);
        if (filas.isEmpty) {
          print('No está el contrato $id');
          continue;
        }
        final c = ContratoAlumno.fromJson(Map<String, dynamic>.from(filas.first));
        final ev = await db.query('eventos', where: 'id = ?', whereArgs: [c.eventoId]);
        final eventoJson = Map<String, dynamic>.from(ev.first);
        final cl = await db.query('clientes', where: 'id = ?', whereArgs: [eventoJson['cliente_id']]);
        if (cl.isNotEmpty) eventoJson['clientes'] = Map<String, dynamic>.from(cl.first);
        final evento = Evento.fromJson(eventoJson);
        final pagos = (await db.query('pagos_contrato_alumno', where: 'contrato_alumno_id = ?', whereArgs: [c.id]))
            .map((p) => Map<String, dynamic>.from(p))
            .toList();
        final vivos = pagos.where((p) => ((p['anulado'] as num?)?.toInt() ?? 0) == 0).toList();

        final enriquecidos = ConceptoPagoDisplay.enriquecerPagosHistorial(c, vivos);
        var plan = 0.0, mora = 0.0, cargo = 0.0;
        for (final p in enriquecidos) {
          final m = (p['monto'] as num).toDouble();
          if (ConceptoPagoDisplay.esMora(p)) {
            mora += m;
          } else if (ConceptoPagoDisplay.esCargoCanal(p)) {
            cargo += m;
          } else {
            plan += m;
          }
        }
        final tracked = c.moraPendienteTracked.clamp(0.0, double.infinity);
        final bytes = await PdfService.construirEstadoCuentaAlumnoPdf(
          alumno: c,
          evento: evento,
          pagos: enriquecidos,
          totalPlanAbonado: plan,
          totalMoraCobrada: mora,
          totalCargoCanal: cargo,
          moraPendiente: MoraCuotaCalculator.moraPendienteOperativa(
            contrato: c,
            moraCobradaHistorial: ReciboDeUnCobro.moraCobradaHistorial(pagos),
          ),
          arrastreMora: tracked <= 0.01
              ? const []
              : MoraTrackedOrigen.inferir(
                  contratoBase: c,
                  pagos: pagos,
                  trackedMonto: tracked,
                  recorte: MoraOrigenRecorte.loQueQueda,
                ),
        );
        final destino = File('$_salida${Platform.pathSeparator}Estado_de_cuenta_${_archivo(c.nombreAlumno)}.pdf');
        destino.writeAsBytesSync(bytes);
        print('${c.nombreAlumno}: ${destino.path}');
      }
    } finally {
      await db.close();
    }
  });
}
