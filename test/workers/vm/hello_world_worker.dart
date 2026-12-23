import 'package:squadron/squadron.dart';
import 'package:squadron/squadron_ipc.dart';

import '../../worker_services/hello_world_service.dart';

final entryPoint = IpcEntryPoint('~/workers/vm/hello_world_worker.dart');

void main(List<String> args) {
  runWorkerProcess((_) => HelloWorldService());
}
