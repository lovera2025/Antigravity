// Noche y Blanco en todas las pantallas de la barra (28-nov-2026; la maqueta del
// 27-nov: "cada aparato elige Noche o Blanco, y vale para todas sus pantallas").
//
// - Noche da exactamente los colores que esas pantallas tenían escritos a mano: no
//   cambia nada de lo que ya se veía.
// - Blanco es claro y **cada letra se lee sobre su fondo**: la cuenta del contraste de
//   WCAG (4,5 a 1 para la letra común; 3 a 1 para la grande y en negrita de un botón).
// - Ninguna pantalla de la barra escribe un color a mano: lo toma de `TemaBarra`.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/features/barra/estilos/disenio_barra.dart';

/// La luminancia relativa de WCAG.
double _luz(Color c) {
  double canal(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * canal(c.r) + 0.7152 * canal(c.g) + 0.0722 * canal(c.b);
}

/// El contraste de WCAG entre dos colores opacos: de 1 a 21.
double contraste(Color a, Color b) {
  final x = _luz(a), y = _luz(b);
  final claro = math.max(x, y), oscuro = math.min(x, y);
  return (claro + 0.05) / (oscuro + 0.05);
}

void main() {
  const noche = TemaBarra.nocheDorada;
  const blanco = TemaBarra.blanco;

  group('Noche: los colores de siempre', () {
    test('los que las pantallas tenían escritos a mano', () {
      expect(noche.texto, const Color(0xFFF3EFE4));
      expect(noche.textoMedio, const Color(0xFFC9C4BA));
      expect(noche.textoSuave, const Color(0xFFA7A29A));
      expect(noche.superficie, const Color(0xFF17161A));
      expect(noche.linea, const Color(0xFF2A2830));
      expect(noche.lineaFuerte, const Color(0xFF4A4752));
      expect(noche.lineaTotal, const Color(0xFF6A6470));
      expect(noche.bien, const Color(0xFF59D38A));
      expect(noche.atencion, const Color(0xFFF2B84B));
      expect(noche.mal, const Color(0xFFFF8F82));
      expect(noche.acento, TemaBarra.dorado);
      expect(noche.sobreAcento, const Color(0xFF141108));
      expect(noche.acentoTexto, const Color(0xFFF2D77C));
      expect(noche.alertaFondo, const Color(0xFF1D1910));
      expect(noche.alertaBorde, const Color(0xFF4A3F1C));
      expect(noche.fotoVacia, const Color(0xFF241F12));
    });

    test('el tema de Noche es oscuro, con el dorado', () {
      final t = temaDeVender(DisenioBarra.nocheDorada);
      expect(t.brightness, Brightness.dark);
      expect(t.colorScheme.primary, TemaBarra.dorado);
      expect(t.colorScheme.onSurface, const Color(0xFFF3EFE4));
      expect(t.scaffoldBackgroundColor, const Color(0xFF0C0C0D));
      expect(t.extension<TemaBarra>(), same(noche));
    });
  });

  group('Blanco: claro, y todo se lee', () {
    test('el tema de Blanco es claro', () {
      final t = temaDeVender(DisenioBarra.blanco);
      expect(t.brightness, Brightness.light);
      expect(t.extension<TemaBarra>(), same(blanco));
      expect(_luz(t.scaffoldBackgroundColor), greaterThan(0.8));
      expect(_luz(blanco.superficie), greaterThan(0.9));
      expect(contraste(t.colorScheme.onSurface, t.colorScheme.surface), greaterThanOrEqualTo(4.5));
      expect(contraste(t.colorScheme.onPrimary, t.colorScheme.primary), greaterThanOrEqualTo(4.5));
      expect(contraste(t.appBarTheme.foregroundColor!, t.appBarTheme.backgroundColor!),
          greaterThanOrEqualTo(4.5));
    });

    final fondoDePantalla = temaDeVender(DisenioBarra.blanco).scaffoldBackgroundColor;
    final letras = <String, Color>{
      'texto': blanco.texto,
      'textoMedio': blanco.textoMedio,
      'textoSuave': blanco.textoSuave,
      'bien': blanco.bien,
      'atencion': blanco.atencion,
      'mal': blanco.mal,
      'acento': blanco.acento,
      'acentoTexto': blanco.acentoTexto,
      'nombre': blanco.nombre,
      'precio': blanco.precio,
      'total': blanco.total,
    };
    for (final MapEntry(key: nombre, value: color) in letras.entries) {
      test('$nombre se lee sobre la tarjeta, la pantalla y un aviso', () {
        for (final (dondeNombre, donde) in [
          ('la tarjeta', blanco.superficie),
          ('la pantalla', fondoDePantalla),
          ('un aviso', blanco.alertaFondo),
        ]) {
          expect(contraste(color, donde), greaterThanOrEqualTo(4.5), reason: '$nombre sobre $dondeNombre');
        }
      });
    }

    test('la letra de un botón del acento y la de un aviso de la tarjeta', () {
      expect(contraste(blanco.sobreAcento, blanco.acento), greaterThanOrEqualTo(4.5));
      expect(contraste(blanco.marcaTexto, blanco.marcaFondo.withValues(alpha: 1)), greaterThanOrEqualTo(4.5));
      expect(contraste(blanco.pasoTexto, blanco.pasoFondo), greaterThanOrEqualTo(4.5));
      expect(contraste(blanco.inicialTexto, blanco.inicialDesde), greaterThanOrEqualTo(4.5));
    });

    test('los tres pagos: la letra blanca, grande y en negrita, se lee', () {
      for (final (nombre, fondo) in [
        ('EFECTIVO', blanco.efectivo),
        ('TRANSFERENCIA', blanco.transferencia),
        ('MIXTO', blanco.mixto),
      ]) {
        expect(contraste(Colors.white, fondo), greaterThanOrEqualTo(4.0), reason: nombre);
      }
    });

    test('las líneas se ven sobre la tarjeta', () {
      expect(contraste(blanco.lineaFuerte, blanco.superficie), greaterThan(1.8));
      expect(contraste(blanco.lineaTotal, blanco.superficie), greaterThan(3));
      expect(blanco.linea, isNot(blanco.superficie));
      expect(blanco.alertaBorde, isNot(blanco.alertaFondo));
    });
  });

  // **Una pantalla de la barra no escribe un color a mano**: si lo hace, en Blanco se
  // lee (o no) de casualidad. Afuera quedan solo las que no van con el diseño de la
  // barra (el inicio, la impresora y el abrir caja usan el tema de la app) y lo que es
  // igual en los dos (una sombra, el cartel ámbar del OK con su letra negra).
  test('ninguna pantalla de la barra escribe un color a mano', () {
    const afuera = {
      'barra_home_screen.dart', // el inicio de la barra: tema de la app
      'barra_home_web.dart', // el inicio de la encargada en la web: tema de la app
      'elegir_impresora_screen.dart', // la impresora: tema de la app
      'linea_sin_internet_barra.dart', // va en el inicio de la barra: tema de la app
      'abrir_caja_barra_dialog.dart', // se abre desde el inicio: tema de la app
    };
    const permitido = {
      'Colors.transparent',
      'Colors.white',
      'Colors.black',
      'Colors.amber.shade700', // el cartel ámbar del OK del cierre, con letra negra
      'Color(0x99000000)', // la sombra del nombre sobre la foto (Noche)
      'Color(0xBF000000)', // lo oscuro de abajo de la foto, para el nombre (Noche)
    };
    final colorAMano = RegExp(r'(?<![A-Za-z])Colors\.[a-zA-Z]+(?:\.shade\d+)?|Color\(0x[0-9A-Fa-f]{8}\)');
    final problemas = <String>[];
    for (final carpeta in ['widgets', 'jefe', 'repositor', 'pagina', 'central']) {
      final dir = Directory('lib/features/barra/$carpeta');
      for (final f in dir.listSync().whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final nombre = f.uri.pathSegments.last;
        if (afuera.contains(nombre)) continue;
        final lineas = f.readAsLinesSync();
        for (var i = 0; i < lineas.length; i++) {
          final l = lineas[i];
          if (l.trimLeft().startsWith('//')) continue;
          for (final m in colorAMano.allMatches(l)) {
            if (!permitido.contains(m.group(0))) problemas.add('$carpeta/$nombre:${i + 1}: ${m.group(0)}');
          }
        }
      }
    }
    expect(problemas, isEmpty, reason: 'Un color de la barra va en TemaBarra (Noche y Blanco)');
  });

  test('las pantallas de la barra no fijan Noche: siguen el diseño del aparato', () {
    final problemas = <String>[];
    for (final carpeta in ['widgets', 'jefe', 'repositor', 'pagina', 'central']) {
      for (final f in Directory('lib/features/barra/$carpeta')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))) {
        final texto = f.readAsStringSync();
        if (RegExp(r'(temaDeVender|TemaBarra\.de)\(\s*DisenioBarra\.nocheDorada').hasMatch(texto)) {
          problemas.add(f.path);
        }
      }
    }
    expect(problemas, isEmpty);
  });

  // Pedido desde más arriba del tema de la pantalla (el context de un State que arma
  // su tema en el build), el color es el del diseño de este aparato, no Noche (así
  // quedaban letras de Noche en STOCK con Blanco, 28-nov-2026).
  group('TemaBarra.of sin el tema de la pantalla', () {
    testWidgets('con el diseño del aparato en Blanco, Blanco', (tester) async {
      late TemaBarra visto;
      await tester.pumpWidget(ProviderScope(
        overrides: [disenioDeLaBarraProvider.overrideWith(_SiempreBlanco.new)],
        child: MaterialApp(home: Builder(builder: (c) {
          visto = TemaBarra.of(c);
          return const SizedBox();
        })),
      ));
      expect(visto, same(TemaBarra.blanco));
    });

    testWidgets('sin nada, Noche; con el tema de la pantalla, el de la pantalla', (tester) async {
      late TemaBarra sinNada, conTema;
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        sinNada = TemaBarra.of(c);
        return Theme(
          data: temaDeVender(DisenioBarra.blanco),
          child: Builder(builder: (c2) {
            conTema = TemaBarra.of(c2);
            return const SizedBox();
          }),
        );
      })));
      expect(sinNada, same(TemaBarra.nocheDorada));
      expect(conTema, same(TemaBarra.blanco));
    });
  });
}

class _SiempreBlanco extends DisenioDeLaBarra {
  @override
  DisenioBarra build() => DisenioBarra.blanco;
}
