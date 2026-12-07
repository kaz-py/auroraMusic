import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/controller_harness.dart';

void main() {
  test(
    'session import copies privately, replaces and clears without deleting the original',
    () async {
      final controller = await createTestController();
      addTearDown(() => closeTestController(controller));
      final original = File('${controller.supportDirectory.path}/original.txt');
      await original.writeAsString(
        '# Netscape HTTP Cookie File\n.youtube.com\tTRUE\t/\tTRUE\t0\tSID\ttest-value\n',
      );
      await controller.configureYouTubeSession(original);
      final firstCopy = File(controller.source.cookieFile!);
      expect(firstCopy.path, isNot(original.path));
      expect(await firstCopy.readAsString(), await original.readAsString());
      await controller.configureYouTubeSession(original);
      expect(await firstCopy.exists(), isFalse);
      final secondCopy = File(controller.source.cookieFile!);
      await controller.clearYouTubeSession();
      expect(controller.hasYouTubeSession, isFalse);
      expect(await secondCopy.exists(), isFalse);
      expect(await original.exists(), isTrue);
    },
  );

  test(
    'failed session validation preserves the previous session and cleans the rejected copy',
    () async {
      final source = FakeSource();
      final controller = await createTestController(source: source);
      addTearDown(() => closeTestController(controller));
      final original = File('${controller.supportDirectory.path}/original.txt');
      await original.writeAsString('test session');
      await controller.configureYouTubeSession(original);
      final previous = source.cookieFile;
      source.cookieError = ArgumentError('Invalid cookie format');
      await controller.configureYouTubeSession(original);
      expect(source.cookieFile, previous);
      expect(
        await Directory(
          '${controller.supportDirectory.path}/session',
        ).list().length,
        1,
      );
      expect(controller.sessionBusy, isFalse);
      expect(controller.error, contains('Invalid cookie format'));
      // An old preference must never cause removal of a user-owned file.
      source.cookieFile = original.path;
      await controller.clearYouTubeSession();
      expect(await original.exists(), isTrue);
    },
  );
}
