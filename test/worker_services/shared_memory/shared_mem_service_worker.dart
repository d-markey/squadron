import 'dart:async';

import 'package:squadron/squadron.dart';

import '../../src/test_context.dart';
import 'shared_mem_service.dart';
import '../squadron_version.dart';

import '_stub.dart'
    if (dart.library.io) '_vm.dart'
    if (dart.library.html) '_web.dart'
    if (dart.library.js) '_web.dart'
    if (dart.library.js_interop) '_web.dart';

base class SharedMemWorkerPool extends WorkerPool<SharedMemWorker>
    with PoolVersion<SharedMemWorker>
    implements SharedMemoryService {
  SharedMemWorkerPool(
    TestContext context, [
    ConcurrencySettings concurrencySettings =
        ConcurrencySettings.threeCpuThreads,
    ExceptionManager? exceptionManager,
  ]) : super(
          (exceptionManager, cancelationTokenManager) => SharedMemWorker(
            context,
            exceptionManager,
            cancelationTokenManager,
          ),
          concurrencySettings: concurrencySettings,
          exceptionManager: exceptionManager,
        );

  @override
  Future<bool> flip(SharedMem? sm) => execute((w) async => w.flip(sm));

  @override
  Future<bool> check(Object? handle) => execute((w) async => w.check(handle));
}

base class SharedMemWorker extends Worker
    with WorkerVersion
    implements SharedMemoryService {
  SharedMemWorker(
    TestContext context, [
    ExceptionManager? exceptionManager,
    CancelationTokenManager? cancelationTokenManager,
  ]) : super(
          context.entryPoints.sharedMemory!,
          exceptionManager: exceptionManager,
          cancelationTokenManager: cancelationTokenManager,
        );

  @override
  List? getStartArgs() => null;

  @override
  FutureOr<bool> flip(SharedMem? sm) =>
      send(SharedMemoryService.flipCommand, args: [sm?.serialize()])
          .then(_toBool);

  @override
  FutureOr<bool> check(Object? handle) =>
      send(SharedMemoryService.checkCommand, args: [handle]).then(_toBool);

  static final _toBool = squadron.converter.value<bool>();
}
