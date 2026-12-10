import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/barra/central/barra_con_la_red.dart';
import 'package:arguello_events/features/barra/central/buscar_central.dart';
import 'package:arguello_events/features/barra/central/central_barra.dart';
import 'package:arguello_events/features/barra/central/cliente_de_la_central.dart';
import 'package:arguello_events/features/barra/central/comprobacion_con_la_nube.dart';
import 'package:arguello_events/features/barra/central/comprobacion_con_la_nube_de_la_app.dart';
import 'package:arguello_events/features/barra/central/filas_de_la_red.dart';
import 'package:arguello_events/features/barra/central/linea_de_la_caja.dart';
import 'package:arguello_events/core/services/avance_de_la_subida.dart';
import 'package:arguello_events/features/barra/central/subidor_de_lo_de_otros.dart';
import 'package:arguello_events/features/barra/cuentas/reglas_de_la_barra.dart';
import 'package:arguello_events/features/barra/datos/barra_repositorio.dart';
import 'package:arguello_events/features/barra/services/barra_sin_internet.dart';

import 'helpers/barra_en_memoria.dart';
import 'helpers/nube_de_la_subida_en_memoria.dart';

/// **Las tablets le entregan todo al celu y el celu sube** (10-dic-2026, después de
/// Güemes). Las tablets no tienen internet: al conectarse a la central (o al prenderla) le
/// pasan todo, la central les dice "lo tengo" (`recibido`) y ellas lo sueltan de su cola. El
/// celu lo sube cuando tiene internet. De punta a punta, con la central y las tablets de
/// verdad por la red de esta PC (loopback); barras y nube en memoria.
const _fiesta = 'e0000000-0000-4000-8000-000000000210';
const _cerveza = 'd0000000-0000-4000-8000-000000000001';
const _fernet = 'd0000000-0000-4000-8000-000000000002';

Future<void> hasta(bool Function() listo, {String? que, int segundos = 10}) async {
  final limite = DateTime.now().add(Duration(seconds: segundos));
  while (!listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

Future<void> hastaQue(Future<bool> Function() listo, {String? que}) async {
  final limite = DateTime.now().add(const Duration(seconds: 10));
  while (!await listo()) {
    if (DateTime.now().isAfter(limite)) fail('no pasó: ${que ?? 'lo esperado'}');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// Un puerto donde no escucha nadie: la tablet "sin central".
Future<int> puertoMuerto() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final p = s.port;
  await s.close();
  return p;
}

class _Tablet {
  _Tablet(this.nombre, this.barra, this.caja, this.cliente);
  final String nombre;
  final BarraEnMemoria barra;
  final BarraConLaRed caja;
  final ClienteDeLaCentral cliente;
  CajaBarra? caja_;
  CajaBarra get cajaAbierta => caja_!;
  set cajaAbierta(CajaBarra c) => caja_ = c;
  var entregas = 0;

  /// Lo que la tablet tiene en su cola (las ventas y lo demás).
  Set<String> get cola => {...barra.sinSubir, ...barra.otrosSinSubir};
}

/// Una marca que falla al guardarse: el celu no puede anotar que hay algo por subir.
class _MarcaQueFalla implements MarcaDeLoDeOtros {
  @override
  Future<Set<String>> fiestas() async => {};
  @override
  Future<void> poner(String eventoId) async => throw StateError('sin lugar (prueba)');
  @override
  Future<void> sacar(String eventoId) async {}
}

/// Una marca que tarda en guardarse.
class _MarcaLenta implements MarcaDeLoDeOtros {
  final marcadas = <String>{};
  Completer<void> listo = Completer<void>();
  @override
  Future<Set<String>> fiestas() async => {...marcadas};
  @override
  Future<void> poner(String eventoId) async {
    await listo.future;
    marcadas.add(eventoId);
  }

  @override
  Future<void> sacar(String eventoId) async => marcadas.remove(eventoId);
}

void main() {
  late QuienEsQuienEnMemoria personas;
  late BarraEnMemoria celular;
  late NubeDeLaSubidaEnMemoria nube;
  late MarcaDeLoDeOtros marca;
  late bool internetEnElCelular;
  late SubidorDeLoDeOtros subidor;
  late CentralBarra central;
  late StreamSubscription<String> avisa;
  late DondeEstaLaCentral donde;
  final aCerrar = <ClienteDeLaCentral>[];
  var prendida = false;

  /// La central como la arma la app (`CentralDeLaBarra.prender`), con [marcaDelCelu].
  Future<void> prender({MarcaDeLoDeOtros? marcaDelCelu, bool deAntes = false}) async {
    marca = marcaDelCelu ?? MarcaDeLoDeOtrosEnMemoria();
    subidor = SubidorDeLoDeOtros(
      barra: celular,
      nube: nube,
      marca: marca,
      hayInternet: () => internetEnElCelular,
      demora: const Duration(milliseconds: 20),
      esperas: const [Duration(milliseconds: 50)],
    );
    central = CentralBarra(
      eventoId: _fiesta,
      barra: celular,
      quienEsQuien: personas,
      alGuardar: () => subidor.pedir(_fiesta),
      confirmadasEnLaNube: subidor.confirmadasDe,
      alPreguntarPorLaNube: () => subidor.pedirSiHayInternet(_fiesta),
      // Una central de antes (la 6.9.20) no se hace cargo: no dice "lo tengo".
      seHaceCargo: deAntes ? null : () => subidor.hacerseCargo(_fiesta),
    );
    avisa = subidor.subio.listen((e) {
      if (e == _fiesta) central.avisarQueSubio();
    });
    final puerto = await central.arrancar(desde: 0, en: InternetAddress.loopbackIPv4);
    donde = DondeEstaLaCentral('127.0.0.1', puerto);
    prendida = true;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    personas = QuienEsQuienEnMemoria();
    celular = BarraEnMemoria()..equipo = 'celular-del-jefe';
    celular.reloj = () => DateTime.now().toUtc();
    nube = NubeDeLaSubidaEnMemoria();
    // **El celu no tiene internet en toda la noche**: el caso del campo.
    internetEnElCelular = false;
  });

  tearDown(() async {
    for (final c in aCerrar) {
      c.dispose();
    }
    aCerrar.clear();
    if (!prendida) return;
    prendida = false;
    await avisa.cancel();
    subidor.cerrar();
    await central.cerrar();
  });

  /// Una tablet sin internet, con el PIN de [persona]. [conectada] false: arranca apuntando
  /// a un lugar donde no hay central (se vende igual).
  Future<_Tablet> tablet(String equipo, String persona, RolEnLaBarra rol, {bool conectada = true}) async {
    final barra = BarraEnMemoria()..equipo = equipo;
    barra.reloj = () => DateTime.now().toUtc();
    final cred = personas.persona('op-$equipo', persona, rol: rol);
    late _Tablet t;
    final cliente = ClienteDeLaCentral(
      credencial: () async => cred,
      eventoId: _fiesta,
      equipo: equipo,
      nombreCaja: persona,
      barra: barra,
      aMano: conectada ? donde : DondeEstaLaCentral('127.0.0.1', await puertoMuerto()),
      latido: const Duration(milliseconds: 100),
      silencioMaximo: const Duration(seconds: 2),
      pausa: const Duration(milliseconds: 50),
      preguntaCada: const Duration(milliseconds: 300),
      alEntregar: () async => t.entregas++,
    );
    aCerrar.add(cliente);
    final aviso = AvisoALaRed()..salida = cliente.mandar;
    cliente.arrancar();
    if (conectada) await hasta(() => cliente.conectada, que: '$persona conectada a la central');
    final caja = BarraConLaRed(caja: barra, jefe: barra, red: barra, aviso: aviso, rolDeQuienUsa: () => rol);
    return t = _Tablet(persona, barra, caja, cliente);
  }

  Future<void> abrir(_Tablet t, int numero, {String barra = 'Barra 1'}) async {
    t.cajaAbierta = await t.caja.abrirCaja(
      eventoId: _fiesta,
      operadorId: 'op-${t.barra.equipo}',
      operadorNombre: t.nombre,
      numeroCaja: numero,
      sede: barra,
    );
  }

  Future<VentaBarra> vender(_Tablet t, String producto, {int cantidad = 1}) {
    final precio = producto == _cerveza ? 3500.0 : 6000.0;
    return t.caja.vender(
      caja: t.cajaAbierta,
      renglones: [
        RenglonVenta(
          productoId: producto,
          nombre: producto == _cerveza ? 'Cerveza lata' : 'Fernet con coca',
          precio: precio,
          cantidad: cantidad,
        ),
      ],
      medio: MedioBarra.efectivo,
      efectivo: precio * cantidad,
      quien: t.nombre,
    );
  }

  Future<ValeBarra> vale(_Tablet t, VentaBarra v) => t.caja.anotarVale(ValeBarra.salio(
        venta: v,
        bebidas: [for (final r in v.renglones) BebidaDelVale(r.cantidad, r.nombre)],
        porSeparado: false,
        hechoPor: t.nombre,
        ahora: DateTime.now(),
      ));

  /// Lo que dice la línea de VENDER de [t], con lo que tiene su cola y su cliente.
  Future<TextosDeLaCaja> linea(_Tablet t) async => TextosDeLaCaja.de(
        DatosSinInternetBarra(hayInternet: false, pendientes: await t.barra.pendientesDeLaBarra(), contado: true),
        central: t.cliente.estado,
        porLaCentral: t.cliente.subioPorLaCentral,
        porEntregar: t.cliente.porEntregar,
        enLaCola: t.cliente.enLaColaDeLaFiesta,
      );

  /// Lo de la cola de [t] que no es su caja: lo que ya tendría que haber soltado.
  Set<String> sinSoltar(_Tablet t) => {...t.cola}..remove(t.caja_?.id);

  test('la noche de Güemes, con el celu sin internet: cada tablet le entrega todo y queda "Nada por entregar"; '
      'al darle internet al celu, la nube queda fila por fila igual a las tablets', () async {
    await prender();
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    final sofia = await tablet('tablet-1b', 'Sofía', RolEnLaBarra.cajera);
    final tino = await tablet('tablet-2b', 'Tino', RolEnLaBarra.cajera);
    final romi = await tablet('tablet-romi', 'Romi', RolEnLaBarra.encargada);
    // **La central prendida tarde**: Lucía vendió antes de que la encontrara.
    final lucia = await tablet('tablet-2a', 'Lucía', RolEnLaBarra.cajera, conectada: false);
    await abrir(marta, 1);
    await abrir(sofia, 2);
    await abrir(tino, 6, barra: 'Barra 2');
    await abrir(lucia, 5, barra: 'Barra 2');
    final cajeras = [marta, sofia, lucia, tino];

    for (final t in cajeras) {
      final v = await vender(t, _cerveza, cantidad: 2);
      await vale(t, v);
      await vender(t, _fernet);
    }
    expect(lucia.cola, hasLength(4), reason: 'sin central, todo queda en su cola: la caja, dos ventas y el vale');
    expect(lucia.cliente.porEntregar, isNull, reason: 'nunca habló con una central que diga "lo tengo"');

    // Ahora la encuentra: le pasa todo lo de antes.
    lucia.cliente.ponerAMano(donde);
    await hasta(() => lucia.cliente.conectada, que: 'Lucía encuentra la central');
    for (final t in cajeras) {
      await hasta(() => sinSoltar(t).isEmpty, que: '${t.nombre} suelta lo que le entregó al celu');
    }
    expect(celular.ventasGuardadas, hasLength(8));

    // **Se corta el wifi de Tino un rato** y sigue vendiendo.
    tino.cliente.ponerAMano(DondeEstaLaCentral('127.0.0.1', await puertoMuerto()));
    await hasta(() => !tino.cliente.conectada, que: 'Tino sin central');
    final deTinoSinWifi = [for (var i = 0; i < 3; i++) await vender(tino, _cerveza)];
    await hasta(() => tino.cliente.porEntregar == 3, que: 'Tino dice "3 por entregar a la central"');
    expect((await linea(tino)).subida, '3 por entregar a la central');
    tino.cliente.ponerAMano(donde);
    await hasta(() => sinSoltar(tino).isEmpty, que: 'Tino entrega lo de sin wifi al volver');
    expect(celular.ventasGuardadas.map((v) => v.id), containsAll(deTinoSinWifi.map((v) => v.id)));

    // La encargada anula y retira; los cierres con su OK.
    final paraAnular = await vender(marta, _fernet);
    await hasta(() => romi.barra.ventasGuardadas.any((v) => v.id == paraAnular.id));
    await romi.caja.anular(
      romi.barra.ventasGuardadas.firstWhere((v) => v.id == paraAnular.id),
      motivo: 'Se equivocó de trago',
      quien: 'Romi',
      valeVolvio: false,
    );
    await romi.caja.anotarMovimientoDeCaja(
      MovimientoDeCaja.nuevo(
        eventoId: _fiesta,
        cajaBarraId: marta.cajaAbierta.id,
        tipo: TipoMovimientoDeCaja.retiro,
        monto: 5000,
        motivo: 'Para la caja fuerte',
        hechoPor: 'Romi',
        ahora: DateTime.now(),
      ),
      quien: 'Romi',
    );
    await hasta(() => romi.cola.isEmpty, que: 'la encargada entrega su anulación y su retiro');
    for (final t in cajeras) {
      final pedido = await t.caja.anotarPasoDelCierre(
        PasoDelCierre.pedir(caja: t.cajaAbierta, efectivoContado: 1000, hechoPor: t.nombre, ahora: DateTime.now()),
      );
      await hastaQue(() async => (await romi.barra.pasosDelCierre(_fiesta)).any((p) => p.id == pedido.id));
      final ok = await romi.caja.anotarPasoDelCierre(
        PasoDelCierre.responder(pedido: pedido, tipo: TipoPasoDelCierre.ok, hechoPor: 'Romi', ahora: DateTime.now()),
      );
      await hastaQue(() async => (await t.barra.pasosDelCierre(_fiesta)).any((p) => p.id == ok.id));
      t.cajaAbierta = await t.caja.cerrarCaja(t.cajaAbierta, efectivoContado: 1000, diferencia: 0, quien: t.nombre);
    }

    // ── Al terminar la noche: todo en el celu, nada en la nube, y cada tablet "Nada por
    // entregar". La caja queda en su cola, marcada como entregada (se edita en el lugar). ──
    for (final t in [...cajeras, romi]) {
      await hasta(() => sinSoltar(t).isEmpty && t.cliente.porEntregar == 0, que: '${t.nombre}: nada por entregar');
      final l = await linea(t);
      expect(l.subida, 'Nada por entregar · lo sube la central', reason: t.nombre);
      expect(l.tonoSubida, TonoDeLaLinea.bien);
      expect(t.entregas, greaterThan(0), reason: '${t.nombre}: queda anotado para compararlo con la nube');
    }
    for (final t in cajeras) {
      expect(t.cola, {t.cajaAbierta.id}, reason: '${t.nombre}: solo su caja, ya cerrada');
      expect(t.barra.sacadasPorLaCentral, 0, reason: 'nada se dio por subido: la nube no confirmó nada');
    }
    expect(nube.tablas.values.every((t) => t.isEmpty), isTrue, reason: 'el celu no tuvo internet');
    expect(await marca.fiestas(), {_fiesta}, reason: 'el celu tiene anotado que hay algo por subir');

    // ── Al otro día, el celu con internet: sube todo. ──────────────────────────────
    internetEnElCelular = true;
    await subidor.alVolverInternet();
    await hasta(() => [...cajeras, romi].every((t) => t.cola.isEmpty),
        que: 'las cajas cerradas también salen de la cola (la nube las confirmó)');
    final hecho = <String, Map<String, Map<String, Object?>>>{};
    for (final t in [...cajeras, romi]) {
      final filas = await t.barra.filasDeLaFiesta(_fiesta);
      for (final tabla in tablasDeLaRed) {
        for (final f in filas[tabla] ?? const <Map<String, Object?>>[]) {
          if (f['device_id'] == t.barra.equipo) (hecho[tabla] ??= {})[f['id'] as String] = f;
        }
      }
    }
    expect(hecho['barra_ventas'], hasLength(12));
    expect(hecho['barra_vales'], hasLength(4));
    for (final tabla in tablasDeLaRed) {
      final enLaNube = nube.de(tabla);
      final deLasTablets = hecho[tabla] ?? const {};
      expect(enLaNube.keys.toSet(), deLasTablets.keys.toSet(), reason: '$tabla: ni una fila de más ni de menos');
      for (final e in deLasTablets.entries) {
        expect(jsonEncode(enLaNube[e.key]), jsonEncode(e.value), reason: '$tabla ${e.key}: igual a la de la tablet');
      }
    }
    for (final c in nube.de('barra_cajas').values) {
      expect(c['cerrada_at'], isNotNull, reason: 'ninguna caja abierta en la nube');
    }
  });

  test('con la llave apagada en el celu, nadie suelta nada: como la 6.9.20', () async {
    await prender();
    central.acusarRecibido = false;
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    await abrir(marta, 1);
    await vender(marta, _cerveza);
    await hasta(() => celular.ventasGuardadas.length == 1, que: 'la venta llega al celu');
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(marta.cola, hasLength(2), reason: 'la caja y la venta siguen en su cola');
    expect(marta.cliente.porEntregar, isNull);
    expect((await linea(marta)).subida, startsWith('Sin internet · 2 por subir'));
  });

  test('si la llave se prende a mitad de la noche, al reconectarse la tablet entrega lo de antes', () async {
    await prender();
    central.acusarRecibido = false;
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    await abrir(marta, 1);
    await vender(marta, _cerveza);
    await vender(marta, _fernet);
    await hasta(() => celular.ventasGuardadas.length == 2, que: 'las dos ventas en el celu');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(marta.cola, hasLength(3));
    central.acusarRecibido = true;
    // Se corta y vuelve (el wifi): manda todo lo suyo, que el celu ya tenía.
    marta.cliente.ponerAMano(donde);
    await hasta(() => sinSoltar(marta).isEmpty, que: 'lo que el celu ya tenía, entregado');
    await hasta(() => marta.cliente.porEntregar == 0);
  });

  test('una central de antes (sin "lo tengo"): la tablet nueva hace lo de siempre', () async {
    await prender(deAntes: true);
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    await abrir(marta, 1);
    await vender(marta, _cerveza);
    await hasta(() => celular.ventasGuardadas.length == 1);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(marta.cola, hasLength(2));
    expect(marta.cliente.porEntregar, isNull);
    expect(marta.entregas, 0);
  });

  test('si el celu no puede anotar que hay algo por subir, no dice "lo tengo"', () async {
    await prender(marcaDelCelu: _MarcaQueFalla());
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    await abrir(marta, 1);
    await vender(marta, _cerveza);
    await hasta(() => celular.ventasGuardadas.length == 1);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(marta.cola, hasLength(2), reason: 'nada sale de la cola si el celu no se hace cargo');
  });

  test('"lo tengo" sale recién con la marca guardada en el celu', () async {
    final lenta = _MarcaLenta();
    await prender(marcaDelCelu: lenta);
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    await abrir(marta, 1);
    final v = await vender(marta, _cerveza);
    await hasta(() => celular.ventasGuardadas.length == 1);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(marta.barra.sinSubir, {v.id}, reason: 'la marca todavía no se guardó');
    lenta.listo.complete();
    await hasta(() => marta.barra.sinSubir.isEmpty, que: 'con la marca guardada, la suelta');
    expect(lenta.marcadas, {_fiesta});
  });

  test('lo que el celu no acepta no se da por entregado (la cajera no anula)', () async {
    await prender();
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    await abrir(marta, 1);
    final v = await vender(marta, _cerveza);
    await hasta(() => marta.barra.sinSubir.isEmpty);
    // Una anulación de la cajera, salteando la llave de la tablet: la central la rechaza.
    final a = await marta.barra.anular(v, motivo: 'prueba', quien: 'Marta');
    await marta.cliente.mandar('barra_anulaciones', a.id);
    await hasta(() => marta.cliente.rechazadas.isNotEmpty, que: 'la central la rechaza');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(marta.barra.otrosSinSubir, contains(a.id), reason: 'sigue en la cola');
    await hasta(() => marta.cliente.porEntregar == 1, que: '"1 por entregar a la central"');
  });

  test('caso Tino: el jefe cierra la caja en el celu y la tablet, con la abierta en su cola, se queda con la cerrada',
      () async {
    await prender();
    final tino = await tablet('tablet-2b', 'Tino', RolEnLaBarra.cajera);
    await abrir(tino, 6, barra: 'Barra 2');
    await hasta(() => celular.cajasGuardadas.length == 1);
    await hasta(() => tino.cliente.porEntregar == 0, que: 'la abierta, entregada');
    expect(tino.cola, {tino.cajaAbierta.id}, reason: 'la abierta queda en la cola, marcada como entregada');
    // El jefe la cierra desde el celu.
    final jefe = BarraConLaRed(
      caja: celular,
      jefe: celular,
      red: celular,
      aviso: AvisoALaRed()..salida = central.difundirDeEstaPc,
      rolDeQuienUsa: () => RolEnLaBarra.jefe,
    );
    await jefe.cerrarCaja(celular.cajasGuardadas.single, efectivoContado: 0, diferencia: 0, quien: 'Jefe');
    await hasta(() => tino.barra.cajasGuardadas.single.cerradaAt != null, que: 'a Tino le llega la cerrada');
    expect(tino.cola, isEmpty, reason: 'la abierta salió de su cola: ya no puede reabrir nada');
  });

  test('Prueba 0: toda tabla que la barra escribe de noche viaja al celu', () {
    // Lo que escribe la base del equipo (`_guardar(txn, 'tabla', …)`). Cada tabla es de la
    // noche (viaja por la red del salón y la central la sube) o del jefe, que la carga con
    // internet antes de salir. **Una tabla nueva de la barra tiene que caer en una de las
    // dos**: si se escribe de noche y no viaja, vuelve a depender de que esa tablet tenga
    // internet, que es lo que pasó en Güemes.
    const delJefeConInternet = {
      'barra_productos',
      'barra_recetas',
      'barra_costos',
      'barra_precios',
      'barra_recargos',
      'barra_stock_del_dia',
      'barra_proveedores',
      'barra_proveedor_de_producto',
    };
    final fuente = File('lib/features/barra/datos/barra_local.dart').readAsStringSync();
    final escritas = {
      for (final m in RegExp(r"_guardar\(\s*txn,\s*'(barra_[a-z_]+)'").allMatches(fuente)) m.group(1)!,
    };
    expect(escritas, isNotEmpty);
    for (final t in escritas) {
      expect(tablasDeLaRed.contains(t) || delJefeConInternet.contains(t), isTrue,
          reason: '$t: ¿se escribe de noche? Si sí, va en tablasDeLaRed; si no, en delJefeConInternet');
    }
    for (final t in tablasDeLaRed) {
      expect(escritas, contains(t), reason: '$t está en la red y la base no la escribe');
    }
  });

  test('las palabras de VENDER', () {
    TextosDeLaCaja de({int? porEntregar, int enLaCola = 0, int quedan = 0, DateTime? comprobado}) => TextosDeLaCaja.de(
          DatosSinInternetBarra(
            hayInternet: false,
            pendientes: PendientesDeLaBarra(otros: quedan),
            contado: true,
            comprobadoA: comprobado,
          ),
          central: EstadoDeLaCentral.conectada,
          porEntregar: porEntregar,
          enLaCola: enLaCola,
        );
    expect(de(porEntregar: 0, enLaCola: 1, quedan: 1).subida, 'Nada por entregar · lo sube la central');
    expect(de(porEntregar: 0, enLaCola: 1, quedan: 1).tonoSubida, TonoDeLaLinea.bien);
    expect(de(porEntregar: 2, enLaCola: 3, quedan: 3).subida, '2 por entregar a la central');
    expect(de(porEntregar: 0, enLaCola: 1, quedan: 3).subida, 'Nada por entregar · lo sube la central · 2 por subir',
        reason: 'lo que no es de la red de esta fiesta (un precio) se dice aparte');
    expect(de(quedan: 2).subida, startsWith('Sin internet · 2 por subir'), reason: 'una central de antes');
    expect(de(porEntregar: 0, comprobado: DateTime(2026, 12, 12, 23, 41)).subida, startsWith('Todo subido · comprobado'),
        reason: 'lo que confirma la nube va primero');
    for (final p in [0, 1, 5]) {
      expect(de(porEntregar: p, enLaCola: p, quedan: p).subida, isNot(contains('subido')),
          reason: 'entregar no es subir');
    }
  });

  test('si no puede leer su cola, la tablet no dice "nada por entregar"', () async {
    await prender();
    final marta = await tablet('tablet-1a', 'Marta', RolEnLaBarra.cajera);
    await abrir(marta, 1);
    await vender(marta, _cerveza);
    await hasta(() => marta.cliente.porEntregar == 0);
    marta.barra.fallaAlLeerLaCola = true;
    await vender(marta, _cerveza);
    await hasta(() => marta.cliente.porEntregar == null, que: 'no se sabe: no dice "nada"');
  });

  test('una tablet más nueva: lo que trae una columna que el celu no tiene, no se da por entregado', () async {
    await prender();
    final barra = _BarraMasNueva()..equipo = 'tablet-nueva';
    barra.reloj = () => DateTime.now().toUtc();
    final cred = personas.persona('op-nueva', 'Marta', rol: RolEnLaBarra.cajera);
    final cliente = ClienteDeLaCentral(
      credencial: () async => cred,
      eventoId: _fiesta,
      equipo: 'tablet-nueva',
      nombreCaja: 'Marta',
      barra: barra,
      aMano: donde,
      latido: const Duration(milliseconds: 100),
      pausa: const Duration(milliseconds: 50),
    );
    aCerrar.add(cliente);
    final caja = BarraConLaRed(
      caja: barra,
      jefe: barra,
      red: barra,
      aviso: AvisoALaRed()..salida = cliente.mandar,
      rolDeQuienUsa: () => RolEnLaBarra.cajera,
    );
    cliente.arrancar();
    await hasta(() => cliente.conectada);
    final c = await caja.abrirCaja(eventoId: _fiesta, operadorId: 'op-nueva', operadorNombre: 'Marta', numeroCaja: 1);
    final v = await caja.vender(
      caja: c,
      renglones: [RenglonVenta(productoId: _cerveza, nombre: 'Cerveza lata', precio: 3500, cantidad: 1)],
      medio: MedioBarra.efectivo,
      efectivo: 3500,
      quien: 'Marta',
    );
    await hasta(() => celular.ventasGuardadas.any((x) => x.id == v.id), que: 'la venta llega al celu');
    await hasta(() => cliente.porEntregar == 1, que: 'la caja entregada, la venta no');
    expect(barra.sinSubir, {v.id}, reason: 'la sube la tablet, con su columna');
  });

  test('VENDER no tapa un error de la nube con "Nada por entregar"', () {
    final t = TextosDeLaCaja.de(
      const DatosSinInternetBarra(
        hayInternet: true,
        contado: true,
        pendientes: PendientesDeLaBarra(otros: 1, rechazadasOtros: 1, motivo: 'hay que volver a entrar'),
      ),
      central: EstadoDeLaCentral.conectada,
      porEntregar: 0,
      enLaCola: 1,
    );
    expect(t.subida, startsWith('La nube no aceptó'));
    expect(t.tonoSubida, TonoDeLaLinea.mal);
  });

  test('con lo entregado sin comparar, la cola vacía nunca dice "Todo subido" (también después de reabrir la app)', () {
    expect(
      PalabrasDeLaSubida.de(quedan: 0, avance: null, conInternet: true, ahora: DateTime(2026, 12, 12), entregado: true)
          .texto,
      PalabrasDeLaSubida.nadaPorEntregar,
    );
    final lista = EstadoSinInternetBarra.de(
      DatosSinInternetBarra(hayInternet: true, contado: true, alDia: DateTime(2026, 12, 12, 20), fiestas: 1, entregado: true),
      ahora: DateTime(2026, 12, 12, 23),
    );
    expect(lista.texto, contains(PalabrasDeLaSubida.nadaPorEntregar));
    expect(lista.texto, isNot(contains('Todo subido')));
    // Comparado con la nube, sí.
    expect(
      PalabrasDeLaSubida.de(
        quedan: 0,
        avance: null,
        conInternet: true,
        ahora: DateTime(2026, 12, 12),
        entregado: true,
        comprobadoA: DateTime(2026, 12, 12, 23, 41),
      ).texto,
      startsWith('Todo subido · comprobado'),
    );
  });

  test('escribir algo borra el "comprobado con la nube" de antes', () async {
    var quedan = 1;
    final puesta = PuestaAlDiaBarra(
      accesos: AccesosBarra(
        bajar: () async => true,
        contarFiestas: () async => 1,
        contarSinSubir: () async => quedan,
        comprobar: () async => ResultadoDeLaComprobacion(a: DateTime(2026, 12, 12, 23, 41), volvieronASubir: 0),
        leerAlDia: () async => null,
        anotarAlDia: (_) async {},
      ),
      hayInternet: true,
    );
    addTearDown(puesta.dispose);
    await puesta.arrancar();
    quedan = 0;
    await puesta.recontar();
    await hasta(() => puesta.datos.comprobadoA != null, que: 'comprobado con la nube');
    puesta.escribio();
    expect(puesta.datos.comprobadoA, isNull, reason: 'lo nuevo todavía no se comprobó');
  });

  test('la caja cerrada no reemplaza a la abierta si perdería algo (el jefe corrigió el cambio)', () {
    final abierta = {'id': _caja, 'cambio_inicial': 5000, 'cerrada_at': null, 'operador_nombre': 'Tino'};
    final cerradaConOtroCambio = {
      'id': _caja,
      'cambio_inicial': 0,
      'cerrada_at': '2026-12-12T05:00:00Z',
      'efectivo_contado': 1000,
      'operador_nombre': 'Tino',
    };
    expect(cerradaContieneLaAbierta(abierta: abierta, cerrada: cerradaConOtroCambio), isFalse);
    expect(cerradaContieneLaAbierta(abierta: abierta, cerrada: {...cerradaConOtroCambio, 'cambio_inicial': 5000.0}),
        isTrue);
  });

  group('la red por si el celu se pierde antes de subir', () {
    test('con la marca, la tablet compara con la nube una vez y la saca; sin la nube, la marca queda', () async {
      final aca = _LoDeMisCajas();
      final nubeQueFalla = _NubeParaComprobar()..falla = true;
      await EntregadoALaCentral.anotar();
      await comprobarLoEntregado(ComprobacionConLaNube(aca: aca, nube: nubeQueFalla));
      expect(await EntregadoALaCentral.pendiente(), isTrue, reason: 'sin la nube no se comprobó');

      final nube = _NubeParaComprobar();
      await comprobarLoEntregado(ComprobacionConLaNube(aca: aca, nube: nube));
      expect(aca.volvieron, ['barra_cajas', 'barra_ventas'], reason: 'lo que la nube no tiene vuelve a la cola');
      expect(await EntregadoALaCentral.pendiente(), isFalse);

      aca.volvieron.clear();
      await comprobarLoEntregado(ComprobacionConLaNube(aca: aca, nube: nube));
      expect(aca.volvieron, isEmpty, reason: 'sin la marca no se compara de nuevo');
    });

    test('mira desde la primera entrega, aunque haya sido hace más de 3 días', () async {
      final hace10 = DateTime.now().toUtc().subtract(const Duration(days: 10));
      await EntregadoALaCentral.anotar(ahora: hace10);
      final aca = _LoDeMisCajas();
      await comprobarLoEntregado(ComprobacionConLaNube(aca: aca, nube: _NubeParaComprobar()));
      expect(aca.pidioDesde!.toUtc(), hace10);
    });

    test('si hubo otra entrega mientras comparaba, la marca queda', () async {
      await EntregadoALaCentral.anotar();
      final aca = _LoDeMisCajas()..mientras = () => EntregadoALaCentral.anotar();
      await comprobarLoEntregado(ComprobacionConLaNube(aca: aca, nube: _NubeParaComprobar()));
      expect(await EntregadoALaCentral.pendiente(), isTrue);
    });

    test('compara también lo que hizo fuera de sus cajas (la encargada, el repositor)', () async {
      await EntregadoALaCentral.anotar();
      const anulacion = 'a0000000-0000-4000-8000-000000000001';
      const repuso = 'a0000000-0000-4000-8000-000000000002';
      final aca = _LoDeMisCajas()
        ..fuera = {
          'barra_anulaciones': [
            {'id': anulacion, 'caja_barra_id': 'c0000000-0000-4000-8000-000000000099', 'evento_id': _fiesta},
          ],
          'barra_stock_movimientos': [
            {'id': repuso, 'evento_id': _fiesta},
          ],
        };
      final nube = _NubeParaComprobar()..tiene.add(repuso);
      await comprobarLoEntregado(ComprobacionConLaNube(aca: aca, nube: nube));
      expect(aca.volvieron, ['barra_cajas', 'barra_ventas', 'barra_anulaciones'],
          reason: 'la anulación en la caja de otro no estaba; lo del repositor, sí');
    });

    test('la app lo prende: al arrancar y al volver internet', () {
      final app = File('lib/features/barra/central/comprobacion_con_la_nube_de_la_app.dart').readAsStringSync();
      expect(app, contains('comprobarLoEntregado(comprobacion)'));
      expect(app, contains('AppConnectivity.online'));
      final coordinador = File('lib/features/common/widgets/operational_sync_coordinator.dart').readAsStringSync();
      expect(coordinador, contains('ref.read(comprobacionConLaNubeProvider)'));
      final provider = File('lib/features/barra/central/central_barra_provider.dart').readAsStringSync();
      expect(provider, contains('alEntregar: ref.read(alEntregarALaCentralProvider)'));
      expect(provider, contains('seHaceCargo: subidor == null ? null : () => subidor.hacerseCargo(eventoId)'));
    });
  });
}

const _caja = 'c0000000-0000-4000-8000-000000000001';
const _venta = 'b0000000-0000-4000-8000-000000000001';

class _LoDeMisCajas implements LoDeMisCajas {
  final volvieron = <String>[];
  DateTime? pidioDesde;
  Map<String, List<Map<String, Object?>>> fuera = const {};

  /// Algo que pasa mientras se compara (otra entrega).
  Future<void> Function()? mientras;

  @override
  Future<Map<String, List<Map<String, Object?>>>> loQueHizoFueraDeSusCajas({required DateTime desde}) async => fuera;

  @override
  Future<Map<String, List<Map<String, Object?>>>> loDeMisCajas({required DateTime desde}) async {
    pidioDesde = desde;
    await mientras?.call();
    return {
        'barra_cajas': [
          {'id': _caja, 'evento_id': _fiesta, 'cerrada_at': '2026-12-12T05:00:00Z', 'efectivo_contado': 0},
        ],
        'barra_ventas': [
          {'id': _venta, 'caja_barra_id': _caja, 'evento_id': _fiesta},
        ],
      };
  }

  @override
  Future<bool> volverASubir(String tabla, Map<String, Object?> fila) async {
    volvieron.add(tabla);
    return true;
  }
}

class _NubeParaComprobar implements NubeParaComprobar {
  var falla = false;

  @override
  Future<Map<String, Map<String, Object?>>> cajas(Iterable<String> ids) async {
    if (falla) throw const SocketException('sin internet (prueba)');
    return {};
  }

  @override
  Future<Set<String>> idsDeLasCajas(String tabla, Iterable<String> cajas) async => {};

  final tiene = <String>{};

  @override
  Future<Set<String>> idsQueTiene(String tabla, Iterable<String> ids) async =>
      {for (final id in ids) if (tiene.contains(id)) id};
}

/// Una tablet con una versión más nueva: sus ventas traen una columna que el celu no tiene.
class _BarraMasNueva extends BarraEnMemoria {
  @override
  Future<Map<String, Object?>?> filaDeLaRed(String tabla, String id) async {
    final f = await super.filaDeLaRed(tabla, id);
    if (f == null || tabla != 'barra_ventas') return f;
    return {...f, 'columna_nueva': 'algo'};
  }
}
