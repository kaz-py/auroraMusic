import 'package:flutter_test/flutter_test.dart';

import 'package:aurora_music/features/shell/presentation/shell_history.dart';

void main() {
  test('back and forward walk the visited sections', () {
    final h = ShellNavigationHistory();
    expect(h.canGoBack, isFalse);
    expect(h.canGoForward, isFalse);
    h.record(0); // 0 -> 1
    h.record(1); // 1 -> 2
    expect(h.canGoBack, isTrue);
    expect(h.goBack(2), 1);
    expect(h.canGoForward, isTrue);
    expect(h.goBack(1), 0);
    expect(h.goBack(0), isNull);
    expect(h.goForward(0), 1);
    expect(h.goForward(1), 2);
    expect(h.goForward(2), isNull);
    expect(h.canGoBack, isTrue);
  });

  test('a new navigation clears the forward stack', () {
    final h = ShellNavigationHistory()..record(0);
    expect(h.goBack(1), 0);
    expect(h.canGoForward, isTrue);
    h.record(0);
    expect(h.canGoForward, isFalse);
  });

  test('history is capped and clear forgets both stacks', () {
    final h = ShellNavigationHistory();
    for (var i = 0; i < ShellNavigationHistory.maxEntries + 5; i++) {
      h.record(i);
    }
    var steps = 0;
    var at = 99;
    for (var p = h.goBack(at); p != null; p = h.goBack(at)) {
      at = p;
      steps++;
    }
    expect(steps, ShellNavigationHistory.maxEntries);
    h.clear();
    expect(h.canGoBack, isFalse);
    expect(h.canGoForward, isFalse);
  });
}
