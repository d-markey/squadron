import 'dart:async';
import 'dart:typed_data';

import 'package:cancelation_token/cancelation_token.dart';
import 'package:squadron/squadron.dart';

import '../src/test_context.dart';
import '../test_concurrency.dart';
import 'fraction.dart';
import 'squadron_version.dart';
import 'test_service.dart';

base class TestWorkerPool extends WorkerPool<TestWorker>
    with PoolVersion<TestWorker>
    implements TestService {
  TestWorkerPool._(
    super._workerFactory, {
    super.exceptionManager,
    ConcurrencySettings? concurrencySettings,
  }) : super(
          concurrencySettings:
              concurrencySettings ?? ConcurrencySettings.oneIoThread,
        );

  TestWorkerPool(
    TestContext context, [
    ConcurrencySettings? concurrencySettings,
    ExceptionManager? exceptionManager,
  ]) : this._(
          (exceptionManager, concurrencySettings) => TestWorker(
            context,
            exceptionManager: exceptionManager,
            concurrencySettings: concurrencySettings,
          ),
          exceptionManager: exceptionManager,
          concurrencySettings: concurrencySettings,
        );

  TestWorkerPool.throws(
    TestContext context, [
    ExceptionManager? exceptionManager,
  ]) : this._(
          (exceptionManager, concurrencySettings) => TestWorker.throws(
            context,
            exceptionManager: exceptionManager,
            concurrencySettings: concurrencySettings,
          ),
          exceptionManager: exceptionManager,
          concurrencySettings: small,
        );

  TestWorkerPool.missingStartRequest(
    TestContext context, [
    ExceptionManager? exceptionManager,
  ]) : this._(
          (exceptionManager, concurrencySettings) =>
              TestWorker.missingStartRequest(
            context,
            exceptionManager: exceptionManager,
            concurrencySettings: concurrencySettings,
          ),
          exceptionManager: exceptionManager,
          concurrencySettings: small,
        );

  TestWorkerPool.invalid(
    TestContext context, [
    ExceptionManager? exceptionManager,
  ]) : this._(
          (exceptionManager, concurrencySettings) => TestWorker.invalid(
            context,
            exceptionManager: exceptionManager,
            concurrencySettings: concurrencySettings,
          ),
          exceptionManager: exceptionManager,
          concurrencySettings: small,
        );

  @override
  Future<void> io({required int ms, CancelationToken? token}) =>
      execute((w) => w.io(ms: ms, token: token));

  @override
  Future<void> cpu({required int ms, CancelationToken? token}) =>
      execute((w) => w.cpu(ms: ms, token: token));

  @override
  Future<int> delayedLong(int n, [CancelationToken? token]) =>
      execute((w) => w.delayedLong(n, token));

  @override
  Future<bool> ping([CancelationToken? token]) => execute((w) => w.ping(token));

  @override
  Stream<int> finite(int count, [CancelationToken? token]) =>
      stream((w) => w.finite(count, token));

  @override
  Stream<int> infinite([CancelationToken? token]) =>
      stream((w) => w.infinite(token));

  @override
  Future<void> cancelableInfiniteCpu(CancelationToken token) =>
      execute((w) => w.cancelableInfiniteCpu(token));

  @override
  Future<int> getPendingInfiniteWithErrors() => (maxWorkers == 1)
      ? execute((w) => w.getPendingInfiniteWithErrors())
      : throw WorkerException(
          'getPendingInfiniteWithErrors() is not supported for worker pools with maxWorker != 1');

  @override
  Stream<int> infiniteWithErrors([CancelationToken? token]) =>
      stream((w) => w.infiniteWithErrors(token));

  @override
  Future<Fraction> fractionAdd(Fraction a, Fraction b,
          {required bool marshalIn, required bool marshalOut}) =>
      execute((w) =>
          w.fractionAdd(a, b, marshalIn: marshalIn, marshalOut: marshalOut));

  ValueTask<int> delayedTask(int n) =>
      scheduleValueTask((w) => w.delayedLong(n));

  StreamTask<int> finiteTask(int n, [CancelationToken? token]) =>
      scheduleStreamTask((w) => w.finite(n, token));

  StreamTask<int> infiniteWithErrorsTask([CancelationToken? token]) =>
      scheduleStreamTask((w) => w.infiniteWithErrors(token));

  @override
  Future<SquadronPlatformType> getPlatformType() =>
      execute((w) => w.getPlatformType());

  @override
  Future<Map<BigInt, String>> map(Map<String, BigInt> input) =>
      execute((w) => w.map(input));

  @override
  Future<Set<BigInt>> set(Set<BigInt> input) => execute((w) => w.set(input));

  @override
  Future<bool> checkBuffers(TypedData a, TypedData b) =>
      execute((w) => w.checkBuffers(a, b));

  @override
  Future<bool> checkFractions(Fraction a, Fraction b) =>
      execute((w) => w.checkFractions(a, b));
}

base class TestWorker extends Worker with WorkerVersion implements TestService {
  TestWorker._(super.entryPoint, List args,
      {super.threadHook, super.exceptionManager, super.concurrencySettings})
      : _args = List.unmodifiable(args),
        super();

  TestWorker(TestContext context,
      {PlatformThreadHook? hook,
      ExceptionManager? exceptionManager,
      ConcurrencySettings? concurrencySettings})
      : this._(
          context.entryPoints.test!,
          [TestService.startupOk],
          threadHook: hook,
          exceptionManager: exceptionManager,
          concurrencySettings:
              concurrencySettings ?? ConcurrencySettings.oneIoThread,
        );

  TestWorker.throws(TestContext context,
      {PlatformThreadHook? hook,
      ExceptionManager? exceptionManager,
      required ConcurrencySettings concurrencySettings})
      : this._(
          context.entryPoints.test!,
          [TestService.startupThrows],
          threadHook: hook,
          exceptionManager: exceptionManager,
          concurrencySettings: concurrencySettings,
        );

  TestWorker.invalid(
    TestContext context, {
    PlatformThreadHook? hook,
    ExceptionManager? exceptionManager,
    required ConcurrencySettings concurrencySettings,
  }) : this._(
          context.entryPoints.test!,
          [TestService.startupInvalid],
          threadHook: hook,
          exceptionManager: exceptionManager,
          concurrencySettings: concurrencySettings,
        );

  TestWorker.missingStartRequest(TestContext context,
      {PlatformThreadHook? hook,
      ExceptionManager? exceptionManager,
      required ConcurrencySettings concurrencySettings})
      : this._(
          context.entryPoints.missingStartRequest!,
          [TestService.startupOk],
          threadHook: hook,
          exceptionManager: exceptionManager,
          concurrencySettings: concurrencySettings,
        );

  final List _args;

  @override
  List? getStartArgs() => _args;

  @override
  Future<void> io({required int ms, CancelationToken? token}) =>
      send(TestService.ioCommand, args: [ms], token: token);

  @override
  Future<void> cpu({required int ms, CancelationToken? token}) =>
      send(TestService.cpuCommand, args: [ms], token: token);

  @override
  Future<int> delayedLong(int n, [CancelationToken? token]) =>
      send(TestService.delayedCommand, args: [n], token: token)
          .then(squadron.converter.value<int>());

  @override
  Future<bool> ping([CancelationToken? token]) =>
      send(TestService.pingCommand, token: token)
          .then(squadron.converter.value<bool>());

  @override
  Stream<int> finite(int count, [CancelationToken? token]) =>
      stream(TestService.finiteCommand, args: [count], token: token)
          .map(squadron.converter.value<int>());

  @override
  Stream<int> infinite([CancelationToken? token]) =>
      stream(TestService.infiniteCommand, token: token)
          .map(squadron.converter.value<int>());

  @override
  Future<void> cancelableInfiniteCpu(CancelationToken token) =>
      send(TestService.cancelableInfiniteCpuCommand, token: token).then((_) {});

  @override
  Future<int> getPendingInfiniteWithErrors() =>
      send(TestService.getPendingInfiniteWithErrorsCommand)
          .then(squadron.converter.value<int>());

  @override
  Stream<int> infiniteWithErrors([CancelationToken? token]) =>
      stream(TestService.infiniteWithErrorsCommand, token: token)
          .map(squadron.converter.value<int>());

  @override
  Future<Fraction> fractionAdd(Fraction a, Fraction b,
      {required bool marshalIn, required bool marshalOut}) async {
    final marshaler = MarshalingContext();
    final fractionMarshaler = const FractionMarshaler();
    final marshal = marshalIn
        ? (x) => fractionMarshaler.marshal(x, marshaler)
        : marshaler.value<Fraction>();
    final res = await send(
      TestService.fractionAddCommand,
      args: [marshal(a), marshal(b), marshalIn, marshalOut],
      inspectRequest: true,
      inspectResponse: true,
    );
    marshaler.clearContext();
    final unmarshal = marshalOut
        ? (x) =>
            fractionMarshaler.unmarshal(marshaler.list<int>()(x), marshaler)
        : squadron.converter.value<Fraction>();
    return unmarshal(res);
  }

  @override
  Future<Map<BigInt, String>> map(Map<String, BigInt> input) =>
      send(TestService.mapCommand, args: [input])
          .then(squadron.converter.map<BigInt, String>());

  @override
  Future<Set<BigInt>> set(Set<BigInt> input) =>
      send(TestService.setCommand, args: [input])
          .then(squadron.converter.set<BigInt>());

  @override
  Future<bool> checkBuffers(TypedData a, TypedData b) =>
      send(TestService.checkBufferCommand, args: [a, b])
          .then(squadron.converter.value<bool>());

  @override
  Future<bool> checkFractions(Fraction a, Fraction b) {
    final marshalingContext = MarshalingContext();
    final marshaler = const FractionMarshaler();
    return send(
      TestService.checkFractionCommand,
      args: [
        marshaler.marshal(a, marshalingContext),
        marshaler.marshal(b, marshalingContext),
      ],
    ).then(squadron.converter.value<bool>());
  }

  @override
  Future<SquadronPlatformType> getPlatformType() =>
      send(TestService.platformTypeCommand).then(($) =>
          SquadronPlatformType.tryParse(
              squadron.converter.value<String>()($))!);
}
