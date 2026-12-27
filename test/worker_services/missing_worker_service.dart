import 'package:squadron/squadron.dart';

import '../src/test_context.dart';

base class MissingWorker extends Worker {
  MissingWorker._(
    super.entryPoint,
    PlatformThreadHook? hook,
    ConcurrencySettings? concurrencySettings,
  ) : super(
          threadHook: hook,
          concurrencySettings: concurrencySettings,
        );

  MissingWorker(
    TestContext context, [
    PlatformThreadHook? hook,
    ConcurrencySettings? concurrencySettings,
  ]) : this._(
          context.entryPoints.missingWorker!,
          hook,
          concurrencySettings,
        );
}
