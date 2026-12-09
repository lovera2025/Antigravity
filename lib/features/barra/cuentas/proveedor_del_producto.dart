import '../datos/proveedores_barra.dart';
import '../services/productos_para_vender.dart' show paraBuscar;

/// De qué proveedor es un producto, y por qué.
enum PorQueEsDeEse {
  /// El jefe lo eligió a mano.
  aMano,

  /// Una de las marcas del proveedor está en el nombre del producto.
  porLaMarca,
}

/// El proveedor de un producto y por qué. Null en [proveedor]: no se sabe.
typedef ProveedorElegido = ({ProveedorBarra? proveedor, PorQueEsDeEse? porQue});

/// **De qué proveedor es cada producto** (8-dic-2026, el usuario: "que pueda marcar qué es y
/// qué corresponde según los proveedores, porque si no tendría que estar uno por uno"):
///
/// 1. lo que el jefe eligió a mano ([ProveedorDeProducto]);
/// 2. si no, el primer proveedor (por nombre) que tenga una de sus marcas en el nombre del
///    producto, como palabra entera ("coca" en "COCA-COLA 600"; una marca de dos palabras,
///    como texto: "real 750");
/// 3. si no, ninguno: "Sin proveedor", para elegirlo.
///
/// Un proveedor dado de baja no se elige solo por la marca. Vale para todas las fiestas.
class ProveedoresDeLaBarra {
  final List<ProveedorBarra> proveedores;
  final Map<String, String?> _aMano;

  ProveedoresDeLaBarra({
    required Iterable<ProveedorBarra> proveedores,
    Iterable<ProveedorDeProducto> elegidos = const [],
  })  : proveedores = [...proveedores]..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase())),
        _aMano = {for (final e in elegidos) e.productoId: e.proveedorId};

  static final ninguno = ProveedoresDeLaBarra(proveedores: const []);

  ProveedorBarra? porId(String? id) => id == null ? null : proveedores.where((p) => p.id == id).firstOrNull;

  /// El proveedor de [productoId], que se llama [nombre].
  ProveedorElegido de(String productoId, String nombre) {
    final elegido = porId(_aMano[productoId]);
    if (elegido != null) return (proveedor: elegido, porQue: PorQueEsDeEse.aMano);
    final porMarca = porLaMarca(nombre);
    if (porMarca != null) return (proveedor: porMarca, porQue: PorQueEsDeEse.porLaMarca);
    return (proveedor: null, porQue: null);
  }

  /// El primer proveedor activo con una de sus marcas en [nombre], o null.
  ProveedorBarra? porLaMarca(String nombre) {
    final t = paraBuscar(nombre);
    final palabras = t.split(RegExp(r'[^a-z0-9]+')).where((p) => p.isNotEmpty).toSet();
    bool hay(String marca) {
      final m = paraBuscar(marca);
      if (m.isEmpty) return false;
      return m.contains(' ') ? t.contains(m) : palabras.contains(m);
    }

    for (final p in proveedores) {
      if (p.activo && p.marcas.any(hay)) return p;
    }
    return null;
  }
}
