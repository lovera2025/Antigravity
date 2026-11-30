import 'package:arguello_events/features/eventos/repositories/lugares_vistos_repository.dart';
import 'package:arguello_events/models/lugar_visto.dart';

/// `lugares_vistos` (v86) en memoria, para las pruebas y las ventanas de prueba:
/// sin esto, la foto del sorteo (`fotoDeLosLugaresProvider`) y el guardado de
/// la ficha (`guardarEdicionDeAlumno`) irían a la base de la PC, y en
/// `flutter test` la pantalla se queda esperando.
class LugaresVistosEnMemoria extends LugaresVistosRepository {
  final List<LugarVisto> filas = [];

  @override
  Future<void> anotar(LugarVisto visto) async => filas.add(visto);

  @override
  Future<List<LugarVisto>> delEvento(String eventoId) async => [
        for (final f in filas)
          if (f.eventoId == eventoId) f,
      ];
}
