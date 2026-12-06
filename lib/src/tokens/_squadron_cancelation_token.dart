import 'dart:async';

import 'package:cancelation_token/cancelation_token.dart';

import '../_impl/xplat/_shared_memory_slots_base.dart';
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
    required SharedMemorySlots slots,
  })  : _refCount = refCount,
        _slots = slots {
    _checkToken();
    token?.onCanceled.then(_checkToken);
  }

  /// Creates a new [SquadronCancelationToken] wrapping [userToken].
  factory SquadronCancelationToken.wrapToken(
    CancelationToken userToken,
    ReadWriteSharedMemorySlots slots, {
    int slot = 0,
    int generation = 1,
  }) {
    final token = (userToken is SquadronCancelationToken)
        ? userToken
        : SquadronCancelationToken._(
            id: TokenId.next(),
            token: userToken,
            slot: slot,
            generation: generation,
            refCount: 1,
            slots: slots,
          );
    if (slot >= 0) {
      void $cancelTokenSlot([_]) => slots.setCanceled(slot, generation);
      if (userToken.isCanceled) $cancelTokenSlot();
      userToken.onCanceled.then($cancelTokenSlot);
    }
    return token;
  }

  /// Special token instance representing requests without a cancellation token.
  static final SquadronCancelationToken noToken = _NonCancelableToken._();

  /// Unique cancellation token ID across threads/workers.
  final String id;

  /// Reference to the underlying user-provided [CancelationToken] (set on caller side, `null` on worker side).
  final CancelationToken? token;

  /// Assigned shared memory slot index.
  final int slot;

  /// Assigned slot generation counter.
  final int generation;

  /// Worker-side read-only shared memory slots view.
  final SharedMemorySlots _slots;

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
    final ex = token?.exception ?? _exception;
    if (ex != null) return true;
    if (_slots.isCanceled(slot, generation)) {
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
    final ex = token?.exception ?? _exception;
    if (ex != null) {
      throw ex;
    }
  }

  @override
  Future<void> refreshAndThrowIfCanceled() => Future(throwIfCanceled);

  void _checkToken([dynamic _]) {
    final ex = isCanceled ? (token?.exception ?? _exception) : null;
    if (ex != null) {
      _exception ??= SquadronCanceledException.from(id, ex);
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
    } else if (request.cancelToken != null &&
        request.cancelToken!.id.isNotEmpty) {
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
  static SquadronCancelationToken? deserialize(
      List? props, SharedMemorySlots slots) {
    if (props == null) return null;
    final id = props[_$id] as String;
    if (id.isEmpty) return SquadronCancelationToken.noToken;
    final ex = SquadronCanceledExceptionExt.deserialize(props[_$ex]);
    final slot = (props[_$slot] as num).toInt();
    final generation = (props[_$gen] as num).toInt();

    final token = SquadronCancelationToken._(
      id: id,
      slot: slot,
      generation: generation,
      slots: slots,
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

class _NonCancelableToken implements SquadronCancelationToken {
  _NonCancelableToken._();

  @override
  final String id = '';

  @override
  final CancelationToken? token = null;

  @override
  final int slot = 0;

  @override
  final int generation = 1;

  @override
  final SharedMemorySlots _slots = SharedMemorySlots.fallback;

  @override
  int get refCount => _refCount;

  @override
  int get _refCount => 0;

  @override
  set _refCount(int _) {}

  @override
  void retain() {}

  @override
  SquadronCanceledException? get exception => _exception;

  @override
  SquadronCanceledException? get _exception => null;

  @override
  set _exception(SquadronCanceledException? _) {}

  @override
  bool get isCanceled => false;

  // will never complete
  @override
  Future<CanceledException> get onCanceled => _completer.future;

  @override
  final _completer = Completer<SquadronCanceledException>();

  @override
  void ensureStarted() {}

  @override
  void throwIfCanceled() {}

  @override
  Future<void> refreshAndThrowIfCanceled() => Future(throwIfCanceled);

  @override
  void _checkToken([dynamic _]) {}

  /// Uses this cancellation token for [request]. Increments reference count and attaches token to request.
  @override
  void usedBy(WorkerRequest request) {
    request.overrideCancelToken(this);
  }

  /// Decrements the reference counter.
  @override
  void release() {}

  /// Updates token status from incoming cancelation message [other].
  @override
  void update(SquadronCancelationToken other) {}

  /// Cancels this token with the given [ex].
  @override
  void cancel(SquadronCanceledException ex) {}

  /// Serializes token to list representation.
  @override
  List serialize() {
    return const ['', null, 0, 1];
  }
}
