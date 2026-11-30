import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../core/services/app_update_checker.dart';
import 'aparato_de_la_tele.dart';

/// La tele se entera sola de una versión nueva (30-nov-2026, pedido del usuario: "para
/// la próxima, que detecte las actualizaciones ya en la tele"). En modo tele no pasa por
/// la pantalla del PIN, donde la tablet ve el aviso, así que lo pregunta el menú del
/// tótem mientras está abierto. **Con el APK de sus bits**: la Quint es de 32 y el de 64
/// no se le instala. Null fuera de Android, sin internet, al día o si el release no
/// trae el APK de este aparato (no hay qué instalar).
final versionNuevaEnLaTeleProvider = FutureProvider.autoDispose<AppUpdateInfo?>((ref) async {
  if (!AppUpdateChecker.enAndroid) return null;
  final aparato = await AparatoDeLaTele.leer();
  final info = await AppUpdateChecker().consultar(bits: aparato?.bits);
  if (info == null || !info.hayNueva || info.apkDownloadUrl == null) return null;
  return info;
});

/// Baja el APK de [url] y abre el instalador de Android; [avance] va de 0 a 1.
/// Devuelve lo que contestó Android ([InstalarEnLaTele.instalador] o
/// [InstalarEnLaTele.faltaElPermiso]).
typedef InstalarApk = Future<String> Function(String url, void Function(double avance) avance);

/// Los tests lo reemplazan: en una prueba no se baja nada ni se instala nada.
final instalarEnLaTeleProvider = Provider<InstalarApk>((ref) => InstalarEnLaTele.bajarEInstalar);

class InstalarEnLaTele {
  const InstalarEnLaTele._();

  static const _canal = MethodChannel('junior_eventos/instalar');

  /// Se abrió el instalador de Android: falta apretar INSTALAR ahí.
  static const instalador = 'instalador';

  /// Android todavía no deja instalar desde Junior Eventos: se abrió el ajuste para
  /// permitirlo, y hay que volver a tocar INSTALAR (el APK ya quedó bajado).
  static const faltaElPermiso = 'permiso';

  static Future<String> bajarEInstalar(String url, void Function(double avance) avance) async {
    final carpeta = await getTemporaryDirectory();
    final archivo = File('${carpeta.path}${Platform.pathSeparator}junior_eventos_nueva.apk');
    final cliente = http.Client();
    try {
      final respuesta = await cliente.send(http.Request('GET', Uri.parse(url)));
      if (respuesta.statusCode != 200) {
        throw HttpException('La descarga contestó ${respuesta.statusCode}');
      }
      final total = respuesta.contentLength ?? 0;
      final salida = archivo.openWrite();
      var bajado = 0;
      try {
        await for (final parte in respuesta.stream) {
          salida.add(parte);
          bajado += parte.length;
          if (total > 0) avance(bajado / total);
        }
      } finally {
        await salida.close();
      }
      if (total > 0 && bajado != total) {
        throw const HttpException('La descarga quedó a medias');
      }
    } finally {
      cliente.close();
    }
    final contesto = await _canal.invokeMethod<String>('instalar', {'ruta': archivo.path});
    return contesto ?? instalador;
  }
}
