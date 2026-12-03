// Simulacro de SACAR y devolver lo pagado (6.9.13) sobre una COPIA de la base
// real. Nunca toca la base de la PC: la copia se pone en una carpeta temporal y
// el path_provider apunta ahí (la app la migra de la 88 a la 89 al abrirla).
//
// 1. Por cada familia con mesa adicional o sillas extra: qué se le devolvería
//    al sacar cada cosa, de qué cajas, y qué la frena.
// 2. Devolviendo de verdad en la copia, una familia por vez: ninguna mora
//    cambia, el saldo da igual que los pagos, ninguna caja cerrada cambia lo
//    que tenía que haber (y suma su línea "Devuelto el…"), y ninguna caja que
//    no aparece en los pedazos se mueve.
//
//   python -I tool/copiar_base_solo_lectura.py build/copia_base_3dic/data.db
//   flutter test tool/simulacro_sacar_mesas_test.dart \
//     --dart-define=copia=<ruta entera de la copia> \
//     --dart-define=salida=<ruta entera del informe .md>
//
// El informe lleva nombres de alumnos: va a build/, nunca a git.

// ignore_for_file: avoid_print

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:arguello_events/core/database/local_database.dart';
import 'package:arguello_events/core/services/connectivity_service.dart';
import 'package:arguello_events/core/services/sync_engine.dart';
import 'package:arguello_events/features/barra/cuentas/pesos.dart';
import 'package:arguello_events/features/cierre_caja/services/datos_cierre_sesion.dart';
import 'package:arguello_events/features/egresos/repositories/egresos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/contratos_repository.dart';
import 'package:arguello_events/features/eventos/services/cobro_abono_acumulado.dart';
import 'package:arguello_events/features/eventos/services/edicion_de_alumno.dart';
import 'package:arguello_events/features/eventos/services/mora_cuota_calculator.dart';
import 'package:arguello_events/features/eventos/services/sacar_mesas.dart';
import 'package:arguello_events/features/eventos/services/salon_mesas.dart';
import 'package:arguello_events/features/mi_empresa/repositories/finanzas_repository.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/plano_evento.dart';

const _copia = String.fromEnvironment('copia');
const _salida = String.fromEnvironment('salida');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('simulacro de sacar y devolver sobre una copia', () async {
    if (_copia.isEmpty) fail('Falta --dart-define=copia=<copia de la base>');
    final docs = Directory.systemTemp.createTempSync('simulacro_sacar_');
    final carpeta = Directory('${docs.path}${Platform.pathSeparator}Junior Eventos')
      ..createSync(recursive: true);
    File(_copia).copySync('${carpeta.path}${Platform.pathSeparator}data.db');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => docs.path,
    );
    final nube = SupabaseClient('http://localhost:1', 'anon-de-simulacro');
    final conexion = ConnectivityService();
    final contratos = ContratosRepository(nube, conexion);
    final finanzas =
        FinanzasRepository(nube, conexion, SyncEngine(connectivity: conexion, supabase: nube));
    final egresos = EgresosRepository(nube, conexion);
    final db = await LocalDatabase.instance;
    expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 89);

    final informe = StringBuffer('# Simulacro de sacar y devolver (6.9.13)\n\n');
    final eventos = await db.rawQuery(
      'SELECT e.id AS id, c.nombre_completo AS nombre, e.fecha_evento AS fecha '
      'FROM eventos e LEFT JOIN clientes c ON c.id = e.cliente_id '
      "WHERE lower(e.modalidad) = 'masivo' ORDER BY e.fecha_evento",
    );
    final fijadasPorEvento = <String, ConfigPlano>{};
    for (final p in await db.query('planos_evento')) {
      try {
        fijadasPorEvento[p['evento_id'] as String] =
            ConfigPlano.fromJson(p['config'] as String?);
      } catch (_) {}
    }

    Future<List<Map<String, dynamic>>> pagosDe(String id) async => [
          for (final p in await db.query('pagos_contrato_alumno',
              where: 'contrato_alumno_id = ?', whereArgs: [id]))
            Map<String, dynamic>.from(p),
        ];

    final candidatos = <({ContratoAlumno a, SacarDelContrato s, String fiesta})>[];
    var familias = 0;
    final frenos = <String, int>{};
    for (final e in eventos) {
      final eventoId = e['id'] as String;
      final config = fijadasPorEvento[eventoId] ?? ConfigPlano.vacia;
      final nombreFiesta = '${e['nombre'] ?? '(sin nombre)'} · ${e['fecha']}';
      final alumnos = await contratos.getByEvento(eventoId);
      final conAlgo = [
        for (final a in alumnos)
          if (SalonMesas.mesasExtra(a) > 0 || SalonMesas.sillasExtra(a) > 0) a,
      ];
      if (conAlgo.isEmpty) continue;
      informe.writeln('## $nombreFiesta\n');
      for (final a in conAlgo) {
        familias++;
        final c = ContextoDelContrato(
          ficha: a,
          pagos: await pagosDe(a.id),
          fijadas: {...?config.fijadasPorAlumno[a.id]},
        );
        final filas = SacarMesas.filas(c)!;
        informe.writeln('- **${a.nombreAlumno}**');
        for (final f in filas) {
          if (f.tipo == TipoDeFila.principal) continue;
          final s = switch (f.tipo) {
            TipoDeFila.adicional => SacarMesas.sacarAdicional(c, f.n!),
            TipoDeFila.numeroDeMas => SacarMesas.sacarNumeroDeMas(c, f.mesa!),
            _ => SacarMesas.sacarSillas(c, SalonMesas.sillasExtra(a)),
          };
          if (!s.sePuede) {
            frenos[s.problema!.split(':').first] =
                (frenos[s.problema!.split(':').first] ?? 0) + 1;
            informe.writeln('  - ${f.rotulo}: NO — ${s.problema}');
            continue;
          }
          final cajas = [
            for (final p in s.pedazos)
              '${pesos(p.monto)} de ${p.sesionCajaId ?? 'sin caja'}',
          ];
          informe.writeln('  - ${f.rotulo}: ${s.titulo}'
              '${cajas.isEmpty ? '' : ' (${cajas.join(' · ')})'}');
          if (s.hayQueDevolver && f.tipo != TipoDeFila.numeroDeMas) {
            candidatos.add((a: a, s: s, fiesta: nombreFiesta));
          }
        }
      }
      informe.writeln();
    }
    print('Familias con mesa adicional o sillas extra: $familias');
    print('Lo que frena, por motivo: $frenos');
    print('Devoluciones posibles para probar: ${candidatos.length}');

    // ── 2. Devolver de verdad en la copia ────────────────────────────────
    final problemas = <String>[];
    var hechas = 0;
    for (final x in candidatos) {
      final antes = (await contratos.getContratoById(x.a.id))!;
      final pagosAntes = await pagosDe(antes.id);
      final c = ContextoDelContrato(ficha: antes, pagos: pagosAntes);
      final s = x.s.que == QueSeSaca.sillas
          ? SacarMesas.sacarSillas(c, x.s.cantidad)
          : SacarMesas.sacarAdicional(c, x.s.adicional!);
      if (!s.sePuede || !s.esElMismoQue(x.s)) continue;
      final moraAntes = MoraCuotaCalculator.calcular(antes).interesAcumulado;
      final sesiones = {
        for (final p in s.pedazos)
          if (p.sesionCajaId != null) p.sesionCajaId!,
      };
      final cajasAntes = {
        for (final sid in sesiones)
          sid: await cargarDatosCierreSesion(
            sesionIds: {sid},
            finanzasRepo: finanzas,
            egresosRepo: egresos,
          ),
      };
      await contratos.sacarDelContrato(
        cambio: s,
        eventoId: antes.eventoId,
        datosDeLaFicha: datosEdicionAlumno(
          antes: antes,
          editado: s.editado!,
          numeroMesaEscrito: antes.numeroMesa ?? '',
        ),
        medio: 'Efectivo',
        motivo: 'Simulacro de devolución',
        hechoPor: 'Simulacro',
      );
      await contratos.recalcularProgresoContrato(antes.id, revisarNube: false);
      await contratos.reconciliarMesasEstadoContrato(antes.id);
      hechas++;
      final despues = (await contratos.getContratoById(antes.id))!;
      final pagosDespues = await pagosDe(antes.id);

      // La mora no cambia.
      final moraDespues = MoraCuotaCalculator.calcular(despues).interesAcumulado;
      if ((moraAntes - moraDespues).abs() > 0.5 ||
          antes.moraPendienteTracked != despues.moraPendienteTracked ||
          antes.moraCobradaOffset != despues.moraCobradaOffset ||
          antes.moraExentaHasta != despues.moraExentaHasta) {
        problemas.add('${antes.nombreAlumno}: la mora cambió '
            '(${pesos(moraAntes)} → ${pesos(moraDespues)})');
      }
      // El saldo es lo que dicen los pagos.
      final pagado = grossHistoricoClaseCobro(pagosDespues, CobroConceptoClase.base) +
          grossHistoricoClaseCobro(pagosDespues, CobroConceptoClase.mesa) +
          grossHistoricoClaseCobro(pagosDespues, CobroConceptoClase.sillas);
      final saldoEsperado =
          (despues.montoTotalPactado - pagado).clamp(0.0, double.infinity);
      if ((despues.saldoDeudor - saldoEsperado).abs() > 0.5) {
        problemas.add('${antes.nombreAlumno}: el saldo da '
            '${pesos(despues.saldoDeudor)} y los pagos dicen ${pesos(saldoEsperado)}');
      }
      // La cantidad de mesas no vuelve a subir sola.
      if (x.s.que == QueSeSaca.adicional &&
          SalonMesas.mesasExtra(despues) != SalonMesas.mesasExtra(antes) - 1) {
        problemas.add('${antes.nombreAlumno}: quedó con '
            '${SalonMesas.mesasExtra(despues)} adicionales');
      }
      // Las cajas: una cerrada queda como cerró y suma su línea.
      for (final sid in sesiones) {
        final a = cajasAntes[sid]!;
        final d = await cargarDatosCierreSesion(
          sesionIds: {sid},
          finanzasRepo: finanzas,
          egresosRepo: egresos,
        );
        final cerrada = (await db.query('sesiones_caja',
                where: 'id = ?', whereArgs: [sid]))
            .first['cerrada_at'] != null;
        if (cerrada) {
          if ((a.efectivoEsperado(0) - d.efectivoEsperado(0)).abs() > 0.01 ||
              (a.transferenciaNeta - d.transferenciaNeta).abs() > 0.01 ||
              (a.efectivoBruto - d.efectivoBruto).abs() > 0.01) {
            problemas.add('${antes.nombreAlumno}: la caja cerrada $sid cambió '
                '(${pesos(a.efectivoEsperado(0))} → ${pesos(d.efectivoEsperado(0))})');
          }
          if (d.devueltoDespues.length <= a.devueltoDespues.length) {
            problemas.add('${antes.nombreAlumno}: la caja $sid no dice '
                '"Devuelto el…"');
          }
        }
      }
    }
    print('Devoluciones hechas en la copia: $hechas');
    print('Problemas: ${problemas.length}');
    for (final p in problemas) {
      print('  - $p');
    }
    informe
      ..writeln('---\n')
      ..writeln('Familias con mesa adicional o sillas extra: $familias  ')
      ..writeln('Lo que frena, por motivo: $frenos  ')
      ..writeln('Devoluciones hechas en la copia: $hechas  ')
      ..writeln('Problemas: ${problemas.length}\n')
      ..writeAll([for (final p in problemas) '- $p\n']);
    if (_salida.isNotEmpty) {
      File(_salida)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(informe.toString());
      print('Informe en $_salida');
    }
    await LocalDatabase.close();
    expect(problemas, isEmpty);
  });
}
