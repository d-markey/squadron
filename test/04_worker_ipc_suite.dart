// ignore_for_file: file_names

@TestOn('vm')
library;

import 'dart:async';

import 'package:test/test.dart';

import 'src/test_context.dart';
import 'test_ipc_entry_point.dart';
import 'worker_services/hello_world_service_worker.dart';

Future<void> main() => TestContext.run(execute);

const testScript = '04_worker_ipc_suite.dart';

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- WORKER IPC (PROCESS)', () {
      final testEntryPoint = tc.entryPoints.helloWorld as TestIpcEntryPoint;
      HelloWorldWorker? service;

      setUpAll(() async {
        final worker = HelloWorldWorker(testEntryPoint);
        await worker.start();
        expect(worker.isConnected, isTrue);
        service = worker;
      });

      tearDownAll(() async {
        final worker = service;
        if (worker != null) {
          service = null;
          try {
            final lcovFuture = testEntryPoint.collectCoverage();
            worker.stop();
            expect(worker.isConnected, isFalse);
            await lcovFuture;
          } finally {
            worker.terminate();
          }
        }
      });

      tc.test('- HelloWorldWorker with ipcDartEntryPoint', () async {
        final greeting = await service!.sayHello('Squadron');
        expect(greeting, contains('Hello, Squadron from process'));

        final defaultGreeting = await service?.sayHello(null);
        expect(defaultGreeting, contains('Hello, World from process'));
      }, timeout: Timeout.none);

      tc.test('- HelloWorldWorker delay option', () async {
        final start = DateTime.now();
        final res =
            await service!.sayHello('IPC Test', delayInSec: 1, echo: false);
        final elapsed = DateTime.now().difference(start);

        expect(res, contains('Hello, IPC Test from process'));
        expect(elapsed.inMilliseconds, greaterThanOrEqualTo(900));
      }, timeout: Timeout.none);

      tc.test('- Streaming HelloWorldWorker with ipcDartEntryPoint', () async {
        final streamValues = await service!
            .sayHellos(const ['Alice', 'Bob', 'Charlie', 'Duke'])
            .take(3)
            .toList();

        expect(streamValues, hasLength(3));
      }, timeout: Timeout.none);
    }, skip: !tc.runnerPlatform.isVm);
  });
}
