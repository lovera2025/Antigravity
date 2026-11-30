// La tele se actualiza con el APK de sus bits (30-nov-2026): la Quint es de 32 y el de
// 64 no se le instala. En la PC y las tablets no cambia nada.

import 'package:flutter_test/flutter_test.dart';

import 'package:arguello_events/core/services/app_update_checker.dart';

void main() {
  Map<String, String> asset(String nombre) =>
      {'name': nombre, 'browser_download_url': 'https://x/$nombre'};

  final release = [
    asset('Setup.Junior.Eventos.v6.9.7.exe'),
    asset('Junior.Eventos.v6.9.7.32.bits.apk'),
    asset('Junior.Eventos.v6.9.7.apk'),
  ];

  test('una tele de 32 bits recibe el de 32 bits', () {
    expect(AppUpdateChecker.apkAssetUrl(release, '6.9.7', bits: 32), 'https://x/Junior.Eventos.v6.9.7.32.bits.apk');
  });

  test('con 64 bits o sin saber los bits, el de siempre (las tablets no cambian)', () {
    expect(AppUpdateChecker.apkAssetUrl(release, '6.9.7', bits: 64), 'https://x/Junior.Eventos.v6.9.7.apk');
    expect(AppUpdateChecker.apkAssetUrl(release, '6.9.7'), 'https://x/Junior.Eventos.v6.9.7.apk');
  });

  test('un release sin el de 32 bits no le ofrece nada a la tele de 32', () {
    final viejo = [asset('Setup.Junior.Eventos.v6.9.7.exe'), asset('Junior.Eventos.v6.9.7.apk')];
    expect(AppUpdateChecker.apkAssetUrl(viejo, '6.9.7', bits: 32), isNull);
    expect(AppUpdateChecker.apkAssetUrl(viejo, '6.9.7'), 'https://x/Junior.Eventos.v6.9.7.apk');
  });

  test('el release de la PC no cambia: el Setup de siempre', () {
    final info = AppUpdateChecker.fromGithubRelease(
      json: {'tag_name': 'v6.9.7', 'assets': release, 'html_url': 'https://x/r', 'body': 'Novedades'},
      currentVersion: '6.9.6',
    )!;
    expect(info.setupDownloadUrl, 'https://x/Setup.Junior.Eventos.v6.9.7.exe');
    expect(info.apkDownloadUrl, 'https://x/Junior.Eventos.v6.9.7.apk');
    final deLaTele = AppUpdateChecker.fromGithubRelease(
      json: {'tag_name': 'v6.9.7', 'assets': release, 'html_url': 'https://x/r', 'body': 'Novedades'},
      currentVersion: '6.9.6',
      bits: 32,
    )!;
    expect(deLaTele.apkDownloadUrl, 'https://x/Junior.Eventos.v6.9.7.32.bits.apk');
  });
}
