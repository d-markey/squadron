import 'dart:async';
import 'dart:io' as current_process show pid;

import 'package:squadron/squadron.dart';

import 'squadron_version.dart';

class HelloWorldService with SquadronVersion implements WorkerService {
  Future<String> sayHello(String? name,
      {int delayInSec = 0, bool echo = false}) async {
    if (delayInSec > 0) {
      await Future.delayed(Duration(seconds: delayInSec));
    }
    name = name?.trim() ?? '';
    name = name.isEmpty ? 'World' : name;
    if (echo) {
      print('Saying hello to $name');
    }
    return 'Hello, $name from process ${current_process.pid.hex} [${current_process.pid}] / thread $threadId!';
  }

  static const sayHelloCommand = 1;

  OperationsMap? _operations;

  @override
  OperationsMap get operations => (_operations ??= OperationsMap({
        SquadronVersion.versionCommand: (r) => getVersion(),
        sayHelloCommand: (r) => sayHello($toString(r.args[0] ?? ''),
            delayInSec: $toInt(r.args[1] ?? 0),
            echo: $toBool(r.args[2] ?? false)),
      }));

  static final $toBool = Squadron.converter.value<bool>();
  static final $toInt = Squadron.converter.value<int>();
  static final $toString = Squadron.converter.value<String>();
}
