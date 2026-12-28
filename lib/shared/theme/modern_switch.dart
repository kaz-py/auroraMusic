import 'package:flutter/material.dart';

import 'package:aurora_music/shared/theme/modern_cristal.dart';

const _switchWidth = 48.0;
const _switchHeight = 28.0;
const _switchKnob = 22.0;
const _switchInset = 3.0;
const _switchDuration = Duration(milliseconds: 150);

/// Thin-outline switch of the Modern theme (no fill).
class ModernSwitch extends StatelessWidget {
  const ModernSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = Cristal.of(context);
    return Semantics(
      toggled: value,
      label: label,
      child: ExcludeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(_switchHeight / 2),
          onTap: () => onChanged(!value),
          child: AnimatedContainer(
            duration: _switchDuration,
            width: _switchWidth,
            height: _switchHeight,
            padding: const EdgeInsets.all(_switchInset),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_switchHeight / 2),
              border: Border.all(color: value ? c.accent : c.border),
            ),
            child: AnimatedAlign(
              duration: _switchDuration,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: _switchKnob,
                height: _switchKnob,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value ? c.accent : c.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
