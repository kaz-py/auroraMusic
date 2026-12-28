import 'package:flutter/material.dart';
import 'package:aurora_music/app/app_controller.dart';

class ListenClaim {
  ListenClaim(this.context, this.controller) {
    controller.listenClaim.addListener(_schedule);
    _schedule();
  }

  final BuildContext context;
  final AppController controller;
  bool _showing = false;

  void dispose() => controller.listenClaim.removeListener(_schedule);

  void _schedule() {
    if (_showing || controller.listenClaim.value == null) return;
    _showing = true;
    WidgetsBinding.instance.endOfFrame.then((_) async {
      var retry = false;
      final context = this.context;
      while (true) {
        final request = controller.listenClaim.value;
        if (request == null || !context.mounted) break;
        final accept = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            title: Text('${request.name}: ${request.count} escuchas'),
            content: Text(
              retry
                  ? 'No se pudieron incorporar las escuchas. Siguen en este dispositivo.'
                  : '¿Quieres incorporar las escuchas de este dispositivo a tu cuenta?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Mantener en este dispositivo'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(retry ? 'Reintentar' : 'Incorporar'),
              ),
            ],
          ),
        );
        if (!context.mounted) break;
        retry = false;
        if (controller.listenClaim.value != request) continue;
        if (accept == true && controller.accounts?.profile?.id == request.uid) {
          try {
            controller.database.claimAnonymousListens(request.uid);
          } catch (_) {
            retry = true;
            continue;
          }
        }
        controller.listenClaim.value = null;
      }
      _showing = false;
    });
  }
}
