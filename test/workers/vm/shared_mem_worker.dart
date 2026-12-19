import 'package:squadron/squadron.dart';

import '../../worker_services/shared_memory/shared_mem_service.dart';

final entryPoint = InProcEntryPoint(_start);

void _start(WorkerRequest command) {
  runWorkerService(
    (_) => SharedMemoryService(),
    command,
  );
}
