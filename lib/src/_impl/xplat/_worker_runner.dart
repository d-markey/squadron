import 'dart:async';

import 'package:logger/web.dart';

import '../../build_options.dart';
import '../../exceptions/squadron_error.dart';
import '../../exceptions/squadron_exception.dart';
import '../../local_worker/local_worker.dart';
import '../../service_installer.dart';
import '../../tokens/_squadron_cancelation_token.dart';
import '../../tokens/_worker_cancelation_token_manager.dart';
import '../../typedefs.dart';
import '../../worker/worker_channel.dart';
import '../../worker/worker_message.dart';
import '../../worker/worker_request.dart';
import '../../worker_service.dart';
import '_internal_logger.dart';

class WorkerRunner {
  /// Constructs a new worker runner.
  WorkerRunner(this._terminate);

  void Function(WorkerRunner) _terminate;

  final internalLogger =
      BuildOptions.withInternalLogging ? InternalLogger() : null;

  WorkerService? _service;
  OperationsMap? _operations;

  WorkerCancelationTokenManager? _cancelationTokenManager;

  bool _terminationRequested = false;
  int _executing = 0;

  final _streamCancelers = <StreamId, StreamCanceler>{};

  void Function(OutputEvent)? _logForwarder;

  /// Constructs a new worker runner for a [localWorker].
  factory WorkerRunner.local(LocalWorker localWorker) {
    final runner = WorkerRunner((r) {
      r.internalLogger?.t('Terminating local Worker');
      r._service = null;
      r._operations = null;
    });
    _checkOperations(localWorker.operations);
    runner._service = localWorker;
    runner._operations = localWorker.operations;
    return runner;
  }

  static void _checkOperations(OperationsMap ops) {
    final invalidKeys = ops.keys.where((k) => k <= 0).toList();
    if (invalidKeys.isNotEmpty) {
      throw SquadronErrorImpl.create(
        'Invalid command identifier${(invalidKeys.length > 1) ? 's' : ''} in service operations map: ${invalidKeys.join(', ')}. Command ids must be positive.',
      );
    }
  }

  /// Called by the platform worker upon startup, in response to a start
  /// [WorkerRequest]. [channelInfo] is an opaque object sent back from the
  /// platform worker to the Squadron [Worker] and used to communicate with the
  /// platform worker. Typically, [channelInfo] would be a [SendPort] (native)
  /// or a [MessagePort] (browser). [initializer] is called to build the
  /// [WorkerService] associated to the worker. The runner's [_service] map
  /// will be set with operations from the service.
  Future<void> connect(WorkerRequest? startRequest, PlatformChannel channelInfo,
      WorkerInitializer initializer) async {
    late final WorkerChannel? channel;
    try {
      startRequest?.unwrapInPlace(internalLogger, null);
      channel = startRequest?.channel;

      if (startRequest == null) {
        throw SquadronErrorImpl.create('Missing connection request');
      } else if (channel == null) {
        throw SquadronErrorImpl.create('Missing client for connection request');
      }

      if (BuildOptions.withCrossWorkerLogging && _logForwarder == null) {
        final logger = channel.log;
        _logForwarder = (event) => logger(event.origin);
        Logger.addOutputListener(_logForwarder!);
      }

      if (!startRequest.isConnection) {
        throw SquadronErrorImpl.create('Connection request expected');
      } else if (_service != null || _operations != null) {
        throw SquadronErrorImpl.create('Already connected');
      }

      var service = initializer(startRequest);
      if (service is Future<WorkerService>) service = await service;
      service as WorkerService;
      _checkOperations(service.operations);
      _service = service;
      _operations = service.operations;

      _cancelationTokenManager =
          WorkerCancelationTokenManager(startRequest.sharedMemoryHandle);

      channel.connect(channelInfo);

      if (service is ServiceInstaller) {
        _installCompleter = Completer<void>();
        try {
          final result = (service as ServiceInstaller).install();
          if (result is Future) await result;
        } catch (ex, st) {
          internalLogger?.e(() => 'Service installation failed: $ex');
          channel.error(ex, st);
          channel.closeStream();
          _installError = SquadronException.from(ex, st);
        } finally {
          _installCompleter?.complete();
        }
      }
    } catch (ex, st) {
      internalLogger?.e(() => 'Connection failed: $ex');
      channel?.error(ex, st);
      _exit();
    }
  }

  Completer<void>? _installCompleter;
  SquadronException? _installError;

  /// [WorkerRequest] handler dispatching commands according to the
  /// [_service] map. Make sure this method doesn't throw.
  void processRequest(WorkerRequest request) async {
    WorkerChannel? channel;
    try {
      request.unwrapInPlace(internalLogger, _cancelationTokenManager);
      channel = request.channel;

      if (request.isTermination) {
        // terminate the worker
        return _shutdown();
      }

      // check installation result if necessary
      final pendingInstallation = _installCompleter?.future;
      if (pendingInstallation != null) {
        await pendingInstallation;
        _installCompleter = null;
      }

      if (_installError != null) {
        // service installation failed
        throw _installError!;
      }

      // ==== these requests do not send a response ====

      if (request.isTokenCancelation) {
        // cancel a token
        final token = request.cancelToken!;
        return _cancelationTokenManager?.updateToken(token);
      } else if (request.isStreamCancelation) {
        // cancel a stream
        final canceler = _streamCancelers[request.streamId];
        return canceler?.call();
      }

      // make sure the worker is connected

      if (request.isConnection) {
        // connection requests are handled by connect().
        throw SquadronErrorImpl.create(
            'Unexpected connection request: $request');
      }

      // find the operation matching the request command
      final cmd = request.command, op = _operations![cmd];
      if (op == null) {
        // unknown command, or commands are not available yet (maybe connect() wasn't called or awaited)
        throw SquadronErrorImpl.create((_operations == null)
            ? 'Worker service is not ready'
            : 'Unknown command: $cmd');
      }

      // ==== other requests require a client to send the response ====

      if (channel == null) {
        throw SquadronErrorImpl.create('Missing client for request: $request');
      }

      final token = request.cancelToken;
      token?.throwIfCanceled();

      // start monitoring execution
      final tokenRef = _begin(request);
      try {
        // process
        var result = op(request);
        if (result is Future) {
          result = await result;
        }

        final reply = request.reply!;
        if (result is Stream && channel.canStream(result)) {
          // result is a stream: forward data to the client
          final replyWithError = channel.error;
          void $postError(Object exception, [StackTrace? stackTrace]) {
            replyWithError(exception, stackTrace, cmd);
          }

          Future<void> post(data) async {
            try {
              final res = reply(data);
              if (res is Future) await res;
            } catch (ex, st) {
              $postError(ex, st);
            }
          }

          await _pipe(result, channel, post, $postError, token);
        } else {
          // result is a value: send to the client
          final res = reply(result);
          if (res is Future) await res;
        }
      } finally {
        // stop monitoring execution
        _done(tokenRef);
      }
    } catch (ex, st) {
      if (channel != null) {
        channel.error(ex, st, request.command);
      } else {
        internalLogger?.e('Unhandled error: $ex');
      }
    }
  }

  void cancelStream(int streamId) {
    final canceler = _streamCancelers[StreamId.from(streamId)];
    canceler?.call();
  }

  void cancelToken(String tokenId) {
    _cancelationTokenManager?.cancelById(tokenId);
  }

  /// Starts monitoring execution of this [request]. If the request contains a
  /// cancelation token, it is overridden with a [CancelationTokenReference]
  /// and this reference is returned to the sender. Otherwise, returns
  /// [CancelationTokenReference.noToken].
  SquadronCancelationToken _begin(WorkerRequest request) {
    _executing++;
    return _cancelationTokenManager?.beginTask(request) ??
        SquadronCancelationToken.noToken;
  }

  /// Stops monitoring execution and releases the [tokenRef].
  void _done(SquadronCancelationToken tokenRef) {
    _cancelationTokenManager?.endTask(tokenRef);
    _executing--;
    if (_terminationRequested && _executing == 0) {
      _unmount();
    }
  }

  /// Forwards stream events to client.
  Future<void> _pipe(
    Stream<dynamic> stream,
    WorkerChannel channel,
    void Function(dynamic) post,
    void Function(Object exception, [StackTrace? stackTrace]) postError,
    SquadronCancelationToken? token,
  ) {
    late final StreamSubscription subscription;
    final done = Completer();

    late final StreamId streamId;

    // send endOfStream to client
    Future<void> onDone() {
      _unregisterStreamCanceler(streamId);
      channel.closeStream();
      return subscription.cancel().whenComplete(done.complete);
    }

    final bool Function() checkToken;
    if (token == null) {
      checkToken = () => true;
    } else {
      checkToken = () {
        final ex = token.exception;
        if (ex != null) {
          postError(ex);
          onDone();
        }
        return (ex == null);
      };
    }

    // register stream canceler callback and connect stream with client
    streamId = _registerStreamCanceler(onDone);
    post(streamId);
    if (checkToken()) {
      // start forwarding messages to the client
      subscription = stream.listen(
        (data) {
          if (checkToken()) post(data);
        },
        onError: (ex, st) {
          if (checkToken()) postError(ex, st);
        },
        onDone: onDone,
        cancelOnError: false,
      );
    }

    return done.future;
  }

  /// Assigns a stream ID to the stream canceler callback and registers the
  /// callback.
  StreamId _registerStreamCanceler(StreamCanceler canceler) {
    final streamId = StreamId.next();
    _streamCancelers[streamId] = canceler;
    return streamId;
  }

  /// Unregisters the stream canceled callback associated to the [streamId].
  void _unregisterStreamCanceler(StreamId streamId) {
    _streamCancelers.remove(streamId);
  }

  /// Terminates the worker if there is no pending execution. Otherwise, marks
  /// the worker as terminating and termination will be effective when all
  /// pending executions have completed.
  void _shutdown() {
    _terminationRequested = true;
    if (_executing == 0) {
      _unmount();
    }
  }

  // should not throw
  void _unmount() async {
    try {
      // uninstall the service if necessary
      if (_service is ServiceInstaller) {
        // check installation result
        final pendingInstallation = _installCompleter?.future;
        if (pendingInstallation != null) {
          await pendingInstallation;
          _installCompleter = null;
        }
        if (_installError == null) {
          // uninstall iif the service installed succesfuly
          await (_service as ServiceInstaller).uninstall();
        }
      }
    } catch (ex) {
      internalLogger?.e('Service uninstallation failed with error: $ex');
    } finally {
      _exit();
    }
  }

  // should not throw
  void _exit() {
    try {
      _terminate(this);
    } catch (ex) {
      internalLogger?.e('Worker termination failed with error: $ex');
    }
    if (BuildOptions.withCrossWorkerLogging && _logForwarder != null) {
      Logger.removeOutputListener(_logForwarder!);
    }
  }
}
