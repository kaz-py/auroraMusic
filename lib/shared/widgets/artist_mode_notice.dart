import 'dart:async';

import 'package:flutter/material.dart';

/// "No lyrics" notice: shown for a few seconds and then fades out by itself.
class LyricsFadingNotice extends StatefulWidget {
  const LyricsFadingNotice({
    super.key,
    required this.label,
    required this.style,
  });

  final String label;
  final TextStyle style;

  @override
  State<LyricsFadingNotice> createState() => _LyricsFadingNoticeState();
}

class _LyricsFadingNoticeState extends State<LyricsFadingNotice> {
  bool _visible = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _visible ? 1 : 0,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 400),
    child: Text(widget.label, textAlign: TextAlign.center, style: widget.style),
  );
}
