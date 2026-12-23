import 'dart:io';

import 'package:squadron/squadron.dart';
import 'package:squadron/squadron_ipc.dart';

import 'hello_world_worker_service.dart';

/// Use squadron_builder to generate this code.
/// Manual implementation is discouraged.
///
/// See https://github.com/d-markey/squadron_builder/tree/main/example/hello_world
///
/// Initializes the HelloWorldWorkerService running in the worker thread.
const inProcEntryPoint = InProcEntryPoint(_start);

void _start(WorkerRequest command) => runWorkerService(
      (_) => HelloWorldWorkerService(),
      command,
    );

const ipcEntryPoint = IpcEntryPoint('~/hello_world_worker_vm_entrypoint.dart');

void main() async {
  // NEVER use "print()" in IPC workers. Squadron communicates with IPC workers
  // over stdin/stdout, so messages sent to stdout will break the communication
  // protocol. You may write to stderr.
  stderr.writeln('IPC Worker starting...');
  runWorkerProcess((_) => HelloWorldWorkerService());
}
