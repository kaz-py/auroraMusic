import 'package:flutter/material.dart';
import 'package:aurora_music/core/models.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';
import 'package:aurora_music/features/jam/application/jam_models.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/modern_widgets.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:aurora_music/shared/widgets/undo_snackbar.dart';
import 'package:aurora_music/features/jam/presentation/jam_widgets.dart';

/// Converts a wire track to the local [Track] model used by artwork widgets.
Track jamTrackAsTrack(JamTrack t) => Track(
  id: t.key,
  title: t.title,
  artist: t.artist,
  artworkUrl: t.artworkUrl,
  duration: Duration(milliseconds: t.durationMs),
);

/// Section title with the typography of the active theme.
Widget jamSectionTitle(BuildContext context, String text, {Widget? trailing}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: isSlush(context)
                  ? Theme.of(context).textTheme.titleLarge
                  : isBrasa(context)
                  ? const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)
                  : isModern(context)
                  ? const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.18,
                    )
                  : const TextStyle(
                      fontFamily: 'Newsreader',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
            ),
          ),
          ?trailing,
        ],
      ),
    );

/// Slush invitation code: a control pill with tabular figures.
class JamCodeBadge extends StatelessWidget {
  const JamCodeBadge(this.code, {super.key});
  final String code;
  @override
  Widget build(BuildContext context) {
    final p = context.slush;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: p.paper,
        shape: StadiumBorder(side: p.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: SelectableText(
          code,
          style: jamCodeStyle(14, color: p.ink, spacing: 2),
        ),
      ),
    );
  }
}

/// "Added by" / "Suggested for" caption with the participant avatar.
class JamAddedBy extends StatelessWidget {
  const JamAddedBy({super.key, required this.controller, required this.entry});
  final JamController controller;
  final JamQueueEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = controller.service;
    final suggested = entry.suggestedFor != null;
    final who = s.participantName(
      suggested ? entry.suggestedFor! : entry.addedBy,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        JamAvatar(
          name: who,
          size: 20,
          image: controller.avatarOf(
            suggested ? entry.suggestedFor! : entry.addedBy,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            suggested ? 'Sugerida para $who' : 'Añadida por $who',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: isSlush(context) ? 12 : 11),
          ),
        ),
        if (suggested) ...[
          const SizedBox(width: 4),
          const Icon(Icons.auto_awesome, size: 12),
        ],
      ],
    );
  }
}

/// Notice box shared by the Jam panel and the add sheet.
Widget jamNotice(
  BuildContext context,
  String message,
  IconData icon, {
  Widget? action,
}) {
  final modern = isModern(context);
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: isSlush(context)
          ? Slush.yellow
          : modern
          ? Tracky.butter
          : Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(
        isBrasa(context)
            ? 6
            : isSlush(context)
            ? SlushRadius.r16
            : modern
            ? 16
            : 12,
      ),
      border: isSlush(context)
          ? Border.fromBorderSide(context.slush.borderSoft)
          : null,
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(
        color: isSlush(context)
            ? Slush.ink
            : modern
            ? Tracky.navy
            : null,
      ),
      child: IconTheme.merge(
        data: IconThemeData(
          color: isSlush(context)
              ? Slush.ink
              : modern
              ? Tracky.navy
              : null,
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(icon, size: 22),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Text(message),
            ),
            ?action,
          ],
        ),
      ),
    ),
  );
}

/// Runs a Jam action and reports failures with the shared undo snack bar.
Future<void> jamGuard(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } on JamException catch (failure) {
    if (context.mounted) jamSay(context, failure.message);
  } catch (_) {
    if (context.mounted) {
      jamSay(context, 'No se pudo completar la acción. Inténtalo de nuevo.');
    }
  }
}

void jamSay(BuildContext context, String text) {
  showUndoSnackBar(ScaffoldMessenger.maybeOf(context), Text(text));
}

/// Confirmation dialog; resolves to true when the user accepts [action].
Future<bool> jamConfirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
