import 'dart:async';

import 'package:squadron/squadron.dart';

import 'hello_world_service.dart';
import 'squadron_version.dart';

base class HelloWorldWorkerPool extends WorkerPool<HelloWorldWorker>
    with PoolVersion<HelloWorldWorker>
    implements HelloWorldService {
  HelloWorldWorkerPool(EntryPoint entryPoint,
      [ConcurrencySettings? concurrencySettings,
      ExceptionManager? exceptionManager])
      : super(
          (em, ctm) => HelloWorldWorker(
            entryPoint,
            exceptionManager: em,
            cancelationTokenManager: ctm,
          ),
          concurrencySettings:
              concurrencySettings ?? ConcurrencySettings.fourIoThreads,
          exceptionManager: exceptionManager,
        );

  @override
  Future<String> sayHello(String? name,
          {int delayInSec = 0, bool echo = false}) =>
      execute((w) => w.sayHello(name, delayInSec: delayInSec, echo: echo));

  @override
  Stream<String> sayHellos(List<String> names) =>
      stream((w) => w.sayHellos(names));
}

base class HelloWorldWorker extends Worker
    with WorkerVersion
    implements HelloWorldService {
  HelloWorldWorker(super.entryPoint,
      {super.exceptionManager, super.cancelationTokenManager});

  @override
  List<dynamic>? getStartArgs() => const [];

  @override
  Future<String> sayHello(String? name,
          {int delayInSec = 0, bool echo = false}) =>
      send(HelloWorldService.sayHelloCommand, args: [name, delayInSec, echo])
          .then(HelloWorldService.$toString);

  @override
  Stream<String> sayHellos(List<String> names) =>
      stream(HelloWorldService.sayHellosCommand, args: [names])
          .map(HelloWorldService.$toString);
}
