import '../recepcion/central/central_puerta.dart' show PuestoConectado;
import '../recepcion/central/ocupacion_de_las_teles.dart';
import '../recepcion/central/pedidos_de_la_puerta.dart' show nombreDeLaTele;

/// **"Celulares de la puerta" en el menú de la tele** (5-dic-2026, pedido del usuario: que en
/// la tele que esté se vea quiénes están conectados, y se pueda sacar a un celular viejo). Lo
/// que dice cada renglón, sin pantalla.

/// En el menú de la Tele 1: que es la central de los celulares y quiénes están conectados.
/// "Es la central de los celulares · 2 conectados: Juli, Caro".
String textoDeLaCentralEnLaTele(List<PuestoConectado> puestos) {
  final nombres = [for (final p in puestos) if (p.conectado) p.nombre];
  return switch (nombres.length) {
    0 => 'Es la central de los celulares · ninguno conectado',
    1 => 'Es la central de los celulares · 1 conectado: ${nombres.single}',
    _ => 'Es la central de los celulares · ${nombres.length} conectados: ${nombres.join(', ')}',
  };
}

/// El renglón de un celular: "Juli · en línea · tiene la Tele 1 · marcó 12" o "Caro · sin
/// señal desde las 22:10 · marcó 3". [ocupadas]: quién tiene cada tele (las que se saben).
String textoDelCelularEnLaTele(PuestoConectado p, {required Map<int, TeleOcupada> ocupadas}) {
  final partes = <String>[
    p.nombre,
    p.conectado ? 'en línea' : 'sin señal desde las ${_hora(p.ultimaVez)}',
    for (final e in ocupadas.entries)
      if (e.value.celular == p.celular) 'tiene la ${nombreDeLaTele(e.key)}',
    if (p.marcados > 0) 'marcó ${p.marcados}',
  ];
  return partes.join(' · ');
}

/// Cuántos de la lista no tienen señal: para SACAR LOS QUE NO ESTÁN.
int sinSenal(List<PuestoConectado> puestos) => puestos.where((p) => !p.conectado).length;

String _hora(DateTime t) {
  final l = t.toLocal();
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(l.hour)}:${dos(l.minute)}';
}
