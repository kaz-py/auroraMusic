import 'package:flutter/foundation.dart';

/// Services that depend on the cloud backend: account and cloud sync, friends
/// and online Jam. Enabled by default; a build without the `--dart-define`
/// credentials reports a clear message and Aurora keeps working locally,
/// including LAN Jam (QR) and library transfer by QR.
const bool kCloudEnabled = true;

bool? _testOverride;

/// What the application uses: [kCloudEnabled], except in tests.
bool get cloudServicesEnabled => _testOverride ?? kCloudEnabled;

/// Test-only override of the switch (`null` = the real value).
@visibleForTesting
set cloudServicesOverride(bool? value) => _testOverride = value;
