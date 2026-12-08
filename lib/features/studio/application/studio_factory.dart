import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/studio/application/studio_controller.dart';
import 'package:aurora_music/features/studio/data/rust_mixer_backend.dart';

/// Composition root for the Studio screen.
///
/// Kept out of `AppController` on purpose: the mixer only exists on desktop and
/// should not be constructed until the user opens the page.
StudioController createStudioController(AppController app) => StudioController(
  backend: RustMixerBackend(source: app.source),
  pauseMainPlayer: app.pausePlayback,
  outputDirectory: Directory(p.join(app.supportDirectory.path, 'studio')),
);
