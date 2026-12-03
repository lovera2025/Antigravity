// El plano del salón en papel: que salga una hoja por cada hoja del armado, en
// los tres estilos, con cualquier apellido, y que diga lo que tiene que decir.
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:arguello_events/features/common/services/pdf_service.dart';
import 'package:arguello_events/features/common/services/plano_pdf.dart';
import 'package:arguello_events/features/eventos/services/mesas_extra_utils.dart';
import 'package:arguello_events/features/plano/estilos/estilo_plano.dart';
import 'package:arguello_events/features/plano/modelo/armado_salon.dart';
import 'package:arguello_events/features/plano/modelo/armados_predefinidos.dart';
import 'package:arguello_events/features/plano/modelo/medidas_salon.dart';
import 'package:arguello_events/features/plano/services/armar_a_medida.dart';
import 'package:arguello_events/features/plano/services/plano_de_la_fiesta.dart';
import 'package:arguello_events/features/plano/services/plano_papel.dart';
import 'package:arguello_events/models/cliente.dart';
import 'package:arguello_events/models/contrato_alumno.dart';
import 'package:arguello_events/models/evento.dart';
import 'package:arguello_events/models/plano_evento.dart';

import 'helpers/leer_pdf.dart';
import 'helpers/salon_puerto_viejo.dart';

ContratoAlumno alumno(
  String id,
  String nombre, {
  List<int> mesas = const [],
  String? division = '5° A',
  int sillas = 0,
}) =>
    ContratoAlumno(
      id: id,
      eventoId: 'e',
      nombreAlumno: nombre,
      cantidadAcompanantes: 0,
      montoTotalPactado: 300000,
      saldoDeudor: 0,
      mesaExtraPrecio: mesas.length > 1 ? 70000.0 * (mesas.length - 1) : 0,
      mesaExtraCantidad: mesas.length > 1 ? mesas.length - 1 : 0,
      sillasExtraCantidad: sillas,
      sillasExtraPrecioTotal: 8000.0 * sillas,
      numeroMesa:
          mesas.isEmpty ? null : MesasExtraUtils.formatearAsignacionMesas(mesas),
      cursoDivision: division,
    );

/// Una familia por mesa de [desde] a [hasta], con apellidos distintos.
List<ContratoAlumno> familias(int desde, int hasta, {String division = '5° A'}) =>
    [
      for (var n = desde; n <= hasta; n++)
        alumno('f$n', 'FAMILIA$n, ALUMNO', mesas: [n], division: division),
    ];

final _evento = Evento(
  id: 'e',
  clienteId: 'c',
  tipo: 'Recepción',
  fechaEvento: DateTime(2026, 12, 5),
  estado: EstadoEvento.planificacion,
  modalidad: 'masivo',
  cliente: Cliente(id: 'c', nombreCompleto: 'ESCUELA DE PRUEBA'),
);

final _cuando = DateTime(2026, 11, 13, 9, 15);

/// Con la letra de fábrica del paquete, para poder leer lo que escribió.
Future<Uint8List> sinLetras(
  PlanoDeLaFiesta plano, {
  EstiloPlano estilo = EstiloPlano.arquitecto,
  bool blancoYNegro = true,
  String? lineaSorteo,
}) =>
    PlanoPdf.construir(
      institucion: 'ESCUELA DE PRUEBA',
      plano: plano,
      estilo: estilo,
      lineaSorteo: lineaSorteo,
      blancoYNegro: blancoYNegro,
      generada: _cuando,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final pagina3 = ArmadosPredefinidos.normal2aPagina3();
  ArmadoSalon aMedida(int cantidad) => ArmarAMedida.armar(
        OpcionesAMedida(playon: PlayonReal.costaSurubi, cantidad: cantidad),
      ).armado;

  group('una hoja de papel por cada hoja del salón', () {
    test('los tres estilos, en color y en blanco y negro, con las letras de la app',
        () async {
      final plano = PlanoDeLaFiesta.desde(
        armado: pagina3,
        config: ConfigPlano(
          fijadas: const {78: MesaFijada(alumnoId: 'fija')},
          libres: const {77: MesaLibre()},
          bloques: const [
            BloqueDivision('5A', 1, 40),
            BloqueDivision('5B', 41, 76),
          ],
        ),
        alumnos: [
          alumno('doble', 'GÓMEZ, SOFÍA', mesas: [1, 2], sillas: 2),
          ...familias(3, 40),
          alumno('dobleb', 'NÚÑEZ, IVÁN', mesas: [41, 42], division: '5° B'),
          ...familias(43, 76, division: '5° B'),
          alumno('fija', 'RÍOS, MATEO', division: '5° B'),
        ],
      );
      for (final estilo in EstiloPlano.values) {
        for (final bn in [false, true]) {
          final bytes = await PdfService.construirPlanoPdf(
            _evento,
            plano,
            estilo: estilo,
            blancoYNegro: bn,
            lineaSorteo: 'Sorteo del 12/11/2026 21:40 hs',
            generada: _cuando,
          );
          expect(paginasDelPdf(bytes), 1, reason: '${estilo.name} bn=$bn');
        }
      }
    });

    test('un salón de dos hojas sale en dos hojas, ni una más', () async {
      final armado = ArmadosPredefinidos.normal2a2b();
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: ConfigPlano.vacia,
        alumnos: familias(1, armado.cantidadComunes),
      );
      for (final estilo in EstiloPlano.values) {
        final bytes = await PdfService.construirPlanoPdf(
          _evento,
          plano,
          estilo: estilo,
          generada: _cuando,
        );
        expect(paginasDelPdf(bytes), 2, reason: estilo.name);
      }
    });

    test('todos los armados de fábrica, vacíos y llenos', () async {
      for (final armado in ArmadosPredefinidos.todos) {
        for (final alumnos in [
          const <ContratoAlumno>[],
          familias(1, armado.mesas.last.numero),
        ]) {
          final bytes = await sinLetras(
            PlanoDeLaFiesta.desde(
              armado: armado,
              config: ConfigPlano.vacia,
              alumnos: alumnos,
            ),
          );
          expect(
            paginasDelPdf(bytes),
            armado.hojas.length,
            reason: '${armado.clave} con ${alumnos.length} familias',
          );
        }
      }
    });

    test('a medida, con el encabezado más largo (título, sorteo y medidas)',
        () async {
      final armado = aMedida(132);
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: const ConfigPlano(
          titulo: 'Fiesta de egresados 2026',
          subtitulo: 'Promoción de los cincuenta años de la escuela',
        ),
        alumnos: familias(1, 132),
      );
      final bytes = await sinLetras(
        plano,
        lineaSorteo: 'Sorteo restaurado el 12/11/2026 21:40 hs · Jefe · '
            '12 cambios con motivo · 3 cambios a mano después',
      );
      expect(paginasDelPdf(bytes), 1);
    });

    test('con los dos sorteos nombrados arriba (dos renglones) sigue entrando '
        'en una hoja, en los tres estilos', () async {
      final armado = aMedida(132);
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: const ConfigPlano(
          titulo: 'Fiesta de egresados 2026',
          subtitulo: 'Promoción de los cincuenta años de la escuela',
        ),
        alumnos: familias(1, 132),
      );
      const dosSorteos = 'Sorteo del 12/11/2026 21:40 hs · Jefe · 128 familias\n'
          'Los que faltaban: 20/11/2026 18:05 hs · Jefe · 5 familias (antes, '
          'otro sorteo: 3 familias) · 12 cambios con motivo · 3 cambios a mano '
          'después';
      for (final estilo in EstiloPlano.values) {
        final bytes = await PdfService.construirPlanoPdf(
          _evento,
          plano,
          estilo: estilo,
          lineaSorteo: dosSorteos,
          generada: _cuando,
        );
        expect(paginasDelPdf(bytes), 1, reason: estilo.name);
      }
      final texto = contenidoDelPdf(await sinLetras(plano, lineaSorteo: dosSorteos));
      expect(texto.contains('(faltaban:)'), isTrue);
      expect(texto.contains('(128)'), isTrue);
    });
  });

  group('los colores que eligió la fiesta', () {
    final alumnos = [
      ...familias(1, 10),
      ...familias(11, 20, division: '5° B'),
    ];
    Future<String> papel(Map<String, int> colores, {required bool bn}) async =>
        contenidoDelPdf(await sinLetras(
          PlanoDeLaFiesta.desde(
            armado: pagina3,
            config: ConfigPlano(colores: colores),
            alumnos: alumnos,
          ),
          blancoYNegro: bn,
        ));

    test('en color, cada división sale con el color elegido', () async {
      final base = await papel(const {}, bn: false);
      // Elegir el color que ya tenía por su lugar no cambia el papel.
      expect(await papel(const {'5A': 0, '5B': 1}, bn: false), base);
      expect(await papel(const {'5A': 5}, bn: false), isNot(base));
      // Un índice fuera de la paleta da la vuelta, no rompe.
      expect(await papel(const {'5A': 8}, bn: false), base);
    });

    test('en blanco y negro no cambia nada: ahí no hay colores', () async {
      expect(
        await papel(const {'5A': 5, '5B': 2}, bn: true),
        await papel(const {}, bn: true),
      );
    });
  });

  group('el plano completo, en hoja horizontal o vertical (3-dic-2026)', () {
    // El salón con el Ingreso contra el fondo, lejos de la última fila.
    final conIngreso = ArmarAMedida.acomodar(
      ArmarAMedida.vacio(PlayonReal.costaSurubi),
      cantidad: 60,
    ).armado;
    Future<Uint8List> papel(
      ArmadoSalon armado,
      List<ContratoAlumno> alumnos, {
      bool vertical = false,
    }) =>
        PlanoPdf.construir(
          institucion: 'ESCUELA DE PRUEBA',
          plano: PlanoDeLaFiesta.desde(
            armado: armado,
            config: ConfigPlano.vacia,
            alumnos: alumnos,
          ),
          estilo: EstiloPlano.arquitecto,
          blancoYNegro: true,
          generada: _cuando,
          vertical: vertical,
        );

    for (final vertical in [false, true]) {
      final hoja = vertical ? 'vertical' : 'horizontal';
      test('$hoja: sale el playón entero, con el Ingreso, en una hoja A4 $hoja',
          () async {
        final bytes = await papel(conIngreso, [
          alumno('a', 'GÓMEZ, SOFÍA', mesas: [1, 2]),
          alumno('b', 'ÑANDUBAY, TOMÁS', mesas: [3]),
        ], vertical: vertical);
        final texto = contenidoDelPdf(bytes);
        expect(texto.contains('INGRESO'), isTrue, reason: 'el Ingreso');
        expect(texto.contains('hasta donde'), isFalse);
        expect(texto.contains('sigue'), isFalse);
        expect(paginasDelPdf(bytes), 1);
        final a4 = PdfPageFormat.a4;
        final ancho = vertical ? a4.width : a4.height;
        final alto = vertical ? a4.height : a4.width;
        expect(altoDeLaHoja(bytes), closeTo(alto, 0.5));
        // Nada se sale de la hoja, y ninguna letra es enorme: el 2-dic, en los
        // apellidos de dos renglones, la letra salía multiplicada ("GM…").
        for (final p in palabrasDelPdf(bytes)) {
          expect(p.x, greaterThanOrEqualTo(-0.5), reason: p.texto);
          expect(p.x + p.ancho, lessThanOrEqualTo(ancho + 0.5), reason: p.texto);
          expect(p.y, inInclusiveRange(-0.5, alto + 0.5), reason: p.texto);
          expect(p.cuerpo, lessThanOrEqualTo(16), reason: p.texto);
        }
      });
    }

    test('horizontal: el título y la leyenda van en una columna a la derecha',
        () async {
      final bytes = await papel(conIngreso, [
        alumno('a', 'GÓMEZ, SOFÍA', mesas: [1]),
      ]);
      final palabras = palabrasDelPdf(bytes);
      final escuela = palabras.firstWhere((p) => p.texto == 'ESCUELA');
      final escenario = palabras.firstWhere((p) => p.texto.contains('ESCENARIO'));
      expect(escuela.x, greaterThan(escenario.x + escenario.ancho));
      expect(escuela.x, greaterThan(PdfPageFormat.a4.height * 0.6));
    });

    test('vertical: el título va arriba del plano', () async {
      final bytes = await papel(conIngreso, [
        alumno('a', 'GÓMEZ, SOFÍA', mesas: [1]),
      ], vertical: true);
      final palabras = palabrasDelPdf(bytes);
      final escuela = palabras.firstWhere((p) => p.texto == 'ESCUELA');
      final escenario = palabras.firstWhere((p) => p.texto.contains('ESCENARIO'));
      // El PDF cuenta desde abajo: arriba es más.
      expect(escuela.y, greaterThan(escenario.y));
    });

    test('un apellido compuesto que no entra va en dos renglones, entero',
        () async {
      // A 2,5 m hay lugar debajo para el segundo renglón.
      final armado = ArmarAMedida.armar(
        OpcionesAMedida(
          playon: PlayonReal.costaSurubi,
          cantidad: 60,
          lugarM: 2.5,
        ),
      ).armado;
      final bytes = await papel(armado, [
        alumno('a', 'QUIROGA FERNANDEZ, ANA', mesas: [20]),
      ]);
      final texto = contenidoDelPdf(bytes);
      // En uno solo no entra: van las dos palabras, cada una en su renglón y
      // entera (sin la letra de la app, lo cortado termina en ".").
      expect(texto.contains('(QUIROGA FERNANDEZ)'), isFalse);
      expect(texto.contains('(QUIROGA)'), isTrue);
      expect(texto.contains('(FERNANDEZ)'), isTrue);
    });

    test(
        'si con las sillas no entran los apellidos, la hoja va sin sillas y '
        'con los apellidos', () async {
      // Un playón más chico, a 2 m entre mesas.
      final armado = ArmarAMedida.armar(
        const OpcionesAMedida(
          playon: PlayonReal(frenteM: 22, fondoM: 30, profundidadM: 26),
          cantidad: 60,
        ),
      ).armado;
      ({double tam, bool sillas}) a(double escala, {bool hayApellidos = true}) =>
          PlanoPdf.letraYSillas(
            armado: armado,
            hoja: 'A',
            estilo: EstiloPlano.arquitecto,
            escala: escala,
            hayApellidos: hayApellidos,
          );
      // A esta escala, con las sillas el apellido no entra entre las filas y
      // sin ellas sí: la hoja va sin sillas.
      expect(a(0.29).sillas, isFalse);
      expect(a(0.29).tam, greaterThan(0));
      // Con lugar, van las dos cosas; sin apellidos que escribir, las sillas.
      expect(a(0.38).sillas, isTrue);
      expect(a(0.38).tam, greaterThan(0));
      expect(a(0.29, hayApellidos: false).sillas, isTrue);
      // Y si ni sin sillas entra, las sillas quedan y el apellido no va.
      expect(a(0.22), (tam: 0.0, sillas: true));
      final bytes = await papel(armado, [
        alumno('a', 'GÓMEZ, SOFÍA', mesas: [1, 2]),
        alumno('b', 'ÑANDUBAY, TOMÁS', mesas: [3]),
      ]);
      final texto = contenidoDelPdf(bytes);
      expect(texto.contains('(GÓMEZ)'), isTrue);
      expect(texto.contains('(ÑANDUBAY)'), isTrue);
      expect(texto.contains('no se leen'), isFalse);
    });
  });

  group('lo que dice el papel', () {
    test('los números, los apellidos y lo que mide el playón', () async {
      // Con el plano completo (3-dic-2026) el playón entero entra en la hoja: a
      // 2 m entre mesas no queda lugar para el apellido entre una fila y la de
      // abajo, a 2,5 m sí (la Técnica tiene 2,5 m de una fila a la otra).
      final armado = ArmarAMedida.armar(
        OpcionesAMedida(
          playon: PlayonReal.costaSurubi,
          cantidad: 60,
          lugarM: 2.5,
        ),
      ).armado;
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: ConfigPlano.vacia,
        alumnos: [
          alumno('a', 'GÓMEZ, SOFÍA', mesas: [1, 2]),
          alumno('b', 'ÑANDUBAY, TOMÁS', mesas: [3]),
        ],
      );
      final texto = contenidoDelPdf(await sinLetras(plano));
      expect(texto.contains('(GÓMEZ)'), isTrue, reason: '(GÓMEZ)');
      expect(texto.contains('(ÑANDUBAY)'), isTrue, reason: '(ÑANDUBAY)');
      // La segunda mesa de una familia no repite el apellido.
      expect('(GÓMEZ)'.allMatches(texto).length, 1);
      expect(texto.contains('(60)'), isTrue, reason: '(60)');
      // Lo que mide el playón va en el encabezado.
      expect(texto.contains('frente'), isTrue, reason: 'frente');
      expect(texto.contains('costado'), isTrue, reason: 'costado');
      expect(texto.contains('aproximadas'), isTrue, reason: 'aproximadas');
    });

    test('un armado del Canva no habla del playón', () async {
      final plano = PlanoDeLaFiesta.desde(
        armado: pagina3,
        config: ConfigPlano.vacia,
        alumnos: familias(1, 10),
      );
      final texto = contenidoDelPdf(await sinLetras(plano));
      expect(texto.contains('frente'), isFalse, reason: 'frente');
      expect(texto.contains('(78)'), isTrue, reason: '(78)');
    });

    test('con el pasto en uso, la leyenda dice que hay que avisar', () async {
      final armado = ArmadosPredefinidos.tecnica1a1b();
      final pasto = armado.pasto.first;
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: ConfigPlano.vacia,
        alumnos: [alumno('p', 'PASTORE, LUZ', mesas: [pasto])],
      );
      final texto = contenidoDelPdf(await sinLetras(plano));
      expect(texto.contains('Pasto'), isTrue, reason: 'Pasto');
      expect(texto.contains('avisar'), isTrue, reason: 'avisar');
      expect(texto.contains('(PASTORE)'), isTrue, reason: '(PASTORE)');
    });

    test('sin pasto, libres ni fijadas, la leyenda no los nombra', () async {
      final plano = PlanoDeLaFiesta.desde(
        armado: pagina3,
        config: ConfigPlano.vacia,
        alumnos: familias(1, 5),
      );
      final texto = contenidoDelPdf(await sinLetras(plano));
      expect(texto.contains('Pasto'), isFalse, reason: 'Pasto');
      expect(texto.contains('Libre'), isFalse, reason: 'Libre');
      expect(texto.contains('Fijada'), isFalse, reason: 'Fijada');
    });

    test('una fijada que ya se entregó es una mesa más: sin marca ni leyenda',
        () async {
      // 12-nov-2026: el papel se reparte, y no dice a quién se le fijó la
      // mesa. La que todavía espera a su familia sí se marca.
      PlanoDeLaFiesta con({required bool entregada}) => PlanoDeLaFiesta.desde(
            armado: pagina3,
            config: const ConfigPlano(
              fijadas: {7: MesaFijada(alumnoId: 'fija', motivo: 'orden')},
            ),
            alumnos: [
              ...familias(1, 5),
              alumno('fija', 'RÍOS, MATEO', mesas: entregada ? [7] : const []),
            ],
          );
      final entregada = contenidoDelPdf(await sinLetras(con(entregada: true)));
      expect(entregada.contains('Fijada'), isFalse, reason: 'entregada');
      expect(entregada.contains('fijada'), isFalse, reason: 'el resumen');
      expect(entregada.contains('(RÍOS)') || entregada.contains('OS)'), isTrue);
      final esperando = contenidoDelPdf(await sinLetras(con(entregada: false)));
      expect(esperando.contains('Fijada'), isTrue, reason: 'esperando');
    });

    test('un apellido con signos que la letra no tiene no frena el PDF',
        () async {
      final plano = PlanoDeLaFiesta.desde(
        armado: pagina3,
        config: ConfigPlano.vacia,
        alumnos: [
          alumno('r', 'ŻÓŁĆ 😀 ΩMEGA, X', mesas: [1]),
          alumno('l', 'DE LA FUENTE Y GONZÁLEZ DEL VALLE, ANA', mesas: [2]),
          alumno('v', ', SIN APELLIDO', mesas: [3]),
        ],
      );
      // Con la letra de fábrica y con las de la app.
      expect(paginasDelPdf(await sinLetras(plano)), 1);
      for (final estilo in EstiloPlano.values) {
        final bytes = await PdfService.construirPlanoPdf(
          _evento,
          plano,
          estilo: estilo,
          generada: _cuando,
        );
        expect(paginasDelPdf(bytes), 1, reason: estilo.name);
      }
    });
  });

  group('los apellidos entran o no se escriben', () {
    test('con las mesas chicas no se escriben y el pie lo dice', () async {
      // El playón lleno no se recorta: las mesas quedan chicas.
      const opciones = OpcionesAMedida(
        playon: PlayonReal.costaSurubi,
        cantidad: 1,
      );
      final lleno = ArmarAMedida.capacidad(opciones);
      final armado = aMedida(lleno);
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: ConfigPlano.vacia,
        alumnos: [alumno('a', 'GÓMEZ, SOFÍA', mesas: [1])],
      );
      final bytes = await sinLetras(plano);
      final texto = contenidoDelPdf(bytes);
      expect(paginasDelPdf(bytes), 1);
      expect(texto.contains('(GÓMEZ)'), isFalse, reason: '(GÓMEZ)');
      expect(texto.contains('apellidos'), isTrue, reason: 'apellidos');
      // El número sí va siempre.
      expect(texto.contains('($lleno)'), isTrue, reason: '($lleno)');
    });

    test('el alto de la letra entra entre una mesa y la de abajo', () {
      for (final estilo in EstiloPlano.values) {
        for (final escala in [0.2, 0.3, 0.4, 0.6, 1.0]) {
          final tam = PlanoPdf.tamApellido(
            armado: pagina3,
            hoja: 'A',
            estilo: estilo,
            escala: escala,
          );
          if (tam == 0) continue;
          expect(tam, greaterThanOrEqualTo(PlanoPdf.apellidoMinimoPt));
          expect(tam, lessThanOrEqualTo(PlanoPdf.apellidoMaximoPt));
          // Las filas de la página 3 están a 115 unidades.
          final hueco =
              (115 - 2 * PlanoPdf.ocupa(pagina3, estilo, escala)) * escala;
          expect(tam, lessThan(hueco), reason: '${estilo.name} a $escala');
        }
      }
    });

    // Lo encontró el recorrido con el mouse (2-nov): con el playón entero, a 3 m,
    // el tope por el tamaño de la mesa dejaba la letra en cero, y sobraba lugar.
    test('Puerto Viejo real lleva los apellidos, también en la otra mesa', () async {
      final armado = ArmarAMedida.ordenarNumeros(armadoDePuertoViejo()).armado;
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: ConfigPlano.vacia,
        alumnos: [
          alumno('a', 'GÓMEZ, SOFÍA', mesas: [5, 29]),
          alumno('b', 'PÉREZ, ANA', mesas: [8]),
        ],
      );
      final texto = contenidoDelPdf(await sinLetras(plano));
      expect('(GÓMEZ)'.allMatches(texto), hasLength(2), reason: 'las dos mesas');
      expect('(PÉREZ)'.allMatches(texto), hasLength(1));
      expect(texto.contains('no se leen'), isFalse);
    });

    // Lo encontró el recorrido: el nombre de un sector va con letras separadas, y
    // en un PDF eso queda puesto. Los apellidos salían más anchos de lo medido y
    // corridos de su mesa.
    test('después de un nombre con letras separadas se vuelve a cero', () async {
      final armado = ArmarAMedida.ordenarNumeros(armadoDePuertoViejo()).armado;
      final plano = PlanoDeLaFiesta.desde(
        armado: armado,
        config: ConfigPlano.vacia,
        alumnos: [alumno('a', 'GÓMEZ, SOFÍA', mesas: [5])],
      );
      final texto = contenidoDelPdf(await sinLetras(plano));
      final apellido = texto.indexOf('(GÓMEZ)');
      expect(apellido, greaterThan(0));
      final antes = texto.substring(0, apellido);
      final ultimo = RegExp(r'(-?[\d.]+) Tc').allMatches(antes).last;
      expect(double.parse(ultimo.group(1)!), 0);
    });

    // Lo encontró el recorrido: el apellido y la flecha de la última fila quedaban
    // afuera del recorte. El número de la otra mesa no se puede perder.
    test('el recorte deja lugar a lo que se escribe debajo de la última fila', () {
      final armado = ArmarAMedida.ordenarNumeros(armadoDePuertoViejo()).armado;
      const estilo = EstiloPlano.arquitecto;
      const proporcion = 1.9;
      var abajo = 0.0;
      late RectPlano marco;
      late double escala;
      late double tam;
      for (var vuelta = 0; vuelta < 4; vuelta++) {
        marco = PlanoPapel.marco(armado, 'A', proporcion: proporcion, abajo: abajo);
        escala = 480 / marco.alto;
        tam = PlanoPdf.tamApellido(
          armado: armado,
          hoja: 'A',
          estilo: estilo,
          escala: escala,
        );
        abajo = PlanoPdf.lugarDebajo(
          armado: armado,
          estilo: estilo,
          escala: escala,
          tamApellido: tam,
          conFlecha: true,
        );
      }
      expect(tam, greaterThan(0));
      final ultimaFila = armado.mesas.map((m) => m.y).reduce(max);
      final fin = ultimaFila +
          PlanoPdf.ocupa(armado, estilo, escala) +
          (tam * 1.15 + tam * 1.15) / escala;
      expect(marco.abajo, greaterThanOrEqualTo(fin));
    });

    test('sin nada para escribir debajo no se pide lugar', () {
      expect(
        PlanoPdf.lugarDebajo(
          armado: armadoDePuertoViejo(),
          estilo: EstiloPlano.arquitecto,
          escala: 0.5,
          tamApellido: 0,
          conFlecha: false,
        ),
        0,
      );
    });

    test('a una escala muy chica no hay apellidos; a una grande, sí', () {
      expect(
        PlanoPdf.tamApellido(
          armado: pagina3,
          hoja: 'A',
          estilo: EstiloPlano.arquitecto,
          escala: 0.1,
        ),
        0,
      );
      expect(
        PlanoPdf.tamApellido(
          armado: pagina3,
          hoja: 'A',
          estilo: EstiloPlano.arquitecto,
          escala: 0.4,
        ),
        greaterThan(0),
      );
    });
  });
}
