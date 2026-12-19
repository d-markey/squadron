import 'package:squadron/squadron.dart';

import '../../worker_services/shared_memory/shared_mem_service.dart';

void main() {
  runWorkerService(
    (_) => SharedMemoryService(),
  );
}
