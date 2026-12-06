// Lo que quedó de una fiesta, para arrancar la que sigue (6-dic-2026, el usuario: "lo que
// queda de Técnica pasa a Rotonda y así, hasta que haya que comprar todo de nuevo").
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/cuentas/lo_que_quedo.dart';
import 'package:arguello_events/features/barra/cuentas/stock_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/receta_barra.dart';

const _fiesta = 'e0000000-0000-4000-8000-000000000001';
final _ahora = DateTime.utc(2026, 12, 4, 23);

StockDeProducto _t(String id, int? inicial, int vendido, {int entro = 0, int falto = 0, int conteos = 0}) =>
    StockDeProducto(
      productoId: id,
      inicial: inicial,
      aviso: null,
      vendido: vendido,
      entro: entro,
      falto: falto,
      porConteos: conteos,
    );

RecetaBarra _receta(String trago, String lleva, int cantidad, UnidadDeReceta unidad, {bool activo = true}) =>
    RecetaBarra.para(
      eventoId: _fiesta,
      productoId: trago,
      ingredienteId: lleva,
      cantidad: cantidad,
      unidad: unidad,
      activo: activo,
      ahora: _ahora,
    );

void main() {
  test('lo que quedó: lo cargado + lo que entró − lo vendido − lo que faltó', () {
    final r = LoQueQuedo.de(
      totales: {'agua': _t('agua', 720, 42, entro: 10, falto: 2)},
      recetas: const [],
      contenidos: const {},
    );
    expect(r['agua']!.stock, 720 + 10 - 42 - 2);
    expect(r['agua']!.aproximado, isFalse);
  });

  test('lo vendido de más pasa como 0, no en negativo (la CORONA de la Técnica)', () {
    final r = LoQueQuedo.de(totales: {'corona': _t('corona', 120, 125)}, recetas: const [], contenidos: const {});
    expect(r['corona']!.stock, 0);
  });

  test('lo que no se controlaba sigue sin control', () {
    final r = LoQueQuedo.de(totales: {'hielo': _t('hielo', null, 37)}, recetas: const [], contenidos: const {});
    expect(r['hielo']!.stock, isNull);
  });

  test('un combo o un trago no lleva stock propio: lo limitan sus botellas y sus latas', () {
    final r = LoQueQuedo.de(
      totales: {
        'combo': _t('combo', 60, 8),
        'chandon': _t('chandon', 60, 8),
        'speed': _t('speed', 672, 343),
      },
      recetas: [
        _receta('combo', 'chandon', 1, UnidadDeReceta.unidad),
        _receta('combo', 'speed', 2, UnidadDeReceta.unidad),
      ],
      contenidos: const {},
    );
    expect(r['combo']!.stock, isNull);
    expect(r['chandon']!.stock, 52);
    expect(r['speed']!.stock, 329);
    expect(r['chandon']!.aproximado, isFalse, reason: 'lo entero ya baja de su stock: no es un cálculo');
  });

  test('una botella por cc: lo que quedó menos las que se fueron en los tragos, hacia arriba, marcada', () {
    // La Técnica: 141 TRAGO FERNET con 150 cc de fernet (750) y 500 cc de coca de vidrio (1.500).
    final r = LoQueQuedo.de(
      totales: {
        'trago': _t('trago', 100, 141),
        'fernet': _t('fernet', 60, 0),
        'vidrio': _t('vidrio', 160, 0),
      },
      recetas: [
        _receta('trago', 'fernet', 150, UnidadDeReceta.cc),
        _receta('trago', 'vidrio', 500, UnidadDeReceta.cc),
      ],
      contenidos: const {'fernet': 750, 'vidrio': 1500},
    );
    expect(r['fernet']!.usadasEnTragos, 29, reason: '21.150 cc ÷ 750 = 28,2: la abierta cuenta');
    expect(r['fernet']!.stock, 31);
    expect(r['fernet']!.aproximado, isTrue);
    expect(r['vidrio']!.usadasEnTragos, 47);
    expect(r['vidrio']!.stock, 113);
    expect(r['trago']!.stock, isNull);
  });

  test('una botella por cc sin saber cuántos cc trae: va lo que quedó, marcada para contarla', () {
    final r = LoQueQuedo.de(
      totales: {'trago': _t('trago', null, 10), 'fernet': _t('fernet', 60, 0)},
      recetas: [_receta('trago', 'fernet', 150, UnidadDeReceta.cc)],
      contenidos: const {},
    );
    expect(r['fernet']!.stock, 60);
    expect(r['fernet']!.usadasEnTragos, isNull);
    expect(r['fernet']!.aproximado, isTrue);
  });

  test('una botella por cc que el repositor contó: va lo contado, sin restar nada', () {
    final r = LoQueQuedo.de(
      totales: {'trago': _t('trago', null, 141), 'fernet': _t('fernet', 60, 0, conteos: -27)},
      recetas: [_receta('trago', 'fernet', 150, UnidadDeReceta.cc)],
      contenidos: const {'fernet': 750},
    );
    expect(r['fernet']!.stock, 33);
  });

  test('una receta apagada no cuenta', () {
    final r = LoQueQuedo.de(
      totales: {'trago': _t('trago', 50, 10), 'fernet': _t('fernet', 60, 0)},
      recetas: [_receta('trago', 'fernet', 150, UnidadDeReceta.cc, activo: false)],
      contenidos: const {'fernet': 750},
    );
    expect(r['trago']!.stock, 40, reason: 'sin receta activa no es un trago con receta');
    expect(r['fernet']!.stock, 60);
    expect(r['fernet']!.aproximado, isFalse);
  });
}
