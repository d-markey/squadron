part of '_channel.dart';

/// [Channel] implementation for the Native world.
final class _VmChannel implements Channel {
  _VmChannel._(this._sendPort, this.logger, this.exceptionManager);

  /// [SendPort] to communicate with the [Isolate] if the channel is owned by
  /// the worker owner. Otherwise, [SendPort] to return values to the client.
  final SendPort _sendPort;

  InProcPlatformThread? _thread;
  final _activeConnections = <ForwardStreamController<WorkerResponse>>[];

  @override
  final ExceptionManager exceptionManager;

  @override
  final Logger? logger;

  @override
  bool get supportsSharedMemory => false;

  final _closed = Completer<void>();

  @override
  Future<void> get closed => _closed.future;

  /// [Channel] serialization in Native world returns the [SendPort].
  @override
  InProcPlatformChannel serialize() => _sendPort;

  /// [Channel] sharing in native world returns a [_VmForwardChannel].
  @override
  Channel share() =>
      _VmForwardChannel._(_sendPort, ReceivePort(), logger, exceptionManager);

  void _postRequest(WorkerRequest req, {bool force = false}) {
    if (_closed.isCompleted && !force) {
      throw SquadronErrorImpl.create('Channel is closed');
    }
    try {
      req.cancelToken?.ensureStarted();
      req.wrapInPlace();
      _sendPort.send(req);
    } catch (ex, st) {
      logger?.e(() => 'Failed to post request $req: $ex');
      throw SquadronErrorImpl.create('Failed to post request: $ex', st);
    }
  }

  /// Sends a termination [WorkerRequest] to the [Isolate].
  @override
  Future<void> close() {
    if (!_closed.isCompleted) {
      _postRequest(WorkerRequest.stop());
      _closed.complete();
    }
    return _closed.future;
  }

  /// Sends a close stream [WorkerRequest] to the [Isolate].
  @override
  void cancelStream(StreamId streamId) {
    _postRequest(WorkerRequest.cancelStream(streamId), force: true);
  }

  /// Sends a cancel token [WorkerRequest] to the [Isolate].
  @override
  void cancelToken(SquadronCancelationToken? token) {
    if (token != null) {
      _postRequest(WorkerRequest.cancel(token), force: true);
    }
  }

  void _enter(ForwardStreamController<WorkerResponse> controller) {
    _activeConnections.add(controller);
  }

  void _leave(ForwardStreamController<WorkerResponse> controller) {
    _activeConnections.remove(controller);
    controller.close();
  }

  Stream<dynamic> _getResponseStream(
    ReceivePort port,
    WorkerRequest req,
    void Function(WorkerRequest) post, {
    required bool streaming,
  }) {
    final command = req.command;

    // send the request, return a stream of responses
    Stream<WorkerResponse> $sendRequest() {
      late final ForwardStreamController<WorkerResponse> controller;

      void $forwardError(Object error, [StackTrace? st]) =>
          controller.safeAddError(SquadronException.from(error, st, command));

      controller = ForwardStreamController(onListen: () {
        // do nothing if the controller is closed already
        if (controller.isClosed) return;

        // bind the controller
        controller.attachSubscription(port.cast<WorkerResponse>().listen(
              controller.safeAdd,
              onError: $forwardError,
              onDone: () => _leave(controller),
              cancelOnError: false,
            ));

        // send the request
        try {
          _enter(controller);
          post(req);
        } catch (ex, st) {
          $forwardError(ex, st);
          _leave(controller);
        }
      }, onCancel: () {
        _leave(controller);
      });
      return controller.stream;
    }

    // return a stream of decoded responses
    final res = ResultStream(this, req, $sendRequest, streaming);
    res.done.whenComplete(() => port.close()).ignore();
    return res.stream;
  }

  /// creates a [ReceivePort] and a [WorkerRequest] and sends it to the
  /// [Isolate]. This method expects a single value from the [Isolate]
  @override
  Future<dynamic> sendRequest(
    int command,
    List args, {
    SquadronCancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) {
    final completer = Completer();
    late final StreamSubscription sub;

    void $success(dynamic data) {
      sub.cancel().whenComplete(() => completer.safeComplete(data));
    }

    void $failure(Object ex, [StackTrace? st]) {
      sub.cancel().whenComplete(() => completer.safeCompleteError(ex, st));
    }

    void $done() {
      sub.cancel().whenComplete(() {
        if (!completer.isCompleted) {
          $failure(WorkerException('No response from worker', null, command));
        }
      });
    }

    final receiver = ReceivePort();
    final req = WorkerRequest.userCommand(
        receiver.sendPort, command, args, token, inspectResponse);
    sub = _getResponseStream(receiver, req, _postRequest, streaming: false)
        .listen($success, onError: $failure, onDone: $done);
    return completer.future;
  }

  /// Creates a [ReceivePort] and a [WorkerRequest] and sends it to the
  /// [Isolate]. This method expects a stream of values from the [Isolate].
  /// The [Isolate] must send a [WorkerResponse.endOfStream] to close the
  /// [Stream].
  @override
  Stream<dynamic> sendStreamingRequest(
    int command,
    List args, {
    SquadronCancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) {
    final receiver = ReceivePort();
    final req = WorkerRequest.userCommand(
        receiver.sendPort, command, args, token, inspectResponse);
    return _getResponseStream(receiver, req, _postRequest, streaming: true);
  }
}
