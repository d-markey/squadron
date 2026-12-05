import 'dart:async';

import 'package:cancelation_token/cancelation_token.dart';

import '../_impl/xplat/_shared_memory_slots_ro.dart';
import '../_impl/xplat/_token_id.dart';
import '../exceptions/squadron_canceled_exception.dart';
import '../exceptions/squadron_error.dart';
import '../worker/worker_request.dart';

/// Unified internal cancellation token used across client and worker boundaries.
class SquadronCancelationToken extends CancelationToken {
  SquadronCancelationToken._({
    required this.id,
    this.token,
    this.slot = 0,
    this.generation = 1,
    int refCount = 0,
    SharedMemorySlots? slots,
  })  : _refCount = refCount,
        _slots = slots {
    _checkToken();
    token?.onCanceled.then(_checkToken);
  }

  /// Special token instance representing requests without a cancellation token.
  static final SquadronCancelationToken noToken = SquadronCancelationToken._(
    id: '',
    slot: 0,
    generation: 0,
    refCount: 1,
  );

  /// Unique cancellation token ID across threads/workers.
  final String id;

  /// Reference to the underlying user-provided [CancelationToken] (set on caller side, `null` on worker side).
  final CancelationToken? token;

  /// Assigned shared memory slot index.
  final int slot;

  /// Assigned slot generation counter.
  final int generation;

  /// Worker-side read-only shared memory slots view.
  SharedMemorySlots? _slots;

  /// Binds worker-side shared memory slots to this token.
  void bindSlots(SharedMemorySlots? slots) {
    _slots = slots;
  }

  /// In-flight reference counter.
  int get refCount => _refCount;
  int _refCount;

  /// Increments reference counter.
  void retain() {
    _refCount++;
  }

  @override
  SquadronCanceledException? get exception => _exception;
  SquadronCanceledException? _exception;

  @override
  bool get isCanceled {
    if (_exception != null) return true;
    if (_slots != null && slot >= 0 && _slots!.isCanceled(slot, generation)) {
      _exception ??= SquadronCanceledException.from(
        id,
        CanceledException('Canceled via shared memory'),
      );
      return true;
    }
    return false;
  }

  @override
  Future<CanceledException> get onCanceled => _completer.future;
  final _completer = Completer<SquadronCanceledException>();

  @override
  void ensureStarted() {
    token?.ensureStarted();
  }

  @override
  void throwIfCanceled() {
    _checkToken();
    if (isCanceled) {
      _exception ??= SquadronCanceledException.from(
        id,
        CanceledException('Canceled via shared memory'),
      );
      throw _exception!;
    }
  }

  @override
  Future<void> refreshAndThrowIfCanceled() => Future(throwIfCanceled);

  void _checkToken([dynamic _]) {
    final ex = token?.exception;
    if (ex != null) {
      _exception ??= SquadronCanceledException.from(id, ex);
      if (!_completer.isCompleted) {
        _completer.complete(_exception!);
      }
    }
    if (_slots != null && slot >= 0 && _slots!.isCanceled(slot, generation)) {
      _exception ??= SquadronCanceledException.from(
        id,
        CanceledException('Canceled via shared memory'),
      );
      if (!_completer.isCompleted) {
        _completer.complete(_exception!);
      }
    }
  }

  /// Uses this cancellation token for [request]. Increments reference count and attaches token to request.
  void usedBy(WorkerRequest request) {
    if (id.isNotEmpty) {
      _refCount++;
      request.overrideCancelToken(this);
    } else if (request.cancelToken != null) {
      throw SquadronErrorImpl.create('Cancelation token mismatch');
    }
  }

  /// Decrements the reference counter.
  void release() {
    if (_refCount > 0) {
      _refCount--;
    }
  }

  /// Updates token status from incoming cancelation message [other].
  void update(SquadronCancelationToken other) {
    final ex = other.exception;
    if (ex != null) {
      cancel(ex);
    }
  }

  /// Cancels this token with the given [ex].
  void cancel(SquadronCanceledException ex) {
    _exception ??= ex;
    if (!_completer.isCompleted) {
      _completer.complete(_exception!);
    }
  }

  /// Serializes token to list representation.
  List serialize() {
    _checkToken();
    return List.unmodifiable([
      id,
      _exception?.serialize(),
      slot,
      generation,
    ]);
  }

  /// Deserializes token from list representation.
  static SquadronCancelationToken? deserialize(List? props) {
    if (props == null) return null;
    final id = props[_$id] as String;
    final ex = SquadronCanceledExceptionExt.deserialize(props[_$ex]);
    final slot = (props.length > _$slot && props[_$slot] != null)
        ? (props[_$slot] as num).toInt()
        : 0;
    final generation = (props.length > _$gen && props[_$gen] != null)
        ? (props[_$gen] as num).toInt()
        : 1;

    final token = SquadronCancelationToken._(
      id: id,
      slot: slot,
      generation: generation,
    );
    if (ex != null) {
      token.cancel(ex);
    }
    return token;
  }
}

const _$id = 0;
const _$ex = 1;
const _$slot = 2;
const _$gen = 3;

/// Creates a new [SquadronCancelationToken] wrapping [userToken].
SquadronCancelationToken wrapToken(CancelationToken userToken,
    {int slot = 0, int generation = 1}) {
  if (userToken is SquadronCancelationToken) return userToken;
  final squadronToken = SquadronCancelationToken._(
    id: TokenId.next(),
    token: userToken,
    slot: slot,
    generation: generation,
    refCount: 1,
  );
  return squadronToken;
}
