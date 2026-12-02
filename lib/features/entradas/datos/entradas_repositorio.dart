import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../../barra/datos/venta_barra.dart' show MedioBarra;
import 'anulacion_entradas.dart';
import 'caja_entradas.dart';
import 'config_entradas.dart';
import 'correccion_entradas.dart';
import 'movimiento_para_rendir.dart';
import 'venta_entradas.dart';
import 'verificacion_entradas.dart';

export '../../barra/datos/venta_barra.dart' show MedioBarra;
export 'anulacion_entradas.dart';
export 'caja_entradas.dart';
export 'config_entradas.dart';
export 'correccion_entradas.dart';
export 'movimiento_para_rendir.dart';
export 'venta_entradas.dart';
export 'verificacion_entradas.dart';

/// Lo que se lee de la venta de entradas de una fiesta, para todos: quien vende
/// lo necesita para los números del talonario y para saber cuántas de sus
/// lugares ya compró cada familia; el jefe, para verlo todo.
abstract interface class EntradasDeLaFiesta {
  /// El precio de la fiesta. Null: el jefe todavía no puso nada.
  Future<ConfigEntradas?> config(String eventoId);

  /// Las cajas de la fiesta, la más vieja primero.
  Future<List<CajaEntradas>> cajas(String eventoId);

  /// Todas las ventas de la fiesta, anuladas o no, en el orden en que se
  /// hicieron. **Cada una viene con la corrección de sus números que vale**
  /// (`VentaEntradas.correccion`, v87), si el jefe la corrigió: igual en
  /// [ventasDeTodasLasFiestas] y en `ventasDeLaCaja`.
  Future<List<VentaEntradas>> ventas(String eventoId);

  /// Todas las correcciones de números de la fiesta (v87), en el orden en que
  /// se hicieron: el historial de cada venta corregida. La que vale de cada
  /// venta ya viene puesta en la venta.
  Future<List<CorreccionEntradas>> correcciones(String eventoId);

  Future<List<AnulacionEntradas>> anulaciones(String eventoId);

  /// Las ventas de **todas las fiestas** que este equipo tiene, hechas desde
  /// [desde] (1-dic-2026). La entrada bonificada es un solo talonario para
  /// todas las fiestas: VENDER las necesita para avisar un número repetido y
  /// proponer el que sigue. [desde] es el principio de la temporada
  /// (`TemporadaDeEntradas.desde`); null, todas.
  Future<List<VentaEntradas>> ventasDeTodasLasFiestas({DateTime? desde});

  /// Las anulaciones de todas las fiestas, hechas desde [desde].
  Future<List<AnulacionEntradas>> anulacionesDeTodasLasFiestas({DateTime? desde});

  Future<List<VerificacionEntradas>> verificaciones(String eventoId);

  /// Los renglones de las entradas para rendir de la fiesta (v82), anulados o
  /// no, en el orden en que se hicieron: los bloques dados, lo rendido, lo
  /// devuelto, lo que no volvió y las anulaciones. Quien vende los necesita
  /// para no vender un número que tiene otra persona.
  Future<List<MovimientoParaRendir>> paraRendir(String eventoId);
}

/// La caja de quien vende entradas: abre su caja, vende y la cierra. **Solo en
/// el equipo** (la PC o la tablet): la web no vende.
///
/// Nada de acá cobra una cuota ni toca el contrato de un alumno.
abstract interface class EntradasDeLaCaja implements EntradasDeLaFiesta {
  /// La caja abierta de ese operador en esa fiesta **en este equipo**, si hay:
  /// tocar VENDER dos veces la retoma, no abre otra. [operadorId] null: la del
  /// jefe.
  Future<CajaEntradas?> cajaAbierta({
    required String eventoId,
    String? operadorId,
  });

  /// Abre una caja nueva con su cambio inicial (puede ser 0).
  Future<CajaEntradas> abrirCaja({
    required String eventoId,
    String? operadorId,
    String? operadorNombre,
    double cambioInicial = 0,
  });

  /// La cierra, con lo contado si se contó (es opcional, como el arqueo de
  /// cobros; va con su diferencia). Una caja cerrada no se vuelve a cerrar:
  /// devuelve la que ya estaba.
  Future<CajaEntradas> cerrarCaja(
    CajaEntradas caja, {
    double? efectivoContado,
    double? diferencia,
    String? nota,
    required String quien,
  });

  /// **La sesión**: todas las cajas abiertas de ese operador **en este
  /// equipo**, de cualquier fiesta, la que se abrió primero adelante
  /// (1-dic-2026: el cierre de caja va afuera de las fiestas y engloba todo lo
  /// de la sesión, como cobros). [operadorId] null: las del jefe.
  Future<List<CajaEntradas>> cajasAbiertasDeEsteEquipo({String? operadorId});

  /// **Cierra la sesión entera**: todas las cajas abiertas de [operadorId] en
  /// este equipo, **en una sola transacción y con la misma hora**. Lo contado
  /// es de toda la sesión (opcional) y se reparte entre las cajas
  /// (`SesionDeEntradas.repartir`); la nota va en todas. Devuelve las que
  /// cerró (vacío si no había ninguna abierta: no escribe nada).
  Future<List<CajaEntradas>> cerrarSesion({
    String? operadorId,
    double? efectivoContado,
    String? nota,
    required String quien,
  });

  /// **Cierra solas las cajas de este equipo que quedaron abiertas de un día
  /// anterior** (6.9.10, como cobros): sin contar, selladas a las 23:59:59 (de
  /// Argentina) del último día en que tuvieron algo (abrirse o vender). Una caja
  /// vive en un solo equipo: las de otro equipo las cierra el suyo. Devuelve las
  /// que cerró.
  Future<List<CajaEntradas>> cerrarCajasDeOtroDia();

  /// Le agrega o cambia la nota a una caja ya cerrada. Es lo único que cambia
  /// después de cerrar.
  Future<CajaEntradas> anotarCierre(
    CajaEntradas caja, {
    String? nota,
    required String quien,
  });

  /// Guarda una venta con su número, que se da en la misma transacción: dos
  /// seguidas no llevan el mismo. Tira si la caja no está en este equipo o está
  /// cerrada, o si la venta no cierra (`VentaEntradas.nueva`).
  Future<VentaEntradas> vender({
    required CajaEntradas caja,
    String? contratoAlumnoId,
    required String compradorNombre,
    String? compradorDni,
    required List<RenglonEntradas> renglones,
    required MedioBarra medio,
    double efectivo = 0,
    double transferencia = 0,
    double? recibe,
    double recargo = 0,
    double? recargoPct,
    String? numeros,
    required String quien,
  });

  Future<List<VentaEntradas>> ventasDeLaCaja(String cajaId);

  /// Quien se llevó [bloque] para rendir rinde: [vendidas] con su plata y
  /// [devueltas] sin vender, con sus números ([numerosDevueltos], la cantidad
  /// justa). Se puede rendir de a partes.
  ///
  /// **Todo o nada, en una sola transacción:** la venta (si vendió algo, en
  /// [caja], que tiene que estar en la base de este equipo y abierta, como en
  /// [vender]: la de [cajaAbierta]; con su número)
  /// y los renglones `vendio` y `devolvio`, cada uno con su cola. La venta va a
  /// nombre de quien rinde, **sin familia** (`contratoAlumnoId` null) y sin
  /// números, con un solo renglón al precio y con el nombre del día en que se
  /// las llevó, sin descuento.
  ///
  /// **Vuelve a contar lo que le queda al bloque dentro de la transacción**: si
  /// se pasa (otro rindió en el medio), tira `StateError` y no guarda nada. Si
  /// solo devuelve, no pide caja ni plata. Tira `ArgumentError` si lo que se
  /// pide no cierra.
  Future<RendicionDeEntradas> rendir({
    CajaEntradas? caja,
    required MovimientoParaRendir bloque,
    required int vendidas,
    int devueltas = 0,
    List<TramoTalonario> numerosDevueltos = const [],
    MedioBarra medio = MedioBarra.efectivo,
    double efectivo = 0,
    double transferencia = 0,
    double? recibe,
    double recargo = 0,
    double? recargoPct,
    required String quien,
  });

  Future<List<AnulacionEntradas>> anulacionesDeLaCaja(String cajaId);

  /// Cuántas ventas de este equipo esperan subir a la nube.
  Future<int> ventasSinSubir();

  /// Lo demás de la venta de este equipo que espera subir: cajas que se
  /// abrieron o cerraron, anulaciones, verificaciones y precios (20-nov-2026:
  /// la línea de VENDER decía "Todo subido" con la caja cerrada sin subir).
  Future<int> cambiosSinSubir();
}

/// Lo que hace el jefe con la venta de entradas: el precio, anular y "Pago
/// verificado". Las pantallas lo llaman **solo en modo jefe** (doble llave).
abstract interface class EntradasDelJefe implements EntradasDeLaFiesta {
  /// Guarda el precio de la fiesta. Sin cambios contra lo guardado, no escribe
  /// y devuelve lo que había.
  Future<ConfigEntradas> guardarConfig(
    ConfigEntradas config, {
    required String quien,
  });

  /// Anula [venta] con motivo, y dice si devolvieron las entradas y las
  /// pulseras. Anular dos veces devuelve la que ya había.
  Future<AnulacionEntradas> anular(
    VentaEntradas venta, {
    required String motivo,
    required bool devueltas,
    required String quien,
  });

  /// Tilda o destilda "Pago verificado" de [venta].
  Future<VerificacionEntradas> verificar(
    VentaEntradas venta, {
    required bool verificado,
    required String quien,
  });

  /// **Corrige los números de [venta]** (v87, 1-dic-2026): qué números tiene
  /// de verdad cada renglón y de qué talonario salió el papel
  /// ([renglones], uno por renglón de la venta y en su orden). **La venta no
  /// se toca, ni la plata ni la caja**: es otra fila, con motivo, y vale la
  /// última. Se puede corregir las veces que haga falta. Tira `ArgumentError`
  /// si no cierra (`CorreccionEntradas.de`).
  Future<CorreccionEntradas> corregirNumeros(
    VentaEntradas venta, {
    required List<NumerosCorregidos> renglones,
    required String motivo,
    required String quien,
  });

  /// **Vuelve a lo que se anotó al vender**: deja sin efecto las correcciones
  /// de [venta], con motivo (`CorreccionEntradas.vuelta`).
  Future<CorreccionEntradas> volverALoAnotado(
    VentaEntradas venta, {
    required String motivo,
    required String quien,
  });

  /// Le da a [personaNombre] [cantidad] entradas para rendir, con sus números
  /// ([numeros], obligatorios) y el [precio] de hoy con su [nombrePrecio], que
  /// quedan fijos (`MovimientoParaRendir.dio`). [contratoAlumnoId]: si es un
  /// alumno de la fiesta.
  Future<MovimientoParaRendir> darParaRendir({
    required String eventoId,
    required String personaNombre,
    String? personaContacto,
    String? contratoAlumnoId,
    required int cantidad,
    required List<TramoTalonario> numeros,
    required double precio,
    required String nombrePrecio,
    String? nota,
    required String quien,
  });

  /// Da por perdidas [cantidad] de [bloque], con motivo: no entra plata y esos
  /// números quedan anulados para siempre. Vuelve a contar lo que le queda
  /// dentro de la transacción: si se pasa, `StateError`.
  Future<MovimientoParaRendir> noVolvieron(
    MovimientoParaRendir bloque, {
    required int cantidad,
    List<TramoTalonario> numeros = const [],
    required String motivo,
    required String quien,
  });

  /// Anula [movimiento] con motivo: un bloque **sin movimientos vigentes**
  /// (revisado dentro de la transacción; si tiene, `StateError`), un "devolvió"
  /// o un "no volvieron". **Lo vendido no se anula acá**: se anula su venta en
  /// VENTAS. Es otra fila con id fijo: anular dos veces devuelve la que ya
  /// había.
  Future<MovimientoParaRendir> anularDeParaRendir(
    MovimientoParaRendir movimiento, {
    required String motivo,
    required String quien,
  });
}
