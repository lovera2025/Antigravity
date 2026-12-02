import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/services/app_update_checker.dart';
import '../../common/providers/admin_provider.dart';
import 'actualizar_app.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Hoja de Configuración
// ─────────────────────────────────────────────────────────────────────────────
class ConfiguracionSheet extends ConsumerStatefulWidget {
  final SupabaseClient supabase;

  /// Texto listo para mostrar (ej. "0.1 · compilación 1")
  final String appVersionDisplay;

  const ConfiguracionSheet({
    required this.supabase,
    required this.appVersionDisplay,
  });

  @override
  ConsumerState<ConfiguracionSheet> createState() =>
      _ConfiguracionSheetState();
}

class _ConfiguracionSheetState extends ConsumerState<ConfiguracionSheet> {
  final _pinActualCtrl = TextEditingController();
  final _pinNuevoCtrl = TextEditingController();
  final _pinConfirmCtrl = TextEditingController();
  String? _pinError;
  String? _pinSuccess;
  bool _pinLoading = false;
  bool _buscandoUpdate = false;

  @override
  void dispose() {
    _pinActualCtrl.dispose();
    _pinNuevoCtrl.dispose();
    _pinConfirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _buscarActualizacion() async {
    setState(() => _buscandoUpdate = true);
    try {
      final info = await AppUpdateChecker().consultar();
      if (!mounted) return;
      if (info == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo consultar GitHub. Probá más tarde.',
            ),
          ),
        );
        return;
      }
      if (!info.hayNueva) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Estás al día (${info.currentVersion}).'),
          ),
        );
        return;
      }
      await mostrarDialogoActualizacion(context, info);
    } finally {
      if (mounted) setState(() => _buscandoUpdate = false);
    }
  }

  Future<void> _cambiarPin() async {
    final actual = _pinActualCtrl.text.trim();
    final nuevo = _pinNuevoCtrl.text.trim();
    final confirmar = _pinConfirmCtrl.text.trim();
    if (actual.isEmpty || nuevo.isEmpty || confirmar.isEmpty) {
      setState(() {
        _pinError = 'Completá todos los campos.';
        _pinSuccess = null;
      });
      return;
    }
    if (nuevo != confirmar) {
      setState(() {
        _pinError = 'El PIN nuevo y la confirmación no coinciden.';
        _pinSuccess = null;
      });
      return;
    }
    setState(() {
      _pinLoading = true;
      _pinError = null;
      _pinSuccess = null;
    });
    final error = await ref
        .read(adminAuthProvider.notifier)
        .changePin(actual, nuevo);
    if (mounted) {
      setState(() {
        _pinLoading = false;
        if (error != null) {
          _pinError = error;
        } else {
          _pinSuccess = '✅ PIN actualizado correctamente.';
          _pinActualCtrl.clear();
          _pinNuevoCtrl.clear();
          _pinConfirmCtrl.clear();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const gold = Color(0xFFD4AF37);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141414) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      // El margen va adentro de lo que se desliza (2-dic-2026): en la tele, el puntero del
      // control contra el borde de abajo cae sobre la hoja que baja, no sobre un margen quieto
      // (con una versión anterior a la 6.9.10 no bajaba hasta BUSCAR ACTUALIZACIÓN).
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 32,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'CONFIGURACIÓN',
              style: GoogleFonts.oswald(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
                color: gold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Sistema Operativo Jr. Eventos',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
            const SizedBox(height: 28),

            // ── PIN ────────────────────────────────────────────────────────
            _sectionHeader('🔐  SEGURIDAD — PIN MAESTRO', isDark),
            const SizedBox(height: 12),
            if (_pinError != null)
              _statusMsg(_pinError!, Colors.redAccent, Icons.error_outline),
            if (_pinSuccess != null)
              _statusMsg(
                _pinSuccess!,
                Colors.greenAccent,
                Icons.check_circle_outline,
              ),
            TextField(
              controller: _pinActualCtrl,
              decoration: const InputDecoration(
                labelText: 'PIN actual',
                prefixIcon: Icon(Icons.lock_outline),
              ),
              obscureText: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pinNuevoCtrl,
              decoration: const InputDecoration(
                labelText: 'Nuevo PIN',
                prefixIcon: Icon(Icons.key_rounded),
              ),
              obscureText: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pinConfirmCtrl,
              decoration: const InputDecoration(
                labelText: 'Confirmar nuevo PIN',
                prefixIcon: Icon(Icons.key_off_outlined),
              ),
              obscureText: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _cambiarPin(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _pinLoading ? null : _cambiarPin,
                icon: _pinLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text(
                  'ACTUALIZAR PIN',
                  style: TextStyle(fontWeight: FontWeight.w900),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 32),
            _sectionHeader('ℹ️  ACERCA DE', isDark),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: gold.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Junior Eventos',
                    style: GoogleFonts.oswald(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                      color: gold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Sistema de gestión operativa para eventos.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Versión ${widget.appVersionDisplay}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                  ),
                  if (AppUpdateChecker.habilitado) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 42,
                      child: OutlinedButton.icon(
                        onPressed: _buscandoUpdate ? null : _buscarActualizacion,
                        icon: _buscandoUpdate
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.system_update_alt_rounded, size: 18),
                        label: const Text(
                          'BUSCAR ACTUALIZACIÓN',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    'LM · ${DateTime.now().year}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String text, bool isDark) => Text(
    text,
    style: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w900,
      letterSpacing: 1.2,
      color: isDark ? Colors.white54 : Colors.black45,
    ),
  );

  Widget _statusMsg(String msg, Color color, IconData icon) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Row(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 8),
        Expanded(
          child: Text(msg, style: TextStyle(color: color, fontSize: 12.5)),
        ),
      ],
    ),
  );
}
