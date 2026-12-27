import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:aurora_music/core/models.dart';

/// Links only the names, not adjacent queue, album or download metadata.
class ArtistText extends StatefulWidget {
  const ArtistText(
    this.artist, {
    super.key,
    required this.onOpen,
    this.label,
    this.style,
    this.maxLines = 1,
    this.inline = false,
  });

  final String artist;
  final ValueChanged<String>? onOpen;
  final String? label;
  final TextStyle? style;
  final int maxLines;

  /// In a song row, keep the original line height and leave the row tappable.
  final bool inline;

  @override
  State<ArtistText> createState() => _ArtistTextState();
}

class _ArtistTextState extends State<ArtistText> {
  final _links = <TapGestureRecognizer>[];
  TextSpan? _credit;

  @override
  void didUpdateWidget(ArtistText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artist != widget.artist || oldWidget.label != widget.label) {
      _clear();
    }
  }

  TextSpan _linkNames(String label) {
    final artist = widget.artist;
    final offset = label.indexOf(artist);
    final spans = <TextSpan>[];
    if (offset > 0) spans.add(TextSpan(text: label.substring(0, offset)));
    var start = 0;
    void addName(int end, int next) {
      final name = artist.substring(start, end).trim();
      final tap = TapGestureRecognizer()
        ..onTap = () => widget.onOpen?.call(name);
      _links.add(tap);
      spans.add(TextSpan(text: artist.substring(start, next), recognizer: tap));
      start = next;
    }

    for (final separator in artistSeparator.allMatches(artist)) {
      addName(separator.start, separator.end);
    }
    addName(artist.length, artist.length);
    final end = offset + artist.length;
    if (end < label.length) spans.add(TextSpan(text: label.substring(end)));
    return TextSpan(children: spans);
  }

  void _clear() {
    for (final link in _links) {
      link.dispose();
    }
    _links.clear();
    _credit = null;
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.label ?? widget.artist;
    final open = widget.onOpen;
    if (open == null ||
        widget.artist.trim().isEmpty ||
        !label.contains(widget.artist)) {
      return Text(
        label,
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }
    final text = Text.rich(
      _credit ??= _linkNames(label),
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: TextOverflow.ellipsis,
    );
    if (widget.inline) return text;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => open(widget.artist),
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: text,
          ),
        ),
      ),
    );
  }
}
