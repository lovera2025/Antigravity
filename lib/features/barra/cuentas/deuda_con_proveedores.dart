import 'dart:math' as math;

import '../datos/proveedores_barra.dart';
import 'cuenta_del_proveedor.dart';
import 'proveedor_del_producto.dart';

// **Lo que se le debe a cada proveedor, lo pagado y lo que falta** (8-dic-2026, el usuario:
// "filtro por proveedor … discriminando lo ya pagado de lo pendiente"). Pura, sin base ni
// pantalla, **todo en centavos**. Solo la ve el jefe.
//
// Lo que se le debe sale de la cuenta de siempre (`CuentaDelProveedor`: vendidas + perdidas
// + consumidas × precio de lista, con las botellas de los tragos), **por fiesta y producto**;
// lo pagado, de los renglones de los pagos no anulados. **Nada se marca "pagado" a mano**:
// pagado es que no falta nada. Si después de pagar llegan ventas de una tablet o cambia el
// precio de lista, vuelve a aparecer solo lo que falta.

/// Un producto en una fiesta: lo que se le debe por él, lo pagado y lo que falta.
class DeudaDeUnaFiesta {
  final String eventoId;
  final String fiesta;
  final String productoId;
  final String producto;

  /// Lo que se usó (latas, botellas; las de los tragos, calculadas).
  final double usadas;

  /// El precio de lista por unidad, en centavos. Null: falta (no se puede pagar todavía).
  final int? lista;
  final int debe;
  final int pagado;

  const DeudaDeUnaFiesta({
    required this.eventoId,
    required this.fiesta,
    required this.productoId,
    required this.producto,
    required this.usadas,
    required this.lista,
    required this.debe,
    required this.pagado,
  });

  int get falta => math.max(0, debe - pagado);
  bool get faltaLaLista => lista == null;

  /// Cuántas quedan por pagar (lo que falta en unidades, redondeado).
  int get cuantasFaltan {
    final l = lista;
    if (l == null || l <= 0) return 0;
    return (falta / l).round();
  }
}

/// Un producto, juntando las fiestas.
class DeudaDeUnProducto {
  final String productoId;
  final String nombre;
  final PorQueEsDeEse? porQue;
  final List<DeudaDeUnaFiesta> fiestas;

  const DeudaDeUnProducto({required this.productoId, required this.nombre, this.porQue, required this.fiestas});

  int get debe => fiestas.fold(0, (s, f) => s + f.debe);
  int get pagado => fiestas.fold(0, (s, f) => s + f.pagado);
  int get falta => fiestas.fold(0, (s, f) => s + f.falta);
  double get usadas => fiestas.fold(0.0, (s, f) => s + f.usadas);
  bool get faltaLaLista => fiestas.any((f) => f.faltaLaLista);

  /// El precio de lista si es el mismo en todas las fiestas; null si varía o falta.
  int? get lista {
    final l = {for (final f in fiestas) f.lista};
    return l.length == 1 ? l.single : null;
  }

  /// Se puede pagar: falta algo (de las fiestas con precio de lista; las que no lo tienen,
  /// no entran hasta que se cargue).
  bool get sePuedePagar => falta > 0;
}

/// Un proveedor (o "sin proveedor", con [proveedor] null) y sus productos.
class DeudaConUnProveedor {
  final ProveedorBarra? proveedor;
  final List<DeudaDeUnProducto> productos;

  const DeudaConUnProveedor({required this.proveedor, required this.productos});

  String get nombre => proveedor?.nombre ?? 'Sin proveedor';
  int get debe => productos.fold(0, (s, p) => s + p.debe);
  int get pagado => productos.fold(0, (s, p) => s + p.pagado);
  int get falta => productos.fold(0, (s, p) => s + p.falta);
}

/// **La cuenta de lo que se le debe a cada proveedor.**
class DeudaConLosProveedores {
  /// Los proveedores con algo, por nombre; "Sin proveedor" al final.
  final List<DeudaConUnProveedor> porProveedor;

  const DeudaConLosProveedores(this.porProveedor);

  int get debe => porProveedor.fold(0, (s, p) => s + p.debe);
  int get pagado => porProveedor.fold(0, (s, p) => s + p.pagado);
  int get falta => porProveedor.fold(0, (s, p) => s + p.falta);

  DeudaConUnProveedor? delProveedor(String? id) =>
      porProveedor.where((d) => d.proveedor?.id == id).firstOrNull;

  /// Lo que no tiene proveedor (hay que elegirlo antes de pagarlo).
  DeudaConUnProveedor? get sinProveedor => delProveedor(null);

  /// Lo pagado **a cada proveedor** por cada fiesta y producto: los renglones de los pagos
  /// **no anulados**. Va atado al proveedor: si después se cambia de quién es un producto, lo
  /// pagado al anterior no cuenta para el nuevo (revisión del 9-dic).
  static Map<(String, String, String), int> pagadoPor(Iterable<PagoAProveedor> pagos) {
    final anulados = {for (final p in pagos) if (p.esAnulacion && p.anulaA != null) p.anulaA!};
    final r = <(String, String, String), int>{};
    for (final p in pagos) {
      if (p.esAnulacion || anulados.contains(p.id)) continue;
      for (final x in p.renglones) {
        final k = (p.proveedorId, x.eventoId, x.productoId);
        r[k] = (r[k] ?? 0) + x.centavos;
      }
    }
    return r;
  }

  /// Los pagos que siguen en pie (sin anular), del más nuevo al más viejo.
  static List<PagoAProveedor> enPie(Iterable<PagoAProveedor> pagos) {
    final anulados = {for (final p in pagos) if (p.esAnulacion && p.anulaA != null) p.anulaA!};
    return [
      for (final p in pagos)
        if (!p.esAnulacion && !anulados.contains(p.id)) p,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  static bool anulado(PagoAProveedor pago, Iterable<PagoAProveedor> pagos) =>
      pagos.any((p) => p.esAnulacion && p.anulaA == pago.id);

  /// [fiestas]: las de la cuenta de GANANCIA (`CuentaDelProveedor.fiestas`).
  static DeudaConLosProveedores de({
    required Iterable<GananciaDeUnaFiesta> fiestas,
    required ProveedoresDeLaBarra proveedores,
    required Iterable<PagoAProveedor> pagos,
  }) {
    final pagado = pagadoPor(pagos);
    // A quién se le pagó cada fiesta y producto (revisión del 10-dic): **lo de una fiesta que ya se le pagó
    // a un proveedor sigue siendo de ese proveedor**, aunque después el producto pase a otro (cambió de
    // distribuidor, o el anterior se dio de baja). Si no, toda la deuda ya pagada aparecía otra vez, a nombre
    // del nuevo, y PAGAR con "Seleccionar todos" se la pagaba de nuevo.
    final aQuienSePago = <(String, String), String>{};
    final cuanto = <(String, String), int>{};
    for (final e in pagado.entries) {
      final (prov, evento, producto) = e.key;
      final k = (evento, producto);
      if (e.value > (cuanto[k] ?? 0)) {
        cuanto[k] = e.value;
        aQuienSePago[k] = prov;
      }
    }
    // proveedor (null: sin) → producto → sus fiestas
    final grupos = <String?, Map<String, List<DeudaDeUnaFiesta>>>{};
    final nombres = <String, String>{};
    final porQue = <(String?, String), PorQueEsDeEse?>{};
    final deQuien = <String?, ProveedorBarra?>{};
    for (final f in fiestas) {
      for (final u in f.paraElProveedor) {
        if (!u.seUso || u.lista == 0) continue; // Lo que no se le paga a nadie (la silla).
        final actual = proveedores.de(u.productoId, u.nombre);
        final deAntes = proveedores.porId(aQuienSePago[(f.eventoId, u.productoId)]);
        final ProveedorElegido elegido =
            deAntes == null || deAntes.id == actual.proveedor?.id ? actual : (proveedor: deAntes, porQue: null);
        final id = elegido.proveedor?.id;
        deQuien[id] = elegido.proveedor;
        nombres[u.productoId] = u.nombre;
        porQue[(id, u.productoId)] = elegido.porQue;
        (grupos.putIfAbsent(id, () => {}).putIfAbsent(u.productoId, () => [])).add(DeudaDeUnaFiesta(
              eventoId: f.eventoId,
              fiesta: f.nombre,
              productoId: u.productoId,
              producto: u.nombre,
              usadas: u.usadas,
              lista: u.faltaLaLista ? null : u.lista,
              debe: u.faltaLaLista ? 0 : u.leDebo,
              pagado: id == null ? 0 : pagado[(id, f.eventoId, u.productoId)] ?? 0,
            ));
      }
    }
    final lista = [
      for (final g in grupos.entries)
        DeudaConUnProveedor(
          proveedor: deQuien[g.key],
          productos: [
            for (final p in g.value.entries)
              DeudaDeUnProducto(
                productoId: p.key,
                nombre: nombres[p.key]!,
                porQue: porQue[(g.key, p.key)],
                fiestas: p.value,
              ),
          ]..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase())),
        ),
    ]..sort((a, b) {
        if (a.proveedor == null) return 1;
        if (b.proveedor == null) return -1;
        return a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      });
    return DeudaConLosProveedores(lista);
  }

  /// Los renglones de un pago de [productos] (sus ids) a [deuda]: por cada fiesta, lo que
  /// falta. Lo que no tiene el precio de lista no entra.
  static List<RenglonDelPago> renglonesPara(DeudaConUnProveedor deuda, Set<String> productos) => [
        for (final p in deuda.productos)
          if (productos.contains(p.productoId) && p.sePuedePagar)
            for (final f in p.fiestas)
              if (f.falta > 0 && !f.faltaLaLista)
                RenglonDelPago(
                  eventoId: f.eventoId,
                  fiesta: f.fiesta,
                  productoId: f.productoId,
                  producto: f.producto,
                  cantidad: f.cuantasFaltan,
                  precioLista: (f.lista ?? 0) / 100,
                  centavos: f.falta,
                ),
      ];
}
