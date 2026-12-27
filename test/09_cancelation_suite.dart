// ignore_for_file: file_names

import 'dart:async';

import 'package:cancelation_token/cancelation_token.dart';
import 'package:squadron/squadron.dart';
import 'package:squadron/src/_impl/xplat/_shared_memory_slots_base.dart'
    show SharedMemorySlots;
import 'package:squadron/src/_impl/xplat/_shared_memory_slots_rw.dart'
    show ReadWriteSharedMemorySlots;
import 'package:squadron/src/tokens/_squadron_cancelation_token.dart'
    show SquadronCancelationToken;
import 'package:test/test.dart';

import 'src/test_context.dart';
import 'src/utils.dart';
import 'test_concurrency.dart';
import 'test_delay.dart';
import 'test_exception.dart';
import 'test_extensions.dart';
import 'worker_services/test_service_worker.dart';

Future<void> main() => TestContext.run(execute);

const testScript = '09_cancelation_suite.dart';

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- CANCELATION', () {
      tc.test('- SquadronCancelationToken edge cases and coverage', () async {
        // Deserialize null
        expect(
            SquadronCancelationToken.deserialize(
                null, SharedMemorySlots.fallback),
            isNull);

        // Cancelation token throwIfCanceled & refreshAndThrowIfCanceled
        final userToken = CancelableToken();
        final token = SquadronCancelationToken.wrapToken(userToken,
            SharedMemorySlots.fallback as ReadWriteSharedMemorySlots);
        expect(token.isCanceled, isFalse);

        userToken.cancel();
        expect(token.isCanceled, isTrue);

        expect(
            () => token.throwIfCanceled(),
            throwsA(anyOf(
                isA<SquadronCanceledException>(), isA<CanceledException>())));
        await expectLater(
            token.refreshAndThrowIfCanceled(),
            throwsA(anyOf(
                isA<SquadronCanceledException>(), isA<CanceledException>())));

        // Multiple cancel calls
        token.cancel(token.exception!);

        // Update with another token
        final otherToken = SquadronCancelationToken.wrapToken(
            CancelableToken()..cancel(),
            SharedMemorySlots.fallback as ReadWriteSharedMemorySlots);
        token.update(otherToken);

        // Token mismatch in usedBy
        final token1 = SquadronCancelationToken.wrapToken(CancelableToken(),
            SharedMemorySlots.fallback as ReadWriteSharedMemorySlots);
        final token2 = SquadronCancelationToken.wrapToken(CancelableToken(),
            SharedMemorySlots.fallback as ReadWriteSharedMemorySlots);
        final req1 = WorkerRequest.userCommand(null, 1, [], token1, false);
        token1.usedBy(req1);
        final req2 = WorkerRequest.userCommand(null, 2, [], token2, false);
        expect(() => token1.usedBy(req2), throwsA(isA<SquadronError>()));
      });

      tc.group('- ValueTask', () {
        tc.test(
            '- Immediate with pool.cancel()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 2 * p.maxConcurrency + 1;
                  final tasks = <Future>[], digits = <int>[];
                  int errors = 0;
                  for (var i = 0; i < count; i++) {
                    tasks.add(p.delayedLong(i).then(
                          digits.add,
                          onError: (_) => errors++,
                        ));
                  }

                  // cancel all tasks
                  p.cancelAll();

                  await Future.wait(tasks);
                  expect(digits, isEmpty);
                  expect(errors, count);
                }));

        tc.test(
            '- Immediate with pool.cancel(task)',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final task1 = p.delayedTask(3);
                  final task2 = p.delayedTask(3);

                  // cancel task2
                  p.cancel(task2, immediateCancelation);
                  try {
                    final value2 = await task2.value;
                    throw unexpectedSuccess('delayedTask()', value2);
                  } on CanceledException catch (ex) {
                    expect(ex, reports(immediateCancelation.message));
                  }

                  // task1 completes
                  expect(await task1.value, 3);
                }));

        tc.test(
            '- Immediate with task.cancel()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final task1 = p.delayedTask(3);
                  final task2 = p.delayedTask(3);

                  // cancel task2
                  task2.cancel(immediateCancelation);
                  try {
                    final value2 = await task2.value;
                    throw unexpectedSuccess('delayedTask()', value2);
                  } on CanceledException catch (ex) {
                    expect(ex, reports(immediateCancelation.message));
                  }

                  // task1 completes
                  expect(await task1.value, 3);
                }));

        tc.test(
            '- With pool.cancel()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 2 * p.maxConcurrency + 1;
                  final tasks = <Future>[], digits = <int>[];
                  int errors = 0;
                  for (var i = 0; i < count; i++) {
                    tasks.add(
                      p
                          .delayedLong(i)
                          .then(digits.add, onError: (e) => errors++),
                    );
                  }

                  await Future.delayed(TestDelay.tick * 40);
                  p.cancelAll();

                  await Future.wait(tasks);
                  expect(errors, isPositive);
                  expect(digits, hasLength(count - errors));
                }));

        tc.test(
            '- With pool.cancel(task)',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 3 * p.maxConcurrency + 1;
                  final tasks = <ValueTask>[],
                      futures = <Future>[],
                      digits = <int>[];
                  int errors = 0;
                  for (var i = 0; i < count; i++) {
                    final task = p.delayedTask(i);
                    tasks.add(task);
                    futures.add(
                        task.value.then(digits.add, onError: (_) => errors++));
                  }

                  // immediate cancelation
                  final firstTask = tasks.first;
                  p.cancel(firstTask);
                  expect(firstTask.isCanceled, isTrue);
                  expect(firstTask.isRunning, isFalse);
                  expect(firstTask.isFinished, isFalse);

                  await TestDelay.pause(ticks: 2);

                  // cancel last task
                  final lastTask = tasks.last;
                  p.cancel(lastTask);
                  expect(lastTask.isCanceled, isTrue);
                  expect(lastTask.isRunning, isFalse);
                  expect(lastTask.isFinished, isFalse);
                  expect(lastTask.runningTime.inMicroseconds, isZero);

                  await Future.wait(futures);

                  expect(errors, 2);
                  expect(digits, hasLength(count - errors));

                  if (tasks.where((t) => t.isRunning).isNotEmpty) {
                    // let Squadron finalize worker status management
                    await Future.delayed(Duration.zero);
                  }

                  expect(tasks.where((t) => t.isRunning), isEmpty);
                  expect(tasks.where((t) => t.isCanceled), hasLength(errors));
                  expect(tasks.where((t) => t.isFinished),
                      hasLength(count - errors));
                }));

        tc.test(
            '- With task.cancel()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 3 * p.maxConcurrency + 1;
                  final tasks = <ValueTask>[],
                      futures = <Future>[],
                      digits = <int>[];
                  int errors = 0;
                  for (var i = 0; i < count; i++) {
                    final task = p.delayedTask(i);
                    tasks.add(task);
                    futures.add(
                        task.value.then(digits.add, onError: (_) => errors++));
                  }

                  // immediate cancelation
                  final firstTask = tasks.first;
                  firstTask.cancel();
                  expect(firstTask.isCanceled, isTrue);
                  expect(firstTask.isRunning, isFalse);
                  expect(firstTask.isFinished, isFalse);

                  await TestDelay.pause(ticks: 2);

                  // cancel last task
                  final lastTask = tasks.last;
                  lastTask.cancel();
                  expect(lastTask.isCanceled, isTrue);
                  expect(lastTask.isRunning, isFalse);
                  expect(lastTask.isFinished, isFalse);
                  expect(lastTask.runningTime.inMicroseconds, isZero);

                  await Future.wait(futures);

                  expect(errors, 2);
                  expect(digits, hasLength(count - errors));

                  if (tasks.where((t) => t.isRunning).isNotEmpty) {
                    // let Squadron finalize worker status management
                    await Future.delayed(Duration.zero);
                  }

                  expect(tasks.where((t) => t.isRunning), isEmpty);
                  expect(tasks.where((t) => t.isCanceled), hasLength(errors));
                  expect(tasks.where((t) => t.isFinished),
                      hasLength(count - errors));
                }));
      });

      tc.group('- StreamTask', () {
        tc.test(
            '- Immediate with pool.cancel()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 2 * p.maxConcurrency + 1;
                  final futures = <Future>[],
                      digits = <int>[],
                      errors = <Exception>[];
                  for (var i = 0; i < count; i++) {
                    final done = Completer();
                    futures.add(done.future);
                    p.finiteTask(100).stream.listen(digits.add,
                        onError: errors.add, onDone: done.complete);
                  }

                  p.cancelAll(immediateCancelation);

                  await Future.wait(futures);

                  expect(digits, isEmpty);
                  expect(errors, hasLength(count));
                  expect(errors, everyElement(isA<CanceledException>()));
                  expect(errors,
                      everyElement(reports(immediateCancelation.message)));
                }));

        tc.test(
            '- Immediate with pool.cancel(task)',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final digits = <int>[], errors = <Exception>[];

                  final task = p.finiteTask(100);
                  task.stream.listen(digits.add, onError: errors.add);
                  p.cancel(task, immediateCancelation);

                  await TestDelay.pause(ticks: 1);

                  expect(digits, isEmpty);
                  expect(errors, hasLength(1));
                  expect(errors.first, isA<CanceledException>());
                  expect(errors.first, reports(immediateCancelation.message));
                }));

        tc.test(
            '- Immediate with task.cancel()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final digits = <int>[], errors = <Exception>[];

                  final task = p.finiteTask(100);
                  task.stream.listen(digits.add, onError: errors.add);
                  task.cancel(immediateCancelation);

                  await TestDelay.pause(ticks: 1);

                  expect(digits, isEmpty);
                  expect(errors, hasLength(1));
                  expect(errors.first, isA<CanceledException>());
                  expect(errors.first, reports(immediateCancelation.message));
                }));

        tc.test(
            '- With pool.cancelAll()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 2 * p.maxConcurrency + 1;
                  final results = <List>[], tasks = <Future>[];
                  for (var i = 0; i < count; i++) {
                    final completer = Completer(), res = [];
                    results.add(res);
                    tasks.add(completer.future);
                    // finite emits one number per tick, up to the specified upper bound
                    // task #1 (i = 0) will emit 1 number in 1 tick, task #2 3 numbers in 3 ticks, task #3 5 numbers in 5 ticks...
                    p.finite(2 * i + 1).listen(res.add,
                        onError: res.add, onDone: completer.complete);
                  }

                  await Future.delayed(TestDelay.tick * 4);
                  // first and second task should have completed
                  p.cancelAll();

                  await Future.wait(tasks);

                  // all streams have been executed or canceled
                  final fullExecutions =
                      results.where((r) => r.every((e) => e is int)).length;
                  final partialExecutions = results
                      .where((r) =>
                          r.any((e) => e is int) &&
                          r.any((e) => e is CanceledException))
                      .length;
                  final fullCancelations = results
                      .where((r) => r.every((e) => e is CanceledException))
                      .length;
                  final multipleErrors = results
                      .where((r) => r.whereType<CanceledException>().length > 1)
                      .length;

                  expect(fullExecutions, isPositive);
                  expect(partialExecutions, isPositive);
                  expect(fullCancelations, isPositive);
                  expect(multipleErrors, isZero);
                  expect(fullExecutions + partialExecutions + fullCancelations,
                      count);
                }));

        tc.test(
            '- With pool.cancel(task)',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 2 * p.maxConcurrency + 1;
                  final tasks = <StreamTask>[], started = <Future>[];
                  final status = List.filled(count, 'not started');
                  int errors = 0;
                  for (var i = 0; i < count; i++) {
                    final start = Completer();
                    started.add(start.future);
                    final task = p.finiteTask((i + 1) * 2);
                    tasks.add(task);
                    task.stream.listen((event) {
                      if (!start.isCompleted) {
                        start.complete();
                        status[i] = 'started';
                      }
                    }, onError: (e) {
                      status[i] =
                          (status[i] == 'started') ? 'interrupted' : 'canceled';
                      errors += 1;
                    }, onDone: () {
                      if (status[i] == 'started') status[i] = 'completed';
                    });
                  }

                  expect(status.where((s) => s == 'started'), isEmpty);

                  await started.first;
                  p.cancel(tasks.first);
                  expect(tasks.first.isCanceled, isTrue);

                  await TestDelay.pause(ticks: 2);
                  p.cancel(tasks.last); // will be canceled
                  expect(tasks.last.isCanceled, isTrue);

                  expect(status.where((s) => s == 'started'),
                      hasLength(isPositive));

                  await Future.wait(tasks.map((t) => t.done));

                  expect(tasks.where((t) => t.isRunning), isEmpty);
                  expect(tasks.where((t) => t.isCanceled), hasLength(2));
                  expect(
                      tasks.where((t) => t.isFinished), hasLength(count - 2));

                  expect(errors, 2);
                  expect(status.where((s) => s == 'started'), isEmpty);
                  expect(status.where((s) => s == 'interrupted'), hasLength(1));
                  expect(status.where((s) => s == 'canceled'), hasLength(1));
                  expect(status.where((s) => s == 'completed'),
                      hasLength(count - 2));
                }));

        tc.test(
            '- With task.cancel()',
            () => TestWorkerPool(tc, small).startAndRunTest((p) async {
                  final count = 2 * p.maxConcurrency + 1;
                  final tasks = <StreamTask>[], started = <Future>[];
                  final status = List.filled(count, 'not started');
                  int errors = 0;
                  for (var i = 0; i < count; i++) {
                    final task = p.finiteTask((i + 1) * 2);
                    tasks.add(task);
                    final start = Completer();
                    started.add(start.future);
                    task.stream.listen((event) {
                      if (!start.isCompleted) {
                        start.complete();
                        status[i] = 'started';
                      }
                    }, onError: (e) {
                      status[i] =
                          (status[i] == 'started') ? 'interrupted' : 'canceled';
                      errors += 1;
                    }, onDone: () {
                      if (status[i] == 'started') status[i] = 'completed';
                    });
                  }

                  expect(status.where((s) => s == 'started'), isEmpty);

                  await started.first;
                  tasks.first.cancel();
                  expect(tasks.first.isCanceled, isTrue);

                  await TestDelay.pause(ticks: 2);
                  tasks.last.cancel(); // will be canceled
                  expect(tasks.last.isCanceled, isTrue);

                  expect(status.where((s) => s == 'started'),
                      hasLength(isPositive));

                  await Future.wait(tasks.map((t) => t.done));

                  expect(tasks.where((t) => t.isRunning), isEmpty);
                  expect(tasks.where((t) => t.isCanceled), hasLength(2));
                  expect(
                      tasks.where((t) => t.isFinished), hasLength(count - 2));

                  expect(errors, 2);
                  expect(status.where((s) => s == 'started'), isEmpty);
                  expect(status.where((s) => s == 'interrupted'), hasLength(1));
                  expect(status.where((s) => s == 'canceled'), hasLength(1));
                  expect(status.where((s) => s == 'completed'),
                      hasLength(count - 2));
                }));
      });

      tc.group('- CancelationToken', () {
        tc.test(
            '- Finite() worker',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final N = 15, cancelation = CancelableToken();

                  // cancel the token after some time
                  Timer(TestDelay.tick * N, cancelation.cancel);
                  expect(cancelation.isCanceled, isFalse);

                  final res = await _testFiniteCancelation(w, N, cancelation);
                  expect(cancelation.isCanceled, isTrue);
                  expect(res.exception, isA<CanceledException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));
                }));

        tc.test(
            '- Infinite() worker',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final N = 15, cancelation = CancelableToken();

                  // cancel the token after some time
                  Timer(TestDelay.tick * N, cancelation.cancel);
                  expect(cancelation.isCanceled, isFalse);

                  final res = await _testInfiniteCancelation(w, cancelation);
                  expect(cancelation.isCanceled, isTrue);
                  expect(res.exception, isA<CanceledException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));
                }));

        tc.test(
            '- ping() worker with token',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final cancelation = CancelableToken();
                  final res = await w.ping(cancelation);
                  expect(res, isTrue);
                }));

        tc.test(
            '- delayedLong() worker with token',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final cancelation = CancelableToken();
                  final res = await w.delayedLong(42, cancelation);
                  expect(res, 42);
                }));

        tc.test(
            '- Finite() pool',
            () => TestWorkerPool(tc).startAndRunTest((p) async {
                  final N = 15, count = 2 * p.maxConcurrency + 1;

                  // cancel the token after some time
                  final token = CancelableToken();
                  Timer(TestDelay.tick * N * 2, token.cancel);

                  final res =
                      await _testFinitePoolCancelation(p, N, count, token);

                  expect(token.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, lessThanOrEqualTo(p.maxConcurrency));
                  expect(res.errors, count - res.success);
                }));

        tc.test(
            '- Infinite() pool',
            () => TestWorkerPool(tc).startAndRunTest((p) async {
                  final N = 15, count = 2 * p.maxConcurrency + 1;

                  // cancel the token after some time
                  final token = CancelableToken();
                  Timer(TestDelay.tick * N * 2, token.cancel);

                  final res =
                      await _testInfinitePoolCancelation(p, count, token);

                  expect(token.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, 0);
                  expect(res.errors, count);
                }));
      });

      tc.group('- TimeoutToken', () {
        tc.test(
            '- Finite() worker',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final N = 15, timeout = TimeoutToken(TestDelay.tick * N);
                  expect(timeout.isCanceled, isFalse);

                  final res = await _testFiniteCancelation(w, N, timeout);
                  expect(timeout.isCanceled, isTrue);
                  expect(res.exception, isA<TimeoutException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));
                }));

        tc.test(
            '- Infinite() worker',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final N = 15, timeout = TimeoutToken(TestDelay.tick * N);
                  expect(timeout.isCanceled, isFalse);

                  final res = await _testInfiniteCancelation(w, timeout);
                  expect(timeout.isCanceled, isTrue);
                  expect(res.exception, isA<TimeoutException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));
                }));

        tc.test(
            '- Finite() pool',
            () => TestWorkerPool(tc).startAndRunTest((p) async {
                  final N = 15, count = 2 * p.maxConcurrency + 1;

                  final timeout = TimeoutToken(TestDelay.tick * N * 1.9);

                  final res =
                      await _testFinitePoolCancelation(p, N, count, timeout);
                  expect(timeout.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, lessThanOrEqualTo(p.maxConcurrency));
                  expect(res.errors, count - res.success);
                }));

        tc.test(
            '- Infinite() pool',
            () => TestWorkerPool(tc).startAndRunTest((p) async {
                  final N = 15, count = 2 * p.maxConcurrency + 1;

                  final timeout = TimeoutToken(TestDelay.tick * N * 1.9);

                  final res =
                      await _testInfinitePoolCancelation(p, count, timeout);
                  expect(timeout.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, 0);
                  expect(res.errors, count);
                }));
      });

      tc.group('- CompositeToken', () {
        tc.test(
            '- Finite() worker',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final N = 15;

                  // canceled by cancelation1
                  final timeout1 = TimeoutToken(TestDelay.tick * N * 1.9);
                  final cancelation1 = CancelableToken();
                  Timer(timeout1.timeout * 0.25, cancelation1.cancel);
                  final composite1 =
                      CompositeToken.any([timeout1, cancelation1]);
                  expect(composite1.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite1.onCanceled.whenComplete(timeout1.stop);

                  var res = await _testFiniteCancelation(w, N, composite1);
                  expect(composite1.isCanceled, isTrue);
                  expect(timeout1.isCanceled, isFalse);
                  expect(cancelation1.isCanceled, isTrue);
                  expect(res.exception, isA<CanceledException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));

                  // canceled by timeout2
                  final timeout2 = TimeoutToken(TestDelay.tick * N * 1.9);
                  final cancelation2 = CancelableToken();
                  Timer(timeout2.timeout * 2, cancelation2.cancel);
                  final composite2 =
                      CompositeToken.any([timeout2, cancelation2]);
                  expect(composite2.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite2.onCanceled.whenComplete(timeout2.stop);

                  res = await _testFiniteCancelation(w, N, composite2);
                  expect(composite2.isCanceled, isTrue);
                  expect(timeout2.isCanceled, isTrue);
                  expect(cancelation2.isCanceled, isFalse);
                  expect(res.exception, isA<TimeoutException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));

                  // canceled by timeout3 and cancelation3
                  final timeout3 = TimeoutToken(TestDelay.tick * N * 1.9);
                  final cancelation3 = CancelableToken();
                  Timer(timeout3.timeout * 0.25, cancelation3.cancel);
                  final composite3 =
                      CompositeToken.all([timeout3, cancelation3]);
                  // ensure timeout is stopped when composite is cancelled
                  composite3.onCanceled.whenComplete(timeout3.stop);

                  res = await _testFiniteCancelation(w, N, composite3);
                  expect(composite3.isCanceled, isTrue);
                  expect(timeout3.isCanceled, isTrue);
                  expect(cancelation3.isCanceled, isTrue);
                  expect(res.exception, isA<CanceledExceptions>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));
                }));

        tc.test(
            '- Infinite() worker',
            () => TestWorker(tc).startAndRunTest((w) async {
                  final N = 15;

                  // canceled by cancelation1
                  final timeout1 = TimeoutToken(TestDelay.tick * N * 1.9);
                  final cancelation1 = CancelableToken();
                  Timer(timeout1.timeout * 0.25, cancelation1.cancel);
                  final composite1 =
                      CompositeToken.any([timeout1, cancelation1]);
                  expect(composite1.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite1.onCanceled.whenComplete(timeout1.stop);

                  var res = await _testInfiniteCancelation(w, composite1);
                  expect(composite1.isCanceled, isTrue);
                  expect(timeout1.isCanceled, isFalse);
                  expect(cancelation1.isCanceled, isTrue);
                  expect(res.exception, isA<CanceledException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));

                  // canceled by timeout2
                  final timeout2 = TimeoutToken(TestDelay.tick * N * 1.9);
                  final cancelation2 = CancelableToken();
                  Timer(timeout2.timeout * 2, cancelation2.cancel);
                  final composite2 =
                      CompositeToken.any([timeout2, cancelation2]);
                  expect(composite2.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite2.onCanceled.whenComplete(timeout2.stop);

                  res = await _testInfiniteCancelation(w, composite2);
                  expect(composite2.isCanceled, isTrue);
                  expect(timeout2.isCanceled, isTrue);
                  expect(cancelation2.isCanceled, isFalse);
                  expect(res.exception, isA<TimeoutException>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));

                  // canceled by timeout3 and cancelation3
                  final timeout3 = TimeoutToken(TestDelay.tick * N * 1.9);
                  final cancelation3 = CancelableToken();
                  Timer(timeout3.timeout * 0.25, cancelation3.cancel);
                  final composite3 =
                      CompositeToken.all([timeout3, cancelation3]);
                  expect(composite3.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite3.onCanceled.whenComplete(timeout3.stop);

                  res = await _testInfiniteCancelation(w, composite3);
                  expect(composite3.isCanceled, isTrue);
                  expect(timeout3.isCanceled, isTrue);
                  expect(cancelation3.isCanceled, isTrue);
                  expect(res.exception, isA<CanceledExceptions>());
                  expect(res.digits, isNotEmpty);
                  expect(res.digits, Iterable.generate(res.digits.length));
                }));

        tc.test(
            '- Finite() pool',
            () => TestWorkerPool(tc).startAndRunTest((p) async {
                  final N = 15, count = 2 * p.maxConcurrency + 1;

                  // canceled by cancelation1
                  final timeout1 = TimeoutToken(TestDelay.tick * N * 2);
                  final cancelation1 = CancelableToken();
                  Timer(timeout1.timeout * 0.25, cancelation1.cancel);
                  final composite1 =
                      CompositeToken.any([timeout1, cancelation1]);
                  expect(composite1.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite1.onCanceled.whenComplete(timeout1.stop);

                  var res =
                      await _testFinitePoolCancelation(p, N, count, composite1);
                  expect(composite1.isCanceled, isTrue);
                  expect(timeout1.isCanceled, isFalse);
                  expect(cancelation1.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, lessThanOrEqualTo(p.maxConcurrency));
                  expect(res.errors, count - res.success);

                  // canceled by timeout2
                  final timeout2 = TimeoutToken(TestDelay.tick * N * 2);
                  final cancelation2 = CancelableToken();
                  Timer(timeout2.timeout * 4, cancelation2.cancel);
                  final composite2 =
                      CompositeToken.any([timeout2, cancelation2]);
                  expect(composite2.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite2.onCanceled.whenComplete(timeout2.stop);

                  res =
                      await _testFinitePoolCancelation(p, N, count, composite2);
                  expect(composite2.isCanceled, isTrue);
                  expect(timeout2.isCanceled, isTrue);
                  expect(cancelation2.isCanceled, isFalse);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, lessThanOrEqualTo(p.maxConcurrency));
                  expect(res.errors, count - res.success);

                  // canceled by timeout3 and cancelation3
                  final timeout3 = TimeoutToken(TestDelay.tick * N * 2);
                  final cancelation3 = CancelableToken();
                  Timer(timeout3.timeout * 0.25, cancelation3.cancel);
                  final composite3 =
                      CompositeToken.all([timeout3, cancelation3]);
                  expect(composite3.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite3.onCanceled.whenComplete(timeout3.stop);

                  res =
                      await _testFinitePoolCancelation(p, N, count, composite3);
                  expect(composite3.isCanceled, isTrue);
                  expect(timeout3.isCanceled, isTrue);
                  expect(cancelation3.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, lessThanOrEqualTo(p.maxConcurrency));
                  expect(res.errors, count - res.success);
                }));

        tc.test(
            '- Infinite() pool',
            () => TestWorkerPool(tc).startAndRunTest((p) async {
                  final N = 15, count = 2 * p.maxConcurrency + 1;

                  // canceled by cancelation1
                  final timeout1 = TimeoutToken(TestDelay.tick * N * 2);
                  final cancelation1 = CancelableToken();
                  Timer(timeout1.timeout * 0.25, cancelation1.cancel);
                  final composite1 =
                      CompositeToken.any([timeout1, cancelation1]);
                  expect(composite1.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite1.onCanceled.whenComplete(timeout1.stop);

                  var res =
                      await _testInfinitePoolCancelation(p, count, composite1);
                  expect(composite1.isCanceled, isTrue);
                  expect(timeout1.isCanceled, isFalse);
                  expect(cancelation1.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, 0);
                  expect(res.errors, count);

                  // canceled by timeout2
                  final timeout2 = TimeoutToken(TestDelay.tick * N * 2);
                  final cancelation2 = CancelableToken();
                  Timer(timeout2.timeout * 4, cancelation2.cancel);
                  final composite2 =
                      CompositeToken.any([timeout2, cancelation2]);
                  expect(composite2.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite2.onCanceled.whenComplete(timeout2.stop);

                  res =
                      await _testInfinitePoolCancelation(p, count, composite2);
                  expect(composite2.isCanceled, isTrue);
                  expect(timeout2.isCanceled, isTrue);
                  expect(cancelation2.isCanceled, isFalse);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, 0);
                  expect(res.errors, count);

                  // canceled by timeout3 and cancelation3
                  final timeout3 = TimeoutToken(TestDelay.tick * N * 2);
                  final cancelation3 = CancelableToken();
                  Timer(timeout3.timeout * 0.25, cancelation3.cancel);
                  final composite3 =
                      CompositeToken.all([timeout3, cancelation3]);
                  expect(composite3.isCanceled, isFalse);
                  // ensure timeout is stopped when composite is cancelled
                  composite3.onCanceled.whenComplete(timeout3.stop);

                  res =
                      await _testInfinitePoolCancelation(p, count, composite3);
                  expect(composite3.isCanceled, isTrue);
                  expect(timeout3.isCanceled, isTrue);
                  expect(cancelation3.isCanceled, isTrue);
                  expect(p.pendingWorkload, isZero);
                  expect(res.success, 0);
                  expect(res.errors, count);
                }));
      });
    });
  });
}

Future<({List<int> digits, Object? exception})> _testFiniteCancelation(
    TestWorker worker, int N, CancelationToken token) async {
  Object? exception;
  final digits = <int>[];
  try {
    await worker.finite(50 * N, token).map(digits.add).toList();
  } catch (ex) {
    exception = ex;
  }

  return (digits: digits, exception: exception);
}

Future<({List<int> digits, Object? exception})> _testInfiniteCancelation(
    TestWorker worker, CancelationToken token) async {
  Object? exception;
  final digits = <int>[];
  try {
    await worker.infinite(token).map(digits.add).toList();
  } catch (ex) {
    exception = ex;
  }
  return (digits: digits, exception: exception);
}

Future<({int success, int errors})> _testFinitePoolCancelation(
    TestWorkerPool pool, int N, int count, CancelationToken token) async {
  expect(pool.pendingWorkload, isZero);

  final tasks = <Future>[];
  int success = 0, errors = 0;
  for (var i = 0; i < count; i++) {
    tasks.add(pool.finite(N, token).toList().then(
          (_) => success++,
          onError: (_) => errors++,
        ));
  }

  expect(success, isZero);
  expect(errors, isZero);

  await Future.delayed(TestDelay.tick);
  expect(pool.pendingWorkload, isPositive);
  await Future.wait(tasks);

  return (success: success, errors: errors);
}

Future<({int success, int errors})> _testInfinitePoolCancelation(
    TestWorkerPool pool, int count, CancelationToken token) async {
  expect(pool.pendingWorkload, isZero);

  final tasks = <Future>[];
  var success = 0, errors = 0;
  for (var i = 0; i < count; i++) {
    tasks.add(pool.infinite(token).toList().then(
          (_) => success++,
          onError: (_) => errors++,
        ));
  }

  expect(success, isZero);
  expect(errors, isZero);

  await Future.delayed(TestDelay.tick);
  expect(pool.pendingWorkload, isPositive);
  await Future.wait(tasks);

  return (success: success, errors: errors);
}
