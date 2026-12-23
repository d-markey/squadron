import 'dart:async';

import 'package:logger/web.dart';
import 'package:meta/meta.dart';

import '../_impl/xplat/_time_stamp.dart';
import '../build_options.dart';
import '../channel.dart';
import '../exceptions/squadron_error.dart';
import '../exceptions/squadron_exception.dart';
import 'worker_message.dart';

/// [WorkerResponse]s are used to communicate from [Worker]s to clients and
/// carry a single piece of data. [Future]-based services simply return a
/// single [WorkerResponse] with the result. [Stream]ing services will return
/// one [WorkerResponse]s for each stream item and mmust send a
/// [WorkerResponse.closeStream] message to indicate completion.
/// [WorkerResponse]s can also send error messages and log events.
extension type WorkerResponse._(List data) implements WorkerMessage {
  factory WorkerResponse.from(List data) {
    if (data.length != 5) {
      throw SquadronErrorImpl.create('Invalid worker response');
    }
    return WorkerResponse._(data);
  }

  /// [WorkerResponse] with a valid [result]. If [result] is an [Iterable] but
  /// not a [List], it will be converted to a [List] by [wrapInPlace].
  factory WorkerResponse.ready([bool status = true]) => WorkerResponse._([
        BuildOptions.withTravelTime ? Timestamp.now() : null, // 0 - travel time
        status, // 1 - ready
        null, // 2 - error
        null, // 3 - end of stream
        null, // 4 - log message
      ]);

  /// [WorkerResponse] with a valid [result]. If [result] is an [Iterable] but
  /// not a [List], it will be converted to a [List] by [wrapInPlace].
  factory WorkerResponse.withResult(dynamic result) => WorkerResponse._([
        BuildOptions.withTravelTime ? Timestamp.now() : null, // 0 - travel time
        result, // 1 - result
        null, // 2 - error
        null, // 3 - end of stream
        null, // 4 - log message
      ]);

  /// [WorkerResponse] with an error message and an optional (string) [StackTrace].
  factory WorkerResponse.withError(SquadronException exception,
          [StackTrace? stackTrace]) =>
      WorkerResponse._([
        BuildOptions.withTravelTime ? Timestamp.now() : null, // 0 - travel time
        null, // 1 - result
        exception, // 2 - error
        null, // 3 - end of stream
        null, // 4 - log message
      ]);

  /// [WorkerResponse] with log event information.
  factory WorkerResponse.log(LogEvent message) => WorkerResponse._([
        BuildOptions.withTravelTime ? Timestamp.now() : null, // 0 - travel time
        null, // 1 - result
        null, // 2 - error
        null, // 3 - end of stream
        BuildOptions.withCrossWorkerLogging
            ? message.serialize()
            : null, // 4 - log message
      ]);

  /// Special [WorkerResponse] message to indicate the end of a stream.
  factory WorkerResponse.closeStream() => WorkerResponse._([
        BuildOptions.withTravelTime ? Timestamp.now() : null, // 0 - travel time
        null, // 1 - result
        null, // 2 - error
        true, // 3 - end of stream
        null, // 4 - log message
      ]);

  /// Flag indicating the end of the [Stream]ing operation.
  bool get endOfStream => data[_$endOfStream] ?? false;

  /// The [WorkerResponse] exception, if any.
  SquadronException? get error => data[_$error];

  /// Retrieves the result associated to this [WorkerResponse]. If the
  /// [WorkerResponse] contains an error, an the [error] exception is thrown.
  dynamic get result {
    final err = error;
    if (err != null) {
      throw err;
    } else {
      return data[_$result];
    }
  }

  /// In-place deserialization of a [WorkerResponse] sent by the worker.
  /// Returns `false` if the message requires no further processing (currently
  /// used for log messages only).
  bool unwrapInPlace(Channel channel) {
    unwrapTravelTime();
    final log = BuildOptions.withCrossWorkerLogging
        ? LogEventSerializationExt.deserialize(data[_$log])
        : null;
    if (log != null) {
      channel.logger?.log(log.level, log.message,
          time: log.time, error: log.error, stackTrace: log.stackTrace);
      return false;
    } else {
      data[_$error] = channel.exceptionManager.deserialize(data[_$error]);
      data[_$endOfStream] ??= false;
      return true;
    }
  }

  /// In-place serialization of a [WorkerResponse].
  void wrapInPlace() {
    final result = data[_$result];
    if (result is Iterable && result is! List) {
      data[_$result] = result.toList();
    }
    data[_$error] = (data[_$error] as SquadronException?)?.serialize();
  }
}

// 0 is reserved for travel time
const _$result = 1;
const _$error = 2;
const _$endOfStream = 3;
const _$log = 4;

@internal
extension LogEventSerializationExt on LogEvent {
  List serialize() => [
        level.value,
        _stringify(message),
        Timestamp.from(time),
        error?.toString(),
        stackTrace?.toString(),
      ];

  static LogEvent? deserialize(List? props) => (props == null)
      ? null
      : LogEvent(
          _getLevel((props[0] as num?)?.toInt()),
          props[1],
          time: Timestamp.from(props[2] as num?)?.toDateTime(),
          error: props[3],
          stackTrace: SquadronException.loadStackTrace(props[4]),
        );

  static final _levelMap =
      Map.fromEntries(Level.values.map((l) => MapEntry(l.value, l)));

  static Level _getLevel(int? value) =>
      _levelMap[value ?? Level.debug.value] ?? Level.debug;

  static String? _stringify(dynamic message) {
    if (message is Function) {
      try {
        return message().toString();
      } catch (ex) {
        return 'Deferred message failed with error: $ex';
      }
    } else {
      return message.toString();
    }
  }
}
