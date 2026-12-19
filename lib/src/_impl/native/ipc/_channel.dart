import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logger/web.dart';
import 'package:meta/meta.dart';

import '../../../build_options.dart';
import '../../../channel.dart';
import '../../../exceptions/exception_manager.dart';
import '../../../exceptions/squadron_error.dart';
import '../../../exceptions/squadron_exception.dart';
import '../../../exceptions/task_terminated_exception.dart';
import '../../../exceptions/worker_exception.dart';
import '../../../tokens/_squadron_cancelation_token.dart';
import '../../../transport/channel_multiplexer.dart';
import '../../../transport/stream_transport.dart';
import '../../../typedefs.dart';
import '../../../worker/worker_message.dart';
import '../../../worker/worker_request.dart';
import '../../../worker/worker_response.dart';
import '_typedefs.dart';
import 'entry_point.dart';

part '_channel_impl.dart';

/// Spawns a child process worker using the [entryPoint] (interpreted as executable path)
/// and initializes communication over `stdin`/`stdout`.
Future<Channel> openChannel(
  IpcEntryPoint entryPoint,
  ExceptionManager exceptionManager,
  Logger? logger,
  List startArguments,
  IpcPlatformThreadHook? hook, [
  Object? sharedMemoryHandle,
]) async {
  if (!BuildOptions.withInternalLogging) {
    logger = null;
  }

  final (executable, args) = _resolveEntryPoint(entryPoint.process);
  final startProcess = entryPoint.startProcess ?? Process.start;
  final process = await startProcess(executable, args);

  try {
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      logger?.e('[Sidecar ${process.pid}] [stderr] $line');
    });

    process.exitCode.then((code) {
      logger?.i(
          '[Sidecar ${process.pid}] Worker process exited with exit code: $code');
    });

    final transport =
        StreamTransport(input: process.stdout, output: process.stdin);
    final channel = IpcChannel(transport, process, logger, exceptionManager);

    final startCompleter = Completer<WorkerResponse>();
    channel._pendingRequests[0] = startCompleter;
    channel._postRequest(
        0, WorkerRequest.start(null, startArguments, sharedMemoryHandle));

    final startResponse = await startCompleter.future;
    if (startResponse.error != null) {
      throw startResponse.error!;
    }

    if (hook != null) {
      final res = hook.call(process);
      if (res is Future) await res;
    }

    logger?.t('Created Process [${process.pid}]');
    return channel;
  } catch (ex) {
    logger?.e(() => 'Connection to process failed: $ex');
    process.kill();
    rethrow;
  }
}

@internal
int getActiveConnections(Channel channel) => 0;

@internal
void terminateChannel(Channel channel, TaskTerminatedException ex) {
  channel.close();
}

/// Resolves an [IpcEntryPoint.process] value to `(executable, args)` ready
/// for [Process.start].
///
/// When [process] is a `.dart` script the resolution order is:
///  1. Compiled binary sibling (`stem[.exe]`) at the exact dart-file location.
///  2. Compiled binary found by BFS descent in subdirectories.
///  3. `.dart` source at the exact location            → `dart <path>`.
///  4. `.dart` source found by BFS descent             → `dart <resolved>`.
///  5. Nothing found → `dart <original>` (let `dart` produce the error).
///
/// For any other [process] value: use it as-is, or find it by BFS if it does
/// not exist at the given path.
(String, List<String>) _resolveEntryPoint(String process) {
  if (process.endsWith('.dart')) {
    final dartFile = File(process);
    final dartFilename = dartFile.uri.pathSegments.last;
    final dartDir = dartFile.parent;

    // Derive the compiled binary stem: "base_name.vm.g.dart" --> "base_name".
    final stem = dartFilename.split('.').first;

    // Platform-specific binary candidates, in preference order.
    // Windows: "base_name.exe" then "base_name.vm.g.dart.exe" (full name + .exe).
    // Other:   "base_name" (no extension).
    final binaryCandidates =
        Platform.isWindows ? ['$stem.exe', '$dartFilename.exe'] : [stem];

    // 1 & 2: look for a compiled binary.
    String? resolvedBinary;
    for (final candidate in binaryCandidates) {
      // Uri.resolve replaces the last path segment --> sibling file.
      final sibling = File.fromUri(dartFile.uri.resolve(candidate));
      if (sibling.existsSync()) {
        resolvedBinary = sibling.path;
        break;
      }
    }
    resolvedBinary ??= _findBinary(dartDir, binaryCandidates);

    if (resolvedBinary != null) return (resolvedBinary, const []);

    // 3 & 4: fall back to running the .dart source with `dart`.
    if (dartFile.existsSync()) return ('dart', ['run', process]);

    final resolvedDart = _bfsFind(dartDir, dartFilename);
    return (
      'dart',
      ['run', resolvedDart ?? process]
    ); // 5: let `dart` error out
  } else {
    // Non-.dart process: use as-is or locate via BFS.
    if (File(process).existsSync()) return (process, const []);

    final file = File(process);
    final resolved = _bfsFind(file.parent, file.uri.pathSegments.last);
    return (resolved ?? process, const []);
  }
}

/// BFS from [dir] for a file whose basename equals [filename].
/// Returns the file path when found, or `null`.
String? _bfsFind(Directory dir, String filename) {
  final queue = <Directory>[dir];
  while (queue.isNotEmpty) {
    final current = queue.removeAt(0);
    try {
      for (final entry in current.listSync()) {
        if (entry is File) {
          if (entry.uri.pathSegments.last == filename) return entry.path;
        } else if (entry is Directory) {
          queue.add(entry);
        }
      }
    } catch (_) {
      // Skip directories we cannot read.
    }
  }
  return null;
}

/// Returns the path of the first candidate (by priority order) found via BFS
/// from [dir], or `null` if none is found.
String? _findBinary(Directory dir, List<String> candidates) {
  for (final candidate in candidates) {
    final result = _bfsFind(dir, candidate);
    if (result != null) return result;
  }
  return null;
}

Channel? deserialize(
  IpcPlatformChannel? channelInfo, [
  Logger? logger,
  ExceptionManager? exceptionManager,
]) =>
    null;
