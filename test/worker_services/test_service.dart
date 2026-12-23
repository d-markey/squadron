import 'dart:async';
import 'dart:typed_data';

import 'package:cancelation_token/cancelation_token.dart';
import 'package:squadron/squadron.dart';

import '../test_delay.dart';
import 'fraction.dart';
import 'squadron_version.dart';

class TestService with SquadronVersion implements WorkerService {
  static const startupOk = 0;
  static const startupThrows = 1;
  static const startupInvalid = 2;

  TestService({bool invalid = false}) : _invalid = invalid;

  Future<void> io({required int ms, CancelationToken? token}) async =>
      await Future.delayed(Duration(milliseconds: ms));

  void cpu({required int ms, CancelationToken? token}) {
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < ms) {/* cpu */}
  }

  // Returns [n] after 20 [TestDelay.tick]s.
  Future<int> delayedLong(int n, [CancelationToken? token]) async {
    await Future.delayed(TestDelay.tick * 20);
    return n;
  }

  FutureOr<bool> ping([CancelationToken? token]) => true;

  // Stream one number 0, 1, 2... (up to [count]) every [TestDelay.tick].
  Stream<int> finite(int count) async* {
    for (var i = 0; i < count; i++) {
      await TestDelay.pause(ticks: 1);
      yield i;
    }
  }

  // Stream one number 0, 1, 2... (up to infinity) every [TestDelay.tick].
  Stream<int> infinite() async* {
    int i = 0;
    while (true) {
      await TestDelay.pause(ticks: 1);
      yield i++;
    }
  }

  Future<void> cancelableInfiniteCpu(CancelationToken token) async {
    var stop = false;
    token.onCanceled.then((_) => stop = true);
    while (!stop) {
      // necessary for the cancelation notification to come through
      await Future.delayed(Duration.zero);
      for (var i = 0; i < 10000; i++) {/* cpu */}
    }
  }

  int _pendingInfiniteWithErrors = 0;

  FutureOr<int> getPendingInfiniteWithErrors() => _pendingInfiniteWithErrors;

  // Stream 0, 1, error #2, 3, error #4, 5... (up to infinity) every [TestDelay.tick].
  Stream<int> infiniteWithErrors() {
    _pendingInfiniteWithErrors++;
    late final StreamController<int> controller;
    Completer? resumeSignal;

    void onListen() async {
      int i = 0;
      while (true) {
        if (controller.isClosed) {
          break;
        }
        final future = resumeSignal?.future;
        if (future != null) {
          await future;
        }
        if (i > 0 && i % 2 == 0) {
          controller.addError(WorkerException('error #$i'));
        } else {
          controller.add(i);
        }
        i++;
        await Future.delayed(TestDelay.tick);
      }
    }

    void onPause() {
      resumeSignal = Completer();
    }

    void onResume() {
      resumeSignal?.complete();
      resumeSignal = null;
    }

    Future<void> onCancel() {
      _pendingInfiniteWithErrors--;
      return controller.close();
    }

    controller = StreamController(
      onListen: onListen,
      onPause: onPause,
      onResume: onResume,
      onCancel: onCancel,
    );

    return controller.stream;
  }

  FutureOr<Fraction> fractionAdd(Fraction a, Fraction b,
          {required bool marshalIn, required bool marshalOut}) =>
      a + b;

  FutureOr<SquadronPlatformType> getPlatformType() => squadron.platformType;

  Future<Map<BigInt, String>> map(Map<String, BigInt> input) async =>
      input.map((k, v) => MapEntry(v, k));

  Future<Set<BigInt>> set(Set<BigInt> input) async =>
      input.map((v) => v * BigInt.two).toSet();

  Future<bool> checkBuffers(TypedData a, TypedData b) async =>
      identical(a.buffer, b.buffer);

  Future<bool> checkFractions(Fraction a, Fraction b) async => identical(a, b);

  final bool _invalid;

  static const invalidCommand1 = -1; // command IDs must be > 0
  static const invalidCommand0 = 0; // command IDs must be > 0
  static const ioCommand = 11;
  static const cpuCommand = 12;
  static const delayedCommand = 13;
  static const pingCommand = 21;
  static const finiteCommand = 31;
  static const infiniteCommand = 32;
  static const cancelableInfiniteCpuCommand = 33;
  static const getPendingInfiniteWithErrorsCommand = 34;
  static const infiniteWithErrorsCommand = 35;
  static const fractionAddCommand = 41;
  static const platformTypeCommand = 51;
  static const mapCommand = 52;
  static const setCommand = 53;
  static const checkBufferCommand = 61;
  static const checkFractionCommand = 62;

  @override
  late final operations = OperationsMap({
    if (_invalid) invalidCommand1: (r) => null,
    if (_invalid) invalidCommand0: (r) => null,
    SquadronVersion.versionCommand: (r) => getVersion(),
    ioCommand: (r) => io(ms: (r.args[0] as num).toInt()),
    cpuCommand: (r) => cpu(ms: (r.args[0] as num).toInt()),
    delayedCommand: (r) => delayedLong((r.args[0] as num).toInt()),
    pingCommand: (r) => ping(),
    finiteCommand: (r) => finite((r.args[0] as num).toInt()),
    infiniteCommand: (r) => infinite(),
    cancelableInfiniteCpuCommand: (r) => cancelableInfiniteCpu(r.cancelToken!),
    getPendingInfiniteWithErrorsCommand: (r) => getPendingInfiniteWithErrors(),
    infiniteWithErrorsCommand: (r) => infiniteWithErrors(),
    fractionAddCommand: (r) async {
      final marshaler = MarshalingContext();
      final marshalIn = marshaler.value<bool>()(r.args[2]);
      final marshalOut = marshaler.value<bool>()(r.args[3]);
      final toListOfInts = marshaler.list<int>();
      final toFraction = marshaler.value<Fraction>();
      final fractionMarshaler = const FractionMarshaler();
      final a = marshalIn
          ? fractionMarshaler.unmarshal(toListOfInts(r.args[0]), marshaler)
          : toFraction(r.args[0]);
      final b = marshalIn
          ? fractionMarshaler.unmarshal(toListOfInts(r.args[1]), marshaler)
          : toFraction(r.args[1]);
      final res =
          await fractionAdd(a, b, marshalIn: marshalIn, marshalOut: marshalOut);
      marshaler.clearContext();
      return marshalOut
          ? fractionMarshaler.marshal(res, marshaler)
          : toFraction(res);
    },
    platformTypeCommand: (r) async => (await getPlatformType()).label,
    mapCommand: (r) => map(squadron.converter.map<String, BigInt>()(r.args[0])),
    setCommand: (r) => set(squadron.converter.set<BigInt>()(r.args[0])),
    checkBufferCommand: (r) => checkBuffers(r.args[0], r.args[1]),
    checkFractionCommand: (r) {
      final marshaler = MarshalingContext();
      final toListOfInt = marshaler.list<int>();
      final fractionMarshaler = const FractionMarshaler();
      return checkFractions(
        fractionMarshaler.unmarshal(toListOfInt(r.args[0]), marshaler),
        fractionMarshaler.unmarshal(toListOfInt(r.args[1]), marshaler),
      );
    },
  });
}
