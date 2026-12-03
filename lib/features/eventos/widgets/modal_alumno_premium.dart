import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../models/evento.dart';
import '../../../models/contrato_alumno.dart';
import '../../common/utils/currency_extensions.dart';
import '../../common/utils/currency_input_formatter.dart';
import '../../common/utils/solo_jefe.dart';
import '../../../models/mesa_extra_item.dart';
import '../repositories/contratos_repository.dart';
import '../repositories/lugares_vistos_repository.dart';
import '../services/edicion_de_alumno.dart';
import '../services/sacar_mesas.dart';
import '../services/sacar_mesas_de_la_app.dart' show fiestaParaElComprobante;
import 'mesas_y_sillas_del_contrato.dart';
import '../services/mesas_extra_utils.dart';
import '../services/salon_mesas.dart';
import '../../../core/utils/uuid_utils.dart';
import '../../mi_empresa/providers/finanzas_provider.dart';
import '../../caja_sesiones/providers/app_role_provider.dart';
import '../../caja_sesiones/services/caja_auto_sync_service.dart';
import '../../plano/services/mesa_nueva_sola.dart';
import '../../plano/services/mesa_nueva_sola_de_la_app.dart';
import '../../recepcion/services/puerta_al_dia.dart';

export '../services/edicion_de_alumno.dart'
    show camposMoraDelAlumno, datosEdicionAlumno, edicionCambiaLaPuerta;

/// El número de mesa que se toma al guardar un alumno, según quién guarda.
///
/// Cambiar una mesa cambia el salón, y eso lo hace solo el jefe (ver
/// `solo_jefe.dart`). Sin modo jefe el casillero ya llega apagado; esta es la
/// segunda llave: se toma el número que el alumno ya tenía ([antes]; nada en
/// un alta), así [datosEdicionAlumno] no lo manda aunque en el casillero haya
/// quedado escrita otra cosa.
String numeroMesaParaGuardar({
  required bool esJefe,
  required String? antes,
  required String escrito,
}) =>
    esJefe ? escrito : (antes ?? '');

/// Los acompañantes que se toman al guardar un alumno, según quién guarda.
///
/// Los carga solo el jefe (a mano acá, o de a muchos con el Excel del
/// delegado). Sin modo jefe quedan los que el alumno ya tenía ([antes]; ninguno
/// en un alta), aunque en la ficha haya quedado otra cosa.
List<String> acompanantesParaGuardar({
  required bool esJefe,
  required List<String>? antes,
  required List<String> escritos,
}) =>
    esJefe ? escritos : (antes ?? const []);

/// La música que se toma al guardar un alumno, según quién guarda. Igual que
/// [acompanantesParaGuardar].
String musicaParaGuardar({
  required bool esJefe,
  required String? antes,
  required String escrita,
}) =>
    esJefe ? escrita : (antes ?? '');

/// Si en la oficina se pueden sumar sillas extra al contrato (6.4.0).
///
/// Desde que la fiesta tiene mesas sorteadas, una silla más se pide solo la
/// noche de la fiesta: la cobra la barra y la anota la puerta (`SillaPuerta`).
/// Lo decidió el jefe el 5-nov, y el usuario el 6-nov eligió trabarlo **por
/// fiesta ya sorteada** (no por fecha) y que el jefe lo pueda saltear **en modo
/// jefe** para un caso puntual. Bajar sigue permitido, y lo ya cargado no se
/// toca.
bool puedeSumarSillasAlContrato({
  required bool fiestaSorteada,
  required bool esJefe,
}) =>
    !fiestaSorteada || esJefe;

/// La segunda llave, al guardar: si se quedó escrita alguna silla de más sin
/// poder sumarla ([puedeSumarSillasAlContrato]), no se guarda.
bool sillasExtraTrabadas({
  required bool fiestaSorteada,
  required bool esJefe,
  required int antes,
  required int escritas,
}) =>
    !puedeSumarSillasAlContrato(fiestaSorteada: fiestaSorteada, esJefe: esJefe) &&
    escritas > antes;

/// Por qué no se pueden sumar sillas al contrato, debajo del contador.
const kSillasSoloEnLaFiesta =
    'Desde el sorteo, las sillas extra se piden la noche de la fiesta: se '
    'cobran en la barra y las anota la puerta. Acá, solo en modo jefe.';

/// El casillero del número de mesa de Editar alumno.
///
/// Sin modo jefe se ve y no se escribe, con el motivo debajo: la mesa de una
/// familia se cambia desde el plano, con su motivo y su renglón en el
/// Historial, y eso lo hace el jefe.
class CasilleroNumeroMesa extends StatelessWidget {
  final TextEditingController controller;
  final bool esJefe;
  final InputDecoration decoration;

  const CasilleroNumeroMesa({
    super.key,
    required this.controller,
    required this.esJefe,
    required this.decoration,
  });

  @override
  Widget build(BuildContext context) => CasilleroSoloJefe(
        key: const Key('numero_mesa'),
        controller: controller,
        esJefe: esJefe,
        decoration: decoration,
      );
}

/// Un casillero de Editar alumno que escribe solo el jefe: el número de mesa
/// y la música elegida.
///
/// Sin modo jefe es de solo lectura y no apagado —lo escrito se tiene que
/// seguir leyendo bien, que es lo que el operario viene a mirar—, con el
/// motivo debajo y un candado.
class CasilleroSoloJefe extends StatelessWidget {
  final TextEditingController controller;
  final bool esJefe;
  final InputDecoration decoration;

  const CasilleroSoloJefe({
    super.key,
    required this.controller,
    required this.esJefe,
    required this.decoration,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        readOnly: !esJefe,
        decoration: esJefe
            ? decoration
            : decoration.copyWith(
                helperText: kSoloEnModoJefe,
                suffixIcon: const Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: Colors.grey,
                ),
              ),
      );
}

class ModalAlumnoPremium extends ConsumerStatefulWidget {
  final Evento evento;
  final ContratoAlumno? alumno;

  /// Precios de mesa y silla extra más comunes del evento, para avisar si se
  /// carga uno distinto. Solo avisa; null = no avisar.
  final PreciosHabituales? precios;

  /// Si la fiesta ya tiene mesas sorteadas: desde ahí las sillas extra se piden
  /// la noche de la fiesta ([puedeSumarSillasAlContrato]).
  final bool fiestaSorteada;

  /// Las sillas que se le sumaron la noche de la fiesta, en la puerta,
  /// vigentes. No cambian la cuenta.
  final int sumadasEnLaPuerta;

  const ModalAlumnoPremium({
    super.key,
    required this.evento,
    this.alumno,
    this.precios,
    this.fiestaSorteada = false,
    this.sumadasEnLaPuerta = 0,
  });

  @override
  ConsumerState<ModalAlumnoPremium> createState() => _ModalAlumnoPremiumState();
}

class _ModalAlumnoPremiumState extends ConsumerState<ModalAlumnoPremium> {
  final _formKey = GlobalKey<FormState>();

  // "Mesas y sillas del contrato" (6.9.13): a dónde mandan los − cuando lo que
  // bajan tiene número o pagos, y los pagos que leyó la sección.
  final _claveDeLaSeccion = GlobalKey();
  bool _resaltarSeccion = false;
  List<Map<String, dynamic>>? _pagosDeLaFicha;

  // Controladores principales
  late final TextEditingController _nombreCtrl;
  late final TextEditingController _telefonoCtrl;
  late final TextEditingController _cursoDivisionCtrl;
  late final TextEditingController _musicaElegidaCtrl;
  late final TextEditingController _numeroMesaCtrl;

  // Acompañantes
  final TextEditingController _acompNombreCtrl = TextEditingController();
  List<String> _acompanantes = [];

  // Cotización Base
  late final TextEditingController _montoCtrl;
  late final TextEditingController _cuotasCtrl;

  // Mesa Extra
  int _mesasExtraCant = 0;
  late final TextEditingController _mesaPrecioCtrl;
  late final TextEditingController _mesaCuotasCtrl;

  // Sillas Extras
  int _sillasExtraCant = 0;
  late final TextEditingController _sillasPrecioUnitCtrl;
  late final TextEditingController _sillasCuotasCtrl;

  bool _isSubmitting = false;

  bool get isEdit => widget.alumno != null;

  @override
  void initState() {
    super.initState();
    final al = widget.alumno;

    _nombreCtrl = TextEditingController(text: al?.nombreAlumno ?? '');
    _telefonoCtrl = TextEditingController(text: al?.telefono ?? '');
    _cursoDivisionCtrl = TextEditingController(text: al?.cursoDivision ?? '');
    _musicaElegidaCtrl = TextEditingController(text: al?.musicaElegida ?? '');
    _numeroMesaCtrl = TextEditingController(text: al?.numeroMesa ?? '');

    if (al != null) {
      _acompanantes = List.from(al.nombresAcompanantes);
      final double montoBaseUI =
          al.montoTotalPactado - al.mesaExtraPrecio - al.sillasExtraPrecioTotal;
      _montoCtrl = TextEditingController(text: montoBaseUI.toFormattedNumber());
      _cuotasCtrl = TextEditingController(text: al.totalCuotas.toString());

      _mesasExtraCant = al.mesaExtraPrecio > 0
          ? (al.mesaExtraCantidad > 0 ? al.mesaExtraCantidad : 1)
          : 0;
      final unitMesa = _mesasExtraCant > 0 ? al.precioUnitarioMesaExtra : 0.0;
      _mesaPrecioCtrl = TextEditingController(
        text: _mesasExtraCant > 0 ? unitMesa.toFormattedNumber() : '',
      );
      _mesaCuotasCtrl = TextEditingController(
        text: al.mesaExtraCuotas.toString(),
      );

      _sillasExtraCant = al.sillasExtraCantidad;
      final double sillasUnitInicial = al.sillasExtraCantidad > 0
          ? al.sillasExtraPrecioTotal / al.sillasExtraCantidad
          : 0.0;
      _sillasPrecioUnitCtrl = TextEditingController(
        text: sillasUnitInicial > 0
            ? sillasUnitInicial.toFormattedNumber()
            : '',
      );
      _sillasCuotasCtrl = TextEditingController(
        text: al.sillasExtraCuotas.toString(),
      );
    } else {
      _montoCtrl = TextEditingController();
      _cuotasCtrl = TextEditingController(text: '9');
      _mesaPrecioCtrl = TextEditingController();
      _mesaCuotasCtrl = TextEditingController(text: '1');
      _sillasPrecioUnitCtrl = TextEditingController();
      _sillasCuotasCtrl = TextEditingController(text: '1');
      _cargarUltimoMontoBase();
    }

    _montoCtrl.addListener(_updateTotals);
    _mesaPrecioCtrl.addListener(_updateTotals);
    _mesaCuotasCtrl.addListener(_updateTotals);
    _sillasPrecioUnitCtrl.addListener(_updateTotals);
  }

  List<MesaExtraItem> get _previewMesas {
    if (_mesasExtraCant < 1) return [];
    final unit = CurrencyInputFormatter.parse(_mesaPrecioCtrl.text);
    if (unit <= 0) return [];
    final cuotas = int.tryParse(_mesaCuotasCtrl.text) ?? 1;
    if (isEdit && widget.alumno != null) {
      final prev = MesasExtraUtils.estadoDesdeContrato(widget.alumno!);
      return MesasExtraUtils.construirParaGuardar(
        cantidadNueva: _mesasExtraCant,
        precioUnitario: unit,
        cuotasPlan: cuotas,
        estadoAnterior: prev,
      );
    }
    return List.generate(
      _mesasExtraCant,
      (i) => MesaExtraItem(n: i + 1, precio: unit),
    );
  }

  Future<void> _cargarUltimoMontoBase() async {
    final prefs = await SharedPreferences.getInstance();
    final double? ultimoMonto = prefs.getDouble(
      'ultimo_monto_${widget.evento.id}',
    );
    if (ultimoMonto != null && mounted) {
      setState(() {
        _montoCtrl.text = ultimoMonto.toFormattedNumber();
      });
    }
  }

  void _updateTotals() {
    setState(() {});
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _telefonoCtrl.dispose();
    _cursoDivisionCtrl.dispose();
    _musicaElegidaCtrl.dispose();
    _numeroMesaCtrl.dispose();
    _acompNombreCtrl.dispose();
    _montoCtrl.dispose();
    _cuotasCtrl.dispose();
    _mesaPrecioCtrl.dispose();
    _mesaCuotasCtrl.dispose();
    _sillasPrecioUnitCtrl.dispose();
    _sillasCuotasCtrl.dispose();
    super.dispose();
  }

  double get _montoBase {
    return CurrencyInputFormatter.parse(_montoCtrl.text);
  }

  double get _montoMesa {
    final unit = CurrencyInputFormatter.parse(_mesaPrecioCtrl.text);
    return unit * _mesasExtraCant;
  }

  double get _montoSillas {
    final unit = CurrencyInputFormatter.parse(_sillasPrecioUnitCtrl.text);
    return unit * _sillasExtraCant;
  }

  double get _totalGeneral {
    return _montoBase + _montoMesa + _montoSillas;
  }

  /// Mesas del alumno con lo que está cargado ahora: la base más las extra.
  int get _mesasTotales => 1 + _mesasExtraCant;

  /// Cada mesa admite hasta 2 sillas extra.
  int get _maxSillas => SalonMesas.maxSillasExtraPara(_mesasTotales);

  /// Desde el sorteo, sumar sillas extra al contrato solo en modo jefe.
  bool get _puedeSumarSillas => puedeSumarSillasAlContrato(
        fiestaSorteada: widget.fiestaSorteada,
        esJefe: ref.watch(esRolJefeProvider),
      );

  /// Personas y lugares con lo cargado ahora. Las sillas sin precio no cuentan,
  /// igual que en su estado de cuenta.
  OcupacionAsientos get _ocupacion => OcupacionAsientos(
        personas: 1 + _acompanantes.length,
        mesas: _mesasTotales,
        sillasExtra: CurrencyInputFormatter.parse(_sillasPrecioUnitCtrl.text) > 0
            ? _sillasExtraCant
            : 0,
      );

  /// Línea de aviso bajo un precio unitario: distinto al habitual del evento,
  /// o cantidad cargada sin precio. null = nada que avisar.
  String? _avisoPrecio({
    required int cantidad,
    required double unitario,
    required double? habitual,
    required String que,
  }) {
    if (cantidad <= 0) return null;
    if (unitario <= 0.01) {
      return '$que sin precio: no van a figurar en su cuenta';
    }
    if (habitual != null && (unitario - habitual).abs() > 0.5) {
      return 'En este evento lo habitual es ${habitual.toCurrency()} c/u';
    }
    return null;
  }

  Widget _lineaAviso(String texto) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 16,
              color: Colors.amber.shade800,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                texto,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.amber.shade800,
                ),
              ),
            ),
          ],
        ),
      );

  /// Para el comprobante de una devolución: "ESCUELA 25 DE MAYO · fiesta
  /// 13/12/2026".
  String get _textoDeLaFiesta => fiestaParaElComprobante(
        widget.evento,
        institucion: widget.alumno?.institucion,
      );

  /// El − de Mesa Extra o de Sillas bajó algo con número o con pagos: eso se
  /// saca con SACAR, en "Mesas y sillas del contrato" (6.9.13). Lo dice y
  /// lleva a la sección.
  void _mandarALaSeccion(String que) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$que: sacala con SACAR, en "Mesas y sillas del contrato".',
        ),
        backgroundColor: Colors.orangeAccent,
      ),
    );
    setState(() => _resaltarSeccion = true);
    final c = _claveDeLaSeccion.currentContext;
    if (c != null) {
      Scrollable.ensureVisible(
        c,
        duration: const Duration(milliseconds: 300),
        alignment: 0.2,
      );
    }
  }

  /// Institución del colegio: viene del cliente del evento masivo (sin campo redundante en el formulario).
  String? _institucionParaPersistir() {
    final n = widget.evento.cliente?.nombreCompleto.trim();
    if (n != null && n.isNotEmpty) return n;
    final prev = widget.alumno?.institucion?.trim();
    if (prev != null && prev.isNotEmpty) return prev;
    return null;
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final double montoBaseEfectivo = _montoBase;
    final int planCuotasEfectivo = int.tryParse(_cuotasCtrl.text) ?? 9;
    final double totalGeneralEfectivo =
        montoBaseEfectivo + _montoMesa + _montoSillas;

    if (montoBaseEfectivo <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El monto base es requerido'),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      return;
    }

    if (sillasExtraTrabadas(
      fiestaSorteada: widget.fiestaSorteada,
      esJefe: ref.read(esRolJefeProvider),
      antes: widget.alumno?.sillasExtraCantidad ?? 0,
      escritas: _sillasExtraCant,
    )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(kSillasSoloEnLaFiesta),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      return;
    }

    if (_sillasExtraCant > _maxSillas) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Con $_mesasTotales mesa(s) entran hasta $_maxSillas sillas extra '
            '(2 por mesa). Bajá las sillas o sumá una mesa extra.',
          ),
          backgroundColor: Colors.orangeAccent,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final autoSyncCheckpoint = DateTime.now().toUtc();

    try {
      final repo = ref.read(contratosRepositoryProvider);
      // La mesa la cambia solo el jefe: sin modo jefe queda la que tenía.
      final numeroMesa = numeroMesaParaGuardar(
        esJefe: ref.read(esRolJefeProvider),
        antes: widget.alumno?.numeroMesa,
        escrito: _numeroMesaCtrl.text,
      );
      // Los acompañantes y la música, también: sin modo jefe quedan los que
      // tenía.
      final acompanantes = acompanantesParaGuardar(
        esJefe: ref.read(esRolJefeProvider),
        antes: widget.alumno?.nombresAcompanantes,
        escritos: _acompanantes,
      );
      final musica = musicaParaGuardar(
        esJefe: ref.read(esRolJefeProvider),
        antes: widget.alumno?.musicaElegida,
        escrita: _musicaElegidaCtrl.text,
      ).trim();

      final nombre = _nombreCtrl.text.trim();
      final mesaCuotas = int.tryParse(_mesaCuotasCtrl.text) ?? 1;

      final sillasCuotasParsed = int.tryParse(_sillasCuotasCtrl.text) ?? 1;
      final sillasExtraCuotas = sillasCuotasParsed < 1 ? 1 : sillasCuotasParsed;

      final totalSillasParse = double.parse(_montoSillas.toStringAsFixed(2));
      final mesaCuotasSafe = mesaCuotas < 1 ? 1 : mesaCuotas;
      final precioUnitMesa = CurrencyInputFormatter.parse(_mesaPrecioCtrl.text);
      final cantMesas = _mesasExtraCant;

      if (isEdit && cantMesas > 0) {
        final prev = MesasExtraUtils.estadoDesdeContrato(widget.alumno!);
        if (!MesasExtraUtils.puedeReducirCantidad(prev, cantMesas)) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No podés quitar mesas que ya tienen pagos registrados.',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          setState(() => _isSubmitting = false);
          return;
        }
      }

      List<MesaExtraItem> mesasEstado = [];
      if (cantMesas > 0 && precioUnitMesa > 0) {
        if (isEdit) {
          mesasEstado = MesasExtraUtils.construirParaGuardar(
            cantidadNueva: cantMesas,
            precioUnitario: precioUnitMesa,
            cuotasPlan: mesaCuotasSafe,
            estadoAnterior: MesasExtraUtils.estadoDesdeContrato(widget.alumno!),
            pagadoTotalFallback: widget.alumno!.mesaExtraPagado,
          );
        } else {
          mesasEstado = List.generate(
            cantMesas,
            (i) => MesaExtraItem(n: i + 1, precio: precioUnitMesa),
          );
        }
      }

      // Con el sorteo ya hecho, a la familia que agrega una mesa el programa se
      // la da sola, al fondo (6.5.1). Se decide acá, con el antes y el después.
      var agregoUnaMesa = false;
      if (isEdit) {
        // Modo Edición
        final al = widget.alumno!;
        final diffMontoPactado = totalGeneralEfectivo - al.montoTotalPactado;
        final nuevoSaldoDeudor = al.saldoDeudor + diffMontoPactado;

        if (nuevoSaldoDeudor < 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El nuevo total es inferior a lo que el alumno ya pagó. No se puede reducir tanto.',
              ),
              backgroundColor: Colors.redAccent,
            ),
          );
          setState(() => _isSubmitting = false);
          return;
        }

        final alumnoEditado = al.copyWith(
          nombreAlumno: nombre,
          telefono: _telefonoCtrl.text.trim(),
          institucion: _institucionParaPersistir(),
          cursoDivision: _cursoDivisionCtrl.text.trim(),
          musicaElegida: musica,
          numeroMesa: numeroMesa.trim(),
          nombresAcompanantes: acompanantes,
          cantidadAcompanantes: acompanantes.length,
          montoTotalPactado: totalGeneralEfectivo,
          saldoDeudor: nuevoSaldoDeudor,
          totalCuotas: planCuotasEfectivo,
          mesaExtraPrecio: _montoMesa,
          mesaExtraCuotas: mesaCuotasSafe,
          mesaExtraCantidad: cantMesas,
          mesasExtraEstadoRaw: mesasEstado.map((e) => e.toJson()).toList(),
          sillasExtraCantidad: _sillasExtraCant,
          sillasExtraPrecioTotal: totalSillasParse,
          sillasExtraCuotas: sillasExtraCuotas,
        );

        // La ficha, la cuenta rehecha y las mesas adicionales al día: el
        // mismo camino por el que el PLANO baja una adicional que se anuló.
        await guardarEdicionDeAlumno(
          repo,
          antes: al,
          editado: alumnoEditado,
          numeroMesaEscrito: numeroMesa,
          vistos: ref.read(lugaresVistosRepositoryProvider),
        );
        // Con la fiesta sorteada, Recepción y el tótem lo siguen: su nombre,

        // su mesa y sus acompañantes son lo que dice la puerta.
        if (edicionCambiaLaPuerta(
          antes: al,
          editado: alumnoEditado,
          numeroMesaEscrito: numeroMesa,
        )) {
          await ref
              .read(puertaAlDiaProvider)
              .trasLosAlumnos(widget.evento.id, [al.id]);
        }
        agregoUnaMesa = MesaNuevaSola.agregoUnaMesa(
          antes: al,
          despues: alumnoEditado,
        );
      } else {
        // Modo Creación
        final nuevoContrato = ContratoAlumno(
          id: UuidUtils.generate(),
          eventoId: widget.evento.id,
          nombreAlumno: nombre,
          cantidadAcompanantes: acompanantes.length,
          nombresAcompanantes: acompanantes,
          montoTotalPactado: totalGeneralEfectivo,
          saldoDeudor: totalGeneralEfectivo,
          porcentajeDescuento: 0.0,
          totalCuotas: planCuotasEfectivo,
          mesaExtraPrecio: _montoMesa,
          mesaExtraCuotas: mesaCuotasSafe,
          mesaExtraCantidad: cantMesas,
          mesasExtraEstadoRaw: mesasEstado.map((e) => e.toJson()).toList(),
          sillasExtraCantidad: _sillasExtraCant,
          sillasExtraCuotas: sillasExtraCuotas,
          sillasExtraPrecioTotal: totalSillasParse,
          institucion: _institucionParaPersistir(),
          cursoDivision: _cursoDivisionCtrl.text.trim().isNotEmpty
              ? _cursoDivisionCtrl.text.trim()
              : null,
          musicaElegida: musica.isNotEmpty ? musica : null,
          numeroMesa: numeroMesa.trim().isNotEmpty ? numeroMesa.trim() : null,
          telefono: _telefonoCtrl.text.trim().isNotEmpty
              ? _telefonoCtrl.text.trim()
              : null,
          createdAt: DateTime.now(),
        );

        await repo.registrarContrato(nuevoContrato);
        // Un alumno que se anota con la fiesta ya sorteada entra a la lista de
        // la puerta, todavía sin mesa.
        await ref
            .read(puertaAlDiaProvider)
            .trasLosAlumnos(widget.evento.id, [nuevoContrato.id]);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble(
          'ultimo_monto_${widget.evento.id}',
          montoBaseEfectivo,
        );
      }

      await ref
          .read(cajaAutoSyncServiceProvider)
          .afterMassiveMutation(
            startedAt: autoSyncCheckpoint,
            isPayment: false,
          );
      if (mounted) {
        final lista = ref.read(contratosMutationTickProvider.notifier);
        lista.bump();
        // La mesa nueva, detrás de la subida y sin frenar el cierre: depende
        // de internet. Todo lo que hace falta se pide ahora, antes de cerrar
        // la ventana. Lo que decide y lo angosto que es está en
        // `MesaNuevaSola`.
        if (agregoUnaMesa) {
          final sola = ref.read(mesaNuevaSolaProvider);
          final avisos = ScaffoldMessenger.maybeOf(context);
          final eventoId = widget.evento.id;
          final alumnoId = widget.alumno!.id;
          unawaited(() async {
            try {
              final r = await mirarMesaNueva(
                sola,
                eventoId,
                agregaron: {alumnoId},
              );
              if (r.estado == EstadoMesaNueva.dio) lista.bump();
              final aviso = r.aviso;
              if (aviso != null) {
                avisos?.showSnackBar(
                  SnackBar(
                    duration: const Duration(seconds: 10),
                    content: Text(aviso),
                  ),
                );
              }
            } catch (e) {
              debugPrint('La mesa nueva, después de editar al alumno: $e');
            }
          }());
        }
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const gold = Color(0xFFD4AF37);
    final esJefe = ref.watch(esRolJefeProvider);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        width: 700,
        height: MediaQuery.of(context).size.height * 0.9,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: gold.withValues(alpha: 0.3), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          children: [
            // ── Header ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                color: gold.withValues(alpha: 0.1),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(23),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isEdit ? Icons.edit_note_rounded : Icons.person_add_rounded,
                    color: gold,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    isEdit ? 'Editar Alumno' : 'Registrar Nuevo Alumno',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),

            // ── Body ──
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    _buildSectionTitle(
                      'Datos Personales',
                      Icons.badge_outlined,
                      gold,
                    ),
                    _buildCard(
                      isDark: isDark,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _nombreCtrl,
                            decoration: _premiumInputDecoration(
                              'Nombre completo del alumno *',
                              isDark,
                            ),
                            validator: (val) =>
                                val == null || val.trim().isEmpty
                                ? 'El nombre es obligatorio'
                                : null,
                            textCapitalization: TextCapitalization.words,
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _telefonoCtrl,
                                  keyboardType: TextInputType.phone,
                                  decoration: _premiumInputDecoration(
                                    'Teléfono (WhatsApp)',
                                    isDark,
                                    prefixIcon: Icons.phone_outlined,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: TextFormField(
                                  controller: _cursoDivisionCtrl,
                                  decoration: _premiumInputDecoration(
                                    'Curso / División (Ej: 6 "A")',
                                    isDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          CasilleroSoloJefe(
                            key: const Key('musica_elegida'),
                            controller: _musicaElegidaCtrl,
                            esJefe: esJefe,
                            decoration: _premiumInputDecoration(
                              'Música Elegida',
                              isDark,
                              prefixIcon: Icons.music_note_outlined,
                            ),
                          ),
                          const SizedBox(height: 16),
                          CasilleroNumeroMesa(
                            controller: _numeroMesaCtrl,
                            esJefe: esJefe,
                            decoration: _premiumInputDecoration(
                              'N° de Mesa Asignada / Contrato',
                              isDark,
                              prefixIcon: Icons.table_restaurant_outlined,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    _buildSectionTitle(
                      'Acompañantes',
                      Icons.group_outlined,
                      gold,
                    ),
                    _buildCard(
                      isDark: isDark,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  key: const Key('acompanante_nuevo'),
                                  controller: _acompNombreCtrl,
                                  // Los carga el jefe: sin modo jefe se ven
                                  // los que hay y no se agrega ni se saca.
                                  enabled: esJefe,
                                  decoration: _premiumInputDecoration(
                                    'Agregar nombre de acompañante',
                                    isDark,
                                  ).copyWith(
                                    helperText: esJefe ? null : kSoloEnModoJefe,
                                  ),
                                  onFieldSubmitted: (val) {
                                    if (val.trim().isNotEmpty) {
                                      setState(() {
                                        _acompanantes.add(val.trim());
                                        _acompNombreCtrl.clear();
                                      });
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 12),
                              ElevatedButton(
                                onPressed: !esJefe
                                    ? null
                                    : () {
                                        if (_acompNombreCtrl.text
                                            .trim()
                                            .isNotEmpty) {
                                          setState(() {
                                            _acompanantes.add(
                                              _acompNombreCtrl.text.trim(),
                                            );
                                            _acompNombreCtrl.clear();
                                          });
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: gold.withValues(alpha: 0.2),
                                  foregroundColor: gold,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 16,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                          if (_acompanantes.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _acompanantes
                                  .map(
                                    (name) => Chip(
                                      label: Text(
                                        name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      backgroundColor: isDark
                                          ? Colors.white10
                                          : Colors.black.withValues(
                                              alpha: 0.05,
                                            ),
                                      deleteIconColor: Colors.redAccent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        side: BorderSide.none,
                                      ),
                                      onDeleted: !esJefe
                                          ? null
                                          : () => setState(
                                                () =>
                                                    _acompanantes.remove(name),
                                              ),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Total: ${_acompanantes.length} acompañantes',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: gold,
                              ),
                            ),
                            if (_ocupacion.entran)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${_ocupacion.texto} (8 por mesa más las '
                                  'sillas extra)',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              )
                            else
                              _lineaAviso(
                                '${_ocupacion.personas} personas para '
                                '${_ocupacion.asientos} lugares: '
                                '${_ocupacion.sugerencia}',
                              ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    _buildSectionTitle(
                      'Cotización Base',
                      Icons.attach_money_rounded,
                      gold,
                    ),
                    _buildCard(
                      isDark: isDark,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: _montoCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [CurrencyInputFormatter()],
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  decoration: _premiumInputDecoration(
                                    'Valor del Contrato Base *',
                                    isDark,
                                    prefixText: '\$ ',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: TextFormField(
                                  controller: _cuotasCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: _premiumInputDecoration(
                                    'Cuotas Base',
                                    isDark,
                                    prefixIcon: Icons.calendar_today_rounded,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    _buildSectionTitle(
                      'Mesa Extra',
                      Icons.table_restaurant_outlined,
                      gold,
                    ),
                    _buildCard(
                      isDark: isDark,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Cantidad de Mesas Extras a agregar:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              _buildPremiumStepper(
                                isDark,
                                gold,
                                _mesasExtraCant,
                                () {
                                  // Bajar de lo guardado una adicional con
                                  // número o con pagos va por SACAR (6.9.13).
                                  if (isEdit &&
                                      widget.alumno != null &&
                                      _mesasExtraCant <=
                                          SalonMesas.mesasExtra(
                                            widget.alumno!,
                                          ) &&
                                      SacarMesas.menosDeMesaVaPorSacar(
                                        widget.alumno!,
                                        _pagosDeLaFicha,
                                      )) {
                                    _mandarALaSeccion(
                                      'Esa mesa tiene número o pagos',
                                    );
                                    return;
                                  }
                                  setState(() {
                                    final prev = isEdit && widget.alumno != null
                                        ? MesasExtraUtils.estadoDesdeContrato(
                                            widget.alumno!,
                                          )
                                        : <MesaExtraItem>[];
                                    final next = _mesasExtraCant - 1;
                                    final maxConMenos =
                                        SalonMesas.maxSillasExtraPara(1 + next);
                                    if (next >= 0 &&
                                        _sillasExtraCant > maxConMenos) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Primero bajá las sillas extra: con '
                                            '${1 + next} mesa(s) entran hasta '
                                            '$maxConMenos (2 por mesa).',
                                          ),
                                          backgroundColor: Colors.orangeAccent,
                                        ),
                                      );
                                      return;
                                    }
                                    if (next >= 0 &&
                                        !MesasExtraUtils.puedeReducirCantidad(
                                          prev,
                                          next,
                                        )) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Esa mesa ya tiene pagos — no se puede quitar.',
                                          ),
                                          backgroundColor: Colors.orangeAccent,
                                        ),
                                      );
                                      return;
                                    }
                                    _mesasExtraCant--;
                                    if (_mesasExtraCant == 0)
                                      _mesaPrecioCtrl.clear();
                                  });
                                },
                                () => setState(() => _mesasExtraCant++),
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                child: TextFormField(
                                  controller: _mesaPrecioCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [CurrencyInputFormatter()],
                                  decoration: _premiumInputDecoration(
                                    'Precio x Mesa',
                                    isDark,
                                    prefixText: '\$ ',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: TextFormField(
                                  controller: _mesaCuotasCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: _premiumInputDecoration(
                                    'Cuotas Mesa',
                                    isDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_avisoPrecio(
                                cantidad: _mesasExtraCant,
                                unitario: CurrencyInputFormatter.parse(
                                  _mesaPrecioCtrl.text,
                                ),
                                habitual: widget.precios?.mesaExtra,
                                que: 'Mesas extra',
                              )
                              case final aviso?)
                            _lineaAviso(aviso),
                          if (_mesasExtraCant > 0) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: gold.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: gold.withValues(alpha: 0.2),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total Mesas Extras (${_mesasExtraCant}x):',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                  ),
                                  Text(
                                    _montoMesa.toCurrency(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      color: Color(0xFFD4AF37),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_mesasExtraCant > 1) ...[
                              const SizedBox(height: 12),
                              ..._previewMesas.map((m) {
                                final cuotasPlan =
                                    int.tryParse(_mesaCuotasCtrl.text) ?? 1;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      Text(
                                        'Mesa ${m.n}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          m.liquidada
                                              ? 'Liquidada · ${m.precio.toCurrency()}'
                                              : 'Deuda ${m.deuda.toCurrency()} · Cuota ${m.cuotasPagadas}/$cuotasPlan',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    _buildSectionTitle(
                      'Sillas Extras',
                      Icons.chair_alt_outlined,
                      gold,
                    ),
                    _buildCard(
                      isDark: isDark,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Cantidad de Sillas Extras a agregar:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              _buildPremiumStepper(
                                isDark,
                                gold,
                                _sillasExtraCant,
                                () {
                                  // Bajar de lo guardado una silla con pagos
                                  // va por SACAR SILLAS (6.9.13).
                                  if (isEdit &&
                                      widget.alumno != null &&
                                      _sillasExtraCant <=
                                          SalonMesas.sillasExtra(
                                            widget.alumno!,
                                          ) &&
                                      SacarMesas.menosDeSillaVaPorSacar(
                                        widget.alumno!,
                                        _pagosDeLaFicha,
                                      )) {
                                    _mandarALaSeccion(
                                      'Esa silla tiene pagos',
                                    );
                                    return;
                                  }
                                  setState(() => _sillasExtraCant--);
                                },
                                sumarTrabado: !_puedeSumarSillas,
                                () {
                                  if (_sillasExtraCant >= _maxSillas) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Con $_mesasTotales mesa(s) entran '
                                          'hasta $_maxSillas sillas extra (2 '
                                          'por mesa). Para más, sumá una mesa '
                                          'extra.',
                                        ),
                                        backgroundColor: Colors.orangeAccent,
                                      ),
                                    );
                                    return;
                                  }
                                  setState(() => _sillasExtraCant++);
                                },
                              ),
                              const SizedBox(width: 24),
                              Expanded(
                                child: TextFormField(
                                  controller: _sillasPrecioUnitCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [CurrencyInputFormatter()],
                                  decoration: _premiumInputDecoration(
                                    'Precio x Silla',
                                    isDark,
                                    prefixText: '\$ ',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: TextFormField(
                                  controller: _sillasCuotasCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: _premiumInputDecoration(
                                    'Cuotas Sillas',
                                    isDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_avisoPrecio(
                                cantidad: _sillasExtraCant,
                                unitario: CurrencyInputFormatter.parse(
                                  _sillasPrecioUnitCtrl.text,
                                ),
                                habitual: widget.precios?.sillaExtra,
                                que: 'Sillas extra',
                              )
                              case final aviso?)
                            _lineaAviso(aviso),
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Hasta $_maxSillas sillas extra con '
                              '$_mesasTotales mesa(s): 2 por mesa.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                          if (!_puedeSumarSillas)
                            Padding(
                              key: const Key('sillas_solo_en_la_fiesta'),
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.lock_outline,
                                    size: 14,
                                    color: Colors.grey.shade600,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      kSillasSoloEnLaFiesta,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (widget.sumadasEnLaPuerta > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                widget.sumadasEnLaPuerta == 1
                                    ? 'La noche de la fiesta se le sumó 1 en '
                                        'la puerta (la cobró la barra: no '
                                        'cambia la cuenta).'
                                    : 'La noche de la fiesta se le sumaron '
                                        '${widget.sumadasEnLaPuerta} en la '
                                        'puerta (las cobró la barra: no '
                                        'cambian la cuenta).',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ),
                          if (_sillasExtraCant > 0) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: gold.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: gold.withValues(alpha: 0.2),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total Sillas Extras (${_sillasExtraCant}x):',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                  ),
                                  Text(
                                    _montoSillas.toCurrency(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                      color: Color(0xFFD4AF37),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (isEdit && widget.alumno != null) ...[
                      const SizedBox(height: 24),
                      MesasYSillasDelContrato(
                        key: _claveDeLaSeccion,
                        ficha: widget.alumno!,
                        fiesta: _textoDeLaFiesta,
                        resaltada: _resaltarSeccion,
                        dorado: gold,
                        oscuro: isDark,
                        alLeer: (c) => _pagosDeLaFicha = c.pagos,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── Footer / Total Bar ──
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF151515)
                    : const Color(0xFFFAFAFA),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(23),
                ),
                border: Border(
                  top: BorderSide(
                    color: isDark ? Colors.white10 : Colors.black12,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'TOTAL ACUERDO PACTADO',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                          letterSpacing: 1,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _totalGeneral.toCurrency(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 24,
                          color: Color(0xFFD4AF37),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (_isSubmitting)
                    const CircularProgressIndicator(color: Color(0xFFD4AF37))
                  else
                    ElevatedButton.icon(
                      onPressed: _submit,
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: Text(
                        isEdit ? 'GUARDAR CAMBIOS' : 'CONFIRMAR REGISTRO',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon, Color gold) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: gold),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({required Widget child, required bool isDark}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.03)
            : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
      ),
      child: child,
    );
  }

  Widget _buildPremiumStepper(
    bool isDark,
    Color gold,
    int value,
    VoidCallback onDecrement,
    VoidCallback onIncrement, {
    bool sumarTrabado = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.black26 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gold.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(11),
              ),
              onTap: value > 0 ? onDecrement : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Icon(
                  Icons.remove_rounded,
                  color: value > 0 ? gold : Colors.grey,
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            color: gold.withValues(alpha: 0.05),
            child: Text(
              value.toString(),
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(11),
              ),
              onTap: value < 100 && !sumarTrabado ? onIncrement : null,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Icon(
                  sumarTrabado ? Icons.lock_outline : Icons.add_rounded,
                  color: value < 100 && !sumarTrabado ? gold : Colors.grey,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _premiumInputDecoration(
    String label,
    bool isDark, {
    String? prefixText,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixText: prefixText,
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, size: 20, color: Colors.grey)
          : null,
      filled: true,
      fillColor: isDark ? Colors.black26 : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: isDark ? Colors.white10 : Colors.black12),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: isDark ? Colors.white10 : Colors.black12),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFD4AF37), width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }
}
