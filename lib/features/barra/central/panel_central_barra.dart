import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/database/sync_queue.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/services/connectivity_service.dart';
import '../../common/widgets/operational_sync_coordinator.dart';
import '../estilos/disenio_barra.dart';
import '../providers/barra_del_jefe_provider.dart';
import '../services/barra_sin_internet.dart';
import '../services/barras_del_salon.dart';
import 'central_barra.dart';
import 'central_barra_provider.dart';
import 'central_en_el_celular.dart';

/// La central de la barra en la notebook, arriba de CAJAS: prenderla, a qué dirección se
/// conectan las tablets, qué cajas están conectadas y **lo que cada una tiene sin subir**
/// ("al día" o "2 ventas por subir"), y lo de esta notebook ("Todo subido").
///
/// **De qué barra es esta notebook** (25-nov-2026: una notebook y una central por barra):
/// se elige antes de prenderla (Barra 1 · Barra 2, la última queda elegida) y la central
/// lo dice. Si ve a la central de la otra barra, **se enganchan solas** y el panel lo
/// dice; si no, "esta barra trabaja sola".
class PanelCentralDeLaBarra extends ConsumerStatefulWidget {
  final String eventoId;

  /// La fecha de la fiesta: esa noche la central vuelve sola después de un reinicio.
  final DateTime? fechaDeLaFiesta;

  /// **Sin el botón APAGAR** (27-nov-2026): en la vista simple de la notebook, a la vista de
  /// todos, la central prendida no se apaga con un clic ("la central debe estar prendida,
  /// si no todos se desconectan"). PRENDER sí queda, por si está apagada.
  final bool sinApagar;

  const PanelCentralDeLaBarra({
    super.key,
    required this.eventoId,
    this.fechaDeLaFiesta,
    this.sinApagar = false,
  });

  @override
  ConsumerState<PanelCentralDeLaBarra> createState() => _PanelCentralDeLaBarraState();
}

class _PanelCentralDeLaBarraState extends ConsumerState<PanelCentralDeLaBarra> {
  bool _prendiendo = false;

  /// La barra elegida para prenderla. Null hasta leer la recordada.
  String? _barra;

  @override
  void initState() {
    super.initState();
    // Si estaba prendida (se reinició la notebook), se vuelve a prender sola, con su barra.
    Future.microtask(() => ref
        .read(centralDeLaBarraProvider.notifier)
        .reanudar(widget.eventoId, fechaDeLaFiesta: widget.fechaDeLaFiesta));
    Future.microtask(() async {
      final recordada = await ref.read(barraDelEquipoProvider).leer();
      if (mounted && _barra == null) setState(() => _barra = recordada ?? kBarrasDelSalon.first);
    });
  }

  Future<void> _prender() async {
    setState(() => _prendiendo = true);
    await ref
        .read(centralDeLaBarraProvider.notifier)
        .prender(widget.eventoId, barra: _barra ?? kBarrasDelSalon.first);
    if (mounted) setState(() => _prendiendo = false);
  }

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(centralDeLaBarraProvider);
    final deEstaFiesta = estado.prendida && estado.eventoId == widget.eventoId;
    // En un celular (5-dic-2026) se dice "este celular", y la dirección va en grande.
    final enUnCelular = ref.watch(esteEquipoEsAndroidProvider);
    final borde = TemaBarra.of(context).linea;
    final elegida = _barra ?? kBarrasDelSalon.first;
    return DecoratedBox(
      key: const Key('central_barra_panel'),
      decoration: BoxDecoration(
        color: TemaBarra.of(context).superficie,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: deEstaFiesta ? TemaBarra.of(context).bien.withValues(alpha: 0.45) : borde),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.hub_outlined,
                      size: 18,
                      color: deEstaFiesta ? TemaBarra.of(context).bien : TemaBarra.of(context).textoSuave,
                    ),
                    const SizedBox(width: 8),
                    // En un celular angosto, "CENTRAL PRENDIDA · LAS DOS BARRAS" baja de renglón.
                    Flexible(
                      child: Text(
                        deEstaFiesta
                            ? 'CENTRAL PRENDIDA${estado.lasDos ? ' · LAS DOS BARRAS' : estado.barra == null ? '' : ' · ${estado.barra!.toUpperCase()}'}'
                            : 'CENTRAL DE LA BARRA',
                        key: const Key('central_barra_titulo'),
                        style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                    ),
                  ],
                ),
                if (deEstaFiesta && !widget.sinApagar)
                  TextButton(
                    key: const Key('central_barra_apagar'),
                    onPressed: () => ref.read(centralDeLaBarraProvider.notifier).apagar(),
                    child: const Text('APAGAR'),
                  )
                else if (!deEstaFiesta)
                  FilledButton.icon(
                    key: const Key('central_barra_prender'),
                    onPressed: _prendiendo ? null : _prender,
                    icon: const Icon(Icons.power_settings_new),
                    label: const Text('PRENDER LA CENTRAL'),
                    style: FilledButton.styleFrom(
                      backgroundColor: TemaBarra.of(context).acento,
                      foregroundColor: TemaBarra.of(context).sobreAcento,
                      minimumSize: const Size(0, 44),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (estado.error != null && estado.eventoId == widget.eventoId)
              Text(estado.error!, style: TextStyle(color: TemaBarra.of(context).mal))
            else if (!deEstaFiesta) ...[
              Text(
                enUnCelular
                    ? 'Prendela la noche de la fiesta: las tablets la encuentran solas por el wifi y se ven '
                        'entre ellas, también sin internet. Este celular guarda todo y lo sube cuando tenga '
                        'internet. Dejalo enchufado y con la app abierta.'
                    : 'Prendela en la notebook de cada barra la noche de la fiesta: las tablets de esa barra '
                        'la encuentran solas por el wifi y se ven entre ellas, también sin internet. Si las dos '
                        'notebooks se ven, se pasan todo solas.',
                style: TextStyle(fontSize: 13, color: TemaBarra.of(context).textoSuave),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(enUnCelular ? 'Este celular es de' : 'Esta notebook es de', style: const TextStyle(fontSize: 13)),
                  for (final b in kBarrasDelSalon)
                    ChoiceChip(
                      key: Key('central_barra_de_${kBarrasDelSalon.indexOf(b) + 1}'),
                      label: Text('la $b'),
                      selected: elegida == b,
                      onSelected: _prendiendo ? null : (_) => setState(() => _barra = b),
                    ),
                  // Una central para las dos barras (5-dic-2026): en el campo, un solo celular.
                  ChoiceChip(
                    key: const Key('central_barra_de_las_dos'),
                    label: const Text('las dos'),
                    selected: elegida == kLasDosBarras,
                    onSelected: _prendiendo ? null : (_) => setState(() => _barra = kLasDosBarras),
                  ),
                ],
              ),
            ] else ...[
              Text(
                estado.direccion == null
                    ? '${enUnCelular ? 'Este celular' : 'Esta notebook'} no está conectad${enUnCelular ? 'o' : 'a'} a ningún wifi: '
                        '${enUnCelular ? 'conectalo al router del salón o compartí el wifi del celular' : 'conectala al router del salón'}.'
                    : 'Las tablets la encuentran solas. Si alguna no, que escriba ${estado.direccion}.',
                key: const Key('central_barra_direccion'),
                style: TextStyle(fontSize: 13, color: TemaBarra.of(context).textoMedio),
              ),
              // En un celular la dirección va en grande, para dictarla o mostrarla (5-dic-2026).
              if (enUnCelular && estado.direccion != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SelectableText(
                    estado.direccion!,
                    key: const Key('central_barra_direccion_grande'),
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: TemaBarra.of(context).texto,
                    ),
                  ),
                ),
              if (enUnCelular) const _SinAhorroDeBateria(),
              if (!estado.contestaBusqueda)
                Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    '${enUnCelular ? 'Este celular' : 'Esta notebook'} no puede contestarles a las tablets que la buscan: van a tener que '
                    'escribir la dirección.',
                    style: TextStyle(fontSize: 13, color: TemaBarra.of(context).atencion),
                  ),
                ),
              const SizedBox(height: 6),
              // De las dos barras no hay otra con quién engancharse (5-dic-2026).
              if (!estado.lasDos) _OtraBarra(estado),
              // Lo de todas las cajas, a la nube (5-dic-2026).
              if (estado.subida case final subida?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Builder(builder: (context) {
                    // Las palabras de la subida (6-dic-2026): "Lo de las cajas: Subiendo 120
                    // de 807 · 14 %", en rojo si no avanza o la nube no aceptó algo.
                    final palabras = subida.palabras(ahora: DateTime.now());
                    final tema = TemaBarra.of(context);
                    return Text(
                      palabras.texto,
                      key: const Key('central_barra_subida'),
                      style: TextStyle(
                        fontSize: 13,
                        color: switch (palabras.tono) {
                          TonoDeLaSubida.bien => tema.bien,
                          TonoDeLaSubida.mal => tema.mal,
                          TonoDeLaSubida.avanza => tema.atencion,
                          TonoDeLaSubida.espera => tema.textoMedio,
                        },
                      ),
                    );
                  }),
                ),
              _RecibeTodo(estado, esteEquipo: enUnCelular ? 'este celular' : 'esta notebook'),
              const SizedBox(height: 10),
              if (estado.soloCajas.isEmpty)
                Text(
                  'Todavía no se conectó ninguna caja.',
                  key: Key('central_barra_sin_cajas'),
                  style: TextStyle(fontSize: 13, color: TemaBarra.of(context).textoSuave),
                )
              else
                for (final c in estado.soloCajas) _Caja(c, esteEquipo: enUnCelular ? 'este celular' : 'esta notebook'),
              if (estado.rechazos.isNotEmpty) ...[
                const SizedBox(height: 8),
                _Rechazos(estado.rechazos),
              ],
              if (estado.enlaceDeLaPagina != null) ...[
                const SizedBox(height: 10),
                _ParaElIphone(estado),
              ],
              const SizedBox(height: 6),
              const _EstaNotebook(),
            ],
          ],
        ),
      ),
    );
  }
}

/// **Para el iPhone de la encargada y del repositor** (28-nov-2026): el QR de la página
/// que sirve esta notebook por el wifi, y quiénes la tienen abierta.
class _ParaElIphone extends StatelessWidget {
  final EstadoCentralBarra estado;
  const _ParaElIphone(this.estado);

  @override
  Widget build(BuildContext context) {
    final enlace = estado.enlaceDeLaPagina!;
    final abiertas = [for (final p in estado.paginas) if (p.conectada) p.nombre];
    return Wrap(
      key: const Key('central_barra_para_el_iphone'),
      spacing: 14,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: QrImageView(data: enlace, version: QrVersions.auto, size: 120, padding: EdgeInsets.zero),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PARA EL IPHONE DE LA ENCARGADA Y DEL REPOSITOR',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              const SizedBox(height: 4),
              Text(
                'Con el teléfono en el wifi de esta barra, la cámara al QR (o escribir $enlace en Safari). '
                'Entra solo con su PIN, sin internet.',
                key: const Key('central_barra_enlace_de_la_pagina'),
                style: TextStyle(fontSize: 13, color: TemaBarra.of(context).textoMedio),
              ),
              const SizedBox(height: 4),
              Text(
                abiertas.isEmpty ? 'Nadie la tiene abierta.' : 'La tienen abierta: ${abiertas.join(', ')}.',
                key: const Key('central_barra_paginas'),
                style: TextStyle(fontSize: 13, color: TemaBarra.of(context).textoSuave),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// El enganche con la central de la otra barra: "Enganchada con la Barra 2: se pasan
/// todo", o "Esta barra trabaja sola" si no la ve (cada router por su lado).
class _OtraBarra extends StatelessWidget {
  final EstadoCentralBarra estado;

  const _OtraBarra(this.estado);

  @override
  Widget build(BuildContext context) {
    final conectadas = [for (final o in estado.otras) if (o.conectada) o];
    final String texto;
    final Color color;
    if (conectadas.isNotEmpty) {
      final nombres = {for (final o in conectadas) o.barra ?? 'la otra barra'}.join(' y ');
      texto = 'Enganchada con la central de $nombres: se pasan todo, y la encargada ve las dos barras '
          'desde cualquier punta.';
      color = TemaBarra.of(context).bien;
    } else if (estado.otras.isNotEmpty) {
      texto = 'Se cortó el enganche con la otra barra: cada una sigue sola y se juntan cuando se '
          'vuelvan a ver (o con internet).';
      color = TemaBarra.of(context).atencion;
    } else {
      texto = 'No ve la central de otra barra: esta barra trabaja sola. Si las dos notebooks quedan en '
          'la misma red, se enganchan solas.';
      color = TemaBarra.of(context).textoSuave;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          conectadas.isNotEmpty ? Icons.link : Icons.link_off,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            texto,
            key: const Key('central_barra_otra'),
            style: TextStyle(fontSize: 13, color: color),
          ),
        ),
      ],
    );
  }
}

/// Lo que la central **no guardó** de lo que le mandaron por el wifi: cuántas cosas y las
/// últimas, con la hora, quién y por qué (28-nov-2026). Sin plata: va también en la vista
/// simple de la notebook.
class _Rechazos extends StatelessWidget {
  final List<RechazoDeLaCentral> rechazos;

  const _Rechazos(this.rechazos);

  static String _hora(DateTime d) {
    String dos(int n) => n.toString().padLeft(2, '0');
    final l = d.toLocal();
    return '${dos(l.hour)}:${dos(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final ambar = TemaBarra.of(context).atencion;
    final n = rechazos.length;
    final ultimos = rechazos.reversed.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.report_gmailerrorred_outlined, size: 16, color: ambar),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                n == 1
                    ? 'La central no aceptó una cosa que le mandaron: no se guardó ni se repartió.'
                    : 'La central no aceptó $n cosas que le mandaron: no se guardaron ni se repartieron.',
                key: const Key('central_barra_rechazos'),
                style: TextStyle(fontSize: 13, color: ambar, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        for (var i = 0; i < ultimos.length; i++)
          Padding(
            padding: const EdgeInsets.only(left: 22, top: 2),
            child: Text(
              '${_hora(ultimos[i].cuando)} · ${ultimos[i].nombre}: ${ultimos[i].motivo}',
              key: Key('central_barra_rechazo_$i'),
              style: TextStyle(fontSize: 13, color: TemaBarra.of(context).textoMedio),
            ),
          ),
        if (n > ultimos.length)
          Padding(
            padding: const EdgeInsets.only(left: 22, top: 2),
            child: Text(
              'y ${n - ultimos.length} más de antes.',
              style: TextStyle(fontSize: 13, color: TemaBarra.of(context).textoSuave),
            ),
          ),
      ],
    );
  }
}

/// Una caja conectada: si está, y lo que tiene sin subir a la nube.
class _Caja extends StatelessWidget {
  final CajaConectada caja;

  /// "este celular" o "esta notebook".
  final String esteEquipo;

  const _Caja(this.caja, {this.esteEquipo = 'esta notebook'});

  @override
  Widget build(BuildContext context) {
    final p = caja.porSubir;
    final tema = TemaBarra.of(context);
    // **Si esta central ya tiene todo lo de esa caja** (5-dic-2026): lo que importa antes
    // de irse. Se sigue viendo con la tablet desconectada. Una tablet de antes no lo dice:
    // queda lo de siempre (lo que tiene sin subir a la nube).
    final faltan = caja.faltan;
    final (texto, color) = switch (faltan) {
      // Desconectada, con la hora de la última vez que lo dijo (6-dic-2026): desde ahí pudo
      // seguir vendiendo sin la central.
      final f? when f.vacio => caja.conectada
          ? ('todo está en $esteEquipo', tema.bien)
          : ('desconectada · a las ${PalabrasDeLaSubida.horaDe(caja.ultimaVez)} estaba todo en $esteEquipo', tema.textoMedio),
      final f? => ('${caja.conectada ? '' : 'desconectada · '}faltan ${f.enPalabras} por pasar a $esteEquipo', tema.atencion),
      null when !caja.conectada => ('desconectada', tema.textoSuave),
      // Todavía no avisó cuánto tiene (o no pudo contar): no se dice "al día" (6-dic-2026).
      null when p == null => ('esperando su primer aviso', tema.textoSuave),
      null when p!.vacio => ('al día', tema.bien),
      null => ('${p!.enPalabras} por subir', tema.atencion),
    };
    return Padding(
      key: Key('central_barra_caja_${caja.equipo}'),
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(Icons.circle, size: 9, color: caja.conectada ? TemaBarra.of(context).bien : TemaBarra.of(context).textoSuave),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              caja.barra == null ? caja.nombre : '${caja.nombre} · ${caja.barra}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          // Puede ser largo ("faltan 2 ventas y 1 cambio por pasar a este celular"): en un
          // celular baja de renglón en vez de salirse.
          Flexible(
            child: Text(
              texto,
              key: Key('central_barra_caja_estado_${caja.equipo}'),
              textAlign: TextAlign.end,
              style: TextStyle(color: color, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mientras hay internet y algo de esta notebook está subiendo, cada cuánto se vuelve a
/// contar. **No es el ciclo de 10 s que la 6.3.3 sacó del sync**: aquel le pedía 16 tablas a
/// la nube; esto cuenta la cola de subida de esta PC, en su base, y solo mientras queda algo
/// por subir (igual que VENDER, `PuestaAlDiaBarra.cadaCuenta`).
const kRecuentoDeLaNotebook = Duration(seconds: 10);

/// Lo de esta notebook que espera subir (lo que anuló el jefe acá): "Todo subido" o cuánto.
/// Se cuenta al abrir, cuando esta notebook escribe algo, cuando cambia la conexión y cuando
/// baja o llega algo; y cada [kRecuentoDeLaNotebook] solo mientras está subiendo (lo que
/// sube no avisa: sin eso la línea se quedaba en "1 cambio subiendo").
/// **La llave de "las cajas le entregan todo a este equipo"** (10-dic-2026, "las tablets le
/// pasan todo al celu y el celu sube"). Prendida, cada tablet saca de su cola lo que esta
/// central ya tiene y lo sube esta central. Apagada, cada tablet guarda lo suyo hasta
/// subirlo ella, como en la 6.9.20: es la vuelta atrás si algo no anda.
class _RecibeTodo extends ConsumerWidget {
  final EstadoCentralBarra estado;
  final String esteEquipo;

  const _RecibeTodo(this.estado, {required this.esteEquipo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = TemaBarra.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Las tablets le entregan todo a $esteEquipo',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tema.texto),
                ),
                Text(
                  estado.recibeTodo
                      ? 'Cada tablet suelta lo que ya está acá, y lo sube $esteEquipo.'
                      : 'Apagado: cada tablet guarda lo suyo hasta subirlo ella.',
                  key: const Key('central_barra_recibe_todo_texto'),
                  style: TextStyle(fontSize: 12, color: tema.textoSuave),
                ),
              ],
            ),
          ),
          Switch(
            key: const Key('central_barra_recibe_todo'),
            value: estado.recibeTodo,
            onChanged: (v) => unawaited(ref.read(centralDeLaBarraProvider.notifier).ponerRecibeTodo(v)),
          ),
        ],
      ),
    );
  }
}

class _EstaNotebook extends ConsumerStatefulWidget {
  const _EstaNotebook();

  @override
  ConsumerState<_EstaNotebook> createState() => _EstaNotebookState();
}

class _EstaNotebookState extends ConsumerState<_EstaNotebook> {
  /// Null: todavía no se contó (6-dic-2026: antes arrancaba en "Todo subido").
  PendientesDeLaBarra? _pendientes;
  bool _noSePudo = false;
  AvanceDeLaSubida? _avance;
  bool _hay = true;
  Timer? _otra;
  StreamSubscription<AppConnectivity>? _red;
  late final ValueNotifier<int> _escrituras;

  @override
  void initState() {
    super.initState();
    final conexion = ref.read(connectivityServiceProvider);
    // "Con internet" es que la nube contesta (6-dic-2026), no "hay wifi".
    _hay = conexion.currentStatus == AppConnectivity.online;
    _red = conexion.stream.listen((estado) {
      if (!mounted) return;
      setState(() => _hay = estado == AppConnectivity.online);
      unawaited(_contar());
    });
    _escrituras = ref.read(avisoALaRedProvider).escrituras..addListener(_alEscribir);
    unawaited(_contar());
  }

  void _alEscribir() => unawaited(_contar());

  Future<void> _contar() async {
    try {
      final p = await ref.read(barraDeLaRedProvider).pendientesDeLaBarra();
      // La misma cuenta que VENDER (6-dic-2026): subido es solo lo que la nube confirmó.
      final avance = AvanceDeLaSubida.siguiente(
        _avance,
        quedan: p.total,
        confirmadas: SyncQueue.confirmadasDe('barra_'),
        conInternet: _hay,
        ahora: DateTime.now(),
      );
      if (mounted) {
        setState(() {
          _pendientes = p;
          _noSePudo = false;
          _avance = avance;
        });
      }
    } catch (e) {
      debugPrint('La notebook no pudo contar lo suyo sin subir: $e');
      if (mounted) setState(() => _noSePudo = true);
    }
    if (!mounted) return;
    // Solo mientras sube: sin internet o sin nada pendiente, el número no cambia solo.
    if (_hay && !(_pendientes?.vacio ?? true)) {
      _otra ??= Timer(kRecuentoDeLaNotebook, () {
        _otra = null;
        unawaited(_contar());
      });
    } else {
      _otra?.cancel();
      _otra = null;
    }
  }

  @override
  void dispose() {
    _otra?.cancel();
    _escrituras.removeListener(_alEscribir);
    unawaited(_red?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(operationalSyncRevisionProvider, (_, _) => unawaited(_contar()));
    final p = _pendientes;
    // En un celular (5-dic-2026), "Este celular".
    final quien = ref.watch(esteEquipoEsAndroidProvider) ? 'Este celular' : 'Esta notebook';
    // Las palabras de la subida, las mismas de VENDER (6-dic-2026).
    final palabras = PalabrasDeLaSubida.de(
      quedan: p?.total,
      avance: _avance,
      conInternet: _hay,
      ahora: DateTime.now(),
      noSePudo: _noSePudo,
      rechazadas: p?.rechazadasEnPalabras ?? '',
      motivo: p?.motivo,
    );
    final tema = TemaBarra.of(context);
    return Text(
      '$quien: ${palabras.texto}',
      key: const Key('central_barra_esta_notebook'),
      style: TextStyle(
        fontSize: 13,
        color: switch (palabras.tono) {
          TonoDeLaSubida.bien => tema.bien,
          TonoDeLaSubida.mal => tema.mal,
          TonoDeLaSubida.avanza => tema.atencion,
          TonoDeLaSubida.espera => tema.textoMedio,
        },
      ),
    );
  }
}

/// **Que Android no frene la central de noche** (5-dic-2026): si la app todavía tiene el
/// ahorro de batería, un botón abre el cartel de Android para sacárselo.
class _SinAhorroDeBateria extends StatefulWidget {
  const _SinAhorroDeBateria();

  @override
  State<_SinAhorroDeBateria> createState() => _SinAhorroDeBateriaState();
}

class _SinAhorroDeBateriaState extends State<_SinAhorroDeBateria> with WidgetsBindingObserver {
  bool? _sinAhorro;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_mirar());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Vuelve del cartel de Android: se mira de nuevo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_mirar());
  }

  Future<void> _mirar() async {
    final sin = await CentralEnElCelular.sinAhorroDeBateria();
    if (mounted && sin != _sinAhorro) setState(() => _sinAhorro = sin);
  }

  @override
  Widget build(BuildContext context) {
    if (_sinAhorro != false) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            'Android puede frenarla de noche.',
            style: TextStyle(fontSize: 13, color: TemaBarra.of(context).atencion),
          ),
          TextButton(
            key: const Key('central_barra_sin_ahorro'),
            onPressed: CentralEnElCelular.sacarAhorroDeBateria,
            child: const Text('SACAR EL AHORRO DE BATERÍA'),
          ),
        ],
      ),
    );
  }
}
