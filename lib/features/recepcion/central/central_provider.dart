import '../repositories/como_lo_nombran_repository.dart';
import '../../../models/como_lo_nombran.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/pc_despierta.dart';
import '../../barra/central/buscar_central.dart' show BuscaCentral;
import '../../barra/central/central_barra_provider.dart' show vigiaDeLaRedProvider;
import '../../barra/central/vigia_de_la_red.dart';
import '../../tele/busqueda_de_la_tele.dart';
import '../../tele/tele_segunda_provider.dart' show destinosDeLaBusquedaProvider;
import '../../tele/toma_la_lista.dart';
import '../../tele/giro_de_la_tele.dart';
import '../../tele/modo_tele.dart';
import '../../tele/red_de_la_tele.dart';
import '../../../models/evento.dart';
import '../../../models/invitado.dart';
import '../../../models/silla_puerta.dart';
import '../../../models/totem_config.dart';
import '../../totem/providers/tiempos_a_mano_provider.dart';
import '../../totem/services/tiempos_a_mano.dart';
import '../chat/chat_del_puesto.dart';
import '../chat/mensaje_de_puesto.dart';
import '../providers/acciones_puerta_provider.dart' show quienOperaEnEstaPc;
import '../providers/recepcion_provider.dart';
import '../providers/salon_de_la_puerta_provider.dart';
import '../services/plano_de_la_puerta.dart';
import '../repositories/invitados_repository.dart';
import '../repositories/sillas_puerta_repository.dart';
import '../services/puerta_del_evento.dart';
import 'central_puerta.dart';
import 'ocupacion_de_las_teles.dart';
import 'pedidos_de_la_puerta.dart';
import 'codigo_central.dart';
import 'direcciones_red.dart';

/// La central marca con la base de esta PC, por el mismo repositorio que
/// Recepción.
class PuertaDeEstaPcConBase implements PuertaDeEstaPc {
  PuertaDeEstaPcConBase(
    this._invitados,
    this._sillas, {
    required Future<void> Function(String eventoId, TiemposAMano t, int? tele)
        ponerTiempos,
    ComoLoNombranRepository? nombres,
  })  : _ponerTiempos = ponerTiempos,
        _nombres = nombres ?? ComoLoNombranRepository();
  final InvitadosRepository _invitados;
  final SillasPuertaRepository _sillas;
  final ComoLoNombranRepository _nombres;

  @override
  Future<ComoLoNombran?> nombresDe(String contratoId) => _nombres.deAlumno(contratoId);

  @override
  Future<void> guardarNombres(ComoLoNombran fila) => _nombres.guardar(fila);
  final Future<void> Function(String eventoId, TiemposAMano t, int? tele)
      _ponerTiempos;

  @override
  Future<Invitado?> fila(String id) => _invitados.getLocal(id);

  /// Por `ingresarDesdeLaPuerta`, que crea la fila si falta (un masivo antes del
  /// sorteo) y si no la marca como siempre.
  @override
  Future<void> ingresar(
    String eventoId,
    PersonaPuerta persona, {
    required bool saludar,
  }) =>
      _invitados.ingresarDesdeLaPuerta(
        eventoId: eventoId,
        id: persona.id,
        nombre: persona.nombre,
        mesa: persona.mesa,
        saludar: saludar,
      );

  @override
  Future<void> deshacer(String id) => _invitados.deshacerIngreso(id);

  @override
  Future<List<SillaPuerta>> sillasDelEvento(String eventoId) =>
      _sillas.delEvento(eventoId);

  @override
  Future<void> sumarSilla({
    required String eventoId,
    required String contratoId,
    required int mesa,
    required String vale,
    required String anotadoPor,
    String? nota,
  }) =>
      _sillas.anotar(
        eventoId: eventoId,
        contratoAlumnoId: contratoId,
        mesa: mesa,
        vale: vale,
        anotadoPor: anotadoPor,
        nota: nota,
      );

  @override
  Future<void> quitarSilla(
    String sillaId, {
    required String por,
    required String motivo,
  }) =>
      _sillas.quitar(sillaId, por: por, motivo: motivo);

  @override
  Future<void> ponerTiempos(
    String eventoId,
    TiemposAMano tiempos, {
    int? tele,
  }) =>
      _ponerTiempos(eventoId, tiempos, tele);
}

/// Por dónde escucha la central: todas las conexiones de la PC. Las pruebas
/// la ponen solo en esta PC, así Windows no pregunta por el cortafuegos.
final escuchaCentralProvider =
    Provider<InternetAddress>((ref) => InternetAddress.anyIPv4);

/// En qué puerto prueba primero. Las pruebas ponen 0: el que esté libre.
final puertoCentralProvider = Provider<int>((ref) => kPuertoCentral);

/// Las direcciones de esta PC que sirven para los celulares.
final direccionesDeEstaPcProvider =
    Provider<Future<List<String>> Function()>((ref) => direccionesDeEstaPc);

/// El código del evento, guardado en esta PC (`CodigoCentral`).
/// Cuánto mira la Tele 1, al arrancar, si otra tele ya tomó la lista de su escuela
/// (29-nov-2026). Las pruebas la reemplazan (cero: no mira).
final esperaParaVerLaOtraTele1Provider = Provider<Duration>((ref) => const Duration(seconds: 6));

/// **Cómo busca una tele a otra por el wifi** (29-nov-2026): la Tele 1 que arranca, a la que
/// tomó su lista; la que la tomó, a la Tele 1 viva. La misma pregunta que hace la Tele 2. Las
/// pruebas la reemplazan.
final buscaLaOtraTele1Provider = Provider<BuscaCentral Function(String eventoId)>(
  (ref) => (eventoId) => BuscaCentral(
    eventoId: eventoId,
    puerto: kPuertoBusquedaTele,
    destinos: ref.read(destinosDeLaBusquedaProvider),
  ),
);

final codigoCentralProvider =
    Provider<Future<String> Function(String eventoId)>(
  (ref) => CodigoCentral.delEvento,
);

/// El código del evento si la central se usó esta noche, sin sacar uno nuevo.
final codigoVigenteCentralProvider =
    Provider<Future<String?> Function(String eventoId)>(
  (ref) => CodigoCentral.vigente,
);

final cambiarCodigoCentralProvider =
    Provider<Future<String> Function(String eventoId, String anterior)>(
  (ref) => (eventoId, anterior) =>
      CodigoCentral.cambiar(eventoId, anterior: anterior),
);

/// **El código del locutor** (28-nov-2026): otro que el de los celulares, guardado con la
/// misma regla (`CodigoCentral`, las mismas horas) bajo `locutor_<clave>`. Nunca igual al
/// de los celulares ([noIgualA]): su QR no abre la puerta. Null si no se pudo sacar (la
/// central anda igual, sin locutor).
final codigoLocutorProvider = Provider<Future<String?> Function(String clave, String noIgualA)>(
  (ref) => (clave, noIgualA) async {
    try {
      var c = await CodigoCentral.delEvento('locutor_$clave');
      if (c == noIgualA) c = await CodigoCentral.cambiar('locutor_$clave', anterior: c);
      return c == noIgualA ? null : c;
    } catch (_) {
      return null;
    }
  },
);

/// **Los códigos que ya tenían los celulares, para la central nueva del mismo equipo**
/// (5-dic-2026, la Técnica): al pasar de "Sumar un celular" de Recepción al TÓTEM (o al revés),
/// la central nueva los guarda bajo su clave y sigue con ellos. El del locutor, solo si hay.
final guardarCodigosCentralProvider =
    Provider<Future<void> Function(String clave, String codigo, String? codigoLocutor)>(
  (ref) => (clave, codigo, codigoLocutor) async {
    await CodigoCentral.poner(clave, codigo);
    if (codigoLocutor != null && codigoLocutor != codigo) {
      await CodigoCentral.poner('locutor_$clave', codigoLocutor);
    }
  },
);

/// Otro código del locutor (el conectado queda afuera).
final cambiarCodigoLocutorProvider = Provider<Future<String?> Function(String clave, String anterior, String noIgualA)>(
  (ref) => (clave, anterior, noIgualA) async {
    try {
      var c = await CodigoCentral.cambiar('locutor_$clave', anterior: anterior);
      if (c == noIgualA) c = await CodigoCentral.cambiar('locutor_$clave', anterior: c);
      return c == noIgualA ? null : c;
    } catch (_) {
      return null;
    }
  },
);

/// La carpeta con la página del celular: `puesto` al lado del programa. La
/// deja el instalador. En una tele o una tablet (24-nov-2026) viene adentro del
/// APK y la tele la copia a su carpeta al abrir (`PaginaDelCelularEnAndroid`).
final paginaDelCelularProvider = Provider<Directory?>((ref) {
  try {
    if (Platform.isAndroid) return PaginaDelCelularEnAndroid.carpeta;
    final carpeta = Directory(
      '${File(Platform.resolvedExecutable).parent.path}'
      '${Platform.pathSeparator}puesto',
    );
    return carpeta.existsSync() ? carpeta : null;
  } catch (_) {
    return null;
  }
});

/// Cómo está la central de la puerta en esta PC.
class EstadoCentral {
  final String? eventoId;
  final String? codigo;
  final int? puerto;

  /// De la más probable a la menos ([direccionesParaCelulares]).
  final List<String> direcciones;
  final List<PuestoConectado> puestos;

  /// Lo que salió mal al prenderla, en palabras.
  final String? error;

  /// La central es la Tele 1 (24-nov-2026).
  final bool esTele;

  /// La Tele 2: si está conectada.
  final List<TeleConectada> teles;

  /// Las escuelas que atiende la tele (25-nov-2026), la de la Tele 1 primero.
  final List<String> atiende;

  /// Lo último que se cambió desde un celular ("Caro pasó la Tele 1 a ESCUELA
  /// B"), para el cartel de la tele, y su número (cada aviso, uno nuevo).
  final String? aviso;
  final int avisos;

  /// El código del locutor (28-nov-2026) y cuántos locutores están conectados.
  final String? codigoLocutor;
  final int locutores;

  /// Quién ocupa cada tele (2-dic-2026): las libres no están.
  final Map<int, TeleOcupada> ocupadas;

  const EstadoCentral({
    this.eventoId,
    this.codigo,
    this.codigoLocutor,
    this.locutores = 0,
    this.puerto,
    this.direcciones = const [],
    this.puestos = const [],
    this.error,
    this.esTele = false,
    this.teles = const [],
    this.atiende = const [],
    this.aviso,
    this.avisos = 0,
    this.ocupadas = const {},
  });

  /// Quién ocupa la tele [n] (2-dic-2026): uno solo, el último que escaneó su QR.
  List<String> manejan(int n) => [?ocupadas[n]?.nombre];

  bool get prendida => puerto != null;

  /// "192.168.0.10:8787", lo que se escribe en el navegador del celular. Null
  /// si la PC no está conectada a ningún router.
  String? get direccion => !prendida || direcciones.isEmpty
      ? null
      : '${direcciones.first}:$puerto';

  /// Lo que va en el QR: la dirección con el código adentro.
  String? get enlace {
    final d = direccion;
    return d == null ? null : 'http://$d/?c=$codigo';
  }

  int get conectados => puestos.where((p) => p.conectado).length;

  /// El QR del locutor: la misma página, solo para mirar la lista.
  String? get enlaceLocutor {
    final d = direccion;
    return d == null || codigoLocutor == null ? null : 'http://$d/?locutor=$codigoLocutor';
  }

  EstadoCentral _con({
    String? eventoId,
    String? codigo,
    String? codigoLocutor,
    int? locutores,
    List<String>? direcciones,
    List<PuestoConectado>? puestos,
    List<TeleConectada>? teles,
    List<String>? atiende,
    String? aviso,
    Map<int, TeleOcupada>? ocupadas,
  }) =>
      EstadoCentral(
        eventoId: eventoId ?? this.eventoId,
        codigo: codigo ?? this.codigo,
        codigoLocutor: codigoLocutor ?? this.codigoLocutor,
        locutores: locutores ?? this.locutores,
        puerto: puerto,
        direcciones: direcciones ?? this.direcciones,
        puestos: puestos ?? this.puestos,
        error: error,
        esTele: esTele,
        teles: teles ?? this.teles,
        atiende: atiende ?? this.atiende,
        aviso: aviso ?? this.aviso,
        avisos: aviso == null ? avisos : avisos + 1,
        ocupadas: ocupadas ?? this.ocupadas,
      );
}

/// La central de la puerta de esta PC (`CentralPuerta`).
///
/// Se prende con "Sumar un celular" en Recepción ([prender]) y queda prendida
/// mientras el programa esté abierto: salir de Recepción no deja a los
/// celulares sin lista. En la notebook atiende un evento por vez; prenderla
/// para otro apaga la del anterior. **En la tele (25-nov-2026) atiende las
/// escuelas de las dos teles a la vez**, y cambiar la escuela de la Tele 1 no
/// la reinicia: los celulares siguen conectados, con el mismo código.
class CentralDeLaPuerta extends Notifier<EstadoCentral> {
  CentralPuerta? _central;

  /// Lo que se escucha de cada escuela que atiende: su lista, su nombre, sus
  /// segundos, su salón y (en la tele) sus filas.
  final _deCadaEscuela = <String, List<ProviderSubscription<Object?>>>{};
  ProviderSubscription<AsyncValue<List<Evento>>>? _eventos;

  /// El chat de la puerta de esta PC (6.5.0): existe con la central prendida.
  ChatDelPuesto? _chat;
  ChatDelPuesto? get chat => _chat;
  StreamSubscription<List<PuestoConectado>>? _puestos;
  StreamSubscription<int>? _locutores;

  /// La fila de los pedidos de cada evento: la de la central si está
  /// prendida, y la misma para lo que se pide desde esta PC aunque esté
  /// apagada.
  final _resolvedores = <String, ResolvedorDePedidos>{};

  ResolvedorDePedidos _resolvedorDe(String eventoId) =>
      _resolvedores[eventoId] ??= ResolvedorDePedidos(eventoId: eventoId, pc: _pc());

  PuertaDeEstaPc _pc() => PuertaDeEstaPcConBase(
        ref.read(invitadosRepositoryProvider),
        ref.read(sillasPuertaRepositoryProvider),
        nombres: ref.read(comoLoNombranRepositoryProvider),
        // Cada recepcionista controla su tele (24-nov-2026): los segundos de
        // la Tele 2 van a la Tele 2; los de la Tele 1 (o de la notebook), acá.
        // "Las dos": a las dos.
        ponerTiempos: (id, t, tele) async {
          final central = _central;
          if (central != null && central.esTele && tele != null && tele != 1) {
            if (tele == kLasDosTeles) {
              for (final otra in central.teles) {
                central.ponerTiemposDeTele(otra.numero, t);
              }
            } else {
              central.ponerTiemposDeTele(tele, t);
              return;
            }
          }
          await ref.read(tiemposAManoProvider(id).notifier).poner(t);
        },
      );

  /// Cómo se saluda a [personaId] en las teles, si entró por la central esta
  /// noche (la tele es el tótem, 24-nov-2026).
  BienvenidaDeLaNoche? bienvenidaDe(String eventoId, String personaId) =>
      _resolvedores[eventoId]?.marcas.bienvenida(personaId);

  /// Lo que se pide desde esta PC (sumar o quitar una silla): por la misma
  /// fila que los celulares, con la central prendida o no. [puerta] es la
  /// lista que ve Recepción.
  ///
  /// Devuelve la respuesta, como la recibe un celular.
  Future<Map<String, Object?>> resolverDeEstaPc(
    String eventoId,
    PedidoPuerta pedido, {
    required String puesto,
    required PuertaDelEvento puerta,
  }) =>
      _resolvedorDe(eventoId).resolver(pedido, puesto, conLista: puerta);

  /// Con la central prendida, la notebook no se duerme: los celulares dependen
  /// de ella aunque nadie la toque en toda la noche ([PcDespierta]).
  PcDespierta? _despierta;

  @override
  EstadoCentral build() {
    // Se arma acá: al cerrarse, Riverpod no deja leer otros providers.
    _despierta = PcDespierta(avisar: ref.read(avisarUsoAlSistemaProvider));
    ref.onDispose(() {
      _vuelta++;
      unawaited(_soltar());
    });
    return const EstadoCentral();
  }

  StreamSubscription<List<TeleConectada>>? _teles;

  /// Para que la Tele 2 la encuentre por el wifi ([RespondeLaTele1]).
  RespondeLaTele1? _responde;

  /// Si la Tele 1 cambia de wifi, lo que contesta la búsqueda se vuelve a abrir
  /// (26-nov-2026, como la notebook de la barra).
  VigiaDeLaRed? _vigia;
  StreamSubscription<void>? _cambiosDeRed;

  /// La tele que tomó la lista mira por el wifi si la Tele 1 de verdad está viva (29-nov-2026).
  BuscaCentral? _vigiaDeLaTele1;

  /// En la tele, la noche del código ([CodigoCentral.claveDeLaNoche]).
  String? _noche;

  /// Cuántas veces se prendió o se apagó: un [prender] que esperaba y ya no es
  /// el último no deja nada abierto.
  var _vuelta = 0;

  /// Lo de la escuela [eventoId] que va a la central: desde el contenedor y no
  /// con `ref.listen` (Riverpod pausa lo que escucha un provider cuando nadie
  /// lo mira, y la central tiene que seguir mandando la lista aunque Recepción
  /// esté cerrada).
  void _escucharEscuela(CentralPuerta central, String eventoId) {
    if (!identical(_central, central) || _deCadaEscuela.containsKey(eventoId)) return;
    final de = central.esTele ? eventoId : null;
    _deCadaEscuela[eventoId] = [
      ref.container.listen<AsyncValue<PuertaDelEvento>>(
        puertaDelEventoProvider(eventoId),
        (_, lista) {
          final puerta = lista.value;
          if (puerta != null) central.ponerPuerta(puerta, de: de);
        },
        fireImmediately: true,
      ),
      // Los segundos de la llegada de esa noche: el celular los muestra y los
      // puede cambiar.
      ref.container.listen<TotemConfig>(
        totemConfigDeLaNocheProvider(eventoId),
        (_, cfg) => central.ponerTiempos(TiemposAMano.de(cfg), de: de),
        fireImmediately: true,
      ),
      // El salón, para VER EN EL PLANO del celular (6.5.0): sin la foto ni el
      // fondo, que están en internet.
      ref.container.listen<SalonParaLaPuerta?>(
        salonDeLaPuertaProvider(eventoId),
        (_, salon) => central.ponerSalon(
          salon?.armado.toJson(),
          salon == null ? null : SalonParaLaPuerta.cfgParaElCelular(salon.cfg),
          de: de,
        ),
        fireImmediately: true,
      ),
      // La Tele 2 copia la lista de esta: fila por fila, con cómo se saluda.
      if (central.esTele)
        ref.container.listen<AsyncValue<List<Invitado>>>(
          invitadosStreamProvider(eventoId),
          (_, filas) {
            final f = filas.value;
            if (f != null) central.ponerFilas(f, de: de);
          },
          fireImmediately: true,
        ),
      // Y cómo lo nombran (28-nov-2026): sin esto la Tele 2 saludaba con el
      // nombre cargado, no con el que eligió la familia.
      if (central.esTele)
        ref.container.listen<AsyncValue<Map<String, ComoLoNombran>>>(
          comoLoNombranDelEventoProvider(eventoId),
          (_, nombres) {
            final n = nombres.value;
            if (n != null) central.ponerNombres(n, de: de);
          },
          fireImmediately: true,
        ),
    ];
    _ponerTitulos(central, ref.read(eventosActivosProvider).value);
  }

  /// El nombre de cada escuela y, en la tele, las que se pueden elegir desde
  /// el celular (las que vienen, como LA FIESTA de la tele).
  void _ponerTitulos(CentralPuerta central, List<Evento>? eventos) {
    if (eventos == null) return;
    for (final id in _deCadaEscuela.keys) {
      final e = eventos.where((e) => e.id == id).firstOrNull;
      central.ponerTitulo(e == null ? null : etiquetaEventoRecepcion(e), de: central.esTele ? id : null);
    }
    if (central.esTele) {
      central.ponerEscuelasParaElegir([
        for (final e in FiestaDeLaTele.de(eventos, ref.read(relojDeLaCentralProvider)()).todas)
          EscuelaParaElegir(e.id, etiquetaEventoRecepcion(e)),
      ]);
    }
  }

  /// La central de [eventoId]. Si ya estaba prendida para ese evento, solo
  /// vuelve a mirar las direcciones (la PC pudo haberse conectado al router
  /// recién).
  ///
  /// [comoTele]: la prende la Tele 1 (24-nov-2026). Los celulares eligen "Tu
  /// tele", la Tele 2 la encuentra por el wifi y se copia la lista. **Si ya
  /// está prendida como tele, cambiar de escuela no la reinicia** (25-nov-2026):
  /// la Tele 1 pasa a la otra escuela y sus celulares también, con el mismo
  /// código.
  Future<void> prender(String eventoId, {bool comoTele = false}) async {
    final prendida = _central;
    // En la tele, la noche que empieza a las 12 sale con otro código: la
    // central se vuelve a prender (revisión del 26-nov).
    final noche = comoTele ? CodigoCentral.claveDeLaNoche(ref.read(relojDeLaCentralProvider)()) : null;
    // **La de la tele no se baja a la de Recepción** (5-dic-2026): "Sumar un celular" en el
    // mismo equipo muestra su QR y no reinicia nada; la Tele 2 y los celulares siguen. Otra
    // escuela que la tele tiene: la Tele 1 pasa a esa, con sus celulares (como LA FIESTA).
    if (prendida != null && prendida.esTele && !comoTele) {
      if (prendida.eventoId != eventoId && prendida.conoce(eventoId)) {
        prendida.cambiarEscuelaDeTele(1, eventoId);
      }
      final direcciones = await ref.read(direccionesDeEstaPcProvider)();
      if (identical(_central, prendida)) state = state._con(direcciones: direcciones);
      return;
    }
    // **La de Recepción pasa a ser la de la tele, en el lugar** (5-dic-2026, lo que pasó en
    // la Técnica): el mismo servidor, las mismas conexiones y el mismo código. Antes se
    // cerraba y se abría otra con otro código, y a las chicas les quedaba "El código no es
    // el de la PC". Solo el cambio de noche (al mediodía) vuelve a prender, con otro código.
    if (prendida != null && !prendida.esTele && comoTele && noche != null) {
      await _pasarATele(prendida, eventoId, noche);
      return;
    }
    if (prendida != null && prendida.esTele == comoTele && _noche == noche) {
      if (comoTele && prendida.eventoId != eventoId) {
        // Con el control: la Tele 1 ya la muestra.
        prendida.cambiarEscuelaDeTele(1, eventoId, yaCambio: true);
        state = state._con(eventoId: eventoId, atiende: prendida.atiende);
      }
      if (state.eventoId == eventoId) {
        final direcciones = await ref.read(direccionesDeEstaPcProvider)();
        if (identical(_central, prendida)) state = state._con(direcciones: direcciones);
        return;
      }
    }
    final vuelta = ++_vuelta;
    await _soltar();

    // **La Tele 1 que se vuelve a prender** (29-nov-2026): antes de abrir su lista mira por
    // el wifi si otra tele ya la tomó. Si sí, no la abre: la pantalla la pasa a Tele 2. Solo
    // al arrancar: una Tele 1 que viene andando no cede nunca (si a la Tele 2 se le cortó el
    // wifi y tomó la lista, es esa la que devuelve, `tomeLaListaDe`).
    if (comoTele && prendida == null) {
      ref.read(otraTeleTomoLaListaProvider.notifier).olvidar();
      final tomada = await _otraTomoLaLista(eventoId);
      if (vuelta != _vuelta) return;
      if (tomada) {
        ref.read(otraTeleTomoLaListaProvider.notifier).vio();
        return;
      }
    }

    // En la tele, un código por noche: cambiar de escuela no obliga a volver
    // a escanear.
    final codigo = await ref.read(codigoCentralProvider)(noche ?? eventoId);
    final codigoLocutor = await ref.read(codigoLocutorProvider)(noche ?? eventoId, codigo);
    // Quién ocupaba cada tele esta noche (2-dic-2026): reiniciada, no queda libre.
    final ocupacion = noche == null ? null : await OcupacionGuardada.leer(noche);
    // Los sacados desde la tele esa noche (5-dic-2026): reiniciada, no vuelven solos.
    final sacados = await SacadosGuardados.leer(noche ?? eventoId);
    if (vuelta != _vuelta) return;
    final central = CentralPuerta(
      eventoId: eventoId,
      codigo: codigo,
      codigoLocutor: codigoLocutor,
      pc: _pc(),
      resolvedor: _resolvedorDe(eventoId),
      resolvedorDe: _resolvedorDe,
      paginaDelCelular: ref.read(paginaDelCelularProvider),
      esTele: comoTele,
      ocupacion: ocupacion,
      sacados: sacados,
    );
    central.alCambiarSacados = (s) {
      if (identical(_central, central)) unawaited(SacadosGuardados.guardar(_noche ?? central.eventoId, s));
    };
    try {
      await central.arrancar(
        desde: ref.read(puertoCentralProvider),
        en: ref.read(escuchaCentralProvider),
      );
    } catch (_) {
      if (vuelta != _vuelta) return;
      state = EstadoCentral(
        eventoId: eventoId,
        error: 'No se pudo abrir la central en esta PC. Cerrá el programa, '
            'volvé a abrirlo y probá de nuevo.',
      );
      return;
    }
    // Se apagó (o se prendió otra) mientras arrancaba: esta no queda abierta.
    if (vuelta != _vuelta) {
      await central.cerrar();
      return;
    }
    _central = central;
    _noche = noche;
    _despierta?.mantener(true);
    _eventos = ref.container.listen<AsyncValue<List<Evento>>>(
      eventosActivosProvider,
      (_, eventos) => _ponerTitulos(central, eventos.value),
      fireImmediately: true,
    );
    _escucharEscuela(central, eventoId);
    // El chat de la puerta: la PC habla con la central sin red de por medio.
    final nombre = quienOperaEnEstaPc(ref);
    final chat = ChatDelPuesto(
      yo: kPuestoDeLaPc,
      nombre: nombre,
      enviar: central.mandarDesdeLaPc,
    );
    central
      ..nombreDeLaPc = nombre
      ..alLlegarALaPc = chat.recibir;
    chat.ponerPuestos(central.puestosDelChat);
    _chat = chat;
    _puestos = central.cambiosDePuestos.listen((puestos) {
      _chat?.ponerPuestos(central.puestosDelChat);
      if (identical(_central, central)) state = state._con(puestos: puestos, ocupadas: central.ocupadas);
    });
    _locutores = central.cambiosDeLocutores.listen((n) {
      if (identical(_central, central)) state = state._con(locutores: n);
    });
    if (comoTele) await _conectarComoTele(central, noche!);
    final direcciones = await ref.read(direccionesDeEstaPcProvider)();
    if (!identical(_central, central)) return;
    state = _estadoDe(central, direcciones);
  }

  /// Lo de la tele, sobre una central que ya escucha (la recién prendida como tele, o la de
  /// Recepción que pasa a serlo, [_pasarATele]): las dos escuelas, quién ocupa cada tele, el
  /// giro, la Tele 2 que la busca por el wifi.
  Future<void> _conectarComoTele(CentralPuerta central, String noche) async {
    // Las dos escuelas de la noche: la de la otra tele también.
    central.alAtender = (id) {
      _escucharEscuela(central, id);
    };
    // Ninguna tele la muestra: se deja de escuchar (revisión del 26-nov).
    central.alSoltar = (id) {
      if (!identical(_central, central)) return;
      for (final s in _deCadaEscuela.remove(id) ?? const <ProviderSubscription<Object?>>[]) {
        s.close();
      }
    };
    // Un celular pidió otra escuela para la Tele 1 (o contestó CAMBIAR).
    String? rechazada;
    central.alCambiarTele1 = (id, por) {
      if (!identical(_central, central)) return;
      if (!_laTeleLaMuestra(id)) {
        // La tele no la tiene entre las que vienen (pasó el mediodía, por
        // ejemplo): la central vuelve a la que la tele muestra.
        final antes = state.eventoId;
        rechazada = id;
        if (antes != null && antes != id) {
          scheduleMicrotask(() {
            if (identical(_central, central)) central.cambiarEscuelaDeTele(1, antes, yaCambio: true);
          });
        }
        ref.read(avisoEnLaTeleProvider.notifier).decir('Esta tele no tiene esa escuela: sigue con la suya.');
        return;
      }
      unawaited(ref.read(fiestaDeLaTeleProvider.notifier).elegir(id));
    };
    // Quién ocupa cada tele, guardado por noche (2-dic-2026).
    central.alCambiarOcupacion = (o) {
      if (!identical(_central, central)) return;
      unawaited(OcupacionGuardada.guardar(noche, o));
    };
    central.alGirarTele1 = (como) {
      if (!identical(_central, central)) return;
      final giro = ref.read(giroDeLaTeleProvider);
      final nuevo = Giro.segun(como, giro);
      if (nuevo != null) unawaited(ref.read(giroDeLaTeleProvider.notifier).poner(nuevo));
    };
    central.alCambiarLasEscuelas = (aviso) {
      if (!identical(_central, central)) return;
      // El cartel de la tele: "Caro pasó la Tele 1 a ESCUELA B". No el de
      // una escuela que la tele no tiene: ya dijo que sigue con la suya.
      final noVa = rechazada != null && central.eventoId == rechazada;
      rechazada = null;
      if (aviso != null && !noVa) ref.read(avisoEnLaTeleProvider.notifier).decir(aviso);
      state = state._con(
        eventoId: central.eventoId,
        atiende: central.atiende,
        teles: central.teles,
        aviso: aviso,
      );
    };
    _teles = central.cambiosDeTeles.listen((teles) {
      if (identical(_central, central)) {
        state = state._con(teles: teles, atiende: central.atiende, ocupadas: central.ocupadas);
      }
    });
    final responde = RespondeLaTele1(
      puertoCentral: central.puerto!,
      conoce: central.conoce,
      tomoLaListaDe: central.tomoLaListaDe,
    );
    _responde = responde;
    // Android oye la pregunta de la Tele 2 solo con el permiso del
    // multicast prendido (`RedDeLaTele`).
    await RedDeLaTele.oirLaRed(true);
    await responde.escuchar(
      puerto: kPuertoBusquedaTele,
      en: ref.read(escuchaCentralProvider),
    );
    // Se apagó mientras empezaba a escuchar: `_soltar` ya no la ve.
    if (!identical(_responde, responde)) {
      responde.cerrar();
    } else {
      final vigia = ref.read(vigiaDeLaRedProvider)();
      _vigia = vigia;
      _cambiosDeRed = vigia.cambios.listen((_) async {
        if (identical(_responde, responde)) await responde.reabrir();
      });
      vigia.arrancar();
    }
  }

  /// **La central de Recepción pasa a ser la de la tele, en el lugar** (5-dic-2026, lo que
  /// pasó en la Técnica). Los celulares conectados no se cortan: les llega todo de nuevo con
  /// la Tele 1, sin tele elegida, y siguen marcando. Los códigos quedan guardados como los de
  /// la noche, así si la tele se reinicia vuelve con los mismos.
  Future<void> _pasarATele(CentralPuerta central, String eventoId, String noche) async {
    final vuelta = _vuelta;
    await ref.read(guardarCodigosCentralProvider)(noche, central.codigo, central.codigoLocutor);
    await SacadosGuardados.guardar(noche, central.sacados);
    final ocupacion = await OcupacionGuardada.leer(noche);
    if (vuelta != _vuelta || !identical(_central, central) || central.esTele) return;
    central.pasarATele(ocupacion: ocupacion, pagina: ref.read(paginaDelCelularProvider));
    _noche = noche;
    // Lo de cada escuela, ahora con lo de la tele (las filas y los nombres para la Tele 2).
    // Lo nuevo se escucha antes de soltar lo viejo: la lista no se vuelve a leer de cero.
    for (final id in _deCadaEscuela.keys.toList()) {
      final viejas = _deCadaEscuela.remove(id)!;
      _escucharEscuela(central, id);
      for (final s in viejas) {
        s.close();
      }
    }
    await _conectarComoTele(central, noche);
    if (!identical(_central, central)) return;
    // La tele muestra otra escuela: la Tele 1 pasa a esa, con sus celulares.
    if (central.eventoId != eventoId) central.cambiarEscuelaDeTele(1, eventoId, yaCambio: true);
    final direcciones = await ref.read(direccionesDeEstaPcProvider)();
    if (!identical(_central, central)) return;
    state = _estadoDe(central, direcciones);
  }

  EstadoCentral _estadoDe(CentralPuerta central, List<String> direcciones) => EstadoCentral(
        eventoId: central.eventoId,
        codigo: central.codigo,
        codigoLocutor: central.codigoLocutor,
        locutores: central.locutoresConectados,
        puerto: central.puerto,
        direcciones: direcciones,
        puestos: central.puestos,
        esTele: central.esTele,
        teles: central.teles,
        atiende: central.esTele ? central.atiende : const [],
        ocupadas: central.ocupadas,
      );

  /// **SACAR** un celular desde el menú de la tele (5-dic-2026): se desconecta, sale de la
  /// lista y no vuelve solo (vuelve escaneando el QR). Devuelve si estaba.
  bool sacarCelular(String celular) {
    final central = _central;
    if (central == null) return false;
    final hecho = central.sacarCelular(celular);
    if (identical(_central, central)) state = state._con(puestos: central.puestos, ocupadas: central.ocupadas);
    return hecho;
  }

  /// SACAR LOS QUE NO ESTÁN: los celulares de la lista sin señal. Devuelve cuántos.
  int sacarLosQueNoEstan() {
    final central = _central;
    if (central == null) return 0;
    final n = central.sacarLosQueNoEstan();
    if (identical(_central, central)) state = state._con(puestos: central.puestos, ocupadas: central.ocupadas);
    return n;
  }

  /// **LIBERAR ESTA TELE**, con el control de la Tele 1 (2-dic-2026): el celular que la
  /// ocupaba queda desvinculado y el próximo que escanee el QR la toma. Devuelve si estaba
  /// ocupada.
  bool liberarTele(int n) {
    final central = _central;
    if (central == null || !central.esTele) return false;
    final hecho = central.liberarTele(n);
    if (identical(_central, central)) state = state._con(ocupadas: central.ocupadas);
    return hecho;
  }

  /// La tele [n] pasa a la escuela [eventoId], pedido desde esta tele (la
  /// Tele 1 con el control lo hace por [prender]).
  void cambiarEscuelaDeTele(int n, String eventoId, {String? por}) =>
      _central?.cambiarEscuelaDeTele(n, eventoId, por: por);

  /// Antes de abrir la lista: si otra tele la tomó (contesta con `tomo`), en el tiempo de
  /// [esperaParaVerLaOtraTele1Provider].
  Future<bool> _otraTomoLaLista(String eventoId) async {
    final espera = ref.read(esperaParaVerLaOtraTele1Provider);
    if (espera <= Duration.zero) return false;
    final busca = ref.read(buscaLaOtraTele1Provider)(eventoId);
    final vio = Completer<bool>();
    unawaited(busca.buscar((d) {
      if (d.tomoLaLista && !vio.isCompleted) vio.complete(true);
    }));
    final r = await vio.future.timeout(espera, onTimeout: () => false);
    busca.parar();
    return r;
  }

  /// **Esta tele (la que era la Tele 2) tomó la lista de [escuela]** (29-nov-2026). Desde ahí
  /// mira por el wifi si la Tele 1 de verdad sigue viva (a esta se le había cortado el wifi:
  /// la otra nunca se apagó). Si la ve (contesta por esa escuela sin `tomo`), le devuelve la
  /// lista: les dice a los celulares dónde está y la pantalla pasa esta a Tele 2.
  void tomeLaListaDe(String escuela) {
    final central = _central;
    if (central == null || !central.esTele) return;
    central.anotarQueTomoLaLista(escuela);
    state = state._con(atiende: central.atiende);
    ref.read(laTele1EstaVivaProvider.notifier).olvidar();
    _vigiaDeLaTele1?.parar();
    final vigia = ref.read(buscaLaOtraTele1Provider)(escuela);
    _vigiaDeLaTele1 = vigia;
    unawaited(vigia.buscar((d) {
      if (!identical(_vigiaDeLaTele1, vigia) || d.tomoLaLista) return;
      // Con una tele conectada como Tele 2 ya está todo en una sola lista.
      if (central.teles.any((t) => t.conectada)) return;
      vigia.parar();
      central.devolverLaListaA(d.direccion);
      ref.read(laTele1EstaVivaProvider.notifier).vio();
    }));
  }

  /// Que atienda también la escuela [eventoId] (la Tele 2 que pasó a
  /// principal atiende la de la Tele 1 que se apagó).
  void atenderTambien(String eventoId) {
    final central = _central;
    if (central == null || !central.esTele) return;
    central.atenderSinTele(eventoId);
    state = state._con(atiende: central.atiende);
  }

  /// Si la tele muestra [eventoId] al elegirla (es de las que vienen).
  bool _laTeleLaMuestra(String eventoId) {
    final eventos = ref.read(eventosActivosProvider).value;
    if (eventos == null) return true;
    return FiestaDeLaTele.de(eventos, ref.read(relojDeLaCentralProvider)(), elegida: eventoId).fiesta?.id ==
        eventoId;
  }

  /// Si la central de [eventoId] se usó esta noche y no está prendida (la
  /// notebook se reinició, o se cerró el programa), la vuelve a prender con el
  /// mismo código: los celulares se reconectan solos, sin volver a escanear.
  /// La llama Recepción al abrir el evento.
  Future<void> reanudar(String eventoId) async {
    if (_central != null) return;
    final codigo = await ref.read(codigoVigenteCentralProvider)(eventoId);
    if (codigo == null || _central != null) return;
    await prender(eventoId);
  }

  /// Otro código: los celulares conectados tienen que volver a escanear.
  Future<void> cambiarCodigo() async {
    final central = _central;
    final eventoId = state.eventoId;
    if (central == null || eventoId == null) return;
    final nuevo = await ref.read(cambiarCodigoCentralProvider)(
      _noche ?? eventoId,
      central.codigo,
    );
    await central.cambiarCodigo(nuevo);
    if (identical(_central, central)) state = state._con(codigo: nuevo);
  }

  /// Otro código del locutor: el que está conectado tiene que volver a escanear; los
  /// celulares de la puerta siguen.
  Future<void> cambiarCodigoLocutor() async {
    final central = _central;
    final eventoId = state.eventoId;
    final anterior = central?.codigoLocutor;
    if (central == null || eventoId == null || anterior == null) return;
    final nuevo = await ref.read(cambiarCodigoLocutorProvider)(_noche ?? eventoId, anterior, central.codigo);
    if (nuevo == null || !identical(_central, central)) return;
    await central.cambiarCodigoLocutor(nuevo);
    if (identical(_central, central)) state = state._con(codigoLocutor: nuevo);
  }

  Future<void> apagar() async {
    _vuelta++;
    await _soltar();
    state = const EstadoCentral();
  }

  /// Quién marcó a [personaId] esta noche desde un celular.
  String? quienMarco(String personaId) => _central?.marcas.quien(personaId);

  Future<void> _soltar() async {
    final central = _central;
    _central = null;
    _noche = null;
    _despierta?.mantener(false);
    for (final subs in _deCadaEscuela.values) {
      for (final s in subs) {
        s.close();
      }
    }
    _deCadaEscuela.clear();
    _eventos?.close();
    _eventos = null;
    await _teles?.cancel();
    _teles = null;
    await _cambiosDeRed?.cancel();
    _cambiosDeRed = null;
    await _vigia?.cerrar();
    _vigia = null;
    final vigia = _vigiaDeLaTele1;
    _vigiaDeLaTele1 = null;
    vigia?.parar();
    final responde = _responde;
    _responde = null;
    if (responde != null) {
      responde.cerrar();
      await RedDeLaTele.oirLaRed(false);
    }
    final chat = _chat;
    _chat = null;
    chat?.dispose();
    await _puestos?.cancel();
    _puestos = null;
    await _locutores?.cancel();
    _locutores = null;
    await central?.cerrar();
  }
}

/// El reloj de la central (las pruebas lo cambian): la noche del código y las
/// escuelas que vienen.
final relojDeLaCentralProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final centralDeLaPuertaProvider =
    NotifierProvider<CentralDeLaPuerta, EstadoCentral>(CentralDeLaPuerta.new);
