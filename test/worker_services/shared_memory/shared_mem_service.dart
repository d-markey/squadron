import 'dart:async';

import 'package:squadron/squadron.dart';

import '../squadron_version.dart';

import '_stub.dart'
    if (dart.library.io) '_vm.dart'
    if (dart.library.html) '_web.dart'
    if (dart.library.js) '_web.dart'
    if (dart.library.js_interop) '_web.dart';

SharedMem allocSharedMem() => SharedMem();

SharedMem? deserializeSharedMem(Object? handle) =>
    (handle == null) ? null : SharedMem.deserialize(handle);

class SharedMemoryService with SquadronVersion implements WorkerService {
  SharedMemoryService();

  FutureOr<bool> check(Object? handle) => SharedMem.checkHandle(handle);

  FutureOr<bool> flip(SharedMem? sm) {
    if (sm == null) throw "UNEXPECTED NULL SHARED MEMORY";

    var n = sm.read(0);
    if (n != 0) throw "UNEXPECTED VALUE: got $n, expected 0";

    sm.write(0, 1);

    n = sm.read(0);
    if (n != 1) throw "UNEXPECTED VALUE: got $n, expected 1";

    while (sm.read(0) != 2) {
      // CPU
    }

    while (sm.read(0) != 3) {
      sm.inc(1);
    }

    return true;
  }

  static const checkCommand = 1;
  static const flipCommand = 2;

  @override
  late final operations = OperationsMap({
    SquadronVersion.versionCommand: (r) => getVersion(),
    checkCommand: (r) => check(r.args[0]),
    flipCommand: (r) => flip(SharedMem.deserialize(r.args[0])),
  });
}
