import 'package:flutter/widgets.dart';

/// Marks a mini player that floats over the page, so extras that would
/// otherwise take page height (the up-next capsules) can be drawn.
class FloatingPlayerScope extends InheritedWidget {
  const FloatingPlayerScope({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FloatingPlayerScope>() != null;

  @override
  bool updateShouldNotify(FloatingPlayerScope oldWidget) => false;
}
