import 'dart:ui' show Size;

/// Los anchos en los que cambia el acomodo de una pantalla, en un solo lugar.
///
/// - **Celular:** menos de [celular].
/// - **Tablet:** de [celular] a [pc].
/// - **PC:** más de [pc].
///
/// Los usan Personalizar tótem (ventana al centro en la PC, hoja a pantalla
/// completa en tablet y celular) y Recepción.
abstract final class CortesPantalla {
  static const double celular = 600;
  static const double pc = 1024;

  static bool esPc(double ancho) => ancho > pc;

  static bool esCelular(double ancho) => ancho < celular;

  /// Menos alto que esto, acostada, lo fijo de arriba se achica (2-dic-2026).
  static const double bajo = 640;

  /// **Acostada y baja** (2-dic-2026): una tablet (853×533, 960×600) o un celular acostados.
  /// Lo fijo de arriba de Recepción se achica para que la lista tenga lugar. Una ventana de
  /// PC tiene más alto: no entra acá.
  static bool acostadaBaja(Size s) => s.width > s.height && s.width >= celular && s.height < bajo;
}
