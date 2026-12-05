import 'dart:async';

import '../../channel.dart';
import '../../exceptions/squadron_error.dart';
import '../../exceptions/squadron_exception.dart';
import '../../worker/worker_message.dart';
import '../../worker/worker_request.dart';
import '../../worker/worker_response.dart';
import '_forward_stream_controller.dart';

class ResultStream {
  ResultStream(
    Channel channel,
    WorkerRequest req,
    Stream<WorkerResponse> Function() sendRequest,
    bool streaming,
  ) {
    final streamIdCompleter = streaming ? Completer<StreamId?>() : null;
    final command = req.command, token = req.cancelToken;

    void $decodeStreamOfResponses(WorkerResponse res) {
      if (!res.unwrapInPlace(channel)) return;

      final hasStreamId = streamIdCompleter!.isCompleted;
      if (res.endOfStream) {
        // handle endofStream
        if (!hasStreamId) {
          streamIdCompleter.complete(null);
          channel.logger
              ?.e('Invalid state: unexpected endOfStream for command $command');
          _controller.safeAddError(SquadronErrorImpl.create(
            'Invalid state: unexpected endOfStream',
            null,
            command,
          ));
        }
        _controller.close();
        return;
      }

      final error = res.error;
      if (error == null && !hasStreamId) {
        // the first result from a streaming operation is the stream ID
        streamIdCompleter.complete(StreamId.from(res.result));
      } else if (error != null) {
        _controller.safeAddError(error);
        if (!hasStreamId) {
          // if any error comes before the stream ID, somethind bad happened
          streamIdCompleter.complete(null);
          _controller.close();
          return;
        }
      } else {
        try {
          _controller.safeAdd(res.result);
        } catch (ex, st) {
          _controller.safeAddError(SquadronException.from(ex, st, command));
        }
      }

      final canceled = token?.exception;
      if (canceled != null) {
        _controller.safeAddError(canceled);
        _controller.close();
      }
    }

    void $decodeSingleResponse(WorkerResponse res) {
      if (!res.unwrapInPlace(channel)) return;

      final error = res.error;
      if (error != null) {
        _controller.safeAddError(error);
      } else {
        try {
          _controller.safeAdd(res.result);
        } catch (ex, st) {
          _controller.safeAddError(SquadronException.from(ex, st, command));
        }
      }

      _controller.close();
    }

    Future<void> $onCancel() async {
      if (streamIdCompleter != null) {
        final streamId = await streamIdCompleter.future;
        if (streamId != null) {
          channel.cancelStream(streamId);
        }
      }
      await _controller.subscription?.cancel();
    }

    void $closeWithError(Object error, [StackTrace? st]) {
      _controller.safeAddError(SquadronException.from(error, st, command));
      _controller.close();
    }

    void $onListen() {
      try {
        // do not send the request if the token is already canceled
        token?.throwIfCanceled();
        // send the request and start decoding responses
        _controller.attachSubscription(sendRequest().listen(
          streaming ? $decodeStreamOfResponses : $decodeSingleResponse,
          onError: $closeWithError,
          onDone: _controller.close,
          cancelOnError: false,
        ));
      } catch (ex, st) {
        $closeWithError(ex, st);
      }
    }

    _controller = ForwardStreamController<dynamic>(
      onListen: $onListen,
      onCancel: () => _cancelFuture = $onCancel(),
    );
  }

  late final ForwardStreamController<dynamic> _controller;
  Future<void>? _cancelFuture;

  Stream<dynamic> get stream => _controller.stream;

  Future<void> get done => _controller.done.whenComplete(() async {
        await _cancelFuture;
      });
}
