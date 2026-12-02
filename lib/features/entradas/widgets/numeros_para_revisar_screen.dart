import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/sync_engine.dart';
import '../../../models/entradas_retiro.dart';
import '../../../models/evento.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../common/utils/quien_opera.dart';
import '../../common/utils/solo_jefe.dart';
import '../cuentas/numeros_de_entradas.dart';
import '../cuentas/para_rendir.dart';
import '../cuentas/sugerencia_de_numeros.dart';
import '../datos/entradas_repositorio.dart';
import '../pdf/comprobante_entradas_pdf.dart';
import '../providers/entradas_providers.dart';
import '../services/nombre_de_la_fiesta.dart';
import 'corregir_numeros_dialog.dart';

/// Lo que REVISAR Y CORREGIR lee de la venta de una fiesta, ya contado
/// ([revision]). Lo arma [leerRevisionDeNumeros]; VENTAS lo usa para decir
/// cuántos números hay para revisar.
class DatosDeLaRevision {
  final RevisionDeNumeros revision;
  final List<VentaEntradas> ventas;
  final List<AnulacionEntradas> anulaciones;
  final List<VentaEntradas> deOtras;
  final List<AnulacionEntradas> anulacionesDeOtras;
  final Map<String, List<TramoTalonario>> reservados;
  final List<CorreccionEntradas> correcciones;
  final Map<String, String> nombres;

  const DatosDeLaRevision({
    required this.revision,
    required this.ventas,
    required this.anulaciones,
    required this.deOtras,
    required this.anulacionesDeOtras,
    required this.reservados,
    required this.correcciones,
    required this.nombres,
  });
}

/// Lee la venta de [evento] (y la bonificada de las otras fiestas de la
/// temporada: es un solo talonario) y arma la revisión. **Solo lee.**
Future<DatosDeLaRevision> leerRevisionDeNumeros(
  EntradasDeLaFiesta entradas, {
  required Evento evento,
  required DateTime hoyAr,
  required Future<Map<String, String>> Function() nombresDeLasFiestas,
}) async {
  final id = evento.id;
  final ventas = await entradas.ventas(id);
  final anulaciones = await entradas.anulaciones(id);
  var deOtras = const <VentaEntradas>[];
  var anulacionesDeOtras = const <AnulacionEntradas>[];
  var nombres = const <String, String>{};
  try {
    final desde = TemporadaDeEntradas.desde(hoyAr);
    deOtras = [
      for (final v in await entradas.ventasDeTodasLasFiestas(desde: desde))
        if (v.eventoId != id && TemporadaDeEntradas.esDeEsta(v.createdAt, hoyAr)) v,
    ];
    anulacionesDeOtras = [
      for (final a in await entradas.anulacionesDeTodasLasFiestas(desde: desde))
        if (a.eventoId != id) a,
    ];
    nombres = await nombresDeLasFiestas();
  } catch (_) {
    // Sin lo de las otras fiestas se revisa solo esta.
  }
  final reservados = NumerosDeEntradas.ocupadosParaRendir(
    ParaRendir.de(
      movimientos: await entradas.paraRendir(id),
      ventas: ventas,
      anulaciones: anulaciones,
    ).bloques,
  );
  final aca = nombreDeLaFiesta(evento);
  return DatosDeLaRevision(
    revision: RevisionDeNumeros.de(
      eventoId: id,
      ventas: ventas,
      anulaciones: anulaciones,
      deOtras: deOtras,
      anulacionesDeOtras: anulacionesDeOtras,
      reservados: reservados,
      fiesta: (e) => e == id ? aca : (nombres[e] ?? 'otra fiesta'),
    ),
    ventas: ventas,
    anulaciones: anulaciones,
    deOtras: deOtras,
    anulacionesDeOtras: anulacionesDeOtras,
    reservados: reservados,
    correcciones: await entradas.correcciones(id),
    nombres: nombres,
  );
}

/// **REVISAR Y CORREGIR** (1-dic-2026, solo en modo jefe): los números de las
/// ventas de una fiesta que están en dos ventas, con la sugerencia de cuál
/// corregir y con qué números, las ventas para mirar, las ya corregidas (con
/// EDITAR) y los números que nadie tiene anotados.
///
/// **No toca la plata ni la caja, y la venta no se edita**: guarda una
/// corrección (`EntradasDelJefe.corregirNumeros`), otra fila, con motivo.
/// **Nada se corrige solo**: la sugerencia viene escrita y el jefe confirma.
///
/// Con [abrirVenta], abre de entrada el editor de esa venta (CORREGIR NÚMEROS
/// de VENTAS).
class NumerosParaRevisarScreen extends ConsumerStatefulWidget {
  final Evento evento;
  final String? abrirVenta;

  const NumerosParaRevisarScreen({super.key, required this.evento, this.abrirVenta});

  @override
  ConsumerState<NumerosParaRevisarScreen> createState() =>
      _NumerosParaRevisarScreenState();
}

class _NumerosParaRevisarScreenState
    extends ConsumerState<NumerosParaRevisarScreen> {
  bool _cargando = true;
  String? _errorCarga;
  DatosDeLaRevision? _datos;
  bool _ocupado = false;
  bool _yaAbrio = false;
  StreamSubscription<Set<String>>? _cambiosSub;

  static const _tablasQueMiro = {
    'entradas_ventas',
    'entradas_anulaciones',
    'entradas_correcciones',
    'entradas_para_rendir',
  };

  @override
  void initState() {
    super.initState();
    _cargar();
    _cambiosSub =
        ref.read(syncEngineProvider).cambiosBajadosStream.listen((tablas) {
      if (!_ocupado && tablas.any(_tablasQueMiro.contains)) {
        _cargar(silencioso: true);
      }
    });
  }

  @override
  void dispose() {
    _cambiosSub?.cancel();
    super.dispose();
  }

  String get _fiesta => nombreDeLaFiesta(widget.evento);

  String _fiestaDe(String eventoId) => eventoId == widget.evento.id
      ? _fiesta
      : (_datos?.nombres[eventoId] ?? 'otra fiesta');

  Future<void> _cargar({bool silencioso = false}) async {
    try {
      final datos = await leerRevisionDeNumeros(
        ref.read(entradasDeLaFiestaProvider),
        evento: widget.evento,
        hoyAr: ref.read(hoyEnArgentinaProvider)(),
        nombresDeLasFiestas: ref.read(nombresDeLasFiestasProvider),
      );
      if (!mounted) return;
      setState(() {
        _datos = datos;
        _cargando = false;
        _errorCarga = null;
      });
      final abrir = widget.abrirVenta;
      if (!_yaAbrio && abrir != null) {
        _yaAbrio = true;
        final venta = _ventaPorId(abrir);
        if (venta != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _corregir(venta));
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        if (!silencioso) {
          _errorCarga = 'No se pudieron leer las ventas. Volvé a entrar.';
        }
      });
    }
  }

  VentaEntradas? _ventaPorId(String id) {
    final d = _datos;
    if (d == null) return null;
    for (final v in [...d.ventas, ...d.deOtras]) {
      if (v.id == id) return v;
    }
    return null;
  }

  void _decir(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  /// La llave: corregir los números de una venta es solo del jefe.
  bool _frenaSinModoJefe() {
    if (ref.read(esRolJefeProvider)) return false;
    _decir('$kSoloEnModoJefe: corregir los números de una venta es del jefe.');
    return true;
  }

  /// Los números de [tramos] que figuran en otra venta del [talonario], sin
  /// contar [venta]: lo que avisa el editor (no frena).
  List<NumeroYaDado> _yaDados(
    VentaEntradas venta,
    TalonarioDeEntradas talonario,
    List<TramoTalonario> tramos,
  ) {
    final d = _datos;
    if (d == null) return const [];
    final todas = [...d.ventas, ...d.deOtras];
    final anulaciones = [...d.anulaciones, ...d.anulacionesDeOtras];
    final Map<String, List<TramoTalonario>> ocupados;
    if (talonario == TalonarioDeEntradas.bonificada) {
      ocupados = NumerosDeEntradas.ocupadosDeLaBonificada(
        todas,
        anulaciones,
        salvo: venta.id,
        fiesta: (e) => e == venta.eventoId ? null : _fiestaDe(e),
      );
    } else {
      ocupados = {
        ...NumerosDeEntradas.ocupadosDeLaVenta(
          [for (final v in todas) if (v.eventoId == venta.eventoId) v],
          anulaciones,
          salvo: venta.id,
        ),
        // Lo dado para rendir solo se conoce de esta fiesta.
        if (venta.eventoId == widget.evento.id) ...d.reservados,
      };
    }
    return NumerosDeEntradas.yaDados(
      tramos: tramos,
      ocupados: ocupados,
      talonario: talonario,
    );
  }

  /// CORREGIR (o EDITAR) los números de [venta]: abre el editor, con la
  /// sugerencia escrita, y guarda lo que el jefe confirme. Con [opciones], el
  /// editor deja elegir cuál de las ventas del caso corregir.
  Future<void> _corregir(
    VentaEntradas venta, {
    List<VentaEntradas>? opciones,
    Set<String> sugeridas = const {},
  }) async {
    if (_frenaSinModoJefe()) return;
    final d = _datos;
    if (d == null || _ocupado || !mounted) return;
    final pedida = await pedirCorreccionDeNumeros(
      context,
      opciones: opciones ?? [venta],
      elegida: venta,
      revision: d.revision,
      fiesta: _fiestaDe,
      yaDados: _yaDados,
      sugeridas: sugeridas,
    );
    if (pedida == null || !mounted) return;
    // Otra vez la llave: el modo jefe pudo cerrarse con la ventana abierta.
    if (_frenaSinModoJefe()) return;
    setState(() => _ocupado = true);
    try {
      final jefe = ref.read(entradasDelJefeProvider);
      final renglones = pedida.renglones;
      if (renglones == null) {
        await jefe.volverALoAnotado(
          pedida.venta,
          motivo: pedida.motivo,
          quien: quienOpera(ref),
        );
        _decir('La venta de ${pedida.venta.compradorNombre} volvió a lo anotado al vender.');
      } else {
        await jefe.corregirNumeros(
          pedida.venta,
          renglones: renglones,
          motivo: pedida.motivo,
          quien: quienOpera(ref),
        );
        _decir('Corregidos los números de ${pedida.venta.compradorNombre}.');
      }
      avisarQueCambioLaVenta(ref, widget.evento.id);
    } catch (_) {
      _decir('No se pudo guardar la corrección. Probá de nuevo.');
    }
    await _cargar(silencioso: true);
    if (mounted) setState(() => _ocupado = false);
  }

  /// ESTÁ BIEN ASÍ: la venta se revisó y sus números están bien. Queda anotado
  /// como una corrección que no cambia nada (deja de salir para mirar).
  Future<void> _estaBien(VentaEntradas venta) async {
    if (_frenaSinModoJefe()) return;
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(entradasDelJefeProvider).corregirNumeros(
            venta,
            renglones: [
              for (var i = 0; i < venta.renglones.length; i++)
                NumerosCorregidos(
                  talonario: NumerosDeEntradas.talonarioDelRenglon(venta, i).name,
                  numeros: TramoTalonario.aTexto(
                    NumerosDeEntradas.delRenglon(venta, i).isNotEmpty
                        ? NumerosDeEntradas.delRenglon(venta, i)
                        : NumerosDeEntradas.anotadosAlVender(venta, i),
                  ),
                ),
            ],
            motivo: 'Revisado: está bien como está',
            quien: quienOpera(ref),
          );
      avisarQueCambioLaVenta(ref, widget.evento.id);
      _decir('Anotado: la venta de ${venta.compradorNombre} está bien así.');
    } catch (_) {
      _decir('No se pudo guardar. Probá de nuevo.');
    }
    await _cargar(silencioso: true);
    if (mounted) setState(() => _ocupado = false);
  }

  // ── Pantalla ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final esJefe = ref.watch(esRolJefeProvider);
    final d = _datos;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Números para revisar'),
            Text(
              _fiesta,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _errorCarga != null
              ? Center(child: Text(_errorCarga!))
              : _cuerpo(d!, esJefe),
    );
  }

  String _talonario(TalonarioDeEntradas t) => t == TalonarioDeEntradas.bonificada
      ? 'BONIFICADOS'
      : 'ANTICIPADAS de $_fiesta';

  String _resumenDe(VentaEntradas v) => [
        ComprobanteEntradasPdf.cuando(v.createdAt),
        v.cantidad == 1 ? '1 entrada' : '${v.cantidad} entradas',
        if ((v.hechoPor ?? '').isNotEmpty) 'vendió ${v.hechoPor}',
        v.contratoAlumnoId == null ? 'de afuera' : 'familia',
        if (v.eventoId != widget.evento.id) _fiestaDe(v.eventoId),
      ].join(' · ');

  /// "Bonificados 114 al 122" (lo que propone una sugerencia).
  String _propuesta(SugerenciaDeNumeros s) =>
      '${s.talonario == TalonarioDeEntradas.bonificada ? 'Bonificados' : 'Anticipadas'} '
      '${TramoTalonario.legible(s.tramos)}';

  Widget _cuerpo(DatosDeLaRevision d, bool esJefe) {
    final r = d.revision;
    final gris = Colors.grey.shade700;
    final vigentes = CorreccionEntradas.vigentes(d.correcciones);
    final conCorreccion = [
      for (final v in d.ventas)
        if (v.correccion != null) v,
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              r.cuantos == 0
                  ? 'No hay números para revisar.'
                  : r.cuantos == 1
                      ? '1 número para revisar.'
                      : '${r.cuantos} números para revisar.',
              key: const Key('revisar_resumen'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            Text(
              esJefe
                  ? 'Mirá el talón antes de guardar: lo que viene escrito es una '
                      'sugerencia. No toca la plata ni la caja.'
                  : '$kSoloEnModoJefe: corregir los números de una venta es del jefe.',
              key: const Key('revisar_motivo'),
              style: TextStyle(fontSize: 12.5, color: gris),
            ),
            for (final (i, c) in r.casos.indexed) _caso(i, c, esJefe, gris),
            for (final (i, s) in r.paraMirar.indexed) _paraMirar(i, s, esJefe, gris),
            if (conCorreccion.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text(
                'Ya revisadas',
                key: Key('revisar_corregidas'),
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              for (final v in conCorreccion) _corregida(v, vigentes[v.id], esJefe, gris),
            ],
            if (r.huecos.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text(
                'Números que nadie tiene anotados',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              Text(
                'Entre el primero y el último anotado de cada talonario. Lo dado '
                'para rendir cuenta como anotado.',
                style: TextStyle(fontSize: 12.5, color: gris),
              ),
              const SizedBox(height: 4),
              for (final t in TalonarioDeEntradas.values)
                if (r.huecos[t] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: t == TalonarioDeEntradas.bonificada
                                ? 'Bonificados (todas las fiestas): '
                                : 'Anticipadas de $_fiesta: ',
                            style: TextStyle(color: gris),
                          ),
                          TextSpan(
                            text: [for (final h in r.huecos[t]!) h.texto].join(' · '),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                      key: Key('huecos_${t.name}'),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tarjeta({required Key key, required List<Widget> hijos, Color? borde}) => Container(
        key: key,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: borde ?? const Color(0x80D4AF37), width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos),
      );

  Widget _venta(String clave, VentaEntradas v, Color gris) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          key: Key(clave),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(v.compradorNombre, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(_resumenDe(v), style: TextStyle(fontSize: 12.5, color: gris)),
            Text(
              'Anotado: ${NumerosDeEntradas.legibleDeLaVenta(v) ?? 'sin números'}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );

  Widget _sugerencia(String clave, SugerenciaDeNumeros s, {String? antes}) {
    final color = switch (s.grado) {
      GradoDeSugerencia.muyProbable || GradoDeSugerencia.comoEsta => const Color(0xFF1B7F3B),
      GradoDeSugerencia.posible => const Color(0xFF8A6200),
      GradoDeSugerencia.sinPista => const Color(0xFF5F6368),
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.45)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Sugerencia · ${s.grado.texto}. ',
              style: TextStyle(fontWeight: FontWeight.w800, color: color),
            ),
            TextSpan(text: antes ?? ''),
            TextSpan(text: s.porque),
          ],
        ),
        key: Key(clave),
        style: const TextStyle(fontSize: 13),
      ),
    );
  }

  Widget _caso(int i, CasoRepetido c, bool esJefe, Color gris) {
    final s = c.sugerida;
    final dosFiestas = c.vieja.eventoId != c.nueva.eventoId;
    return _tarjeta(
      key: Key('caso_$i'),
      hijos: [
        Text(
          'El ${c.numero} de ${_talonario(c.talonario)} está en dos ventas'
          '${dosFiestas ? ', de dos fiestas' : ''}',
          key: Key('caso_titulo_$i'),
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
        ),
        _venta('caso_${i}_vieja', c.vieja, gris),
        _venta('caso_${i}_nueva', c.nueva, gris),
        if (s != null)
          _sugerencia(
            'caso_sugerencia_$i',
            s,
            antes: 'Corregir la de ${s.venta.compradorNombre}: ${_propuesta(s)}. ',
          ),
        Align(
          alignment: Alignment.centerRight,
          child: Tooltip(
            message: esJefe ? 'Ver, cambiar y guardar' : kSoloEnModoJefe,
            child: FilledButton(
              key: Key('caso_corregir_$i'),
              onPressed: esJefe && !_ocupado
                  ? () => _corregir(
                        s?.venta ?? c.vieja,
                        opciones: c.ventas,
                        sugeridas: {if (s != null) s.venta.id},
                      )
                  : null,
              child: const Text('VER Y CORREGIR'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _paraMirar(int i, SugerenciaDeNumeros s, bool esJefe, Color gris) => _tarjeta(
        key: Key('mirar_$i'),
        borde: const Color(0xFFD9D2BD),
        hijos: [
          Text(
            'Otra venta para mirar: no está repetida',
            key: Key('mirar_titulo_$i'),
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
          ),
          _venta('mirar_${i}_venta', s.venta, gris),
          _sugerencia(
            'mirar_sugerencia_$i',
            s,
            antes: 'Es una familia sin descuento: el papel pudo salir de '
                '${_propuesta(s)}. ',
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              Tooltip(
                message: esJefe ? 'Sus números están bien: no vuelve a salir' : kSoloEnModoJefe,
                child: OutlinedButton(
                  key: Key('mirar_bien_$i'),
                  onPressed: esJefe && !_ocupado ? () => _estaBien(s.venta) : null,
                  child: const Text('ESTÁ BIEN ASÍ'),
                ),
              ),
              Tooltip(
                message: esJefe ? 'Ver, cambiar y guardar' : kSoloEnModoJefe,
                child: FilledButton(
                  key: Key('mirar_corregir_$i'),
                  onPressed: esJefe && !_ocupado ? () => _corregir(s.venta) : null,
                  child: const Text('VER Y CORREGIR'),
                ),
              ),
            ],
          ),
        ],
      );

  Widget _corregida(VentaEntradas v, CorreccionEntradas? c, bool esJefe, Color gris) {
    final cambio = NumerosDeEntradas.estaCorregida(v);
    final antes = NumerosDeEntradas.legibleDeLaVenta(v.conCorreccion(null));
    return Card(
      key: Key('corregida_${v.id}'),
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(v.compradorNombre, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(_resumenDe(v), style: TextStyle(fontSize: 12.5, color: gris)),
                  Text(
                    cambio
                        ? 'Ahora: ${NumerosDeEntradas.legibleDeLaVenta(v) ?? 'sin números'}'
                        : 'Revisada: está bien así (${antes ?? 'sin números'})',
                    key: Key('corregida_ahora_${v.id}'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1B7F3B),
                    ),
                  ),
                  if (cambio)
                    Text(
                      'Antes: ${antes ?? 'sin números'}',
                      key: Key('corregida_antes_${v.id}'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: gris,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  if (c != null)
                    Text(
                      [
                        '${(c.hechoPor ?? '').isEmpty ? 'Corregida' : 'Corrigió ${c.hechoPor}'}'
                            ' el ${ComprobanteEntradasPdf.cuando(c.createdAt)}',
                        c.motivo,
                      ].join(' · '),
                      style: TextStyle(fontSize: 12.5, color: gris),
                    ),
                ],
              ),
            ),
            Tooltip(
              message: esJefe ? 'Cambiarla de nuevo, o volver a lo anotado' : kSoloEnModoJefe,
              child: TextButton(
                key: Key('editar_${v.id}'),
                onPressed: esJefe && !_ocupado ? () => _corregir(v) : null,
                child: const Text('EDITAR'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
