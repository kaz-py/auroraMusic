import 'package:flutter/material.dart';

class GreetingArt extends StatelessWidget {
  const GreetingArt({super.key, required this.asset, required this.child});
  final String asset;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final stack = box.maxWidth < 540;
      final width = (box.maxWidth * (stack ? .62 : .34)).clamp(
        0.0,
        stack ? 188.0 : 310.0,
      );
      final image = Image.asset(
        asset,
        width: width,
        height: width / 2,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(1, 1200),
      );
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            child,
            Align(alignment: Alignment.centerRight, child: image),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: child),
          image,
        ],
      );
    },
  );
}
