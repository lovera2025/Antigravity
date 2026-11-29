import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arguello_events/features/recepcion/central/codigo_central.dart';

/// **Los códigos de la Tele 1, guardados en la Tele 2** (29-nov-2026, el salto): al pasar
/// a principal, la central de la Tele 2 se prende con esos y nadie vuelve a escanear.
void main() {
  final ahora = DateTime(2026, 12, 4, 23, 30);
  final noche = CodigoCentral.claveDeLaNoche(ahora);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('guardados no cambian nada; al pasar a principal quedan como los de esta tele', () async {
    await CodigoCentral.guardarLosDeLaTele1(noche, codigo: '4821', codigoLocutor: '7391', ahora: ahora);
    expect(await CodigoCentral.vigente(noche, ahora: ahora), isNull,
        reason: 'mientras es la Tele 2 no tiene central propia');
    final despues = ahora.add(const Duration(hours: 1));
    expect(await CodigoCentral.usarLosDeLaTele1(noche, ahora: despues), isTrue);
    expect(await CodigoCentral.vigente(noche, ahora: despues), '4821');
    expect(await CodigoCentral.vigente('locutor_$noche', ahora: despues), '7391');
    // Y la central los lee igual que siempre.
    expect(await CodigoCentral.delEvento(noche, ahora: despues), '4821');
  });

  test('reemplazan un código propio de antes en esa noche', () async {
    await CodigoCentral.cambiar(noche, ahora: ahora);
    await CodigoCentral.guardarLosDeLaTele1(noche, codigo: '4821', codigoLocutor: '7391', ahora: ahora);
    await CodigoCentral.usarLosDeLaTele1(noche, ahora: ahora);
    expect(await CodigoCentral.vigente(noche, ahora: ahora), '4821');
  });

  test('de otra noche, vencidos o sin guardar: no se usan', () async {
    expect(await CodigoCentral.usarLosDeLaTele1(noche, ahora: ahora), isFalse);
    await CodigoCentral.guardarLosDeLaTele1(noche, codigo: '4821', ahora: ahora);
    expect(await CodigoCentral.usarLosDeLaTele1(noche, ahora: ahora.add(kCodigoDura)), isFalse);
    expect(await CodigoCentral.usarLosDeLaTele1(CodigoCentral.claveDeLaNoche(ahora.add(const Duration(days: 1))),
        ahora: ahora), isFalse);
  });

  test('un código que no es de cuatro cifras no se guarda; sin el del locutor, solo el de los celulares',
      () async {
    await CodigoCentral.guardarLosDeLaTele1(noche, codigo: 'x1', codigoLocutor: '7391', ahora: ahora);
    expect(await CodigoCentral.usarLosDeLaTele1(noche, ahora: ahora), isFalse);
    await CodigoCentral.guardarLosDeLaTele1(noche, codigo: '4821', codigoLocutor: null, ahora: ahora);
    expect(await CodigoCentral.usarLosDeLaTele1(noche, ahora: ahora), isTrue);
    expect(await CodigoCentral.vigente(noche, ahora: ahora), '4821');
    expect(await CodigoCentral.vigente('locutor_$noche', ahora: ahora), isNull);
  });
}
