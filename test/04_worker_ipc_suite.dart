// ignore_for_file: file_names

@TestOn('vm')
library;

import 'dart:async';

import 'package:coverage/coverage.dart';
import 'package:test/test.dart';

import 'src/test_context.dart';
import 'test_ipc_entry_point.dart';
import 'worker_services/hello_world_service_worker.dart';

Future<void> main() => TestContext.run(execute);

const testScript = '04_worker_ipc_suite.dart';

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- WORKER IPC (PROCESS)', () {
      Resolver? resolver;
      final coverableLineCache = <String, Set<int>>{};

      setUpAll(() async {
        resolver = await Resolver.create();
      });
      tearDownAll(() {
        resolver = null;
      });

      tc.test('- HelloWorldWorker with ipcDartEntryPoint', () async {
        final testEntryPoint =
            TestIpcEntryPoint.from(tc.entryPoints.helloWorld!);

        final worker = HelloWorldWorker(testEntryPoint);
        await worker.start();

        expect(worker.isConnected, isTrue);

        final greeting = await worker.sayHello('Squadron');
        expect(greeting, contains('Hello, Squadron from process'));

        final defaultGreeting = await worker.sayHello(null);
        expect(defaultGreeting, contains('Hello, World from process'));

        Map<String, dynamic>? hitmap;
        final hitmapFuture = testEntryPoint
            .collectCoverage(coverableLineCache)
            .then((hm) => hitmap = hm);

        worker.stop();
        expect(worker.isConnected, isFalse);

        await hitmapFuture;
        final hm = await HitMap.parseJson(hitmap!['coverage']);
        print(hm.formatLcov(resolver!));
        print('failed: ${resolver!.failed}');
      });

      tc.test('- HelloWorldWorker delay option', () async {
        final testEntryPoint =
            TestIpcEntryPoint.from(tc.entryPoints.helloWorld!);

        final worker = HelloWorldWorker(testEntryPoint);
        await worker.start();

        final start = DateTime.now();
        final res =
            await worker.sayHello('IPC Test', delayInSec: 1, echo: false);
        final elapsed = DateTime.now().difference(start);

        expect(res, contains('Hello, IPC Test from process'));
        expect(elapsed.inMilliseconds, greaterThanOrEqualTo(900));

        Map<String, dynamic>? hitmap;
        final hitmapFuture = testEntryPoint
            .collectCoverage(coverableLineCache)
            .then((hm) => hitmap = hm);

        worker.stop();
        expect(worker.isConnected, isFalse);

        await hitmapFuture;
        print('hitmap -> $hitmap');
        final hm = await HitMap.parseJson(hitmap!['coverage']);
        print('lcov -> ${hm.formatLcov(resolver!)}');
        print('failed: ${resolver!.failed}');
      });
    }, skip: !tc.runnerPlatform.isVm);
  });
}
