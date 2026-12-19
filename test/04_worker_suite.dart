// ignore_for_file: file_names

import 'dart:async';
import 'dart:typed_data';

import 'package:logger/web.dart';
import 'package:squadron/squadron.dart';
import 'package:test/test.dart';

import 'src/memory_logger.dart';
import 'src/test_context.dart';
import 'src/utils.dart';
import 'test_delay.dart';
import 'test_extensions.dart';
import 'worker_services/fraction.dart';
import 'worker_services/installable_service_worker.dart';
import 'worker_services/test_service_worker.dart';

Future<void> main() => TestContext.run(execute);

const testScript = '04_worker_suite.dart';

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- SQUADRON PLATFORM TYPES', () {
      tc.test('- VM', () {
        expect(Squadron.platformType.isVm, isTrue);
        expect(Squadron.platformType.isJs, isFalse);
        expect(Squadron.platformType.isWasm, isFalse);
        expect(Squadron.platformType.isWeb, isFalse);
      }, skip: !tc.runnerPlatform.isVm);

      tc.test('- JS', () {
        expect(Squadron.platformType.isVm, isFalse);
        expect(Squadron.platformType.isJs, isTrue);
        expect(Squadron.platformType.isWasm, isFalse);
        expect(Squadron.platformType.isWeb, isTrue);
      }, skip: !tc.runnerPlatform.isJs);

      tc.test('- WASM', () {
        expect(Squadron.platformType.isVm, isFalse);
        expect(Squadron.platformType.isJs, isFalse);
        expect(Squadron.platformType.isWasm, isTrue);
        expect(Squadron.platformType.isWeb, isTrue);
      }, skip: !tc.runnerPlatform.isWasm);

      tc.test('- Web', () {
        expect(Squadron.platformType.isVm, isFalse);
        expect(Squadron.platformType.isWeb, isTrue);
      }, skip: !tc.runnerPlatform.isWeb);

      tc.test('- Parsing', () {
        final tryParse = SquadronPlatformType.tryParse;
        expect(tryParse('DART VM'), SquadronPlatformType.vm);
        expect(tryParse('JAVASCRIPT'), SquadronPlatformType.js);
        expect(tryParse('WEB ASSEMBLY'), SquadronPlatformType.wasm);
        expect(tryParse('UNKNOWN'), SquadronPlatformType.unknown);
        expect(tryParse('UNDEFINED'), isNull);
      });
    });

    tc.group('- SQUADRON CHANNEL TYPES', () {
      tc.test('- INPROC', () {
        expect(Squadron.channelType.isInProc, isTrue);
        expect(Squadron.channelType.isIpc, isFalse);
        expect(Squadron.channelType.isJs, isFalse);
        expect(Squadron.channelType.isWasm, isFalse);

        expect(Squadron.channelType.isVm, isTrue);
        expect(Squadron.channelType.isJs, isFalse);
        expect(Squadron.channelType.isWasm, isFalse);

        expect(Squadron.channelType.platform.isVm, isTrue);
        expect(Squadron.channelType.platform.isJs, isFalse);
        expect(Squadron.channelType.platform.isWasm, isFalse);
      }, skip: !tc.runnerPlatform.isVm);

      tc.test('- JS', () {
        expect(Squadron.channelType.isInProc, isFalse);
        expect(Squadron.channelType.isIpc, isFalse);
        expect(Squadron.channelType.isJs, isTrue);
        expect(Squadron.channelType.isWasm, isFalse);

        expect(Squadron.channelType.isVm, isFalse);
        expect(Squadron.channelType.isJs, isTrue);
        expect(Squadron.channelType.isWasm, isFalse);

        expect(Squadron.channelType.platform.isVm, isFalse);
        expect(Squadron.channelType.platform.isJs, isTrue);
        expect(Squadron.channelType.platform.isWasm, isFalse);
      }, skip: !tc.runnerPlatform.isJs);

      tc.test('- WASM', () {
        expect(Squadron.channelType.isInProc, isFalse);
        expect(Squadron.channelType.isIpc, isFalse);
        expect(Squadron.channelType.isJs, isFalse);
        expect(Squadron.channelType.isWasm, isTrue);

        expect(Squadron.channelType.isVm, isFalse);
        expect(Squadron.channelType.isJs, isFalse);
        expect(Squadron.channelType.isWasm, isTrue);

        expect(Squadron.channelType.platform.isVm, isFalse);
        expect(Squadron.channelType.platform.isJs, isFalse);
        expect(Squadron.channelType.platform.isWasm, isTrue);
      }, skip: !tc.runnerPlatform.isWasm);

      tc.test('- Web', () {
        expect(Squadron.channelType.isVm, isFalse);
        expect(Squadron.channelType.isWeb, isTrue);

        expect(Squadron.channelType.platform.isVm, isFalse);
        expect(Squadron.channelType.platform.isWeb, isTrue);
      }, skip: !tc.runnerPlatform.isWeb);
    });

    tc.group('- TARGET CHANNELS', () {
      tc.test('- All', () {
        expect(TargetChannels.all.hasInProc, isTrue);
        expect(TargetChannels.all.hasIpc, isFalse);
        expect(TargetChannels.all.hasVm, isTrue);
        expect(TargetChannels.all.hasJs, isTrue);
        expect(TargetChannels.all.hasWasm, isTrue);
        expect(TargetChannels.all.hasWeb, isTrue);
      });

      tc.test('- InProc', () {
        expect(TargetChannels.inProc.hasInProc, isTrue);
        expect(TargetChannels.inProc.hasIpc, isFalse);
        expect(TargetChannels.inProc.hasVm, isTrue);
        expect(TargetChannels.inProc.hasJs, isFalse);
        expect(TargetChannels.inProc.hasWasm, isFalse);
        expect(TargetChannels.inProc.hasWeb, isFalse);
      });

      tc.test('- IPC', () {
        expect(TargetChannels.ipc.hasInProc, isFalse);
        expect(TargetChannels.ipc.hasIpc, isTrue);
        expect(TargetChannels.ipc.hasVm, isTrue);
        expect(TargetChannels.ipc.hasJs, isFalse);
        expect(TargetChannels.ipc.hasWasm, isFalse);
        expect(TargetChannels.ipc.hasWeb, isFalse);
      });

      tc.test('- JS', () {
        expect(TargetChannels.js.hasInProc, isFalse);
        expect(TargetChannels.js.hasIpc, isFalse);
        expect(TargetChannels.js.hasVm, isFalse);
        expect(TargetChannels.js.hasJs, isTrue);
        expect(TargetChannels.js.hasWasm, isFalse);
        expect(TargetChannels.js.hasWeb, isTrue);
      });

      tc.test('- WASM', () {
        expect(TargetChannels.wasm.hasInProc, isFalse);
        expect(TargetChannels.wasm.hasIpc, isFalse);
        expect(TargetChannels.wasm.hasVm, isFalse);
        expect(TargetChannels.wasm.hasJs, isFalse);
        expect(TargetChannels.wasm.hasWasm, isTrue);
        expect(TargetChannels.wasm.hasWeb, isTrue);
      });

      tc.test('- Web', () {
        expect(TargetChannels.web.hasInProc, isFalse);
        expect(TargetChannels.web.hasIpc, isFalse);
        expect(TargetChannels.web.hasVm, isFalse);
        expect(TargetChannels.web.hasJs, isTrue);
        expect(TargetChannels.web.hasWasm, isTrue);
        expect(TargetChannels.web.hasWeb, isTrue);
      });
    });

    tc.group('- ANNOTATIONS', () {
      tc.test('- INPROC', () {
        expect(vmService.local, isFalse);
        expect(vmService.pool, isTrue);
        expect(vmService.targetChannels.hasInProc, isTrue);
        expect(vmService.targetChannels.hasIpc, isFalse);
        expect(vmService.targetChannels.hasJs, isFalse);
        expect(vmService.targetChannels.hasWasm, isFalse);
      });

      tc.test('- JS', () {
        final jsService = SquadronService(
            baseUrl: '~/', pool: true, targetChannels: TargetChannels.js);
        expect(jsService.baseUrl, '~/');
        expect(jsService.local, isFalse);
        expect(jsService.pool, isTrue);
        expect(jsService.targetChannels.hasInProc, isFalse);
        expect(jsService.targetChannels.hasIpc, isFalse);
        expect(jsService.targetChannels.hasJs, isTrue);
        expect(jsService.targetChannels.hasWasm, isFalse);
      });

      tc.test('- WASM', () {
        final wasmService = SquadronService(
            baseUrl: '~/', pool: true, targetChannels: TargetChannels.wasm);
        expect(wasmService.baseUrl, '~/');
        expect(wasmService.local, isFalse);
        expect(wasmService.pool, isTrue);
        expect(wasmService.targetChannels.hasInProc, isFalse);
        expect(wasmService.targetChannels.hasIpc, isFalse);
        expect(wasmService.targetChannels.hasJs, isFalse);
        expect(wasmService.targetChannels.hasWasm, isTrue);
      });

      tc.test('- WEB', () {
        final wasmService = SquadronService.web(baseUrl: '~/', pool: true);
        expect(wasmService.baseUrl, '~/');
        expect(wasmService.local, isFalse);
        expect(wasmService.pool, isTrue);
        expect(wasmService.targetChannels.hasInProc, isFalse);
        expect(wasmService.targetChannels.hasIpc, isFalse);
        expect(wasmService.targetChannels.hasJs, isTrue);
        expect(wasmService.targetChannels.hasWasm, isTrue);
      });

      tc.test('- ALL', () {
        final wasmService = SquadronService(baseUrl: '~/', pool: true);
        expect(wasmService.baseUrl, '~/');
        expect(wasmService.local, isFalse);
        expect(wasmService.pool, isTrue);
        expect(wasmService.targetChannels.hasInProc, isTrue);
        expect(wasmService.targetChannels.hasIpc, isFalse);
        expect(wasmService.targetChannels.hasJs, isTrue);
        expect(wasmService.targetChannels.hasWasm, isTrue);
      });

      tc.test('- ALL - no pool', () {
        final wasmService = SquadronService(baseUrl: '~/', pool: false);
        expect(wasmService.baseUrl, '~/');
        expect(wasmService.local, isFalse);
        expect(wasmService.pool, isFalse);
        expect(wasmService.targetChannels.hasInProc, isTrue);
        expect(wasmService.targetChannels.hasIpc, isFalse);
        expect(wasmService.targetChannels.hasJs, isTrue);
        expect(wasmService.targetChannels.hasWasm, isTrue);
      });
    });

    tc.group('- SQUADRON WORKER - START/STOP', () {
      tc.test('- Exception manager', () {
        final exceptionManager = ExceptionManager();
        final w = TestWorker(tc, exceptionManager: exceptionManager);
        assert(identical(w.exceptionManager, exceptionManager), isTrue);
      });

      tc.test(
          '- Start & stop',
          () => TestWorker(tc).runTest((w) async {
                expect(w.isConnected, isFalse);
                var stats = w.getStats();
                expect(stats.upTime, Duration.zero);
                expect(stats.idleTime, greaterThanOrEqualTo(Duration.zero));
                expect(stats.activeConnections, isZero);
                expect(stats.isStopped, isFalse);

                await w.start();
                expect(w.isConnected, isTrue);

                await TestDelay.pause(ticks: 1);
                stats = w.getStats();
                expect(stats.upTime, greaterThanOrEqualTo(TestDelay.tick));
                expect(stats.activeConnections, isZero);
                expect(stats.isStopped, isFalse);
                expect(stats.idleTime, lessThanOrEqualTo(stats.upTime));

                w.stop();
                stats = w.getStats();
                final upTime = stats.upTime;
                expect(stats.isStopped, isTrue);
                expect(w.isConnected, isFalse);
                expect(stats.activeConnections, isZero);
                expect(stats.upTime, greaterThan(Duration.zero));

                await TestDelay.pause(ticks: 1);
                stats = w.getStats();
                expect(stats.upTime, upTime);
                expect(stats.idleTime, greaterThanOrEqualTo(TestDelay.tick));
              }));

      tc.test(
          '- Start & terminate (sync)',
          () => TestWorker(tc).runTest((w) async {
                expect(w.isConnected, isFalse);
                var stats = w.getStats();
                expect(stats.upTime, Duration.zero);
                expect(stats.idleTime, greaterThanOrEqualTo(Duration.zero));
                expect(stats.activeConnections, isZero);
                expect(stats.isStopped, isFalse);

                await w.start();
                expect(w.isConnected, isTrue);

                await Future.delayed(TestDelay.tick);
                var upTime = w.upTime;
                expect(upTime, greaterThan(Duration.zero));

                await Future.delayed(TestDelay.tick);
                stats = w.getStats();
                expect(stats.upTime, greaterThanOrEqualTo(TestDelay.tick));
                expect(stats.idleTime, lessThanOrEqualTo(stats.upTime));
                expect(stats.activeConnections, isZero);
                expect(stats.isStopped, isFalse);

                // terminate in 2 ticks
                TestDelay.pause(
                    ticks: 2,
                    callback: () {
                      w.terminate();
                      stats = w.getStats();
                      expect(stats.activeConnections, isZero);
                      expect(stats.isStopped, isTrue);
                      expect(w.isConnected, isFalse);
                    });

                try {
                  // CPU run for 4 ticks
                  await w.cpu(ms: TestDelay.tick.inMilliseconds * 4);
                  throw unexpectedSuccess('cpu completed after termination');
                } on TaskTerminatedException {
                  // expected: the "cpu" task has been terminated
                }

                stats = w.getStats();
                upTime = stats.upTime;
                expect(stats.upTime, greaterThan(Duration.zero));
                expect(stats.activeConnections, isZero);

                await TestDelay.pause(ticks: 1);
                stats = w.getStats();
                expect(stats.upTime, upTime);
                expect(stats.idleTime, greaterThanOrEqualTo(TestDelay.tick));
                expect(stats.activeConnections, isZero);
              }));

      tc.test(
          '- Start & terminate (async)',
          () => TestWorker(tc).runTest((w) async {
                expect(w.isConnected, isFalse);
                var stats = w.getStats();
                expect(stats.upTime, Duration.zero);
                expect(stats.idleTime, greaterThanOrEqualTo(Duration.zero));
                expect(stats.activeConnections, isZero);
                expect(stats.isStopped, isFalse);

                await w.start();
                expect(w.isConnected, isTrue);

                await TestDelay.pause(ticks: 1);
                stats = w.getStats();
                expect(stats.upTime, greaterThanOrEqualTo(TestDelay.tick));
                expect(stats.idleTime, lessThanOrEqualTo(stats.upTime));
                expect(stats.activeConnections, isZero);
                expect(stats.isStopped, isFalse);

                // terminate in 2 ticks
                TestDelay.pause(
                    ticks: 2,
                    callback: () {
                      w.terminate();
                      stats = w.getStats();
                      expect(stats.activeConnections, isZero);
                      expect(stats.isStopped, isTrue);
                      expect(w.isConnected, isFalse);
                    });

                try {
                  // run for 3 ticks
                  await w.io(ms: TestDelay.tick.inMilliseconds * 3);
                  throw unexpectedSuccess('io completed after termination');
                } on TaskTerminatedException {
                  // expected: the "io" task has been terminated
                }

                stats = w.getStats();
                final savedUpTime = stats.upTime;
                expect(stats.upTime, greaterThan(Duration.zero));
                expect(stats.activeConnections, isZero);

                await TestDelay.pause(ticks: 1);
                stats = w.getStats();
                expect(stats.upTime, savedUpTime);
                expect(stats.idleTime, greaterThanOrEqualTo(TestDelay.tick));
                expect(stats.activeConnections, isZero);
              }));

      tc.test('- Hook installation', () async {
        String? status;
        void hook(PlatformThread pw) {
          status = 'hook called';
        }

        await TestWorker(tc, hook: hook).runTest((w) async {
          expect(status, isNull);
          await w.start();
          expect(status, matches('hook called'));
        });
      });

      tc.test(
          '- Service installation',
          () => InstallableWorker(tc).runTest((w) async {
                final logger = MemoryLogger();
                logger.level = Level.all;
                w.channelLogger = logger;
                await w.start();

                expect(await w.isInstalled(), isTrue);
                expect(await w.isUninstalled(), isFalse);

                // log forwarding is asynchronous, make sure they have time to arrive
                await Future.delayed(TestDelay.tick);
                expect(logger.logs, mentions('service installed'));
                expect(logger.logs, doesNotMention('intended failure'));

                // stopping the worker uninstalls the service
                w.stop();

                // log forwarding is asynchronous, make sure they have time to arrive
                await Future.delayed(TestDelay.tick);
                expect(logger.logs, mentions('service uninstalled'));
                expect(logger.logs, doesNotMention('intended failure'));
              }));

      tc.test(
          '- Cannot restart after stop',
          () => TestWorker(tc).runTest((w) async {
                expect(w.isStopped, isFalse);

                await Future.delayed(TestDelay.tick);

                w.stop();
                expect(w.isStopped, isTrue);

                await Future.delayed(TestDelay.tick);

                try {
                  final res = await w.start();
                  throw unexpectedSuccess('start()', res);
                } on WorkerException catch (ex) {
                  expect(ex, reports('worker is stopped'));
                }

                expect(w.activeConnections, isZero);
              }));
    });

    tc.group('- SQUADRON WORKER - NON-STREAMING', () {
      tc.test(
          '- Platform type',
          () => TestWorker(tc).startAndRunTest((w) async {
                // make sure platforms match with the test context
                expect(Squadron.platformType, tc.runnerPlatform);
                final workerPlatform = await w.getPlatformType();
                expect(workerPlatform, tc.workerPlatform);
                if (BuildOptions.isJs) {
                  expect(Squadron.platformType.isJs, isTrue);
                } else if (BuildOptions.isWasm) {
                  expect(Squadron.platformType.isWasm, isTrue);
                } else {
                  expect(Squadron.platformType.isVm, isTrue);
                }
              }));

      tc.test(
          '- Sending maps with BigInts',
          () => TestWorker(tc).startAndRunTest((w) async {
                final input = {
                  BigInt.one.toString(): BigInt.one,
                  BigInt.two.toString(): BigInt.two,
                };
                final res = await w.map(input);
                expect(res, {
                  BigInt.one: BigInt.one.toString(),
                  BigInt.two: BigInt.two.toString(),
                });
              }));

      tc.test(
          '- Sending sets with BigInts',
          () => TestWorker(tc).startAndRunTest((w) async {
                final input = {BigInt.one, BigInt.two};
                final res = await w.set(input);
                expect(res, {BigInt.two, BigInt.two * BigInt.two});
              }));

      tc.test(
          '- Sending TypedData - different instances',
          () => TestWorker(tc).startAndRunTest((w) async {
                final a = Uint32List.fromList([1, 2, 3]);
                final b = Uint32List.fromList([1, 2, 3]);
                final res = await w.checkBuffers(a, b);
                expect(res, isFalse);
              }));

      tc.test(
          '- Sending TypedData - same instances',
          () => TestWorker(tc).startAndRunTest((w) async {
                final a = Uint32List.fromList([1, 2, 3]);
                final res = await w.checkBuffers(a, a);
                if (tc.workerPlatform.isVm) {
                  expect(res, isFalse);
                } else if (tc.workerPlatform.isJs) {
                  // identity is retained when using JS worker
                  expect(res, isTrue);
                } else if (tc.workerPlatform.isWasm) {
                  expect(res, isFalse);
                }
              }));

      tc.test(
          '- Sending TypedData - same buffer',
          () => TestWorker(tc).startAndRunTest((w) async {
                final a = Float32List(8);
                final b = a.buffer.asUint8List();
                final res = await w.checkBuffers(a, b);
                if (tc.workerPlatform.isVm) {
                  expect(res, isFalse);
                } else if (tc.workerPlatform.isJs) {
                  if (tc.runnerPlatform.isJs) {
                    // identity is retained when using JS client + JS worker
                    expect(res, isTrue);
                  } else {
                    expect(res, isFalse);
                  }
                } else if (tc.workerPlatform.isWasm) {
                  expect(res, isFalse);
                }
              }));

      tc.test(
          '- Identity - different instances',
          () => TestWorker(tc).startAndRunTest((w) async {
                final a = Fraction(1, 2);
                final b = Fraction(1, 2);
                final res = await w.checkFractions(a, b);
                expect(res, isFalse);
              }));

      tc.test(
          '- Identity - same instances',
          () => TestWorker(tc).startAndRunTest((w) async {
                final a = Fraction(1, 2);
                final res = await w.checkFractions(a, a);
                expect(res, isTrue);
              }));

      tc.test(
          '- Sequential workloads',
          () => TestWorker(tc).startAndRunTest((w) async {
                var taskId = 0;
                final completedTasks = <int>[];

                Future $createTask(Duration duration) {
                  final id = ++taskId;
                  return w
                      .io(ms: duration.inMilliseconds)
                      .whenComplete(() => completedTasks.add(id));
                }

                var stats = w.getStats();
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, isZero);
                expect(stats.totalWorkload, isZero);

                // task #1
                await $createTask(TestDelay.tick);

                // #1 has completed --> 1 tick
                expect(completedTasks, contains(1));
                stats = w.getStats();
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, 1);
                expect(stats.totalWorkload, 1);

                // task #2
                final task = $createTask(TestDelay.tick * 3);

                // #2 is pending
                expect(completedTasks, unorderedEquals([1]));
                stats = w.getStats();
                expect(stats.workload, 1);
                expect(stats.maxWorkload, 1);
                expect(stats.totalWorkload, 1);

                await TestDelay.pause(ticks: 1);

                // 1 tick: #2 is still pending
                expect(completedTasks, unorderedEquals([1]));
                stats = w.getStats();
                expect(stats.workload, 1);
                expect(stats.maxWorkload, 1);
                expect(stats.totalWorkload, 1);

                await task;

                // #2 has completed --> 4 ticks
                expect(completedTasks, unorderedEquals([1, 2]));
                stats = w.getStats();
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, 1);
                expect(stats.totalWorkload, 2);

                // task #3
                await $createTask(TestDelay.tick);

                // #3 has completed --> 5 ticks
                expect(completedTasks, unorderedEquals([1, 2, 3]));
                stats = w.getStats();
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, 1);
                expect(stats.totalWorkload, 3);

                w.stop();

                stats = w.getStats();
                expect(stats.isStopped, isTrue);
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, 1);
                expect(stats.totalWorkload, 3);
                expect(
                    stats.upTime, greaterThanOrEqualTo(TestDelay.tick * 4.5));
              }));

      tc.test(
          '- Parallel workloads',
          () => TestWorker(tc).startAndRunTest((w) async {
                var taskId = 0;
                final completedTasks = <int>[];

                Future $createTask(Duration duration) {
                  final id = ++taskId;
                  return w
                      .io(ms: duration.inMilliseconds)
                      .whenComplete(() => completedTasks.add(id));
                }

                var stats = w.getStats();
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, isZero);
                expect(stats.totalWorkload, isZero);

                final tasks = [
                  $createTask(TestDelay.tick), // task #1
                  $createTask(TestDelay.tick * 5), // task #2
                  $createTask(TestDelay.tick * 3), // task #3
                ];

                expect(completedTasks, isEmpty);
                stats = w.getStats();
                expect(stats.workload, 3);
                expect(stats.maxWorkload, 3);
                expect(stats.totalWorkload, isZero);

                await Future.wait(tasks);

                // all tasks have completed (~5 ticks elapsed)
                stats = w.getStats();
                expect(completedTasks, unorderedEquals([1, 2, 3]));
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, 3);
                expect(stats.totalWorkload, 3);
                expect(
                    stats.upTime, greaterThanOrEqualTo(TestDelay.tick * 4.5));

                /////////// time origin for next tasks ///////////

                completedTasks.clear();
                $createTask(TestDelay.tick * 9); // #4 complete at ~9 ticks
                $createTask(TestDelay.tick * 6); // #5 complete at ~6 ticks
                $createTask(TestDelay.tick * 2); // #6 complete at ~2 ticks

                expect(completedTasks, isEmpty);
                stats = w.getStats();
                expect(stats.workload, 3);
                expect(stats.maxWorkload, 3);
                expect(stats.totalWorkload, 3);

                await TestDelay.pause(ticks: 1);
                // +1 --> ~1 tick: all tasks still pending
                expect(completedTasks, isEmpty);
                stats = w.getStats();
                expect(stats.workload, 3);
                expect(stats.maxWorkload, 3);
                expect(stats.totalWorkload, 3);

                await TestDelay.pause(ticks: 3);
                // +3 --> ~4 ticks: #6 has completed
                expect(completedTasks, unorderedEquals([6]));
                stats = w.getStats();
                expect(stats.workload, 2);
                expect(stats.maxWorkload, 3);
                expect(stats.totalWorkload, 4);

                $createTask(TestDelay.tick * 5); // #7 completes at ~9 ticks
                $createTask(TestDelay.tick * 4); // #8 completes at ~8 ticks

                expect(completedTasks, unorderedEquals([6]));
                stats = w.getStats();
                expect(stats.workload, 4);
                expect(stats.maxWorkload, 4);
                expect(stats.totalWorkload, 4);

                await TestDelay.pause(ticks: 3);
                // +3 --> ~7 ticks: #5 has completed
                expect(completedTasks, unorderedEquals([5, 6]));
                stats = w.getStats();
                expect(stats.workload, 3);
                expect(stats.maxWorkload, 4);
                expect(stats.totalWorkload, 5);

                await TestDelay.pause(ticks: 4);
                // +4 --> ~11 ticks: all tasks have completed
                expect(completedTasks, unorderedEquals([4, 5, 6, 7, 8]));
                stats = w.getStats();
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, 4);
                expect(stats.totalWorkload, 8);

                // ~16 ticks in total (including the 5 ticks from the first batch)

                w.stop();

                stats = w.getStats();
                expect(stats.workload, isZero);
                expect(stats.maxWorkload, 4);
                expect(stats.totalWorkload, 8);
                expect(
                    stats.upTime, greaterThanOrEqualTo(TestDelay.tick * 15.5));
              }));
    });
  });
}
