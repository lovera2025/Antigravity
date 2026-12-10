// Lo que viaja por la red del salón entre las cajas de la barra y su central: las filas
// de las cinco tablas que escribe cada caja, tal como las guarda la base del equipo
// (`toMap()`). La central es la bajada de la nube, pero por el wifi del salón: lo que
// llega de otro equipo se guarda **sin encolarlo para subir** (ya lo sube el equipo que
// lo hizo), así no hay duplicados y la nube sigue siendo la de siempre.
//
// **Desde el 5-dic-2026 la central además sube lo de todas las cajas** cuando tiene
// internet (`subida_de_lo_de_otros.dart`), sin pisar, y les avisa a las tablets qué ya
// está en la nube ([EnLaNube]) para que lo saquen de su cola.

import 'package:flutter/foundation.dart' show immutable;

import '../../../core/services/misma_fila.dart' show mismoValor;

/// Las tablas que se reparten por la red del salón: lo que escribe cada caja. El catálogo,
/// los precios y el recargo no: los pone el jefe con internet, antes de la fiesta.
///
/// `barra_cierres` (v79) es el pedido de cierre de la cajera y el OK de la encargada:
/// tiene que cruzar sin internet, o una caja no cierra.
///
/// **El stock por barra (v83) también cruza** (26-nov-2026): el reparto del jefe y lo que
/// anota el repositor. Sin internet, sin esto una barra no se enteraba de lo que se le
/// repuso y seguía sin vender. Una versión que no conoce estas tablas las ignora.
///
/// **Los retiros y el cambio de la encargada (v84) van antes que `barra_cierres`**
/// (27-nov-2026): la tablet guarda en este orden lo que le llega junto, así tiene el
/// retiro antes que el OK y su caja no cierra con una diferencia que no es.
const tablasDeLaRed = [
  'barra_cajas',
  'barra_caja_movimientos',
  'barra_ventas',
  'barra_anulaciones',
  'barra_vales',
  'barra_cierres',
  'barra_stock_barras',
  'barra_stock_movimientos',
];

/// **Lo que puede escribir la página del iPhone** (28-nov-2026): la encargada anula, da
/// el OK de un cierre y anota retiros y cambio; el repositor anota lo del stock. Solo
/// filas nuevas de estas tablas, donde nunca se edita una fila. Ni una caja, ni una venta,
/// ni el reparto del jefe.
const tablasDeLaPagina = {
  'barra_anulaciones',
  'barra_cierres',
  'barra_caja_movimientos',
  'barra_stock_movimientos',
};

/// Lo que la página necesita además de [tablasDeLaRed] para mostrar LAS CAJAS y STOCK, y
/// que la central le manda al entrar: el catálogo, los precios con el stock del jefe, las
/// recetas y el recargo. **Nunca el precio de lista** (`barra_costos`).
///
/// **Desde el 5-dic-2026 la central también se lo manda a las cajas** (al conectarse y
/// cuando cambia): así una tablet que no bajó el último precio lo recibe por el wifi del
/// salón. La tablet guarda solo lo más nuevo ([BarraDeLaRed.guardarDelCatalogo]).
const tablasDelCatalogoDeLaPagina = [
  'barra_productos',
  'barra_precios',
  'barra_recetas',
  'barra_recargos',
];

/// Lo que la central y las cajas necesitan de la base del equipo. La implementan
/// `BarraLocal` (la base de la PC o la tablet) y, en las pruebas, la barra en memoria.
abstract interface class BarraDeLaRed {
  /// Guarda [fila] de [tabla], que hizo otro equipo, **sin encolarla para subir**. No la
  /// guarda si este equipo tiene esa fila sin subir (lo suyo manda) ni si la que ya hay
  /// es más nueva. True si cambió algo.
  Future<bool> guardarDeOtroEquipo(String tabla, Map<String, Object?> fila);

  /// **Guarda [fila] de [tabla] que hizo la página del iPhone** (28-nov-2026) **y la
  /// encola para subir**: el iPhone no tiene base ni cola, así que la sube esta notebook.
  /// Solo las tablas de [tablasDeLaPagina], y solo filas nuevas (en esas tablas solo se
  /// agregan filas): una que ya está no se toca. True si la guardó.
  Future<bool> guardarDeLaPagina(String tabla, Map<String, Object?> fila);

  /// Todo lo de la fiesta que tiene este equipo, de todas las cajas: lo que se manda al
  /// conectarse.
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiesta(String eventoId);

  /// **Lo mismo, pero si no se puede leer alguna tabla, tira** (6-dic-2026): lo usan la
  /// subida de lo de las cajas y lo que la tablet le cuenta a la central. Con una tabla
  /// sin leer, [filasDeLaFiesta] la da vacía, y eso era "todo en la nube".
  Future<Map<String, List<Map<String, Object?>>>> filasDeLaFiestaEnteras(String eventoId);

  /// Una fila de este equipo, para mandarla. Null si no está.
  Future<Map<String, Object?>?> filaDeLaRed(String tabla, String id);

  /// Lo de la barra que espera subir a la nube desde este equipo.
  Future<PendientesDeLaBarra> pendientesDeLaBarra();

  /// **Los ids de lo de la barra que este equipo tiene en su cola** (5-dic-2026): la
  /// central no los sube por los otros, los sube su motor.
  Future<Set<String>> idsEnLaCola();

  /// **Lo de [eventoId] que este equipo tiene en su cola, de las tablas de la red**, con
  /// el `updated_at` de cada entrada: lo que la tablet le pregunta a la central si ya está
  /// en la nube. **Tira si no puede leer la cola** (10-dic-2026): una lista vacía sería
  /// "nada por entregar".
  Future<List<EnLaNube>> loQueEsperaSubir(String eventoId);

  /// **Saca de la cola lo que la central ya subió** (5-dic-2026): cada entrada, solo si
  /// dice lo mismo que lo confirmado (el mismo `updated_at`) y nadie la reescribió en el
  /// medio. Cuántas sacó.
  Future<int> sacarDeLaCola(Iterable<EnLaNube> enLaNube);

  /// **Saca de la cola lo que la central ya tiene guardado y se hace cargo de subir**
  /// (10-dic-2026, "las tablets le pasan todo al celu y el celu sube"): la misma regla que
  /// [sacarDeLaCola] (solo la entrada con el mismo `updated_at`), pero **no cuenta como
  /// subido**: la nube todavía no lo confirmó. Cuántas sacó.
  Future<int> entregadasALaCentral(Iterable<EnLaNube> entregadas);

  /// **El catálogo de [eventoId] tal como está en este equipo** (5-dic-2026): los productos
  /// (todos, también los dados de baja), los precios con el stock del jefe, las recetas
  /// (también las apagadas: así una tablet se entera de que se apagó) y el recargo. Lo que
  /// la central les manda a las cajas. **Nunca el precio de lista** (`barra_costos`).
  Future<Map<String, List<Map<String, Object?>>>> filasDelCatalogo(String eventoId);

  /// **Guarda una fila del catálogo que mandó la central** (5-dic-2026), sin encolarla
  /// (vino de la nube o del jefe). Solo las tablas de [tablasDelCatalogoDeLaPagina], solo si
  /// es más nueva que la que hay ([cambiaLaFila]) y no si este equipo la tiene en su cola.
  /// Así una central con un precio viejo no pisa el nuevo. True si cambió algo.
  Future<bool> guardarDelCatalogo(String tabla, Map<String, Object?> fila);
}

/// **Una fila que la nube ya tiene tal como la tiene la central** (5-dic-2026): la central
/// sube lo de todas las cajas ([SubidaDeLoDeOtros]) y le avisa a cada tablet qué ya está,
/// para que lo saque de su cola. [actualizada] es el `updated_at` de esa fila: una tablet
/// saca solo la entrada que dice lo mismo.
@immutable
class EnLaNube {
  final String tabla;
  final String id;
  final String? actualizada;

  /// **La fila como la tiene la tablet en su cola** (6-dic-2026): la central la compara
  /// con lo que la nube tiene en ese momento antes de confirmarla. Solo viaja en la
  /// pregunta de la tablet ("porSubir"); una tablet de antes no la manda.
  final Map<String, Object?>? fila;

  const EnLaNube({required this.tabla, required this.id, this.actualizada, this.fila});

  String get clave => '$tabla/$id';

  Map<String, Object?> toJson() => {'tabla': tabla, 'id': id, 'u': actualizada, 'p': ?fila};

  /// Null si no es una de las tablas de la red o el id no es un id.
  static EnLaNube? deJson(Object? j) {
    if (j is! Map) return null;
    final tabla = j['tabla'], id = j['id'], u = j['u'], p = j['p'];
    if (tabla is! String || !tablasDeLaRed.contains(tabla)) return null;
    if (id is! String || id.length != 36) return null;
    return EnLaNube(
      tabla: tabla,
      id: id,
      actualizada: u is String ? u : null,
      fila: p is Map && p['id'] == id ? Map<String, Object?>.from(p) : null,
    );
  }

  /// La misma, sin la fila (la respuesta de la central no la devuelve).
  EnLaNube get sinFila => EnLaNube(tabla: tabla, id: id, actualizada: actualizada);

  /// La lista de un mensaje: lo que no se entiende, se deja afuera.
  static List<EnLaNube> listaDe(Object? j) => [
        if (j is List)
          for (final e in j) ?EnLaNube.deJson(e),
      ];

  @override
  bool operator ==(Object other) =>
      other is EnLaNube && other.tabla == tabla && other.id == id && other.actualizada == actualizada;

  @override
  int get hashCode => Object.hash(tabla, id, actualizada);

  @override
  String toString() => '$clave@$actualizada';
}

/// Lo de la barra que espera subir a la nube: las ventas, y el resto (cajas que se
/// abrieron o cerraron, anulaciones y vales).
class PendientesDeLaBarra {
  final int ventas;
  final int otros;

  /// **De esas, cuántas la nube no aceptó** (6-dic-2026): tienen un error que no es de la
  /// red (una regla de la nube, la sesión, o que no la confirmó). Siguen en la cola y se
  /// reintentan; se dicen, no se esconden.
  final int rechazadasVentas;
  final int rechazadasOtros;

  /// El último motivo, en palabras ("hay que volver a entrar", "la nube la rechazó").
  final String? motivo;

  const PendientesDeLaBarra({
    this.ventas = 0,
    this.otros = 0,
    this.rechazadasVentas = 0,
    this.rechazadasOtros = 0,
    this.motivo,
  });

  int get rechazadas => rechazadasVentas + rechazadasOtros;

  /// "1 venta", "2 ventas y 1 cambio": lo que la nube no aceptó. Vacío: nada.
  String get rechazadasEnPalabras =>
      PendientesDeLaBarra(ventas: rechazadasVentas, otros: rechazadasOtros).enPalabras;

  static const nada = PendientesDeLaBarra();

  int get total => ventas + otros;
  bool get vacio => total == 0;

  /// "2 ventas y 1 cambio", "1 venta", "3 cambios". Vacío: "".
  String get enPalabras {
    final partes = [
      if (ventas > 0) ventas == 1 ? '1 venta' : '$ventas ventas',
      if (otros > 0) otros == 1 ? '1 cambio' : '$otros cambios',
    ];
    return partes.join(' y ');
  }

  @override
  bool operator ==(Object other) =>
      other is PendientesDeLaBarra &&
      other.ventas == ventas &&
      other.otros == otros &&
      other.rechazadasVentas == rechazadasVentas &&
      other.rechazadasOtros == rechazadasOtros &&
      other.motivo == motivo;

  @override
  int get hashCode => Object.hash(ventas, otros, rechazadasVentas, rechazadasOtros, motivo);
}

/// Si [fila] de [tabla] es de la fiesta [eventoId] y se puede guardar: una tabla de la
/// red, con id y la fiesta de 36 letras. Lo que no, se ignora (no rompe nada).
bool filaDeLaFiesta(String tabla, Object? fila, String eventoId) {
  if (!tablasDeLaRed.contains(tabla) || fila is! Map) return false;
  final id = fila['id'];
  return id is String && id.length == 36 && fila['evento_id'] == eventoId;
}

/// Las columnas de una caja que cambian al cerrarla (o que pone quien la escribe).
const _alCerrarLaCaja = {
  'cerrada_at',
  'efectivo_contado',
  'diferencia',
  'nota_cierre',
  'updated_at',
  'hecho_por',
  'device_id',
};

/// **Si la caja [cerrada] que llega no pierde nada de la [abierta] que este equipo tiene
/// sin subir** (10-dic-2026): todo lo demás (el cambio, la cajera, la barra) dice lo mismo.
/// Solo entonces la cerrada reemplaza a la abierta de la cola; si no (el jefe corrigió el
/// cambio acá y la caja llega cerrada con el de antes), manda lo de este equipo y la nube
/// no deja reabrir la caja (`barra_cajas_no_reabrir`).
bool cerradaContieneLaAbierta({required Map<String, Object?> abierta, required Map<String, Object?> cerrada}) {
  for (final e in abierta.entries) {
    if (_alCerrarLaCaja.contains(e.key) || !cerrada.containsKey(e.key)) continue;
    if (!mismoValor(e.value, cerrada[e.key])) return false;
  }
  return true;
}

/// Si [nueva] tiene que reemplazar a [vieja], la que ya está en el equipo: la de
/// `updated_at` más nuevo gana; con la misma hora, solo si dice otra cosa. Una más vieja
/// nunca pisa: la caja cerrada no vuelve a abierta porque llegó tarde la versión de antes.
///
/// **Una caja cerrada gana siempre a una abierta**, sin mirar la hora: la fila que
/// bajó de la nube trae la hora del servidor y la que manda la tablet, la de su
/// reloj. Con la tablet atrasada, el cierre parecía "más viejo" que la caja abierta
/// bajada de la nube y la notebook la seguía mostrando abierta.
bool cambiaLaFila({required Map<String, Object?> nueva, required Map<String, Object?> vieja}) {
  if (nueva.containsKey('cerrada_at')) {
    final nCerrada = nueva['cerrada_at'] != null;
    final vCerrada = vieja['cerrada_at'] != null;
    if (nCerrada && !vCerrada) return true;
    if (!nCerrada && vCerrada) return false;
  }
  final n = DateTime.tryParse('${nueva['updated_at']}');
  final v = DateTime.tryParse('${vieja['updated_at']}');
  if (n == null) return false;
  if (v != null && n.isBefore(v)) return false;
  if (v == null || n.isAfter(v)) return true;
  for (final e in nueva.entries) {
    if ('${e.value}' != '${vieja[e.key]}') return true;
  }
  return false;
}
