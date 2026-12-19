// ignore_for_file: file_names

@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:coverage/coverage.dart' as cov;
import 'package:path/path.dart' as p;
import 'package:squadron/src/_impl/native/ipc/entry_point.dart';
import 'package:test/test.dart';

import '../example/hello_world/hello_world_worker.dart';
import '../example/hello_world/hello_world_worker_vm_entrypoint.dart';
import 'src/test_context.dart';

Future<void> main() => TestContext.run(execute);

const testScript = '04_worker_ipc_suite.dart';

String get _projectRoot {
  var dir = Directory.current.absolute;
  while (dir
      .listSync()
      .where((f) => f is File && p.basename(f.path) == 'pubspec.yaml')
      .isEmpty) {
    if (dir.parent.path == dir.path) break;
    dir = dir.parent;
  }
  return dir.path;
}

class TestIpcEntryPoint implements IpcEntryPoint {
  TestIpcEntryPoint(this.dartScript);

  final String dartScript;

  @override
  String get process => dartScript;

  @override
  ProcessStart get startProcess => _startProcess;

  Uri? _vmServiceUri;

  Future<Process> _startProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool includeParentEnvironment = true,
    bool runInShell = false,
    ProcessStartMode mode = ProcessStartMode.normal,
  }) async {
    //final infoFile = File(
    //    '${Directory.systemTemp.path}/vm_info_${pid}_${DateTime.now().millisecondsSinceEpoch}.json');
    final infoFile = File(
        'C:/_Projects/github/squadron/vm_info_${pid}_${DateTime.now().millisecondsSinceEpoch}.json');

    final idx = (arguments.firstOrNull == 'run') ? 1 : 0;

    arguments.insert(idx, '--enable-vm-service=0');
    arguments.insert(idx, '--write-service-info=${infoFile.path}');
    arguments.insert(idx, '--pause-isolates-on-exit');
    arguments.insert(idx, '--verbosity=error');

    print("COMMAND LINE: $executable $arguments");

    FutureOr<Process> process = Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
      includeParentEnvironment: includeParentEnvironment,
      runInShell: runInShell,
      mode: mode,
    );

    // 3. Wait for the file to be created and written to
    while (
        !await infoFile.exists() || (await infoFile.readAsString()).isEmpty) {
      await Future.delayed(const Duration(milliseconds: 50));
    }

    // 4. Read the VM Service URI
    final content = jsonDecode(await infoFile.readAsString());
    _vmServiceUri = Uri.parse(content['uri']);

    // Clean up temp file
    await infoFile.delete();

    final proc = TestProcess(await process);

    proc.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      print('[stdout] $line');
    });

    return proc;
  }
}

class TestProcess implements Process {
  TestProcess(this._process) : stdout = _process.stdout.asBroadcastStream();

  final Process _process;

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) =>
      _process.kill(signal);

  @override
  int get pid => _process.pid;

  @override
  Stream<List<int>> get stderr => _process.stderr;

  @override
  IOSink get stdin => _process.stdin;

  @override
  final Stream<List<int>> stdout;
}

extension on IpcEntryPoint {
  TestIpcEntryPoint getTestEntryPoint() {
    final self = this;
    if (self is TestIpcEntryPoint) return self;
    return TestIpcEntryPoint(
      p.normalize(p.join(_projectRoot, process)),
    );
  }
}

void execute(TestContext tc) {
  tc.launch(() {
    tc.group('- WORKER IPC (PROCESS)', () {
      tc.test('- HelloWorldWorker with ipcDartEntryPoint', () async {
        final testEntryPoint = ipcDartEntryPoint.getTestEntryPoint();

        final worker = HelloWorldWorker(testEntryPoint);
        await worker.start();

        expect(worker.isConnected, isTrue);

        final greeting = await worker.sayHello('Squadron');
        expect(greeting, contains('Hello, Squadron from process'));

        final defaultGreeting = await worker.sayHello(null);
        expect(defaultGreeting, contains('Hello, World from process'));

        final hitmapFuture = cov.collect(
          testEntryPoint._vmServiceUri!,
          true, // resume isolates after collection
          true, // wait for isolate to pause at exit
          false, // include stdlib
          <String>{},
        );

        worker.stop();
        expect(worker.isConnected, isFalse);

        final hitmap = await hitmapFuture;
        print(hitmap);
      });

      tc.test('- HelloWorldWorker delay option', () async {
        final worker = HelloWorldWorker(ipcDartEntryPoint.getTestEntryPoint());
        await worker.start();

        final start = DateTime.now();
        final res =
            await worker.sayHello('IPC Test', delayInSec: 1, echo: false);
        final elapsed = DateTime.now().difference(start);

        expect(res, contains('Hello, IPC Test from process'));
        expect(elapsed.inMilliseconds, greaterThanOrEqualTo(900));

        worker.stop();
        expect(worker.isConnected, isFalse);
      });
    }, skip: !tc.runnerPlatform.isVm);
  });
}
