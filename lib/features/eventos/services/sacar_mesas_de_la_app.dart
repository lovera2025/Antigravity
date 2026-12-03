import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/instalacion_id.dart';
import '../../../core/services/sync_engine.dart';
import '../../../core/utils/ar_time.dart';
import '../../../core/utils/uuid_utils.dart';
import '../../../models/contrato_alumno.dart';
import '../../../models/devolucion.dart';
import '../../../models/evento.dart';
import '../../../models/movimiento_mesas.dart';
import '../../barra/cuentas/pesos.dart';
import '../../caja_sesiones/models/modo_jefe_caja.dart';
import '../../caja_sesiones/repositories/sesiones_caja_repository.dart';
import '../../common/utils/subir_ya.dart';
import '../../entradas/cuentas/lugares_de_la_familia.dart'
    show compradasPorFamilia, sueltasPorFamilia;
import '../../entradas/providers/entradas_providers.dart'
    show entradasDeLaFiestaProvider;
import '../../plano/repositories/planos_evento_repository.dart'
    show leerPlanoDeLaFiestaProvider;
import '../../recepcion/services/puerta_al_dia.dart';
import '../pdf/comprobante_devolucion_pdf.dart';
import '../repositories/contratos_repository.dart';
import '../repositories/devoluciones_repository.dart';
import '../repositories/lugares_vistos_repository.dart';
import 'edicion_de_alumno.dart' show datosEdicionAlumno;
import 'lugares_al_sorteo.dart';
import 'sacar_mesas.dart';

/// Lo que SACAR necesita de afuera (la base, la nube, el plano). Las pruebas lo
/// reemplazan.
abstract class PuertosDeSacar {
  Future<ContratoAlumno?> ficha(String contratoId);
  Future<List<Map<String, dynamic>>> pagos(String contratoId);
  Future<List<Devolucion>> devoluciones(String contratoId);

  /// Las mesas fijadas para esta familia en el plano de su fiesta.
  Future<Set<int>> fijadas(String eventoId, String contratoId);

  /// Las entradas de sus lugares adicionales que ya compró (en ventas que
  /// cuentan).
  Future<int> entradasCompradasAparte(String eventoId, String contratoId);

  /// Cuántas mesas cambió la otra PC sin que hayan bajado. Null: sin internet.
  Future<int?> mesasDeOtraPcSinBajar(String eventoId);

  /// Baja lo último de la nube: las fichas, los pagos y lo del salón.
  Future<bool> bajarLoUltimo();

  Future<String?> guardar({
    required SacarDelContrato cambio,
    required String eventoId,
    required Map<String, dynamic>? datosDeLaFicha,
    required String medio,
    required String motivo,
    required String? quien,
    required MovimientoMesas? movimiento,
    required DateTime ahora,
    required Map<String, DateTime> horaPorCaja,
  });

  /// Lo de después, con lo guardado: la cuenta rehecha desde los pagos, las
  /// mesas adicionales al día, lo que se le bajó anotado, la puerta y la
  /// subida. Devuelve lo que hay que decir si algo de esto falló.
  Future<String?> despues({
    required SacarDelContrato cambio,
    required String eventoId,
    required DateTime ahora,
  });

  /// "la caja del 10/11 (Maxi)".
  Future<String> nombreDeLaCaja(String? sesionCajaId);

  /// Si una caja sigue abierta y si es de esta PC. Null: no está en esta PC.
  Future<({DateTime? cerradaAt, bool deEstaPc})?> estadoDeLaCaja(
    String sesionCajaId,
  );
}

/// SACAR, SACAR Y DEVOLVER y SACAR SILLAS de "Mesas y sillas del contrato"
/// (6.9.13): **lo único que guarda**. La cuenta es `SacarMesas`; esto lee lo
/// que hace falta, mira la nube, vuelve a hacer la cuenta y guarda todo junto
/// por `ContratosRepository.sacarDelContrato`.
///
/// **Solo en modo jefe y con internet**: antes de guardar se baja lo último de
/// la otra PC (las fichas, los pagos, lo del salón) y se vuelve a hacer la
/// cuenta. Si ya no da lo mismo que se mostró, no guarda.
class SacarMesasDeLaApp {
  SacarMesasDeLaApp(this._p, {DateTime Function()? reloj})
      : _reloj = reloj ?? DateTime.now;

  final PuertosDeSacar _p;
  final DateTime Function() _reloj;

  static const sinInternet =
      'Para sacar hace falta internet: antes hay que mirar en la nube que la '
      'otra PC no haya cobrado ni cambiado esta ficha recién. Probá de nuevo '
      'cuando vuelva.';
  static const cambioEnLaOtraPc =
      'La ficha cambió en la otra PC: mirala de nuevo.';
  static const soloEnModoJefe = 'Solo en modo jefe.';

  /// Lo que la sección necesita para mostrar sus filas.
  Future<ContextoDelContrato> leer(ContratoAlumno ficha) async {
    final eventoId = ficha.eventoId;
    List<Map<String, dynamic>>? pagos;
    try {
      pagos = await _p.pagos(ficha.id);
    } catch (e) {
      debugPrint('⚠️ Sacar: no se pudieron leer los pagos ($e)');
    }
    final devueltas = await _p.devoluciones(ficha.id);
    return ContextoDelContrato(
      ficha: ficha,
      pagos: pagos,
      yaDevuelto: DevolucionesRepository.yaDevueltoPorCobro(devueltas),
      renglonesDeDevolucion: {
        for (final d in devueltas)
          if (d.renglonId != null) d.renglonId!,
      },
      fijadas: await _p.fijadas(eventoId, ficha.id),
      entradasCompradasAparte:
          await _p.entradasCompradasAparte(eventoId, ficha.id),
    );
  }

  /// La ficha como está ahora (para volver a abrirla con lo nuevo).
  Future<ContratoAlumno?> fichaDe(String contratoId) => _p.ficha(contratoId);

  /// El nombre de cada caja de sus cobros ("la caja del 10/11 (Maxi)"), para
  /// que el cartel diga de dónde sale cada pedazo.
  Future<Map<String?, String>> nombresDeLasCajas(ContextoDelContrato c) async {
    final ids = <String?>{
      for (final p in c.pagos ?? const <Map<String, dynamic>>[])
        (p['sesion_caja_id']?.toString().trim().isEmpty ?? true)
            ? null
            : p['sesion_caja_id'].toString().trim(),
    };
    return {for (final id in ids) id: await _p.nombreDeLaCaja(id)};
  }

  /// Hace [mostrado] si, con todo recién bajado, [calcular] da lo mismo.
  Future<ResultadoDeSacar> hacer({
    required bool esJefe,
    required String contratoId,
    required SacarDelContrato mostrado,
    required SacarDelContrato Function(ContextoDelContrato c) calcular,
    required String medio,
    required String motivo,
    required String? quien,
    required String fiesta,
  }) async {
    if (!esJefe) return const ResultadoDeSacar.noSePudo(soloEnModoJefe);
    final antes = mostrado.antes;
    if (!mostrado.sePuede || antes == null) {
      return ResultadoDeSacar.noSePudo(mostrado.problema ?? 'No se puede.');
    }
    if (mostrado.hayQueDevolver && motivo.trim().length < 8) {
      return const ResultadoDeSacar.noSePudo(
        'Escribí el motivo, con 8 letras o más.',
      );
    }
    final eventoId = antes.eventoId;
    final distintos = await _p.mesasDeOtraPcSinBajar(eventoId);
    if (distintos == null) return const ResultadoDeSacar.noSePudo(sinInternet);
    if (distintos > 0) {
      return const ResultadoDeSacar.noSePudo(
        'La otra PC cambió mesas de esta fiesta y todavía no bajaron: esperá '
        'un momento y probá de nuevo.',
      );
    }
    if (!await _p.bajarLoUltimo()) {
      return const ResultadoDeSacar.noSePudo(sinInternet);
    }
    final fresca = await _p.ficha(contratoId);
    if (fresca == null) {
      return const ResultadoDeSacar.noSePudo('Esa ficha ya no está.');
    }
    final cambio = calcular(await leer(fresca));
    if (!cambio.sePuede) return ResultadoDeSacar.noSePudo(cambio.problema!);
    if (!cambio.esElMismoQue(mostrado)) {
      return const ResultadoDeSacar.noSePudo(cambioEnLaOtraPc);
    }

    final ahora = _reloj().toUtc();
    // De qué caja sale cada pedazo. **De la caja abierta de otra PC no se
    // devuelve**: esa plata está en un cajón de otro equipo, que tiene que
    // cerrar primero. De una caja ya cerrada, el renglón va después de su
    // cierre aunque el reloj de esta PC estuviera atrasado: así la caja queda
    // siempre como cerró.
    final horaPorCaja = <String, DateTime>{};
    for (final sid in {
      for (final p in cambio.pedazos)
        if (p.sesionCajaId != null) p.sesionCajaId!,
    }) {
      final estado = await _p.estadoDeLaCaja(sid);
      final cerrada = estado?.cerradaAt;
      if (estado != null && cerrada == null && !estado.deEstaPc) {
        return ResultadoDeSacar.noSePudo(
          'Parte de esa plata está en ${await _p.nombreDeLaCaja(sid)}, que '
          'sigue abierta en otra PC. Que la cierren primero, y después se '
          'devuelve.',
        );
      }
      if (cerrada != null) {
        final despues = cerrada.toUtc().add(const Duration(seconds: 1));
        horaPorCaja[sid] = despues.isAfter(ahora) ? despues : ahora;
      }
    }
    final mesa = cambio.mesaQueSale;
    final movimiento = mesa == null
        ? null
        : MovimientoMesas(
            id: UuidUtils.generate(),
            eventoId: eventoId,
            tipo: TipoMovimientoMesas.mover,
            antes: {fresca.id: (fresca.numeroMesa ?? '').trim()},
            despues: {
              fresca.id: (cambio.numeroMesaNuevo ?? '').trim().isEmpty
                  ? null
                  : cambio.numeroMesaNuevo,
            },
            motivo: cambio.que == QueSeSaca.numeroDeMas
                ? motivoNumeroDeMas
                : cambio.hayQueDevolver
                    ? motivoMesaDevuelta
                    : motivoMesaSacada,
            hechoPor: quien,
            createdAt: ahora,
          );
    final datos = cambio.que == QueSeSaca.numeroDeMas
        ? null
        : datosEdicionAlumno(
            antes: fresca,
            editado: cambio.editado!,
            numeroMesaEscrito: fresca.numeroMesa ?? '',
          );
    final acto = await _p.guardar(
      cambio: cambio,
      eventoId: eventoId,
      datosDeLaFicha: datos,
      medio: medio,
      motivo: motivo.trim(),
      quien: quien,
      movimiento: movimiento,
      ahora: ahora,
      horaPorCaja: horaPorCaja,
    );
    String? fallo;
    try {
      fallo = await _p.despues(cambio: cambio, eventoId: eventoId, ahora: ahora);
    } catch (e) {
      debugPrint('⚠️ Sacar: lo de después falló ($e)');
      fallo = 'Quedó guardado, pero la cuenta no se terminó de rehacer: '
          'tocá Actualizar.';
    }
    final comprobante = acto == null
        ? null
        : await comprobanteDe(acto, contratoId: fresca.id, fiesta: fiesta);
    return ResultadoDeSacar._(
      acto: acto,
      texto: _textoHecho(cambio, medio),
      fallo: fallo,
      comprobante: comprobante,
    );
  }

  /// El motivo del renglón del HISTORIAL del plano: lo ve cualquiera, así que
  /// no dice plata.
  static const motivoMesaSacada = 'Mesa sacada del contrato';
  static const motivoMesaDevuelta =
      'Mesa sacada del contrato: se devolvió lo pagado';
  static const motivoNumeroDeMas = 'Número de más: no estaba en su contrato';

  static String _textoHecho(SacarDelContrato c, String medio) {
    final saco = 'Se sacó ${c.queSeSaca}';
    if (!c.hayQueDevolver) return '$saco.';
    final cajas = {for (final p in c.pedazos) p.sesionCajaId}.length;
    return '$saco y se devolvieron ${pesos(c.devolver)} '
        '(${medio.toLowerCase()})'
        '${cajas > 1 ? ', cada pedazo de la caja donde entró' : ''}.';
  }

  /// Los datos del COMPROBANTE DE DEVOLUCIÓN de un acto: al terminar, o
  /// REIMPRIMIR del Estado de cuenta ([copia]).
  Future<DatosDeLaDevolucion?> comprobanteDe(
    String acto, {
    required String contratoId,
    required String fiesta,
    bool copia = false,
  }) async {
    final filas = [
      for (final d in await _p.devoluciones(contratoId))
        if (d.acto == acto) d,
    ];
    if (filas.isEmpty) return null;
    final ficha = await _p.ficha(contratoId);
    final pagos = {
      for (final p in await _p.pagos(contratoId)) p['id']?.toString(): p,
    };
    final primera = filas.first;
    final cantidad = primera.cantidad;
    final queSeSaco = primera.esDeMesa
        ? (primera.mesa == null
            ? 'una mesa adicional'
            : 'la mesa adicional ${primera.mesa}')
        : (cantidad == 1 ? '1 silla extra' : '$cantidad sillas extra');
    return DatosDeLaDevolucion(
      familia: ficha?.nombreAlumno.replaceFirst('[BAJA]', '').trim() ?? '',
      division: ficha?.cursoDivision,
      fiesta: fiesta,
      queSeSaco: queSeSaco,
      pedazos: [
        for (final d in filas)
          PedazoDelComprobante(
            caja: await _p.nombreDeLaCaja(d.sesionCajaId),
            cobro: _textoDelCobro(pagos[d.pagoId], d.fechaCobro),
            monto: d.monto,
          ),
      ],
      medio: primera.medioPago ?? 'Efectivo',
      motivo: primera.motivo ?? '',
      hechoPor: primera.hechoPor,
      cuando: ArTime.formatFechaHora(primera.createdAt),
      copia: copia,
    );
  }

  static String _textoDelCobro(Map<String, dynamic>? pago, String? fecha) {
    final f = DateTime.tryParse(fecha ?? pago?['fecha_pago']?.toString() ?? '');
    final dia = f == null ? '' : ArTime.formatFechaCorta(f).substring(0, 5);
    final concepto = pago?['concepto']?.toString().trim() ?? '';
    return [
      if (dia.isNotEmpty) 'cobro del $dia',
      if (concepto.isNotEmpty) concepto,
    ].join(' · ');
  }
}

/// "ESCUELA 25 DE MAYO · fiesta 13/12/2026", para el comprobante.
String fiestaParaElComprobante(Evento evento, {String? institucion}) {
  final f = evento.fechaEvento;
  final dia = '${f.day.toString().padLeft(2, '0')}/'
      '${f.month.toString().padLeft(2, '0')}/${f.year}';
  final nombre =
      (evento.cliente?.nombreCompleto ?? institucion ?? evento.tipo).trim();
  return '$nombre · fiesta $dia';
}

/// Lo que pasó con un SACAR.
class ResultadoDeSacar {
  /// El SACAR Y DEVOLVER guardado. Null: no se devolvió nada (o no se hizo).
  final String? acto;
  final String? problema;

  /// Lo que se dice, en verde.
  final String texto;

  /// Lo de después que falló (lo guardado queda).
  final String? fallo;
  final DatosDeLaDevolucion? comprobante;

  const ResultadoDeSacar._({
    required this.acto,
    required this.texto,
    this.fallo,
    this.comprobante,
  }) : problema = null;

  const ResultadoDeSacar.noSePudo(String this.problema)
      : acto = null,
        texto = '',
        fallo = null,
        comprobante = null;

  bool get hecho => problema == null;
}

class _PuertosDeLaApp implements PuertosDeSacar {
  _PuertosDeLaApp(this._ref);

  final Ref _ref;

  ContratosRepository get _contratos => _ref.read(contratosRepositoryProvider);

  @override
  Future<ContratoAlumno?> ficha(String contratoId) =>
      _contratos.getContratoById(contratoId);

  @override
  Future<List<Map<String, dynamic>>> pagos(String contratoId) async => [
        for (final p in await _contratos.getPagosForContratoIds([contratoId]))
          Map<String, dynamic>.from(p),
      ];

  @override
  Future<List<Devolucion>> devoluciones(String contratoId) =>
      DevolucionesRepository().delContrato(contratoId);

  @override
  Future<Set<int>> fijadas(String eventoId, String contratoId) async {
    final plano = await _ref.read(leerPlanoDeLaFiestaProvider)(eventoId);
    return {...?plano?.config.fijadasPorAlumno[contratoId]};
  }

  @override
  Future<int> entradasCompradasAparte(String eventoId, String contratoId) async {
    final entradas = _ref.read(entradasDeLaFiestaProvider);
    final ventas = await entradas.ventas(eventoId);
    final anulaciones = await entradas.anulaciones(eventoId);
    return (compradasPorFamilia(ventas, anulaciones)[contratoId] ?? 0) +
        (sueltasPorFamilia(ventas, anulaciones)[contratoId] ?? 0);
  }

  @override
  Future<int?> mesasDeOtraPcSinBajar(String eventoId) =>
      _contratos.mesasDeOtraPcSinBajar(eventoId);

  @override
  Future<bool> bajarLoUltimo() => _ref.read(syncEngineProvider).bajarParaSacar();

  @override
  Future<String?> guardar({
    required SacarDelContrato cambio,
    required String eventoId,
    required Map<String, dynamic>? datosDeLaFicha,
    required String medio,
    required String motivo,
    required String? quien,
    required MovimientoMesas? movimiento,
    required DateTime ahora,
    required Map<String, DateTime> horaPorCaja,
  }) =>
      _contratos.sacarDelContrato(
        cambio: cambio,
        eventoId: eventoId,
        datosDeLaFicha: datosDeLaFicha,
        medio: medio,
        motivo: motivo,
        hechoPor: quien,
        movimiento: movimiento,
        ahora: ahora,
        horaPorCaja: horaPorCaja,
      );

  @override
  Future<String?> despues({
    required SacarDelContrato cambio,
    required String eventoId,
    required DateTime ahora,
  }) async {
    final antes = cambio.antes!;
    final contratos = _contratos;
    await contratos.recalcularProgresoContrato(antes.id);
    await contratos.reconciliarMesasEstadoContrato(antes.id);
    final queda = await contratos.getContratoById(antes.id);
    if (queda != null) {
      final visto = LugaresAlSorteo.vistoSiBajo(
        antes: antes,
        despues: queda,
        ahora: ahora,
      );
      if (visto != null) {
        await _ref.read(lugaresVistosRepositoryProvider).anotar(visto);
      }
    }
    String? fallo;
    if (cambio.mesaQueSale != null) {
      final puerta = await _ref
          .read(puertaAlDiaProvider)
          .trasLosAlumnos(eventoId, [antes.id]);
      if (puerta.fallo) fallo = '${puerta.renglon}.';
    }
    final subio = await subirYa(
      _ref.read(syncEngineProvider),
      tabla: 'contratos_alumnos',
      registroId: antes.id,
      desde: ahora.subtract(const Duration(seconds: 5)),
    );
    if (!subio) {
      fallo = [
        ?fallo,
        'Quedó en esta PC; sube cuando vuelva la conexión.',
      ].join(' ');
    }
    return fallo;
  }

  @override
  Future<({DateTime? cerradaAt, bool deEstaPc})?> estadoDeLaCaja(
    String sesionCajaId,
  ) async {
    final s =
        await _ref.read(sesionesCajaRepositoryProvider).getById(sesionCajaId);
    if (s == null) return null;
    final esta = await InstalacionId.inicializar();
    return (cerradaAt: s.cerradaAt, deEstaPc: s.deviceId == esta);
  }

  @override
  Future<String> nombreDeLaCaja(String? sesionCajaId) async {
    if (sesionCajaId == null) return 'un cobro sin caja';
    final s = await _ref.read(sesionesCajaRepositoryProvider).getById(sesionCajaId);
    if (s == null) return 'la caja de aquel cobro';
    final dia = ArTime.formatFechaCorta(s.abiertaAt).substring(0, 5);
    final quien = esOperadorModoJefeId(s.operadorId)
        ? kOperadorModoJefeNombre.toLowerCase()
        : (s.operadorNombre ?? 'operario');
    return 'la caja del $dia ($quien)';
  }
}

/// El que guarda SACAR. **Lo usan solo la sección "Mesas y sillas del
/// contrato" y este archivo** (`test/solo_modo_jefe_test.dart`).
final sacarMesasProvider = Provider<SacarMesasDeLaApp>(
  (ref) => SacarMesasDeLaApp(_PuertosDeLaApp(ref)),
);
