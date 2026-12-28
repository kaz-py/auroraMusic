import 'dart:async';

import 'package:flutter/material.dart';

import 'package:aurora_music/core/online_status.dart';

/// Ajustes → servicios en línea: usar el servidor (cuenta, amigos, Jam en línea)
/// o quedarse en modo local. Muestra si el servidor responde ahora.
class OnlineSettings extends StatelessWidget {
  const OnlineSettings({super.key, required this.status});

  final OnlineStatus status;

  String _text(OnlineStatus s) {
    if (!s.enabled) {
      return 'Los servicios en línea (cuenta, amigos y Jam por internet) '
          'están desactivados temporalmente. Todo lo demás sigue igual, '
          'incluida la Jam por red local (código QR) y la transferencia de '
          'biblioteca por QR.';
    }
    if (s.mode == OnlineMode.off) {
      return 'Modo local: Aurora no contacta con el servidor. La Jam por red '
          'local (código QR) sigue funcionando.';
    }
    return switch (s.lastKnown) {
      true =>
        'El servidor responde. Cuenta, amigos y Jam en línea disponibles.',
      false =>
        'El servidor no responde (pausado o sin conexión). Aurora usa el '
            'modo local y lo vuelve a probar sola cada pocos minutos.',
      null => 'Sin comprobar todavía.',
    };
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: status,
    builder: (context, _) {
      if (!status.enabled) {
        return Text(_text(status), key: const ValueKey('online-status'));
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const ValueKey('online-switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Usar servicios en línea'),
            subtitle: const Text(
              'Cuenta, amigos y Jam por internet (nube de Aurora). Si está '
              'apagado, o el servidor no responde, Aurora funciona igual en '
              'modo local.',
            ),
            value: status.mode == OnlineMode.auto,
            onChanged: (on) =>
                status.setMode(on ? OnlineMode.auto : OnlineMode.off),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              _text(status),
              key: const ValueKey('online-status'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (status.mode == OnlineMode.auto)
            Align(
              alignment: Alignment.centerLeft,
              child: _ServerCheckButton(status),
            ),
        ],
      );
    },
  );
}

enum _CheckPhase { ready, checking, online, unreachable, retry }

class _ServerCheckButton extends StatefulWidget {
  const _ServerCheckButton(this.status);

  final OnlineStatus status;

  @override
  State<_ServerCheckButton> createState() => _ServerCheckButtonState();
}

class _ServerCheckButtonState extends State<_ServerCheckButton> {
  bool _pressed = false;
  _CheckPhase _phase = _CheckPhase.ready;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  void _release(PointerEvent event) {
    if (_pressed) setState(() => _pressed = false);
  }

  Future<void> _check() async {
    if (_phase == _CheckPhase.checking) return;
    _reset?.cancel();
    setState(() => _phase = _CheckPhase.checking);
    final ok = await widget.status.available(force: true);
    if (!mounted) return;
    setState(() => _phase = ok ? _CheckPhase.online : _CheckPhase.unreachable);
    _reset = Timer(const Duration(milliseconds: 1600), () {
      setState(() => _phase = ok ? _CheckPhase.ready : _CheckPhase.retry);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : const Duration(milliseconds: 160);
    final phase = _phase == _CheckPhase.retry && widget.status.lastKnown == true
        ? _CheckPhase.ready
        : _phase;
    final busy = phase == _CheckPhase.checking;
    final (label, icon) = switch (phase) {
      _CheckPhase.ready => ('Comprobar ahora', Icons.refresh_rounded),
      _CheckPhase.checking => ('Comprobando…', Icons.hourglass_top_rounded),
      _CheckPhase.online => (
        'Servidor en línea',
        Icons.check_circle_outline_rounded,
      ),
      _CheckPhase.unreachable => ('Sin respuesta', Icons.error_outline_rounded),
      _CheckPhase.retry => ('Reintentar', Icons.refresh_rounded),
    };
    final ink = switch (phase) {
      _CheckPhase.online =>
        theme.brightness == Brightness.dark
            ? const Color(0xff84e3bb)
            : const Color(0xff156445),
      _CheckPhase.unreachable || _CheckPhase.retry => colors.error,
      _ => colors.primary,
    };
    return Listener(
      onPointerDown: still || busy
          ? null
          : (_) => setState(() => _pressed = true),
      onPointerUp: _release,
      onPointerCancel: _release,
      child: AnimatedScale(
        scale: _pressed && !still ? .965 : 1,
        duration: still ? Duration.zero : const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: SizedBox(
          width: 72 + MediaQuery.textScalerOf(context).scale(150),
          child: TextButton(
            key: const ValueKey('online-check'),
            onPressed: busy ? null : _check,
            style: ButtonStyle(
              animationDuration: duration,
              minimumSize: const WidgetStatePropertyAll(Size(0, 50)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              foregroundColor: WidgetStatePropertyAll(ink),
              backgroundColor: WidgetStatePropertyAll(
                ink.withValues(alpha: .1),
              ),
              side: WidgetStatePropertyAll(
                BorderSide(color: ink.withValues(alpha: .4)),
              ),
              overlayColor: WidgetStatePropertyAll(ink.withValues(alpha: .14)),
              splashFactory: still
                  ? NoSplash.splashFactory
                  : InkRipple.splashFactory,
            ),
            child: Semantics(
              liveRegion: true,
              label: label,
              excludeSemantics: true,
              child: AnimatedSwitcher(
                duration: duration,
                child: Row(
                  key: ValueKey(phase),
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (busy && !still)
                      SizedBox.square(
                        dimension: 19,
                        child: CircularProgressIndicator(
                          color: ink,
                          strokeWidth: 2.4,
                          strokeCap: StrokeCap.round,
                        ),
                      )
                    else
                      Icon(icon, color: ink, size: 22),
                    const SizedBox(width: 9),
                    Flexible(child: Text(label, textAlign: TextAlign.center)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
