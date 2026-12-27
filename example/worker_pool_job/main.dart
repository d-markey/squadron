import 'package:squadron/squadron.dart';

import 'job_worker.dart';
import 'job_worker_pool.dart';
import 'vm.dart' as vm;

void main() async {
  final pool = JobWorkerPool(
    (em, cs) =>
        JobWorker(vm.entryPoint, exceptionManager: em, concurrencySettings: cs),
    concurrencySettings: ConcurrencySettings(
      minWorkers: 2,
      maxWorkers: 2,
      maxParallel: 1,
    ),
  );

  Duration? firstSync, firstAsync;
  try {
    await pool.start().then((_) => report(null, 'pool initialization'));

    print(
      '\n'
      '======= Starting multi-steps jobs (non-captured workers) =======\n'
      '\n'
      'Executing multi-steps jobs via the pool will block jobs in high-contention scenarios (more jobs than workers). '
      'Job results come in late. Workers must be stateless.\n',
    );

    // Run 5 multi-steps jobs in parallel
    sw.reset();
    await Future.wait(
      List.generate(pool.maxConcurrency * 2, (i) async {
        // each step will require scheduling from Squadron
        // full jobs complete later
        // each step is executed on some worker from the pool, with no guarantee
        // that a full job is handled by the same worker
        final results = <String>[];
        results.add(await pool.step1(i).then((x) => report(x, 'step 1', i)));
        results.add(await pool.step2(i).then((x) => report(x, 'step 2', i)));
        results.add(
            await pool.step3(i).then((x) => report(x, 'step 3 - done', i)));
        firstSync ??= sw.elapsed;
      }),
    );

    print(
      '\n'
      '======= Starting multi-steps jobs (captured workers) =======\n'
      '\n'
      'Capturing workers eliminates additional scheduling from Squadron, allowing multi-steps jobs to complete earlier. '
      'Job results come in sooner. When maxParallel = 1, workers may be stateful.\n',
    );

    // Run 5 multi-steps jobs in parallel
    sw.reset();
    await Future.wait(
      List.generate(pool.maxConcurrency * 2, (i) async {
        final results = <String>[];
        await pool.execute((w) async {
          // the captured worker will handle the job steps sequentially
          // steps will execute without requiring additional scheduling from Squadron
          // full jobs complete sooner
          // in this scenario and provided the pool is setup with maxParallel = 1,
          // workers may be stateful with state stored in the worker's memory space,
          // saving on marshaling costs
          results.add(await w.step1(i).then((x) => report(x, 'step 1', i)));
          results.add(await w.step2(i).then((x) => report(x, 'step 2', i)));
          results
              .add(await w.step3(i).then((x) => report(x, 'step 3 - done', i)));
        });
        firstAsync ??= sw.elapsed;
      }),
    );

    print('NO CAPTURE --> first result at $firstSync');
    print('   CAPTURE --> first result at $firstAsync');
  } finally {
    pool.stop();
  }
}

final sw = Stopwatch()..start();

T report<T>(T result, String message, [int? jobId]) {
  print(jobId == null
      ? '[${sw.elapsed}] $message'
      : '[${sw.elapsed}] Job #$jobId: $message');
  return result;
}
