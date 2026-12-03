// Lo que SACAR necesita de afuera (`PuertosDeSacar`), en memoria: sin base ni
// nube. Lo usan las pruebas del adaptador y de la sección de Editar alumno, y
// las muestras. Los nombres son inventados.
import 'package:arguello_events/features/eventos/services/sacar_mesas.dart';
import 'package:arguello_events/features/eventos/services/sacar_mesas_de_la_app.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/devolucion.dart';
import 'package:arguello_events/models/movimiento_mesas.dart';

const eventoDeSacar = 'e0000000-0000-4000-8000-000000000001';

/// LAPACHO: la principal 10 y la adicional 12 pagada en dos cobros de dos
/// cajas; con [sillas], sillas extra pagadas de a $ 12.000.
ContratoAlumno fichaDeSacar({String numero = '10, 12', int sillas = 0}) =>
    ContratoAlumno(
      id: 'lapacho',
      eventoId: eventoDeSacar,
      nombreAlumno: 'LAPACHO, SOFÍA',
      cantidadAcompanantes: 3,
      montoTotalPactado: 520000 + 12000.0 * sillas,
      saldoDeudor: 450000,
      mesaExtraPrecio: 70000,
      mesaExtraCantidad: 1,
      mesaExtraCuotas: 2,
      sillasExtraCantidad: sillas,
      sillasExtraPrecioTotal: 12000.0 * sillas,
      numeroMesa: numero,
      cursoDivision: '5° A',
    );

Map<String, dynamic> pagoDeSacar(
  String id,
  String concepto,
  double monto,
  String cuando,
  String caja,
) =>
    {
      'id': id,
      'contrato_alumno_id': 'lapacho',
      'concepto': concepto,
      'monto': monto,
      'monto_gross': monto,
      'fecha_pago': cuando,
      'created_at': cuando,
      'sesion_caja_id': caja,
      'anulado': 0,
    };

class PuertosDeSacarEnMemoria implements PuertosDeSacar {
  ContratoAlumno laFicha = fichaDeSacar();
  List<Map<String, dynamic>> losPagos = [
    pagoDeSacar('m1', 'Mesa Extra (1/2)', 35000, '2026-10-10T15:00:00Z', 'A'),
    pagoDeSacar('m2', 'Mesa Extra (2/2)', 35000, '2026-11-10T15:00:00Z', 'B'),
  ];
  final lasDevoluciones = <Devolucion>[];
  Set<int> lasFijadas = {};
  int compradas = 0;

  /// Cómo está cada caja. Sin anotar: cerrada el 1/12, en otra PC.
  final cajas = <String, ({DateTime? cerradaAt, bool deEstaPc})>{};
  final horasGuardadas = <Map<String, DateTime>>[];
  int? otraPc = 0;
  bool baja = true;
  int bajadas = 0;

  /// Lo que pasa entre que se muestra y se guarda (la otra PC cobró algo).
  void Function()? alBajar;

  final guardados = <({
    SacarDelContrato cambio,
    Map<String, dynamic>? datos,
    MovimientoMesas? movimiento,
    String medio,
    String motivo,
  })>[];
  int despuesLlamado = 0;

  @override
  Future<ContratoAlumno?> ficha(String contratoId) async => laFicha;

  @override
  Future<List<Map<String, dynamic>>> pagos(String contratoId) async =>
      [for (final p in losPagos) Map.of(p)];

  @override
  Future<List<Devolucion>> devoluciones(String contratoId) async =>
      List.of(lasDevoluciones);

  @override
  Future<Set<int>> fijadas(String eventoId, String contratoId) async =>
      lasFijadas;

  @override
  Future<int> entradasCompradasAparte(String eventoId, String contratoId) async =>
      compradas;

  @override
  Future<int?> mesasDeOtraPcSinBajar(String eventoId) async => otraPc;

  @override
  Future<bool> bajarLoUltimo() async {
    bajadas++;
    alBajar?.call();
    return baja;
  }

  @override
  Future<String?> guardar({
    required SacarDelContrato cambio,
    required String eventoId,
    required Map<String, dynamic>? datosDeLaFicha,
    required String medio,
    required String motivo,
    required String? quien,
    required MovimientoMesas? movimiento,
    required DateTime ahora,
    required Map<String, DateTime> horaPorCaja,
  }) async {
    horasGuardadas.add(horaPorCaja);
    guardados.add((
      cambio: cambio,
      datos: datosDeLaFicha,
      movimiento: movimiento,
      medio: medio,
      motivo: motivo,
    ));
    laFicha = cambio.editado!.copyWith(
      numeroMesa: cambio.numeroMesaNuevo ?? laFicha.numeroMesa,
    );
    if (!cambio.hayQueDevolver) return null;
    for (final p in cambio.pedazos) {
      losPagos.add({
        ...pagoDeSacar('neg-${p.pagoId}', p.concepto, -p.monto, p.fechaCobro,
            p.sesionCajaId ?? ''),
        'monto_gross': -p.gross,
      });
      lasDevoluciones.add(Devolucion(
        id: 'dv-${p.pagoId}',
        acto: 'acto1',
        eventoId: eventoId,
        contratoAlumnoId: 'lapacho',
        que: cambio.que == QueSeSaca.sillas
            ? Devolucion.queSillas
            : Devolucion.queMesa,
        mesa: cambio.mesaQueSale,
        cantidad: cambio.cantidad,
        monto: p.monto,
        montoGross: p.gross,
        medioPago: medio,
        sesionCajaId: p.sesionCajaId,
        pagoId: p.pagoId,
        renglonId: 'neg-${p.pagoId}',
        fechaCobro: p.fechaCobro,
        motivo: motivo,
        hechoPor: quien,
        createdAt: ahora,
        updatedAt: ahora,
      ));
    }
    return 'acto1';
  }

  @override
  Future<String?> despues({
    required SacarDelContrato cambio,
    required String eventoId,
    required DateTime ahora,
  }) async {
    despuesLlamado++;
    return null;
  }

  @override
  Future<({DateTime? cerradaAt, bool deEstaPc})?> estadoDeLaCaja(
    String sesionCajaId,
  ) async =>
      cajas[sesionCajaId] ??
      (cerradaAt: DateTime.utc(2026, 12, 1, 23), deEstaPc: false);

  @override
  Future<String> nombreDeLaCaja(String? sesionCajaId) async => switch (sesionCajaId) {
        'A' => 'la caja del 10/10 (Maxi)',
        'B' => 'la caja del 10/11 (jefe)',
        'C' => 'la caja del 20/10 (jefe)',
        'D' => 'la caja del 15/11 (Maxi)',
        _ => 'un cobro sin caja',
      };
}
