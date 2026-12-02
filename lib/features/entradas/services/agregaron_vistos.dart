import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../eventos/services/agregaron_despues.dart';

/// Lo que ya se le avisó a alguien de "agregaron después del sorteo": el
/// sorteo de entonces y, por familia, lo que había agregado.
class LoYaAvisado {
  /// `AgregaronDespues.sorteoComoTexto` de cuando se avisó.
  final String? sorteo;

  /// Por familia (id del alumno), "mesas|sillas".
  final Map<String, String> familias;

  const LoYaAvisado({this.sorteo, this.familias = const {}});

  static const nada = LoYaAvisado();
}

/// **El aviso de quienes agregaron después del sorteo sale una sola vez**
/// (1-dic-2026, pedido del usuario: "cada vez que entro me avisa y debo apretar
/// Entendido, y es molesto; una vez puesto Entendido ya estaría; si se agrega
/// uno nuevo, sí"). Acá se recuerda, **en el equipo**, qué se le avisó a cada
/// persona en cada fiesta: vuelve a salir solo con una familia nueva, una que
/// agregó más o un sorteo nuevo (`AgregaronDespues.nuevasContra`).
///
/// Va en las preferencias del equipo, como el diseño de la barra: no es un
/// dato de la venta ni cruza a otro equipo. **Nunca tira**: si no se puede
/// leer, es como si no se hubiera avisado (el aviso sale); si no se puede
/// guardar, saldrá otra vez.
class AgregaronVistos {
  const AgregaronVistos();

  /// [persona]: el id del operador, o `jefe`.
  static String clave(String eventoId, String persona) =>
      'entradas.agregaron_vistos.$eventoId.$persona';

  Future<LoYaAvisado> leer({required String eventoId, required String persona}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final texto = prefs.getString(clave(eventoId, persona));
      if (texto == null || texto.isEmpty) return LoYaAvisado.nada;
      final m = jsonDecode(texto);
      if (m is! Map) return LoYaAvisado.nada;
      final familias = m['familias'];
      return LoYaAvisado(
        sorteo: m['sorteo'] as String?,
        familias: familias is Map
            ? {for (final e in familias.entries) '${e.key}': '${e.value}'}
            : const {},
      );
    } catch (_) {
      return LoYaAvisado.nada;
    }
  }

  /// Anota que a [persona] ya se le avisó de todo lo de [agregaron].
  Future<void> anotar({
    required String eventoId,
    required String persona,
    required AgregaronDespues agregaron,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        clave(eventoId, persona),
        jsonEncode({
          'sorteo': agregaron.sorteoComoTexto,
          'familias': agregaron.loAvisado,
        }),
      );
    } catch (_) {
      // Sin guardar, el aviso sale otra vez: no se pierde nada.
    }
  }
}

/// Lo que recuerda este equipo de los avisos ya vistos. Los tests lo dejan
/// como está: las preferencias de prueba arrancan vacías.
final agregaronVistosProvider =
    Provider<AgregaronVistos>((ref) => const AgregaronVistos());
