import 'package:flutter/material.dart';

import '../../../models/contrato_alumno.dart';
import '../../../models/plano_evento.dart';
import '../../../models/predio.dart';
import '../../../models/sillas_reparto.dart';
import '../../common/utils/solo_jefe.dart';
import '../../barra/cuentas/pesos.dart';
import '../../common/utils/texto_busqueda.dart';
import '../../eventos/services/adicional_a_confirmar.dart';
import '../../eventos/services/planilla_sorteo.dart';
import '../../eventos/services/salon_mesas.dart';
import '../dibujo/pintor_acomodo.dart';
import '../dibujo/pintor_plano.dart';
import '../estilos/estilo_plano.dart';
import '../modelo/armado_salon.dart';
import '../modelo/estado_plano.dart';
import '../modelo/medidas_salon.dart';
import '../modelo/numeracion.dart';
import '../modelo/reserva_de_mesa.dart';
import '../services/armar_a_medida.dart';
import '../services/cambios_de_mesa.dart';
import '../services/colores_y_textos.dart';
import '../services/divisiones.dart';
import '../services/editar_armado.dart';
import '../services/manijas.dart';
import '../services/medir_salon.dart';
import '../services/numeracion_recordada.dart';
import '../services/plano_de_la_fiesta.dart';
import '../services/predios_del_salon.dart';
import '../services/sesion_acomodo.dart';
import 'cambio_de_mesa_dialogs.dart';
import 'personalizar/panel_acomodar.dart';
import 'personalizar/panel_colores_textos.dart';
import 'personalizar/panel_medidas.dart';
import 'vista_plano.dart';

/// Por dónde quien muestra el plano le pregunta, antes de salir de la
/// pantalla, si en Personalizar quedó algo sin guardar.
class PendienteDelPlano {
  String? Function()? _leer;

  /// Lo que se perdería al salir, dicho en palabras. Null: nada.
  String? get sinGuardar => _leer?.call();
}

/// Lo que se puede hacer con las mesas desde Personalizar. La pantalla avisa
/// qué se tocó; quien la usa calcula, pide el motivo y guarda.
class AccionesPlano {
  /// Fijar desde una mesa vacía: falta elegir para qué familia.
  final void Function(int mesa) onFijarEnMesa;

  /// Fijarle a una familia sus mesas, desde la que se tocó en el plano.
  final void Function(String alumnoId, int desdeMesa) onFijar;
  final void Function(String alumnoId) onQuitarFijadas;

  /// La fijada de una mesa cuya familia ya no está en la fiesta.
  final void Function(int mesa) onQuitarFijadaDeMesa;
  final void Function(int mesa) onDejarLibre;

  /// Cambiar para quién es una mesa libre y quiénes se sientan
  /// (`ReservaDeMesa`, 6.5.0). Null: sin el botón.
  final void Function(int mesa)? onEditarLibre;
  final void Function(int mesa) onVolverAUsar;
  final void Function(String alumnoId, String otroId) onCambiar;
  final void Function(String alumnoId, int desdeMesa) onMover;

  /// **Una sola mesa** de una familia que tiene varias (11-nov-2026): pasa a
  /// una mesa vacía ([aMesa]), o se cambia por la de otra familia
  /// ([otraMesa]). Con alguno en null no se pregunta "¿Cuál mesa querés
  /// mover?" y se mueve siempre la familia entera.
  final void Function(String alumnoId, int mesa, int aMesa)? onMoverUna;
  final void Function(String alumnoId, int mesa, int otraMesa)? onCambiarUna;

  /// Guardar las medidas del playón y de las mesas: [vistas] son las que
  /// estaban guardadas cuando se corrigieron. Null: no hay pestaña Medidas.
  final void Function(MedidasPlano medidas, MedidasPlano vistas)?
      onGuardarMedidas;

  /// Guardar los colores de las divisiones, el título y los textos de los
  /// sectores: [visto] es lo que estaba guardado cuando se eligieron. Null:
  /// no hay pestaña Colores y textos.
  final void Function(ColoresYTextos cambio, ConfigPlano visto)?
      onGuardarColoresYTextos;

  /// Guardar el salón acomodado a mano: [base] es el que estaba guardado al
  /// empezar, [nuevo] el que quedó y [enUso] las mesas que tenían familia o
  /// estaban fijadas al empezar. [rehecho]: salió de ACOMODAR LAS MESAS o de
  /// VACIAR EL SALÓN, y al guardar se quitan las fijadas y las libres.
  /// [lugarBarraM]: la distancia elegida con la barra, si se tocó. [fin]: dónde
  /// termina la numeración (6.5.1), y [finEl]: cuándo se eligió (null: nadie
  /// la eligió). Null: no hay pestaña Acomodar.
  final void Function(
    ArmadoSalon base,
    ArmadoSalon nuevo,
    Map<int, String> enUso,
    bool rehecho,
    double? lugarBarraM,
    FinNumeracion fin,
    DateTime? finEl,
  )? onGuardarArmado;

  /// GUARDAR COMO PREDIO… (6.1.0): el espacio que se ve en Acomodar ([actual],
  /// guardado o no) como un predio con nombre. [base] es el salón guardado,
  /// para saber si el playón se cambió con las manijas. Null: el botón queda
  /// apagado.
  final void Function(ArmadoSalon base, ArmadoSalon actual)?
      onGuardarComoPredio;

  /// La mesa adicional "a confirmar" (6.9.2), en la tarjeta de su familia:
  /// COBRAR (a quién) y ANULAR (a quién, y cuál mesa). Con alguno en null, ese
  /// botón queda apagado.
  final void Function(String alumnoId)? onCobrarAConfirmar;
  final void Function(String alumnoId, int mesa)? onAnularAConfirmar;

  /// LIBERAR SUS MESAS (6.9.13), en la tarjeta de una familia de baja que
  /// conserva mesas: las deja todas vacías. Null: el botón queda apagado.
  final void Function(String alumnoId)? onLiberarDeBaja;

  const AccionesPlano({
    required this.onFijarEnMesa,
    required this.onFijar,
    required this.onQuitarFijadas,
    required this.onQuitarFijadaDeMesa,
    required this.onDejarLibre,
    this.onEditarLibre,
    required this.onVolverAUsar,
    required this.onCambiar,
    required this.onMover,
    this.onMoverUna,
    this.onCambiarUna,
    this.onGuardarMedidas,
    this.onGuardarColoresYTextos,
    this.onGuardarArmado,
    this.onGuardarComoPredio,
    this.onCobrarAConfirmar,
    this.onAnularAConfirmar,
    this.onLiberarDeBaja,
  });
}

/// Las pestañas de Personalizar: una cosa por pestaña.
enum ModoPersonalizar {
  /// Fijar, dejar libres, cambiar y mover familias.
  mesas('Mesas'),

  /// Correr, agregar y sacar mesas y sectores, y separar o juntar.
  acomodar('Acomodar'),

  /// Las medidas del playón y el lugar que pide cada mesa.
  medidas('Medidas'),

  /// El color de cada división, el título y los textos de los sectores.
  colores('Colores y textos');

  final String rotulo;
  const ModoPersonalizar(this.rotulo);
}

/// Lo que Personalizar está esperando que se toque en el plano.
enum _Espera { mover, fijar, cambiar }

/// Lo último que pasó en el plano ("SOSA pasó a la 30."), con lo que se puede
/// hacer al respecto (DESHACER).
///
/// Se muestra al lado de los botones del pie y no en el aviso de abajo de
/// siempre: ese quedaba varios segundos encima de ESTILO Y ARMADO,
/// PERSONALIZAR, IMPRIMIR e HISTORIAL, y tocarlos en ese rato no hacía nada.
class AvisoDelPlano {
  final String texto;

  /// El rótulo de lo que se puede hacer ("DESHACER"). Null: nada.
  final String? accion;
  final VoidCallback? onAccion;

  /// Algo no salió: va en rojo.
  final bool esError;

  /// El error tal cual vino, para quien lo busque: se ve al pasar el mouse.
  final String? detalle;

  const AvisoDelPlano(
    this.texto, {
    this.accion,
    this.onAccion,
    this.esError = false,
    this.detalle,
  });

  /// Cuánto queda a la vista: lo que lleva leerlo, y más si trae un botón.
  static Duration duracion(String texto, {required bool conAccion}) {
    final leer = (texto.length / 16).ceil();
    final minimo = conAccion ? 8 : 4;
    return Duration(seconds: leer < minimo ? minimo : leer.clamp(minimo, 12));
  }
}

/// La pantalla del plano, sin base ni Riverpod: recibe el plano ya calculado
/// ([PlanoDeLaFiesta]) y avisa lo que se toca. Así se prueba y se dibuja en
/// una muestra sin abrir la app.
///
/// - Arriba: cómo está el salón, en una frase con color.
/// - Al medio: el plano, con zoom y la regla en metros.
/// - A la derecha: el buscador, la familia o la mesa elegida, las divisiones y
///   los avisos. Cada aviso se toca y lleva a su mesa.
/// - Abajo: los botones. El que no tiene acción no se muestra.
///
/// Con [acciones], PERSONALIZAR prende el modo de tocar las mesas: mientras
/// está apagado la pantalla solo muestra, y nadie cambia una mesa sin querer.
class PlanoEventoCuerpo extends StatefulWidget {
  final PlanoDeLaFiesta plano;
  final EstiloPlano estilo;

  /// Las familias de la fiesta, para el buscador y la tarjeta.
  final List<ContratoAlumno> alumnos;

  /// Dónde eligió cada familia sus sillas extra: la tarjeta dice lo mismo que
  /// la planilla del sorteo.
  final Map<String, SillasReparto> repartos;

  /// La familia que se abre resaltada (se llegó desde su renglón en la
  /// grilla).
  final String? resaltarAlumnoId;

  /// Dibujar el círculo de lugar de cada mesa (para acomodar el salón).
  final bool mostrarLugares;

  /// Se está guardando un cambio: se ve una barra y no se puede empezar otro.
  final bool ocupado;

  final VoidCallback? onEstiloYArmado;

  /// Abre "Estilo y armado" para armar el salón de nuevo con las medidas
  /// guardadas (el botón del aviso de Medidas). Null: abre como siempre.
  final VoidCallback? onRearmar;

  /// Fijar, dejar libres, cambiar y mover. Null: no hay PERSONALIZAR.
  final AccionesPlano? acciones;
  final VoidCallback? onImprimir;
  final VoidCallback? onHistorial;

  /// La sesión no está en modo jefe: ESTILO Y ARMADO y PERSONALIZAR llegan en
  /// null, y en vez de desaparecer quedan a la vista, apagados, con el motivo
  /// escrito ([kSoloEnModoJefe]).
  final bool soloJefe;

  /// Lo último que pasó, al lado de los botones del pie. La pantalla lo saca
  /// sola a los segundos.
  final AvisoDelPlano? aviso;

  /// Para que la pantalla sepa, al querer salir, si hay algo sin guardar.
  final PendienteDelPlano? pendiente;

  /// Los predios con nombre (6.1.0): "Volver al armado original" de un salón
  /// que salió de uno vuelve a él como está guardado hoy.
  final List<Predio> predios;

  /// La última numeración que se eligió en otra fiesta (6.5.1). Si esta nunca
  /// eligió, Acomodar arranca con esa. Null: nadie eligió nada todavía.
  final NumeracionRecordada? numeracionRecordada;

  const PlanoEventoCuerpo({
    super.key,
    required this.plano,
    required this.estilo,
    required this.alumnos,
    this.repartos = const {},
    this.resaltarAlumnoId,
    this.mostrarLugares = false,
    this.ocupado = false,
    this.onEstiloYArmado,
    this.onRearmar,
    this.acciones,
    this.onImprimir,
    this.onHistorial,
    this.soloJefe = false,
    this.aviso,
    this.pendiente,
    this.predios = const [],
    this.numeracionRecordada,
  });

  @override
  State<PlanoEventoCuerpo> createState() => _PlanoEventoCuerpoState();
}

class _PlanoEventoCuerpoState extends State<PlanoEventoCuerpo> {
  static const double _zoomMaximo = 6;

  final _zoom = TransformationController();
  final _busqueda = TextEditingController();
  late String _hoja;
  String? _alumnoElegido;
  int? _mesaElegida;
  Size _tamPlano = Size.zero;

  /// La pestaña de Personalizar que está abierta. Null: Personalizar está
  /// apagado y la pantalla solo muestra.
  ModoPersonalizar? _modo;

  bool get _personalizando => _modo != null;

  /// Las medidas que se están escribiendo en la pestaña Medidas, todavía sin
  /// guardar: el plano dibuja el lugar de cada mesa con ellas.
  MedidasPlano? _medidasEnPrueba;

  /// Lo que se está eligiendo en Colores y textos, todavía sin guardar: el
  /// plano se dibuja con eso.
  ColoresYTextos? _coloresEnPrueba;

  /// El salón que se está acomodando, mientras la pestaña Acomodar está
  /// abierta. Nada de esto se guarda hasta tocar GUARDAR EL SALÓN.
  SesionAcomodo? _acomodo;
  int? _mesaAcomodo;
  int? _sectorAcomodo;

  /// El playón de la hoja a la vista está elegido (6.1.0): se le ven las
  /// manijas.
  bool _playonAcomodo = false;

  /// Lo que se tiene agarrado, si no es una mesa ni un sector entero: una
  /// manija de lo elegido, o la del medio del playón.
  Manija? _manijaAgarrada;
  bool _playonEntero = false;

  /// La caja de la hoja al apretar, mientras se arrastra: el dibujo se queda
  /// con ella hasta soltar (ver [_conCajaQuieta]).
  RectPlano? _cajaAlApretar;

  /// Dónde se agarró lo que se arrastra, respecto de su lugar: así no pega un
  /// salto al empezar a moverlo.
  Offset _desfase = Offset.zero;

  /// Dónde se apretó, y si el puntero ya se alejó lo suficiente como para
  /// que sea un arrastre y no un clic.
  Offset _apretadoEn = Offset.zero;
  bool _seMovio = false;
  static const double _recorridoMinimoPx = 6;
  String _alcance = 'hoja';
  double? _pasoSeparar;

  /// Las familias con adicional se marcan en el plano. Prendido de entrada.
  bool _marcarFamilias = true;

  /// A cuál de las mesas "a confirmar" lleva el próximo toque en la leyenda.
  int _aConfirmarVista = 0;

  /// Cuándo se reacomodó por última vez con la barra: como mucho cada 50 ms.
  DateTime? _ultimaBarra;
  String? _mensajeAcomodo;
  bool _confirmarDescartar = false;

  /// En Medidas hay un casillero que no sirve (vacío, con letras, fuera de
  /// rango): cuenta como algo sin guardar.
  bool _medidasMalEscritas = false;

  /// Se eligió una acción que necesita un toque más en el plano (a dónde va la
  /// familia, o con cuál cambia). Con [mesa], es **una sola** de sus mesas la
  /// que se mueve o se cambia; sin ella, la familia entera.
  ({_Espera que, String alumnoId, int? mesa})? _esperando;

  /// La mesa que se tocó para elegir a la familia: "¿Cuál mesa querés mover?"
  /// viene con esa elegida. Null si se la eligió por el buscador.
  int? _mesaTocada;

  /// Lo que se le dice si tocó algo que no sirve para lo que se espera.
  String? _pista;

  PlanoDeLaFiesta get _plano => widget.plano;

  String? _leerPendiente() => _sinGuardar;

  @override
  void initState() {
    super.initState();
    widget.pendiente?._leer = _leerPendiente;
    _hoja = _plano.armado.hojas.first.id;
    final id = widget.resaltarAlumnoId;
    if (id != null) {
      _alumnoElegido = id;
      final mesa = _ocupante(id)?.principal;
      final hoja = mesa == null ? null : _plano.armado.mesa(mesa)?.hoja;
      if (hoja != null) _hoja = hoja;
    }
  }

  @override
  void didUpdateWidget(PlanoEventoCuerpo old) {
    super.didUpdateWidget(old);
    // Un predio guardado, renombrado o borrado (acá o en la otra PC): volver
    // al original lo sigue.
    _acomodo?.predios = widget.predios;
    if (!identical(old.pendiente, widget.pendiente)) {
      if (old.pendiente?._leer == _leerPendiente) {
        old.pendiente!._leer = null;
      }
      widget.pendiente?._leer = _leerPendiente;
    }
    // Si cambió el armado (se eligió otro), la hoja o la mesa elegidas pueden
    // no existir más.
    if (_plano.armado.hoja(_hoja) == null) {
      _hoja = _plano.armado.hojas.first.id;
      _zoom.value = Matrix4.identity();
    } else if (old.plano.armado.hoja(_hoja)?.caja !=
        _plano.armado.hoja(_hoja)?.caja) {
      // La hoja cambió de tamaño (se redibujó el hormigón): el zoom de antes
      // apuntaría a otro lugar.
      _zoom.value = Matrix4.identity();
    }
    // Lo que se estaba probando ya se guardó, o cambió lo guardado. Si no fue
    // por guardar acá (bajó de la otra PC), lo escrito se pierde: se dice.
    final guardando = widget.ocupado || old.ocupado;
    if (old.plano.medidas != _plano.medidas) {
      if (_medidasEnPrueba != null && !guardando) {
        _pista = 'La otra PC cambió las medidas mientras las corregías: se '
            'muestran las que guardó.';
      }
      _medidasEnPrueba = null;
      _medidasMalEscritas = false;
    }
    if (ColoresYTextos.firmaDe(old.plano.config, old.plano.armado.sectores) !=
        ColoresYTextos.firmaDe(_plano.config, _plano.armado.sectores)) {
      if (_coloresEnPrueba != null && !guardando) {
        _pista = 'La otra PC cambió los colores o los textos mientras los '
            'elegías: se muestran los que guardó.';
      }
      _coloresEnPrueba = null;
    }
    // Una pestaña que dejó de estar (quien usa la pantalla le sacó la acción).
    final modo = _modo;
    if (modo != null && !_modos.contains(modo)) {
      _modo = _modos.first;
      _limpiarAcomodo();
    }
    // El salón guardado cambió mientras se acomodaba.
    final sesion = _acomodo;
    if (sesion != null && !identical(sesion.base, _plano.armado)) {
      final guardado = EditarArmado.firma(_plano.armado);
      if (guardado != EditarArmado.firma(sesion.base)) {
        // Con los números ordenados o sin ordenar: sin internet no se ordenan.
        bool seGuardo(bool ordenar) =>
            guardado ==
            EditarArmado.firma(
              EditarArmado.comoSeGuarda(
                sesion.actual,
                sesion.base,
                ordenar: ordenar,
                fin: sesion.fin,
              ),
            );
        if (!sesion.hayCambios || seGuardo(true) || seGuardo(false)) {
          // Se guardó lo acomodado (o no había nada pendiente): se sigue desde
          // lo que quedó, con la misma mesa elegida aunque ahora tenga otro
          // número.
          final mesa = _mesaAcomodo;
          final lugar = mesa == null ? null : sesion.actual.mesa(mesa);
          _limpiarAcomodo();
          _acomodo = _nuevaSesion();
          if (lugar != null) {
            for (final m in _plano.armado.mesas) {
              if (m.hoja == lugar.hoja && m.x == lugar.x && m.y == lugar.y) {
                _mesaAcomodo = m.numero;
                break;
              }
            }
          }
        } else {
          _pista = 'El salón guardado cambió mientras lo acomodabas: tocá '
              'DESCARTAR para ver cómo quedó.';
        }
      }
    }
    // Las familias cambiaron de mesa mientras se acomodaba (la otra PC sorteó,
    // cambió a una o fijó una mesa): la sesión deja de mirar lo viejo. Sin
    // nada pendiente arranca de nuevo; con algo acomodado lo conserva, pero
    // ya no deja volver al original ni guardar sobre familias que no vio.
    final abierta = _acomodo;
    if (abierta != null) {
      final uso = EditarArmado.enUso(widget.alumnos, _plano.config);
      if (!EditarArmado.mismoUso(uso, abierta.enUso)) {
        if (!abierta.hayCambios) {
          final mesa = _mesaAcomodo;
          _limpiarAcomodo();
          _acomodo = _nuevaSesion();
          if (mesa != null && _plano.armado.existe(mesa)) _mesaAcomodo = mesa;
        } else {
          abierta.ponerAlDia(
            enUso: uso,
            ocupantes:
                PlanoDeLaFiesta.ocupantes(widget.alumnos, widget.repartos),
            haySorteo: widget.alumnos.any(SalonMesas.tieneNumeros),
          );
          if (abierta.cambioElUso) {
            _pista = 'Cambiaron las mesas de las familias mientras '
                'acomodabas: tocá DESCARTAR para ver cómo quedó.';
          }
        }
      }
    }
    // Se guardó la numeración elegida y ninguna mesa cambió de número (un
    // salón sin mesas, o que ya estaba en ese orden): el salón guardado es el
    // mismo y la sesión seguiría ofreciendo GUARDAR. Arranca de nuevo, desde
    // lo guardado.
    final conFin = _acomodo;
    if (conFin != null &&
        conFin.cambioElFin &&
        !conFin.hayCambios &&
        old.plano.config.numeracion != _plano.config.numeracion &&
        _plano.config.numeracion == conFin.fin) {
      final mesa = _mesaAcomodo;
      _limpiarAcomodo();
      _acomodo = _nuevaSesion();
      if (mesa != null && _plano.armado.existe(mesa)) _mesaAcomodo = mesa;
    }
    final mesa = _mesaElegida;
    if (mesa != null && !_plano.armado.existe(mesa)) _mesaElegida = null;
    // Lo que se estaba por hacer puede haber dejado de tener sentido con lo
    // que bajó de la otra PC: la familia ya no está, o ya no tiene (o ya
    // tiene) mesa.
    final espera = _esperando;
    if (espera != null) {
      final a = _alumno(espera.alumnoId);
      final conMesa = a != null && CambiosDeMesa.numerosDe(a).isNotEmpty;
      final unaMesa = espera.mesa;
      final sigue = a != null &&
          !a.esBajaTemporal &&
          (espera.que == _Espera.fijar ? !conMesa : conMesa) &&
          // La mesa que se iba a mover ya no es suya.
          (unaMesa == null || CambiosDeMesa.numerosDe(a).contains(unaMesa));
      if (!sigue) {
        _esperando = null;
        _pista = null;
      }
    }
  }

  @override
  void dispose() {
    _zoom.dispose();
    _busqueda.dispose();
    super.dispose();
  }

  // ── Qué está elegido ────────────────────────────────────────────────────

  ContratoAlumno? _alumno(String? id) {
    if (id == null) return null;
    for (final a in widget.alumnos) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// La familia como ocupante del plano (con sus mesas), o null si todavía no
  /// tiene mesa.
  OcupantePlano? _ocupante(String id) {
    for (final i in _plano.estado.mesas) {
      for (final o in i.ocupantes) {
        if (o.id == id) return o;
      }
    }
    return null;
  }

  Set<int> get _resaltadas {
    // Moviendo una sola mesa, la que se enciende es esa: se ve cuál se va.
    final unaMesa = _esperando?.mesa;
    if (unaMesa != null) return {unaMesa};
    final id = _alumnoElegido;
    if (id != null) return _ocupante(id)?.numeros.toSet() ?? const {};
    return const {};
  }

  /// Con una sola mesa elegida, el toque decide: en una vacía, la mesa pasa
  /// ahí; en la de otra familia, las dos mesas cambian de lugar. Si ahí no se
  /// puede, se dice por qué y se sigue esperando.
  void _elegirDestinoDeUna(
    ({_Espera que, String alumnoId, int? mesa}) espera,
    int numero,
    AccionesPlano acciones,
  ) {
    final mesa = espera.mesa!;
    final info = _plano.estado.info(numero);
    final otro = info.ocupantes.isEmpty ? null : info.ocupantes.first.id;
    if (otro == null) {
      final problema = CambiosDeMesa.moverUna(
        armado: _plano.armado,
        config: _plano.config,
        alumnos: widget.alumnos,
        alumnoId: espera.alumnoId,
        mesa: mesa,
        aMesa: numero,
      ).problema;
      if (problema != null) {
        setState(() => _pista = problema);
        return;
      }
      _dejarDeEsperar();
      acciones.onMoverUna!(espera.alumnoId, mesa, numero);
      return;
    }
    final problema = CambiosDeMesa.intercambiarUna(
      armado: _plano.armado,
      config: _plano.config,
      alumnos: widget.alumnos,
      alumnoId: espera.alumnoId,
      mesa: mesa,
      otraMesa: numero,
    ).problema;
    if (problema != null) {
      setState(() => _pista = problema);
      return;
    }
    _dejarDeEsperar();
    acciones.onCambiarUna!(espera.alumnoId, mesa, numero);
  }

  void _elegirMesa(int numero) {
    final info = _plano.estado.info(numero);
    final espera = _esperando;
    final acciones = widget.acciones;
    if (espera != null && acciones != null) {
      if (espera.mesa != null) {
        _elegirDestinoDeUna(espera, numero, acciones);
        return;
      }
      switch (espera.que) {
        // Si ahí no se puede, se dice por qué y se sigue esperando: así
        // "elegí otra" es tocar otra, sin empezar de nuevo.
        case _Espera.mover:
          final problema = CambiosDeMesa.mover(
            armado: _plano.armado,
            config: _plano.config,
            alumnos: widget.alumnos,
            alumnoId: espera.alumnoId,
            desdeMesa: numero,
          ).problema;
          if (problema != null) {
            setState(() => _pista = problema);
            return;
          }
          _dejarDeEsperar();
          acciones.onMover(espera.alumnoId, numero);
        case _Espera.fijar:
          final problema = CambiosDeMesa.fijar(
            armado: _plano.armado,
            config: _plano.config,
            alumnos: widget.alumnos,
            alumnoId: espera.alumnoId,
            desdeMesa: numero,
            // El motivo se pide después: acá solo se mira si el lugar sirve.
            motivo: '-',
            por: null,
            ahora: DateTime.now(),
          ).problema;
          if (problema != null) {
            setState(() => _pista = problema);
            return;
          }
          _dejarDeEsperar();
          acciones.onFijar(espera.alumnoId, numero);
        case _Espera.cambiar:
          final otro = info.ocupantes.isEmpty ? null : info.ocupantes.first.id;
          if (otro == null) {
            setState(() => _pista = 'En esa mesa no hay ninguna familia. '
                'Para pasar a una mesa vacía usá Mover.');
          } else if (otro == espera.alumnoId) {
            setState(() => _pista = 'Esa es su propia mesa: tocá una de otra '
                'familia.');
          } else {
            // Si con esa no se puede (tiene otra cantidad de mesas, está de
            // baja), se dice y se sigue esperando.
            final problema = CambiosDeMesa.intercambiar(
              armado: _plano.armado,
              config: _plano.config,
              alumnos: widget.alumnos,
              alumnoId: espera.alumnoId,
              otroId: otro,
            ).problema;
            if (problema != null) {
              setState(() => _pista = problema);
              return;
            }
            _dejarDeEsperar();
            acciones.onCambiar(espera.alumnoId, otro);
          }
      }
      return;
    }
    setState(() {
      if (info.ocupantes.isNotEmpty) {
        _alumnoElegido = info.ocupantes.first.id;
        _mesaElegida = null;
        _mesaTocada = numero;
      } else {
        _alumnoElegido = null;
        _mesaElegida = numero;
        _mesaTocada = null;
      }
    });
  }

  void _elegirFamilia(String id) {
    final espera = _esperando;
    final acciones = widget.acciones;
    if (espera != null && acciones != null) {
      final unaMesa = espera.mesa;
      if (unaMesa != null && espera.que == _Espera.cambiar) {
        // Cambiando una sola mesa, la familia del buscador sirve si tiene una
        // sola: esa es la que cambia. Con varias, hay que tocar cuál.
        setState(_busqueda.clear);
        if (id == espera.alumnoId) {
          setState(() => _pista = 'Es la misma familia: elegí otra.');
          return;
        }
        final suyas = _ocupante(id)?.numeros ?? const <int>[];
        if (suyas.length == 1) {
          _elegirDestinoDeUna(espera, suyas.single, acciones);
          return;
        }
        final principal = _ocupante(id)?.principal;
        if (principal != null) _irA(principal, elegir: false);
        setState(() => _pista = suyas.isEmpty
            ? 'Esa familia todavía no tiene mesa.'
            : 'Esa familia tiene ${suyas.length} mesas: tocá en el plano la '
                'que cambia por la $unaMesa.');
        return;
      }
      if (espera.que != _Espera.cambiar) {
        // Buscando a dónde mudar (o fijar) una familia: el buscador solo lleva
        // la vista a la otra. Lo elegido sigue siendo la que se muda, y el
        // lugar se toca en el plano.
        setState(_busqueda.clear);
        final mesa = _ocupante(id)?.principal;
        if (mesa != null) _irA(mesa, elegir: false);
        return;
      }
      // Buscando con quién cambia: la familia elegida en el buscador es esa.
      if (id == espera.alumnoId) {
        setState(() => _pista = 'Es la misma familia: elegí otra.');
        return;
      }
      final problema = CambiosDeMesa.intercambiar(
        armado: _plano.armado,
        config: _plano.config,
        alumnos: widget.alumnos,
        alumnoId: espera.alumnoId,
        otroId: id,
      ).problema;
      if (problema != null) {
        setState(() {
          _pista = problema;
          _busqueda.clear();
        });
        return;
      }
      setState(() {
        _esperando = null;
        _pista = null;
        _busqueda.clear();
      });
      acciones.onCambiar(espera.alumnoId, id);
      return;
    }
    setState(() {
      _alumnoElegido = id;
      _mesaElegida = null;
      _mesaTocada = null;
      _busqueda.clear();
    });
    final mesa = _ocupante(id)?.principal;
    if (mesa != null) _irA(mesa, elegir: false);
  }

  void _soltar() => setState(() {
        _alumnoElegido = null;
        _mesaElegida = null;
        _mesaTocada = null;
        _esperando = null;
        _pista = null;
      });

  void _esperar(_Espera que, String alumnoId, {int? mesa}) => setState(() {
        _esperando = (que: que, alumnoId: alumnoId, mesa: mesa);
        _pista = null;
      });

  /// Mover o cambiar a una familia. Si tiene varias mesas, primero se pregunta
  /// cuál: una sola, o todas juntas (lo de siempre).
  Future<void> _empezar(_Espera que, ContratoAlumno alumno) async {
    final acciones = widget.acciones;
    final mesas = CambiosDeMesa.numerosDe(alumno);
    if (mesas.length < 2 ||
        acciones?.onMoverUna == null ||
        acciones?.onCambiarUna == null) {
      _esperar(que, alumno.id);
      return;
    }
    final cual = await elegirCualMesa(
      context: context,
      apellido: CambiosDeMesa.apellido(alumno),
      mesas: mesas,
      tocada: _mesaTocada,
      paraCambiar: que == _Espera.cambiar,
    );
    if (cual == null || !mounted) return;
    _esperar(que, alumno.id, mesa: cual.mesa);
  }

  void _dejarDeEsperar() => setState(() {
        _esperando = null;
        _pista = null;
      });

  /// Las pestañas que hay: la de Mesas siempre, y cada una de las otras si
  /// quien usa la pantalla le dio con qué guardar.
  List<ModoPersonalizar> get _modos => [
        ModoPersonalizar.mesas,
        if (widget.acciones?.onGuardarArmado != null) ModoPersonalizar.acomodar,
        if (widget.acciones?.onGuardarMedidas != null) ModoPersonalizar.medidas,
        if (widget.acciones?.onGuardarColoresYTextos != null)
          ModoPersonalizar.colores,
      ];

  /// Pestañas donde el plano solo muestra: no se elige ninguna mesa.
  bool get _soloMuestra =>
      _modo == ModoPersonalizar.medidas || _modo == ModoPersonalizar.colores;

  /// El estilo con los colores de la fiesta (o los que se están probando).
  TemaPlano get _tema => TemaPlano.de(widget.estilo).conColores(
        PlanoDeLaFiesta.coloresDe(
          _plano.estado,
          _coloresEnPrueba?.colores ?? _plano.config.colores,
        ),
      );

  /// El salón como se dibuja: el guardado; el que se está acomodando; o,
  /// mientras se prueban textos de sectores, con esos textos.
  ArmadoSalon get _armadoVisto {
    final acomodando = _acomodo?.visto;
    if (acomodando != null) return acomodando;
    // Mientras se corrige un lado del playón, el borde del hormigón se dibuja
    // con esa medida: lo que queda afuera se ve antes de guardar.
    final medidas = _medidasEnPrueba;
    if (medidas != null) {
      return ArmarAMedida.conPlayon(_plano.armado, medidas.playon);
    }
    return _coloresEnPrueba?.armadoCon(_plano.armado) ?? _plano.armado;
  }

  SesionAcomodo _nuevaSesion() => SesionAcomodo(
        base: _plano.armado,
        medidas: _plano.medidas,
        enUso: EditarArmado.enUso(widget.alumnos, _plano.config),
        ocupantes: PlanoDeLaFiesta.ocupantes(widget.alumnos, widget.repartos),
        // También las bajas que conservan mesa: los números ya están dados.
        haySorteo: widget.alumnos.any(SalonMesas.tieneNumeros),
        predios: widget.predios,
        fin: _plano.config.numeracion,
        finEl: _plano.config.numeracionEl,
        // Solo si esta fiesta nunca eligió: la que ya eligió se queda con la
        // suya, aunque después se haya elegido otra cosa en otra fiesta.
        recordada: _plano.config.eligioNumeracion
            ? null
            : widget.numeracionRecordada,
      );

  /// El último aviso de Acomodar que se tocó, y por cuál de sus mesas va: si
  /// habla de varias, cada toque pasa a la siguiente.
  String? _avisoTocado;
  int _vueltaDelAviso = 0;

  /// En Acomodar, lleva a la mesa de un aviso y la deja elegida: "5 mesas
  /// quedan apretadas" solo no dice cuáles.
  void _irAlAviso(AvisoAcomodo aviso) {
    final s = _acomodo;
    if (s == null) return;
    final mesas = [
      for (final n in aviso.mesas)
        if (s.actual.existe(n)) n,
    ];
    if (mesas.isEmpty) return;
    final vuelta = _avisoTocado == aviso.texto ? _vueltaDelAviso + 1 : 0;
    final numero = mesas[vuelta % mesas.length];
    setState(() {
      _avisoTocado = aviso.texto;
      _vueltaDelAviso = vuelta;
      _hoja = s.actual.mesa(numero)!.hoja;
      _mesaAcomodo = numero;
      _sectorAcomodo = null;
      _playonAcomodo = false;
      _confirmarDescartar = false;
    });
    _acercarA(s.actual, numero);
  }

  void _limpiarAcomodo() {
    _acomodo = null;
    _avisoTocado = null;
    _vueltaDelAviso = 0;
    _mesaAcomodo = null;
    _sectorAcomodo = null;
    _playonAcomodo = false;
    _manijaAgarrada = null;
    _playonEntero = false;
    _cajaAlApretar = null;
    _alcance = 'hoja';
    _pasoSeparar = null;
    _mensajeAcomodo = null;
    _confirmarDescartar = false;
  }

  /// Lo que quedaría sin guardar si se sale de la pestaña, dicho en palabras.
  /// Null: no hay nada pendiente.
  String? get _sinGuardar => switch (_modo) {
        ModoPersonalizar.medidas when _medidasMalEscritas =>
          'Hay una medida mal escrita: corregila o tocá DESCARTAR.',
        ModoPersonalizar.medidas when _medidasEnPrueba != null =>
          'Hay medidas sin guardar: tocá GUARDAR MEDIDAS o DESCARTAR.',
        ModoPersonalizar.colores when _coloresEnPrueba != null =>
          'Hay colores o textos sin guardar: tocá GUARDAR o DESCARTAR.',
        ModoPersonalizar.acomodar when _acomodo?.hayCambios ?? false =>
          'Hay cambios del salón sin guardar: tocá GUARDAR EL SALÓN o '
              'DESCARTAR.',
        _ => null,
      };

  /// Con algo sin guardar, lo que saca de la pestaña (otro armado, imprimir,
  /// el historial) no se hace: la franja dice qué falta guardar o descartar.
  /// Si no, se perdería sin aviso, o se imprimiría lo guardado y no lo que se
  /// está viendo.
  VoidCallback _siNoHayPendiente(VoidCallback accion) => () {
        final pendiente = _sinGuardar;
        if (pendiente != null) {
          setState(() => _pista = pendiente);
          return;
        }
        accion();
      };

  void _cambiarModo(ModoPersonalizar modo) {
    if (modo == _modo || widget.ocupado) return;
    final pendiente = _sinGuardar;
    setState(() {
      if (pendiente != null) {
        _pista = pendiente;
        return;
      }
      _modo = modo;
      _esperando = null;
      _pista = null;
      _medidasEnPrueba = null;
      _medidasMalEscritas = false;
      _coloresEnPrueba = null;
      _limpiarAcomodo();
      if (modo == ModoPersonalizar.acomodar) _acomodo = _nuevaSesion();
    });
  }

  void _salirDePersonalizar() {
    final pendiente = _sinGuardar;
    setState(() {
      if (pendiente != null) {
        _pista = pendiente;
        return;
      }
      _modo = null;
      _esperando = null;
      _pista = null;
      _medidasEnPrueba = null;
      _medidasMalEscritas = false;
      _coloresEnPrueba = null;
      _limpiarAcomodo();
    });
  }

  // ── Acomodar: lo que se toca en el plano ────────────────────────────────

  /// La mesa de la hoja a la vista bajo un punto del plano, o null.
  int? _mesaEn(ArmadoSalon armado, Offset p) {
    int? mejor;
    var cerca = double.infinity;
    for (final m in armado.mesasDeHoja(_hoja)) {
      final d = (Offset(m.x, m.y) - p).distance;
      if (d <= armado.radio * 1.1 && d < cerca) {
        mejor = m.numero;
        cerca = d;
      }
    }
    return mejor;
  }

  /// Mientras se arrastra, la hoja se dibuja con la caja que tenía al apretar.
  /// Si crecía con cada paso, el dibujo se achicaba y lo agarrado corría más
  /// rápido que el puntero: el playón estirado 2 m quedaba en 3,5. Al soltar
  /// toma el tamaño que hace falta.
  ArmadoSalon _conCajaQuieta(ArmadoSalon a) {
    final caja = _cajaAlApretar;
    final h = a.hoja(_hoja);
    if (caja == null || h == null || h.caja == caja) return a;
    return a.copyWith(hojas: [
      for (final x in a.hojas) x.id == _hoja ? x.copyWith(caja: caja) : x,
    ]);
  }

  /// Cuántos píxeles de pantalla es una unidad del plano, con el zoom.
  double _pxPorUnidad(ArmadoSalon armado) {
    final hoja = armado.hoja(_hoja);
    final base =
        hoja == null ? 1.0 : EncuadrePlano.de(hoja.caja, _tamPlano).escala;
    return base * _escalaZoom;
  }

  /// El borde del playón de la hoja a la vista, si tiene manijas (el salón
  /// vacío y "A medida"; los del Canva no tienen borde).
  ContornoPlano? _contornoConManijas(ArmadoSalon armado) {
    final c = armado.hoja(_hoja)?.contorno;
    return ManijasPlano.dePlayon(c) == null ? null : c;
  }

  /// Las manijas de lo elegido: el sector o el playón. Null si no hay.
  Map<Manija, Offset>? _manijasDeLoElegido(ArmadoSalon armado) {
    final i = _sectorAcomodo;
    if (i != null && i < armado.sectores.length) {
      final s = armado.sectores[i];
      return s.hoja == _hoja ? ManijasPlano.deSector(s.caja) : null;
    }
    return _playonAcomodo
        ? ManijasPlano.dePlayon(_contornoConManijas(armado))
        : null;
  }

  /// "12 × 6 m": lo que mide el sector elegido, para escribirlo debajo.
  String? _medidaDelSector(ArmadoSalon armado) {
    final i = _sectorAcomodo;
    if (i == null || i >= armado.sectores.length) return null;
    final c = armado.sectores[i].caja;
    return '${MedirSalon.metros(armado.aMetros(c.ancho)).replaceFirst(' m', '')}'
        ' × ${MedirSalon.metros(armado.aMetros(c.alto))}';
  }

  /// La manija del medio del playón elegido, o null.
  Offset? _centroDelPlayon(ArmadoSalon armado) => _playonAcomodo
      ? ManijasPlano.centroPlayon(_contornoConManijas(armado))
      : null;

  /// Se apretó en el plano. Primero las manijas de lo elegido (pueden quedar
  /// encima de una mesa), después una mesa y un sector, que quedan elegidos y
  /// agarrados. Sobre el piso vacío se elige el playón, **sin agarrarlo**:
  /// arrastrar ahí sigue moviendo la vista con el plano acercado; para
  /// moverlo entero está la manija del medio. Con la vista previa de separar
  /// abierta no se agarra nada.
  bool _apretar(Offset p) {
    final s = _acomodo;
    if (s == null || widget.ocupado || s.previa != null) return false;
    final armado = s.actual;
    final radio = ManijasPlano.toleranciaPx / _pxPorUnidad(armado);
    final manijas = _manijasDeLoElegido(armado);
    final manija =
        manijas == null ? null : ManijasPlano.en(manijas, p, radio);
    final centro = _centroDelPlayon(armado);
    final alCentro =
        manija == null && centro != null && (centro - p).distance <= radio;
    _apretadoEn = p;
    _seMovio = false;
    if (manija != null || alCentro) {
      setState(() {
        _manijaAgarrada = manija;
        _playonEntero = alCentro;
        _cajaAlApretar = armado.hoja(_hoja)?.caja;
        _mensajeAcomodo = null;
        _confirmarDescartar = false;
        s.empezarArrastre();
      });
      return true;
    }
    final mesa = _mesaEn(armado, p);
    final sector =
        mesa != null ? null : EditarArmado.sectorEn(armado, _hoja, p.dx, p.dy);
    final contorno = _contornoConManijas(armado);
    final playon = mesa == null &&
        sector == null &&
        contorno != null &&
        contorno.contiene(p.dx, p.dy);
    setState(() {
      _mesaAcomodo = mesa;
      _sectorAcomodo = sector;
      _playonAcomodo = playon;
      _manijaAgarrada = null;
      _playonEntero = false;
      _mensajeAcomodo = null;
      _confirmarDescartar = false;
      if (mesa != null) {
        final m = armado.mesa(mesa)!;
        _desfase = p - Offset(m.x, m.y);
        _cajaAlApretar = armado.hoja(_hoja)?.caja;
        s.empezarArrastre();
      } else if (sector != null) {
        final c = armado.sectores[sector].caja;
        _desfase = p - Offset(c.x, c.y);
        _cajaAlApretar = armado.hoja(_hoja)?.caja;
        s.empezarArrastre();
      }
    });
    return mesa != null || sector != null;
  }

  void _arrastrar(Offset p) {
    final s = _acomodo;
    if (s == null || !s.arrastrando) return;
    // Un clic para elegir no es un arrastre: mientras el puntero no se aleje
    // de donde se apretó, no se corre nada. (Un temblor de un par de píxeles
    // ya alcanzaba para correr la mesa un cuarto de metro sin querer.)
    if (!_seMovio) {
      final lejos =
          (p - _apretadoEn).distance * _pxPorUnidad(_conCajaQuieta(s.actual));
      if (lejos < _recorridoMinimoPx) return;
      _seMovio = true;
    }
    final destino = p - _desfase;
    // Las manijas van por cuánto se corrió el puntero, en metros.
    final corrido = p - _apretadoEn;
    final dxM = s.actual.aMetros(corrido.dx);
    final dyM = s.actual.aMetros(corrido.dy);
    setState(() {
      final manija = _manijaAgarrada;
      final mesa = _mesaAcomodo;
      final sector = _sectorAcomodo;
      if (manija != null && sector != null) {
        s.estirarSector(sector, manija, dxM, dyM);
      } else if (manija != null && _playonAcomodo) {
        s.estirarPlayon(_hoja, manija, dxM, dyM);
      } else if (_playonEntero) {
        s.moverPlayon(_hoja, dxM, dyM);
      } else if (mesa != null) {
        s.arrastrarMesa(mesa, destino.dx, destino.dy);
      } else if (sector != null) {
        s.arrastrarSector(sector, destino.dx, destino.dy);
      }
    });
  }

  void _soltarArrastre() {
    final s = _acomodo;
    if (s == null) return;
    setState(() {
      _manijaAgarrada = null;
      _playonEntero = false;
      _cajaAlApretar = null;
      s.terminarArrastre();
    });
  }

  bool get _hayFamiliasConMesa => widget.alumnos
      .any((a) => !a.esBajaTemporal && SalonMesas.tieneNumeros(a));

  // ── Zoom ────────────────────────────────────────────────────────────────

  double get _escalaZoom => _zoom.value.getMaxScaleOnAxis();

  void _zoomear(double factor) {
    final actual = _escalaZoom;
    final nueva = (actual * factor).clamp(1.0, _zoomMaximo);
    if (nueva <= 1.001) {
      _zoom.value = Matrix4.identity();
      return;
    }
    final f = nueva / actual;
    final c = _tamPlano.center(Offset.zero);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(f, f, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1)
      ..multiply(_zoom.value);
  }

  /// Lleva la vista a una mesa: cambia de hoja si hace falta y la deja al
  /// medio, con zoom como para leer el apellido.
  void _irA(int mesa, {bool elegir = true}) {
    final m = _plano.armado.mesa(mesa);
    if (m == null) return;
    final hoja = _plano.armado.hoja(m.hoja);
    if (hoja == null) return;
    setState(() => _hoja = m.hoja);
    if (elegir) _elegirMesa(mesa);
    _acercarA(_plano.armado, mesa);
  }

  /// Deja una mesa de [armado] al medio de la vista, con zoom como para leer
  /// el apellido. No cambia de hoja ni elige nada.
  void _acercarA(ArmadoSalon armado, int mesa) {
    final m = armado.mesa(mesa);
    final hoja = m == null ? null : armado.hoja(m.hoja);
    if (m == null || hoja == null || _tamPlano.isEmpty) return;
    final punto = EncuadrePlano.de(hoja.caja, _tamPlano)
        .aPantalla(Offset(m.x, m.y));
    const escala = 2.4;
    final c = _tamPlano.center(Offset.zero);
    // Sin pasarse de los bordes: el plano no se despega de las orillas.
    final dx = (c.dx - punto.dx * escala)
        .clamp(_tamPlano.width * (1 - escala), 0.0);
    final dy = (c.dy - punto.dy * escala)
        .clamp(_tamPlano.height * (1 - escala), 0.0);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(escala, escala, 1, 1);
  }

  // ── Dibujo ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _encabezado(context),
        if (widget.ocupado)
          const Padding(
            key: Key('guardando'),
            padding: EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text('Guardando…'),
              ],
            ),
          ),
        if (_personalizando) _franjaPersonalizar(context),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _areaPlano(context)),
              SizedBox(width: 340, child: _panel(context)),
            ],
          ),
        ),
        _botones(context),
      ],
    );
  }

  /// Qué se está haciendo en Personalizar y qué hay que tocar ahora.
  Widget _franjaPersonalizar(BuildContext context) {
    final tema = Theme.of(context);
    final modos = _modos;
    final espera = _esperando;
    final alumno = espera == null ? null : _alumno(espera.alumnoId);
    final String texto;
    if (_modo == ModoPersonalizar.medidas) {
      texto = 'Los lados del playón como los da la cinta, y cuánto lugar '
          'pide cada mesa.';
    } else if (_modo == ModoPersonalizar.colores) {
      texto = 'El color de cada división, el título del plano y los textos '
          'de los sectores.';
    } else if (_modo == ModoPersonalizar.acomodar) {
      texto = _acomodo?.previa != null
          ? 'Así quedaría: APLICAR para dejarlo así, o CANCELAR.'
          : 'Arrastrá una mesa o un sector para correrlo. Tocá un sector o '
              'el piso del playón y tirá de sus manijas para cambiar lo que '
              'mide. Nada cambia hasta tocar GUARDAR EL SALÓN.';
    } else if (espera == null || alumno == null) {
      texto = 'Personalizar las mesas: tocá una mesa o buscá una familia.';
    } else {
      final quien = CambiosDeMesa.apellido(alumno);
      final unaMesa = espera.mesa;
      texto = unaMesa != null
          ? 'Tocá a dónde va la $unaMesa de $quien: una mesa vacía, o la de '
              'otra familia para cambiarla.'
          : switch (espera.que) {
        _Espera.mover => () {
            final n = CambiosDeMesa.numerosDe(alumno).length;
            return n == 1
                ? 'Tocá la mesa libre a donde va $quien.'
                : 'Tocá la primera mesa para $quien: va a esa y a las que le '
                    'siguen ($n seguidas y libres).';
          }(),
        _Espera.fijar => () {
            final n = SalonMesas.mesas(alumno);
            return 'Tocá la mesa donde empieza $quien: se le '
                '${n == 1 ? 'fija 1 mesa' : 'fijan $n mesas seguidas'}.';
          }(),
        _Espera.cambiar =>
          'Tocá una mesa de la familia con la que cambia $quien, o buscala.',
      };
    }
    return Container(
      key: const Key('franja_personalizar'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: tema.colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tema.colorScheme.primary),
      ),
      child: Row(
        children: [
          if (modos.length > 1) ...[
            SegmentedButton<ModoPersonalizar>(
              key: const Key('pestanas_personalizar'),
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final m in modos)
                  ButtonSegment(
                    value: m,
                    label: Text(m.rotulo, key: Key('pestana_${m.name}')),
                  ),
              ],
              selected: {_modo!},
              onSelectionChanged: (s) => _cambiarModo(s.first),
            ),
            const SizedBox(width: 12),
          ] else ...[
            Icon(Icons.tune, size: 18, color: tema.colorScheme.primary),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  texto,
                  key: const Key('texto_personalizar'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (_pista != null)
                  Text(
                    _pista!,
                    key: const Key('pista'),
                    style: TextStyle(color: Colors.orange.shade800),
                  ),
              ],
            ),
          ),
          if (espera != null)
            TextButton(
              key: const Key('cancelar_espera'),
              onPressed: () => setState(() {
                _esperando = null;
                _pista = null;
              }),
              child: const Text('CANCELAR'),
            )
          else
            TextButton(
              key: const Key('salir_personalizar'),
              onPressed: _salirDePersonalizar,
              child: const Text('LISTO'),
            ),
        ],
      ),
    );
  }

  /// Lo que se puede hacer con lo elegido, mientras Personalizar está
  /// prendido.
  List<Widget> _accionesDeLoElegido() {
    final acciones = widget.acciones;
    if (_modo != ModoPersonalizar.mesas || acciones == null) return const [];
    Widget boton(String clave, String texto, IconData icono, VoidCallback f) =>
        OutlinedButton.icon(
          key: Key(clave),
          onPressed: widget.ocupado ? null : f,
          icon: Icon(icono, size: 16),
          label: Text(texto),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
          ),
        );
    final botones = <Widget>[];
    final alumno = _alumno(_alumnoElegido);
    final mesa = _mesaElegida;
    if (alumno != null) {
      if (alumno.esBajaTemporal) return const [];
      final conMesa = CambiosDeMesa.numerosDe(alumno).isNotEmpty;
      final fijadas =
          _plano.config.fijadasPorAlumno[alumno.id] ?? const <int>[];
      if (conMesa) {
        botones.addAll([
          boton('accion_cambiar', 'Cambiar con otra familia', Icons.swap_horiz,
              () => _empezar(_Espera.cambiar, alumno)),
          boton('accion_mover', 'Mover a otras mesas', Icons.open_with,
              () => _empezar(_Espera.mover, alumno)),
        ]);
      } else {
        botones.add(boton(
          'accion_fijar',
          fijadas.isEmpty ? 'Fijarle mesas' : 'Fijarle otras mesas',
          Icons.lock_outline,
          () => _esperar(_Espera.fijar, alumno.id),
        ));
        if (fijadas.isNotEmpty) {
          botones.add(boton('accion_quitar_fijada', 'Quitar sus mesas fijadas',
              Icons.lock_open, () => acciones.onQuitarFijadas(alumno.id)));
        }
      }
    } else if (mesa != null) {
      final info = _plano.estado.info(mesa);
      final para = info.fijadaPara;
      if (info.libre) {
        final editar = acciones.onEditarLibre;
        if (editar != null) {
          botones.add(boton(
            'accion_editar_libre',
            info.reservada == null ? 'Es para alguien' : 'Para quién es',
            Icons.event_seat_outlined,
            () => editar(mesa),
          ));
        }
        botones.add(boton('accion_volver_a_usar', 'Volver a usarla',
            Icons.check_circle_outline, () => acciones.onVolverAUsar(mesa)));
      } else if (para != null) {
        botones.add(boton(
          'accion_quitar_fijada',
          'Quitarle las fijadas a ${para.apellido}',
          Icons.lock_open,
          () => acciones.onQuitarFijadas(para.id),
        ));
      } else if (_plano.config.fijadas.containsKey(mesa)) {
        // Fijada para una familia que ya no está: no se dibuja, pero existe.
        botones.add(boton('accion_quitar_fijada', 'Quitar la fijada',
            Icons.lock_open, () => acciones.onQuitarFijadaDeMesa(mesa)));
      } else if (info.estado == EstadoMesa.vacia) {
        botones.addAll([
          boton('accion_fijar_en_mesa', 'Fijar para una familia',
              Icons.lock_outline, () => acciones.onFijarEnMesa(mesa)),
          boton('accion_dejar_libre', 'Dejar libre', Icons.block,
              () => acciones.onDejarLibre(mesa)),
        ]);
      }
    }
    if (botones.isEmpty) return const [];
    return [
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: botones),
    ];
  }

  /// El plano con lo que se está probando: el salón a medio acomodar, o las
  /// medidas todavía sin guardar. Sin nada en prueba, es el guardado.
  ///
  /// Es para el encabezado. Decía siempre lo guardado, y quedaba "132 mesas"
  /// con la 133 ya agregada, o "Entran las 132" arriba de "8 quedan fuera del
  /// hormigón".
  PlanoDeLaFiesta get _planoVisto {
    final s = _acomodo;
    final medidas =
        _modo == ModoPersonalizar.medidas ? _medidasEnPrueba : null;
    final acomodando = s != null && (s.hayCambios || s.previa != null);
    if (!acomodando && medidas == null) return _plano;
    return PlanoDeLaFiesta.desde(
      armado: _armadoVisto,
      config: medidas == null
          ? _plano.config
          : _plano.config.copyWith(medidas: medidas),
      alumnos: widget.alumnos,
      repartos: widget.repartos,
    );
  }

  Widget _encabezado(BuildContext context) {
    final visto = _planoVisto;
    final enPrueba = !identical(visto, _plano);
    // Mientras se prueba, lo primero que hay que saber es si quedó alguna mesa
    // fuera del hormigón: "Entran las 132" (que habla de cuántas mesas hay)
    // arriba de "8 no entran en el hormigón" se leía como una contradicción.
    final fuera = enPrueba ? visto.sinLugar.fueraDelHormigon.length : 0;
    final titular = switch (fuera) {
      0 => visto.titular,
      1 => '1 mesa no entra en el hormigón',
      _ => '$fuera mesas no entran en el hormigón',
    };
    final color = fuera > 0
        ? Colors.orange.shade800
        : switch (visto.semaforo) {
            SemaforoPlano.entran => Colors.green.shade700,
            SemaforoPlano.revisar => Colors.orange.shade800,
            SemaforoPlano.faltan => Colors.red.shade700,
            SemaforoPlano.sinMesas => Colors.blueGrey.shade600,
          };
    final aproximado = visto.medidas.playon.aproximado;
    final titulo =
        (_coloresEnPrueba?.titulo ?? _plano.config.titulo ?? '').trim();
    final subtitulo =
        (_coloresEnPrueba?.subtitulo ?? _plano.config.subtitulo ?? '').trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Row(
        children: [
          if (titulo.isNotEmpty || subtitulo.isNotEmpty) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                key: const Key('titulo_del_plano'),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (titulo.isNotEmpty)
                    Text(
                      titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  if (subtitulo.isNotEmpty)
                    Text(
                      subtitulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.grey.shade700,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
          ],
          Container(
            key: const Key('titular'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              titular,
              style: TextStyle(fontWeight: FontWeight.w800, color: color),
            ),
          ),
          if (enPrueba) ...[
            const SizedBox(width: 8),
            Container(
              key: const Key('encabezado_sin_guardar'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade500),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'ASÍ QUEDARÍA · SIN GUARDAR',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
          ],
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              visto.detalle,
              key: const Key('encabezado_detalle'),
              style: TextStyle(color: Colors.grey.shade700),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (aproximado)
            Tooltip(
              message: 'Las medidas del playón se tomaron de la foto '
                  'satelital. Corregilas con cinta en Personalizar.',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.straighten, size: 16, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Text(
                    'Medidas aproximadas',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// El plano y, debajo, su barra: la regla, las hojas y el zoom. Van afuera
  /// del dibujo para no tapar ninguna mesa.
  Widget _areaPlano(BuildContext context) {
    final armado = _conCajaQuieta(_armadoVisto);
    final tema = _tema;
    final acomodando = _acomodo != null;
    const altoBarra = 48.0;
    return Padding(
      padding: const EdgeInsets.only(left: 16, bottom: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _tamPlano = Size(
            constraints.maxWidth,
            (constraints.maxHeight - altoBarra).clamp(0.0, double.infinity),
          );
          final hoja = armado.hoja(_hoja)!;
          final base = EncuadrePlano.de(hoja.caja, _tamPlano).escala;
          return Column(
            children: [
              SizedBox.fromSize(
                size: _tamPlano,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: tema.fondo,
                    child: InteractiveViewer(
                      transformationController: _zoom,
                      minScale: 1,
                      maxScale: _zoomMaximo,
                      // Mientras se arrastra una mesa, el plano se queda
                      // quieto.
                      panEnabled: !(_acomodo?.arrastrando ?? false),
                      child: AnimatedBuilder(
                        animation: _zoom,
                        builder: (context, _) => VistaPlano(
                          armado: armado,
                          hoja: _hoja,
                          tema: tema,
                          estado: _plano.estado,
                          // Sin esto, acercar no traía los apellidos ni las
                          // flechas de las familias separadas.
                          zoom: NivelDetalle.zoomQueCuenta(
                            armado.radio * base,
                            _escalaZoom,
                          ),
                          // Acomodando los números cambian de lugar: se marcan
                          // las familias cuando el salón está guardado.
                          familias: acomodando || !_marcarFamilias
                              ? null
                              : _plano.familias,
                          // Acomodando no se apaga ninguna mesa: hay que ver
                          // las vecinas.
                          resaltadas: acomodando ? const {} : _resaltadas,
                          seleccionada: acomodando ? null : _mesaElegida,
                          // En Medidas y en Colores y textos no se elige
                          // nada: el plano solo muestra cómo queda. En Acomodar
                          // se elige apretando, para poder arrastrar.
                          onTapMesa:
                              _soloMuestra || acomodando ? null : _elegirMesa,
                          mostrarMedidas: true,
                          lugares: _modo == ModoPersonalizar.medidas
                              ? _medidasEnPrueba ?? _plano.medidas
                              : widget.mostrarLugares || acomodando
                                  ? _plano.medidas
                                  : null,
                          encima: acomodando
                              ? PintorAcomodo(
                                  armado: armado,
                                  hoja: _hoja,
                                  tema: tema,
                                  mesa: _mesaAcomodo,
                                  sector: _sectorAcomodo,
                                  vecinas: _mesaAcomodo == null
                                      ? const []
                                      : EditarArmado.vecinas(
                                          armado,
                                          _mesaAcomodo!,
                                        ),
                                  pideM: _plano.medidas.lugarMesaM,
                                  manijas: _manijasDeLoElegido(armado),
                                  centroPlayon: _centroDelPlayon(armado),
                                  playon: _playonAcomodo
                                      ? _contornoConManijas(armado)
                                      : null,
                                  medidaSector: _medidaDelSector(armado),
                                  // La cruz para alinear, mientras se arrastra.
                                  cruz: _acomodo?.cruz,
                                  zoom: _zoom,
                                )
                              : null,
                          onApretar: acomodando ? _apretar : null,
                          onArrastrar: acomodando ? _arrastrar : null,
                          onSoltar: acomodando ? _soltarArrastre : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: altoBarra,
                child: Row(
                  children: [
                    AnimatedBuilder(
                      animation: _zoom,
                      builder: (context, _) => _Regla(
                        pxPorUnidad: base * _escalaZoom,
                        metrosPorUnidad: armado.metrosPorUnidad,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(width: 16),
                    if (armado.hojas.length > 1)
                      SegmentedButton<String>(
                        key: const Key('hojas'),
                        showSelectedIcon: false,
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: [
                          for (final h in armado.hojas)
                            ButtonSegment(
                              value: h.id,
                              label: Text(
                                h.titulo.isEmpty ? 'Hoja ${h.id}' : h.titulo,
                              ),
                            ),
                        ],
                        selected: {_hoja},
                        onSelectionChanged: (s) => setState(() {
                          _hoja = s.first;
                          _zoom.value = Matrix4.identity();
                          // Lo elegido y la vista previa de separar eran de
                          // la otra hoja: no se actúa sobre lo que no se ve.
                          _acomodo?.cancelarSeparar();
                          _pasoSeparar = null;
                          _alcance = 'hoja';
                          _mesaAcomodo = null;
                          _sectorAcomodo = null;
                          _playonAcomodo = false;
                        }),
                      ),
                    const Spacer(),
                    IconButton(
                      key: const Key('alejar'),
                      tooltip: 'Alejar',
                      onPressed: () => _zoomear(1 / 1.5),
                      icon: const Icon(Icons.remove),
                    ),
                    IconButton(
                      key: const Key('acercar'),
                      tooltip: 'Acercar',
                      onPressed: () => _zoomear(1.5),
                      icon: const Icon(Icons.add),
                    ),
                    TextButton(
                      key: const Key('ajustar'),
                      onPressed: () => _zoom.value = Matrix4.identity(),
                      child: const Text('AJUSTAR'),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Panel ───────────────────────────────────────────────────────────────

  /// Lo que conviene hacer después de cambiar las medidas, si el salón está
  /// armado a medida y ya no coincide con ellas.
  String? get _avisoMedidas {
    final lugar = ArmarAMedida.lugarDe(_plano.armado);
    if (lugar == null) return null;
    final guardado = _plano.medidas.lugarMesaM;
    final afuera = _plano.sinLugar.fueraDelHormigon.length;
    final partes = [
      if ((lugar - guardado).abs() > 0.005)
        'El salón está armado a ${MedirSalon.metros(lugar, decimales: 2)} '
            'entre mesas y la medida guardada es '
            '${MedirSalon.metros(guardado, decimales: 2)}.',
      if (afuera > 0)
        afuera == 1
            ? 'Hay 1 mesa que no entra en el hormigón.'
            : 'Hay $afuera mesas que no entran en el hormigón.',
    ];
    if (partes.isEmpty) return null;
    partes.add(_hayFamiliasConMesa
        ? 'Ya hay familias con mesa: el salón no se arma de nuevo, se '
            'acomoda a mano.'
        : 'Para armarlo de nuevo con estas medidas: ESTILO Y ARMADO → '
            'A medida del playón.');
    return partes.join(' ');
  }

  Widget _panelMedidas() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
        child: PanelMedidas(
          medidas: _plano.medidas,
          mesasNecesarias: _plano.mesasNecesarias,
          ocupado: widget.ocupado,
          bordeAMano: !ArmarAMedida.esParejo(_plano.armado),
          onProbar: (m) => setState(() {
            _medidasEnPrueba = m;
            if (m == null) _pista = null;
          }),
          onMalEscrito: (mal) {
            if (mal != _medidasMalEscritas) {
              setState(() => _medidasMalEscritas = mal);
            }
          },
          onGuardar: (m) {
            setState(() => _pista = null);
            widget.acciones?.onGuardarMedidas?.call(m, _plano.medidas);
          },
          aviso: _avisoMedidas,
          // El botón se llama como la pantalla que abre.
          textoAccionAviso: 'ESTILO Y ARMADO',
          onAccionAviso: _hayFamiliasConMesa || widget.onEstiloYArmado == null
              ? null
              : _siNoHayPendiente(widget.onRearmar ?? widget.onEstiloYArmado!),
        ),
      );

  /// Las divisiones de la fiesta, para elegirles el color: primero las de la
  /// leyenda (las que ya tienen mesa), en su orden, y después las demás.
  List<DivisionParaColor> get _divisionesParaColor {
    final estado = _plano.estado;
    final nombres = Divisiones.nombres(
      widget.alumnos.where((a) => !a.esBajaTemporal),
    );
    final resto = Divisiones.ordenNatural(
      nombres.keys.where((k) => k.isNotEmpty && !estado.divisiones.contains(k)),
    );
    return [
      for (final (i, k) in estado.divisiones.indexed)
        (clave: k, nombre: estado.nombresDivision[k] ?? k, lugar: i),
      for (final k in resto) (clave: k, nombre: nombres[k] ?? k, lugar: null),
    ];
  }

  Widget _panelColores() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
        child: PanelColoresTextos(
          estilo: widget.estilo,
          divisiones: _divisionesParaColor,
          config: _plano.config,
          sectores: _plano.armado.sectores,
          variasHojas: _plano.armado.hojas.length > 1,
          ocupado: widget.ocupado,
          onProbar: (c) => setState(() {
            _coloresEnPrueba = c;
            if (c == null) _pista = null;
          }),
          onGuardar: (c) {
            setState(() => _pista = null);
            widget.acciones?.onGuardarColoresYTextos?.call(c, _plano.config);
          },
        ),
      );

  /// Después de ACOMODAR o VACIAR, lo que se pierde al guardar: las mesas
  /// fijadas y las libres van por número, y los números quedaron en otro
  /// lugar. Se dice antes, con los nombres; con Deshacer no se pierde.
  AvisoAcomodo? _quitaFijadasYLibres(SesionAcomodo s) {
    final config = _plano.config;
    if (!s.rehecho || (config.fijadas.isEmpty && config.libres.isEmpty)) {
      return null;
    }
    final apellidos = <String>[
      for (final f in config.fijadas.values) _apellidoDe(f.alumnoId),
    ];
    final libres = config.libres.keys.toList()..sort();
    final partes = [
      if (apellidos.isNotEmpty)
        '${apellidos.length == 1 ? 'la mesa fijada para' : 'las mesas fijadas para'} '
            '${apellidos.join(', ')}',
      if (libres.isNotEmpty)
        '${libres.length == 1 ? 'la mesa libre' : 'las mesas libres'} '
            '(${libres.join(', ')})',
    ];
    return AvisoAcomodo(
      'Al guardar se quitan ${partes.join(' y ')}: con las mesas acomodadas '
      'de nuevo quedaron en otro lugar.',
    );
  }

  String _apellidoDe(String alumnoId) {
    for (final a in widget.alumnos) {
      if (a.id == alumnoId) return CambiosDeMesa.apellido(a);
    }
    return 'una familia';
  }

  Widget _panelAcomodar() {
    final s = _acomodo!;
    final armado = s.actual;
    final cantidad = _plano.mesasNecesarias;
    final numeroElegido = _mesaAcomodo;
    final mesa = numeroElegido == null ? null : armado.mesa(numeroElegido);
    final indice = _sectorAcomodo;
    final sector = indice != null && indice < armado.sectores.length
        ? armado.sectores[indice]
        : null;
    final alcances = EditarArmado.alcances(
      armado,
      _hoja,
      bloques: _plano.config.bloques,
      nombres: _plano.estado.nombresDivision,
    );
    final alcance = alcances.any((a) => a.clave == _alcance)
        ? _alcance
        : alcances.isEmpty
            ? 'hoja'
            : alcances.first.clave;
    final numeros = alcances
            .where((a) => a.clave == alcance)
            .map((a) => a.numeros)
            .firstOrNull ??
        const <int>{};
    final paso = _pasoSeparar ??
        EditarArmado.pasoDe(armado, numeros) ??
        _plano.medidas.lugarMesaM;

    String nombreDe(SectorPlano x) => x.texto.trim().isEmpty
        ? PanelColoresTextos.rotuloDe(x.tipo)
        : x.texto.trim();
    String medida(List<double> lados) => [
          for (final (i, m) in lados.indexed)
            i == lados.length - 1
                ? MedirSalon.metros(m)
                : MedirSalon.metros(m).replaceFirst(' m', ''),
        ].join(' × ');
    // El playón de la hoja a la vista: frente, fondo y profundidad.
    final contorno = _contornoConManijas(armado);
    final medidaPlayon = contorno == null
        ? null
        : () {
            final p = contorno.puntos;
            return medida([
              armado.aMetros(p[1].x - p[0].x),
              armado.aMetros(p[2].x - p[3].x),
              armado.aMetros(p[3].y - p[0].y),
            ]);
          }();
    final playonElegido = _playonAcomodo && contorno != null;

    String? seleccion;
    String? detalle;
    if (mesa != null) {
      seleccion = [
        'Mesa ${mesa.numero}',
        s.enUso[mesa.numero] ?? 'vacía',
        if (mesa.pasto) 'en el pasto',
      ].join(' · ');
      final vecinas = EditarArmado.vecinas(armado, mesa.numero);
      if (vecinas.isNotEmpty) {
        detalle = 'A ${[
          for (final v in vecinas)
            '${MedirSalon.metros(v.metros, decimales: 2)} de la ${v.numero}',
        ].join(', ')}.';
      }
    } else if (sector != null) {
      seleccion = 'Sector: ${nombreDe(sector)}';
      detalle = 'Las manijas lo estiran de a medio metro; agarrado del medio, '
          'se mueve.';
    } else if (playonElegido) {
      seleccion = 'Playón · $medidaPlayon';
      detalle = 'Una esquina o un lado lo estira de a medio metro; la manija '
          'del medio lo mueve entero. Las medidas con cinta, en Medidas.';
    }

    void hecho(String? mensaje) {
      _mensajeAcomodo = mensaje;
      _confirmarDescartar = false;
      _pista = null;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
      child: PanelAcomodar(
        seleccion: seleccion,
        detalle: detalle,
        mensaje: _mensajeAcomodo,
        onAgregar: () {
          late final int n;
          setState(() {
            n = s.agregar(_hoja, cerca: _mesaAcomodo);
            _mesaAcomodo = n;
            _sectorAcomodo = null;
            _playonAcomodo = false;
            hecho('Mesa $n agregada: arrastrala a su lugar.');
          });
          // Con el plano acercado, la mesa nueva podía caer fuera de lo que
          // se ve: la vista va a ella.
          if (_escalaZoom > 1.01) _acercarA(s.actual, n);
        },
        onSacar: mesa == null
            ? null
            : () => setState(() {
                  final problema = s.sacar(mesa.numero);
                  if (problema == null) _mesaAcomodo = null;
                  hecho(problema ?? 'Mesa ${mesa.numero} sacada.');
                }),
        onPasto: mesa == null
            ? null
            : () => setState(() {
                  s.cambiarPasto(mesa.numero);
                  hecho(null);
                }),
        mesaEnPasto: mesa?.pasto ?? false,
        onDeshacer: s.puedeDeshacer
            ? () => setState(() {
                  s.deshacer();
                  _pasoSeparar = null;
                  final n = _mesaAcomodo;
                  if (n != null && !s.actual.existe(n)) _mesaAcomodo = null;
                  final i = _sectorAcomodo;
                  if (i != null && i >= s.actual.sectores.length) {
                    _sectorAcomodo = null;
                  }
                  hecho(null);
                })
            : null,
        onAgregarSector: (tipo) => setState(() {
          _sectorAcomodo = s.agregarSector(
            _hoja,
            tipo,
            texto: PanelColoresTextos.rotuloDe(tipo),
          );
          _mesaAcomodo = null;
          _playonAcomodo = false;
          hecho('Sector agregado arriba a la izquierda: arrastralo a su '
              'lugar. El texto se cambia en Colores y textos.');
        }),
        onSacarSector: sector == null
            ? null
            : () => setState(() {
                  s.sacarSector(indice!);
                  _sectorAcomodo = null;
                  hecho(null);
                }),
        textoAcomodar: '${armado.mesas.isEmpty ? 'ACOMODAR LAS MESAS' : 'ACOMODAR OTRA VEZ'}'
            ' ($cantidad)',
        motivoSinAcomodar: s.motivoSinAcomodar(cantidad),
        onAcomodar: () => setState(() {
          final habia = armado.mesas.isNotEmpty;
          final r = s.acomodar(
            cantidad,
            lugarM: s.lugarDeLaBarra ?? _plano.medidas.lugarMesaM,
          );
          _mesaAcomodo = null;
          _sectorAcomodo = null;
          _playonAcomodo = false;
          _pasoSeparar = null;
          if (r == null) return;
          hecho(r.faltan > 0
              ? 'Entraron ${r.puestas} de ${r.pedidas}: '
                  '${r.faltan == 1 ? 'falta 1' : 'faltan ${r.faltan}'}. '
                  'Agrandá el playón, achicá un sector o juntá más.'
              : '${r.puestas == 1 ? 'Se acomodó la mesa' : 'Se acomodaron las ${r.puestas} mesas'}'
                  '${habia ? ' de nuevo: lo corrido a mano vuelve con Deshacer' : ''}. '
                  'Todavía no se guardó.');
        }),
        fin: s.fin,
        finDeLaMemoria: s.finDeLaMemoria,
        motivoSinFin: s.motivoSinFin,
        onFin: (f) => setState(() {
          s.elegirFin(f);
          _confirmarDescartar = false;
          hecho(s.faltaOrdenar
              ? '${switch (f) {
                  FinNumeracion.escenario =>
                    'La numeración termina junto al escenario',
                  FinNumeracion.fondo => 'La numeración termina al fondo',
                  FinNumeracion.filas =>
                    'La numeración va fila por fila, cruzando la pasarela',
                }}: los números cambian al guardar. Ninguna mesa se mueve.'
              : null);
        }),
        motivoSinVaciar: s.motivoSinVaciar,
        onVaciar: () => setState(() {
          final problema = s.vaciar();
          _mesaAcomodo = null;
          _sectorAcomodo = null;
          _pasoSeparar = null;
          hecho(problema ??
              'El salón quedó sin mesas y el espacio, como lo armaste. Todavía '
                  'no se guardó: se puede deshacer.');
        }),
        espacio: [
          if (medidaPlayon != null)
            ItemEspacio(
              clave: 'playon',
              nombre: 'Playón',
              medida: medidaPlayon,
              elegido: playonElegido,
            ),
          for (final (i, x) in armado.sectores.indexed)
            if (x.hoja == _hoja)
              ItemEspacio(
                clave: 'sector_$i',
                nombre: nombreDe(x),
                medida: medida([
                  armado.aMetros(x.caja.ancho),
                  armado.aMetros(x.caja.alto),
                ]),
                elegido: indice == i,
              ),
        ],
        onElegirEspacio: (clave) => setState(() {
          _mesaAcomodo = null;
          _playonAcomodo = clave == 'playon';
          _sectorAcomodo = clave.startsWith('sector_')
              ? int.tryParse(clave.substring('sector_'.length))
              : null;
          hecho(null);
        }),
        indiceSector: indice,
        medidaSector: sector == null
            ? null
            : (
                ancho: armado.aMetros(sector.caja.ancho),
                fondo: armado.aMetros(sector.caja.alto),
              ),
        onMedidaSector: sector == null
            ? null
            : (ancho, fondo) => setState(() {
                  s.tamanoSector(indice!, anchoM: ancho, altoM: fondo);
                  hecho(null);
                }),
        motivoSinPredio: widget.acciones?.onGuardarComoPredio == null
            ? kSoloEnModoJefe
            : PrediosDelSalon.problemaDelSalon(armado),
        onGuardarPredio: () {
          setState(() => hecho(null));
          widget.acciones?.onGuardarComoPredio?.call(s.base, s.actual);
        },
        barraReacomoda: s.barraReacomoda,
        motivoEstira: s.haySorteo
            ? 'Ya hay familias con mesa: se estira sin cambiar ninguna mesa.'
            : 'Este armado del Canva se estira sin cambiar ninguna mesa.',
        lugarBarra: _pasoSeparar ?? s.lugarDeLaBarra ?? s.distanciaDelSalon,
        textoBarra: _pasoSeparar == null && s.lugarDeLaBarra == null
            ? null
            : cantidad > armado.mesas.length
                ? '${cantidad - armado.mesas.length == 1 ? 'Falta 1' : 'Faltan ${cantidad - armado.mesas.length}'}: '
                    'bajá la distancia, agrandá el playón o achicá un sector.'
                : 'Entran las $cantidad.',
        faltanEnBarra: cantidad > armado.mesas.length,
        onLugar: (v) => setState(() {
          _pasoSeparar = v;
          _mesaAcomodo = null;
          _sectorAcomodo = null;
          _playonAcomodo = false;
          _confirmarDescartar = false;
          final ahora = DateTime.now();
          final ultima = _ultimaBarra;
          if (ultima == null ||
              ahora.difference(ultima) >= const Duration(milliseconds: 50)) {
            _ultimaBarra = ahora;
            s.moverLaBarra(cantidad, v);
          }
        }),
        onSoltarLugar: (v) => setState(() {
          // La última posición: la pudo saltear el límite de cada 50 ms.
          s.moverLaBarra(cantidad, v);
          s.soltarLaBarra();
          _pasoSeparar = null;
          _ultimaBarra = null;
          hecho('Las mesas se acomodaron a ${MedirSalon.metros(v, decimales: 2)}: '
              'lo corrido a mano vuelve con Deshacer. Todavía no se guardó.');
        }),
        alcances: alcances,
        alcance: alcance,
        onAlcance: (v) => setState(() {
          _alcance = v;
          _pasoSeparar = null;
          s.cancelarSeparar();
        }),
        paso: paso,
        onPaso: (v) => setState(() {
          _pasoSeparar = v;
          _confirmarDescartar = false;
          s.probarSeparar(
            numeros,
            v,
            sillasExtraDe: (n) => _plano.estado.info(n).sillasExtra,
          );
        }),
        textoPrevia: s.previa?.texto,
        previaEntra: s.previa?.entra ?? true,
        previaSePuede: s.previa?.sePuede ?? true,
        onAplicar: () => setState(() {
          s.aplicarSeparar();
          _pasoSeparar = null;
          hecho(null);
        }),
        onCancelar: () => setState(() {
          s.cancelarSeparar();
          _pasoSeparar = null;
        }),
        bloqueos: s.bloqueosConMesas,
        avisos: [
          ?_quitaFijadasYLibres(s),
          ...s.avisosConMesas((n) => _plano.estado.info(n).sillasExtra),
        ],
        onAviso: _irAlAviso,
        motivoSinOriginal: s.motivoSinOriginal,
        onOriginal: () => setState(() {
          final problema = s.volverAlOriginal();
          _mesaAcomodo = null;
          _sectorAcomodo = null;
          _pasoSeparar = null;
          hecho(problema ??
              'Volvió el armado original. Todavía no se guardó: se puede '
                  'deshacer.');
        }),
        hayCambios: s.hayCambios,
        puedeGuardar: s.puedeGuardar,
        ocupado: widget.ocupado,
        confirmarDescartar: _confirmarDescartar,
        onGuardar: () {
          setState(() => _pista = null);
          widget.acciones?.onGuardarArmado
              ?.call(
                s.base,
                s.actual,
                s.enUsoAlEmpezar,
                s.rehecho,
                s.lugarDeLaBarra,
                s.fin,
                s.finEl,
              );
        },
        // Descartar se lleva todo lo acomodado: se pide dos veces, y aun así
        // se puede deshacer (un doble clic no pierde una hora de trabajo).
        onDescartar: () => setState(() {
          if (!_confirmarDescartar) {
            _confirmarDescartar = true;
            return;
          }
          // Si el salón guardado es otro (cambió mientras se acomodaba), se
          // arranca desde ese: ahí lo de antes ya no se puede traer de vuelta.
          final otroSalon = !identical(s.base, _plano.armado);
          s.descartar();
          _mesaAcomodo = null;
          _sectorAcomodo = null;
          _pasoSeparar = null;
          hecho(otroSalon
              ? null
              : 'Volvió el salón guardado. Con Deshacer vuelve lo que habías '
                  'acomodado.');
          if (otroSalon) _acomodo = _nuevaSesion();
        }),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    if (_modo == ModoPersonalizar.acomodar) return _panelAcomodar();
    if (_modo == ModoPersonalizar.medidas) return _panelMedidas();
    if (_modo == ModoPersonalizar.colores) return _panelColores();
    final consulta = _busqueda.text.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('buscar'),
            controller: _busqueda,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              hintText: 'Buscar familia o mesa',
              border: const OutlineInputBorder(),
              suffixIcon: consulta.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Borrar',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_busqueda.clear),
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              children: consulta.isNotEmpty
                  ? _resultados(consulta)
                  : [
                      ..._elegido(context),
                      ..._leyenda(context),
                      ..._avisos(context),
                    ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _resultados(String consulta) {
    final numero = int.tryParse(consulta);
    final familias = [
      for (final a in widget.alumnos)
        if (!a.esBajaTemporal &&
            coincideTextoBusqueda(
              [a.nombreAlumno, a.cursoDivision, a.numeroMesa],
              consulta,
            ))
          a,
    ];
    return [
      if (numero != null && _plano.armado.existe(numero))
        ListTile(
          key: Key('resultado_mesa_$numero'),
          dense: true,
          leading: const Icon(Icons.table_restaurant_outlined),
          title: Text('Mesa $numero'),
          subtitle: Text(_estadoDeMesa(numero)),
          onTap: () {
            setState(_busqueda.clear);
            // Mientras se espera un toque en el plano, el buscador solo lleva
            // la vista: el lugar se elige tocando la mesa.
            _irA(numero, elegir: _esperando == null);
          },
        ),
      for (final a in familias.take(30))
        ListTile(
          key: Key('resultado_${a.id}'),
          dense: true,
          leading: const Icon(Icons.groups_outlined),
          title: Text(a.nombreAlumno),
          subtitle: Text([
            if ((a.cursoDivision ?? '').trim().isNotEmpty) a.cursoDivision!.trim(),
            SalonMesas.tieneNumeros(a)
                ? 'Mesa ${SalonMesas.textoMesas(a)}'
                : 'Todavía sin mesa',
          ].join(' · ')),
          onTap: () => _elegirFamilia(a.id),
        ),
      if (familias.isEmpty && (numero == null || !_plano.armado.existe(numero)))
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'No hay ninguna familia ni mesa con "$consulta".',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ),
    ];
  }

  String _estadoDeMesa(int numero) {
    final info = _plano.estado.info(numero);
    final pasto = _plano.armado.pasto.contains(numero) ? ' · en el pasto' : '';
    final base = switch (info.estado) {
      EstadoMesa.vacia => 'Vacía',
      EstadoMesa.ocupada => info.ocupante?.nombre ?? 'Ocupada',
      EstadoMesa.libre => info.reservada == null
          ? 'Se dejó libre: el sorteo no la da'
          : 'Reservada para ${info.reservada}: el sorteo no la da',
      EstadoMesa.fijada => 'Fijada para ${info.fijadaPara?.nombre ?? ''}',
      EstadoMesa.conflicto => 'Hay que revisarla',
    };
    return '$base$pasto';
  }

  List<Widget> _elegido(BuildContext context) {
    final mesa = _mesaElegida;
    final alumno = _alumno(_alumnoElegido);
    if (mesa == null && alumno == null) return const [];
    final tema = Theme.of(context);
    final List<Widget> renglones;
    final String titulo;
    if (alumno != null) {
      titulo = alumno.nombreAlumno;
      final ocupante = _ocupante(alumno.id);
      final division = (alumno.cursoDivision ?? '').trim();
      final personas = SalonMesas.ocupacion(alumno).personas;
      renglones = [
        Text([
          division.isEmpty ? Divisiones.sinDivision : division,
          personas == 1 ? '1 persona' : '$personas personas',
        ].join(' · ')),
        const SizedBox(height: 6),
        if (alumno.esBajaTemporal &&
            (alumno.numeroMesa ?? '').trim().isNotEmpty) ...[
          Text(
            'Está de baja y conserva su mesa: el sorteo no se la da a nadie. '
            'Si no vuelve, liberá sus mesas desde acá.',
            style: TextStyle(color: Colors.orange.shade800),
          ),
          _liberarEnLaTarjeta(alumno.id),
        ] else if (alumno.esBajaTemporal)
          Text(
            'Está de baja y no tiene mesa. Si vuelve, se le da mesa con DAR '
            'MESA.',
            style: TextStyle(color: Colors.orange.shade800),
          ),
        if (ocupante == null) ...[
          Text(
            'Todavía sin mesa. Le '
            '${SalonMesas.mesas(alumno) == 1 ? 'corresponde 1' : 'corresponden ${SalonMesas.mesas(alumno)}'}.',
          ),
          if (_plano.config.fijadasPorAlumno[alumno.id] case final fijadas?)
            Text(
              'Tiene fijada${fijadas.length == 1 ? '' : 's'} '
              '${CambiosDeMesa.textoMesas(fijadas)}.',
              key: const Key('fijadas_de_la_familia'),
            ),
        ] else
          for (final n in ocupante.numeros)
            // La adicional "a confirmar" (6.9.2) no dice sus sillas: dice
            // que falta confirmarla, y al jefe le deja cobrarla o anularla.
            if (_plano.aConfirmar[n] case final x? when x.alumnoId == alumno.id)
              _aConfirmarEnLaTarjeta(alumno.id, n, x.adicional)
            else
              Text(
                'Mesa $n: '
                '${SalonMesas.sillasPorMesa + (ocupante.sillasExtraPorMesa[n] ?? 0)} sillas'
                '${_plano.armado.existe(n) ? '' : ' (no está en este armado)'}',
                key: Key('sillas_mesa_$n'),
              ),
        // Lo mismo que dice la planilla del sorteo de su mesa principal.
        if (ocupante != null)
          if (PlanillaSorteo.fila(
                alumno,
                repartoElegido: widget.repartos[alumno.id],
              ).ocupacionPrincipal
              case final ocupacion?) ...[
            const SizedBox(height: 4),
            Text(
              'En la principal: $ocupacion',
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
      ];
    } else {
      titulo = 'Mesa $mesa';
      final info = _plano.estado.info(mesa!);
      final motivo = info.libre
          ? _plano.config.libres[mesa]?.motivo
          : _plano.config.fijadas[mesa]?.motivo;
      // Una reservada ("Reservada para Profes: …") dice quiénes se sientan, no
      // el motivo: para quién es ya lo dice el renglón de arriba.
      final reserva = info.libre ? ReservaDeMesa.deMotivo(motivo) : null;
      renglones = [
        Text(_estadoDeMesa(mesa)),
        if (reserva != null) ...[
          if (reserva.quienes.isEmpty)
            Text(
              'Todavía sin los nombres de quienes se sientan.',
              style: TextStyle(color: Colors.grey.shade700),
            )
          else ...[
            const SizedBox(height: 4),
            Text(
              reserva.quienes.length == 1
                  ? 'Se sienta:'
                  : 'Se sientan (${reserva.quienes.length}):',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final n in reserva.quienes)
              Text(n, key: Key('reservada_quien_$n')),
          ],
        ] else if (motivo != null && motivo.trim().isNotEmpty)
          Text('Motivo: ${motivo.trim()}'),
      ];
    }
    return [
      Container(
        key: const Key('elegido'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
        decoration: BoxDecoration(
          border: Border.all(color: tema.colorScheme.primary, width: 1.5),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    titulo,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  key: const Key('soltar'),
                  tooltip: 'Quitar la selección',
                  visualDensity: VisualDensity.compact,
                  onPressed: _soltar,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            ...renglones,
            ..._accionesDeLoElegido(),
          ],
        ),
      ),
    ];
  }

  /// Una mesa adicional "a confirmar", en la tarjeta de su familia (6.9.2).
  ///
  /// Para cualquiera dice solo eso, sin una palabra de plata. **En modo jefe**
  /// dice cuánto falta y deja cobrarla (con el cobro de siempre) o anularla;
  /// con algo pagado, esa noche no se anula. Sin modo jefe los dos botones se
  /// ven apagados, con el motivo: si no estuvieran, nadie sabría a quién
  /// pedírselo.
  /// LIBERAR SUS MESAS (6.9.13), para una familia de baja que conserva mesas.
  /// Sin modo jefe se ve apagado, con el motivo: si desapareciera, el operario
  /// no sabría que existe.
  Widget _liberarEnLaTarjeta(String alumnoId) {
    final liberar = widget.acciones?.onLiberarDeBaja;
    final libre = !widget.ocupado && _esperando == null;
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            key: const Key('liberar_de_baja'),
            onPressed:
                libre && liberar != null ? () => liberar(alumnoId) : null,
            icon: const Icon(Icons.event_busy_outlined, size: 16),
            label: const Text('LIBERAR SUS MESAS'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              foregroundColor: Colors.red.shade700,
            ),
          ),
          if (widget.soloJefe) ...[
            const SizedBox(height: 4),
            Text(
              kSoloEnModoJefe,
              key: const Key('motivo_liberar_de_baja'),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
        ],
      ),
    );
  }

  Widget _aConfirmarEnLaTarjeta(
    String alumnoId,
    int mesa,
    AdicionalAConfirmar x,
  ) {
    final acciones = widget.acciones;
    final cobrar = acciones?.onCobrarAConfirmar;
    final anular = acciones?.onAnularAConfirmar;
    final libre = !widget.ocupado && _esperando == null;
    final gris = Colors.grey.shade700;
    final motivo = widget.soloJefe
        ? kSoloEnModoJefe
        : x.sePuedeAnular
            ? null
            : textoNoSeAnula(x);
    Widget boton(String clave, String texto, IconData icono, VoidCallback? f) =>
        OutlinedButton.icon(
          key: Key(clave),
          onPressed: libre ? f : null,
          icon: Icon(icono, size: 16),
          label: Text(texto),
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
          ),
        );
    return Container(
      key: Key('a_confirmar_$mesa'),
      margin: const EdgeInsets.only(top: 4, right: 8),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule, size: 16, color: gris),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Mesa adicional $mesa · a confirmar',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (!widget.soloJefe)
            Text(
              'A pagar: ${pesos(x.aPagar)}',
              key: Key('a_pagar_$mesa'),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              boton(
                'cobrar_a_confirmar_$mesa',
                'COBRAR',
                Icons.payments_outlined,
                cobrar == null ? null : () => cobrar(alumnoId),
              ),
              boton(
                'anular_a_confirmar_$mesa',
                'ANULAR',
                Icons.block,
                anular == null || !x.sePuedeAnular
                    ? null
                    : () => anular(alumnoId, mesa),
              ),
            ],
          ),
          if (motivo != null) ...[
            const SizedBox(height: 4),
            Text(
              motivo,
              key: Key('motivo_a_confirmar_$mesa'),
              style: TextStyle(fontSize: 12, color: gris),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _leyenda(BuildContext context) {
    final estado = _plano.estado;
    if (estado.divisiones.isEmpty && !estado.haySinDivision) return const [];
    final tema = _tema;
    final mesasDe = <int?, int>{};
    for (final i in estado.mesas) {
      if (i.ocupantes.isEmpty) continue;
      mesasDe[i.division] = (mesasDe[i.division] ?? 0) + 1;
    }
    Widget renglon(Color color, String nombre, int mesas) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.black26),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(nombre)),
              Text(
                mesas == 1 ? '1 mesa' : '$mesas mesas',
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ),
        );
    return [
      const _TituloSeccion('Divisiones'),
      for (final (i, clave) in estado.divisiones.indexed)
        renglon(
          tema.colorDivision(i),
          estado.nombresDivision[clave] ?? clave,
          mesasDe[i] ?? 0,
        ),
      if (estado.haySinDivision)
        renglon(tema.mesaBorde, Divisiones.sinDivision, mesasDe[null] ?? 0),
      if (_plano.familias.hayAlguna) ...[
        CheckboxListTile(
          key: const Key('familias_adicional'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _marcarFamilias,
          onChanged: (v) => setState(() => _marcarFamilias = v ?? true),
          title: const Text('Familias con adicional'),
        ),
        if (_marcarFamilias && _plano.familias.hayJuntas)
          _RenglonMarca(
            key: const Key('leyenda_juntas'),
            separada: false,
            texto: 'Juntas: las une una línea',
          ),
        if (_marcarFamilias && _plano.familias.haySeparadas)
          _RenglonMarca(
            key: const Key('leyenda_separadas'),
            separada: true,
            texto: 'Separadas: aro punteado y la otra mesa',
          ),
      ],
      // Las adicionales "a confirmar" (6.9.2): qué quiere decir el relojito, y
      // cuántas hay. Cada toque lleva a la siguiente.
      if (_plano.aConfirmar.isNotEmpty)
        InkWell(
          key: const Key('leyenda_a_confirmar'),
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            final mesas = _plano.aConfirmar.keys.toList()..sort();
            // Esperando un toque en el plano, solo lleva la vista.
            _irA(
              mesas[_aConfirmarVista++ % mesas.length],
              elegir: _esperando == null,
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Icon(
                    Icons.schedule,
                    size: 15,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _plano.aConfirmar.length == 1
                        ? 'A confirmar: 1 mesa adicional'
                        : 'A confirmar: ${_plano.aConfirmar.length} mesas '
                            'adicionales',
                  ),
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 12),
    ];
  }

  List<Widget> _avisos(BuildContext context) {
    final avisos = _plano.avisos;
    if (avisos.isEmpty) return const [];
    return [
      _TituloSeccion(avisos.length == 1 ? 'Aviso' : 'Avisos (${avisos.length})'),
      for (final (i, a) in avisos.indexed)
        InkWell(
          key: Key('aviso_$i'),
          borderRadius: BorderRadius.circular(8),
          onTap: a.mesa == null
              ? null
              : () => _irA(a.mesa!, elegir: _esperando == null),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  a.grave ? Icons.error_outline : Icons.info_outline,
                  size: 18,
                  color: a.grave ? Colors.red.shade700 : Colors.orange.shade800,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(a.texto)),
                if (a.mesa != null)
                  Icon(Icons.chevron_right, size: 18, color: Colors.grey.shade500),
              ],
            ),
          ),
        ),
    ];
  }

  // ── Botones ─────────────────────────────────────────────────────────────

  Widget _botones(BuildContext context) {
    Widget boton(
      Key key,
      String texto,
      IconData icono,
      VoidCallback accion, {
      bool principal = false,
    }) =>
        Padding(
          padding: const EdgeInsets.only(right: 10),
          // Mientras se guarda quedan a la vista, apagados: si desaparecieran,
          // los demás se correrían de lugar en cada cambio.
          child: principal
              ? FilledButton.icon(
                  key: key,
                  onPressed: widget.ocupado ? null : accion,
                  icon: Icon(icono, size: 18),
                  label: Text(texto),
                )
              : OutlinedButton.icon(
                  key: key,
                  onPressed: widget.ocupado ? null : accion,
                  icon: Icon(icono, size: 18),
                  label: Text(texto),
                ),
        );
    // Sin modo jefe, lo que cambia el salón queda a la vista y apagado: si
    // desapareciera, el operario no sabría que existe ni a quién pedírselo.
    Widget apagado(
      Key key,
      String texto,
      IconData icono, {
      bool principal = false,
    }) =>
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Tooltip(
            message: kSoloEnModoJefe,
            child: principal
                ? FilledButton.icon(
                    key: key,
                    onPressed: null,
                    icon: Icon(icono, size: 18),
                    label: Text(texto),
                  )
                : OutlinedButton.icon(
                    key: key,
                    onPressed: null,
                    icon: Icon(icono, size: 18),
                    label: Text(texto),
                  ),
          ),
        );
    final sinArmar = widget.soloJefe && widget.onEstiloYArmado == null;
    final sinPersonalizar = widget.soloJefe && widget.acciones == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Row(
        children: [
          if (widget.onEstiloYArmado != null)
            boton(
              const Key('estilo_y_armado'),
              'ESTILO Y ARMADO',
              Icons.dashboard_customize_outlined,
              _siNoHayPendiente(widget.onEstiloYArmado!),
              principal: true,
            )
          else if (sinArmar)
            apagado(
              const Key('estilo_y_armado'),
              'ESTILO Y ARMADO',
              Icons.dashboard_customize_outlined,
              principal: true,
            ),
          if (widget.acciones != null)
            boton(
              const Key('personalizar'),
              _personalizando ? 'SALIR DE PERSONALIZAR' : 'PERSONALIZAR',
              Icons.tune,
              () => _personalizando
                  ? _salirDePersonalizar()
                  : setState(() => _modo = ModoPersonalizar.mesas),
            )
          else if (sinPersonalizar)
            apagado(const Key('personalizar'), 'PERSONALIZAR', Icons.tune),
          if (widget.onImprimir != null)
            boton(
              const Key('imprimir'),
              'IMPRIMIR',
              Icons.print_rounded,
              _siNoHayPendiente(widget.onImprimir!),
            ),
          if (widget.onHistorial != null)
            boton(
              const Key('historial'),
              'HISTORIAL',
              Icons.history,
              _siNoHayPendiente(widget.onHistorial!),
            ),
          if (sinArmar || sinPersonalizar)
            Flexible(
              child: Text(
                'Armar y personalizar el plano: solo en modo jefe.',
                key: const Key('motivo_solo_jefe'),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            ),
          if (widget.aviso != null) Expanded(child: _avisoDelPie(widget.aviso!)),
        ],
      ),
    );
  }

  /// Lo último que pasó, en el lugar que sobra a la derecha de los botones.
  Widget _avisoDelPie(AvisoDelPlano aviso) {
    final color =
        aviso.esError ? Colors.red.shade700 : Colors.green.shade800;
    return Row(
      key: const Key('aviso_del_pie'),
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Icon(
          aviso.esError ? Icons.error_outline : Icons.check_circle_outline,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Tooltip(
            // Entero, por si el lugar no alcanzó; y el error tal cual vino.
            message: aviso.detalle == null
                ? aviso.texto
                : '${aviso.texto}\n${aviso.detalle}',
            child: Text(
              aviso.texto,
              key: const Key('aviso_del_pie_texto'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        if (aviso.accion != null)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: TextButton(
              key: const Key('aviso_del_pie_accion'),
              onPressed: aviso.onAccion,
              child: Text(aviso.accion!),
            ),
          ),
      ],
    );
  }
}

class _TituloSeccion extends StatelessWidget {
  final String texto;

  const _TituloSeccion(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          texto.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: Colors.grey.shade600,
          ),
        ),
      );
}

/// La regla en metros, debajo del plano: sigue al zoom.
class _Regla extends StatelessWidget {
  final double pxPorUnidad;
  final double metrosPorUnidad;
  final Color color;

  const _Regla({
    required this.pxPorUnidad,
    required this.metrosPorUnidad,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final r = MedirSalon.reglaPara(pxPorUnidad, metrosPorUnidad);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: r.px,
            height: 7,
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: color, width: 2),
                right: BorderSide(color: color, width: 2),
                bottom: BorderSide(color: color, width: 2),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            MedirSalon.metros(r.metros),
            key: const Key('regla'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: color,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Un renglón de la leyenda de las familias con adicional, con su marca.
class _RenglonMarca extends StatelessWidget {
  final bool separada;
  final String texto;

  const _RenglonMarca({super.key, required this.separada, required this.texto});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 14,
              child: CustomPaint(
                painter: _MarcaDeLeyenda(separada: separada),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(texto)),
          ],
        ),
      );
}

class _MarcaDeLeyenda extends CustomPainter {
  final bool separada;

  const _MarcaDeLeyenda({required this.separada});

  @override
  void paint(Canvas canvas, Size size) {
    final pincel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.black87;
    if (!separada) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(size.height / 2),
        ),
        pincel,
      );
      return;
    }
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.height / 2,
    );
    const trazos = 8;
    for (var i = 0; i < trazos; i++) {
      canvas.drawArc(
        rect,
        i * 2 * 3.14159265 / trazos,
        3.14159265 / trazos,
        false,
        pincel,
      );
    }
  }

  @override
  bool shouldRepaint(_MarcaDeLeyenda old) => old.separada != separada;
}
