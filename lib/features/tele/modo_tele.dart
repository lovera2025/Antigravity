import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/evento.dart';
import '../common/utils/dia_de_la_fiesta.dart';

/// Qué es este equipo en el salón (la tele es el tótem, 24-nov-2026).
///
/// - **Tele 1 (principal):** dibuja el tótem y **es la central de la puerta**:
///   los celulares de las recepcionistas escanean su QR y marcan en su base. La
///   Tele 2 se le engancha.
/// - **Tele 2:** dibuja el tótem con una copia de la lista de la Tele 1, y
///   saluda lo de su recepcionista.
enum PapelDeLaTele {
  principal,
  segunda;

  int get numero => this == principal ? 1 : 2;
  String get nombre => 'Tele $numero';
}

/// El modo tele de este equipo: se elige una vez, en modo jefe, y queda. Desde
/// ahí la app abre derecho en el tótem, sin PIN, y **desde la tele no hay
/// camino al panel ni a cobrar**: salir pide el PIN del jefe.
@immutable
class ModoTele {
  final PapelDeLaTele papel;

  /// La dirección de la Tele 1 escrita a mano en la Tele 2 ("192.168.0.10:8787"),
  /// si el router no deja que se encuentren solas.
  final String? direccionAMano;

  /// El fondo animado del tótem cuesta en una tele chica: con esto va quieto.
  final bool fondoQuieto;

  const ModoTele(
    this.papel, {
    this.direccionAMano,
    this.fondoQuieto = false,
  });

  int get numero => papel.numero;

  ModoTele con({String? direccionAMano, bool? fondoQuieto, bool sinDireccion = false}) =>
      ModoTele(
        papel,
        direccionAMano: sinDireccion ? null : (direccionAMano ?? this.direccionAMano),
        fondoQuieto: fondoQuieto ?? this.fondoQuieto,
      );

  Map<String, Object?> toJson() => {
        'papel': papel.name,
        if (direccionAMano != null) 'direccion': direccionAMano,
        if (fondoQuieto) 'fondo_quieto': true,
      };

  static ModoTele? fromJson(Object? json) {
    if (json is! Map) return null;
    final papel = PapelDeLaTele.values.where((p) => p.name == json['papel']).firstOrNull;
    if (papel == null) return null;
    final d = json['direccion'];
    return ModoTele(
      papel,
      direccionAMano: d is String && d.trim().isNotEmpty ? d.trim() : null,
      fondoQuieto: json['fondo_quieto'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ModoTele &&
      other.papel == papel &&
      other.direccionAMano == direccionAMano &&
      other.fondoQuieto == fondoQuieto;

  @override
  int get hashCode => Object.hash(papel, direccionAMano, fondoQuieto);
}

/// El modo tele guardado en este equipo. Se lee antes de abrir la app
/// (`main.dart`): así la tele arranca derecho en el tótem.
class ModoTeleGuardado {
  static const clave = 'modo_tele_v1';

  /// La fiesta que se eligió con el control, si había más de una esa noche.
  static const claveFiesta = 'modo_tele_fiesta_v1';

  static ModoTele? _leido;
  static ModoTele? get leido => _leido;

  /// La fiesta elegida, leída al abrir.
  static String? _fiestaLeida;
  static String? get fiestaLeida => _fiestaLeida;

  static Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final crudo = prefs.getString(clave);
      _leido = crudo == null ? null : ModoTele.fromJson(jsonDecode(crudo));
      _fiestaLeida = prefs.getString(claveFiesta);
    } catch (e) {
      debugPrint('El modo tele no se pudo leer: $e');
      _leido = null;
    }
  }

  static Future<void> guardar(ModoTele? modo) async {
    _leido = modo;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (modo == null) {
        _fiestaLeida = null;
        await prefs.remove(clave);
        await prefs.remove(claveFiesta);
      } else {
        await prefs.setString(clave, jsonEncode(modo.toJson()));
      }
    } catch (e) {
      debugPrint('El modo tele no se pudo guardar: $e');
    }
  }

  static Future<String?> fiestaElegida() async {
    try {
      return (await SharedPreferences.getInstance()).getString(claveFiesta);
    } catch (_) {
      return null;
    }
  }

  static Future<void> elegirFiesta(String eventoId) async {
    _fiestaLeida = eventoId;
    try {
      await (await SharedPreferences.getInstance()).setString(claveFiesta, eventoId);
    } catch (_) {}
  }
}

/// **La escuela que muestra esta tele** (25-nov-2026), elegida con el control
/// o desde el celular de la recepción. Null: la que viene ([FiestaDeLaTele]).
/// Queda guardada en el equipo. Vive acá, y no en la pantalla, porque también
/// la cambia la central (un celular la pide) y la Tele 2 (se la pide la Tele 1).
final fiestaDeLaTeleProvider =
    NotifierProvider<FiestaDeLaTeleNotifier, String?>(FiestaDeLaTeleNotifier.new);

class FiestaDeLaTeleNotifier extends Notifier<String?> {
  @override
  String? build() {
    // Si no se leyó al abrir (las pruebas), se lee ahora.
    if (ModoTeleGuardado.fiestaLeida == null) {
      ModoTeleGuardado.fiestaElegida().then((id) {
        if (id != null && ref.mounted && state == null) state = id;
      }).ignore();
    }
    return ModoTeleGuardado.fiestaLeida;
  }

  Future<void> elegir(String eventoId) async {
    state = eventoId;
    await ModoTeleGuardado.elegirFiesta(eventoId);
  }
}

/// Lo que la tele dice un rato en un cartel chico: "Caro pasó la Tele 1 a
/// ESCUELA B" (25-nov-2026). Con su número: el mismo texto dos veces se
/// muestra dos veces.
final avisoEnLaTeleProvider =
    NotifierProvider<AvisoEnLaTele, (int, String)?>(AvisoEnLaTele.new);

class AvisoEnLaTele extends Notifier<(int, String)?> {
  var _n = 0;

  @override
  (int, String)? build() => null;

  void decir(String texto) => state = (++_n, texto);
}

/// El modo tele de este equipo, o null (lo de siempre). Las pruebas lo
/// reemplazan: en la ventana de prueba hay dos teles en el mismo proceso.
final modoTeleProvider = NotifierProvider<ModoTeleNotifier, ModoTele?>(ModoTeleNotifier.new);

class ModoTeleNotifier extends Notifier<ModoTele?> {
  @override
  ModoTele? build() => ModoTeleGuardado.leido;

  Future<void> poner(ModoTele? modo) async {
    final papelAntes = state?.papel;
    state = modo;
    await ModoTeleGuardado.guardar(modo);
    // Un papel puesto a mano (o por la toma) vale: ya no es "Tele 2 solo por esta noche". Solo
    // si cambió el papel (revisión del 2-dic): el fondo quieto o la dirección escrita de la
    // Tele 1 no la borran, o al otro día amanecían dos Tele 2.
    if (modo?.papel != papelAntes) await VueltaComoTele2.borrar();
  }

  /// **La Tele 1 que vuelve y ve que otra tomó su lista** se pone como Tele 2 **solo por
  /// esa noche** ([noche], la del código) (2-dic-2026): la noche siguiente vuelve sola a ser
  /// la Tele 1 ([VueltaComoTele2]). Antes quedaba Tele 2 para siempre y, después de una
  /// prueba, las dos teles amanecían como Tele 2.
  Future<void> ponerComoTele2PorEstaNoche(ModoTele modo, String noche) async {
    await poner(modo);
    await VueltaComoTele2.anotar(noche);
  }
}

/// **"Tele 2 solo por esta noche"** (2-dic-2026): la noche en que la Tele 1 pasó a Tele 2
/// porque otra tele tenía su lista. Otra noche, vuelve a ser la Tele 1.
abstract final class VueltaComoTele2 {
  static const clave = 'tele_vuelta_como_tele2_v1';

  static Future<void> anotar(String noche) async {
    try {
      await (await SharedPreferences.getInstance()).setString(clave, noche);
    } catch (e) {
      debugPrint('VueltaComoTele2.anotar: $e');
    }
  }

  static Future<String?> leer() async {
    try {
      return (await SharedPreferences.getInstance()).getString(clave);
    } catch (_) {
      return null;
    }
  }

  static Future<void> borrar() async {
    try {
      await (await SharedPreferences.getInstance()).remove(clave);
    } catch (_) {}
  }
}

/// Qué fiesta muestra la tele.
///
/// **La que viene**, empezando por la de hoy (y la de anoche hasta el mediodía:
/// [primerDiaDeLasFiestasQueVienen]): en la oficina, el día antes, la tele ya
/// muestra la del sábado para ver que quedó lista. Si ese día hay más de una,
/// [paraElegir] trae las de ese día y la tele pregunta con el control; si ya se
/// eligió una ([elegida]) y sigue en la lista, va esa.
@immutable
class FiestaDeLaTele {
  /// La que se muestra, o null si hay que elegir (o no hay ninguna).
  final Evento? fiesta;

  /// Las del mismo día que la primera, si son más de una.
  final List<Evento> paraElegir;

  /// Todas las que vienen, para cambiar con el control.
  final List<Evento> todas;

  const FiestaDeLaTele({this.fiesta, this.paraElegir = const [], this.todas = const []});

  bool get hayQueElegir => fiesta == null && paraElegir.length > 1;
  bool get ninguna => fiesta == null && paraElegir.isEmpty;

  static FiestaDeLaTele de(List<Evento> eventos, DateTime ahora, {String? elegida}) {
    final vienen = enElOrdenDeLasFiestas(
      eventos.where((e) => !laFiestaYaPaso(e, ahora)),
      ahora,
    );
    if (vienen.isEmpty) return const FiestaDeLaTele();
    final yaElegida = vienen.where((e) => e.id == elegida).firstOrNull;
    if (yaElegida != null) {
      return FiestaDeLaTele(fiesta: yaElegida, todas: vienen);
    }
    final primera = vienen.first.fechaEvento;
    final delMismoDia = [
      for (final e in vienen)
        if (e.fechaEvento.year == primera.year &&
            e.fechaEvento.month == primera.month &&
            e.fechaEvento.day == primera.day)
          e,
    ];
    if (delMismoDia.length > 1) {
      return FiestaDeLaTele(paraElegir: delMismoDia, todas: vienen);
    }
    return FiestaDeLaTele(fiesta: vienen.first, todas: vienen);
  }
}
