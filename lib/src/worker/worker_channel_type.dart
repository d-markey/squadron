import '../squadron_platform_type.dart';

enum WorkerChannelType {
  unknown('Unknown'),
  inProc('InProc'),
  ipc('IPC'),
  js('JavaScript'),
  wasm('Web Assembly');

  const WorkerChannelType(this.label);

  final String label;

  bool get isInProc => this == inProc;
  bool get isIpc => this == ipc;
  bool get isJs => this == js;
  bool get isWasm => this == wasm;

  bool get isVm => isInProc || isIpc;
  bool get isWeb => isJs || isWasm;

  SquadronPlatformType get platform => switch (this) {
        inProc => SquadronPlatformType.vm,
        ipc => SquadronPlatformType.vm,
        js => SquadronPlatformType.js,
        wasm => SquadronPlatformType.wasm,
        unknown => SquadronPlatformType.unknown,
      };

  static WorkerChannelType? tryParse(String label) {
    label = label.toLowerCase();
    if (label == inProc.label.toLowerCase()) return inProc;
    if (label == ipc.label.toLowerCase()) return ipc;
    if (label == js.label.toLowerCase()) return js;
    if (label == wasm.label.toLowerCase()) return wasm;
    if (label == unknown.label.toLowerCase()) return unknown;
    return null;
  }

  @override
  String toString() => label;
}
