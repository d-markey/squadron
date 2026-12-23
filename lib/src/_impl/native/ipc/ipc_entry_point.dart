import 'dart:io';

import '../../../worker/entry_point.dart' as worker;

typedef ProcessStart = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
  bool includeParentEnvironment,
  bool runInShell,
  ProcessStartMode mode,
});

class IpcEntryPoint extends worker.EntryPoint {
  const IpcEntryPoint(this.program, {this.startProcess});

  final String program;
  final ProcessStart? startProcess;
}
