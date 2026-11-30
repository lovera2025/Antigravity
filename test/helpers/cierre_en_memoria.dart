// El cierre de caja de verdad (`CierreCajaScreen`) con datos inventados, sin la base ni
// la nube: los cobros del día los da un estado fijo, y la barra es una noche en memoria
// (`noche_de_barra.dart`). Lo usan `test/cierre_por_sector_test.dart` y la ventana de
// prueba `tool/cierre_sector_prueba.dart`.
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:arguello_events/features/barra/providers/barra_providers.dart' show eventosDeLaBarraProvider;
import 'package:arguello_events/features/cierre_caja/providers/entradas_del_dia_provider.dart';
import 'package:arguello_events/features/barra/jefe/barra_jefe_providers.dart';
import 'package:arguello_events/features/barra/providers/barra_del_jefe_provider.dart';
import 'package:arguello_events/features/cierre_caja/models/turno_caja.dart';
import 'package:arguello_events/features/cierre_caja/providers/caja_de_entregas_provider.dart';
import 'package:arguello_events/features/cierre_caja/providers/cierre_caja_provider.dart';
import 'package:arguello_events/features/common/providers/admin_provider.dart';
import 'package:arguello_events/features/entradas/pdf/papeles_de_entradas.dart';
import 'package:arguello_events/features/eventos/services/caja_de_entregas.dart';

import 'entradas_en_memoria.dart';
import 'noche_de_barra.dart';

/// El modo jefe, prendido o apagado desde la prueba.
class ModoJefeDelCierre extends AdminAuthNotifier {
  final bool prendido;

  ModoJefeDelCierre(this.prendido);

  @override
  AdminAuthState build() => AdminAuthState(isAdmin: prendido, modoJefe: prendido);

  void poner(bool si) => state = AdminAuthState(isAdmin: si, modoJefe: si);
}

/// Los cobros del día, fijos: el efectivo y la transferencia del día completo. No lee la
/// base ni sube nada; refrescar no hace nada.
class CierreDePrueba extends CierreCajaNotifier {
  @override
  CierreCajaState build() => CierreCajaState(
        dia: DateTime.utc(2026, 12, 5),
        turno: TurnoCaja.dia,
        corteHorarioAr: 14,
        consolidado: true,
        efectivoBruto: 482300,
        transferenciaBruta: 315000,
        efectivoNeto: 482300,
        transferenciaNeta: 315000,
        totalNeto: 797300,
      );

  @override
  Future<void> refrescarManual() async {}

  /// El mismo cierre, en otro [dia] (la venta de entradas en memoria vende el
  /// 20-nov: ENTRADAS va por día desde la 6.9.10).
  static CierreDePrueba delDia(DateTime dia) => _CierreDePruebaDelDia(dia);

  @override
  Future<void> refrescarEnSilencio() async {}

  @override
  Future<void> aplicarRestriccionOperativa() async {}
}

/// La caja de entregas sin nada entregado: la de una fiesta sin alumnos.
final cajaDeEntregasVacia = CajaDeEntregas.de(
  alumnos: const [],
  todos: const [],
  retiros: const {},
  renglones: const [],
);

/// Todo lo que el cierre necesita, con la barra de [noche] y el reloj fijo la mañana
/// siguiente a TÉCNICA PINAROLI. La venta de entradas va siempre en memoria ([entradas],
/// o una vacía): sin eso, la pestaña ENTRADAS leería la base de verdad del equipo. Lo
/// mismo la caja de entregas ([entregas], por fiesta; si no, vacía).
List<Override> reemplazosDelCierre(
  NocheDeBarra noche, {
  bool modoJefe = true,
  EntradasEnMemoria? entradas,
  CajaDeEntregas Function(String eventoId)? entregas,
  ImprimirEntregasSinCargo? imprimir,
  AbrirCierreDeEntradas? papelDelCierre,
}) =>
    [
      // PAPEL DEL CIERRE de ENTRADAS (22-nov-2026): sin esto, la impresora de
      // una caja cerrada dejaría el PDF en la carpeta del programa.
      abrirCierreDeEntradasProvider.overrideWithValue(
        papelDelCierre ?? (datos, {context}) async {},
      ),
      cajaDeEntregasDeLaFiestaProvider.overrideWith(
        (ref, eventoId) async => entregas?.call(eventoId) ?? cajaDeEntregasVacia,
      ),
      // ENTRADAS por día (6.9.10): las fiestas son las masivas de la barra en
      // memoria; sin esto irían a la base del equipo.
      fiestasDeEntradasDelDiaProvider.overrideWith(
        (ref) async => [
          for (final e in await ref.watch(eventosDeLaBarraProvider.future))
            if (e.modalidad == 'masivo') e,
        ],
      ),
      imprimirEntregasSinCargoProvider.overrideWithValue(
        imprimir ?? (caja, {required fiesta, fechaFiesta, soloDe}) async {},
      ),
      ...(entradas ?? EntradasEnMemoria()).reemplazos,
      ...noche.operadores.reemplazos,
      ...noche.prueba.reemplazos,
      adminAuthProvider.overrideWith(() => ModoJefeDelCierre(modoJefe)),
      cierreCajaProvider.overrideWith(CierreDePrueba.new),
      // Las fiestas ya las da la barra en memoria (`reemplazos`).
      barraDelJefeProvider.overrideWithValue(noche.prueba.barra),
      relojDelJefeProvider.overrideWithValue(() => DateTime(2026, 12, 5, 9)),
    ];

class _CierreDePruebaDelDia extends CierreDePrueba {
  _CierreDePruebaDelDia(this._dia);
  final DateTime _dia;

  @override
  CierreCajaState build() => super.build().copyWith(dia: _dia);
}
