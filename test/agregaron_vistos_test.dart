// El aviso de quienes agregaron después del sorteo sale UNA sola vez (1-dic-2026,
// pedido del usuario: "cada vez que entro me avisa y debo apretar Entendido, y es
// molesto; una vez puesto Entendido ya estaría; si se agrega uno nuevo, sí").
// Acá, la cuenta de qué es nuevo y lo que recuerda el equipo. Sin pantalla.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/entradas/services/agregaron_vistos.dart';
import 'package:arguello_events/features/eventos/services/agregaron_despues.dart';
import 'package:arguello_events/features/eventos/services/lugares_al_sorteo.dart';
import 'package:arguello_events/models/contrato_alumno.dart';

// 12/11/2026 21:40 en Argentina.
final _sorteoEl = DateTime.utc(2026, 11, 13, 0, 40);

ContratoAlumno _alumno(String id, {int extras = 0, int sillas = 0, int acompanantes = 0}) =>
    ContratoAlumno(
      id: id,
      eventoId: 'e',
      nombreAlumno: 'ALUMNO $id',
      cantidadAcompanantes: acompanantes,
      montoTotalPactado: 300000 + 70000.0 * extras + 8000.0 * sillas,
      saldoDeudor: 0,
      mesaExtraPrecio: 70000.0 * extras,
      mesaExtraCantidad: extras,
      sillasExtraCantidad: sillas,
      sillasExtraPrecioTotal: 8000.0 * sillas,
      createdAt: DateTime.utc(2026, 3, 1),
    );

/// Nadie tenía nada al sorteo: todo lo cargado es de después.
AgregaronDespues _agregaron(List<ContratoAlumno> alumnos, {DateTime? sorteoEl}) =>
    AgregaronDespues.de(
      foto: FotoDeLosLugares.anotada(const {}, sorteoEl: sorteoEl ?? _sorteoEl),
      alumnos: alumnos,
    );

void main() {
  group('de qué familias todavía no se avisó', () {
    final una = _agregaron([_alumno('a', extras: 1)]);

    test('la primera vez, de todas', () {
      expect(una.nuevasContra(const {}), {'a'});
    });

    test('con lo mismo que ya se avisó, de ninguna', () {
      expect(
        una.nuevasContra(una.loAvisado, sorteoVisto: una.sorteoComoTexto),
        isEmpty,
      );
    });

    test('si aparece otra familia, solo de la nueva', () {
      final dos = _agregaron([_alumno('a', extras: 1), _alumno('b', sillas: 2)]);
      expect(
        dos.nuevasContra(una.loAvisado, sorteoVisto: una.sorteoComoTexto),
        {'b'},
      );
    });

    test('si una ya avisada agrega más (una silla, o una mesa), de ella', () {
      final masSillas = _agregaron([_alumno('a', extras: 1, sillas: 1)]);
      expect(
        masSillas.nuevasContra(una.loAvisado, sorteoVisto: una.sorteoComoTexto),
        {'a'},
      );
      final masMesas = _agregaron([_alumno('a', extras: 2)]);
      expect(
        masMesas.nuevasContra(una.loAvisado, sorteoVisto: una.sorteoComoTexto),
        {'a'},
      );
    });

    test('si agregó menos, o ya no figura, no es una novedad', () {
      final dos = _agregaron([_alumno('a', extras: 1, sillas: 2), _alumno('b', sillas: 1)]);
      final menos = _agregaron([_alumno('a', extras: 1, sillas: 1)]);
      expect(
        menos.nuevasContra(dos.loAvisado, sorteoVisto: dos.sorteoComoTexto),
        isEmpty,
      );
    });

    test('las entradas no cuentan: cambian sin que la familia agregue nada', () {
      // Con más acompañantes con cena, las sillas agregadas dan menos entradas
      // para comprar; lo que agregó es lo mismo.
      final antes = _agregaron([_alumno('a', sillas: 2)]);
      final ahora = _agregaron([_alumno('a', sillas: 2, acompanantes: 9)]);
      expect(antes.familias.single.entradas, isNot(ahora.familias.single.entradas));
      expect(
        ahora.nuevasContra(antes.loAvisado, sorteoVisto: antes.sorteoComoTexto),
        isEmpty,
      );
    });

    test('con otro sorteo, de todas otra vez', () {
      final otroSorteo =
          _agregaron([_alumno('a', extras: 1)], sorteoEl: DateTime.utc(2026, 11, 20));
      expect(
        otroSorteo.nuevasContra(una.loAvisado, sorteoVisto: una.sorteoComoTexto),
        {'a'},
      );
    });
  });

  group('lo que recuerda el equipo', () {
    const vistos = AgregaronVistos();
    final una = _agregaron([_alumno('a', extras: 1)]);

    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('sin nada anotado, no se avisó de nadie', () async {
      final v = await vistos.leer(eventoId: 'fiesta', persona: 'carla');
      expect(v.familias, isEmpty);
      expect(v.sorteo, isNull);
    });

    test('lo anotado se lee igual, y con eso ya no hay nada nuevo', () async {
      await vistos.anotar(eventoId: 'fiesta', persona: 'carla', agregaron: una);
      final v = await vistos.leer(eventoId: 'fiesta', persona: 'carla');
      expect(v.familias, {'a': '1|0'});
      expect(v.sorteo, una.sorteoComoTexto);
      expect(una.nuevasContra(v.familias, sorteoVisto: v.sorteo), isEmpty);
    });

    test('es por fiesta y por persona: a otra persona, o en otra fiesta, le sale', () async {
      await vistos.anotar(eventoId: 'fiesta', persona: 'carla', agregaron: una);
      expect((await vistos.leer(eventoId: 'fiesta', persona: 'jefe')).familias, isEmpty);
      expect((await vistos.leer(eventoId: 'otra', persona: 'carla')).familias, isEmpty);
      expect(AgregaronVistos.clave('fiesta', 'carla'),
          isNot(AgregaronVistos.clave('fiesta', 'jefe')));
    });

    test('nunca tira: lo guardado roto es como no haber avisado', () async {
      SharedPreferences.setMockInitialValues({
        AgregaronVistos.clave('fiesta', 'carla'): 'esto no es json',
        AgregaronVistos.clave('fiesta', 'maxi'): '[1, 2]',
      });
      expect((await vistos.leer(eventoId: 'fiesta', persona: 'carla')).familias, isEmpty);
      expect((await vistos.leer(eventoId: 'fiesta', persona: 'maxi')).familias, isEmpty);
    });
  });
}
