// Lo sacado después del sorteo y vuelto a poner va sin descuento (30-nov-2026,
// regla del usuario). El caso: una familia tenía 4 sillas al sorteo, después
// quedó en 3 y le volvieron a poner la cuarta: el programa le daba el descuento
// porque solo comparaba con lo anotado al sorteo. Ahora `lugares_vistos` anota
// lo que quedó teniendo cada vez que se le bajó algo, y `LugaresAlSorteo.vigente`
// deja de lo anotado lo más bajo que tuvo desde entonces.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/eventos/repositories/lugares_vistos_repository.dart';
import 'package:arguello_events/features/eventos/repositories/sorteos_mesas_repository.dart';
import 'package:arguello_events/features/eventos/services/agregaron_despues.dart';
import 'package:arguello_events/features/eventos/services/lugares_al_sorteo.dart';
import 'package:arguello_events/features/eventos/services/retiro_entradas.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/lugar_visto.dart';
import 'package:arguello_events/models/sorteo_mesas_registro.dart';

import 'helpers/lugares_vistos_en_memoria.dart';

final _sorteoEl = DateTime.utc(2026, 11, 12, 22, 28);
const _tala = 'b0000000-0000-4000-8000-000000000001';
const _otra = 'b0000000-0000-4000-8000-000000000002';

ContratoAlumno _alumno(String id, {int extras = 0, int sillas = 0}) => ContratoAlumno(
      id: id,
      eventoId: 'e',
      nombreAlumno: 'ALUMNO $id',
      cantidadAcompanantes: 0,
      montoTotalPactado: 300000 + 70000.0 * extras + 8000.0 * sillas,
      saldoDeudor: 0,
      mesaExtraPrecio: 70000.0 * extras,
      mesaExtraCantidad: extras,
      sillasExtraCantidad: sillas,
      sillasExtraPrecioTotal: 8000.0 * sillas,
      numeroMesa: '20, 59',
      createdAt: DateTime.utc(2026, 3, 1),
    );

final _sorteo = SorteoMesasRegistro(
  id: 's1',
  eventoId: 'e',
  tipo: TipoRegistroSorteo.sorteo,
  resultado: const {_tala: '20, 59', _otra: '21'},
  lugares: const {_tala: '2,4'},
  hechoPor: 'Jefe',
  createdAt: _sorteoEl,
);

class _Sorteos extends SorteosMesasRepository {
  @override
  Future<List<SorteoMesasRegistro>> delEvento(String eventoId) async => [_sorteo];
}

LugarVisto _visto(String alumno, int mesas, int sillas, DateTime cuando) =>
    LugarVisto.nuevo(
      eventoId: 'e',
      contratoAlumnoId: alumno,
      mesas: mesas,
      sillas: sillas,
      ahora: cuando,
    );

void main() {
  group('la cuenta del descuento', () {
    test('sin nada visto, lo anotado al sorteo', () {
      final foto = LugaresAlSorteo.vigente([_sorteo]);
      expect(foto.de(_tala), const LugaresCargados(2, 4));
    });

    test('lo sacado después del sorteo baja lo que va con descuento', () {
      final foto = LugaresAlSorteo.vigente(
        [_sorteo],
        vistos: [_visto(_tala, 2, 3, DateTime.utc(2026, 11, 28, 13, 47))],
      );
      expect(foto.de(_tala), const LugaresCargados(2, 3));
    });

    test('lo más bajo de todo lo que tuvo, aunque después subiera', () {
      final foto = LugaresAlSorteo.vigente([_sorteo], vistos: [
        _visto(_tala, 2, 3, DateTime.utc(2026, 11, 20)),
        _visto(_tala, 1, 2, DateTime.utc(2026, 11, 22)),
        _visto(_tala, 2, 4, DateTime.utc(2026, 11, 25)),
      ]);
      expect(foto.de(_tala), const LugaresCargados(1, 2));
    });

    test('lo visto antes del sorteo no cuenta', () {
      final foto = LugaresAlSorteo.vigente(
        [_sorteo],
        vistos: [_visto(_tala, 1, 0, DateTime.utc(2026, 11, 1))],
      );
      expect(foto.de(_tala), const LugaresCargados(2, 4));
    });

    test('quien no figuraba tenía solo la mesa del contrato: no hay nada que bajar', () {
      final foto = LugaresAlSorteo.vigente(
        [_sorteo],
        vistos: [_visto(_otra, 1, 0, DateTime.utc(2026, 11, 20))],
      );
      expect(foto.de(_otra), LugaresCargados.soloElContrato);
    });

    test('nunca sube lo anotado ni baja de la mesa del contrato', () {
      final foto = LugaresAlSorteo.vigente(
        [_sorteo],
        vistos: [_visto(_tala, 5, 8, DateTime.utc(2026, 11, 20)), _visto(_tala, 0, -1, DateTime.utc(2026, 11, 21))],
      );
      expect(foto.de(_tala), const LugaresCargados(1, 0));
    });

    test('sin sorteo, o sin lugares anotados, lo visto no cambia nada', () {
      expect(LugaresAlSorteo.vigente(const [], vistos: [_visto(_tala, 1, 0, DateTime.utc(2026, 11, 20))]).estado,
          EstadoDeLosLugares.sinSorteo);
    });
  });

  group('el caso del 30-nov, de punta a punta', () {
    test('la silla vuelta a poner aparece en "Agregaron después del sorteo" y va sin descuento', () {
      final hoy = _alumno(_tala, extras: 1, sillas: 4);
      final antes = LugaresAlSorteo.vigente([_sorteo]);
      expect(AgregaronDespues.de(foto: antes, alumnos: [hoy]).hay, isFalse,
          reason: 'así estaba: con 4 al sorteo y 4 hoy, no se veía');

      final despues = LugaresAlSorteo.vigente(
        [_sorteo],
        vistos: [_visto(_tala, 2, 3, DateTime.utc(2026, 11, 28, 13, 47))],
      );
      final agregaron = AgregaronDespues.de(foto: despues, alumnos: [hoy]);
      expect(agregaron.familias.single.sillas, 1);
      expect(agregaron.familias.single.mesas, 0);
      final e = RetiroEntradas.entradasDe(hoy, foto: despues);
      expect(e.cosas.where((c) => !c.esMesa && !c.alSorteo), hasLength(1));
    });
  });

  group('la foto que leen la entrega y VENDER', () {
    test('lee lo que se le bajó a cada familia', () async {
      final vistos = LugaresVistosEnMemoria()
        ..filas.add(_visto(_tala, 2, 3, DateTime.utc(2026, 11, 28, 13, 47)));
      final c = ProviderContainer(overrides: [
        sorteosMesasRepositoryProvider.overrideWithValue(_Sorteos()),
        lugaresVistosRepositoryProvider.overrideWithValue(vistos),
      ]);
      addTearDown(c.dispose);
      final foto = await c.read(fotoDeLosLugaresProvider)('e');
      expect(foto.de(_tala), const LugaresCargados(2, 3));
    });

    test('si lo que se bajó no se puede leer, queda lo anotado al sorteo', () async {
      final c = ProviderContainer(overrides: [
        sorteosMesasRepositoryProvider.overrideWithValue(_Sorteos()),
        lugaresVistosRepositoryProvider.overrideWithValue(_QueFalla()),
      ]);
      addTearDown(c.dispose);
      final foto = await c.read(fotoDeLosLugaresProvider)('e');
      expect(foto.de(_tala), const LugaresCargados(2, 4));
    });
  });

  group('qué se anota al guardar la ficha', () {
    final ahora = DateTime.utc(2026, 11, 28, 13, 47);

    test('si se le bajó una silla, lo que quedó', () {
      final v = LugaresAlSorteo.vistoSiBajo(
        antes: _alumno(_tala, extras: 1, sillas: 4),
        despues: _alumno(_tala, extras: 1, sillas: 3),
        ahora: ahora,
      )!;
      expect((v.contratoAlumnoId, v.eventoId, v.mesas, v.sillas), (_tala, 'e', 2, 3));
      expect(v.vistoEl, ahora);
    });

    test('si se le bajó una mesa adicional, también', () {
      final v = LugaresAlSorteo.vistoSiBajo(
        antes: _alumno(_tala, extras: 2),
        despues: _alumno(_tala, extras: 1),
        ahora: ahora,
      )!;
      expect((v.mesas, v.sillas), (2, 0));
    });

    test('si subió o quedó igual, nada', () {
      expect(
        LugaresAlSorteo.vistoSiBajo(
          antes: _alumno(_tala, extras: 1, sillas: 3),
          despues: _alumno(_tala, extras: 1, sillas: 4),
          ahora: ahora,
        ),
        isNull,
      );
      expect(
        LugaresAlSorteo.vistoSiBajo(
          antes: _alumno(_tala, extras: 1, sillas: 3),
          despues: _alumno(_tala, extras: 1, sillas: 3),
          ahora: ahora,
        ),
        isNull,
      );
    });

    test('va y vuelve por la base igual', () {
      final v = _visto(_tala, 2, 3, ahora);
      expect(LugarVisto.fromMap(v.toMap()).toMap(), v.toMap());
    });
  });
}

class _QueFalla extends LugaresVistosRepository {
  @override
  Future<List<LugarVisto>> delEvento(String eventoId) async => throw StateError('sin base');
}
