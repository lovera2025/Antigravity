import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/red/servir_archivos.dart';
import '../../../models/como_lo_nombran.dart';
import '../../../models/invitado.dart';
import '../../totem/services/tiempos_a_mano.dart';
import '../chat/mensaje_de_puesto.dart';
import '../services/lista_del_locutor.dart';
import '../services/puerta_del_evento.dart';
import 'ocupacion_de_las_teles.dart';
import 'pedidos_de_la_puerta.dart';
import 'resolvedor_de_pedidos.dart';
import 'salto_a_la_tele_2.dart';

export 'resolvedor_de_pedidos.dart' show PuertaDeEstaPc, ResolvedorDePedidos;

/// El puerto de la central. Si está ocupado se prueban los siguientes nueve.
const kPuertoCentral = 8787;

/// Cuántos códigos mal puestos seguidos se aceptan de un mismo celular antes de
/// frenarlo un minuto.
const kErroresDeCodigo = 5;
const kFrenoPorErrores = Duration(minutes: 1);

/// Cuánto espera la pregunta "La Tele 1 cambió a ESCUELA B · MANTENER ·
/// CAMBIAR" (25-nov-2026). Sin respuesta, se mantiene.
const kEsperaDeLaPregunta = Duration(minutes: 3);

/// Un celular que se conectó a la central esta noche.
class PuestoConectado {
  /// Lo inventa el celular la primera vez y lo guarda: así se lo reconoce al
  /// volver.
  final String celular;

  /// El nombre que puso quien lo usa: "Juli".
  final String nombre;
  final bool conectado;

  /// Cuándo se supo de él por última vez.
  final DateTime ultimaVez;

  /// Cuántos ingresó esta noche que siguen adentro.
  final int marcados;

  /// La tele que eligió ("Tu tele", 24-nov-2026). Null: un celular de antes,
  /// o una noche con una sola tele.
  final int? tele;

  const PuestoConectado({
    required this.celular,
    required this.nombre,
    required this.conectado,
    required this.ultimaVez,
    required this.marcados,
    this.tele,
  });

  /// Para la Tele 2 (5-dic-2026): "Celulares de la puerta" en la tele que esté.
  Map<String, Object?> toJson() => {
        'celular': celular,
        'nombre': nombre,
        'conectado': conectado,
        'ultimaVez': ultimaVez.toUtc().toIso8601String(),
        'marcados': marcados,
        'tele': ?tele,
      };

  /// Null si no se entiende.
  static PuestoConectado? fromJson(Object? j) {
    if (j is! Map) return null;
    final celular = j['celular'];
    final nombre = j['nombre'];
    final conectado = j['conectado'];
    // De los conectados no viaja la hora: cambia con cada latido y no se muestra.
    final ultimaVez = DateTime.tryParse('${j['ultimaVez']}')?.toLocal() ?? DateTime.now();
    final marcados = j['marcados'];
    final tele = j['tele'];
    if (celular is! String || nombre is! String || conectado is! bool) return null;
    return PuestoConectado(
      celular: celular,
      nombre: nombre,
      conectado: conectado,
      ultimaVez: ultimaVez,
      marcados: marcados is int ? marcados : 0,
      tele: tele is int && esTeleValida(tele) ? tele : null,
    );
  }
}

/// La Tele 2, conectada a la central de la Tele 1 (24-nov-2026).
class TeleConectada {
  final int numero;
  final bool conectada;

  /// La escuela que muestra (25-nov-2026). Null: no se sabe todavía.
  final String? evento;
  const TeleConectada(this.numero, {required this.conectada, this.evento});
}

/// Una escuela que se puede elegir para una tele desde el celular
/// (25-nov-2026): las que vienen, como las ve la tele en LA FIESTA.
class EscuelaParaElegir {
  final String id;
  final String titulo;
  const EscuelaParaElegir(this.id, this.titulo);

  Map<String, Object?> toJson() => {'id': id, 'titulo': titulo};
}

/// La central de la puerta: una notebook del salón a la que los celulares de
/// la puerta le piden ingresar o deshacer por el wifi del router, con o sin
/// internet.
///
/// - **A cada celular le manda la lista** (la misma [PuertaDelEvento] que ve
///   Recepción) apenas se conecta y cada vez que cambia ([ponerPuerta]).
/// - **Lo que le piden lo marca en la base de esta PC** ([PuertaDeEstaPc]),
///   como si lo hubieran tocado en su Recepción: la cola de subida y el aviso
///   al tótem quedan iguales. Los pedidos se atienden de a uno, mirando la base
///   en ese momento ([ResolvedorDePedidos]): si dos celulares ingresan a la misma
///   persona, el segundo recibe "ya ingresó". Las sillas de la noche y los
///   segundos del tótem van por la misma fila, que también usa la PC.
/// - **Solo atiende a quien trae el código** del QR (`CodigoCentral`).
/// - También sirve la página del celular ([paginaDelCelular]): sin internet,
///   el celular no tiene de dónde más bajarla.
///
/// **En la tele ([esTele], 25-nov-2026) atiende las dos escuelas de la noche a
/// la vez**: cada una con su fila de pedidos, sus marcas y su lista
/// ([_Escuela]). Cada tele muestra la suya, y cada celular ve la de su tele
/// ("Tu tele"). Cambiar la escuela de una tele no reinicia nada: sus celulares
/// pasan solos ([cambiarEscuelaDeTele]). En la notebook, una sola, como
/// siempre.
///
/// Habla por WebSocket en `/vivo?c=<código>&id=<celular>&p=<nombre>`, con
/// mensajes JSON que llevan su tipo en `t`.
class CentralPuerta {
  CentralPuerta({
    required String eventoId,
    required String codigo,
    String? codigoLocutor,
    required PuertaDeEstaPc pc,
    ResolvedorDePedidos? resolvedor,
    ResolvedorDePedidos Function(String eventoId)? resolvedorDe,
    this.paginaDelCelular,
    DateTime Function()? ahora,
    bool esTele = false,
    OcupacionDeLasTeles? ocupacion,
    Set<String>? sacados,
  })  : _codigo = codigo,
        _esTele = esTele,
        _ocupacion = ocupacion ?? OcupacionDeLasTeles(),
        _codigoLocutor = codigoLocutor,
        _pc = pc,
        _resolvedorDe = resolvedorDe,
        // El mismo reloj para la central y sus marcas: cuánto hace que se
        // marcó a alguien se cuenta con uno solo.
        _ahora = ahora ?? DateTime.now {
    _escuelas[eventoId] = _Escuela(eventoId, resolvedor ?? _nuevoResolvedor(eventoId));
    _deLaTele[1] = eventoId;
    // Lo ocupado que se guardó (la Tele 1 reiniciada esa noche): la pestaña con que se
    // tomó cada tele sigue siendo la que vale.
    for (final o in _ocupacion.todas.values) {
      if (o.pestana != null) _pestanaVigente[o.celular] = o.pestana!;
    }
    if (sacados != null) _sacados.addAll(sacados);
  }

  /// La escuela de la central: la de la notebook o la que muestra la Tele 1.
  String get eventoId => _deLaTele[1]!;

  /// La central es la Tele 1 (la tele es el tótem, 24-nov-2026): los celulares
  /// eligen "Tu tele" y se le puede conectar la Tele 2. En la notebook, false:
  /// como siempre. **Pasa a true en el lugar** ([pasarATele], 5-dic-2026): la central de
  /// Recepción del mismo equipo se vuelve la de la tele sin cortar a nadie.
  bool get esTele => _esTele;
  bool _esTele;

  /// **De qué arranque es esta central** (5-dic-2026): va en cada lista. El celular que ve
  /// otra vuelve a contar las versiones desde cero (una central nueva cuenta desde 1, y el
  /// celular tiraba sus listas hasta pasar el número de antes).
  final String sesion = _nuevaSesion();

  static String _nuevaSesion() {
    final azar = Random();
    return List.generate(8, (_) => azar.nextInt(16).toRadixString(16)).join();
  }

  final PuertaDeEstaPc _pc;
  final ResolvedorDePedidos Function(String eventoId)? _resolvedorDe;

  ResolvedorDePedidos _nuevoResolvedor(String id) =>
      _resolvedorDe?.call(id) ?? ResolvedorDePedidos(eventoId: id, pc: _pc, ahora: _ahora);

  /// Las escuelas que atiende: en la notebook, una.
  final _escuelas = <String, _Escuela>{};

  /// La escuela de cada tele: la 1 es la de la central.
  final _deLaTele = <int, String>{};

  _Escuela get _principal => _escuelas[eventoId]!;

  /// La carpeta con la página que abre el celular, o null si no hay (en las
  /// pruebas). La tele la pone al convertir la central de Recepción ([pasarATele]).
  Directory? paginaDelCelular;
  final DateTime Function() _ahora;

  String _codigo;
  HttpServer? _servidor;
  var _version = 0;
  final _conexiones = <_Conexion>{};
  final _puestos = <String, PuestoConectado>{};
  final _errores = <String, List<DateTime>>{};
  final _cambiosDePuestos = StreamController<List<PuestoConectado>>.broadcast();

  // ── Quién ocupa cada tele (2-dic-2026) ────────────────────────────────────

  /// La tele la ocupa el celular que escaneó su QR ([OcupacionDeLasTeles]).
  OcupacionDeLasTeles _ocupacion;

  /// La pestaña del navegador que vale para cada celular: la última que escaneó o tocó USAR
  /// ESTA. Una pestaña vieja que se despierta no saca a la que se está usando.
  final _pestanaVigente = <String, String>{};

  /// Cambió quién ocupa alguna tele: quien prendió la central la guarda en la tele
  /// ([OcupacionGuardada]), así reiniciarla esa noche no la deja libre.
  void Function(OcupacionDeLasTeles ocupacion)? alCambiarOcupacion;

  /// Cómo está cada tele ocupada (las libres no están), para la tele y su menú.
  Map<int, TeleOcupada> get ocupadas => {
        for (final e in _ocupacion.todas.entries) e.key: _teleOcupada(e.value),
      };

  TeleOcupada _teleOcupada(OcupanteDeTele o) {
    final conectado = _conexiones.any((c) => c.celular == o.celular);
    final puesto = _puestos[o.celular];
    return TeleOcupada(
      nombre: o.nombre,
      celular: o.celular,
      desde: o.desde,
      conectado: conectado,
      sinSenalDesde: conectado ? null : puesto?.ultimaVez,
    );
  }

  /// **LIBERAR ESTA TELE** (desde el menú de la tele, con el control): queda libre ya, y al
  /// celular que la tenía se le dice. Devuelve si estaba ocupada.
  bool liberarTele(int n) {
    if (!esTele) return false;
    final antes = _ocupacion.liberar(n);
    if (antes == null) return false;
    _sacarA(antes.celular, n, por: null);
    _cambioLaOcupacion();
    return true;
  }

  // ── La central de Recepción que pasa a ser la de la tele (5-dic-2026) ─────

  /// **La central de Recepción pasa a ser la de la tele, en el lugar** (5-dic-2026, lo que
  /// pasó en la Técnica): el mismo servidor, las mismas conexiones y el mismo código, así
  /// nadie se desconecta. A cada celular conectado se le vuelve a mandar lo suyo, ahora con
  /// la Tele 1: queda sin tele ("ELEGÍ TU TELE") y sigue marcando y viendo todo; la tele la
  /// toma la que la elige en TU TELE o escanea su QR. [ocupacion]: la guardada esa noche.
  void pasarATele({OcupacionDeLasTeles? ocupacion, Directory? pagina}) {
    if (_esTele) return;
    _esTele = true;
    if (pagina != null) paginaDelCelular = pagina;
    if (ocupacion != null) {
      _ocupacion = ocupacion;
      for (final o in _ocupacion.todas.values) {
        if (o.pestana != null) _pestanaVigente[o.celular] = o.pestana!;
      }
    }
    // La pestaña de cada celular conectado es la que vale: una vieja no la saca.
    for (final c in _conexiones) {
      final p = c.pestana;
      if (p != null) _pestanaVigente.putIfAbsent(c.celular, () => p);
    }
    for (final e in _escuelas.values) {
      // La lista, ahora con "Conectado a la Tele 1".
      if (e.puerta != null) _mandarLista(e);
      // El salón, ahora con su escuela adentro (el celular no lo confunde con otra).
      final salon = e.salon;
      if (salon != null) {
        final j = jsonDecode(salon) as Map<String, dynamic>;
        e.salon = null;
        ponerSalon(
          j['armado'] as Map<String, dynamic>?,
          j['cfg'] as Map<String, dynamic>?,
          de: e.eventoId,
        );
      }
    }
    // Las teles y quién ocupa cada una ("teles" a cada celular).
    _mandarManejan();
    for (final c in _conexiones) {
      _anotarPuesto(c, conectado: true, avisar: false);
    }
    _avisarPuestos();
  }

  // ── Sacar un celular desde la tele (5-dic-2026) ───────────────────────────

  /// Los celulares que se sacaron desde la tele esta noche: **no vuelven solos**, solo con
  /// un escaneo nuevo del QR (`escaneo=1`, o `tomar=1` el de una tele).
  final _sacados = <String>{};

  /// Los sacados de esta noche.
  Set<String> get sacados => Set.unmodifiable(_sacados);

  /// Cambió quiénes están sacados: quien prendió la central lo guarda por noche
  /// (`SacadosGuardados`), así reiniciar la tele no los deja volver solos.
  void Function(Set<String> sacados)? alCambiarSacados;

  /// **SACAR** desde la tele (5-dic-2026, pedido del usuario: "si son datos viejos"): el
  /// celular se desconecta, sale de la lista, deja libre su tele y no vuelve solo. A su
  /// celular le sale "Te sacaron desde la tele"; lo que tenía sin mandar lo guarda y lo manda
  /// si vuelve a escanear (los pedidos van con su id: no se duplica). Devuelve si estaba.
  bool sacarCelular(String celular) {
    final suyas = _conexiones.where((c) => c.celular == celular).toList();
    if (suyas.isEmpty && !_puestos.containsKey(celular)) return false;
    _sacados.add(celular);
    alCambiarSacados?.call(Set.of(_sacados));
    _conexiones.removeAll(suyas);
    _puestos.remove(celular);
    _pestanaVigente.remove(celular);
    if (esTele) _ocupacion.soltar(celular);
    for (final c in suyas) {
      c.mandar(jsonEncode({'t': 'sacado'}));
      unawaited(c.cerrar(4004, 'sacado'));
    }
    if (esTele) _cambioLaOcupacion();
    _avisarPuestos();
    return true;
  }

  /// **SACAR LOS QUE NO ESTÁN**: los celulares de la lista sin señal (los de una prueba, o
  /// los que quedaron de antes). Devuelve cuántos.
  int sacarLosQueNoEstan() {
    final idos = [
      for (final p in _puestos.values)
        if (!p.conectado && !_conexiones.any((c) => c.celular == p.celular)) p.celular,
    ];
    for (final c in idos) {
      sacarCelular(c);
    }
    return idos.length;
  }

  /// La tele en la que se saluda lo que marca [c] (5-dic-2026, regla del usuario: **en la
  /// tele saluda solo la que la tomó**): la del pedido ([pedida], donde estaba al tocarlo,
  /// aunque fuera sin wifi) o la suya, **si la sigue teniendo**; con "Las dos", las que tiene.
  /// Null: no tiene ninguna (entró por el QR de Recepción, no eligió, o se la tomaron). Lo
  /// suyo entra igual y lo ven todos al instante, pero no se saluda en ninguna tele: para
  /// mostrárselo a la familia está VER EN EL PLANO en su celular.
  int? _teleQueSaluda(_Conexion c, int? pedida) {
    final t = pedida ?? c.tele;
    if (t == null) return null;
    final suyas = [
      for (final n in OcupacionDeLasTeles.telesDe(t))
        if (_ocupacion.de(n)?.celular == c.celular) n,
    ];
    if (suyas.isEmpty) return null;
    return suyas.length == 1 ? suyas.single : t;
  }

  /// [c] quiere su tele: la toma ([tomar], el último que escanea manda) o, si se volvió a
  /// conectar, la recupera solo si está libre o sigue siendo suya. Si es de otro, queda
  /// desvinculado ([_Conexion.perdio]); su conexión sigue, así lo que tenía sin mandar
  /// llega igual. [avisar]: decírselo ya (al conectarse se le dice después de la lista).
  void _ocupar(_Conexion c, {required bool tomar, bool avisar = true}) {
    final tele = c.tele;
    if (!esTele || tele == null) return;
    final r = _ocupacion.ocupar(
      celular: c.celular,
      nombre: c.nombre,
      tele: tele,
      tomar: tomar,
      ahora: _ahora(),
      pestana: c.pestana,
    );
    // "Las dos" y una la tiene otro: se queda con la que consiguió.
    if (tele == kLasDosTeles && r.quedo.length == 1) {
      c.tele = r.quedo.single;
      if (avisar) {
        c.mandar(jsonEncode({'t': 'tu_tele', 'n': c.tele}));
        _mandarEscuelaA(c);
      }
    }
    // El cartel, solo si se la habían sacado (un escaneo de otro, o LIBERAR). Si la tiene otro
    // y a este no se la sacaron (el salto a la Tele 2 con la misma escuela), marca sin
    // quedársela: nadie queda trabado (revisión del 2-dic).
    if (r.quedo.isEmpty && r.perdidas.isNotEmpty) {
      final perdida = r.perdidas.entries.first;
      c.perdio = perdida.key;
      c.perdioPor = perdida.value?.nombre;
      if (avisar) _decirQuePerdio(c);
    } else {
      c.perdio = null;
      c.perdioPor = null;
    }
    for (final e in r.sacadas.entries) {
      _sacarA(e.value.celular, e.key, por: c.nombre);
    }
    _cambioLaOcupacion();
  }

  void _decirQuePerdio(_Conexion c) {
    final n = c.perdio;
    if (n == null) return;
    c.mandar(jsonEncode({'t': 'desvinculado', 'tele': n, 'por': ?c.perdioPor}));
  }

  /// Al celular [celular] le sacaron la tele [n] ([por]: quién la tomó; null: la liberó la
  /// tele). Con "Las dos" se queda con la otra; si no, queda desvinculado.
  void _sacarA(String celular, int n, {required String? por}) {
    for (final o in _conexiones.where((x) => x.celular == celular)) {
      if (o.tele == kLasDosTeles) {
        final queda = n == 1 ? 2 : 1;
        o.tele = queda;
        o.mandar(jsonEncode({'t': 'tu_tele', 'n': queda}));
        _mandarEscuelaA(o);
        o.mandar(jsonEncode({
          't': 'aviso',
          'texto': por == null
              ? 'La ${nombreDeLaTele(n)} quedó libre: seguís con la ${nombreDeLaTele(queda)}.'
              : '$por tomó la ${nombreDeLaTele(n)}: seguís con la ${nombreDeLaTele(queda)}.',
        }));
      } else if (o.tele == n) {
        o.perdio = n;
        o.perdioPor = por;
        _decirQuePerdio(o);
      }
    }
  }

  /// [c] pasa a la tele [n]: deja libres las que tenía y ya no son suyas.
  void _ponerTele(_Conexion c, int n) {
    final antes = c.tele;
    c.tele = n;
    if (antes == null) return;
    final ahora = OcupacionDeLasTeles.telesDe(n);
    var dejo = false;
    for (final t in OcupacionDeLasTeles.telesDe(antes)) {
      if (!ahora.contains(t) && _ocupacion.dejar(t, c.celular)) dejo = true;
    }
    // Queda guardado (revisión del 2-dic): reiniciada esa noche, la tele no vuelve a lo de antes.
    if (dejo) alCambiarOcupacion?.call(_ocupacion);
  }

  void _cambioLaOcupacion() {
    alCambiarOcupacion?.call(_ocupacion);
    _mandarManejan();
  }

  // ── Las escuelas de la tele (25-nov-2026) ─────────────────────────────────

  /// Las que atiende, la de la Tele 1 primero.
  List<String> get atiende => [eventoId, ..._escuelas.keys.where((e) => e != eventoId)];

  /// La escuela de la tele [n], si se sabe.
  String? escuelaDeTele(int n) => _deLaTele[n];

  /// Si [id] es una escuela de esta tele: la que muestra, una que ya atiende
  /// o una de las que vienen ([ponerEscuelasParaElegir]). **El id del evento es
  /// lo que trae la Tele 2 para conectarse** (como antes del 25-nov, cuando
  /// tenía que ser el de la Tele 1): con un id inventado no entra, no se
  /// atiende nada y nadie se lleva el código ni la lista.
  bool conoce(String id) =>
      id.length == 36 &&
      (id == eventoId || _escuelas.containsKey(id) || _paraElegir.any((e) => e.id == id));

  /// Empieza a atender la escuela [id] (si no la atendía y es de esta tele,
  /// [conoce]): se le avisa a quien la arma ([alAtender]) para que le pase su
  /// lista, su salón y lo demás.
  void atender(String id) {
    if (!esTele || _escuelas.containsKey(id) || !conoce(id)) return;
    _escuelas[id] = _Escuela(id, _nuevoResolvedor(id));
    alAtender?.call(id);
  }

  /// Hay que armarle lo suyo a una escuela nueva.
  void Function(String eventoId)? alAtender;

  /// Ya no hace falta lo de esa escuela: ninguna tele la muestra.
  void Function(String eventoId)? alSoltar;

  /// Suelta las escuelas que ninguna tele muestra (la Tele 2 desconectada
  /// sigue con la suya: vuelve). Sin esto, con la tele prendida varios días,
  /// se juntaban escuelas, sus oyentes y las filas que copia la Tele 2. Un
  /// pedido que quedó sin mandar de una escuela soltada la vuelve a atender
  /// ([atender]); sus marcas siguen en su fila de pedidos.
  void _soltarSinTele() {
    final enUso = {..._deLaTele.values};
    for (final id in _escuelas.keys.toList()) {
      if (enUso.contains(id)) continue;
      _escuelas.remove(id);
      alSoltar?.call(id);
    }
    _mandarLocutor();
  }

  /// La Tele 1 tiene que mostrar otra escuela: la pidió un celular, o la
  /// respuesta a "MANTENER · CAMBIAR". [por]: quién (null: con el control).
  void Function(String eventoId, String? por)? alCambiarTele1;

  /// Girar la Tele 1, pedido desde un celular: "horizontal", "vertical" o
  /// "dar_vuelta" (el celular no sabe cómo está girada).
  void Function(String como)? alGirarTele1;

  static const _girosQueSePiden = {'horizontal', 'vertical', 'dar_vuelta'};

  /// Cambió la escuela de alguna tele, o se le cambió la escuela a la tele
  /// desde un celular ([aviso]: lo que se dice).
  void Function(String? aviso)? alCambiarLasEscuelas;

  /// Las que se pueden elegir desde el celular.
  var _paraElegir = const <EscuelaParaElegir>[];

  void ponerEscuelasParaElegir(List<EscuelaParaElegir> escuelas) {
    _paraElegir = List.unmodifiable(escuelas);
    _avisarTeles();
  }

  String _tituloDe(String id) =>
      _escuelas[id]?.titulo ??
      _paraElegir.where((e) => e.id == id).firstOrNull?.titulo ??
      'otra escuela';

  /// Si las teles conectadas muestran la misma escuela: "Las dos" vale solo
  /// así.
  bool get _mismaEscuela {
    final una = _deLaTele[1];
    for (final t in _teles.values) {
      if (t.escuela != una) return false;
    }
    return true;
  }

  // ── Las teles (24-nov-2026) ───────────────────────────────────────────────

  /// La Tele 2 conectada, si está.
  final _teles = <int, _ConexionTele>{};

  /// Los segundos de la llegada de cada otra tele (la 2): cada recepcionista
  /// controla los de su tele. Los de la Tele 1 son los de su escuela.
  final _tiemposDeTele = <int, TiemposAMano>{};

  final _cambiosDeTeles = StreamController<List<TeleConectada>>.broadcast();

  /// Se avisa cada vez que la Tele 2 se conecta o se va.
  Stream<List<TeleConectada>> get cambiosDeTeles => _cambiosDeTeles.stream;

  List<TeleConectada> get teles => [
    for (var n = 2; n <= kTelesDeLaNoche; n++)
      TeleConectada(n, conectada: _teles.containsKey(n), evento: _deLaTele[n]),
  ];

  /// Lo que cambia la Tele 2 en sus segundos lo avisa acá.
  void Function(int tele, TiemposAMano t)? alCambiarTiemposDeTele;

  String get codigo => _codigo;
  int? get puerto => _servidor?.port;

  // ── El locutor (28-nov-2026; `docs/SPEC_locutor_2026-11-18.md`) ───────────

  /// **El código del locutor**: otro que el de los celulares. Con él solo se mira la
  /// lista ([ListaDelLocutor]); no abre la puerta. Null: sin locutor.
  String? get codigoLocutor => _codigoLocutor;
  String? _codigoLocutor;

  /// Los locutores conectados: van aparte de los puestos (no marcan ni reciben la
  /// lista de la puerta). Desde el 29-nov están en el chat: su id ahí es
  /// [idDelLocutorEnElChat] (`_Conexion.celular` ya lo lleva).
  final _locutores = <_Conexion>{};

  /// Los locutores de esta noche en el chat, conectados o no (como [_puestos]).
  final _locutoresDelChat = <String, bool>{};
  ListaDelLocutor? _listaLocutor;
  String? _firmaLocutor;
  var _versionLocutor = 0;
  final _cambiosDeLocutores = StreamController<int>.broadcast();

  int get locutoresConectados => _locutores.length;

  /// Cuántos locutores hay conectados, cada vez que cambia.
  Stream<int> get cambiosDeLocutores => _cambiosDeLocutores.stream;

  /// La lista del locutor de todas las escuelas que atiende; **se le manda solo si cambió
  /// lo que dice** (un ingreso no la cambia).
  void _mandarLocutor() {
    final puertas = [for (final e in _escuelas.values) ?e.puerta];
    if (puertas.isEmpty) return;
    final lista = ListaDelLocutor.de(puertas);
    final firma = jsonEncode([_principal.titulo, lista.toJson()]);
    if (firma == _firmaLocutor) return;
    _firmaLocutor = firma;
    _listaLocutor = lista;
    _versionLocutor++;
    final texto = _textoLocutor();
    for (final c in _locutores) {
      c.mandar(texto);
    }
  }

  String _textoLocutor() => jsonEncode({
        't': 'locutor',
        'v': _versionLocutor,
        'titulo': _principal.titulo,
        // La hora de la central: el NUEVO no depende de la del celular.
        'ahora': _ahora().toUtc().toIso8601String(),
        'lista': _listaLocutor!.toJson(),
      });

  void _avisarLocutores() {
    if (!_cambiosDeLocutores.isClosed) _cambiosDeLocutores.add(_locutores.length);
  }

  void _conectarLocutor(WebSocket ws, String celular) {
    final id = idDelLocutorEnElChat(celular);
    for (final vieja in _locutores.where((c) => c.celular == id).toList()) {
      _locutores.remove(vieja);
      unawaited(vieja.cerrar(4003, 'reemplazada'));
    }
    ws.pingInterval = const Duration(seconds: 5);
    final c = _Conexion(ws, id, kNombreDelLocutor);
    _locutores.add(c);
    _avisarLocutores();
    c.mandar(_listaLocutor == null ? jsonEncode({'t': 'esperando'}) : _textoLocutor());
    // El chat (29-nov): lo que ya hubo para él y con quién hablar; los demás lo
    // ven conectado.
    _locutoresDelChat[id] = true;
    c.mandar(jsonEncode({
      't': 'chat',
      'todos': [for (final m in _chat.paraElPuesto(id)) m.toJson()],
    }));
    _avisarPuestos(salvo: c);
    c.mandar(_textoDePuestos());
    final respaldo = _textoRespaldo();
    if (respaldo != null) c.mandar(respaldo);

    ws.listen(
      (m) => _mensajeDelLocutor(c, m),
      onDone: () => _seFueLocutor(c),
      onError: (Object _) => _seFueLocutor(c),
      cancelOnError: true,
    );
  }

  /// Del locutor se atienden el latido y el chat (29-nov-2026). Un pedido no hace
  /// nada: no ingresa a nadie ni cambia nada.
  void _mensajeDelLocutor(_Conexion c, dynamic mensaje) {
    if (mensaje is! String || mensaje.length > 4096) return;
    final Object? j;
    try {
      j = jsonDecode(mensaje);
    } catch (_) {
      return;
    }
    if (j is! Map<String, dynamic>) return;
    switch (j['t']) {
      case 'hola':
        c.mandar(jsonEncode({'t': 'hola', 'ahora': _ahora().toUtc().toIso8601String()}));
      case 'chat':
        final m = MensajeDePuesto.fromJson(j['m']);
        if (m == null) return;
        // Como el de un celular: de quién es lo dice la conexión.
        _repartir(MensajeDePuesto(
          id: m.id,
          de: c.celular,
          deNombre: c.nombre,
          para: m.para,
          texto: m.texto,
          hora: _ahora(),
        ));
    }
  }

  void _seFueLocutor(_Conexion c) {
    if (!_locutores.remove(c)) return;
    _avisarLocutores();
    _locutoresDelChat[c.celular] = false;
    _avisarPuestos();
  }

  /// Otro código del locutor: el que está conectado queda afuera (los celulares de la
  /// puerta siguen).
  Future<void> cambiarCodigoLocutor(String nuevo) async {
    _codigoLocutor = nuevo;
    final viejos = _locutores.toList();
    _locutores.clear();
    for (final c in viejos) {
      c.mandar(jsonEncode({'t': 'codigo'}));
      await c.cerrar(4001, 'codigo');
    }
    _avisarLocutores();
    _locutoresDelChat.clear();
    _avisarPuestos();
    // La Tele 2 guarda el código del locutor para el salto: el nuevo.
    for (final t in _teles.values) {
      t.mandar(_textoCentral());
    }
  }

  /// Las marcas de la escuela de la central (en la notebook, las de la
  /// noche).
  MarcasDeLaNoche get marcas => _principal.resolvedor.marcas;

  /// Las marcas de la escuela [eventoId], si la atiende.
  MarcasDeLaNoche? marcasDe(String eventoId) => _escuelas[eventoId]?.resolvedor.marcas;

  /// Cuántos marcó [puesto] esta noche que siguen adentro, en todas.
  int _marcados(String puesto) =>
      _escuelas.values.fold(0, (n, e) => n + e.resolvedor.marcas.cuantos(puesto));

  /// Los celulares de esta noche: primero los conectados, por nombre.
  List<PuestoConectado> get puestos {
    final lista = _puestos.values.toList()
      ..sort((a, b) {
        if (a.conectado != b.conectado) return a.conectado ? -1 : 1;
        return a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      });
    return lista;
  }

  Stream<List<PuestoConectado>> get cambiosDePuestos =>
      _cambiosDePuestos.stream;

  /// Abre la central y devuelve en qué puerto quedó. [en] es por dónde se
  /// escucha: en la app, todas las conexiones de la PC; en las pruebas, solo
  /// esta PC (así Windows no pregunta por el cortafuegos).
  Future<int> arrancar({
    int desde = kPuertoCentral,
    InternetAddress? en,
  }) async {
    final donde = en ?? InternetAddress.anyIPv4;
    final intentos = desde == 0 ? 1 : 10;
    SocketException? ultimo;
    for (var i = 0; i < intentos && _servidor == null; i++) {
      try {
        _servidor = await HttpServer.bind(donde, desde == 0 ? 0 : desde + i);
      } on SocketException catch (e) {
        ultimo = e;
      }
    }
    final servidor = _servidor;
    if (servidor == null) throw ultimo!;
    servidor.listen(
      (pedido) => unawaited(_atender(pedido)),
      onError: (Object e) => debugPrint('Central de la puerta: $e'),
    );
    return servidor.port;
  }

  _Escuela? _escuela(String? de) => _escuelas[de ?? eventoId];

  /// La lista cambió (alguien entró, se sorteó, se cargó un acompañante): se
  /// les manda a todos los celulares. [de]: la escuela (null: la de la
  /// central).
  void ponerPuerta(PuertaDelEvento puerta, {String? de}) {
    final e = _escuela(de);
    if (e == null) return;
    e.puerta = puerta;
    e.resolvedor.puerta = puerta;
    _mandarLista(e);
    _mandarLocutor();
  }

  /// Los segundos de la llegada de esa noche, para que el celular los muestre
  /// y los pueda cambiar.
  void ponerTiempos(TiemposAMano? tiempos, {String? de}) {
    final e = _escuela(de);
    if (e == null || tiempos == e.tiempos) return;
    e.tiempos = tiempos;
    if (e.puerta != null) _mandarLista(e);
  }

  void ponerTitulo(String? titulo, {String? de}) {
    final e = _escuela(de);
    if (e == null || titulo == e.titulo) return;
    e.titulo = titulo;
    if (e.puerta != null) _mandarLista(e);
    if (esTele) _avisarTeles();
  }

  /// Los segundos de la llegada de la Tele [tele] (la 2), cambiados desde un
  /// celular: se los manda a esa tele, que los pone en su pantalla.
  void ponerTiemposDeTele(int tele, TiemposAMano tiempos) {
    _tiemposDeTele[tele] = tiempos;
    _teles[tele]?.mandar(jsonEncode({'t': 'tiempos', 'tiempos': tiempos.toJson()}));
    for (final e in _escuelas.values) {
      if (e.puerta != null) _mandarLista(e);
    }
  }

  /// La lista de la puerta fila por fila (la de la base de esta tele): lo que
  /// cambió se le manda a la Tele 2, que lo copia en la suya. Con cada ingreso
  /// va cómo se saluda ([MarcasDeLaNoche.bienvenida]). La Tele 2 copia las de
  /// todas las escuelas que se atienden: si la Tele 1 se apaga, tiene todo.
  void ponerFilas(List<Invitado> filas, {String? de}) {
    final e = _escuela(de);
    if (e == null) return;
    e.filas
      ..clear()
      ..addEntries(filas.map((f) => MapEntry(f.id, f)));
    for (final t in _teles.values) {
      _mandarFilas(t);
    }
  }

  /// Lo que la Tele 2 todavía no tiene: todo al conectarse; después, lo que
  /// cambió.
  void _mandarFilas(_ConexionTele t) {
    final ahora = _ahora();
    final cambiadas = <Invitado>[];
    final bienvenidas = <String, Object?>{};
    final por = <String, String>{};
    for (final e in _escuelas.values) {
      por.addAll(e.resolvedor.marcas.todas);
      for (final f in e.filas.values) {
        final firma = _firma(f);
        if (t.enviadas[f.id] == firma) continue;
        t.enviadas[f.id] = firma;
        cambiadas.add(f);
        final b = f.estadoIngreso == EstadoIngreso.ingresado
            ? e.resolvedor.marcas.bienvenida(f.id)
            : null;
        if (b != null) bienvenidas[f.id] = b.toJson(ahora);
      }
    }
    if (cambiadas.isEmpty) return;
    t.mandar(jsonEncode({
      't': 'filas',
      'filas': [for (final f in cambiadas) Invitado.sinDatosPrivados(f.toJson())],
      'bienvenidas': bienvenidas,
      'por': por,
    }));
  }

  /// Cómo lo nombran en cada escuela (28-nov-2026), por id de contrato: la
  /// Tele 2 lo copia en su base, así su tótem saluda con lo nombrado y, si la
  /// Tele 1 se apaga, lo tiene.
  void ponerNombres(Map<String, ComoLoNombran> nombres, {String? de}) {
    final e = _escuela(de);
    if (e == null) return;
    e.nombres
      ..clear()
      ..addAll(nombres);
    for (final t in _teles.values) {
      _mandarNombres(t);
    }
  }

  /// Los nombres que la Tele 2 todavía no tiene: todos al conectarse (antes
  /// que las filas, así un ingreso ya saluda con lo nombrado); después, lo que
  /// cambió.
  void _mandarNombres(_ConexionTele t) {
    final cambiados = <Map<String, dynamic>>[];
    for (final e in _escuelas.values) {
      for (final n in e.nombres.values) {
        final fila = n.toMap();
        final firma = jsonEncode(fila);
        if (t.nombresEnviados[n.id] == firma) continue;
        t.nombresEnviados[n.id] = firma;
        cambiados.add(fila);
      }
    }
    if (cambiados.isEmpty) return;
    t.mandar(jsonEncode({'t': 'nombres', 'nombres': cambiados}));
  }

  static String _firma(Invitado f) =>
      '${f.estadoIngreso.name}|${f.updatedAt?.toIso8601String()}|'
      '${f.numeroMesa}|${f.nombreCompleto}';

  /// Lo que la Tele 2 tiene que saber de los celulares: quién la ocupa.
  void _mandarManejan() {
    for (final t in _teles.values) {
      t.mandar(jsonEncode({
        't': 'maneja',
        'nombres': _quienesManejan(t.numero),
        'ocupa': ?_ocupaDe(t.numero),
      }));
    }
    _avisarTeles();
  }

  /// Quién ocupa la tele [n] (2-dic-2026): uno solo, el último que escaneó su QR. Antes
  /// eran todos los celulares conectados que la habían elegido.
  List<String> _quienesManejan(int n) => [?_ocupacion.de(n)?.nombre];

  Map<String, Object?>? _ocupaDe(int n) {
    final o = _ocupacion.de(n);
    return o == null ? null : _teleOcupada(o).toJson();
  }

  /// Las teles para el celular: cuáles hay, quién maneja cada una, qué escuela
  /// muestra, y las escuelas que se pueden elegir.
  String _textoDeTeles() => jsonEncode({
    't': 'teles',
    'lista': [
      {
        'n': 1,
        'conectada': true,
        'maneja': _quienesManejan(1),
        'ocupa': ?_ocupaDe(1),
        'evento': eventoId,
        'titulo': _tituloDe(eventoId),
      },
      for (final t in teles)
        {
          'n': t.numero,
          'conectada': t.conectada,
          'maneja': _quienesManejan(t.numero),
          'ocupa': ?_ocupaDe(t.numero),
          if (t.evento != null) 'evento': t.evento,
          if (t.evento != null) 'titulo': _tituloDe(t.evento!),
          // La de la Tele 1 que se apagó (29-nov): el celular dice "Sin tele".
          if (t.numero == 2 && !t.conectada && _escuelaSinTele != null && t.evento == _escuelaSinTele)
            'sinTele': true,
        },
    ],
    'escuelas': [for (final e in _paraElegir) e.toJson()],
    'lasDos': _mismaEscuela,
  });

  void _avisarTeles() {
    if (!esTele) return;
    final texto = _textoDeTeles();
    for (final c in _conexiones) {
      c.mandar(texto);
    }
    // La Tele 2 sabe qué escuelas se atienden: si pasa a principal, atiende la
    // de la Tele 1 y sube solo lo copiado de esas.
    final escuelas = jsonEncode({'t': 'escuelas', 'escuelas': atiende});
    for (final t in _teles.values) {
      t.mandar(escuelas);
    }
    if (!_cambiosDeTeles.isClosed) _cambiosDeTeles.add(teles);
  }

  // ── El chat de la puerta (6.5.0) ─────────────────────────────────────────

  /// Los mensajes de la noche, solo en la memoria de la central.
  final _chat = ChatDeLaNoche();

  /// Lo que le llega a la PC (los de todos y los que le mandan).
  void Function(MensajeDePuesto)? alLlegarALaPc;

  /// Cómo se llama la PC en el chat: quien la opera.
  String _nombreDeLaPc = 'PC';

  set nombreDeLaPc(String nombre) {
    final n = nombre.trim();
    if (n.isEmpty || n == _nombreDeLaPc) return;
    _nombreDeLaPc = n;
    _mandarPuestos();
  }

  /// Los puestos con los que se puede hablar: la PC, los celulares y el
  /// locutor (29-nov-2026).
  List<PuestoDelChat> get puestosDelChat => [
    PuestoDelChat(id: kPuestoDeLaPc, nombre: _nombreDeLaPc, conectado: true),
    for (final p in puestos)
      PuestoDelChat(id: p.celular, nombre: p.nombre, conectado: p.conectado),
    for (final l in _locutoresDelChat.entries)
      PuestoDelChat(id: l.key, nombre: kNombreDelLocutor, conectado: l.value, locutor: true),
  ];

  /// Lo que manda la PC.
  void mandarDesdeLaPc(MensajeDePuesto m) => _repartir(m);

  /// Lo guarda y se lo da solo a quien le toca: a todos, o al otro puesto y a
  /// quien lo mandó. Si llega dos veces, la segunda no hace nada.
  void _repartir(MensajeDePuesto m) {
    if (!_chat.agregar(m)) return;
    final texto = jsonEncode({'t': 'chat', 'm': m.toJson()});
    for (final c in [..._conexiones, ..._locutores]) {
      if (m.loVe(c.celular)) c.mandar(texto);
    }
    if (m.loVe(kPuestoDeLaPc)) alLlegarALaPc?.call(m);
  }

  /// La última lista de puestos que se mandó: el latido de cada celular avisa
  /// los puestos cada 5 s, y la lista se manda solo si cambió.
  String? _ultimosPuestos;

  String _textoDePuestos() => jsonEncode({
    't': 'puestos',
    'lista': [for (final p in puestosDelChat) p.toJson()],
  });

  /// A [salvo] no: es el que recién llega, y a ese se le manda aparte.
  void _mandarPuestos({_Conexion? salvo}) {
    final texto = _textoDePuestos();
    if (texto == _ultimosPuestos) return;
    _ultimosPuestos = texto;
    for (final c in [..._conexiones, ..._locutores]) {
      if (identical(c, salvo)) continue;
      c.mandar(texto);
    }
  }

  /// Pone el salón y se lo manda a todos. [armado] y [cfg] ya en JSON (el de
  /// `ArmadoSalon.toJson` y `SalonParaLaPuerta.cfgParaElCelular`); null: sin
  /// salón. El salón de la fiesta para VER EN EL PLANO del celular (6.5.0) va
  /// en un mensaje aparte de la lista, que se manda muchas veces por noche: el
  /// armado pesa.
  void ponerSalon(Map<String, dynamic>? armado, Map<String, dynamic>? cfg, {String? de}) {
    final e = _escuela(de);
    if (e == null) return;
    final nuevo = jsonEncode({
      't': 'salon',
      'armado': armado,
      'cfg': armado == null ? null : cfg,
      // De qué escuela es: el celular no lo confunde con el de otra
      // (revisión del 26-nov).
      if (esTele) 'evento': e.eventoId,
    });
    if (nuevo == e.salon) return;
    e.salon = nuevo;
    for (final c in _conexiones) {
      if (_escuelaDe(c) == e.eventoId) c.mandar(nuevo);
    }
  }

  /// La escuela que ve un celular: la de su tele. "Las dos" va solo con la
  /// misma escuela; un celular sin tele (o en la notebook), la de la central.
  String _escuelaDe(_Conexion c) {
    if (!esTele) return eventoId;
    final t = c.tele;
    if (t == null || t == kLasDosTeles) return eventoId;
    return _deLaTele[t] ?? eventoId;
  }

  void _mandarLista(_Escuela e) {
    _version++;
    e.lista = jsonEncode({
      't': 'puerta',
      'v': _version,
      's': sesion,
      'evento': e.eventoId,
      'titulo': e.titulo,
      'puerta': e.puerta!.toJson(),
      'por': e.resolvedor.marcas.todas,
      if (e.tiempos != null) 'tiempos': e.tiempos!.toJson(),
      // La tele es el tótem (24-nov-2026): el celular dice "Conectado a la
      // Tele 1" y, con dos teles, muestra los segundos de la suya.
      if (esTele) 'central': 'Tele 1',
      if (_tiemposDeTele.isNotEmpty)
        'tiemposTeles': {
          for (final x in _tiemposDeTele.entries) '${x.key}': x.value.toJson(),
        },
    });
    for (final c in _conexiones) {
      if (_escuelaDe(c) == e.eventoId) c.mandar(e.lista!);
    }
  }

  /// A [c], lo de su escuela: la lista y el salón. Si esa escuela todavía no
  /// tiene lista (recién se empezó a atender), "esperando" con la escuela: el
  /// celular deja la de antes y no marca en ella (revisión del 26-nov).
  void _mandarEscuelaA(_Conexion c) {
    final id = _escuelaDe(c);
    final e = _escuelas[id];
    c.mandar(e?.lista ?? jsonEncode({'t': 'esperando', 's': sesion, if (esTele) 'evento': id}));
    // Sin salón también: que no quede el de la escuela de antes.
    c.mandar(e?.salon ??
        jsonEncode({'t': 'salon', 'armado': null, 'cfg': null, if (esTele) 'evento': id}));
  }

  /// **La tele [n] pasa a mostrar la escuela [evento]** (25-nov-2026), sin
  /// reiniciar nada: la central la atiende (si no la atendía), los celulares
  /// de esa tele pasan solos con un aviso ("Caro pasó la Tele 1 a ESCUELA B"),
  /// y si la otra tele tenía la misma escuela, a sus celulares se les pregunta
  /// MANTENER · CAMBIAR. [por]: quién la cambió (null: con el control de la
  /// tele). [yaCambio]: la tele ya la cambió (la Tele 2 con su control): no se
  /// le vuelve a pedir.
  ///
  /// Devuelve si cambió. No cambia (revisión del 26-nov):
  /// - una escuela que esta tele no conoce ([conoce]): la tele no la podría
  ///   mostrar y la central quedaría en otra;
  /// - la Tele 2 desconectada, salvo que ella misma avise ([yaCambio]): no se
  ///   enteraría, y al volver con la suya la central la volvería atrás.
  bool cambiarEscuelaDeTele(int n, String evento, {String? por, bool yaCambio = false}) {
    if (!esTele || n < 1 || n > kTelesDeLaNoche || !conoce(evento)) return false;
    if (n >= 2 && !yaCambio && !_teles.containsKey(n)) return false;
    final antes = _deLaTele[n];
    if (antes == evento) return false;
    atender(evento);
    // Las preguntas que hablaban de esta tele ya no valen: volvió a cambiar.
    for (final e in _preguntas.entries.toList()) {
      if (e.value.deTele == n || e.value.tele == n) {
        _cerrarPregunta(e.key, 'La ${nombreDeLaTele(n)} volvió a cambiar: la pregunta ya no vale.');
      }
    }
    // A quién preguntar: la otra tele con la misma escuela, si está conectada
    // (desconectada, no se enteraría del CAMBIAR).
    final conLaMisma = [
      for (final e in _deLaTele.entries)
        if (e.key != n && e.value == antes && (e.key == 1 || _teles.containsKey(e.key))) e.key,
    ];
    _deLaTele[n] = evento;
    if (n == 1) {
      if (!yaCambio) alCambiarTele1?.call(evento, por);
    } else {
      final t = _teles[n];
      if (t != null) {
        t.escuela = evento;
        if (!yaCambio) {
          t.mandar(jsonEncode({'t': 'escuela', 'evento': evento, 'por': ?por}));
        }
      }
    }
    final titulo = _tituloDe(evento);
    final tele = nombreDeLaTele(n);
    final aviso = por == null ? 'La $tele pasó a $titulo' : '$por pasó la $tele a $titulo';
    // Sus celulares pasan solos. Los de "Las dos" ya no ven las dos: quedan en
    // esta tele.
    for (final c in _conexiones) {
      if (c.tele == kLasDosTeles) {
        _ponerTele(c, n);
        c.mandar(jsonEncode({'t': 'tu_tele', 'n': n}));
      }
      if (_escuelaDe(c) == evento && (c.tele == n || (c.tele == null && n == 1))) {
        _mandarEscuelaA(c);
        c.mandar(jsonEncode({'t': 'aviso', 'texto': aviso}));
      }
    }
    // La otra tele tenía la misma: que lo decidan sus celulares.
    for (final m in conLaMisma) {
      _preguntar(m, evento, 'La $tele cambió a $titulo', deTele: n);
    }
    _soltarSinTele();
    _mandarManejan();
    for (final c in _conexiones) {
      _anotarPuesto(c, conectado: true, avisar: false);
    }
    _avisarPuestos();
    alCambiarLasEscuelas?.call(por == null ? null : aviso);
    return true;
  }

  /// **"Pasar a principal" con la Tele 1 apagada** (25-nov-2026): esta tele
  /// atiende también la escuela que mostraba la que se apagó, en el lugar de
  /// la Tele 2 (que ya no está). Sus celulares escanean el QR de "la otra
  /// escuela" (`&t=2`) y marcan en ella; ninguna tele la saluda.
  void atenderSinTele(String evento) {
    if (!esTele || evento == eventoId || !conoce(evento) || _teles.containsKey(2)) return;
    atender(evento);
    _deLaTele[2] = evento;
    _escuelaSinTele = evento;
    _tomoDe.add(evento);
    for (final c in _conexiones) {
      if (c.tele == 2) _mandarEscuelaA(c);
    }
    _mandarManejan();
    alCambiarLasEscuelas?.call(null);
  }

  /// La escuela que esta tele tomó de una Tele 1 que se apagó ([atenderSinTele]),
  /// mientras ninguna tele la muestre (29-nov-2026): la de los celulares "Sin tele".
  String? _escuelaSinTele;

  /// Las escuelas cuya lista tomó esta tele (29-nov-2026): otra, o la misma que muestra si
  /// las dos teles tenían la misma escuela.
  final _tomoDe = <String>{};

  /// **Si esta tele tomó la lista de [evento]** de una Tele 1 que se apagó (29-nov-2026).
  /// Lo contesta por el wifi (`RespondeLaTele1`): la Tele 1 que se vuelve a prender lo ve
  /// antes de abrir su lista y entra como Tele 2, así nunca quedan dos listas.
  bool tomoLaListaDe(String evento) => esTele && _tomoDe.contains(evento) && !_teles.containsKey(2);

  /// **Esta tele tomó la lista de [evento]** (29-nov-2026). Si es otra escuela la atiende sin
  /// tele ([atenderSinTele]); si es la misma que muestra (las dos teles con la misma escuela),
  /// solo lo anota: la Tele 1 que vuelve lo ve igual.
  void anotarQueTomoLaLista(String evento) {
    if (!esTele || !conoce(evento)) return;
    if (evento != eventoId) {
      atenderSinTele(evento);
    } else {
      _tomoDe.add(evento);
    }
  }

  /// **La Tele 1 de verdad estaba viva** (se le había cortado el wifi a esta tele, 29-nov-2026):
  /// esta tele le devuelve la lista. A sus celulares y al locutor les dice dónde está la Tele
  /// 1 (el mismo aviso que el salto), así se pasan solos cuando esta central se apaga.
  void devolverLaListaA(String direccion) {
    _tomoDe.clear();
    _ponerRespaldo(direccion);
  }

  // ── "La Tele 1 cambió a ESCUELA B · MANTENER · CAMBIAR" ───────────────────

  final _preguntas = <String, _Pregunta>{};
  var _numeroDePregunta = 0;

  /// Les pregunta a los celulares de la tele [tele] si cambian a [evento] (la
  /// tele [deTele] ya cambió). Vale la primera respuesta; sin respuesta, se
  /// mantiene.
  void _preguntar(int tele, String evento, String texto, {required int deTele}) {
    final id = 'p${++_numeroDePregunta}';
    final mensaje = jsonEncode({
      't': 'pregunta',
      'id': id,
      'tele': tele,
      'evento': evento,
      'texto': texto,
    });
    var alguien = false;
    for (final c in _conexiones) {
      if (c.tele == tele) {
        c.mandar(mensaje);
        alguien = true;
      }
    }
    // Sin nadie que conteste, se mantiene: no hace falta esperar.
    if (!alguien) return;
    final p = _Pregunta(tele, evento, deTele);
    _preguntas[id] = p;
    p.vence = Timer(kEsperaDeLaPregunta, () => _cerrarPregunta(id, 'Nadie contestó: se mantiene.'));
  }

  void _cerrarPregunta(String id, String texto) {
    final p = _preguntas.remove(id);
    p?.vence?.cancel();
    final mensaje = jsonEncode({'t': 'pregunta_cerrada', 'id': id, 'texto': texto});
    for (final c in _conexiones) {
      if (p == null || c.tele == p.tele) c.mandar(mensaje);
    }
  }

  void _contestar(_Conexion c, String id, bool cambiar) {
    final p = _preguntas[id];
    if (p == null) {
      // Ya la contestó otro, o venció.
      c.mandar(jsonEncode({'t': 'pregunta_cerrada', 'id': id}));
      return;
    }
    // La contesta quien ocupa esa tele: no un celular al que se la tomaron.
    if (c.tele != p.tele || c.perdio != null) return;
    _cerrarPregunta(id, '${c.nombre} eligió ${cambiar ? 'CAMBIAR' : 'MANTENER'}.');
    if (cambiar) cambiarEscuelaDeTele(p.tele, p.evento, por: c.nombre);
  }

  /// Otro código: los celulares conectados quedan afuera y tienen que volver a
  /// escanear.
  Future<void> cambiarCodigo(String nuevo) async {
    _codigo = nuevo;
    // La Tele 2 muestra el QR con el código: el nuevo (revisión del 26-nov).
    for (final t in _teles.values) {
      t.mandar(_textoCentral());
    }
    final viejas = _conexiones.toList();
    _conexiones.clear();
    _puestos.clear();
    // Todos vuelven a escanear: ninguna tele queda ocupada.
    _ocupacion.vaciar();
    _pestanaVigente.clear();
    alCambiarOcupacion?.call(_ocupacion);
    // La Tele 2 deja de mostrar a quien la ocupaba (revisión del 2-dic).
    _mandarManejan();
    for (final c in viejas) {
      c.mandar(jsonEncode({'t': 'codigo'}));
      await c.cerrar(4001, 'codigo');
    }
    _avisarPuestos();
  }

  Future<void> cerrar() async {
    for (final p in _preguntas.values) {
      p.vence?.cancel();
    }
    _preguntas.clear();
    final todas = _conexiones.toList();
    _conexiones.clear();
    for (final c in todas) {
      await c.cerrar(WebSocketStatus.goingAway, 'cerrada');
    }
    final teles = _teles.values.toList();
    _teles.clear();
    for (final t in teles) {
      await t.cerrar(WebSocketStatus.goingAway, 'cerrada');
    }
    // Los locutores también: la página dice que se cortó y vuelve sola.
    final locutores = _locutores.toList();
    _locutores.clear();
    for (final c in locutores) {
      await c.cerrar(WebSocketStatus.goingAway, 'cerrada');
    }
    await _servidor?.close(force: true);
    _servidor = null;
    await _cambiosDePuestos.close();
    await _cambiosDeTeles.close();
    await _cambiosDeLocutores.close();
  }

  // ── Lo que llega por la red ───────────────────────────────────────────────

  Future<void> _atender(HttpRequest pedido) async {
    try {
      if (pedido.uri.path == '/vivo') {
        await _conectar(pedido);
        return;
      }
      if (pedido.uri.path == '/tele') {
        await _conectarTele(pedido);
        return;
      }
      if (pedido.method != 'GET' && pedido.method != 'HEAD') {
        pedido.response.statusCode = HttpStatus.methodNotAllowed;
        await pedido.response.close();
        return;
      }
      await _servirArchivo(pedido);
    } catch (e) {
      debugPrint('Central de la puerta, pedido ${pedido.uri.path}: $e');
      try {
        pedido.response.statusCode = HttpStatus.internalServerError;
        await pedido.response.close();
      } catch (_) {}
    }
  }

  bool _frenado(String ip) {
    final ahora = _ahora();
    final lista = _errores[ip];
    if (lista == null) return false;
    lista.removeWhere((t) => ahora.difference(t) >= kFrenoPorErrores);
    return lista.length >= kErroresDeCodigo;
  }

  Future<void> _conectar(HttpRequest pedido) async {
    if (!WebSocketTransformer.isUpgradeRequest(pedido)) {
      pedido.response.statusCode = HttpStatus.badRequest;
      await pedido.response.close();
      return;
    }
    final ip = pedido.connectionInfo?.remoteAddress.address ?? '';
    final datos = pedido.uri.queryParameters;
    final ws = await WebSocketTransformer.upgrade(pedido);

    // Se acepta la conexión antes de mirar el código: un navegador no deja
    // leer por qué se rechazó, así el celular puede decir qué pasó.
    if (_frenado(ip)) {
      ws.add(jsonEncode({'t': 'espera'}));
      await ws.close(4029, 'espera');
      return;
    }
    // El locutor entra solo con su código, y su código no abre la puerta.
    final esLocutor = datos['r'] == 'locutor';
    final esperado = esLocutor ? _codigoLocutor : _codigo;
    if (esperado == null || datos['c'] != esperado) {
      (_errores[ip] ??= []).add(_ahora());
      ws.add(jsonEncode({'t': 'codigo'}));
      await ws.close(4001, 'codigo');
      return;
    }
    _errores.remove(ip);
    final celular = datos['id']?.trim() ?? '';
    final nombre = datos['p']?.trim() ?? '';
    if (celular.isEmpty ||
        celular.length > 64 ||
        nombre.isEmpty ||
        nombre.length > 40) {
      ws.add(jsonEncode({'t': 'nombre'}));
      await ws.close(4002, 'nombre');
      return;
    }

    if (esLocutor) {
      _conectarLocutor(ws, celular);
      return;
    }
    // Un celular de la puerta no se hace pasar por el locutor (29-nov-2026): leería su chat.
    if (celular.startsWith(idDelLocutorEnElChat(''))) {
      ws.add(jsonEncode({'t': 'nombre'}));
      await ws.close(4002, 'nombre');
      return;
    }

    // Sacado desde la tele (5-dic-2026): vuelve solo escaneando el QR de nuevo. Un celular
    // viejo que se reconecta solo no vuelve a aparecer.
    final escaneo = datos['escaneo'] == '1' || datos['tomar'] == '1';
    if (_sacados.contains(celular)) {
      if (!escaneo) {
        ws.add(jsonEncode({'t': 'sacado'}));
        await ws.close(4004, 'sacado');
        return;
      }
      _sacados.remove(celular);
      alCambiarSacados?.call(Set.of(_sacados));
    }

    // La pestaña (2-dic-2026), en la tele: cada pestaña del navegador tiene su id (una recarga
    // sigue siendo la misma). Una pestaña vieja de este celular que se despierta no saca a la
    // que se está usando; la saca un escaneo (`tomar`) o USAR ESTA. Sin pestaña (una página
    // de antes) o en la notebook, como siempre: queda la última.
    final pestana = datos['k']?.trim();
    final conPestana = pestana != null && pestana.isNotEmpty && pestana.length <= 64;
    final tomar = datos['tomar'] == '1';
    final usar = tomar || datos['usar'] == '1';
    if (esTele && conPestana) {
      final vigente = _pestanaVigente[celular];
      final vigenteViva =
          vigente != null && _conexiones.any((c) => c.celular == celular && c.pestana == vigente);
      if (!usar && vigente != pestana && vigenteViva) {
        ws.add(jsonEncode({'t': 'otra_pestana'}));
        await ws.close(4003, 'otra pestaña');
        return;
      }
      _pestanaVigente[celular] = pestana;
    }

    // Si el mismo celular vuelve (se cortó el wifi y se reconectó), la conexión
    // vieja puede seguir colgada un rato: se cierra.
    for (final vieja
        in _conexiones.where((c) => c.celular == celular).toList()) {
      _conexiones.remove(vieja);
      unawaited(vieja.cerrar(4003, 'reemplazada'));
    }

    // El ping lo contesta solo el navegador: una conexión que no contesta en
    // ese tiempo se da por caída.
    ws.pingInterval = const Duration(seconds: 5);
    final tele = int.tryParse(datos['t'] ?? '');
    final conexion = _Conexion(
      ws,
      celular,
      nombre,
      tele: esTele && tele != null && esTeleValida(tele) ? tele : null,
      pestana: conPestana ? pestana : null,
    );
    // "Las dos" va solo con la misma escuela en las dos teles.
    if (conexion.tele == kLasDosTeles && !_mismaEscuela) conexion.tele = 1;
    // Esta tele tomó la lista de una Tele 1 con su misma escuela (29-nov-2026): no hay otra
    // tele, así que el celular que llega con "Tele 2" es de esta (si no, nadie lo saludaba).
    if (conexion.tele == 2 && _tomoDe.contains(eventoId) && !_teles.containsKey(2) && _deLaTele[2] == null) {
      conexion.tele = 1;
    }
    _conexiones.add(conexion);
    // Su tele (2-dic-2026): la toma si escaneó; si se volvió a conectar, solo si sigue siendo
    // suya o está libre. Lo que pasó se le dice después de la lista.
    if (esTele && conexion.tele != null) _ocupar(conexion, tomar: tomar, avisar: false);
    _anotarPuesto(conexion, conectado: true, salvo: conexion);
    final escuela = _escuelas[_escuelaDe(conexion)];
    conexion.mandar(escuela?.lista ??
        jsonEncode({'t': 'esperando', 's': sesion, if (esTele) 'evento': _escuelaDe(conexion)}));
    if (escuela?.salon != null) conexion.mandar(escuela!.salon!);
    // El chat: lo que ya hubo esta noche para ese celular, y con quién hablar.
    conexion.mandar(
      jsonEncode({
        't': 'chat',
        'todos': [for (final m in _chat.paraElPuesto(celular)) m.toJson()],
      }),
    );
    // Al que llega, siempre (aunque la lista no haya cambiado: vuelve el
    // mismo celular).
    conexion.mandar(_textoDePuestos());
    final respaldo = _textoRespaldo();
    if (respaldo != null) conexion.mandar(respaldo);
    // Con la central en una tele: qué teles hay y quién maneja cada una.
    if (esTele) {
      // La central le cambió la tele: se lo dice ("Las dos" con otra escuela, o la toma).
      if (tele != null && conexion.tele != null && conexion.tele != tele) {
        conexion.mandar(jsonEncode({'t': 'tu_tele', 'n': conexion.tele}));
      }
      // Su tele la tiene otro: se le dice (el cartel tapa la lista).
      _decirQuePerdio(conexion);
      _mandarManejan();
    }

    ws.listen(
      (mensaje) => _mensaje(conexion, mensaje),
      onDone: () => _seFue(conexion),
      onError: (Object _) => _seFue(conexion),
      cancelOnError: true,
    );
  }

  void _seFue(_Conexion conexion) {
    if (!_conexiones.remove(conexion)) return;
    _anotarPuesto(conexion, conectado: false);
    if (esTele) _mandarManejan();
  }

  void _anotarPuesto(
    _Conexion c, {
    required bool conectado,
    _Conexion? salvo,
    bool avisar = true,
  }) {
    _puestos[c.celular] = PuestoConectado(
      celular: c.celular,
      nombre: c.nombre,
      conectado: conectado,
      ultimaVez: _ahora(),
      marcados: _marcados(c.nombre),
      tele: c.tele,
    );
    if (avisar) _avisarPuestos(salvo: salvo);
  }

  void _avisarPuestos({_Conexion? salvo}) {
    for (final entrada in _puestos.entries.toList()) {
      final p = entrada.value;
      _puestos[entrada.key] = PuestoConectado(
        celular: p.celular,
        nombre: p.nombre,
        conectado: p.conectado,
        ultimaVez: p.ultimaVez,
        marcados: _marcados(p.nombre),
        tele: p.tele,
      );
    }
    if (!_cambiosDePuestos.isClosed) _cambiosDePuestos.add(puestos);
    _mandarPuestos(salvo: salvo);
    _mandarCelularesALasTeles();
  }

  /// "Celulares de la puerta" para la Tele 2 (5-dic-2026: en la tele que esté). De los
  /// conectados no va la hora: cambia con cada latido y no se ve.
  String _textoCelulares() => jsonEncode({
        't': 'celulares',
        'lista': [
          for (final p in puestos)
            {...p.toJson(), if (p.conectado) 'ultimaVez': null},
        ],
      });

  String? _ultimosCelulares;

  void _mandarCelularesALasTeles() {
    if (_teles.isEmpty) return;
    final texto = _textoCelulares();
    if (texto == _ultimosCelulares) return;
    _ultimosCelulares = texto;
    for (final t in _teles.values) {
      t.mandar(texto);
    }
  }

  void _mensaje(_Conexion conexion, dynamic mensaje) {
    if (mensaje is! String || mensaje.length > 4096) return;
    final Object? json;
    try {
      json = jsonDecode(mensaje);
    } catch (_) {
      return;
    }
    if (json is! Map<String, dynamic>) return;
    switch (json['t']) {
      case 'hola':
        conexion.mandar(jsonEncode({'t': 'hola'}));
        final antes = _puestos[conexion.celular];
        if (antes != null && _conexiones.contains(conexion)) {
          _anotarPuesto(conexion, conectado: true);
        }
      case 'chat':
        final m = MensajeDePuesto.fromJson(json['m']);
        if (m == null) return;
        // De quién es lo dice la conexión, no el mensaje: nadie escribe con el
        // nombre de otro.
        _repartir(
          MensajeDePuesto(
            id: m.id,
            de: conexion.celular,
            deNombre: conexion.nombre,
            para: m.para,
            texto: m.texto,
            hora: _ahora(),
          ),
        );
      case 'tele':
        // "Tu tele" (24-nov-2026): el celular cambió de tele.
        final n = json['n'];
        if (!esTele || n is! int || !esTeleValida(n)) return;
        if (n == kLasDosTeles && !_mismaEscuela) {
          conexion.mandar(jsonEncode({
            't': 'aviso',
            'texto': '"Las dos" va solo con la misma escuela en las dos teles.',
          }));
          conexion.mandar(jsonEncode({'t': 'tu_tele', 'n': conexion.tele}));
          return;
        }
        final antes = _escuelaDe(conexion);
        _ponerTele(conexion, n);
        // Otra tele con otra escuela: lo de esa escuela.
        if (_escuelaDe(conexion) != antes) _mandarEscuelaA(conexion);
        // Elegirla en TU TELE es tomarla (2-dic-2026): si la tenía otro, ahora es de este.
        _ocupar(conexion, tomar: true);
        _anotarPuesto(conexion, conectado: true);
      case 'tomar':
        // VOLVER A TOMAR LA TELE (2-dic-2026): se la habían tomado o liberado.
        if (!esTele || conexion.tele == null) return;
        _ocupar(conexion, tomar: true);
      case 'soltar':
        // DESVINCULARME (2-dic-2026): sus teles quedan libres y el celular se va. Desde el
        // 5-dic también sale de la lista de la tele, y anda con la central de Recepción.
        if (esTele) _ocupacion.soltar(conexion.celular);
        _pestanaVigente.remove(conexion.celular);
        conexion
          ..perdio = null
          ..perdioPor = null
          ..mandar(jsonEncode({'t': 'soltado'}));
        // Ya no está: sin esto, al cerrarse volvía a la lista como "sin señal".
        _conexiones.remove(conexion);
        _puestos.remove(conexion.celular);
        // Siempre, aunque no tuviera ninguna: se olvida también la que se le había sacado.
        if (esTele) _cambioLaOcupacion();
        _avisarPuestos();
      case 'escuela':
        // CAMBIAR LA ESCUELA de una tele, desde el celular (sin PIN).
        final n = json['tele'];
        final evento = json['evento'];
        if (!esTele || n is! int || evento is! String) return;
        if (_deLaTele[n] == evento) return;
        if (!cambiarEscuelaDeTele(n, evento, por: conexion.nombre)) {
          conexion.mandar(jsonEncode({
            't': 'aviso',
            'texto': n >= 2 && !_teles.containsKey(n)
                ? 'La ${nombreDeLaTele(n)} no está conectada: cambiale la escuela cuando vuelva.'
                : 'Esa escuela no está en esta tele.',
          }));
        }
      case 'girar':
        // GIRAR desde el celular, sin PIN: Horizontal · Vertical · Dar vuelta.
        final n = json['tele'];
        final como = json['como'];
        if (!esTele || n is! int || como is! String || !_girosQueSePiden.contains(como)) return;
        if (n == 1) {
          alGirarTele1?.call(como);
        } else {
          _teles[n]?.mandar(jsonEncode({'t': 'girar', 'como': como}));
        }
        final aviso = '${conexion.nombre} giró la ${nombreDeLaTele(n)}';
        for (final c in _conexiones) {
          if (!identical(c, conexion) && (c.tele == n || c.tele == kLasDosTeles)) {
            c.mandar(jsonEncode({'t': 'aviso', 'texto': aviso}));
          }
        }
      case 'contesta':
        final id = json['id'];
        final cambiar = json['cambiar'];
        if (!esTele || id is! String || cambiar is! bool) return;
        _contestar(conexion, id, cambiar);
      case 'pedido':
        final leido = PedidoPuerta.fromJson(json);
        if (leido == null) return;
        // Sin tele en el pedido, la que eligió el celular. Con la central en
        // la notebook no hay teles: como siempre.
        var pedido = esTele
            ? leido.conTele(leido.tele ?? conexion.tele)
            : leido.conTele(null);
        // En la tele saluda solo la que la ocupa (5-dic-2026): lo de las demás entra igual y
        // todos lo ven al instante, pero ninguna tele lo saluda.
        if (esTele && pedido.que == QuePide.ingresar) {
          final suya = _teleQueSaluda(conexion, pedido.tele);
          pedido = suya == null ? pedido.conTele(null).sinSaludo() : pedido.conTele(suya);
        }
        // La escuela del pedido: la que miraba el celular al tocarlo (en la
        // tele), o la de su tele.
        final evento = esTele ? leido.evento : null;
        if (evento != null) atender(evento);
        final escuela = _escuelas[evento] ?? _escuelas[_escuelaDe(conexion)]!;
        // De a uno, con la PC: cada pedido mira la base después del anterior.
        unawaited(
          escuela.resolvedor.resolver(pedido, conexion.nombre).then((respuesta) {
            conexion.mandar(jsonEncode(respuesta));
            if (respuesta['ok'] == true && respuesta['hizo'] != 'nada') {
              _avisarPuestos();
            }
          }),
        );
    }
  }

  // ── La Tele 2 (24-nov-2026) ───────────────────────────────────────────────

  /// Lo que la Tele 2 sabe de la central: el código de los celulares (para su QR), el
  /// del locutor (29-nov: para su QR y para el salto) y las escuelas.
  String _textoCentral() => jsonEncode({
        't': 'central',
        'codigo': _codigo,
        'codigoLocutor': ?_codigoLocutor,
        'evento': eventoId,
        'escuelas': atiende,
      });

  /// **Dónde está la Tele 2** (29-nov-2026, el salto a la Tele 2): la dirección desde la
  /// que se conectó. Queda aunque la Tele 2 se corte un rato: si la Tele 1 se apaga, los
  /// celulares y el locutor la buscan ahí ([SaltoALaTele2]).
  String? get respaldo => _respaldo;
  String? _respaldo;

  String? _textoRespaldo() =>
      _respaldo == null ? null : jsonEncode({'t': 'respaldo', 'dir': _respaldo});

  void _ponerRespaldo(String? ip) {
    final dir = SaltoALaTele2.direccionValida(ip);
    if (dir == null || dir == _respaldo) return;
    _respaldo = dir;
    final texto = _textoRespaldo()!;
    for (final c in [..._conexiones, ..._locutores]) {
      c.mandar(texto);
    }
  }

  /// La Tele 2 se conecta con el número del evento, como las cajas de la barra:
  /// es la misma app, con la misma fiesta bajada en la oficina. Desde el
  /// 25-nov-2026 puede tener otra escuela: la Tele 1 la atiende también.
  Future<void> _conectarTele(HttpRequest pedido) async {
    if (!WebSocketTransformer.isUpgradeRequest(pedido)) {
      pedido.response.statusCode = HttpStatus.badRequest;
      await pedido.response.close();
      return;
    }
    final datos = pedido.uri.queryParameters;
    final ipDeLaTele = pedido.connectionInfo?.remoteAddress.address;
    final ws = await WebSocketTransformer.upgrade(pedido);
    final numero = int.tryParse(datos['n'] ?? '');
    final evento = datos['evento'] ?? '';
    if (!esTele ||
        !conoce(evento) ||
        numero == null ||
        numero < 2 ||
        numero > kTelesDeLaNoche) {
      ws.add(jsonEncode({'t': 'evento'}));
      await ws.close(4001, 'evento');
      return;
    }
    final vieja = _teles.remove(numero);
    if (vieja != null) unawaited(vieja.cerrar(4003, 'reemplazada'));
    // Una tele que vuelve como Tele 2 (la Tele 1 que se había apagado, 29-nov): su
    // escuela ya no está "sin tele", y la toma terminó.
    if (numero == 2) {
      _escuelaSinTele = null;
      _tomoDe.remove(evento);
    }
    ws.pingInterval = const Duration(seconds: 5);
    atender(evento);
    final antes = _deLaTele[numero];
    final t = _ConexionTele(ws, numero, evento);
    _teles[numero] = t;
    _deLaTele[numero] = evento;
    t.mandar(_textoCentral());
    // El salto a la Tele 2 (29-nov): los celulares y el locutor saben dónde está.
    if (numero == 2) _ponerRespaldo(ipDeLaTele);
    final tiempos = _tiemposDeTele[numero];
    if (tiempos != null) {
      t.mandar(jsonEncode({'t': 'tiempos', 'tiempos': tiempos.toJson()}));
    }
    _mandarNombres(t); // Antes que las filas: un ingreso ya saluda con lo nombrado.
    _mandarFilas(t);
    // Los celulares de la puerta (5-dic-2026), siempre al que llega.
    t.mandar(_textoCelulares());
    // Sus celulares, con lo de su escuela si volvió con otra; y los de "Las
    // dos", a la Tele 1 si ya no tienen la misma escuela.
    if (antes != evento) {
      for (final c in _conexiones) {
        if (c.tele == kLasDosTeles && !_mismaEscuela) {
          _ponerTele(c, 1);
          c.mandar(jsonEncode({'t': 'tu_tele', 'n': 1}));
        }
        if (c.tele == numero) _mandarEscuelaA(c);
      }
      _soltarSinTele();
    }
    _mandarManejan();
    ws.listen(
      (mensaje) => _mensajeDeTele(t, mensaje),
      onDone: () => _seFueTele(t),
      onError: (Object _) => _seFueTele(t),
      cancelOnError: true,
    );
  }

  void _seFueTele(_ConexionTele t) {
    if (!identical(_teles[t.numero], t)) return;
    _teles.remove(t.numero);
    _avisarTeles();
  }

  void _mensajeDeTele(_ConexionTele t, dynamic mensaje) {
    if (mensaje is! String || mensaje.length > 4096) return;
    final Object? json;
    try {
      json = jsonDecode(mensaje);
    } catch (_) {
      return;
    }
    if (json is! Map<String, dynamic>) return;
    switch (json['t']) {
      case 'hola':
        t.mandar(jsonEncode({'t': 'hola'}));
      case 'tiempos':
        // Los segundos con que la Tele 2 arrancó: los celulares de esa tele
        // los ven y los cambian desde ahí.
        final tiempos = TiemposAMano.fromJson(json['tiempos']);
        if (tiempos == null || _tiemposDeTele[t.numero] == tiempos) return;
        _tiemposDeTele[t.numero] = tiempos;
        alCambiarTiemposDeTele?.call(t.numero, tiempos);
        for (final e in _escuelas.values) {
          if (e.puerta != null) _mandarLista(e);
        }
      case 'escuela':
        // La Tele 2 cambió de escuela con su control (25-nov-2026).
        final evento = json['evento'];
        if (evento is! String) return;
        final por = json['por'];
        final cambio = cambiarEscuelaDeTele(
          t.numero,
          evento,
          por: por is String && por.isNotEmpty && por.length <= 40 ? por : null,
          yaCambio: true,
        );
        // Una escuela que esta tele no conoce: la Tele 2 se queda donde estaba
        // para la central (sus celulares, con lo de antes).
        if (!cambio && _deLaTele[t.numero] != evento) {
          t.mandar(jsonEncode({'t': 'aviso', 'texto': 'La Tele 1 no tiene esa escuela.'}));
        }
        t.mandar(jsonEncode({'t': 'escuelas', 'escuelas': atiende}));
      case 'liberar':
        // LIBERAR ESTA TELE desde el menú de la Tele 2 (2-dic-2026).
        liberarTele(t.numero);
      case 'sacar':
        // SACAR un celular desde el menú de la Tele 2 (5-dic-2026).
        final celular = json['celular'];
        if (celular is String && celular.isNotEmpty && celular.length <= 64) sacarCelular(celular);
      case 'sacar_los_que_no_estan':
        sacarLosQueNoEstan();
    }
  }

  // ── La página del celular ─────────────────────────────────────────────────

  /// La sirve la misma función que la página de la barra ([ServirArchivos]).
  Future<void> _servirArchivo(HttpRequest pedido) => ServirArchivos.servir(pedido, paginaDelCelular);
}

/// Lo de cada escuela que atiende la central (25-nov-2026): su fila de
/// pedidos con sus marcas, su lista, sus segundos, su salón y sus filas.
class _Escuela {
  _Escuela(this.eventoId, this.resolvedor);

  final String eventoId;
  final ResolvedorDePedidos resolvedor;
  PuertaDelEvento? puerta;

  /// El último mensaje con la lista.
  String? lista;
  TiemposAMano? tiempos;

  /// Cómo se llama el evento, para el encabezado del celular: "ESCUELA NORMAL —
  /// Egresados (12/12) · masivo".
  String? titulo;

  /// El mensaje del salón, o null.
  String? salon;

  /// La lista de la puerta fila por fila, para copiarla en la Tele 2.
  final filas = <String, Invitado>{};

  /// Cómo lo nombran, por id de contrato, para copiarlo en la Tele 2.
  final nombres = <String, ComoLoNombran>{};
}

/// "La Tele 1 cambió a ESCUELA B": a qué tele se le pregunta y a qué escuela.
class _Pregunta {
  _Pregunta(this.tele, this.evento, this.deTele);
  final int tele;
  final String evento;

  /// La tele que cambió y por eso se pregunta.
  final int deTele;
  Timer? vence;
}

class _Conexion {
  _Conexion(this.ws, this.celular, this.nombre, {this.tele, this.pestana});

  final WebSocket ws;
  final String celular;
  final String nombre;

  /// "Tu tele": la que eligió el celular.
  int? tele;

  /// La pestaña del navegador (2-dic-2026), o null con una página de antes.
  final String? pestana;

  /// La tele que le tomaron o liberaron (2-dic-2026): su celular muestra el cartel hasta
  /// VOLVER A TOMAR. Null: la ocupa (o no eligió).
  int? perdio;

  /// Quién se la tomó (null: la liberó la tele).
  String? perdioPor;

  void mandar(String mensaje) {
    try {
      ws.add(mensaje);
    } catch (_) {
      // Ya se cerró: el aviso de que se fue llega por su lado.
    }
  }

  Future<void> cerrar(int codigo, String motivo) async {
    try {
      await ws.close(codigo, motivo).timeout(const Duration(seconds: 2));
    } catch (_) {}
  }
}

/// La Tele 2, del lado de la Tele 1: qué filas ya tiene y qué escuela muestra.
class _ConexionTele extends _Conexion {
  _ConexionTele(WebSocket ws, this.numero, this.escuela)
      : super(ws, 'tele-$numero', 'Tele $numero');

  final int numero;
  String escuela;

  /// La firma de cada fila que ya se le mandó.
  final enviadas = <String, String>{};

  /// La firma de cada fila de cómo lo nombran que ya se le mandó.
  final nombresEnviados = <String, String>{};
}
