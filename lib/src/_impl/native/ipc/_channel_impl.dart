part of '_channel.dart';

class IpcChannel implements Channel {
  IpcChannel(StreamTransport transport, this._process, this.logger,
      this.exceptionManager)
      : _transport = transport,
        _multiplexer = ChannelMultiplexer(transport) {
    _subscription = _multiplexer.messages.listen(_handleMultiplexedMessage);
  }

  // ignore: unused_field
  final StreamTransport _transport;
  final Process _process;
  final ChannelMultiplexer _multiplexer;
  late final StreamSubscription<MultiplexedMessage> _subscription;

  int _nextChannelId = 1;
  final _pendingRequests = <int, Completer<WorkerResponse>>{};
  final _activeStreams = <int, ForwardStreamController<WorkerResponse>>{};

  @override
  final ExceptionManager exceptionManager;

  @override
  final Logger? logger;

  @override
  bool get supportsSharedMemory => false;

  final _closed = Completer<void>();

  @override
  Future<void> get closed => _closed.future;

  @override
  PlatformChannel serialize() => throw UnsupportedError(
      'IPC channels cannot be serialized across isolates');

  @override
  Channel share() => throw UnsupportedError('IPC channels cannot be shared');

  void _handleMultiplexedMessage(MultiplexedMessage msg) {
    if (msg.type == MessageType.response) {
      final completer = _pendingRequests.remove(msg.channelId);
      if (completer != null && !completer.isCompleted) {
        final resp = msg.payload is WorkerResponse
            ? msg.payload as WorkerResponse
            : WorkerResponse.from(msg.payload);
        completer.complete(resp);
      } else {
        final streamController = _activeStreams[msg.channelId];
        if (streamController != null && !streamController.isClosed) {
          final resp = msg.payload is WorkerResponse
              ? msg.payload as WorkerResponse
              : WorkerResponse.from(msg.payload);
          streamController.safeAdd(resp);
          if (resp.endOfStream) {
            streamController.close();
            _activeStreams.remove(msg.channelId);
          }
        }
      }
    } else if (msg.type == MessageType.controlSignal) {
      if (msg.controlSignal == ControlSignal.endOfStream) {
        final streamController = _activeStreams.remove(msg.channelId);
        streamController?.close();
      } else if (msg.controlSignal == ControlSignal.error) {
        final completer = _pendingRequests.remove(msg.channelId);
        final err = msg.payload is SquadronException
            ? msg.payload as SquadronException
            : WorkerException(msg.payload.toString(), null);
        completer?.completeError(err);
        final streamController = _activeStreams.remove(msg.channelId);
        streamController?.safeAddError(err);
        streamController?.close();
      } else if (msg.controlSignal == ControlSignal.log) {
        final log = LogEventSerializationExt.deserialize(msg.payload as List?);
        if (log != null) {
          logger?.log(log.level, log.message,
              time: log.time, error: log.error, stackTrace: log.stackTrace);
        }
      }
    }
  }

  void _postRequest(int channelId, WorkerRequest req) {
    if (_closed.isCompleted) {
      throw SquadronErrorImpl.create('Channel is closed');
    }
    try {
      req.cancelToken?.ensureStarted();
      _multiplexer.send(channelId, MessageType.request, payload: req);
    } catch (ex, st) {
      logger?.e(() => 'Failed to post request $req: $ex');
      throw SquadronErrorImpl.create('Failed to post request: $ex', st);
    }
  }

  @override
  Future<void> close() async {
    if (!_closed.isCompleted) {
      _closed.complete();
      await _subscription.cancel();
      await _multiplexer.close();
      try {
        await _process.stdin.close();
      } catch (_) {}
      try {
        await _process.exitCode.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        try {
          _process.kill();
        } catch (_) {}
      } catch (_) {}
    }
  }

  @override
  void cancelStream(StreamId streamId) {
    _multiplexer.send(streamId.handle, MessageType.controlSignal,
        controlSignal: ControlSignal.cancellation);
  }

  @override
  void cancelToken(SquadronCancelationToken? token) {
    if (token != null) {
      _multiplexer.send(0, MessageType.controlSignal,
          controlSignal: ControlSignal.cancellation, payload: token.id);
    }
  }

  Stream<dynamic> _getResponseStream(
    WorkerRequest req, {
    required bool streaming,
  }) {
    Stream<WorkerResponse> $sendRequest() {
      late final ForwardStreamController<WorkerResponse> controller;
      int channelId = 0;

      void $forwardError(Object error, [StackTrace? st]) => controller
          .safeAddError(SquadronException.from(error, st, req.command));

      controller = ForwardStreamController(
        onListen: () {
          if (controller.isClosed) return;

          channelId = _nextChannelId++;
          _activeStreams[channelId] = controller;
          try {
            _postRequest(channelId, req);
          } catch (ex, st) {
            $forwardError(ex, st);
            _activeStreams.remove(channelId);
            controller.close();
          }
        },
        onCancel: () {
          if (channelId > 0) {
            _activeStreams.remove(channelId);
          }
          controller.close();
        },
      );

      return controller.stream;
    }

    final res = ResultStream(this, req, $sendRequest, streaming);
    return res.stream;
  }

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

    final req =
        WorkerRequest.userCommand(null, command, args, token, inspectResponse);
    sub = _getResponseStream(req, streaming: false)
        .listen($success, onError: $failure, onDone: $done);
    return completer.future;
  }

  @override
  Stream<dynamic> sendStreamingRequest(
    int command,
    List args, {
    SquadronCancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) {
    final req =
        WorkerRequest.userCommand(null, command, args, token, inspectResponse);
    return _getResponseStream(req, streaming: true);
  }
}
