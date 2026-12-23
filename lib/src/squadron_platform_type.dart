enum SquadronPlatformType {
  unknown('Unknown'),
  vm('Dart VM'),
  js('JavaScript'),
  wasm('Web Assembly');

  const SquadronPlatformType(this.label);

  final String label;

  bool get isVm => this == vm;
  bool get isJs => this == js;
  bool get isWasm => this == wasm;
  bool get isWeb => isJs || isWasm;

  static SquadronPlatformType? tryParse(String label) {
    label = label.toLowerCase();
    return values
        .where((v) => v.name == label || v.label.toLowerCase() == label)
        .firstOrNull;
  }
}

enum SquadronOSType {
  unknown,
  windows,
  linux,
  fuchsia,
  macos,
  android,
  ios,
  web;

  static SquadronOSType? tryParse(String label) {
    label = label.toLowerCase();
    return values.where((v) => v.name == label).firstOrNull;
  }
}
