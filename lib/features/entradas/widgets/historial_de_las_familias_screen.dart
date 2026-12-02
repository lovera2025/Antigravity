import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/sync_engine.dart';
import '../../../models/evento.dart';
import '../../barra/cuentas/pesos.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../eventos/repositories/contratos_repository.dart';
import '../../eventos/repositories/entradas_entregas_repository.dart';
import '../../eventos/repositories/entradas_retiro_repository.dart';
import '../../eventos/services/caja_de_entregas.dart';
import '../cuentas/historial_de_las_familias.dart';
import '../cuentas/para_rendir.dart';
import '../providers/entradas_providers.dart';
import '../services/nombre_de_la_fiesta.dart';

/// Los colores de cada clase, los mismos de los bloques del cierre.
const Map<ClaseDeMovimiento, Color> _colorDe = {
  ClaseDeMovimiento.sinCargo: Color(0xFF5F6368),
  ClaseDeMovimiento.bonificadas: Color(0xFF5B3FA8),
  ClaseDeMovimiento.precioEntero: Color(0xFF0F6E66),
  ClaseDeMovimiento.deAfuera: Color(0xFF1A5FB4),
  ClaseDeMovimiento.paraRendir: Color(0xFF1A5FB4),
};

/// **HISTORIAL de las familias** (6.9.10, pedido del usuario el 30-nov-2026):
/// en ENTRADAS de la fiesta y en VENDER (también para quien tiene "Vende
/// entradas"). Se busca una familia o un número ("¿de quién es el 230?") y se
/// ve todo lo que retiró y compró, en orden: las pulseras VIP y las generales
/// con sus números, las bonificadas, lo de precio entero y lo para rendir, con
/// cuándo, quién y lo anulado.
///
/// **Solo se mira**: no anula, no corrige, no cobra ni imprime (eso sigue en
/// VENTAS, NÚMEROS DE LAS GENERALES y VENDER). El monto de cada venta se ve;
/// **las sumas, solo el jefe** (como en VENTAS). Lee lo que está en el equipo:
/// anda sin internet, y se relee cuando baja algo de otro equipo.
class HistorialDeLasFamiliasScreen extends ConsumerStatefulWidget {
  final Evento evento;

  /// Para abrir directo la ficha de una familia.
  final String? familiaId;

  const HistorialDeLasFamiliasScreen({super.key, required this.evento, this.familiaId});

  @override
  ConsumerState<HistorialDeLasFamiliasScreen> createState() => _HistorialState();
}

class _HistorialState extends ConsumerState<HistorialDeLasFamiliasScreen> {
  static const _anchoDeDosColumnas = 900.0;

  /// Lo que, si baja de otro equipo, cambia el historial.
  static const _tablasQueMiro = {
    'contratos_alumnos',
    'entradas_cajas',
    'entradas_ventas',
    'entradas_anulaciones',
    // Las correcciones de los números de una venta (v87, 1-dic-2026): cambian
    // qué números tiene cada una.
    'entradas_correcciones',
    'entradas_retiro',
    'entradas_entregas',
    'entradas_para_rendir',
  };

  final _buscar = TextEditingController();
  HistorialDeLasFamilias? _historial;
  bool _cargando = true;
  String? _error;
  String? _elegida;
  StreamSubscription<Set<String>>? _cambios;

  @override
  void initState() {
    super.initState();
    _elegida = widget.familiaId;
    _cargar();
    _cambios = ref.read(syncEngineProvider).cambiosBajadosStream.listen((tablas) {
      if (tablas.any(_tablasQueMiro.contains)) _cargar(silencioso: true);
    });
  }

  @override
  void dispose() {
    _cambios?.cancel();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar({bool silencioso = false}) async {
    try {
      final id = widget.evento.id;
      final entradas = ref.read(entradasDeLaFiestaProvider);
      final alumnos = await ref.read(contratosRepositoryProvider).getByEvento(id);
      final ids = [for (final a in alumnos) a.id];
      final retiros = await ref.read(entradasRetiroRepositoryProvider).obtenerPorContratoIds(ids);
      final renglones = await ref.read(entradasEntregasRepositoryProvider).deContratos(ids);
      final ventas = await entradas.ventas(id);
      final anulaciones = await entradas.anulaciones(id);
      final historial = HistorialDeLasFamilias.de(
        alumnos: alumnos,
        // Todas, también las de las familias de baja: es su historia.
        entregas: CajaDeEntregas.de(
          alumnos: [for (final a in alumnos) if (!a.esBajaTemporal) a],
          todos: alumnos,
          retiros: retiros,
          renglones: [for (final l in renglones.values) ...l],
        ).todas,
        ventas: ventas,
        anulaciones: anulaciones,
        cajas: await entradas.cajas(id),
        paraRendir: ParaRendir.de(
          movimientos: await entradas.paraRendir(id),
          ventas: ventas,
          anulaciones: anulaciones,
        ),
      );
      if (!mounted) return;
      setState(() {
        _historial = historial;
        _cargando = false;
        _error = null;
      });
      _abrirLaPedida();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        if (!silencioso) _error = 'No se pudo leer el historial. Volvé a entrar.';
      });
    }
  }

  /// En una pantalla angosta, la familia con que se abrió ([familiaId], la
  /// elegida en VENDER) se abre aparte, una sola vez. Con dos columnas ya se ve
  /// a la derecha.
  bool _abrioLaPedida = false;
  void _abrirLaPedida() {
    final id = widget.familiaId;
    if (_abrioLaPedida || id == null || _historial?.ficha(id) == null) return;
    _abrioLaPedida = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.sizeOf(context).width >= _anchoDeDosColumnas) return;
      _abrir(id, dosColumnas: false);
    });
  }

  void _abrir(String clave, {required bool dosColumnas}) {
    if (dosColumnas) {
      setState(() => _elegida = clave);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Consumer(
          builder: (context, ref, _) {
            final f = _historial?.ficha(clave);
            return Scaffold(
              appBar: AppBar(title: Text(f?.nombre ?? 'Historial')),
              body: f == null
                  ? const SizedBox.shrink()
                  : FichaDeEntradasVista(ficha: f, conPlata: ref.watch(esRolJefeProvider)),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final h = _historial;
    final familias = h?.fichas.where((f) => !f.esDeAfuera).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Historial'),
            Text(
              '${nombreDeLaFiesta(widget.evento)} · '
              '${familias == 1 ? '1 familia' : '$familias familias'}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, key: const Key('historial_error')))
              : LayoutBuilder(
                  builder: (context, c) {
                    final dos = c.maxWidth >= _anchoDeDosColumnas;
                    final lista = _lista(h!, dosColumnas: dos);
                    if (!dos) return lista;
                    final elegida = _elegida == null ? null : h.ficha(_elegida!);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 420, child: lista),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: elegida == null
                              ? const Center(
                                  child: Text(
                                    'Tocá una familia, o buscá un número.',
                                    key: Key('historial_sin_elegir'),
                                  ),
                                )
                              : FichaDeEntradasVista(
                                  key: ValueKey(elegida.clave),
                                  ficha: elegida,
                                  conPlata: ref.watch(esRolJefeProvider),
                                ),
                        ),
                      ],
                    );
                  },
                ),
    );
  }

  Widget _lista(HistorialDeLasFamilias h, {required bool dosColumnas}) {
    final texto = _buscar.text;
    final numero = numeroBuscado(texto);
    final gris = Theme.of(context).hintColor;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        TextField(
          key: const Key('historial_buscar'),
          controller: _buscar,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Apellido, nombre o un número (ej. 230)',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: texto.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Borrar',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(_buscar.clear),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Con letras busca familias (también por quien retiró). Con un número dice de quién es '
          'en cada talonario.',
          style: TextStyle(fontSize: 12, color: gris),
        ),
        const SizedBox(height: 10),
        if (numero != null) ..._delNumero(h, numero, dosColumnas: dosColumnas) else ..._familias(h, texto, dosColumnas: dosColumnas),
      ],
    );
  }

  List<Widget> _familias(HistorialDeLasFamilias h, String texto, {required bool dosColumnas}) {
    final fichas = h.buscar(texto);
    if (fichas.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: Text('Ninguna familia con eso.', key: Key('historial_vacio'))),
        ),
      ];
    }
    final gris = Theme.of(context).hintColor;
    return [
      for (final f in fichas)
        Card(
          key: Key('ficha_${f.clave}'),
          margin: const EdgeInsets.only(bottom: 8),
          color: dosColumnas && f.clave == _elegida
              ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5)
              : null,
          child: ListTile(
            title: Text(f.nombre, style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(
              [
                if (f.esDeAfuera) 'De afuera',
                if (f.division != null) f.division!,
                f.lineaCorta,
              ].join(' · '),
              style: TextStyle(fontSize: 12.5, color: gris),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _abrir(f.clave, dosColumnas: dosColumnas),
          ),
        ),
    ];
  }

  List<Widget> _delNumero(HistorialDeLasFamilias h, int n, {required bool dosColumnas}) {
    final gris = Theme.of(context).hintColor;
    final duenos = h.delNumero(n);
    return [
      Text('El número $n, en cada talonario',
          key: const Key('historial_numero_titulo'),
          style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      for (final (i, d) in duenos.indexed)
        Card(
          key: Key('numero_${d.talonario.name}_$i'),
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Container(
              width: 96,
              padding: const EdgeInsets.symmetric(vertical: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('${d.talonario.etiqueta} $n',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
            title: Text(
              d.libre ? 'Libre' : d.quien!,
              style: TextStyle(
                fontWeight: d.libre ? FontWeight.w500 : FontWeight.w800,
                color: d.libre || d.antes ? gris : null,
                decoration: d.antes ? TextDecoration.lineThrough : null,
              ),
            ),
            subtitle: Text(d.detalle, style: TextStyle(fontSize: 12.5, color: gris)),
            trailing: d.clave == null ? null : const Icon(Icons.chevron_right),
            onTap: d.clave == null ? null : () => _abrir(d.clave!, dosColumnas: dosColumnas),
          ),
        ),
    ];
  }
}

/// La ficha de una familia: lo que retiró y compró, en orden, día por día. Las
/// sumas de plata solo con [conPlata] (el jefe).
class FichaDeEntradasVista extends StatelessWidget {
  final FichaDeEntradas ficha;
  final bool conPlata;

  const FichaDeEntradasVista({super.key, required this.ficha, required this.conPlata});

  @override
  Widget build(BuildContext context) {
    final f = ficha;
    final gris = Theme.of(context).hintColor;
    final filas = <Widget>[];
    String? dia;
    for (final (i, m) in f.movimientos.indexed) {
      final d = HistorialDeLasFamilias.diaDe(m.cuando);
      if (d != dia) {
        dia = d;
        filas.add(Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text(d.toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: gris, letterSpacing: 0.4)),
        ));
      }
      filas.add(_Movimiento(key: Key('mov_$i'), m: m));
    }
    return ListView(
      key: const Key('historial_ficha'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Text(f.nombre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        if (f.division != null || f.esDeAfuera)
          Text(f.esDeAfuera ? 'No es una familia de la fiesta' : f.division!,
              style: TextStyle(fontSize: 13, color: gris)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!f.esDeAfuera) ...[
              _Cuadro('Pulseras VIP', '${f.pulseras} de ${f.pulserasLeTocan}',
                  _faltan(f.pulseras, f.pulserasLeTocan), ClaseDeMovimiento.sinCargo,
                  clave: 'historial_vip'),
              _Cuadro('Generales', '${f.generales} de ${f.generalesLeTocan}',
                  _faltan(f.generales, f.generalesLeTocan), ClaseDeMovimiento.sinCargo,
                  clave: 'historial_generales'),
              _Cuadro('Bonificadas', '${f.bonificadas}', 'compradas', ClaseDeMovimiento.bonificadas,
                  clave: 'historial_bonificadas'),
              _Cuadro('Precio entero', '${f.precioEntero}', 'compradas', ClaseDeMovimiento.precioEntero,
                  clave: 'historial_precio_entero'),
            ],
            if (f.anticipadas > 0 || f.esDeAfuera && f.seLlevo == 0)
              _Cuadro('Anticipadas', '${f.anticipadas}', 'compradas', ClaseDeMovimiento.deAfuera,
                  clave: 'historial_anticipadas'),
            if (f.seLlevo > 0)
              _Cuadro('Para rendir', '${f.seLlevo}', 'rindió ${f.rindio} · le quedan ${f.leQuedan}',
                  ClaseDeMovimiento.paraRendir,
                  clave: 'historial_para_rendir'),
          ],
        ),
        if (conPlata && f.total > 0) ...[
          const SizedBox(height: 10),
          Container(
            key: const Key('historial_plata'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.08),
              border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Pagó en total por entradas ${pesos(f.total)} · efectivo ${pesos(f.efectivo)}'
              '${f.transferencia > 0 ? ' · transferencia ${pesos(f.transferencia)}' : ''} '
              '(sin las anuladas)',
              style: TextStyle(color: Colors.green.shade900, fontWeight: FontWeight.w600),
            ),
          ),
        ],
        if (f.sinNada)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text(
              f.esDeAfuera
                  ? 'Todavía no hay nada.'
                  : 'Todavía no retiró ni compró nada. Le corresponden ${f.pulserasLeTocan} '
                      'pulseras VIP y ${f.generalesLeTocan} generales.',
              key: const Key('historial_sin_nada'),
              style: TextStyle(color: gris),
            ),
          ),
        ...filas,
      ],
    );
  }

  static String _faltan(int hay, int tocan) {
    if (tocan == 0) return 'no le tocan';
    if (hay >= tocan) return 'todas';
    return 'le faltan ${tocan - hay}';
  }
}

class _Cuadro extends StatelessWidget {
  final String titulo;
  final String grande;
  final String chico;
  final ClaseDeMovimiento clase;
  final String clave;

  const _Cuadro(this.titulo, this.grande, this.chico, this.clase, {required this.clave});

  @override
  Widget build(BuildContext context) {
    final color = _colorDe[clase]!;
    return Container(
      width: 150,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: TextStyle(fontSize: 12, color: color)),
          Text(grande,
              key: Key(clave),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color)),
          Text(chico, style: TextStyle(fontSize: 11.5, color: color)),
        ],
      ),
    );
  }
}

class _Movimiento extends StatelessWidget {
  final MovimientoDeEntradas m;

  const _Movimiento({super.key, required this.m});

  @override
  Widget build(BuildContext context) {
    final gris = Theme.of(context).hintColor;
    final color = _colorDe[m.clase]!;
    final tachado = m.cuenta
        ? const TextStyle(fontWeight: FontWeight.w600)
        : TextStyle(fontWeight: FontWeight.w600, color: gris, decoration: TextDecoration.lineThrough);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.shade300))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            child: Text(HistorialDeLasFamilias.horaDe(m.cuando),
                style: TextStyle(fontSize: 12, color: gris)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(m.clase.etiqueta,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
                    ),
                    Text(m.que, style: tachado),
                  ],
                ),
                const SizedBox(height: 2),
                Text(m.detalle, style: TextStyle(fontSize: 12, color: gris)),
                if (!m.cuenta)
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: m.yaNoCuenta!.startsWith('Anulada') ? 'ANULADA' : 'NO CUENTA · ',
                        style: TextStyle(fontWeight: FontWeight.w800, color: Colors.red.shade700),
                      ),
                      TextSpan(
                        text: m.yaNoCuenta!.startsWith('Anulada')
                            ? m.yaNoCuenta!.substring('Anulada'.length)
                            : m.yaNoCuenta!.replaceFirst('No cuenta: ', ''),
                      ),
                    ]),
                    style: TextStyle(fontSize: 12, color: gris),
                  ),
              ],
            ),
          ),
          if (m.monto != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '${pesos(m.monto!)} · ${m.medio}',
                style: tachado.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}
