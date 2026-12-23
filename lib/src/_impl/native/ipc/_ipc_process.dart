import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../exceptions/worker_exception.dart';
import '../../../squadron_platform_type.dart';
import '../../../squadron_singleton.dart';
import 'ipc_entry_point.dart';

class IpcProcess {
  IpcProcess._(this.startProcess, this.exe, [this.args = const []]);

  factory IpcProcess.from(IpcEntryPoint entryPoint) {
    final ipcProcess = _cache[entryPoint];
    if (ipcProcess != null) return ipcProcess;

    var program = entryPoint.program;

    if (program.startsWith('~/') || program.startsWith(('~\\'))) {
      final script = Platform.script.toFilePath();
      final root = File(script).parent.path;
      program = p.join(root, program.substring(2));
    } else if (!p.isAbsolute(program)) {
      final script = Platform.script.toFilePath();
      final root = File(script).parent.path;
      program = p.join(root, program);
    }

    final isDart = program.toLowerCase().endsWith('.dart');

    if (isDart) {
      final dartDir = p.dirname(program), dartFilename = p.basename(program);

      // Platform-specific binary candidates, in preference order:
      final parts = dartFilename.split('.');
      final binaryCandidates = <String>{};
      if (squadron.osType == SquadronOSType.windows) {
        // Windows: "base_name.exe" then "base_name.vm.exe" then "base_name.vm.g.exe" then "base_name.vm.g.dart.exe"
        for (var i = 0; i < parts.length; i++) {
          binaryCandidates.add('${parts.take(i + 1).join('.')}.exe');
        }
      } else {
        // Other: "base_name" then "base_name.vm" then "base_name.vm.g"
        for (var i = 0; i < parts.length - 1; i++) {
          binaryCandidates.add(parts.take(i + 1).join('.'));
        }
      }

      // look for a compiled binary.
      for (final candidate in binaryCandidates) {
        final sibling = File(p.join(dartDir, candidate));
        if (sibling.existsSync()) {
          return _register(entryPoint, sibling.absolute.path, const []);
        }
      }
    }

    if (!File(program).existsSync()) {
      // not found
      throw WorkerException('Worker program not found: $program.');
    }

    return isDart
        ? _register(entryPoint, 'dart', ['run', program])
        : _register(entryPoint, program, const []);
  }

  final String exe;
  final List<String> args;
  final ProcessStart? startProcess;

  Future<Process> start() => (startProcess ?? Process.start)(exe, args);

  static final _cache = <IpcEntryPoint, IpcProcess>{};

  static IpcProcess _register(
          IpcEntryPoint entryPoint, String exe, List<String> args) =>
      (_cache[entryPoint] = IpcProcess._(entryPoint.startProcess, exe, args));
}
