import '../../../models/evento.dart';
import '../../eventos/services/caja_de_entregas.dart' show EntregaDeLaCaja;
import '../datos/entradas_repositorio.dart';
import 'cierre_por_bloques.dart';

/// Lo de una fiesta que hace falta para el día: sus cajas, sus ventas, sus
/// anulaciones y lo entregado sin cargo.
class FiestaDelDia {
  final Evento fiesta;
  final List<CajaEntradas> cajas;
  final List<VentaEntradas> ventas;
  final List<AnulacionEntradas> anulaciones;
  final List<EntregaDeLaCaja> entregas;

  const FiestaDelDia({
    required this.fiesta,
    this.cajas = const [],
    this.ventas = const [],
    this.anulaciones = const [],
    this.entregas = const [],
  });
}

/// Una caja en el cierre del jefe de un día.
class CajaDelDia {
  final CajaEntradas caja;
  final Evento fiesta;

  /// Lo de la caja **ese día** (una caja de varios días aparece en cada uno,
  /// con lo suyo).
  final CierrePorBloques delDia;

  /// La caja entera: la hoja del cierre.
  final CierrePorBloques entera;

  const CajaDelDia({
    required this.caja,
    required this.fiesta,
    required this.delDia,
    required this.entera,
  });

  /// Se cerró ese día (ahí van lo contado y la diferencia).
  bool get cerroEseDia => delDia.contado != null || delDia.diferencia != null || _cerradaEseDia;

  bool get _cerradaEseDia {
    final c = DateTime.tryParse(caja.cerradaAt ?? '');
    return c != null && delDia.dia != null && CierrePorBloques.diaAr(c) == delDia.dia;
  }
}

/// **ENTRADAS en el cierre de caja del jefe, por día** (6.9.10, pedido del
/// usuario el 30-nov-2026: "hoy en entradas sería todas las entradas que vendí
/// y entregué con sus detalles"), como COBROS: todas las cajas que tuvieron
/// algo ese día, de todas las fiestas, cada una con lo suyo de ese día, y el
/// total del día con todo lo entregado sin cargo.
class EntradasDelDia {
  final DateTime dia;
  final List<CajaDelDia> cajas;
  final CierrePorBloques total;

  /// Las fiestas que tuvieron algo ese día (una caja o una entrega).
  final List<Evento> fiestas;

  const EntradasDelDia({
    required this.dia,
    required this.cajas,
    required this.total,
    this.fiestas = const [],
  });

  bool get sinNada => cajas.isEmpty && total.sinNada;

  /// [dia]: el día de Argentina (`CierrePorBloques.diaAr`). [ahora]: hasta
  /// cuándo mirar lo sin cargo de una caja que sigue abierta.
  static EntradasDelDia armar({
    required DateTime dia,
    required Iterable<FiestaDelDia> fiestas,
    required DateTime ahora,
  }) {
    final cajas = <CajaDelDia>[];
    final todasLasCajas = <CajaEntradas>[];
    final todasLasVentas = <VentaEntradas>[];
    final todasLasAnulaciones = <AnulacionEntradas>[];
    final todasLasEntregas = <EntregaDeLaCaja>[];
    for (final f in fiestas) {
      todasLasEntregas.addAll(f.entregas);
      for (final caja in f.cajas) {
        final dias = CierrePorBloques.diasDeLaCaja(caja, f.ventas);
        final cerrada = DateTime.tryParse(caja.cerradaAt ?? '');
        final tuvoAlgo = dias.contains(dia) ||
            (cerrada != null && CierrePorBloques.diaAr(cerrada) == dia);
        if (!tuvoAlgo) continue;
        final entregas = CierrePorBloques.entregasDeLaCaja(caja, f.entregas, hasta: ahora);
        cajas.add(CajaDelDia(
          caja: caja,
          fiesta: f.fiesta,
          delDia: CierrePorBloques.deLaCaja(
            caja,
            f.ventas,
            f.anulaciones,
            entregas: entregas,
            dia: dia,
          ),
          entera: CierrePorBloques.deLaCaja(caja, f.ventas, f.anulaciones, entregas: entregas),
        ));
        todasLasCajas.add(caja);
      }
      todasLasVentas.addAll(f.ventas);
      todasLasAnulaciones.addAll(f.anulaciones);
    }
    cajas.sort((a, b) => a.caja.abiertaAt.compareTo(b.caja.abiertaAt));
    final (desde, hasta) = CierrePorBloques.ventanaDelDia(dia);
    final conAlgo = [
      for (final f in fiestas)
        if (cajas.any((c) => c.fiesta.id == f.fiesta.id) ||
            f.entregas.any((e) => !e.cuando.isBefore(desde) && e.cuando.isBefore(hasta)))
          f.fiesta,
    ];
    return EntradasDelDia(
      dia: dia,
      cajas: cajas,
      fiestas: conAlgo,
      total: CierrePorBloques.delDia(
        dia,
        todasLasCajas,
        todasLasVentas,
        todasLasAnulaciones,
        entregas: todasLasEntregas,
      ),
    );
  }
}
