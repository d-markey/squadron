import '../squadron_platform_type.dart';

enum WorkerChannelType {
  unknown('Unknown', SquadronPlatformType.unknown),
  inProc('InProc', SquadronPlatformType.vm),
  ipc('IPC', SquadronPlatformType.vm),
  js('JavaScript', SquadronPlatformType.js),
  wasm('Web Assembly', SquadronPlatformType.wasm);

  const WorkerChannelType(this.label, this.platform);

  final String label;
  final SquadronPlatformType platform;

  bool get isInProc => this == inProc;
  bool get isIpc => this == ipc;
  bool get isJs => this == js;
  bool get isWasm => this == wasm;

  static WorkerChannelType? tryParse(String label) {
    label = label.toLowerCase();
    return values
        .where((v) => v.name == label || v.label.toLowerCase() == label)
        .firstOrNull;
  }

  @override
  String toString() => label;
}
