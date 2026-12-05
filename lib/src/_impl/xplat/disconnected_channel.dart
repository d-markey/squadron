import 'dart:async';

import 'package:logger/web.dart';

import '../../channel.dart';
import '../../exceptions/exception_manager.dart';
import '../../exceptions/squadron_error.dart';
import '../../tokens/_squadron_cancelation_token.dart';
import '../../typedefs.dart';
import '../../worker/worker_message.dart';

final class DisconnectedChannel implements Channel {
  DisconnectedChannel([ExceptionManager? exceptionManager, this.logger])
      : exceptionManager = exceptionManager ?? ExceptionManager();

  @override
  final ExceptionManager exceptionManager;

  @override
  final Logger? logger;

  @override
  bool get supportsSharedMemory => false;

  static Never _disconnectedError() =>
      throw SquadronErrorImpl.create('Channel is not connected');

  @override
  void cancelStream(StreamId streamId) => _disconnectedError();

  @override
  void cancelToken(SquadronCancelationToken? token) => _disconnectedError();

  @override
  Future<void> get closed => _disconnectedError();

  @override
  Future<void> close() async => _disconnectedError();

  @override
  Future<dynamic> sendRequest(
    int command,
    List args, {
    SquadronCancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) =>
      _disconnectedError();

  @override
  Stream<dynamic> sendStreamingRequest(
    int command,
    List args, {
    SquadronCancelationToken? token,
    bool inspectRequest = false,
    bool inspectResponse = false,
  }) =>
      _disconnectedError();

  @override
  PlatformChannel serialize() => _disconnectedError();

  @override
  Channel share() => _disconnectedError();
}
