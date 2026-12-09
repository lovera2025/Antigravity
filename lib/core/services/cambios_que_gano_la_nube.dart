import 'dart:io';

import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../utils/ar_time.dart';
import 'misma_fila.dart';
import 'subir_sin_pisar.dart';

/// **Un cambio de este equipo que no subió porque otro equipo lo cambió después**
/// (8-dic-2026, `subir_sin_pisar.dart`): quedó lo de la nube. Se anota en
/// `cambios_que_gano_la_nube.txt` (al lado de `borrados_en_otra_pc.txt`) y BARRA lo dice.
@immutable
class CambioQueGanoLaNube {
  const CambioQueGanoLaNube({
    required this.tabla,
    required this.aca,
    required this.quedo,
    required this.cuando,
    this.fiesta,
    this.producto,
    this.editadoAca,
    this.enLaNubeAt,
    this.nota,
  });

  /// Por qué, si no es "lo cambió otro equipo después".
  final String? nota;

  final String tabla;

  /// Lo que este equipo quería subir y lo que quedó (la fila de la nube).
  final Map<String, Object?> aca;
  final Map<String, Object?> quedo;

  /// Cuándo pasó, y de cuándo era cada uno.
  final DateTime cuando;
  final DateTime? editadoAca;
  final DateTime? enLaNubeAt;

  /// Los nombres, si este equipo los tiene.
  final String? fiesta;
  final String? producto;

  /// Qué es, en palabras: "Precio", "Precio de lista"…
  String get que => nombreDeLaTablaSinPisar(tabla);

  /// Lo que cambia entre lo de acá y lo que quedó: "precio $10.000 → $12.000".
  List<String> get diferencias => [
        for (final e in aca.entries)
          if (!columnasQueNoCuentanAlSubir.contains(e.key) &&
              e.key != 'id' &&
              quedo.containsKey(e.key) &&
              !mismoValor(e.value, quedo[e.key]))
            '${_nombreDeLaColumna[e.key] ?? e.key}: ${_valor(e.value)} → ${_valor(quedo[e.key])}',
      ];

  /// El renglón para la pantalla y el archivo.
  String get renglon {
    final b = StringBuffer(que);
    final de = [producto, fiesta].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
    if (de.isNotEmpty) b.write(' · $de');
    final d = diferencias;
    if (nota != null) b.write(' — $nota');
    if (d.isNotEmpty) b.write(' — este equipo tenía ${d.join(', ')}');
    final cuandos = [
      if (editadoAca != null) 'lo de acá era del ${_fechaHora(editadoAca!)}',
      if (enLaNubeAt != null) 'lo del otro equipo, del ${_fechaHora(enLaNubeAt!)}',
    ];
    if (cuandos.isNotEmpty) b.write(' (${cuandos.join('; ')})');
    return b.toString();
  }
}

/// Qué es cada tabla, en palabras.
String nombreDeLaTablaSinPisar(String tabla) => switch (tabla) {
      'barra_precios' => 'Precio',
      'barra_costos' => 'Precio de lista',
      'barra_recetas' => 'Receta',
      'barra_recargos' => 'Recargo',
      'barra_productos' => 'Producto',
      'barra_stock_barras' => 'Reparto por barra',
      'barra_stock_del_dia' => 'Stock dividido entre las fiestas',
      'barra_proveedores' => 'Proveedor',
      'barra_proveedor_de_producto' => 'Proveedor del producto',
      _ => tabla,
    };

const _nombreDeLaColumna = {
  'precio': 'precio',
  'activo': 'tildado',
  'stock_inicial': 'stock',
  'aviso_stock': 'aviso',
  'orden': 'orden',
  'precio_lista': 'precio de lista',
  'contenido_cc': 'cc de la botella',
  'nombre': 'nombre',
  'categoria': 'categoría',
  'arranque': 'arranca con',
  'aviso': 'aviso',
  'cantidad': 'cantidad',
  'recargo_pct': 'recargo',
  'dividido': 'dividido',
  'total': 'total',
  'marcas': 'marcas',
  'proveedor_id': 'proveedor',
  'unidad': 'unidad',
};

String _valor(Object? v) {
  if (v == null) return 'vacío';
  if (v is bool) return v ? 'sí' : 'no';
  if (v is num) {
    final n = v.toDouble();
    return n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
  }
  return '$v';
}

String _dos(int n) => n.toString().padLeft(2, '0');

String _fechaHora(DateTime t) {
  final ar = ArTime.toAr(t);
  return '${_dos(ar.day)}/${_dos(ar.month)} ${_dos(ar.hour)}:${_dos(ar.minute)}';
}

/// Lo que ganó la nube en esta sesión (para el aviso de BARRA) y su constancia en el archivo.
class CambiosQueGanoLaNube {
  CambiosQueGanoLaNube._();

  static const archivo = 'cambios_que_gano_la_nube.txt';

  /// Los de esta sesión que todavía no se miraron. BARRA los muestra; VISTO los saca.
  static final sinMirar = ValueNotifier<List<CambioQueGanoLaNube>>(const []);

  static void sumar(List<CambioQueGanoLaNube> cambios) {
    if (cambios.isEmpty) return;
    sinMirar.value = [...sinMirar.value, ...cambios];
  }

  static void vistos() => sinMirar.value = const [];

  /// La frase del aviso: "3 cambios de esta PC no subieron porque otro equipo los cambió
  /// después. Quedó lo del otro equipo."
  static String aviso(int cuantos) => cuantos == 1
      ? 'Un cambio de esta PC no subió porque otro equipo lo cambió después. Quedó lo del otro equipo.'
      : '$cuantos cambios de esta PC no subieron porque otro equipo los cambió después. '
          'Quedó lo del otro equipo.';

  /// El bloque que se agrega al archivo, aparte para poder probarlo.
  static String textoDe(List<CambioQueGanoLaNube> cambios, DateTime ahoraAr) {
    final b = StringBuffer()
      ..writeln('${_dos(ahoraAr.day)}/${_dos(ahoraAr.month)}/${ahoraAr.year} '
          '${_dos(ahoraAr.hour)}:${_dos(ahoraAr.minute)} · no subió porque otro equipo '
          'lo cambió después (quedó lo del otro equipo), ${cambios.length} cosa(s):');
    for (final c in cambios) {
      b.writeln('  ${c.renglon}');
    }
    b.writeln();
    return b.toString();
  }

  /// Una línea suelta (la hora de esta PC corrida, por ejemplo).
  static Future<void> anotarLinea(String linea) async {
    try {
      final destino = await _destino();
      final ahora = ArTime.nowAr();
      await destino.writeAsString(
        '${_dos(ahora.day)}/${_dos(ahora.month)}/${ahora.year} ${_dos(ahora.hour)}:${_dos(ahora.minute)} · $linea\n\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (e) {
      debugPrint('⚠️ No se pudo anotar en $archivo: $e');
    }
  }

  static Future<void> anotar(List<CambioQueGanoLaNube> cambios) async {
    if (cambios.isEmpty) return;
    try {
      final destino = await _destino();
      await destino.writeAsString(textoDe(cambios, ArTime.nowAr()), mode: FileMode.append, flush: true);
    } catch (e) {
      debugPrint('⚠️ No se pudo anotar en $archivo: $e');
    }
  }

  static Future<File> _destino() async {
    final base = File(await LocalDatabase.dbPath);
    return File('${base.parent.path}${Platform.pathSeparator}$archivo');
  }
}
