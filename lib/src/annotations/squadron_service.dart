import '../pool/worker_pool.dart';
import '../worker/worker.dart';
import 'target_channels.dart';

const localService = SquadronService.local();
@Deprecated('Use inProcService instead')
const vmService = SquadronService.inProc();
const inProcService = SquadronService.inProc();
const sharedService = SharedServiceParam._();

class SharedServiceParam {
  const SharedServiceParam._();
}

/// Annotation for service classes to be wrapped as workers.
class SquadronService {
  const SquadronService({
    this.pool = true,
    int targetChannels = TargetChannels.all,
    String? baseUrl,
    this.version,
    String? process,
  })  : baseUrl = baseUrl ?? '',
        process = process ?? '',
        targetChannels = (process == null || process.length == 0)
            ? targetChannels
            : (targetChannels | TargetChannels.ipc),
        local = false;

  const SquadronService.web(
      {bool pool = true, String? baseUrl, int? version, int? targetChannels})
      : this(
          pool: pool,
          targetChannels: targetChannels ?? TargetChannels.web,
          baseUrl: baseUrl,
          version: version,
        );

  @Deprecated('Use SquadronService.inProc() instead')
  const SquadronService.vm({bool pool = true})
      : this(pool: pool, targetChannels: TargetChannels.inProc);

  const SquadronService.inProc({bool pool = true})
      : this(pool: pool, targetChannels: TargetChannels.inProc);

  const SquadronService.ipc({bool pool = true, required String process})
      : this(pool: pool, targetChannels: TargetChannels.ipc, process: process);

  const SquadronService.local()
      : pool = false,
        local = true,
        targetChannels = TargetChannels.none,
        baseUrl = '',
        process = '',
        version = null;

  /// Controls code generation of a [WorkerPool] exposing the target service
  /// class. `true` by default.
  final bool pool;

  /// Controls code generation of [Worker] and [WorkerPool]. When `true`, no
  /// [Worker] and no [WorkerPool] will be generated but instances of the service
  /// class can be shared with other workers.
  final bool local;

  /// Controls code generation of a entry points for various platforms.
  final int targetChannels;

  /// For Web-based workers, indicates the [baseUrl] where the Web Worker will
  /// be exposed in production.
  final String baseUrl;

  /// For Web-based workers, indicates the Worker's [version]. When provided, this
  /// number will be included in the worker's URL as a query parameter.
  final int? version;

  /// For process-based workers, indicates the process executable/command line.
  /// When empty (default), the worker runs in-process (e.g. as an Isolate).
  final String process;
}
