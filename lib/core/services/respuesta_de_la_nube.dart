import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/sync_queue.dart';

// **Algo está subido solo cuando la nube lo dice en su respuesta, con esa fila**
// (6-dic-2026, pedido del usuario: "que por un error de subida o fallido no invente
// que subió y no sea que no suba nada: que suba y confirme que realmente subió lo
// pendiente").
//
// Hasta acá el motor daba por subida una fila con cualquier respuesta sin error. Pero
// un cambio (`update`) o un borrado que no encuentran la fila contestan "listo" sin
// tocar nada: así se perdía un ingreso marcado en la Tele 2 sobre una fila que la Tele 1
// todavía no había subido. Y un error que decía "unique" se descartaba como si ya
// estuviera en la nube. Esto decide las dos cosas en un solo lugar: cómo se sube una
// entrada de la cola pidiéndole a la nube que devuelva lo escrito, y qué quiso decir la
// nube con un error.

/// Si un error quiere decir que **la nube no está**, y no que rechazó lo que se le
/// mandó (6.3.3).
///
/// Es lo que separa "no hay a quién preguntarle" —esperar y volver a probar— de "la
/// fila tiene un problema" —que se queda en la cola, contada—. Por el texto y no por el
/// tipo: el motor también se arma en la web, donde los errores de red no son los de
/// `dart:io`.
///
/// Cuenta como caída: sin red o sin respuesta (`SocketException`, `ClientException`,
/// una espera vencida), un 5xx de la puerta de entrada (el 504/522/524 del 6-nov), y los
/// errores de Postgres que dicen que la base no atiende (no se pudo conectar, se está
/// apagando, una consulta que se cortó por tiempo con la base trabada).
bool esCaidaDeLaNube(Object e) {
  if (e is TimeoutException) return true;
  if (e is PostgrestException) {
    final codigo = e.code ?? '';
    if (RegExp(r'^5\d\d$').hasMatch(codigo)) return true;
    if (codigo.startsWith('PGRST00')) return true;
    return const {'57014', '57P01', '57P02', '57P03', '08000', '08001', '08006'}
        .contains(codigo);
  }
  final texto = '${e.runtimeType} $e';
  const seniales = [
    'SocketException',
    'ClientException',
    'HandshakeException',
    'Failed host lookup',
    'Connection refused',
    'Connection reset',
    'Connection closed',
    'Network is unreachable',
    'timed out',
  ];
  return seniales.any(texto.contains);
}

/// Qué quiso decir la nube con un error.
enum QueDijoLaNube {
  /// No está: sin red, sin respuesta, la base caída ([esCaidaDeLaNube]). No es culpa de
  /// la fila: se espera y se vuelve a probar.
  noEsta,

  /// Falta el padre (23503): la fila apunta a otra que la nube todavía no tiene. Es el
  /// único caso en que se vuelve a subir el padre.
  faltaElPadre,

  /// La nube no deja (42501, la sesión vencida o cerrada): no es culpa de la fila; todas
  /// van a fallar igual hasta que se vuelva a entrar.
  sinPermiso,

  /// La nube rechazó esa fila por una regla suya (un único repetido, un valor no
  /// permitido, una columna que no existe…) o no la confirmó: queda en la cola, contada
  /// y a la vista.
  rechazo,
}

/// Qué quiso decir la nube con [e]. **Por el código, nunca por el texto**: hasta el
/// 6-dic cualquier error que dijera "violates" se tomaba como "falta el padre" (también
/// el de los permisos, y entonces se volvía a subir el padre con la copia vieja de esta
/// PC), y uno que dijera "unique" se sacaba de la cola como si ya estuviera arriba.
QueDijoLaNube queDijoLaNube(Object e) {
  if (esCaidaDeLaNube(e)) return QueDijoLaNube.noEsta;
  if (e is SinSesionParaSubir) return QueDijoLaNube.sinPermiso;
  if (e is PostgrestException) {
    final codigo = e.code ?? '';
    if (codigo == '23503') return QueDijoLaNube.faltaElPadre;
    if (const {'42501', 'PGRST301', 'PGRST302', 'PGRST303', '401', '403'}.contains(codigo)) {
      return QueDijoLaNube.sinPermiso;
    }
  }
  return QueDijoLaNube.rechazo;
}

/// Lo que dice el motor cuando la nube no acepta lo de esta sesión (vencida o cerrada).
const kSinPermisoParaSubir = 'La nube no aceptó: hay que volver a entrar';

/// El motivo de un error que quedó anotado en la cola, en palabras para la pantalla
/// (6-dic-2026): lo que la nube no aceptó se dice, no se esconde.
String motivoEnPalabras(String? error) {
  final e = error ?? '';
  if (e.startsWith('SIN_PERMISO') || e.contains('SIN_SESION')) return 'hay que volver a entrar';
  if (e.contains('NO_CONFIRMADA')) return 'la nube no la confirmó';
  if (e.startsWith('ESPERANDO_PADRE') || e.startsWith('ERROR_PERMANENTE')) {
    return 'falta subir algo que va antes';
  }
  return 'la nube la rechazó';
}

/// La nube contestó sin error pero no devolvió la fila: no se puede decir que subió.
class NoLaConfirmo implements Exception {
  final String motivo;
  const NoLaConfirmo(this.motivo);

  @override
  String toString() => 'NO_CONFIRMADA: $motivo';
}

/// Sin una sesión, la nube ignora en silencio un borrado (o un cambio): no se manda.
class SinSesionParaSubir implements Exception {
  const SinSesionParaSubir();

  @override
  String toString() => 'SIN_SESION: hay que volver a entrar para subir';
}

/// **La fila que se quería cambiar ya no está en la nube, y es de una tabla que se borra a
/// mano** (un pago, un alumno, una sesión de caja…): la borró otro equipo. El cambio no
/// se sube —subir la fila entera la haría revivir, como el pago de ARAUCARIA en la
/// 6.1.1— y gana el borrado: la entrada sale de la cola y la revisión de lo borrado saca
/// la fila de este equipo. Lo encontró la revisión independiente de la 6.9.14 (6-dic-2026).
class SeBorroEnLaNube implements Exception {
  const SeBorroEnLaNube(this.tabla, this.id);
  final String tabla;
  final String id;

  @override
  String toString() => 'SE_BORRO_EN_LA_NUBE: $tabla/$id ya no está allá (la borró otro equipo)';
}

/// **Sube una operación de la cola y vuelve solo si la nube confirmó esa fila.**
///
/// - Alta: `upsert` pidiendo de vuelta el id; si no vuelve, no subió.
/// - Cambio: `update` pidiendo de vuelta el id. **Si la nube no tiene la fila** (contesta
///   sin tocar nada), se sube la fila entera de este equipo ([filaEntera], ya limpia
///   para la nube) con un `upsert`, también confirmado. Sin la fila entera, no subió.
///   **Salvo en una tabla que se borra a mano ([seBorraAMano])**: ahí se pregunta si la
///   fila está; si no está, la borró otro equipo y se tira [SeBorroEnLaNube] (nunca se la
///   vuelve a crear). Lo de la fila entera es para lo que otro equipo le pasó a este sin
///   subirlo (la lista de la puerta de la Tele 1, lo de la barra).
/// - Borrado: solo con [haySesion] (sin sesión la nube lo ignora en silencio). Que no
///   borre nada está bien: la fila no estaba, que es lo que se quería.
///
/// [payload] ya va limpio para la nube. Tira [NoLaConfirmo], [SinSesionParaSubir] o el
/// error de la nube: quien llama decide con [queDijoLaNube].
Future<void> subirConfirmando(
  SupabaseClient nube, {
  required String tabla,
  required SyncOperation operacion,
  required String id,
  required Map<String, dynamic> payload,
  required bool haySesion,
  Future<Map<String, dynamic>?> Function()? filaEntera,
  bool seBorraAMano = false,
}) async {
  Future<void> upsertConfirmado(Map<String, dynamic> fila) async {
    final escritas = await nube.from(tabla).upsert(fila).select('id');
    if (!_devolvio(escritas, id)) {
      throw NoLaConfirmo('la nube no devolvió $tabla/$id al guardarla');
    }
  }

  switch (operacion) {
    case SyncOperation.insert:
      await upsertConfirmado(payload);
    case SyncOperation.update:
      if (!haySesion) throw const SinSesionParaSubir();
      final cambio = Map<String, dynamic>.from(payload)..remove('id');
      final tocadas = await nube.from(tabla).update(cambio).eq('id', id).select('id');
      if (_devolvio(tocadas, id)) return;
      if (seBorraAMano) {
        // Antes de dar por borrada la fila, se pregunta: si está y no la dejó cambiar,
        // no subió (queda en la cola, contada).
        final esta = await nube.from(tabla).select('id').eq('id', id);
        if (_devolvio(esta, id)) {
          throw NoLaConfirmo('la nube tiene $tabla/$id pero no la dejó cambiar');
        }
        throw SeBorroEnLaNube(tabla, id);
      }
      // La nube no tiene la fila: otro equipo se la pasó a este sin subirla (la Tele 1 a
      // la Tele 2, una tablet a la central). Se sube entera.
      final entera = await filaEntera?.call();
      if (entera == null) {
        throw NoLaConfirmo('la nube no tiene $tabla/$id y este equipo tampoco la tiene entera');
      }
      await upsertConfirmado(entera);
    case SyncOperation.delete:
      if (!haySesion) throw const SinSesionParaSubir();
      await nube.from(tabla).delete().eq('id', id);
  }
}

bool _devolvio(Object? respuesta, String id) =>
    respuesta is List && respuesta.any((f) => f is Map && f['id']?.toString() == id);
