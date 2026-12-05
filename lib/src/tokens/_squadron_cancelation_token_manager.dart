import 'package:cancelation_token/cancelation_token.dart';
import 'package:meta/meta.dart';

import '../_impl/xplat/_shared_memory_slots_rw.dart';
import '../channel.dart';
import '_squadron_cancelation_token.dart';
import 'cancelation_token_manager.dart';

/// Caller-side cancellation token manager (runs on main thread).
@internal
class SquadronCancelationTokenManager implements CancelationTokenManager {
  SquadronCancelationTokenManager({this.maxParallel = 50})
      : assert(maxParallel > 0),
        _slots = createSharedMemorySlots(
          capacity: maxParallel > 0 ? maxParallel * 2 : 100,
        );

  /// Maximum concurrency setting governing token capacity.
  @override
  final int maxParallel;

  /// Caller-side shared memory slots allocation manager.
  final ReadWriteSharedMemorySlots _slots;

  /// Caller-side token registry mapping [CancelationToken] -> [SquadronCancelationToken].
  final _callerTokens = <CancelationToken, SquadronCancelationToken>{};

  /// Serializes the main-thread shared memory handle for worker bootstrap.
  Object? serializeSlots() => _slots.serialize();

  /// Obtains or creates a caller-side [SquadronCancelationToken] wrapping [userToken].
  SquadronCancelationToken? getOrCreate(CancelationToken? userToken) {
    if (userToken == null) return null;
    if (userToken is SquadronCancelationToken) return userToken;

    var squadronToken = _callerTokens[userToken];
    if (squadronToken != null) {
      squadronToken.retain();
      return squadronToken;
    }

    squadronToken = wrapToken(userToken);
    _callerTokens[userToken] = squadronToken;
    return squadronToken;
  }

  /// Releases a caller-side [squadronToken] when a request completes.
  void release(SquadronCancelationToken? squadronToken) {
    if (squadronToken == null) return;
    squadronToken.release();
    if (squadronToken.refCount <= 0 && squadronToken.token != null) {
      _callerTokens.remove(squadronToken.token);
    }
  }

  /// Serializes [token] according to platform & [channel] capabilities.
  List? serialize(CancelationToken? token, Channel? channel) {
    if (token == null) return null;
    final squadronToken = getOrCreate(token)!;
    return squadronToken.serialize();
  }

  @override
  void dispose() {
    _callerTokens.clear();
    _slots.dispose();
  }
}
