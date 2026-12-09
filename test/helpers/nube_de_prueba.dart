import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:arguello_events/core/services/connectivity_service.dart';

/// Una nube de mentira para el motor de sincronización: contesta como
/// PostgREST y anota cada pedido ("GET tabla", "PATCH tabla", "HEAD tabla").
///
/// Nunca sale nada de la PC. Sacada de `test/borrados_de_otra_pc_test.dart`
/// (6.3.3) para las pruebas del sync en reposo.
class NubeDePrueba {
  final filas = <String, List<Map<String, Object?>>>{};

  /// Cada pedido, en orden: "MÉTODO tabla".
  final pedidas = <String>[];

  /// Una cuenta que no coincide con lo que se devuelve: una foto incompleta.
  final cuentaDe = <String, int>{};

  /// Lo que pasa en la PC mientras la nube contesta esa tabla.
  final alPedir = <String, Future<void> Function()>{};

  /// Pedidos que se quedan esperando: así la PC queda ocupada.
  final frenadas = <String, Completer<void>>{};

  /// "MÉTODO tabla" → el código con que la nube lo rechaza.
  final fallan = <String, int>{};

  /// Tablas que la nube no tiene (su SQL no se corrió): contesta lo que contesta
  /// PostgREST, un 404 con `PGRST205`, a cualquier pedido.
  final faltan = <String>{};

  /// Sin red: cada pedido falla antes de llegar.
  var caida = false;

  /// **Guarda lo que se le escribe** (6-dic-2026): un alta queda en [filas] (si ya
  /// estaba, se le pisan las columnas que vinieron, como un `upsert`; con "ignorar
  /// duplicados", no se toca), un cambio solo toca las filas que tiene y un borrado las
  /// saca. Sin esto (las pruebas de antes) la nube contesta como si tuviera todo: el
  /// cambio devuelve la fila aunque no la tenga.
  var guardaLoEscrito = false;

  /// "MÉTODO tabla" que la nube contesta sin error pero **sin devolver nada** (como un
  /// cambio que no encontró la fila): para probar que eso no se da por subido.
  final sinDevolver = <String>{};

  /// **La hora del servidor** (8-dic-2026, subir sin pisar): con esto, cada respuesta trae el
  /// encabezado `Date`, como la nube de verdad. Sin esto, no lo trae.
  DateTime Function()? horaDelServidor;

  /// **Le pone la hora a lo que se escribe**, como el disparador de `updated_at` de la nube
  /// (BEFORE INSERT y BEFORE UPDATE): la del servidor ([horaDelServidor], o la de ahora), con
  /// microsegundos. Sin esto, queda la que mandó el equipo.
  var sellaComoLaNube = false;

  String _selloDeLaNube() {
    final t = (horaDelServidor?.call() ?? DateTime.now()).toUtc();
    final iso = t.toIso8601String(); // "...T16:39:32.123456Z" o con milisegundos.
    return '${iso.substring(0, iso.length - 1)}+00:00';
  }

  Map<String, String> _conHora(Map<String, String> h) {
    final hora = horaDelServidor;
    return hora == null ? h : {...h, 'date': HttpDate.format(hora().toUtc())};
  }

  /// Si una fila cumple un filtro de PostgREST: `eq.`, `in.(…)` e `is.null`. Los demás no
  /// filtran (como antes).
  static bool cumple(Map<String, Object?> f, String columna, String filtro) {
    if (filtro.startsWith('eq.')) return f[columna]?.toString() == filtro.substring(3);
    if (filtro.startsWith('in.(') && filtro.endsWith(')')) {
      final valores = filtro.substring(4, filtro.length - 1).split(',').map((v) {
        final t = v.trim();
        return t.length >= 2 && t.startsWith('"') && t.endsWith('"') ? t.substring(1, t.length - 1) : t;
      }).toSet();
      return valores.contains(f[columna]?.toString());
    }
    if (filtro == 'is.null') return f[columna] == null;
    return true;
  }

  /// Lo que se pidió, sin las bajadas del arranque: para contar el reposo.
  List<String> desde(int marca) => pedidas.sublist(marca);

  http.Client get cliente => MockClient((req) async {
        final tabla = req.url.pathSegments.last;
        final pedido = '${req.method} $tabla';
        pedidas.add(pedido);
        if (caida) throw http.ClientException('sin red (prueba)', req.url);
        final r = await _contestar(req, tabla, pedido);
        return http.Response.bytes(r.bodyBytes, r.statusCode, headers: _conHora(r.headers), request: req);
      });

  Future<http.Response> _contestar(http.Request req, String tabla, String pedido) async {
        final freno = frenadas[tabla];
        if (freno != null) await freno.future;
        final antes = alPedir[tabla];
        if (antes != null) await antes();

        if (faltan.contains(tabla)) {
          return http.Response(
            jsonEncode({
              'code': 'PGRST205',
              'message': "Could not find the table 'public.$tabla' in the "
                  'schema cache',
              'details': null,
              'hint': null,
            }),
            404,
            headers: {'content-type': 'application/json'},
            request: req,
          );
        }

        final codigo = fallan[pedido];
        if (codigo != null) {
          return http.Response(
            jsonEncode({
              'code': '$codigo',
              'message': 'rechazado (prueba)',
              'details': null,
              'hint': null,
            }),
            codigo,
            headers: {'content-type': 'application/json'},
            request: req,
          );
        }

        if (req.method == 'POST' || req.method == 'PATCH' || req.method == 'DELETE') {
          final devueltas = _escribir(req, tabla);
          final quiere = (req.headers['Prefer'] ?? req.headers['prefer'] ?? '')
              .contains('return=representation');
          if (!quiere) {
            return http.Response('', req.method == 'POST' ? 201 : 204, request: req);
          }
          return http.Response(
            jsonEncode(sinDevolver.contains(pedido) ? const [] : devueltas),
            req.method == 'POST' ? 201 : 200,
            headers: {'content-type': 'application/json'},
            request: req,
          );
        }

        final q = req.url.queryParameters;
        var lista = List<Map<String, Object?>>.from(filas[tabla] ?? const []);
        for (final e in q.entries) {
          lista = lista.where((f) => cumple(f, e.key, e.value)).toList();
        }
        final total = cuentaDe[tabla] ?? lista.length;
        final desde = int.tryParse(q['offset'] ?? '') ?? 0;
        final tope = int.tryParse(q['limit'] ?? '');
        var pagina = lista.skip(desde).toList();
        if (tope != null) pagina = pagina.take(tope).toList();
        final headers = {
          'content-type': 'application/json',
          'content-range': pagina.isEmpty
              ? '*/$total'
              : '$desde-${desde + pagina.length - 1}/$total',
        };
        if (req.method == 'HEAD') {
          return http.Response('', 200, headers: headers, request: req);
        }
        return http.Response(
          jsonEncode(pagina),
          200,
          headers: headers,
          request: req,
        );
  }

  /// Hace la escritura y devuelve las filas que la nube devolvería.
  List<Map<String, Object?>> _escribir(http.Request req, String tabla) {
    final q = req.url.queryParameters;
    bool coincide(Map<String, Object?> f) => q.entries.every((e) => cumple(f, e.key, e.value));
    final lista = filas[tabla] ??= [];
    switch (req.method) {
      case 'POST':
        final cuerpo = jsonDecode(req.body.isEmpty ? '[]' : req.body);
        final nuevas = [
          for (final f in (cuerpo is List ? cuerpo : [cuerpo]))
            Map<String, Object?>.from(f as Map),
        ];
        final ignorar = (req.headers['Prefer'] ?? req.headers['prefer'] ?? '')
            .contains('resolution=ignore-duplicates');
        final devueltas = <Map<String, Object?>>[];
        for (final n in nuevas) {
          final i = lista.indexWhere((f) => f['id'] == n['id']);
          if (i >= 0 && ignorar) continue; // Ya estaba: la nube no la toca ni la devuelve.
          if (sellaComoLaNube) n['updated_at'] = _selloDeLaNube();
          if (guardaLoEscrito) {
            if (i >= 0) {
              lista[i] = {...lista[i], ...n};
            } else {
              lista.add(n);
            }
          }
          devueltas.add(guardaLoEscrito && i >= 0 ? lista[i] : n);
        }
        return devueltas;
      case 'PATCH':
        final cambio = Map<String, Object?>.from(jsonDecode(req.body) as Map);
        if (!guardaLoEscrito) {
          // Las pruebas de antes: como si la nube tuviera todo.
          final id = q['id'];
          return [
            {'id': id != null && id.startsWith('eq.') ? id.substring(3) : null, ...cambio},
          ];
        }
        final devueltas = <Map<String, Object?>>[];
        for (var i = 0; i < lista.length; i++) {
          if (!coincide(lista[i])) continue;
          lista[i] = {...lista[i], ...cambio, if (sellaComoLaNube) 'updated_at': _selloDeLaNube()};
          devueltas.add(lista[i]);
        }
        return devueltas;
      default: // DELETE
        if (!guardaLoEscrito) return const [];
        final borradas = lista.where(coincide).toList();
        lista.removeWhere(coincide);
        return borradas;
    }
  }

  /// Un cliente de Supabase que le habla a esta nube.
  SupabaseClient clienteSupabase() {
    final c = SupabaseClient('https://nube.test', 'anon-de-test',
        httpClient: cliente);
    c.auth.stopAutoRefresh();
    return c;
  }
}

/// Lo que devolvería la nube a una escritura que pide de vuelta lo escrito (6-dic-2026,
/// `subirConfirmando`), para las nubes de mentira que no guardan: el alta devuelve sus
/// filas; el cambio, la fila con el id del filtro (como si la nube la tuviera); el
/// borrado, nada. Vacío si el pedido no pidió nada de vuelta.
List<Map<String, Object?>> loQueDevolveriaLaNube(http.Request req) {
  final prefer = req.headers['Prefer'] ?? req.headers['prefer'] ?? '';
  if (!prefer.contains('return=representation')) return const [];
  final cuerpo = req.body.isEmpty ? null : jsonDecode(req.body);
  switch (req.method) {
    case 'POST':
      return [
        for (final f in (cuerpo is List ? cuerpo : [cuerpo]))
          if (f is Map) Map<String, Object?>.from(f),
      ];
    case 'PATCH':
      final id = req.url.queryParameters['id'];
      return [
        {
          if (cuerpo is Map) ...Map<String, Object?>.from(cuerpo),
          'id': id != null && id.startsWith('eq.') ? id.substring(3) : null,
        },
      ];
    default:
      return const [];
  }
}

/// La red de las pruebas del motor: la prueba la corta o la vuelve a poner
/// ([poner]), y despertar la nube no sale a ningún lado.
class RedDePrueba extends ConnectivityService {
  RedDePrueba([this.estado = AppConnectivity.online]);
  AppConnectivity estado;
  final _cambios = StreamController<AppConnectivity>.broadcast();

  /// Cuántas veces el motor pidió despertar la nube (el ping de antes de cada
  /// bajada o subida).
  var despertares = 0;

  @override
  AppConnectivity get currentStatus => estado;

  @override
  Stream<AppConnectivity> get stream => _cambios.stream;

  @override
  Future<bool> wakeUpCloud() async {
    despertares++;
    return estado == AppConnectivity.online;
  }

  /// Cuántas veces el motor avisó que la nube contestó, y cuántas pidió verificarla
  /// (6-dic-2026). La red de prueba no cambia sola: el estado lo pone la prueba.
  var contestos = 0;
  var verificaciones = 0;

  @override
  void laNubeContesto() => contestos++;

  @override
  Future<void> verificarLaNube() async => verificaciones++;

  void poner(AppConnectivity nuevo) {
    estado = nuevo;
    _cambios.add(nuevo);
  }
}
