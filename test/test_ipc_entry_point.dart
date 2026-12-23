// ignore_for_file: file_names

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:coverage/coverage.dart' as cov;
import 'package:path/path.dart' as p;
import 'package:squadron/squadron.dart';
import 'package:squadron/src/_impl/native/ipc/ipc_entry_point.dart';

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
  TestIpcEntryPoint._(this.dartScript, this._resolver);

  static Future<TestIpcEntryPoint> from(EntryPoint entryPoint) async {
    if (entryPoint is TestIpcEntryPoint) return entryPoint;
    if (entryPoint is! IpcEntryPoint) throw 'Not an IPC entry point';
    final resolver =
        await cov.Resolver.create(packagePath: p.join(_projectRoot, 'lib'));
    var prog = entryPoint.program;
    if (prog.startsWith('~/') || prog.startsWith('~\\')) {
      prog = p.join('test', prog.substring(2));
    }
    return TestIpcEntryPoint._(
      p.normalize(p.join(_projectRoot, prog)),
      resolver,
    );
  }

  final cov.Resolver _resolver;
  final _coverableLineCache = <String, Set<int>>{};
  final String dartScript;

  @override
  String get program => dartScript;

  @override
  ProcessStart get startProcess => _startProcess;

  Uri? get vmServiceUri => _vmServiceUri;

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
    final infoFile = File(p.join(_projectRoot,
        'vm_info_${pid}_${DateTime.now().millisecondsSinceEpoch}.json'));

    final idx = (arguments.firstOrNull == 'run') ? 1 : 0;

    arguments.insert(idx, '--enable-vm-service=0');
    arguments.insert(idx, '--write-service-info=${infoFile.path}');
    arguments.insert(idx, '--pause-isolates-on-exit');
    arguments.insert(idx, '--verbosity=error');

    print("COMMAND LINE: $executable $arguments");

    final processFuture = Process.start(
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
      await Future.delayed(const Duration(milliseconds: 250));
    }

    // 4. Read the VM Service URI
    final content = jsonDecode(await infoFile.readAsString());
    _vmServiceUri = Uri.parse(content['uri']);

    // Clean up temp file
    await infoFile.delete();

    return _TestProcess(await processFuture);
  }

  Future<void> collectCoverage() async {
    final lcovDir = Directory(p.join(_projectRoot, 'test', 'coverage'));
    await lcovDir.create(recursive: true);

    final data = await cov.collect(
      _vmServiceUri!,
      true, // resume isolates after collection
      true, // wait for isolate to pause at exit
      false, // include stdlib
      null,
      functionCoverage: false,
      branchCoverage: true,
      coverableLineCache: _coverableLineCache,
    );

    final coverage = await cov.HitMap.parseJson(data['coverage'] ?? const {});
    final lcov = coverage.formatLcov(_resolver);

    final lcovFile = File(p.join(lcovDir.path,
        'squadron.ipc.${DateTime.now().microsecondsSinceEpoch}.lcov'));
    await lcovFile.writeAsString(lcov);
    //print(lcov);
  }
}

class _TestProcess implements Process {
  _TestProcess(this._process) {
    var ready = false;
    final buffer = <int>[];

    _process.stdout.listen(
      (bytes) {
        if (ready) {
          _pipe(bytes);
        } else {
          buffer.addAll(bytes);
          var idx = 0;
          while (idx < buffer.length && !ready) {
            var ch = buffer[idx];
            if (ch == 0x0A) {
              final line = utf8.decode(buffer.sublist(0, idx));
              buffer.removeRange(0, idx + 1);
              idx = 0;
              if (line.startsWith(
                  'The Dart DevTools debugger and profiler is available at')) {
                ready = true;
              }
            } else {
              idx++;
            }
          }
          if (ready && buffer.isNotEmpty) {
            _pipe(buffer);
            buffer.clear();
          }
        }
      },
      onError: _error,
      onDone: _stdoutCtrlr.close,
    );
  }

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

  final _stdoutCtrlr = StreamController<List<int>>();

  @override
  Stream<List<int>> get stdout => _stdoutCtrlr.stream;

  void _pipe(List<int> bytes) {
    if (!_stdoutCtrlr.isClosed) {
      _stdoutCtrlr.add(bytes);
    }
  }

  void _error(Object ex, StackTrace? st) {
    if (!_stdoutCtrlr.isClosed) {
      _stdoutCtrlr.addError(ex, st);
      _stdoutCtrlr.close();
    }
  }
}
