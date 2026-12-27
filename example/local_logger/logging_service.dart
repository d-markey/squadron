import 'dart:async';

import 'package:squadron/squadron.dart';

// The service interface
abstract class LoggingService implements WorkerService {
  Future<void> log(String threadId, Object message);

  static const logCommand = 1;

  @override
  late final OperationsMap operations = OperationsMap({
    LoggingService.logCommand: (req) =>
        log(squadron.converter.value<String>()(req.args[0]), req.args[1]),
  });
}

// The service implementation
class LoggingServiceImpl extends LoggingService {
  int _pending = 0;

  Future<void> flush() async {
    while (_pending > 0) {
      await Future.delayed(Duration.zero);
    }
  }

  @override
  Future<void> log(String threadId, Object message) {
    _pending++;

    return Future.value().then((_) {
      print('[LOG ${DateTime.now()}] [$threadId] $message');
      _pending--;
    });
  }
}

// The service client: this class will be used in workers that need to call the service implementation
class LoggingClient extends WorkerClient implements LoggingService {
  LoggingClient(super.channel, {super.concurrencySettings});

  @override
  Future<void> log(String threadId, Object message) =>
      send(LoggingService.logCommand, args: [threadId, message]);
}
