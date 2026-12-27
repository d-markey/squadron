import 'package:squadron/squadron.dart';

import '../src/test_context.dart';
import 'installable_service.dart';
import 'squadron_version.dart';

base class InstallableWorkerPool extends WorkerPool<InstallableWorker>
    with PoolVersion<InstallableWorker>
    implements InstallableService {
  InstallableWorkerPool(
    TestContext context, {
    bool throwOnInstall = false,
    bool throwOnUninstall = false,
    required super.concurrencySettings,
  }) : super((exceptionManager, cs) => InstallableWorker._(
              context,
              throwOnInstall: throwOnInstall,
              throwOnUninstall: throwOnUninstall,
              exceptionManager: exceptionManager,
              concurrencySettings: cs,
            ));

  @override
  void install() {
    channelLogger?.d('$runtimeType.install');
  }

  @override
  void uninstall() {
    channelLogger?.d('$runtimeType.uninstall');
  }

  @override
  Future<bool> isInstalled() => execute((w) => w.isInstalled());

  @override
  Future<bool> isUninstalled() => execute((w) => w.isUninstalled());
}

base class InstallableWorker extends Worker
    with WorkerVersion
    implements InstallableService {
  InstallableWorker._(
    TestContext context, {
    bool throwOnInstall = false,
    bool throwOnUninstall = false,
    super.exceptionManager,
    super.concurrencySettings,
  })  : _args = List.unmodifiable([
          throwOnInstall,
          throwOnUninstall,
        ]),
        super(
          context.entryPoints.installable!,
        );

  InstallableWorker(
    TestContext context, {
    ConcurrencySettings? concurrencySettings,
  }) : this._(context, concurrencySettings: concurrencySettings);

  InstallableWorker.throwOnInstall(TestContext context)
      : this._(context, throwOnInstall: true);

  InstallableWorker.throwOnUninstall(TestContext context)
      : this._(context, throwOnUninstall: true);

  final List _args;

  @override
  List getStartArgs() => _args;

  @override
  void install() {
    channelLogger?.d('$runtimeType.install');
  }

  @override
  void uninstall() {
    channelLogger?.d('$runtimeType.uninstall');
  }

  @override
  Future<bool> isInstalled() => send(InstallableService.cmdIsInstalled)
      .then(squadron.converter.value<bool>());

  @override
  Future<bool> isUninstalled() => send(InstallableService.cmdIsUninstalled)
      .then(squadron.converter.value<bool>());
}
