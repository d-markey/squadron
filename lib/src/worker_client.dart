import 'dart:async';

import 'package:cancelation_token/cancelation_token.dart';
import 'package:using/using.dart';

import 'channel.dart';
import 'concurrency_settings.dart';
import 'invoker.dart';
import 'tokens/_squadron_cancelation_token_manager.dart';
import 'typedefs.dart';
import 'worker/worker_request.dart';
import 'worker_service.dart';

/// Base class used to communicate with a [Worker] over a [Channel].
///
/// Typically, derived classes should add proxy methods sending [WorkerRequest]s to the worker.
class WorkerClient with Releasable implements WorkerService, Invoker {
  /// Create a client for a [Worker]. The [channel] passed to this client must have been obtained
  /// from the target [Worker].
  WorkerClient(this.channel, {ConcurrencySettings? concurrencySettings})
      : _cancelationTokenManager = SquadronCancelationTokenManager(
            maxParallel:
                (concurrencySettings ?? ConcurrencySettings.oneCpuThread)
                    .maxParallel);

  /// The [Channel] to communicate with the [Worker].
  final Channel channel;

  /// Token manager for this client.
  final SquadronCancelationTokenManager _cancelationTokenManager;

  @override
  void release() {
    channel.close();
    super.release();
  }

  /// Sends a command to the [Worker].
  @override
  Future<dynamic> send(int command,
      {List args = const [],
      CancelationToken? token,
      bool inspectRequest = false,
      bool inspectResponse = false}) async {
    final squadronToken = _cancelationTokenManager.getOrCreate(token, channel);
    try {
      return await channel.sendRequest(command, args,
          token: squadronToken,
          inspectRequest: inspectRequest,
          inspectResponse: inspectResponse);
    } finally {
      _cancelationTokenManager.release(squadronToken);
    }
  }

  /// Sends a streaming command to the [Worker].
  @override
  Stream<dynamic> stream(int command,
      {List args = const [],
      CancelationToken? token,
      bool inspectRequest = false,
      bool inspectResponse = false}) {
    final squadronToken = _cancelationTokenManager.getOrCreate(token, channel);
    final controller = StreamController<dynamic>();
    late final StreamSubscription sub;
    sub = channel
        .sendStreamingRequest(command, args,
            token: squadronToken,
            inspectRequest: inspectRequest,
            inspectResponse: inspectResponse)
        .listen(
      controller.add,
      onError: controller.addError,
      onDone: () {
        _cancelationTokenManager.release(squadronToken);
        controller.close();
      },
      cancelOnError: false,
    );
    controller.onCancel = () {
      sub.cancel();
      _cancelationTokenManager.release(squadronToken);
    };
    return controller.stream;
  }

  /// Local worker clients do not need an [operations] map.
  @override
  final OperationsMap operations = WorkerService.noOperations;
}
