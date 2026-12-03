// LIBERAR SUS MESAS (6.9.13): a una familia de baja que conserva sus mesas, el
// jefe se las libera desde su tarjeta del PLANO. Se prueba la pantalla del
// plano entera, con todo en memoria (`helpers/plano_en_memoria.dart`).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/plano/dibujo/pintor_plano.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/modelo/armado_salon.dart';
import 'package:arguello_events/features/plano/modelo/medidas_salon.dart';
import 'package:arguello_events/features/plano/services/armar_a_medida.dart';
import 'package:arguello_events/features/plano/services/cambios_de_mesa.dart';
import 'package:arguello_events/features/plano/widgets/vista_plano.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/evento.dart';
import 'package:arguello_events/models/movimiento_mesas.dart';
import 'package:arguello_events/models/plano_evento.dart';

import 'helpers/plano_en_memoria.dart';

const _eventoId = 'e0000000-0000-4000-8000-000000000001';
final _ahora = DateTime.utc(2026, 12, 3, 15);

ContratoAlumno _alumno(
  String id,
  String nombre, {
  int extras = 0,
  List<int> mesas = const [],
}) =>
    ContratoAlumno(
      id: id,
      eventoId: _eventoId,
      nombreAlumno: nombre,
      cantidadAcompanantes: 3,
      montoTotalPactado: 300000 + 70000.0 * extras,
      saldoDeudor: 0,
      mesaExtraPrecio: 70000.0 * extras,
      mesaExtraCantidad: extras,
      numeroMesa:
          mesas.isEmpty ? null : MesasExtraUtils.formatearAsignacionMesas(mesas),
      cursoDivision: '5° B',
    );

List<ContratoAlumno> _alumnos() => [
      _alumno('gomez', 'GÓMEZ, SOFÍA', mesas: [8]),
      _alumno('chaja', '[BAJA] CHAJÁ, PEDRO', extras: 1, mesas: [14, 15]),
    ];

ArmadoSalon _armado() => ArmarAMedida.armar(
      const OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: 40),
    ).armado;

final _evento = Evento(
  id: _eventoId,
  clienteId: 'c0000000-0000-4000-8000-000000000001',
  tipo: 'Recepción',
  fechaEvento: DateTime(2026, 12, 12),
  estado: EstadoEvento.confirmado,
  modalidad: 'masivo',
);

PlanoEvento _plano({ConfigPlano config = ConfigPlano.vacia}) =>
    PlanoEvento.nuevo(
      eventoId: _eventoId,
      armado: _armado(),
      estilo: EstiloPlano.arquitecto,
      modo: ModoSorteo.entera,
      ahora: _ahora,
    ).copyWith(config: config, ahora: _ahora);

String _dicho(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('aviso_del_pie_texto'))).data!;

/// Toca una mesa del plano, como con el mouse: se elige su familia.
Future<void> _tocarMesa(WidgetTester tester, int numero) async {
  final vista = tester.widget<VistaPlano>(find.byType(VistaPlano));
  final caja = tester.getRect(find.byType(VistaPlano));
  final m = vista.armado.mesa(numero)!;
  final punto = EncuadrePlano.de(vista.armado.hoja(m.hoja)!.caja, caja.size)
      .aPantalla(Offset(m.x, m.y));
  await tester.tapAt(caja.topLeft + punto);
  await asentar(tester);
}

void main() {
  Future<MundoDelPlano> abrir(
    WidgetTester tester, {
    bool esJefe = true,
    ConfigPlano config = ConfigPlano.vacia,
  }) =>
      montarPlanoDeLaFiesta(
        tester,
        evento: _evento,
        plano: _plano(config: config),
        alumnos: _alumnos(),
        esJefe: esJefe,
      );

  testWidgets('LIBERAR: la familia de baja deja sus dos mesas, con su renglón, '
      'sus fijadas y la puerta al día; sin DESHACER', (tester) async {
    final mundo = await abrir(
      tester,
      config: ConfigPlano.vacia.copyWith(fijadas: {
        14: const MesaFijada(alumnoId: 'chaja'),
      }),
    );
    await _tocarMesa(tester, 14);
    expect(
      find.textContaining('Si no vuelve, liberá sus mesas desde acá.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('liberar_de_baja')));
    await asentar(tester);

    // Antes de guardar, dice qué va a pasar. Sin pedir un motivo.
    expect(find.text('Liberar las mesas de CHAJÁ'), findsOneWidget);
    expect(find.textContaining('14, 15 → sin mesa'), findsOneWidget);
    expect(find.textContaining('No se deshace'), findsOneWidget);
    expect(find.byKey(const Key('motivo')), findsNothing);
    expect(mundo.contratos.asignaciones, isEmpty);
    await tester.tap(find.byKey(const Key('confirmar')));
    await asentar(tester);

    expect(mundo.contratos.asignaciones, [
      {'chaja': null},
    ]);
    final renglon = mundo.contratos.movimientos.single;
    expect(renglon.tipo, TipoMovimientoMesas.mover);
    expect(renglon.motivo, CambiosDeMesa.motivoBaja);
    expect(renglon.antes, {'chaja': '14, 15'});
    expect(renglon.despues, {'chaja': null});
    // Su fijada se fue con las mesas.
    expect(mundo.planos.guardados.last.config.fijadas, isEmpty);
    // La puerta sigue al salón.
    expect(mundo.puerta.alDia, [_eventoId]);
    // Antes de guardar se bajó lo último de la nube.
    expect(mundo.bajadas, 1);

    expect(ocupantesDibujados(tester)[14], isEmpty);
    expect(ocupantesDibujados(tester)[15], isEmpty);
    expect(_dicho(tester), 'Se liberaron las mesas de CHAJÁ: la 14 y la 15.');
    expect(find.byKey(const Key('aviso_del_pie_accion')), findsNothing);
  });

  testWidgets('sin internet no se libera, y dice por qué', (tester) async {
    final mundo = await abrir(tester);
    await _tocarMesa(tester, 14);
    mundo.sinInternet();
    await tester.tap(find.byKey(const Key('liberar_de_baja')));
    await asentar(tester);
    await tester.tap(find.byKey(const Key('confirmar')));
    await asentar(tester);
    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.textContaining('hace falta internet'), findsOneWidget);
    expect(find.text('SEGUIR'), findsNothing);
    await tester.tap(find.text('ENTENDIDO'));
    await asentar(tester);
    expect(mundo.contratos.asignaciones, isEmpty);
    expect(ocupantesDibujados(tester)[14], ['chaja']);
  });

  testWidgets('si no se puede bajar lo último de la nube, tampoco',
      (tester) async {
    final mundo = await abrir(tester);
    await _tocarMesa(tester, 14);
    mundo.sinBajada();
    await tester.tap(find.byKey(const Key('liberar_de_baja')));
    await asentar(tester);
    await tester.tap(find.byKey(const Key('confirmar')));
    await asentar(tester);
    expect(find.textContaining('hace falta internet'), findsOneWidget);
    await tester.tap(find.text('ENTENDIDO'));
    await asentar(tester);
    expect(mundo.contratos.asignaciones, isEmpty);
  });

  testWidgets('arrepentirse en el cartel no cambia nada', (tester) async {
    final mundo = await abrir(tester);
    await _tocarMesa(tester, 14);
    await tester.tap(find.byKey(const Key('liberar_de_baja')));
    await asentar(tester);
    await tester.tap(find.text('CANCELAR'));
    await asentar(tester);
    expect(mundo.contratos.asignaciones, isEmpty);
    expect(mundo.bajadas, 0);
    expect(ocupantesDibujados(tester)[15], ['chaja']);
  });

  testWidgets('sin modo jefe, el botón se ve apagado y no se libera nada',
      (tester) async {
    final mundo = await abrir(tester, esJefe: false);
    await _tocarMesa(tester, 14);
    final boton = tester
        .widget<ButtonStyleButton>(find.byKey(const Key('liberar_de_baja')));
    expect(boton.onPressed, isNull);
    expect(find.byKey(const Key('motivo_liberar_de_baja')), findsOneWidget);
    expect(mundo.contratos.asignaciones, isEmpty);
  });
}
