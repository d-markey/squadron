import 'dart:async';
import 'dart:io' as current_process show pid;

import 'package:squadron/squadron.dart';

import 'squadron_version.dart';

class HelloWorldService with SquadronVersion implements WorkerService {
  Future<String> sayHello(String? name, {int delayInSec = 0}) async {
    if (delayInSec > 0) {
      await Future.delayed(Duration(seconds: delayInSec));
    }
    name = name?.trim() ?? '';
    name = name.isEmpty ? 'World' : name;
    return 'Hello, $name from process ${current_process.pid.hex} [${current_process.pid}] / thread $threadId!';
  }

  Stream<String> sayHellos(List<String> names) async* {
    for (var name in names) {
      yield 'Hello, $name from process ${current_process.pid.hex} [${current_process.pid}] / thread $threadId!';
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  static const sayHelloCommand = 1;
  static const sayHellosCommand = 2;

  OperationsMap? _operations;

  @override
  OperationsMap get operations => (_operations ??= OperationsMap({
        SquadronVersion.versionCommand: (r) => getVersion(),
        sayHelloCommand: (r) => sayHello($toString(r.args[0] ?? ''),
            delayInSec: $toInt(r.args[1] ?? 0)),
        sayHellosCommand: (r) => sayHellos($toListOfStrings(r.args[0])),
      }));

  static final $toBool = squadron.converter.value<bool>();
  static final $toInt = squadron.converter.value<int>();
  static final $toString = squadron.converter.value<String>();
  static final $toListOfStrings = squadron.converter.list<String>();
}
