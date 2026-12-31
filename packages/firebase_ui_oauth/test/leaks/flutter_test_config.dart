// m72: leak tracking for the tests in this folder, with nothing ignored, so a
// controller, focus node, recogniser or flow that is never disposed fails.
import 'dart:async';

import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LeakTesting.enable();
  await testMain();
}
