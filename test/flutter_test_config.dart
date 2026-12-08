import 'dart:async';

import 'package:aurora_music/bridge/frb_generated.dart';
import 'package:aurora_music/core/feature_flags.dart';

/// Loads the Rust engine once per test file. Requires it to be built first:
/// `cargo build --release --manifest-path rust/Cargo.toml`.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await RustLib.init();
  // Production now enables the cloud by default; tests for friends, account
  // and online Jam force it on even when this build has no credentials.
  cloudServicesOverride = true;
  await testMain();
}
