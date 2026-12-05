import 'dart:async';

import 'package:cancelation_token/cancelation_token.dart';
import 'package:logger/web.dart';
import 'package:synchronize/synchronize.dart';
import 'package:using/using.dart';

import '../_impl/xplat/_forward_completer.dart';
import '../_impl/xplat/_forward_stream_controller.dart';
import '../channel.dart';
import '../exceptions/exception_manager.dart';
import '../exceptions/squadron_exception.dart';
import '../exceptions/task_terminated_exception.dart';
import '../exceptions/worker_exception.dart';
import '../invoker.dart';
import '../iworker.dart';
import '../stats/worker_stat.dart';
import '../tokens/_squadron_cancelation_token_manager.dart';
import '../tokens/cancelation_token_manager.dart';
import '../typedefs.dart';
import '../worker/worker_request.dart';
import '../worker_service.dart';
import 'entry_point.dart';

part 'worker.stats.dart';

/// Base worker class.
///
/// This base class takes care of creating the [Channel] and firing up the
/// worker. Typically, derived classes should add proxy methods sending
/// [WorkerRequest]s to the worker.
abstract class Worker
    with Releasable
    implements WorkerService, IWorker, Invoker {
  /// Creates a [Worker] with the specified entrypoint.
  Worker(
    this._entryPoint, {
    PlatformThreadHook? threadHook,
    ExceptionManager? exceptionManager,
    int? maxParallel,
    CancelationTokenManager? cancelationTokenManager,
  })  : _threadHook = threadHook,
        exceptionManager = exceptionManager ?? ExceptionManager(),
        _cancelationTokenManager =
            (cancelationTokenManager as SquadronCancelationTokenManager?) ??
                SquadronCancelationTokenManager(
                    maxParallel: (maxParallel != null && maxParallel >= 1)
                        ? maxParallel
                        : 50) {
    _semaphore = Semaphore(this.maxParallel, maxCount: maxParallel);
    _stats = _Stats(this);
  }

  @override
  void release() {
    stop();
    super.release();
  }

  /// The [Worker]'s entry point; typically, a top-level function in native
  /// world or the Uri to a JavaScript file in browser world.
  final EntryPoint _entryPoint;

  @override
  Logger? channelLogger;

  @override
  final ExceptionManager exceptionManager;

  final PlatformThreadHook? _threadHook;

  late final Semaphore _semaphore;

  /// Maximum parallel tasks on this worker.
  int get maxParallel => _cancelationTokenManager.maxParallel;

  /// Token manager for this worker (readonly).
  final SquadronCancelationTokenManager _cancelationTokenManager;

  /// The [Worker]'s start arguments.
  List? getStartArgs();

  late final _Stats _stats;

  bool get isStopped => _stats.isStopped;

  /// [Worker] statistics.
  WorkerStat getStats() => _stats.snapshot;

  /// Returns true if the [Worker] is connected i.e., it has a valid [Channel].
  /// Returns false otherwise.
  bool get isConnected => _channel != null;

  /// Shared [Channel] that can be used to communicate with the worker.
  Channel? getSharedChannel() => _channel?.share();

  Channel? _channel;
  Future<Channel>? _openChannel;

  /// Sends a workload to the worker.
  @override
  Future<dynamic> send(
    int command, {
    List args = const [],
    CancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) {
    token?.throwIfCanceled();
    final channel = _channel;
    return (channel != null && token == null)
        ? _sendUncancelable(channel, command,
            args: args,
            inspectRequest: inspectRequest,
            inspectResponse: inspectResponse)
        : _sendAsync(command,
            args: args,
            token: token,
            inspectRequest: inspectRequest,
            inspectResponse: inspectResponse);
  }

  Future<dynamic> _sendAsync(
    int command, {
    List args = const [],
    CancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) async {
    // start the worker and get the channel
    final channel = await start();

    if (token == null) {
      return _sendUncancelable(channel, command,
          args: args,
          inspectRequest: inspectRequest,
          inspectResponse: inspectResponse);
    }

    // the semaphore will be released via the completer
    final semaphore = await _semaphore.enter();

    final completer = ForwardCompleter();
    final squadronToken = _cancelationTokenManager.getOrCreate(token, channel);

    squadronToken?.onCanceled.then((ex) {
      channel.cancelToken(squadronToken);
      completer.failure(SquadronException.from(ex, null, command));
    });

    _stats.beginWork();
    completer.future.whenComplete(() {
      _stats.endWork();
      _cancelationTokenManager.release(squadronToken);
      semaphore.leave();
    }).ignore();

    try {
      final res = await channel.sendRequest(
        command,
        args,
        token: squadronToken,
        inspectRequest: inspectRequest,
        inspectResponse: inspectResponse,
      );
      completer.success(res);
    } catch (ex, st) {
      _stats.failed();
      completer.failure(SquadronException.from(ex, st, command));
    }

    return completer.future;
  }

  Future<dynamic> _sendUncancelable(
    Channel channel,
    int command, {
    List args = const [],
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) {
    _stats.beginWork();
    return _semaphore.enter().asFuture().then((semaphore) {
      try {
        return channel
            .sendRequest(
          command,
          args,
          inspectRequest: inspectRequest,
          inspectResponse: inspectResponse,
        )
            .catchError((ex, st) {
          _stats.failed();
          throw SquadronException.from(ex, st, command);
        }).whenComplete(() {
          _stats.endWork();
          semaphore.leave();
        });
      } catch (ex, st) {
        _stats.failed();
        _stats.endWork();
        semaphore.leave();
        throw SquadronException.from(ex, st, command);
      }
    });
  }

  /// Sends a streaming workload to the worker.
  @override
  Stream<dynamic> stream(
    int command, {
    List args = const [],
    CancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) {
    token?.throwIfCanceled();

    final squadronToken = _cancelationTokenManager.getOrCreate(token, _channel);

    late final ForwardStreamController controller;

    squadronToken?.onCanceled.then((ex) {
      if (!controller.isClosed) {
        controller.subscription?.cancel();
        controller.safeAddError(ex, null, command);
        controller.close();
      }
      _channel?.cancelToken(squadronToken);
    });

    controller = ForwardStreamController(
      onListen: () async {
        ReleasableToken? semaphore;
        try {
          if (controller.isClosed) {
            _cancelationTokenManager.release(squadronToken);
            return;
          }
          squadronToken?.throwIfCanceled();
          final channel = _channel ?? await start();
          if (controller.isClosed) {
            _cancelationTokenManager.release(squadronToken);
            return;
          }

          // the semaphore will be released via the controller's done event
          semaphore = await _semaphore.enter();

          if (controller.isClosed) {
            _cancelationTokenManager.release(squadronToken);
            semaphore.leave();
            return;
          }

          _stats.beginWork();
          controller.done.whenComplete(() {
            _stats.endWork();
            _cancelationTokenManager.release(squadronToken);
            semaphore!.leave();
          }).ignore();

          controller.attachSubscription(
            channel
                .sendStreamingRequest(command, args,
                    token: squadronToken,
                    inspectRequest: inspectRequest,
                    inspectResponse: inspectResponse)
                .listen(controller.safeAdd,
                    onError: (ex, st) =>
                        controller.safeAddError(ex, st, command),
                    onDone: controller.close,
                    cancelOnError: false),
          );
        } catch (ex, st) {
          _stats.failed();
          _cancelationTokenManager.release(squadronToken);
          controller.subscription?.cancel();
          controller.safeAddError(ex, st, command);
          controller.close();
        }
      },
      onCancel: () {
        controller.close();
      },
    );

    return controller.stream;
  }

  /// Creates a [Channel] and starts the worker using the [_entryPoint].
  @override
  Future<Channel> start() {
    if (_stats.isStopped) {
      throw WorkerException('Invalid state: worker is stopped');
    }

    if (_channel != null) {
      return Future.value(_channel!);
    }

    return _openChannel ??= Channel.open(
      exceptionManager,
      channelLogger,
      _entryPoint,
      getStartArgs() ?? const [],
      _threadHook,
      _cancelationTokenManager.serializeSlots(),
    ).then((channel) {
      _channel = channel;
      _stats.start();
      return channel;
    });
  }

  /// Stops this worker.
  @override
  void stop() {
    if (!_stats.isStopped) {
      channelLogger?.d('Stop worker');
      _stats.stop();
      _openChannel = null;
      _channel?.close();
      _channel = null;
    }
  }

  /// Terminates this worker.
  @override
  void terminate([TaskTerminatedException? ex]) {
    // terminate channel and stop worker
    ex ??= TaskTerminatedException('Worker has been terminated');
    _channel?.terminate(ex);
    stop();
  }

  /// Workers do not need an [operations] map.
  @override
  OperationsMap get operations => WorkerService.noOperations;
}

extension on ReleasableToken {
  void leave() => !isReleased ? release() : null;
}

extension<T> on FutureOr<T> {
  Future<T> asFuture() => switch (this) {
        Future<T> future => future,
        T value => Future.value(value),
      };
}
