package com.example.arguello_events

import androidx.core.content.FileProvider

/// El que le pasa al instalador de Android el APK que bajó la tele (30-nov-2026,
/// `lib/features/tele/actualizar_la_tele.dart`). Con nombre propio: si algún plugin
/// declara también el `FileProvider` de fábrica, los dos no chocan al armar la app.
class ProveedorDeArchivos : FileProvider()
