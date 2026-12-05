import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';

import 'features/recepcion/central/cliente_central.dart';
import 'features/recepcion/central/cliente_locutor.dart';
import 'features/recepcion/central/ir_a_otra_pagina.dart';
import 'features/recepcion/central/pantalla_locutor.dart';
import 'features/recepcion/central/pantalla_puesto.dart';
import 'features/recepcion/central/salto_a_la_tele_2.dart';

/// La página del celular de la puerta. No es la web de siempre: la sirve la
/// notebook central del salón (`CentralPuerta`) por el wifi del router, y anda
/// sin internet. Se arma aparte:
///
///     flutter build web -t lib/puesto_main.dart --no-web-resources-cdn
///
/// y el instalador la deja en la carpeta `puesto`, al lado del programa.
///
/// Sin Supabase ni base: todo lo que sabe se lo dice la central.
void main() {
  // Las letras vienen con la página: sin internet no hay de dónde bajarlas.
  GoogleFonts.config.allowRuntimeFetching = false;
  // **El locutor** (28-nov-2026): la misma página, solo para mirar. Se elige antes de
  // crear el cliente de la puerta: si no, este celular se conectaría además como un
  // puesto y se sacaría a sí mismo.
  final q = Uri.base.queryParameters;
  // Vino de la Tele 1, que se apagó (el salto a la Tele 2, 29-nov-2026).
  final deLaTele1 = q.containsKey(SaltoALaTele2.marcaDelLink);
  if (q.containsKey('locutor')) {
    final locutor = ClienteLocutor(servidor: Uri.base, guardado: GuardadoEnElNavegador());
    locutor.iniciar(codigoDelEnlace: q['locutor'], celularDelEnlace: q['id'], deLaTele1: deLaTele1);
    runApp(LocutorApp(cliente: locutor));
    return;
  }
  final cliente = ClienteCentral(
    servidor: Uri.base,
    guardado: GuardadoEnElNavegador(),
  );
  // `&t=2`: el QR de la Tele 2 (la tele es el tótem, 24-nov-2026) deja este
  // celular con "Tu tele: Tele 2". **Escanear el QR de una tele la toma** (2-dic-2026), aunque
  // la tenga otro celular; el salto a la Tele 2 no (cada uno vuelve a la suya si está libre).
  final escaneo = q['t'] != null && !deLaTele1;
  // **Se escaneó un QR** (el de la tele o el de Recepción, 5-dic-2026): el código viene en la
  // dirección. Un celular sacado desde la tele vuelve solo así.
  final escaneoDeUnQr = q['c'] != null && !deLaTele1;
  cliente.iniciar(
    codigoDelEnlace: q['c'],
    teleDelEnlace: q['t'],
    celularDelEnlace: q['id'],
    nombreDelEnlace: q['p'],
    deLaTele1: deLaTele1,
    tomar: escaneo,
    escaneo: escaneoDeUnQr,
  );
  // Se sacan la tele y el código de la dirección (el código queda guardado en el navegador):
  // recargar la página no la vuelve a tomar ni deja volver a un celular sacado (una pestaña
  // vieja que se recarga no le saca la tele a la que se está usando).
  if (escaneo || escaneoDeUnQr) {
    final resto = Map.of(q)
      ..remove('t')
      ..remove('c');
    cambiarLaDireccionSinRecargar(Uri(
      scheme: Uri.base.scheme,
      host: Uri.base.host,
      port: Uri.base.port,
      path: Uri.base.path,
      queryParameters: resto.isEmpty ? null : resto,
    ));
  }
  runApp(PuestoApp(cliente: cliente));
}

class PuestoApp extends StatelessWidget {
  const PuestoApp({super.key, required this.cliente});
  final ClienteCentral cliente;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Recepción — Junior Eventos',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF141418),
          useMaterial3: true,
        ),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('es', 'AR')],
        locale: const Locale('es', 'AR'),
        home: PantallaPuesto(cliente: cliente),
      );
}

class LocutorApp extends StatelessWidget {
  const LocutorApp({super.key, required this.cliente});
  final ClienteLocutor cliente;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Locutor — Junior Eventos',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF141418),
          useMaterial3: true,
        ),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('es', 'AR')],
        locale: const Locale('es', 'AR'),
        home: PantallaLocutor(cliente: cliente),
      );
}
