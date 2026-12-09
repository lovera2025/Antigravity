import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/evento.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/cortes_pantalla.dart';
import '../../common/utils/solo_jefe.dart';
import '../../common/widgets/operational_sync_coordinator.dart';
import '../../eventos/utils/evento_presentacion.dart';
import '../cuentas/stock_por_barra.dart';
import '../cuentas/stock_general.dart';
import '../datos/barra_repositorio.dart';
import '../estilos/disenio_barra.dart';
import '../providers/barra_del_jefe_provider.dart';
import '../providers/barra_providers.dart';
import '../repositor/stock_de_la_fiesta.dart';
import 'barra_jefe_providers.dart';
import 'reparto_del_stock.dart';

/// Lo que muestra STOCK GENERAL de un día: sus fiestas y un renglón por producto.
class DatosDelStockGeneral {
  final String dia;

  /// La fiesta desde la que se abrió primero, y después las otras del mismo día.
  final List<String> fiestas;
  final Map<String, List<PrecioBarra>> precios;
  final List<StockDelDia> delDia;
  final List<FilaDelStockGeneral> filas;

  const DatosDelStockGeneral({
    required this.dia,
    required this.fiestas,
    required this.precios,
    required this.delDia,
    required this.filas,
  });

  PrecioBarra? precioDe(String eventoId, String productoId) =>
      (precios[eventoId] ?? const <PrecioBarra>[]).where((p) => p.productoId == productoId).firstOrNull;

  StockDelDia? filaDelDia(String productoId) => delDia.where((d) => d.productoId == productoId).firstOrNull;
}

/// **STOCK GENERAL** de las fiestas del mismo día que [FiestaDelStock] (8-dic-2026). Cada
/// fiesta, sola (`DatosDelStock.deLaNoche`), y la cuenta del día ([stockGeneralDelDia]).
final stockGeneralProvider = FutureProvider.family<DatosDelStockGeneral, FiestaDelStock>((ref, fiesta) async {
  ref.watch(operationalSyncRevisionProvider);
  final barra = ref.read(barraDelJefeProvider);
  final hermanas = hermanasDelDia(
    eventoId: fiesta.eventoId,
    fecha: fiesta.fecha,
    fiestas: await barra.fiestasConBarra(),
  );
  final fiestas = [fiesta.eventoId, ...hermanas];
  final noche = DiaDeOperacion.delCalendario(fiesta.fecha);
  final precios = <String, List<PrecioBarra>>{};
  final stocks = <String, StockPorBarra>{};
  for (final f in fiestas) {
    final d = await DatosDelStock.leer(barra, f);
    precios[f] = d.precios;
    stocks[f] = d.deLaNoche(noche);
  }
  final dia = diaDeLasFiestas(fiesta.fecha);
  final delDia = await barra.stockDelDia(dia);
  final nombres = {for (final p in await barra.productos(conBajas: true)) p.id: p.nombre};
  return DatosDelStockGeneral(
    dia: dia,
    fiestas: fiestas,
    precios: precios,
    delDia: delDia,
    filas: stockGeneralDelDia(fiestas: fiestas, precios: precios, stocks: stocks, delDia: delDia, nombres: nombres),
  );
});

/// **STOCK GENERAL** (8-dic-2026, el usuario: "crear un stock general y de ahí repartir qué
/// se llevan las fiestas en cada barra"). Las fiestas del mismo día **comparten el stock
/// mientras el jefe no lo divida**: sin dividir, las dos muestran el mismo total y lo vendido
/// en cualquiera se resta de ahí. DIVIDIR un producto dice cuánto lleva cada fiesta; lo que
/// no lleva ninguna queda sin repartir y pasa a la que sigue. De cada fiesta, REPARTIR EN
/// LAS BARRAS abre su STOCK POR BARRA.
///
/// Solo el jefe, en modo jefe (la llave de cada guardado).
class StockGeneralScreen extends ConsumerStatefulWidget {
  final Evento fiesta;

  /// Las fiestas que conoce BARRA: para los nombres y para abrir el reparto de cada una.
  final List<Evento> todas;

  const StockGeneralScreen({super.key, required this.fiesta, required this.todas});

  @override
  ConsumerState<StockGeneralScreen> createState() => _StockGeneralScreenState();
}

class _StockGeneralScreenState extends ConsumerState<StockGeneralScreen> {
  /// producto → si se ve dividido (lo guardado o lo que se tocó).
  final _dividido = <String, bool>{};

  /// producto → fiesta → lo escrito en "lleva".
  final _lleva = <String, Map<String, TextEditingController>>{};
  DatosDelStockGeneral? _leidos;
  bool _guardando = false;
  ({String texto, bool error})? _dicho;

  FiestaDelStock get _clave => fiestaDelStock(widget.fiesta);

  @override
  void dispose() {
    for (final m in _lleva.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  /// La llave: dividir el stock es del jefe, en modo jefe.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    if (mounted) setState(() => _dicho = (texto: kSoloEnModoJefe, error: true));
    return true;
  }

  String _nombre(String eventoId) {
    final e = [widget.fiesta, ...widget.todas].where((x) => x.id == eventoId).firstOrNull;
    return e == null ? 'Otra fiesta' : EventoPresentacion.tituloPrincipal(e);
  }

  Evento? _evento(String eventoId) => [widget.fiesta, ...widget.todas].where((x) => x.id == eventoId).firstOrNull;

  void _armar(DatosDelStockGeneral datos) {
    if (identical(datos, _leidos)) return;
    final primera = _leidos == null;
    _leidos = datos;
    for (final f in datos.filas) {
      if (!primera && _cambio(datos, f)) continue; // Lo que se está tocando, queda.
      _dividido[f.productoId] = f.dividido;
      final porFiesta = _lleva.putIfAbsent(f.productoId, () => {});
      for (final e in datos.fiestas) {
        final texto = f.dividido ? '${f.lleva[e] ?? 0}' : '';
        (porFiesta[e] ??= TextEditingController()).text = texto;
      }
    }
  }

  int _num(TextEditingController? c) => int.tryParse(c?.text.trim() ?? '') ?? 0;

  Map<String, int> _llevaDe(DatosDelStockGeneral datos, String productoId) => {
        for (final e in datos.fiestas) e: _num(_lleva[productoId]?[e]),
      };

  /// Si lo de [f] en pantalla no es lo guardado.
  bool _cambio(DatosDelStockGeneral datos, FilaDelStockGeneral f) {
    final div = _dividido[f.productoId] ?? f.dividido;
    if (div != f.dividido) return true;
    if (!div) return false;
    final lleva = _llevaDe(datos, f.productoId);
    return datos.fiestas.any((e) => lleva[e] != (f.lleva[e] ?? 0));
  }

  void _dividir(DatosDelStockGeneral datos, FilaDelStockGeneral f) {
    setState(() {
      _dividido[f.productoId] = true;
      final porFiesta = _lleva.putIfAbsent(f.productoId, () => {});
      for (final e in datos.fiestas) {
        // Arranca con lo que cada una ya usó: el resto, a repartir.
        (porFiesta[e] ??= TextEditingController()).text = '${f.minimo[e] ?? 0}';
      }
      _dicho = null;
    });
  }

  void _compartir(FilaDelStockGeneral f) => setState(() {
        _dividido[f.productoId] = false;
        _dicho = null;
      });

  /// **Guarda lo que cambió**: si se dividió (con lo que había para repartir) y el stock de
  /// cada fiesta. Volver a compartir le pone a cada fiesta el mismo total.
  Future<void> _guardarElStockGeneral(DatosDelStockGeneral datos) async {
    if (_guardando) return;
    if (_frenaSinModoJefe()) return;
    final nombres = {for (final e in datos.fiestas) e: _nombre(e)};
    for (final f in datos.filas) {
      if (!_cambio(datos, f) || !(_dividido[f.productoId] ?? false)) continue;
      final error = errorAlDividir(f, _llevaDe(datos, f.productoId), nombres);
      if (error != null) {
        setState(() => _dicho = (texto: error, error: true));
        return;
      }
    }
    setState(() => _guardando = true);
    final barra = ref.read(barraDelJefeProvider);
    final subir = ref.read(subirDeLaBarraProvider);
    final quien = quienEsElJefe(ref);
    final ahora = DateTime.now();
    var cambiados = 0;
    try {
      for (final f in datos.filas) {
        if (!_cambio(datos, f)) continue;
        final div = _dividido[f.productoId] ?? false;
        final lleva = _llevaDe(datos, f.productoId);
        final fila = await barra.guardarStockDelDia(
          StockDelDia.para(dia: datos.dia, productoId: f.productoId, dividido: div, total: f.hay, ahora: ahora),
          quien: quien,
        );
        unawaited(subir('barra_stock_del_dia', fila.id));
        // Compartido otra vez: todas con el mismo total (lo que había, o lo que llevaban si
        // entró mercadería después de dividir).
        final total = f.hay > f.llevan ? f.hay : f.llevan;
        for (final e in datos.fiestas) {
          final nuevo = div ? lleva[e]! : total;
          final ya = datos.precioDe(e, f.productoId);
          if (ya != null && ya.stockInicial == nuevo) continue;
          if (ya == null && (!div || nuevo == 0)) continue;
          final listo = ya?.conCambios(stockInicial: nuevo) ??
              // Esa fiesta no tenía el producto: va sin tildar, solo con el stock.
              PrecioBarra.para(
                eventoId: e,
                productoId: f.productoId,
                precio: 0,
                activo: false,
                stockInicial: nuevo,
                ahora: ahora,
              );
          final g = await barra.guardarPrecio(listo, quien: quien);
          unawaited(subir('barra_precios', g.id));
        }
        cambiados++;
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _dicho = (texto: 'No se pudo guardar todo. Revisá y probá de nuevo.', error: true);
        });
      }
      return;
    }
    ref.invalidate(stockGeneralProvider(_clave));
    ref.invalidate(stockDeLaFiestaProvider);
    ref.invalidate(preciosDelJefeProvider);
    ref.invalidate(cajasDelJefeProvider);
    if (!mounted) return;
    setState(() {
      _guardando = false;
      _leidos = null;
      _dicho = (
        texto: cambiados == 0
            ? 'No había nada para guardar.'
            : 'Guardado: ${cambiados == 1 ? '1 producto' : '$cambiados productos'}.',
        error: false,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = temaDeVender(ref.watch(disenioDeLaBarraProvider), base: Theme.of(context));
    return Theme(data: tema, child: Builder(builder: _pantalla));
  }

  Widget _pantalla(BuildContext context) {
    final esJefe = ref.watch(esRolJefeProvider);
    final datos = ref.watch(stockGeneralProvider(_clave));
    final margen = CortesPantalla.esCelular(MediaQuery.sizeOf(context).width) ? 12.0 : 24.0;
    final t = TemaBarra.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'STOCK GENERAL',
              key: Key('stock_general_titulo'),
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5),
            ),
            Text(
              _subtitulo(datos.value),
              style: TextStyle(fontSize: 12, color: t.textoSuave),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: datos.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const Center(child: Text('No se pudo leer el stock. Volvé a entrar.')),
            data: (d) {
              _armar(d);
              return _cuerpo(d, esJefe: esJefe, margen: margen);
            },
          ),
        ),
      ),
    );
  }

  String _subtitulo(DatosDelStockGeneral? d) {
    final f = widget.fiesta.fechaEvento;
    final fecha = '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}';
    final nombres = d == null ? _nombre(widget.fiesta.id) : [for (final e in d.fiestas) _nombre(e)].join(' · ');
    return '$fecha · $nombres';
  }

  Widget _cuerpo(DatosDelStockGeneral datos, {required bool esJefe, required double margen}) {
    final t = TemaBarra.of(context);
    final solas = datos.fiestas.length == 1;
    final hayCambios = datos.filas.any((f) => _cambio(datos, f));
    final dicho = _dicho;
    return ListView(
      key: const Key('stock_general_lista'),
      padding: EdgeInsets.fromLTRB(margen, 8, margen, 24),
      children: [
        Text(
          solas
              ? 'Ese día no hay otra fiesta con barra: todo el stock es de esta. Para repartirlo entre '
                  'las barras, REPARTIR EN LAS BARRAS.'
              : 'Lo que hay sale de lo que quedó de la fiesta anterior. Sin dividir, las fiestas del día '
                  'comparten el total: lo que se vende en cualquiera se resta del mismo número. Dividí '
                  'los productos que llevás distinto a cada una; lo que no se lleva ninguna queda sin '
                  'repartir y pasa a la fiesta que sigue.',
          style: TextStyle(fontSize: 13, color: t.textoSuave, height: 1.4),
        ),
        if (!esJefe)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '$kSoloEnModoJefe: se ve, pero para dividir hace falta el modo jefe.',
              key: const Key('stock_general_sin_modo_jefe'),
              style: TextStyle(color: t.atencion),
            ),
          ),
        const SizedBox(height: 12),
        if (datos.filas.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Ningún producto tiene el stock cargado. Cargalo en PRECIOS (la casilla "Stock").',
              key: Key('stock_general_vacio'),
            ),
          ),
        for (final f in datos.filas) _producto(datos, f, esJefe: esJefe, solas: solas),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in datos.fiestas)
              OutlinedButton.icon(
                key: Key('stock_general_repartir_$e'),
                onPressed: _evento(e) == null || _guardando
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => RepartoDelStockScreen(fiesta: _evento(e)!),
                        )),
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(solas ? 'REPARTIR EN LAS BARRAS' : 'REPARTIR EN LAS BARRAS · ${_nombre(e)}'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              ),
          ],
        ),
        if (dicho != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              dicho.texto,
              key: const Key('stock_general_dicho'),
              style: TextStyle(color: dicho.error ? t.mal : t.bien, fontWeight: FontWeight.w700),
            ),
          ),
        if (hayCambios) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              key: const Key('stock_general_guardar'),
              onPressed: !esJefe || _guardando ? null : () => _guardarElStockGeneral(datos),
              icon: const Icon(Icons.check),
              label: Text(_guardando ? 'GUARDANDO…' : 'GUARDAR'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _producto(DatosDelStockGeneral datos, FilaDelStockGeneral f, {required bool esJefe, required bool solas}) {
    final t = TemaBarra.of(context);
    final div = _dividido[f.productoId] ?? f.dividido;
    final lleva = _llevaDe(datos, f.productoId);
    final llevan = lleva.values.fold(0, (s, n) => s + n);
    final sinRepartir = div ? f.hay - llevan : 0;
    final nombres = {for (final e in datos.fiestas) e: _nombre(e)};
    final vendido = {for (final e in datos.fiestas) e: f.vendido[e] ?? 0};
    Widget etiqueta(String texto, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color),
          ),
          child: Text(texto, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .5, color: color)),
        );
    return Card(
      key: Key('stock_general_${f.productoId}'),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(f.nombre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (!solas) etiqueta(div ? 'DIVIDIDO' : 'COMPARTIDO', div ? t.atencion : t.acentoTexto),
              ],
            ),
            const SizedBox(height: 6),
            if (!div) ...[
              Text(
                solas
                    ? 'Cargaste ${f.hay} · Se vendieron ${vendido.values.fold(0, (s, n) => s + n)} · Quedan ${f.quedan}'
                    : 'Cargaste ${f.hay} · Se vendieron ${vendidoEnCadaUna(vendido, nombres)} · Quedan ${f.quedan}',
                key: Key('stock_general_texto_${f.productoId}'),
                style: TextStyle(color: t.texto, height: 1.35),
              ),
              if (!solas)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: Key('stock_general_dividir_${f.productoId}'),
                    onPressed: esJefe && !_guardando ? () => _dividir(datos, f) : null,
                    icon: const Icon(Icons.call_split),
                    label: const Text('DIVIDIR'),
                  ),
                ),
            ] else ...[
              Text('Había ${f.hay} para repartir.', style: TextStyle(color: t.textoSuave, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  for (final e in datos.fiestas)
                    SizedBox(
                      width: 230,
                      child: TextField(
                        key: Key('stock_general_lleva_${f.productoId}_$e'),
                        controller: _lleva[f.productoId]?[e],
                        enabled: esJefe && !_guardando,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        onChanged: (_) => setState(() => _dicho = null),
                        decoration: InputDecoration(
                          labelText: '${_nombre(e)} lleva',
                          helperText: 'Se vendieron ${vendido[e]}',
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    sinRepartir >= 0
                        ? 'Sin repartir: $sinRepartir'
                        : 'Llevás ${-sinRepartir} más de lo que había: se toma como mercadería que entró.',
                    key: Key('stock_general_sin_repartir_${f.productoId}'),
                    style: TextStyle(fontWeight: FontWeight.w700, color: sinRepartir >= 0 ? t.texto : t.atencion),
                  ),
                  TextButton.icon(
                    key: Key('stock_general_compartir_${f.productoId}'),
                    onPressed: esJefe && !_guardando ? () => _compartir(f) : null,
                    icon: const Icon(Icons.merge_type),
                    label: const Text('VOLVER A COMPARTIR'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
