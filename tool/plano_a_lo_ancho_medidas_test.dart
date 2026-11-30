// El plano a todo lo ancho en la tele acostada (28-nov-2026), **con los
// salones de los eventos masivos de verdad**: cuánto del ancho de la tele ocupa
// el salón hoy y con el recorte (`SalonALoAncho`), y que el camino desde el
// Ingreso a **cada** mesa quede adentro de lo que se ve.
//
//   python -I tool/copiar_base_solo_lectura.py build/copia_salones_tele.db
//   python -I tool/salones_de_verdad.py build/copia_salones_tele.db
//   flutter test tool/plano_a_lo_ancho_medidas_test.dart
//
// Sin `build/salones_prueba/salones.json`, no corre. Los salones llevan solo el
// armado y los números de mesa: ningún nombre.

// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/plano/modelo/armado_salon.dart';
import 'package:arguello_events/features/totem/services/camino_a_la_mesa.dart';
import 'package:arguello_events/features/totem/services/cuadro_del_salon.dart';
import 'package:arguello_events/features/totem/services/salon_a_lo_ancho.dart';

import 'raiz_del_proyecto.dart';

/// La tele: 960 × 540 puntos.
const _tele = Size(960, 540);

List<(String, ArmadoSalon)> _leerSalones() {
  final f = File('${carpetaEnBuild('salones_prueba').path}${Platform.pathSeparator}salones.json');
  if (!f.existsSync()) return const [];
  final lista = (jsonDecode(f.readAsStringSync()) as List).cast<Map<String, dynamic>>();
  return [
    for (final s in lista)
      (s['nombre'] as String, ArmadoSalon.fromJson(s['armado'] as Map<String, dynamic>)),
  ];
}

void main() {
  final salones = _leerSalones();
  if (salones.isEmpty) {
    test('sin los salones de verdad (tool/salones_de_verdad.py)', () {}, skip: true);
    return;
  }
  final u = math.min(_tele.width, _tele.height * 9 / 16) / 27;

  for (final (nombre, armado) in salones) {
    test('$nombre: más ancho, y cada camino adentro de lo que se ve', () {
      final antes = CuadroDelSalon.para(armado, pantalla: _tele, u: u)!;
      final recortado = SalonALoAncho.recortar(armado);
      final ahora = CuadroDelSalon.para(recortado, pantalla: _tele, u: u)!;
      String pc(double x) => '${(x * 100).toStringAsFixed(0)} %';
      print('$nombre (${armado.mesas.length} mesas): el salón ocupa '
          '${pc(antes.salon.width / _tele.width)} del ancho y ${pc(antes.salon.height / _tele.height)} '
          'del alto → ${pc(ahora.salon.width / _tele.width)} y ${pc(ahora.salon.height / _tele.height)}; '
          'la mesa, ${antes.radioPx.toStringAsFixed(1)} → ${ahora.radioPx.toStringAsFixed(1)} px de radio; '
          'el cuadro, ${antes.lugar.name} → ${ahora.lugar.name}');
      expect(ahora.radioPx, greaterThanOrEqualTo(antes.radioPx - 0.01),
          reason: 'el salón nunca se achica');

      // Cada mesa: su camino, sobre el salón recortado, adentro del recorte.
      var fuera = 0, sinPaso = 0;
      for (final m in recortado.mesas) {
        final caja = recortado.hoja(m.hoja)!.caja;
        final ruta = CaminoALaMesa.trazar(recortado, m.numero);
        if (ruta == null) {
          sinPaso++;
          continue;
        }
        for (final p in ruta) {
          if (p.dx < caja.x - 0.5 ||
              p.dx > caja.derecha + 0.5 ||
              p.dy < caja.y - 0.5 ||
              p.dy > caja.abajo + 0.5) {
            fuera++;
            break;
          }
        }
      }
      print('  caminos: ${recortado.mesas.length - sinPaso} armados, $fuera se salen, '
          '$sinPaso sin camino');
      expect(fuera, 0);
    });

    // La tele acostada muestra el plano completo, tal como lo armó el jefe
    // (29-nov-2026): el borde del playón entero a la vista y cada camino adentro.
    // Donde el borde ya entraba, el recorte no cambia.
    test('$nombre: acostada, el plano completo', () {
      final hoy = SalonALoAncho.recortar(armado);
      final completo = SalonALoAncho.recortar(armado, conElBorde: true);
      var cambia = false;
      for (final h in completo.hojas) {
        final borde = armado.hoja(h.id)!.contorno;
        final antes = hoy.hoja(h.id)!.caja;
        if (h.caja != antes) cambia = true;
        for (final p in borde?.puntos ?? const <({double x, double y})>[]) {
          expect(p.x >= h.caja.x && p.x <= h.caja.derecha && p.y >= h.caja.y && p.y <= h.caja.abajo, isTrue,
              reason: 'la punta $p del borde, a la vista');
        }
        final bordeAdentroHoy = (borde?.puntos ?? const <({double x, double y})>[]).every((p) =>
            p.x >= antes.x && p.x <= antes.derecha && p.y >= antes.y && p.y <= antes.abajo);
        if (bordeAdentroHoy) expect(h.caja, antes, reason: 'el borde ya entraba: el mismo recorte');
      }
      final cuadroHoy = CuadroDelSalon.para(hoy, pantalla: _tele, u: u)!;
      final cuadro = CuadroDelSalon.para(completo, pantalla: _tele, u: u)!;
      print('$nombre, acostada con el plano completo: ${cambia ? 'cambia' : 'igual que hoy'}; '
          'la mesa, ${cuadroHoy.radioPx.toStringAsFixed(1)} → ${cuadro.radioPx.toStringAsFixed(1)} px de radio');
      var fuera = 0;
      for (final m in completo.mesas) {
        final caja = completo.hoja(m.hoja)!.caja;
        final ruta = CaminoALaMesa.trazar(completo, m.numero);
        if (ruta == null) continue;
        for (final p in ruta) {
          if (p.dx < caja.x - 0.5 || p.dx > caja.derecha + 0.5 || p.dy < caja.y - 0.5 || p.dy > caja.abajo + 0.5) {
            fuera++;
            break;
          }
        }
      }
      expect(fuera, 0);
    });
  }
}
