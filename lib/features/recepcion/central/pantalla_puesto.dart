import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../common/utils/cortes_pantalla.dart';
import '../../totem/widgets/segundos_de_la_llegada.dart';
import '../providers/acciones_puerta_provider.dart';
import '../providers/recepcion_provider.dart';
import '../chat/chat_provider.dart';
import '../chat/hoja_chat.dart' show BotonChat;
import '../providers/salon_de_la_puerta_provider.dart';
import '../services/plano_de_la_puerta.dart';
import '../services/puerta_del_evento.dart';
import '../widgets/panel_puerta.dart';
import 'cliente_central.dart';
import 'ocupacion_de_las_teles.dart';
import 'pedidos_de_la_puerta.dart' show kLasDosTeles, nombreDeLaTele;

/// El celular de la puerta: la misma lista de Recepción, que marca en la
/// notebook central por el wifi del router (`ClienteCentral`).
///
/// Se abre escaneando el QR de "Sumar un celular" en la PC, o escribiendo su
/// dirección en el navegador. No se instala nada ni se pone usuario: la
/// primera vez pide un nombre ("Juli"), y el código si no vino en el QR.
class PantallaPuesto extends StatefulWidget {
  const PantallaPuesto({super.key, required this.cliente});
  final ClienteCentral cliente;

  @override
  State<PantallaPuesto> createState() => _PantallaPuestoState();
}

const _fondo = Color(0xFF141418);
const _perla = Color(0xFFE2E2E2);
const _verde = Color(0xFF4ADE80);
const _ambar = Color(0xFFFBBF24);

TextStyle _letra({double size = 14, bool negrita = false, Color? color}) =>
    GoogleFonts.outfit(
      fontSize: size,
      fontWeight: negrita ? FontWeight.w700 : FontWeight.w400,
      color: color ?? _perla,
    );

TextStyle _titulo({double size = 16, Color? color}) => TextStyle(
      fontFamily: 'TotemCartelera',
      fontWeight: FontWeight.w700,
      fontSize: size,
      letterSpacing: 1.5,
      color: color ?? _perla,
    );

/// El botón de la escuela cuya tele se apagó (29-nov-2026).
const kSinTele = 'Sin tele';

/// Lo que dice debajo, con ese botón elegido.
const kSinTeleExplicado =
    'Tu tele se apagó: lo que marques se anota igual, pero ninguna tele lo saluda.';

class _PantallaPuestoState extends State<PantallaPuesto> {
  ClienteCentral get _c => widget.cliente;

  /// El cartel de "Ahora estás en la Tele 2" (29-nov-2026): un rato, o hasta tocarlo.
  var _llegada = false;
  Timer? _sacarLlegada;

  /// Cuánto queda a la vista el cartel de llegada a la Tele 2.
  static const duraLaLlegada = Duration(seconds: 20);

  /// Conectado de nuevo: ESCRIBIR EL CÓDIGO ya no hace falta (5-dic-2026).
  void _alCambiarElCliente() {
    if (_escribirCodigo && _c.estado == EstadoDelPuesto.conectado) _escribirCodigo = false;
  }

  @override
  void initState() {
    super.initState();
    _c.addListener(_alCambiarElCliente);
    if (_c.llegoDeLaTele1) {
      _llegada = true;
      _sacarLlegada = Timer(duraLaLlegada, () {
        if (mounted) setState(() => _llegada = false);
      });
    }
  }

  @override
  void dispose() {
    _c.removeListener(_alCambiarElCliente);
    _borrarAviso?.cancel();
    _sacarLlegada?.cancel();
    super.dispose();
  }

  /// El salto a la Tele 2 (29-nov-2026): sin la Tele 1, se espera a la Tele 2 sin
  /// escanear; si la Tele 2 tiene otro código, ahí sí.
  Widget _franjaDelSalto() {
    String dos(int n) => n.toString().padLeft(2, '0');
    final d = _c.cortadaDesde?.toLocal();
    final desde = d == null ? '' : ' desde las ${dos(d.hour)}:${dos(d.minute)}';
    return Container(
      key: const ValueKey('celular_salto'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF3A2E0B),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _c.tele2ConOtroCodigo
            ? 'La Tele 2 ya está, pero con otro código: escaneá su QR (SUMAR UN CELULAR).'
            : 'Sin la Tele 1$desde · esperando a la Tele 2. No hace falta escanear: '
                'cuando la pasen a principal, vuelve sola. Lo que marques se manda al volver.',
        style: _letra(size: 13, color: _ambar),
      ),
    );
  }

  Widget _cartelDeLlegada() => Material(
        key: const ValueKey('celular_llegada'),
        color: _verde.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _llegada = false),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              'Ahora estás en la Tele 2, con tu escuela. El chat empezó de nuevo: '
              'lo de antes estaba en la Tele 1.',
              style: _letra(size: 13, color: _verde),
            ),
          ),
        ),
      );

  /// Lo que se dice un rato arriba: que la respuesta a la pregunta no salió
  /// (los avisos de la central los muestra la lista, `PanelPuerta`).
  String? _aviso;
  Timer? _borrarAviso;

  /// ESCRIBIR EL CÓDIGO, con el código cambiado y la lista a la vista (5-dic-2026).
  var _escribirCodigo = false;

  void _decir(String texto) {
    if (!mounted) return;
    setState(() => _aviso = texto);
    _borrarAviso?.cancel();
    _borrarAviso = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _aviso = null);
    });
  }

  void _contestar(bool cambiar) {
    if (!_c.contestar(cambiar: cambiar)) {
      _decir('Sin conexión con la tele: contestá cuando vuelva.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fondo,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _c,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cabeza(),
              Expanded(child: _cuerpo()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cabeza() {
    final nombre = _c.nombre?.trim() ?? '';
    // Desvinculado (2-dic-2026): ya no es de ninguna tele, no se muestra nada de ellas.
    final conLista = _c.puerta != null &&
        _c.estado != EstadoDelPuesto.desvinculado &&
        _c.estado != EstadoDelPuesto.sacado &&
        !(_c.estado == EstadoDelPuesto.codigoMal && _escribirCodigo);
    // Acostada en una tablet o un celular (2-dic-2026): el nombre, la fiesta y la conexión
    // en un renglón, y TU TELE en otro; la lista se queda con el resto.
    final compacta = CortesPantalla.acostadaBaja(MediaQuery.sizeOf(context));
    return Padding(
      padding: compacta ? const EdgeInsets.fromLTRB(16, 6, 16, 2) : const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.door_front_door_outlined,
                  color: _perla, size: 20),
              const SizedBox(width: 8),
              if (compacta) ...[
                Text(
                  nombre.isEmpty || !conLista ? 'RECEPCIÓN' : 'RECEPCIÓN · ${nombre.toUpperCase()}',
                  style: _titulo(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _c.titulo?.toUpperCase() ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _titulo(size: 11, color: Colors.white54),
                  ),
                ),
                if (conLista) ...[const SizedBox(width: 8), _pastilla()],
              ] else
              Expanded(
                child: Text(
                  nombre.isEmpty || !conLista
                      ? 'RECEPCIÓN'
                      : 'RECEPCIÓN · ${nombre.toUpperCase()}',
                  overflow: TextOverflow.ellipsis,
                  style: _titulo(),
                ),
              ),
              // TU TELE (25-nov-2026): la escuela y el giro de la tele, sin PIN.
              if (conLista && _c.teles.isNotEmpty)
                IconButton(
                  key: const ValueKey('tu_tele_hoja'),
                  tooltip: 'Tu tele: la escuela y el giro',
                  onPressed: _abrirTuTele,
                  icon: const Icon(Icons.tv_rounded, color: _perla),
                ),
              // El chat de la puerta (6.5.0): con la lista, ya conectado una vez.
              if (conLista) BotonChat(chat: _c.chat),
              // Los segundos de la llegada en la tele, como el reloj de la PC:
              // solo en un masivo, y si la PC los manda.
              if (conLista && _c.puerta!.masivo && _c.tiempos != null)
                IconButton(
                  key: const ValueKey('reloj_del_celular'),
                  tooltip: BotonSegundosDeLaLlegada.ayuda,
                  onPressed: _abrirSegundos,
                  icon: const Icon(Icons.timer_outlined, color: _perla),
                ),
            ],
          ),
          if (_c.titulo != null && !compacta) ...[
            const SizedBox(height: 4),
            Text(
              _c.titulo!.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _titulo(size: 11, color: Colors.white54),
            ),
          ],
          if (conLista && !compacta) ...[
            const SizedBox(height: 8),
            _pastilla(),
          ],
          // El salto a la Tele 2 (29-nov-2026).
          if (conLista &&
              _c.estado != EstadoDelPuesto.conectado &&
              (_c.esperandoALaTele2 || _c.tele2ConOtroCodigo)) ...[
            const SizedBox(height: 8),
            _franjaDelSalto(),
          ],
          if (conLista && _llegada) ...[
            const SizedBox(height: 8),
            _cartelDeLlegada(),
          ],
          // El código de la central cambió (5-dic-2026): la lista sigue a la vista.
          if (conLista && _c.estado == EstadoDelPuesto.codigoMal) ...[
            const SizedBox(height: 8),
            _cartelDelCodigo(),
          ],
          // Otra tomó la tele (5-dic-2026): esta sigue conectada y viendo todo.
          if (conLista && _c.teleQuePerdio != null) ...[
            const SizedBox(height: 8),
            _cartelDeLaTelePerdida(_c.teleQuePerdio!),
          ],
          // La central es una tele (24-nov-2026): cada recepcionista elige su
          // tele, y lo que marca se saluda en esa.
          if (conLista && _c.teles.isNotEmpty) ...[
            SizedBox(height: compacta ? 2 : 8),
            _tuTele(enUnRenglon: compacta),
          ],
          if (_aviso != null) ...[
            const SizedBox(height: 8),
            Container(
              key: const ValueKey('celular_aviso'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _ambar,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_aviso!, style: _letra(size: 14, negrita: true, color: Colors.black)),
            ),
          ],
          // "La Tele 1 cambió a ESCUELA B · MANTENER · CAMBIAR".
          if (conLista && _c.pregunta != null) ...[
            const SizedBox(height: 8),
            _pregunta(_c.pregunta!),
          ],
        ],
      ),
    );
  }

  /// La otra tele cambió de escuela y esta tenía la misma: vale la primera
  /// respuesta de sus celulares; sin respuesta, se mantiene.
  Widget _pregunta(PreguntaDeLaTele p) => Container(
        key: const ValueKey('pregunta_de_la_tele'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        decoration: BoxDecoration(
          color: _ambar.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _ambar),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(p.texto, style: _letra(size: 15, negrita: true)),
            const SizedBox(height: 2),
            Text(
              '¿Tu tele (${nombreDeLaTele(_c.teleQueManeja)}) también? Si nadie contesta, se mantiene.',
              style: _letra(size: 12, color: Colors.white60),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('pregunta_mantener'),
                    onPressed: () => _contestar(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _perla,
                      side: const BorderSide(color: Colors.white38),
                    ),
                    child: Text('MANTENER', style: _letra(size: 13, negrita: true)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('pregunta_cambiar'),
                    onPressed: () => _contestar(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _ambar,
                      foregroundColor: Colors.black,
                    ),
                    child: Text('CAMBIAR',
                        style: _letra(size: 13, negrita: true, color: Colors.black)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

  /// TU TELE (25-nov-2026): CAMBIAR LA ESCUELA y GIRAR la tele de este
  /// celular, sin PIN (la tele está con la cuenta del jefe).
  Future<void> _abrirTuTele() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF16161A),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        builder: (hoja) => SafeArea(
          child: ListenableBuilder(
            listenable: _c,
            builder: (hoja, _) => _HojaTuTele(
              cliente: _c,
              confirmar: (n, e) => _confirmarEscuela(hoja, n, e),
              desvincular: () => _desvincular(hoja),
            ),
          ),
        ),
      );

  /// "¿Pasar la Tele 1 a ESCUELA B?" Sin PIN, pero se confirma.
  Future<void> _confirmarEscuela(BuildContext hoja, int tele, EscuelaDelCelular e) async {
    final actual = _c.teles.where((t) => t.numero == tele).firstOrNull?.evento;
    final otraConLaMisma = _c.teles.any((t) => t.numero != tele && t.conectada && t.evento == actual);
    final ok = await showDialog<bool>(
      context: hoja,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF16161A),
        title: Text('¿Pasar la ${nombreDeLaTele(tele)} a ${e.titulo}?',
            style: _letra(size: 17, negrita: true)),
        content: Text(
          'Sus celulares pasan solos.'
          '${otraConLaMisma ? ' La otra tele tiene esta misma escuela: a sus celulares se les '
              'pregunta si la cambian también.' : ''}',
          style: _letra(size: 14, color: Colors.white70),
        ),
        actions: [
          TextButton(
            key: const ValueKey('escuela_volver'),
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('VOLVER'),
          ),
          FilledButton(
            key: const ValueKey('escuela_cambiar'),
            onPressed: () => Navigator.of(d).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _ambar, foregroundColor: Colors.black),
            child: const Text('CAMBIAR'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _c.cambiarEscuela(tele, e.id);
    if (hoja.mounted) Navigator.of(hoja).pop();
  }

  /// **DESVINCULARME** (2-dic-2026): se pregunta, y la tele queda libre. Con algo sin mandar
  /// no se hace: se dice por qué.
  Future<void> _desvincular(BuildContext hoja) async {
    final n = _c.teleQueManeja;
    final ok = await showDialog<bool>(
      context: hoja,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF16161A),
        title: Text('¿Desvincularte de la ${nombreDeLaTele(n)}?', style: _letra(size: 17, negrita: true)),
        content: Text(
          'La tele queda libre: el próximo que escanee su QR la toma. Para volver, escaneá el '
          'QR de nuevo.',
          style: _letra(size: 14, color: Colors.white70),
        ),
        actions: [
          TextButton(
            key: const ValueKey('desvincular_no'),
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('NO'),
          ),
          FilledButton(
            key: const ValueKey('desvincular_si'),
            onPressed: () => Navigator.of(d).pop(true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('SÍ, DESVINCULARME'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final problema = await _c.desvincularme();
    if (problema != null) {
      if (!hoja.mounted) return;
      await showDialog<void>(
        context: hoja,
        builder: (d) => AlertDialog(
          backgroundColor: const Color(0xFF16161A),
          content: Text(problema, style: _letra(size: 15)),
          actions: [
            TextButton(onPressed: () => Navigator.of(d).pop(), child: const Text('ENTENDIDO')),
          ],
        ),
      );
      return;
    }
    if (hoja.mounted) Navigator.of(hoja).pop();
  }

  /// "Tu tele: Tele 1 · Tele 2 · Las dos". [enUnRenglon] (acostada y baja, 2-dic-2026): el
  /// rótulo, las teles y "Ocupás la Tele 1…" en una sola fila.
  Widget _tuTele({bool enUnRenglon = false}) {
    final elegida = _c.tele;
    Widget opcion(int n) {
      final tele = _c.teles.where((t) => t.numero == n).firstOrNull;
      // "Las dos" va solo con la misma escuela en las dos teles (25-nov-2026).
      // Su tele se apagó y otra tomó la lista (29-nov-2026): "Sin tele", no apagada.
      final sinTele = tele?.sinTele ?? false;
      final apagada = !sinTele &&
          ((n != kLasDosTeles && n != 1 && !(tele?.conectada ?? false)) ||
              (n == kLasDosTeles && !_c.lasDosSePuede));
      final on = elegida == n;
      // La tiene otro celular (2-dic-2026): tocarla es tomarla.
      final deOtro = n == kLasDosTeles || on ? null : _c.ocupadaDe(n);
      final laTieneOtro = deOtro != null && deOtro.celular != _c.celular;
      return Padding(
        padding: const EdgeInsets.only(right: 6, bottom: 4),
        child: ChoiceChip(
          key: ValueKey('tu_tele_$n'),
          label: Text(
            sinTele
                ? kSinTele
                : apagada
                ? (n == kLasDosTeles
                    ? 'Las dos (otra escuela)'
                    : '${nombreDeLaTele(n)} (apagada)')
                : laTieneOtro
                ? '${nombreDeLaTele(n)} (la tiene ${deOtro.nombre})'
                : nombreDeLaTele(n),
            style: _letra(
              size: 13,
              negrita: on,
              color: on ? Colors.black : (apagada ? Colors.white38 : _perla),
            ),
          ),
          selected: on,
          showCheckmark: false,
          selectedColor: _ambar,
          backgroundColor: Colors.white.withValues(alpha: 0.06),
          side: BorderSide(color: on ? _ambar : Colors.white24),
          onSelected: (_) => _c.elegirTele(n),
        ),
      );
    }

    final rotulo = Text(
      elegida == null ? 'ELEGÍ TU TELE: AHÍ SE SALUDA LO QUE MARCÁS' : 'TU TELE · AHÍ SE SALUDA LO QUE MARCÁS',
      style: _titulo(size: 11, color: elegida == null ? _ambar : Colors.white54),
    );
    if (enUnRenglon) {
      final ocupo = [
        for (final t in _c.teles)
          if (_c.laOcupo(t.numero)) textoDeLaQueOcupo(t.numero, t.ocupada!),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                rotulo,
                const SizedBox(width: 10),
                for (final t in _c.teles) opcion(t.numero),
                opcion(kLasDosTeles),
                for (final o in ocupo) ...[
                  const SizedBox(width: 6),
                  Text(o, style: _letra(size: 12, color: _verde)),
                ],
              ],
            ),
          ),
          if (_c.teles.any((t) => t.numero == elegida && t.sinTele))
            Text(kSinTeleExplicado, key: const ValueKey('tu_tele_sin_tele'), style: _letra(size: 12, color: _ambar)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        rotulo,
        const SizedBox(height: 4),
        Wrap(children: [
          for (final t in _c.teles) opcion(t.numero),
          opcion(kLasDosTeles),
        ]),
        if (_c.teles.any((t) => t.numero == elegida && t.sinTele))
          Text(
            kSinTeleExplicado,
            key: const ValueKey('tu_tele_sin_tele'),
            style: _letra(size: 12, color: _ambar),
          ),
        // La que ocupa este celular (2-dic-2026): "Ocupás la Tele 1 desde las 21:40".
        for (final t in _c.teles)
          if (_c.laOcupo(t.numero))
            Text(
              textoDeLaQueOcupo(t.numero, t.ocupada!),
              key: ValueKey('tu_tele_ocupas_${t.numero}'),
              style: _letra(size: 12, color: _verde),
            ),
      ],
    );
  }

  /// "LA LLEGADA · ESTA NOCHE" en el celular: cambia la tele en el momento, por
  /// la central. Sin conexión no se puede: un cambio de segundos que llega tarde
  /// ya no sirve.
  Future<void> _abrirSegundos() => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: const Color(0xFF16161A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: _ambar.withValues(alpha: 0.35)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
              child: ListenableBuilder(
                listenable: _c,
                builder: (context, _) {
                  final tiempos = _c.tiempos;
                  final conectado = _c.estado == EstadoDelPuesto.conectado;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('LA LLEGADA · ESTA NOCHE',
                          style: _titulo(size: 14, color: _ambar)),
                      const SizedBox(height: 4),
                      Text(
                        conectado
                            ? 'Cuánto queda en la tele cada familia que entra. '
                                'Cambia en el momento.'
                            : 'Sin conexión con la PC: los segundos se cambian '
                                'cuando vuelva.',
                        style: _letra(
                          size: 12,
                          color: conectado ? Colors.white54 : _ambar,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (tiempos != null)
                        SegundosDeLaLlegada(
                          tiempos: tiempos,
                          onCambio: conectado ? (t) => _c.ponerTiempos(t) : null,
                        ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('LISTO'),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );

  /// Si está conectado a la PC y, si no, cuántos le faltan mandar.
  Widget _pastilla() {
    final pendientes = _c.pendientes.length;
    // "la PC" o "la Tele 1" (la tele es el tótem, 24-nov-2026).
    final central = _c.central;
    final (texto, color) = switch (_c.estado) {
      EstadoDelPuesto.conectado when _c.seMandaron > 0 => (
          _c.seMandaron == 1
              ? 'Conectado · se mandó 1'
              : 'Conectado · se mandaron ${_c.seMandaron}',
          _verde,
        ),
      EstadoDelPuesto.conectado => ('Conectado a $central', _verde),
      _ => (
          pendientes == 0
              ? 'Sin conexión con $central'
              : 'Sin conexión con $central · $pendientes por mandar',
          _ambar,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _c.estado == EstadoDelPuesto.conectado
                ? Icons.circle
                : Icons.wifi_off_rounded,
            size: 10,
            color: color,
          ),
          const SizedBox(width: 6),
          Flexible(child: Text(texto, style: _letra(size: 12, color: color))),
        ],
      ),
    );
  }

  Widget _cuerpo() {
    final puerta = _c.puerta;
    final eventoId = _c.eventoId;
    switch (_c.estado) {
      case EstadoDelPuesto.cargando:
        return const Center(child: CircularProgressIndicator(color: _perla));
      case EstadoDelPuesto.faltanDatos:
        return _Datos(cliente: _c);
      case EstadoDelPuesto.codigoMal when puerta == null || eventoId == null || _escribirCodigo:
        return _Datos(cliente: _c, codigoMal: true);
      case EstadoDelPuesto.frenado:
        return _mensaje(
          'Demasiados códigos equivocados.',
          'Esperá un minuto: vuelve a probar solo.',
        );
      case EstadoDelPuesto.otraPestana:
        // Con algo sin mandar en esta pestaña, se dice (revisión del 2-dic): si se cierra sin
        // USAR ESTA, eso no llega a la tele.
        final sinMandar = _c.pendientes.length;
        return _mensaje(
          'Este celular se abrió en otra pestaña.',
          sinMandar == 0
              ? 'Seguí en esa, o tocá abajo para usar esta.'
              : sinMandar == 1
                  ? 'En esta quedó 1 cosa sin mandar: tocá USAR ESTA para mandarla.'
                  : 'En esta quedaron $sinMandar cosas sin mandar: tocá USAR ESTA para mandarlas.',
          boton: ('USAR ESTA', _c.usarEsta),
        );
      case EstadoDelPuesto.desvinculado:
        return _mensaje(
          'Te desvinculaste de la tele.',
          'La tele quedó libre. Para volver, escaneá el QR de una tele.',
        );
      case EstadoDelPuesto.sacado:
        // Sacado desde la tele (5-dic-2026): no vuelve solo.
        final sinMandar = _c.pendientes.length;
        return KeyedSubtree(
          key: const ValueKey('celular_sacado'),
          child: _mensaje(
            'Te sacaron desde la tele.',
            'Para volver, escaneá el QR de la tele o de Recepción. '
                '${sinMandar == 0 ? '' : sinMandar == 1 ? 'Queda 1 cosa sin mandar: se manda cuando vuelvas.' : 'Quedan $sinMandar cosas sin mandar: se mandan cuando vuelvas.'}',
          ),
        );
      case EstadoDelPuesto.conectando:
      case EstadoDelPuesto.conectado:
      case EstadoDelPuesto.sinConexion:
      case EstadoDelPuesto.codigoMal:
        // Otro celular tomó su tele, o la tele la liberó: **la lista sigue a la vista**
        // (5-dic-2026, pedido del usuario: que no la excluyan); el cartel va arriba.
        if (puerta == null || eventoId == null) {
          // La central puede ser la notebook o la Tele 1 (24-nov-2026).
          return _mensaje(
            'Buscando la central…',
            'El celular tiene que estar en el wifi del router, el mismo de la '
                'PC o la tele.',
            cargando: true,
          );
        }
        return ProviderScope(
          overrides: [
            clienteCentralProvider.overrideWithValue(_c),
            puertaDelEventoProvider.overrideWith(
              (ref, _) => ref.watch(puertaDelCelularProvider),
            ),
            accionesPuertaProvider.overrideWith(
              (ref) => AccionesDelCelular(ref.watch(clienteCentralProvider)),
            ),
            // VER EN EL PLANO (6.5.0): el salón que manda la central.
            salonDeLaPuertaProvider.overrideWith(
              (ref, _) => ref.watch(salonDelCelularProvider),
            ),
            // El chat (6.5.0): el de este celular, por el wifi.
            chatDeLaPuertaProvider.overrideWith(
              (ref) => ref.watch(clienteCentralProvider).chat,
            ),
          ],
          child: Theme(
            data: ThemeData(brightness: Brightness.dark, useMaterial3: true),
            child: PanelPuerta(
              eventoId: eventoId,
              onActualizar: _c.reconectar,
            ),
          ),
        );
    }
  }

  /// Un cartel chico arriba de la lista (5-dic-2026): título, una línea y el botón al costado,
  /// así en un celular la lista sigue teniendo lugar.
  Widget _cartelChico({
    required Key key,
    required Color color,
    required String titulo,
    required String texto,
    required Key claveBoton,
    required String boton,
    required VoidCallback alTocar,
  }) =>
      Container(
        key: key,
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: _letra(size: 14, negrita: true)),
                  Text(texto, style: _letra(size: 12, color: Colors.white70)),
                ],
              ),
            ),
            TextButton(
              key: claveBoton,
              onPressed: alTocar,
              child: Text(boton, style: _letra(size: 13, negrita: true, color: color)),
            ),
          ],
        ),
      );

  /// Cambió el código de la central (5-dic-2026): se sigue marcando acá, y se manda al
  /// volver a escanear o al escribir el código.
  Widget _cartelDelCodigo() {
    final faltan = _c.pendientes.length;
    return _cartelChico(
      key: const ValueKey('celular_codigo_cambio'),
      color: Colors.redAccent,
      titulo: 'Cambió el código de la central.',
      texto: 'Escaneá el QR de la tele. Seguís marcando acá'
          '${faltan == 0 ? '.' : faltan == 1 ? ' (1 espera).' : ' ($faltan esperan).'}',
      claveBoton: const ValueKey('celular_escribir_codigo'),
      boton: 'ESCRIBIR',
      alTocar: () => setState(() => _escribirCodigo = true),
    );
  }

  /// Otro celular tomó la tele de este, o la tele la liberó (2-dic-2026). **Desde el 5-dic no
  /// tapa la lista**: sigue conectada y viendo todo; lo que marca no sale en la tele, y para
  /// mostrárselo a una familia está VER EN EL PLANO.
  Widget _cartelDeLaTelePerdida(int perdio) {
    final por = _c.quienLaTomo;
    return _cartelChico(
      key: const ValueKey('celular_desvinculado'),
      color: _ambar,
      titulo: por == null
          ? 'La ${nombreDeLaTele(perdio)} te desvinculó.'
          : '$por tomó la ${nombreDeLaTele(perdio)} desde otro celular.',
      texto: 'Seguís conectada y viendo todo. Lo tuyo no sale en la tele: VER EN EL PLANO.',
      claveBoton: const ValueKey('celular_volver_a_tomar'),
      // Con "Las dos", volver a tomar toma las dos (revisión del 2-dic): lo dice.
      boton: _c.tele == kLasDosTeles ? 'RETOMAR LAS DOS' : 'RETOMAR',
      alTocar: _c.volverATomar,
    );
  }

  Widget _mensaje(
    String titulo,
    String texto, {
    bool cargando = false,
    (String, VoidCallback)? boton,
  }) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (cargando) ...[
                const CircularProgressIndicator(color: _perla),
                const SizedBox(height: 20),
              ],
              Text(titulo,
                  textAlign: TextAlign.center,
                  style: _letra(size: 17, negrita: true)),
              const SizedBox(height: 8),
              Text(texto,
                  textAlign: TextAlign.center,
                  style: _letra(size: 14, color: Colors.white60)),
              if (boton != null) ...[
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: boton.$2,
                  style: FilledButton.styleFrom(
                    backgroundColor: _perla,
                    foregroundColor: Colors.black,
                    minimumSize: const Size(160, 48),
                  ),
                  child: Text(boton.$1,
                      style: _letra(
                          size: 13, negrita: true, color: Colors.black)),
                ),
              ],
            ],
          ),
        ),
      );
}

/// La primera vez: el nombre y, si no vino en el QR, el código de la PC.
class _Datos extends StatefulWidget {
  const _Datos({required this.cliente, this.codigoMal = false});
  final ClienteCentral cliente;
  final bool codigoMal;

  @override
  State<_Datos> createState() => _DatosState();
}

class _DatosState extends State<_Datos> {
  late final _nombre = TextEditingController(text: widget.cliente.nombre);
  final _codigo = TextEditingController();
  String? _error;

  bool get _pideCodigo =>
      widget.codigoMal ||
      !RegExp(r'^\d{4}$').hasMatch(widget.cliente.codigo ?? '');

  @override
  void dispose() {
    _nombre.dispose();
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _empezar() async {
    final nombre = _nombre.text.trim();
    final codigo = _codigo.text.trim();
    if (nombre.isEmpty) {
      setState(() => _error = 'Escribí tu nombre.');
      return;
    }
    if (_pideCodigo && !RegExp(r'^\d{4}$').hasMatch(codigo)) {
      setState(() => _error = 'El código son las cuatro cifras que muestra la PC.');
      return;
    }
    setState(() => _error = null);
    await widget.cliente.ponerDatos(
      nombre: nombre,
      codigo: _pideCodigo ? codigo : null,
    );
  }

  InputDecoration _campo(String pista) => InputDecoration(
        hintText: pista,
        hintStyle: _letra(size: 15, color: Colors.white38),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.04),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white24),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _perla, width: 1.5),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.codigoMal) ...[
                Text(
                  'El código no es el de la PC.',
                  textAlign: TextAlign.center,
                  style: _letra(size: 17, negrita: true, color: _ambar),
                ),
                const SizedBox(height: 6),
                Text(
                  'Volvé a escanear el QR, o escribí el que muestra ahora la PC '
                  'en "Sumar un celular".',
                  textAlign: TextAlign.center,
                  style: _letra(size: 13, color: Colors.white60),
                ),
                const SizedBox(height: 20),
              ] else ...[
                Text('¿Cómo te llamás?',
                    textAlign: TextAlign.center,
                    style: _letra(size: 18, negrita: true)),
                const SizedBox(height: 6),
                Text(
                  'Así se sabe quién ingresó a cada uno.',
                  textAlign: TextAlign.center,
                  style: _letra(size: 13, color: Colors.white60),
                ),
                const SizedBox(height: 18),
              ],
              TextField(
                controller: _nombre,
                autofocus: !widget.codigoMal,
                textCapitalization: TextCapitalization.words,
                textInputAction:
                    _pideCodigo ? TextInputAction.next : TextInputAction.go,
                style: _letra(size: 16),
                decoration: _campo('Tu nombre'),
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _pideCodigo ? null : _empezar(),
              ),
              if (_pideCodigo) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _codigo,
                  autofocus: widget.codigoMal,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  textInputAction: TextInputAction.go,
                  style: _letra(size: 20, negrita: true),
                  decoration: _campo('Código de la PC (4 cifras)'),
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _empezar(),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(_error!,
                    style: _letra(size: 13, color: Colors.redAccent)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _empezar,
                style: FilledButton.styleFrom(
                  backgroundColor: _verde,
                  foregroundColor: Colors.black,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'EMPEZAR',
                  style: _letra(size: 14, negrita: true, color: Colors.black),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La hoja TU TELE: la escuela de la tele de este celular y su giro.
class _HojaTuTele extends StatefulWidget {
  const _HojaTuTele({required this.cliente, required this.confirmar, required this.desvincular});
  final ClienteCentral cliente;
  final Future<void> Function(int tele, EscuelaDelCelular escuela) confirmar;

  /// DESVINCULARME (2-dic-2026).
  final Future<void> Function() desvincular;

  @override
  State<_HojaTuTele> createState() => _HojaTuTeleState();
}

class _HojaTuTeleState extends State<_HojaTuTele> {
  var _eligiendo = false;
  String? _giro;

  ClienteCentral get _c => widget.cliente;

  @override
  Widget build(BuildContext context) {
    final n = _c.teleQueManeja;
    final tele = _c.teles.where((t) => t.numero == n).firstOrNull;
    final conectado = _c.estado == EstadoDelPuesto.conectado;
    final apagada = tele != null && !tele.conectada;
    Widget giro(String como, String texto) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: OutlinedButton(
              key: ValueKey('girar_$como'),
              onPressed: !conectado || apagada
                  ? null
                  : () {
                      if (_c.girarTele(n, como)) setState(() => _giro = texto);
                    },
              style: OutlinedButton.styleFrom(
                foregroundColor: _perla,
                side: const BorderSide(color: Colors.white38),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: Text(texto, textAlign: TextAlign.center, style: _letra(size: 13, negrita: true)),
            ),
          ),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('TU TELE · ${nombreDeLaTele(n).toUpperCase()}', style: _titulo(size: 15, color: _ambar)),
          const SizedBox(height: 4),
          Text(
            apagada
                ? 'La ${nombreDeLaTele(n)} no está conectada.'
                : 'Muestra: ${tele?.titulo ?? _c.titulo ?? '—'}',
            style: _letra(size: 14, color: apagada ? _ambar : Colors.white70),
          ),
          if (!conectado) ...[
            const SizedBox(height: 6),
            Text('Sin conexión con la tele: se cambia cuando vuelva.',
                style: _letra(size: 12, color: _ambar)),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('cambiar_la_escuela'),
            onPressed: !conectado || apagada ? null : () => setState(() => _eligiendo = !_eligiendo),
            icon: const Icon(Icons.swap_horiz_rounded),
            label: Text('CAMBIAR LA ESCUELA', style: _letra(size: 14, negrita: true)),
            style: OutlinedButton.styleFrom(
              foregroundColor: _perla,
              side: const BorderSide(color: _ambar),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          if (_eligiendo) ...[
            const SizedBox(height: 6),
            for (final e in _c.escuelas)
              ListTile(
                key: ValueKey('escuela_${e.id}'),
                dense: true,
                leading: Icon(
                  e.id == tele?.evento ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: e.id == tele?.evento ? _verde : Colors.white38,
                ),
                title: Text(e.titulo, style: _letra(size: 14)),
                onTap: e.id == tele?.evento ? null : () => widget.confirmar(n, e),
              ),
          ],
          const SizedBox(height: 16),
          Text('GIRAR', style: _titulo(size: 12, color: Colors.white54)),
          const SizedBox(height: 6),
          Row(children: [
            giro('horizontal', 'Horizontal'),
            giro('vertical', 'Vertical'),
            giro('dar_vuelta', 'Dar vuelta'),
          ]),
          if (_giro != null) ...[
            const SizedBox(height: 6),
            Text('Pedido: $_giro. Mirá la tele.', style: _letra(size: 12, color: _verde)),
          ],
          const SizedBox(height: 12),
          Text(
            'Sin PIN: la tele está con la cuenta del jefe. Lo que cambies se avisa '
            'en los celulares de esa tele.',
            style: _letra(size: 12, color: Colors.white38),
          ),
          // Quién ocupa cada tele y DESVINCULARME (2-dic-2026).
          const SizedBox(height: 16),
          Text('LAS TELES', style: _titulo(size: 12, color: Colors.white54)),
          const SizedBox(height: 4),
          for (final t in _c.teles)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                _c.laOcupo(t.numero)
                    ? textoDeLaQueOcupo(t.numero, t.ocupada!)
                    : textoDeLaTele(t.numero, t.ocupada),
                key: ValueKey('hoja_ocupada_${t.numero}'),
                style: _letra(
                  size: 13,
                  color: _c.laOcupo(t.numero)
                      ? _verde
                      : t.ocupada == null
                      ? Colors.white54
                      : Colors.white70,
                ),
              ),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const ValueKey('desvincularme'),
            onPressed: widget.desvincular,
            icon: const Icon(Icons.link_off_rounded),
            label: Text('DESVINCULARME DE ESTA TELE', style: _letra(size: 14, negrita: true)),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(color: Colors.redAccent),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// El cliente del celular, para el panel de adentro.
final clienteCentralProvider = Provider<ClienteCentral>(
  (ref) => throw UnimplementedError('Solo en el celular de la puerta'),
);

/// La lista del celular, que cambia cada vez que el cliente avisa.
final puertaDelCelularProvider = Provider<AsyncValue<PuertaDelEvento>>((ref) {
  final cliente = ref.watch(clienteCentralProvider);
  void cambio() => ref.invalidateSelf();
  cliente.addListener(cambio);
  ref.onDispose(() => cliente.removeListener(cambio));
  final puerta = cliente.puerta;
  return puerta == null
      ? const AsyncValue.loading()
      : AsyncValue.data(puerta);
});

/// El salón del celular, que cambia cada vez que el cliente avisa.
final salonDelCelularProvider = Provider<SalonParaLaPuerta?>((ref) {
  final cliente = ref.watch(clienteCentralProvider);
  void cambio() => ref.invalidateSelf();
  cliente.addListener(cambio);
  ref.onDispose(() => cliente.removeListener(cambio));
  return cliente.salon;
});
