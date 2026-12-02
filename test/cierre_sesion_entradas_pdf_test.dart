// El papel del cierre de la sesión de entradas (2-dic-2026): una sola hoja A4
// con el total y un bloque por fiesta, y la suma de la sesión de la que sale
// (`TotalDeLaSesion`, la misma que lee la pantalla). Con la venta en memoria;
// el PDF se arma con la letra de fábrica del paquete, para poder leerlo.
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:arguello_events/features/barra/cuentas/pesos.dart';
import 'package:arguello_events/features/entradas/cuentas/cierre_de_entradas.dart';
import 'package:arguello_events/features/entradas/cuentas/cierre_por_bloques.dart';
import 'package:arguello_events/features/entradas/cuentas/sesiones_de_entradas.dart';
import 'package:arguello_events/features/entradas/cuentas/total_de_la_sesion.dart';
import 'package:arguello_events/features/entradas/datos/entradas_repositorio.dart';
import 'package:arguello_events/features/entradas/pdf/cierre_sesion_entradas_pdf.dart';

import 'helpers/entradas_en_memoria.dart';
import 'helpers/leer_pdf.dart';

const _carla = 'a0000000-0000-4000-8000-000000000201';

/// Una sesión de Carla en [fiestas] (id → nombre): en la primera abre con
/// $ 5.000 de cambio; en cada una vende lo que diga [ventas] (id → renglones).
class _Sesion {
  final entradas = EntradasEnMemoria(ahora: DateTime.utc(2026, 12, 1, 13));
  final nombres = <String, String>{};
  final cajas = <String, CajaEntradas>{};

  Future<CajaEntradas> abrir(String id, String nombre, {double cambio = 0}) async {
    nombres[id] = nombre;
    entradas.conPrecio(id);
    return cajas[id] = await entradas.abrirCaja(
      eventoId: id,
      operadorId: _carla,
      operadorNombre: 'Carla',
      cambioInicial: cambio,
    );
  }

  Future<VentaEntradas> afuera(
    String id,
    int cuantas,
    String numeros, {
    MedioBarra medio = MedioBarra.efectivo,
  }) =>
      entradas.vender(
        caja: cajas[id]!,
        compradorNombre: 'AFUERA, UNO',
        renglones: [
          RenglonEntradas.suelta(nombre: 'Entrada', precioLista: 10000, cantidad: cuantas)
              .conNumeros(numeros),
        ],
        medio: medio,
        efectivo: medio == MedioBarra.efectivo ? 10000.0 * cuantas : 0,
        transferencia: medio == MedioBarra.transferencia ? 10000.0 * cuantas : 0,
        numeros: numeros,
        quien: 'Carla',
      );

  Future<VentaEntradas> bonificadas(String id, int cuantas, String numeros) => entradas.vender(
        caja: cajas[id]!,
        contratoAlumnoId: 'familia-$numeros',
        compradorNombre: 'CEIBO, MARCOS',
        renglones: [
          RenglonEntradas.lugar(
            nombre: 'Entrada de lugar adicional (50 %)',
            precioLista: 10000,
            descuentoPct: 50,
            cantidad: cuantas,
          ).conNumeros(numeros),
        ],
        medio: MedioBarra.efectivo,
        efectivo: 5000.0 * cuantas,
        numeros: numeros,
        quien: 'Carla',
      );

  /// El total, con lo que hay en la base en ese momento (abiertas o cerradas).
  Future<TotalDeLaSesion> total() async {
    final orden = SesionDeEntradas.enOrden(
      [for (final c in entradas.listaCajas) if (c.operadorId == _carla) c],
    );
    return TotalDeLaSesion([
      for (final c in orden)
        FiestaDeLaSesion(
          caja: c,
          bloques: CierrePorBloques.deLaCaja(
            c,
            await entradas.ventasDeLaCaja(c.id),
            await entradas.anulacionesDeLaCaja(c.id),
          ),
          fiesta: nombres[c.eventoId]!,
        ),
    ]);
  }

  Future<void> cerrar({double? contado, String? nota}) => entradas.cerrarSesion(
        operadorId: _carla,
        efectivoContado: contado,
        nota: nota,
        quien: 'Carla',
      );
}

/// Dos fiestas: ROTONDA (la del cambio) con 2 de afuera en efectivo y 4
/// bonificadas; PUERTO VIEJO con 3 de afuera por transferencia y una anulada.
Future<_Sesion> _dosFiestas() async {
  final s = _Sesion();
  await s.abrir('rotonda', 'ROTONDA', cambio: 5000);
  await s.abrir('puerto', 'PUERTO VIEJO');
  await s.afuera('rotonda', 2, '501-502'); // $ 20.000 en efectivo
  await s.bonificadas('rotonda', 4, '130-133'); // $ 20.000 en efectivo
  await s.afuera('puerto', 3, '21-23', medio: MedioBarra.transferencia); // $ 30.000
  final anulada = await s.afuera('puerto', 1, '24-24');
  await s.entradas.anular(anulada, motivo: 'se cargó dos veces', devueltas: true, quien: 'Jefe');
  return s;
}

Set<String> _palabras(List<int> bytes) => {
      for (final p in palabrasDelPdf(bytes as dynamic)) p.texto,
    };

void main() {
  group('la suma de la sesión', () {
    test('abierta: junta lo de todas las fiestas, la principal primero', () async {
      final s = await _dosFiestas();
      final t = await s.total();
      expect(t.fiestas.map((f) => f.fiesta), ['ROTONDA', 'PUERTO VIEJO']);
      expect(t.quien, 'Carla');
      expect(t.entradas, 9);
      expect(t.efectivo, 40000);
      expect(t.transferencia, 30000);
      expect(t.vendido, 70000);
      expect(t.cambio, 5000);
      expect(t.tieneQueHaber, 45000);
      expect(t.teniaQueHaber, 45000, reason: 'abierta, es lo de ahora');
      expect(t.anuladas, 1);
      expect(t.cerrada, isFalse);
      expect(t.seConto, isFalse);
      expect(t.contado, isNull);
      expect(t.diferencia, isNull);
      expect(t.cerro, isNull);
      expect(t.anuladoDespuesDeContar, 0);
    });

    test('cerrada y contada: lo contado y la diferencia son los de toda la sesión, y '
        'cada caja cierra con la suya', () async {
      final s = await _dosFiestas();
      await s.cerrar(contado: 44000, nota: 'faltó un billete');
      final t = await s.total();
      expect(t.cerrada, isTrue);
      expect(t.seConto, isTrue);
      expect(t.contado, 44000);
      expect(t.teniaQueHaber, 45000);
      expect(t.diferencia, -1000);
      expect(t.nota, 'faltó un billete');
      expect(t.cerro, isNotNull);
      // Caja por caja, lo de siempre: contado − diferencia = lo que tenía que haber.
      for (final f in t.fiestas) {
        expect(
          centavos(f.caja.efectivoContado!) - centavos(f.caja.diferencia!),
          centavos(CierreDeEntradas.esperadoAlCerrar(f.caja)!),
        );
      }
      expect(
        t.fiestas.fold<int>(0, (x, f) => x + centavos(f.caja.efectivoContado!)),
        centavos(44000),
      );
    });

    // Una rotura a propósito mostró que, con el efectivo en una sola fiesta, leer
    // lo contado de la primera caja daba lo mismo que sumarlas.
    test('con efectivo en las dos fiestas, lo contado es la suma de las cajas, no lo de '
        'una', () async {
      final s = _Sesion();
      await s.abrir('rotonda', 'ROTONDA', cambio: 5000);
      await s.abrir('puerto', 'PUERTO VIEJO');
      await s.afuera('rotonda', 2, '501-502'); // $ 20.000 en efectivo
      await s.afuera('puerto', 3, '21-23'); // $ 30.000 en efectivo
      await s.cerrar(contado: 54000);
      final t = await s.total();
      expect(t.fiestas.map((f) => f.caja.efectivoContado), [24000, 30000],
          reason: 'lo que falta baja de la principal');
      expect(t.contado, 54000);
      expect(t.teniaQueHaber, 55000);
      expect(t.diferencia, -1000);
      final palabras = _palabras(await CierreSesionEntradasPdf.armar(t));
      expect(palabras, containsAll(['54.000', '55.000', 'Faltan', '1.000']));
      expect(palabras, isNot(contains('24.000')), reason: 'el papel no dice lo de una caja');
    });

    test('cerrada sin contar: sin contado ni diferencia', () async {
      final s = await _dosFiestas();
      await s.cerrar();
      final t = await s.total();
      expect(t.cerrada, isTrue);
      expect(t.seConto, isFalse);
      expect(t.contado, isNull);
      expect(t.diferencia, isNull);
      expect(t.teniaQueHaber, 45000);
    });

    test('lo anulado en efectivo después de cerrar no cambia lo que tenía que haber: va '
        'aparte', () async {
      final s = await _dosFiestas();
      final venta = s.entradas.listaVentas.firstWhere((v) => v.numeros == '501-502');
      await s.cerrar(contado: 45000);
      s.entradas.adelantar(const Duration(hours: 2));
      await s.entradas.anular(venta, motivo: 'pagó dos veces', devueltas: true, quien: 'Jefe');
      final t = await s.total();
      expect(t.teniaQueHaber, 45000, reason: 'el cierre no se corrige');
      expect(t.tieneQueHaber, 25000);
      expect(t.anuladoDespuesDeContar, 20000);
      expect(t.diferencia, 0);
    });
  });

  group('el papel', () {
    test('una sola hoja A4: el total, el efectivo una vez y un bloque por fiesta',
        () async {
      final s = await _dosFiestas();
      await s.cerrar(contado: 44000, nota: 'faltó un billete');
      final bytes = await CierreSesionEntradasPdf.armar(await s.total());
      expect(paginasDelPdf(bytes), 1);
      expect(altoDeLaHoja(bytes), closeTo(PdfPageFormat.a4.height, 0.5));
      final t = _palabras(bytes);
      // La cabecera y el total.
      expect(t, containsAll(['JUNIOR', 'EVENTOS', 'sesión', 'Carla', 'fiestas']));
      expect(t, containsAll(['ROTONDA', 'PUERTO', 'VIEJO', 'Total', '70.000', '40.000', '30.000']));
      // El efectivo, una sola vez, con el efectivo de cada fiesta que lo tuvo.
      expect(t, containsAll(['EFECTIVO', 'Cambio', '5.000', 'Tenía', '45.000', 'Contado', '44.000']));
      expect(t, containsAll(['Diferencia', 'Faltan', '1.000']));
      // Cada fiesta, con sus números.
      expect(t, containsAll(['Bonificadas', '130', '133', '501', '502', '21', '23']));
      expect(t, containsAll(['anulada:']), reason: 'la anulada de PUERTO VIEJO se dice');
      expect(t, containsAll(['Nota:', 'faltó', 'billete']));
      // Sin lugar para firmas (pedido del usuario, 2-dic-2026).
      expect(t, isNot(contains('Firma')));
      expect(t, containsAll(['Hoja', '1', 'de']));
    });

    test('no gasta renglones en ceros: de cada fiesta, solo los bloques con algo', () async {
      final s = await _dosFiestas();
      await s.cerrar();
      final bytes = await CierreSesionEntradasPdf.armar(await s.total());
      final todas = [for (final p in palabrasDelPdf(bytes)) p.texto];
      expect(todas.where((x) => x == 'Bonificadas'), hasLength(1),
          reason: 'solo ROTONDA vendió bonificadas');
      expect(todas, isNot(contains('Precio')), reason: 'nadie vendió a precio entero');
      expect(todas.where((x) => x == 'afuera'), hasLength(2), reason: 'las dos fiestas');
      // Sin contar, lo dice; y no inventa una diferencia.
      expect(todas, containsAll(['Sin', 'contar']));
      expect(todas, isNot(contains('Diferencia')));
    });

    test('una fiesta donde no se vendió nada lo dice en un renglón', () async {
      final s = _Sesion();
      await s.abrir('rotonda', 'ROTONDA', cambio: 2000);
      await s.abrir('puerto', 'PUERTO VIEJO');
      await s.afuera('rotonda', 1, '501-501');
      await s.cerrar(contado: 12000);
      final t = await s.total();
      expect(t.fiestas.last.sinNada, isTrue);
      final todas = _palabras(await CierreSesionEntradasPdf.armar(t));
      expect(todas, containsAll(['ventas', 'esta', 'sesión.']));
      expect(todas, containsAll(['Justo,']), reason: 'contó lo que tenía que haber');
    });

    test('abierta (antes de cerrar) dice "Tiene que haber" y no "Contado"', () async {
      final s = await _dosFiestas();
      final todas = _palabras(await CierreSesionEntradasPdf.armar(await s.total()));
      expect(todas, containsAll(['Tiene', 'abierta']));
      expect(todas, isNot(contains('Contado')));
      expect(todas, isNot(contains('Tenía')));
    });

    test('con nueve fiestas y nombres largos nada se sale de la hoja, y sigue en otra '
        'si hace falta', () async {
      final s = _Sesion();
      for (var i = 0; i < 9; i++) {
        final id = 'fiesta-$i';
        await s.abrir(
          id,
          'INSTITUTO SUPERIOR DE FORMACIÓN TÉCNICA Y PROFESIONAL DEL NORDESTE N° ${i + 1}',
          cambio: i == 0 ? 5000 : 0,
        );
        await s.afuera(id, 2, '${100 * (i + 1)}-${100 * (i + 1) + 1}');
        await s.bonificadas(id, 3, '${1000 + 10 * i}-${1002 + 10 * i}');
      }
      await s.cerrar(contado: 320000);
      final t = await s.total();
      expect(t.fiestas, hasLength(9));
      expect(t.vendido, 9 * 35000);
      final bytes = await CierreSesionEntradasPdf.armar(t);
      expect(paginasDelPdf(bytes), inInclusiveRange(1, 3));
      final ancho = PdfPageFormat.a4.width;
      final palabras = palabrasDelPdf(bytes);
      for (final p in palabras) {
        expect(p.x, greaterThanOrEqualTo(27.5), reason: '"${p.texto}" empieza fuera del margen');
        expect(p.x + p.ancho, lessThanOrEqualTo(ancho - 27.5),
            reason: '"${p.texto}" termina fuera del margen');
      }
      // Las nueve están, cada una con su número.
      final textos = {for (final p in palabras) p.texto};
      for (var i = 1; i <= 9; i++) {
        expect(textos, contains('$i'), reason: 'la fiesta N° $i');
      }
      expect(textos, contains('315.000'));
    });

    test('el archivo se llama por la sesión, no por una fiesta', () async {
      final s = await _dosFiestas();
      await s.cerrar();
      expect(
        CierreSesionEntradasPdf.nombreDelArchivo(await s.total()),
        'Cierre_entradas_sesion_Carla_01-12-2026_1000.pdf',
      );
    });
  });
}
