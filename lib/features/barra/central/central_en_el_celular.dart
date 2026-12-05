import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../tele/red_de_la_tele.dart' show PaginaDelCelularEnAndroid, RedDeLaTele;
import '../cuentas/reglas_de_la_barra.dart';

/// **La central de la barra en un celular Android** (5-dic-2026, después de la Técnica): en
/// el campo, sin la notebook, la central puede ser el celular del jefe (en modo jefe) o de
/// la encargada. La central es la misma de la notebook (`CentralBarra`); lo de acá es lo
/// propio de Android:
/// - **quién la puede prender** ([centralSePrendeEn]): en un celular, solo el jefe o la
///   encargada. Una tablet de cajera no prende otra central;
/// - **que Android no la duerma** ([mantenerViva]): un servicio en primer plano con su
///   aviso fijo y los bloqueos de CPU, wifi y multicast (`ServicioDeLaCentral.kt`);
/// - **la página del iPhone** de la encargada y del repositor viene adentro del APK
///   ([PaginaDeLaBarraEnAndroid]).
class CentralEnElCelular {
  static const canal = MethodChannel('junior_eventos/central');

  /// Prende o apaga el servicio que la mantiene despierta. Nunca falla: sin él, la central
  /// anda igual mientras la pantalla esté prendida.
  static Future<void> mantenerViva(bool viva, {String? texto}) async {
    try {
      await canal.invokeMethod<void>(viva ? 'prender' : 'apagar', texto);
    } catch (e) {
      debugPrint('La central en el celular no pudo ${viva ? 'prender' : 'apagar'} su servicio: $e');
    }
  }

  /// Si Android ya la dejó sin ahorro de batería. Null: no se sabe.
  static Future<bool?> sinAhorroDeBateria() async {
    try {
      return await canal.invokeMethod<bool>('sinAhorroDeBateria');
    } catch (_) {
      return null;
    }
  }

  /// Abre el cartel de Android para sacarle el ahorro de batería a la app.
  static Future<void> sacarAhorroDeBateria() async {
    try {
      await canal.invokeMethod<void>('sacarAhorroDeBateria');
    } catch (e) {
      debugPrint('No se pudo abrir el ahorro de batería: $e');
    }
  }
}

/// **Si en este equipo se muestra PRENDER LA CENTRAL** (5-dic-2026):
/// - en la web, nunca;
/// - en la notebook (Windows), sí, como siempre;
/// - **en un celular o tablet Android, solo para el jefe y la encargada**
///   ([ReglasDeLaBarra.prendeLaCentral]); una cajera, no: dos centrales en la misma red
///   se pisarían. Si ya está prendida en este equipo, se sigue viendo aunque venza el modo
///   jefe (como la notebook: "la central debe estar prendida").
bool centralSePrendeEn({
  required bool web,
  required bool android,
  required RolEnLaBarra? rol,
  required bool prendida,
}) {
  if (web) return false;
  if (!android) return true;
  return prendida || ReglasDeLaBarra.prendeLaCentral(rol);
}

/// La página del iPhone de la barra en un celular Android (5-dic-2026): viene adentro del
/// APK (`android/app/build.gradle.kts`, `copiarPaginaDeLaBarra`) y se copia una vez por
/// versión a la carpeta de la app, como la de la puerta en la tele.
class PaginaDeLaBarraEnAndroid {
  static Directory? _carpeta;

  /// La carpeta lista, o null si no se preparó o el APK no la trae.
  static Directory? get carpeta => _carpeta;

  /// Para las pruebas.
  @visibleForTesting
  static set carpetaEnLaPrueba(Directory? c) => _carpeta = c;

  /// La copia del APK a la carpeta de la app. Nunca falla: sin la página, [carpeta] queda
  /// null y la central anda igual para las tablets.
  static Future<void> preparar() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      final base = await getApplicationSupportDirectory();
      final destino = Directory('${base.path}${Platform.pathSeparator}barra_pagina');
      final ok = await RedDeLaTele.canal.invokeMethod<bool>(
        'copiarPagina',
        {'carpeta': 'barra_pagina', 'destino': destino.path},
      );
      _carpeta = ok == true && PaginaDelCelularEnAndroid.estaEntera(destino) ? destino : null;
    } catch (e) {
      debugPrint('No se pudo preparar la página del iPhone de la barra: $e');
      _carpeta = null;
    }
  }
}
