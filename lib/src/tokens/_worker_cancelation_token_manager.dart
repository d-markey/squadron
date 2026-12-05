import 'package:cancelation_token/cancelation_token.dart';
import 'package:meta/meta.dart';

import '../_impl/xplat/_shared_memory_slots_ro.dart';
import '../exceptions/squadron_canceled_exception.dart';
import '../typedefs.dart';
import '../worker/worker_request.dart';
import '_squadron_cancelation_token.dart';
import 'cancelation_token_manager.dart';

/// Worker-side cancellation token manager (runs on worker thread).
@internal
class WorkerCancelationTokenManager implements CancelationTokenManager {
  WorkerCancelationTokenManager(PlatformSharedMem? handle)
      : _slots = createSharedMemorySlotsFromHandle(handle);

  @override
  int get maxParallel => 0;

  /// Worker-side read-only shared memory slots view.
  final SharedMemorySlots? _slots;

  /// Worker-side token registry mapping token ID -> [SquadronCancelationToken].
  final _workerTokens = <String, SquadronCancelationToken>{};

  /// Deserializes a token payload received from channel.
  SquadronCancelationToken? deserialize(List? props) {
    if (props == null) return null;
    final token = SquadronCancelationToken.deserialize(props);
    if (token == null) return null;
    return getTokenRef(token);
  }

  /// Obtains or creates a worker-side token reference for [token].
  SquadronCancelationToken getTokenRef(SquadronCancelationToken? token) {
    if (token == null) return SquadronCancelationToken.noToken;
    final res = _workerTokens.putIfAbsent(token.id, () => token);
    res.bindSlots(_slots);
    return res;
  }

  /// Called on worker side when task starts execution.
  SquadronCancelationToken beginTask(WorkerRequest request) {
    final token = getTokenRef(request.cancelToken);
    token.usedBy(request);
    return token;
  }

  /// Called on worker side when task completes execution.
  void endTask(SquadronCancelationToken tokenRef) {
    tokenRef.release();
    if (tokenRef.refCount <= 0 && tokenRef.id.isNotEmpty) {
      _workerTokens.remove(tokenRef.id);
    }
  }

  /// Updates token status from cancellation message.
  void updateToken(SquadronCancelationToken token) {
    getTokenRef(token).update(token);
  }

  /// Cancels a worker-side token by its ID.
  void cancelById(String id) {
    final token = _workerTokens[id];
    if (token != null) {
      token.cancel(
        SquadronCanceledException.from(id, CanceledException('Canceled')),
      );
    }
  }

  @override
  void dispose() {
    _workerTokens.clear();
    _slots?.dispose();
  }
}
