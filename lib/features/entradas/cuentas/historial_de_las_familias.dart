import '../../../core/utils/ar_time.dart';
import '../../../models/contrato_alumno.dart';
import '../../../models/entradas_retiro.dart' show TramoTalonario;
import '../../barra/cuentas/pesos.dart';
import '../../common/utils/texto_busqueda.dart';
import '../../eventos/services/caja_de_entregas.dart' show ComoQuedoLaParte, EntregaDeLaCaja;
import '../../eventos/services/retiro_entradas.dart' show RetiroEntradas;
import '../datos/entradas_repositorio.dart';
import 'cierre_por_bloques.dart';
import 'lugares_de_la_familia.dart' show anulacionesPorVenta;
import 'numeros_de_entradas.dart';
import 'para_rendir.dart';

/// Qué fue cada cosa del historial de una familia (6.9.10).
enum ClaseDeMovimiento {
  sinCargo('Sin cargo'),
  bonificadas('Bonificada'),
  precioEntero('Precio entero'),
  deAfuera('De afuera'),
  paraRendir('Para rendir');

  final String etiqueta;
  const ClaseDeMovimiento(this.etiqueta);
}

/// Una cosa que pasó: una entrega sin cargo, una parte de una venta, o lo que
/// pasó con un bloque para rendir. **Solo se mira**: el historial no cambia
/// nada.
class MovimientoDeEntradas {
  final DateTime cuando;
  final ClaseDeMovimiento clase;

  /// "3 pulseras VIP", "5 generales · n° 227 al 231", "8 bonificadas · n° 13 al 20".
  final String que;

  /// "Entregó Romi · retiró Madre · LAPACHO, ROSA", "Venta N° 0012 · Carla".
  final String detalle;

  /// Lo cobrado de esta parte (una venta). Null: sin plata.
  final double? monto;

  /// "efectivo", "transferencia", "mixto". Solo con [monto].
  final String? medio;

  /// Por qué ya no cuenta (anulada, o se volvió a entregar); null si cuenta.
  final String? yaNoCuenta;

  const MovimientoDeEntradas({
    required this.cuando,
    required this.clase,
    required this.que,
    required this.detalle,
    this.monto,
    this.medio,
    this.yaNoCuenta,
  });

  bool get cuenta => yaNoCuenta == null;
}

/// La ficha de una familia (o de alguien de afuera) en el historial.
class FichaDeEntradas {
  /// El id del alumno, o `afuera:<nombre>` para quien no es una familia.
  final String clave;
  final String nombre;
  final String? division;
  final bool esDeAfuera;

  /// Lo sin cargo que sigue entregado, y lo que le toca.
  final int pulseras;
  final int pulserasLeTocan;
  final int generales;
  final int generalesLeTocan;

  /// Lo comprado que cuenta (sin las anuladas).
  final int bonificadas;
  final int precioEntero;
  final int anticipadas;

  /// Las entradas para rendir: cuántas se llevó, cuántas rindió y cuántas le
  /// quedan (sin los bloques anulados).
  final int seLlevo;
  final int rindio;
  final int leQuedan;

  /// Lo cobrado que cuenta. Las sumas las ve solo el jefe.
  final double efectivo;
  final double transferencia;

  /// Todo, del más viejo al más nuevo.
  final List<MovimientoDeEntradas> movimientos;

  const FichaDeEntradas({
    required this.clave,
    required this.nombre,
    this.division,
    this.esDeAfuera = false,
    this.pulseras = 0,
    this.pulserasLeTocan = 0,
    this.generales = 0,
    this.generalesLeTocan = 0,
    this.bonificadas = 0,
    this.precioEntero = 0,
    this.anticipadas = 0,
    this.seLlevo = 0,
    this.rindio = 0,
    this.leQuedan = 0,
    this.efectivo = 0,
    this.transferencia = 0,
    this.movimientos = const [],
  });

  double get total => deCentavos(centavos(efectivo) + centavos(transferencia));

  bool get sinNada => movimientos.isEmpty;

  /// La línea de la lista: "3 VIP · 5 generales · 8 bonificadas".
  String get lineaCorta {
    if (sinNada) return 'Todavía no retiró ni compró nada';
    final p = <String>[
      if (pulseras > 0 || generales > 0) '$pulseras VIP · $generales generales',
      if (bonificadas > 0) '$bonificadas ${bonificadas == 1 ? 'bonificada' : 'bonificadas'}',
      if (precioEntero > 0) '$precioEntero a precio entero',
      if (anticipadas > 0) '$anticipadas ${anticipadas == 1 ? 'anticipada' : 'anticipadas'}',
      if (seLlevo > 0) '$seLlevo para rendir · rindió $rindio',
    ];
    return p.isEmpty ? 'Nada que cuente (todo anulado)' : p.join(' · ');
  }
}

/// Los talonarios donde se busca un número.
enum TalonarioDelHistorial {
  generales('General'),
  bonificadas('Bonificada'),
  anticipadas('Anticipada');

  final String etiqueta;
  const TalonarioDelHistorial(this.etiqueta);
}

/// De quién es un número en un talonario ("¿de quién es el 230?").
class DuenoDeUnNumero {
  final TalonarioDelHistorial talonario;
  final int numero;

  /// La ficha, si hay alguien; null: libre.
  final String? clave;
  final String? quien;
  final String detalle;

  /// Lo tuvo y ya no (venta anulada, entrega anulada, devuelto): va apagado.
  final bool antes;

  const DuenoDeUnNumero({
    required this.talonario,
    required this.numero,
    required this.detalle,
    this.clave,
    this.quien,
    this.antes = false,
  });

  bool get libre => quien == null;
}

/// **El historial de las familias** en ENTRADAS y en VENDER (6.9.10, pedido del
/// usuario el 30-nov-2026): buscar una familia o un número y ver todo lo que
/// retiró y compró, con cuándo, quién y lo anulado. Puro: lo arma con lo que ya
/// se guarda (las entregas de la caja de entregas, las partes de cada venta de
/// `CierrePorBloques` y los bloques de `ParaRendir`), sin otra cuenta al lado.
class HistorialDeLasFamilias {
  /// Las familias por nombre, y después los de afuera.
  final List<FichaDeEntradas> fichas;
  final List<EntregaDeLaCaja> _entregas;
  final List<VentaEntradas> _ventas;
  final Map<String, AnulacionEntradas> _anuladas;
  final List<BloqueParaRendir> _bloques;
  final Map<String, String> _claveDeLaVenta;
  final Map<String, String> _claveDelBloque;

  /// Las ventas que son la plata de una rendición (para rendir).
  final Set<String> _rendiciones;

  HistorialDeLasFamilias._(
    this.fichas,
    this._entregas,
    this._ventas,
    this._anuladas,
    this._bloques,
    this._claveDeLaVenta,
    this._claveDelBloque,
    this._rendiciones,
  );

  FichaDeEntradas? ficha(String clave) {
    for (final f in fichas) {
      if (f.clave == clave) return f;
    }
    return null;
  }

  /// [entregas]: lo sin cargo de la fiesta (`CajaDeEntregas.todas`).
  /// [cajas]: para saber quién vendió si la venta no lo dice.
  static HistorialDeLasFamilias de({
    required Iterable<ContratoAlumno> alumnos,
    required Iterable<EntregaDeLaCaja> entregas,
    required Iterable<VentaEntradas> ventas,
    required Iterable<AnulacionEntradas> anulaciones,
    Iterable<CajaEntradas> cajas = const [],
    ParaRendir? paraRendir,
  }) {
    final porId = {for (final a in alumnos) a.id: a};
    final listaEntregas = entregas.toList();
    final listaVentas = ventas.toList();
    final anuladas = anulacionesPorVenta(anulaciones);
    final operadorDeLaCaja = {for (final c in cajas) c.id: c.operadorNombre ?? ''};
    final bloques = paraRendir?.bloques ?? const <BloqueParaRendir>[];

    final armando = <String, _Ficha>{};
    _Ficha deLaFamilia(ContratoAlumno a) => armando.putIfAbsent(a.id, () {
          final cuenta = RetiroEntradas.entradasDe(a);
          return _Ficha(
            clave: a.id,
            nombre: a.nombreAlumno.trim(),
            division: (a.cursoDivision ?? '').trim().isEmpty ? null : a.cursoDivision!.trim(),
            pulserasLeTocan: cuenta.vip,
            generalesLeTocan: cuenta.generales,
          );
        });
    _Ficha deAfuera(String nombre) {
      final limpio = nombre.trim().isEmpty ? 'SIN NOMBRE' : nombre.trim();
      final clave = 'afuera:${normalizarTextoBusqueda(limpio)}';
      return armando.putIfAbsent(clave, () => _Ficha(clave: clave, nombre: limpio, esDeAfuera: true));
    }

    for (final a in porId.values) {
      deLaFamilia(a);
    }

    // ── Lo sin cargo ──
    for (final e in listaEntregas) {
      final a = porId[e.alumnoId];
      final f = a != null ? deLaFamilia(a) : deAfuera(e.familia);
      final retiro = e.quienRetiro;
      final detalle = 'Entregó ${e.quien.trim().isEmpty ? 'sin nombre' : e.quien.trim()}'
          '${retiro.isEmpty ? '' : ' · retiró $retiro'}';
      if (e.pulseras > 0) {
        final quedo = e.lasPulseras ?? const ComoQuedoLaParte.vigente();
        if (quedo.vigente) f.pulseras += e.pulseras;
        f.movs.add(MovimientoDeEntradas(
          cuando: e.cuando,
          clase: ClaseDeMovimiento.sinCargo,
          que: '${e.pulseras} ${e.pulseras == 1 ? 'pulsera VIP' : 'pulseras VIP'}',
          detalle: detalle,
          yaNoCuenta: _porQueNoCuenta(quedo),
        ));
      }
      if (e.generales > 0) {
        final quedo = e.lasGenerales ?? const ComoQuedoLaParte.vigente();
        if (quedo.vigente) f.generales += e.generales;
        f.movs.add(MovimientoDeEntradas(
          // Las 8 juntas: las generales, un instante después de las pulseras.
          cuando: e.parte == null ? e.cuando.add(const Duration(microseconds: 1)) : e.cuando,
          clase: ClaseDeMovimiento.sinCargo,
          que: '${e.generales} ${e.generales == 1 ? 'general' : 'generales'}'
              '${e.tramos.isEmpty ? '' : ' · n° ${TramoTalonario.legible(e.tramos)}'}',
          detalle: detalle,
          yaNoCuenta: _porQueNoCuenta(quedo),
        ));
      }
    }

    // ── Para rendir: de quién es cada bloque y cada rendición ──
    final claveDelBloque = <String, String>{};
    final claveDeLaVenta = <String, String>{};
    final rendiciones = <String>{};
    for (final b in bloques) {
      final a = b.contratoAlumnoId == null ? null : porId[b.contratoAlumnoId];
      final f = a != null ? deLaFamilia(a) : deAfuera(b.persona);
      claveDelBloque[b.id] = f.clave;
      for (final m in b.movimientos) {
        final ventaId = m.movimiento.ventaId;
        if (m.movimiento.esVendio && ventaId != null) claveDeLaVenta[ventaId] = f.clave;
      }
      final dado = DateTime.tryParse(b.dadoAt)?.toUtc() ?? DateTime.utc(1970);
      if (!b.anulado) {
        f.seLlevo += b.cantidad;
        f.rindio += b.vendidas;
        f.leQuedan += b.sinRendir;
      }
      final quien = (b.dio.hechoPor ?? '').trim();
      f.movs.add(MovimientoDeEntradas(
        cuando: dado,
        clase: ClaseDeMovimiento.paraRendir,
        que: 'Se llevó ${b.cantidad} para vender'
            '${b.tramos.isEmpty ? '' : ' · n° ${TramoTalonario.legible(b.tramos)}'}',
        detalle: [
          if (quien.isNotEmpty) 'Se las dio $quien',
          if (b.tienePrecio) 'a ${pesos(b.precioDeCadaUna)} cada una',
          if (!b.anulado) 'le quedan ${b.sinRendir}',
        ].join(' · '),
        yaNoCuenta: b.anulado ? _anulacion(b.anulacion!.hechoPor, b.anulacion!.createdAt, b.anulacion!.motivo) : null,
      ));
      for (final m in b.movimientos) {
        final mov = m.movimiento;
        if (mov.esVendio) continue; // la rendición es una venta: va abajo
        final cuando = DateTime.tryParse(mov.createdAt)?.toUtc() ?? dado;
        final numeros = m.tramos.isEmpty ? '' : ' · n° ${TramoTalonario.legible(m.tramos)}';
        f.movs.add(MovimientoDeEntradas(
          cuando: cuando,
          clase: ClaseDeMovimiento.paraRendir,
          que: mov.esDevolvio
              ? 'Devolvió ${m.cantidad}$numeros'
              : 'No volvieron ${m.cantidad}$numeros',
          detalle: [
            if ((mov.hechoPor ?? '').trim().isNotEmpty) 'Anotó ${mov.hechoPor!.trim()}',
            if ((mov.motivo ?? '').trim().isNotEmpty) '"${mov.motivo!.trim()}"',
          ].join(' · '),
          yaNoCuenta: m.cuenta || m.anulacion == null
              ? null
              : _anulacion(m.anulacion!.hechoPor, m.anulacion!.createdAt, m.anulacion!.motivo),
        ));
      }
    }

    // ── Lo vendido: cada parte de cada venta, en su clase ──
    for (final v in listaVentas) {
      final a = v.contratoAlumnoId == null ? null : porId[v.contratoAlumnoId];
      final deOtro = claveDeLaVenta[v.id];
      final f = a != null
          ? deLaFamilia(a)
          : (deOtro != null ? armando[deOtro]! : deAfuera(v.compradorNombre));
      claveDeLaVenta[v.id] = f.clave;
      final anulacion = anuladas[v.id];
      final cuando = DateTime.tryParse(v.createdAt)?.toUtc() ?? DateTime.utc(1970);
      final vendio = (v.hechoPor ?? '').trim().isNotEmpty
          ? v.hechoPor!.trim()
          : (operadorDeLaCaja[v.cajaEntradasId] ?? '').trim();
      final esRendicion = deOtro != null &&
          v.renglones.any((r) => r.nombre.endsWith(MovimientoParaRendir.sufijoDelRenglon));
      if (esRendicion) rendiciones.add(v.id);
      for (final l in CierrePorBloques.lineasDeLaVenta(v)) {
        final clase = esRendicion
            ? ClaseDeMovimiento.paraRendir
            : switch (l.bloque) {
                BloqueDeEntradas.bonificadas => ClaseDeMovimiento.bonificadas,
                BloqueDeEntradas.precioEntero => ClaseDeMovimiento.precioEntero,
                BloqueDeEntradas.deAfuera => ClaseDeMovimiento.deAfuera,
                BloqueDeEntradas.otras =>
                  a != null ? ClaseDeMovimiento.precioEntero : ClaseDeMovimiento.deAfuera,
              };
        final n = l.cantidad;
        final numeros = l.numeros.isEmpty ? '' : ' · n° ${TramoTalonario.legible(l.numeros)}';
        final que = switch (clase) {
          ClaseDeMovimiento.paraRendir => 'Rindió $n$numeros',
          ClaseDeMovimiento.bonificadas => '$n ${n == 1 ? 'bonificada' : 'bonificadas'}$numeros',
          ClaseDeMovimiento.precioEntero => '$n a precio entero$numeros',
          _ => '$n ${n == 1 ? 'anticipada' : 'anticipadas'}$numeros',
        };
        if (anulacion == null) {
          switch (clase) {
            case ClaseDeMovimiento.bonificadas:
              f.bonificadas += n;
            case ClaseDeMovimiento.precioEntero:
              f.precioEntero += n;
            case ClaseDeMovimiento.deAfuera:
              f.anticipadas += n;
            case ClaseDeMovimiento.paraRendir:
            case ClaseDeMovimiento.sinCargo:
              break;
          }
          f.efectivo += centavos(l.efectivo);
          f.transferencia += centavos(l.transferencia);
        }
        f.movs.add(MovimientoDeEntradas(
          cuando: cuando,
          clase: clase,
          que: que,
          detalle: 'Venta ${_numeroDeVenta(v)}${vendio.isEmpty ? '' : ' · vendió $vendio'}',
          monto: l.total,
          medio: switch (v.medio) {
            MedioBarra.efectivo => 'efectivo',
            MedioBarra.transferencia => 'transferencia',
            _ => 'mixto',
          },
          yaNoCuenta: anulacion == null
              ? null
              : '${_anulacion(anulacion.hechoPor, anulacion.createdAt, anulacion.motivo)}'
                  '${esRendicion ? '. Vuelven a quedar a cargo de quien las llevó' : (anulacion.devueltas ? '. Devolvieron las entradas: esos números quedan libres' : '. No devolvieron las entradas: esos números quedan anulados')}',
        ));
      }
    }

    final lista = [for (final f in armando.values) f.armar()]
      ..sort((x, y) {
        if (x.esDeAfuera != y.esDeAfuera) return x.esDeAfuera ? 1 : -1;
        return normalizarTextoBusqueda(x.nombre).compareTo(normalizarTextoBusqueda(y.nombre));
      });
    return HistorialDeLasFamilias._(
      List.unmodifiable(lista),
      listaEntregas,
      listaVentas,
      anuladas,
      bloques,
      claveDeLaVenta,
      claveDelBloque,
      rendiciones,
    );
  }

  /// Las fichas cuyo nombre (o el de quien retiró algo) tiene [texto]. Vacío:
  /// todas.
  List<FichaDeEntradas> buscar(String texto) {
    final q = normalizarTextoBusqueda(texto);
    if (q.isEmpty) return fichas;
    final porRetiro = <String>{
      for (final e in _entregas)
        if (normalizarTextoBusqueda(e.retiroNombre).contains(q)) e.alumnoId,
    };
    return [
      for (final f in fichas)
        if (normalizarTextoBusqueda(f.nombre).contains(q) || porRetiro.contains(f.clave)) f,
    ];
  }

  /// De quién es [n] en cada talonario: las generales (lo sin cargo), las
  /// bonificadas y las anticipadas (lo de afuera, lo de precio entero y lo para
  /// rendir). Primero quien lo tiene hoy, después quien lo tuvo; si nadie, una
  /// línea "libre" por talonario.
  List<DuenoDeUnNumero> delNumero(int n) {
    bool tiene(List<TramoTalonario> t) => t.any((x) => x.desde <= n && n <= x.hasta);
    final out = <DuenoDeUnNumero>[];
    final nombreDe = {for (final f in fichas) f.clave: f.nombre};

    void agregar(TalonarioDelHistorial t, List<DuenoDeUnNumero> deEste) {
      deEste.sort((a, b) => (a.antes ? 1 : 0).compareTo(b.antes ? 1 : 0));
      out.addAll(deEste.isEmpty
          ? [DuenoDeUnNumero(talonario: t, numero: n, detalle: 'Nadie todavía')]
          : deEste);
    }

    // Las generales: lo entregado sin cargo.
    agregar(TalonarioDelHistorial.generales, [
      for (final e in _entregas)
        if (e.generales > 0 && tiene(e.tramos))
          DuenoDeUnNumero(
            talonario: TalonarioDelHistorial.generales,
            numero: n,
            clave: e.alumnoId,
            quien: nombreDe[e.alumnoId] ?? e.familia,
            detalle: 'Entregada el ${_cuando(e.cuando)} por ${e.quien}'
                '${e.generalesVigentes ? '' : ' · ${_porQueNoCuenta(e.lasGenerales ?? const ComoQuedoLaParte.vigente()) ?? 'ya no cuenta'}'}',
            antes: !e.generalesVigentes,
          ),
    ]);

    // Lo vendido, por su talonario (`NumerosDeEntradas.deLaVenta`).
    List<DuenoDeUnNumero> vendidos(TalonarioDelHistorial t, TalonarioDeEntradas talonario) => [
          for (final v in _ventas)
            if (tiene(NumerosDeEntradas.deLaVenta(v, talonario)))
              DuenoDeUnNumero(
                talonario: t,
                numero: n,
                clave: _claveDeLaVenta[v.id],
                quien: nombreDe[_claveDeLaVenta[v.id]] ?? v.compradorNombre,
                detalle: 'Venta ${_numeroDeVenta(v)} · ${_cuando(DateTime.tryParse(v.createdAt)?.toUtc() ?? DateTime.utc(1970))}'
                    '${_anuladas[v.id] == null ? '' : _rendiciones.contains(v.id) ? ' · anulada: vuelve a quedar a cargo de quien la llevó' : (_anuladas[v.id]!.devueltas ? ' · anulada: el número quedó libre' : ' · anulada: el número quedó anulado')}',
                antes: _anuladas[v.id] != null,
              ),
        ];
    agregar(TalonarioDelHistorial.bonificadas,
        vendidos(TalonarioDelHistorial.bonificadas, TalonarioDeEntradas.bonificada));
    agregar(TalonarioDelHistorial.anticipadas, [
      ...vendidos(TalonarioDelHistorial.anticipadas, TalonarioDeEntradas.anticipadas),
      for (final b in _bloques)
        if (tiene(b.tramos))
          DuenoDeUnNumero(
            talonario: TalonarioDelHistorial.anticipadas,
            numero: n,
            clave: _claveDelBloque[b.id],
            quien: nombreDe[_claveDelBloque[b.id]] ?? b.persona,
            detalle: b.anulado
                ? 'Se la había llevado para vender: el bloque se anuló'
                : tiene(b.numerosDevueltos)
                    ? 'Se la llevó para vender y la devolvió: quedó libre'
                    : tiene(b.numerosNoVolvieron)
                        ? 'Se la llevó para vender y no volvió: quedó anulada'
                        : 'Se la llevó para vender el '
                            '${_cuando(DateTime.tryParse(b.dadoAt)?.toUtc() ?? DateTime.utc(1970))} '
                            '(de ${b.cantidad}, rindió ${b.vendidas})',
            antes: b.anulado || tiene(b.numerosDevueltos),
          ),
    ]);
    return out;
  }

  static String _numeroDeVenta(VentaEntradas v) => 'N° ${v.numero.toString().padLeft(4, '0')}';

  static String _cuando(DateTime t) =>
      '${ArTime.formatFechaCorta(t).substring(0, 5)} ${ArTime.formatHora(t)}';

  static String _anulacion(String? por, String cuando, String? motivo) {
    final t = DateTime.tryParse(cuando)?.toUtc();
    final quien = (por ?? '').trim();
    final m = (motivo ?? '').trim();
    return 'Anulada${quien.isEmpty ? '' : ' por $quien'}'
        '${t == null ? '' : ' el ${_cuando(t)}'}'
        '${m.isEmpty ? '' : ': "$m"'}';
  }

  static String? _porQueNoCuenta(ComoQuedoLaParte q) {
    if (q.anulada) {
      return _anulacion(q.anuladaPor, q.anuladaAt!.toIso8601String(), q.motivoAnulacion);
    }
    if (q.reemplazada) {
      return 'No cuenta: se volvió a entregar el ${_cuando(q.reemplazadaAt!)}';
    }
    return null;
  }

  /// El día de Argentina de [t], con su nombre: "Viernes 27/11".
  static String diaDe(DateTime t) {
    final ar = ArTime.toAr(t);
    const dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    return '${dias[ar.weekday - 1]} ${ar.day.toString().padLeft(2, '0')}/${ar.month.toString().padLeft(2, '0')}';
  }

  /// La hora de Argentina de [t]: "10:15".
  static String horaDe(DateTime t) {
    final ar = ArTime.toAr(t);
    return '${ar.hour.toString().padLeft(2, '0')}:${ar.minute.toString().padLeft(2, '0')}';
  }
}

/// Una ficha mientras se arma.
class _Ficha {
  final String clave;
  final String nombre;
  final String? division;
  final bool esDeAfuera;
  final int pulserasLeTocan;
  final int generalesLeTocan;
  int pulseras = 0, generales = 0, bonificadas = 0, precioEntero = 0, anticipadas = 0;
  int seLlevo = 0, rindio = 0, leQuedan = 0;
  /// En centavos enteros, como toda la plata de la venta.
  int efectivo = 0, transferencia = 0;
  final movs = <MovimientoDeEntradas>[];

  _Ficha({
    required this.clave,
    required this.nombre,
    this.division,
    this.esDeAfuera = false,
    this.pulserasLeTocan = 0,
    this.generalesLeTocan = 0,
  });

  FichaDeEntradas armar() => FichaDeEntradas(
        clave: clave,
        nombre: nombre,
        division: division,
        esDeAfuera: esDeAfuera,
        pulseras: pulseras,
        pulserasLeTocan: pulserasLeTocan,
        generales: generales,
        generalesLeTocan: generalesLeTocan,
        bonificadas: bonificadas,
        precioEntero: precioEntero,
        anticipadas: anticipadas,
        seLlevo: seLlevo,
        rindio: rindio,
        leQuedan: leQuedan,
        efectivo: deCentavos(efectivo),
        transferencia: deCentavos(transferencia),
        movimientos: List.unmodifiable([...movs]..sort((a, b) => a.cuando.compareTo(b.cuando))),
      );
}

/// Para quien lee un número escrito: "230", " 0230 ". Null si no es un número.
int? numeroBuscado(String texto) {
  final t = texto.trim();
  if (t.isEmpty || !RegExp(r'^\d{1,6}$').hasMatch(t)) return null;
  return int.parse(t);
}
