import 'package:flutter/widgets.dart';

/// Lets a Modern page shown in place of another one offer a way back.
class ModernBackScope extends InheritedWidget {
  const ModernBackScope({
    super.key,
    required this.onBack,
    required super.child,
  });

  final VoidCallback onBack;

  static VoidCallback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ModernBackScope>()?.onBack;

  @override
  bool updateShouldNotify(ModernBackScope old) => old.onBack != onBack;
}
