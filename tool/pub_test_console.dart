import 'dart:io';

import 'package:path/path.dart' as path;

import '_helpers.dart';

void main(List<String> _) async {
  final testRoot = path.join(projectRoot, 'test');
  final docRoot = path.join(projectRoot, 'doc');

  final docTestConsole = path.join(docRoot, 'test-console');
  final docWorkers = path.join(docRoot, 'workers');

  print('Publishing test console and workers to doc/...');

  // 1. Delete existing doc test console and workers directories if they exist
  try {
    await Directory(docTestConsole).delete(recursive: true);
  } catch (_) {}
  try {
    await Directory(docWorkers).delete(recursive: true);
  } catch (_) {}

  // 2. Recreate directories
  await Directory(path.join(docTestConsole, 'css')).create(recursive: true);
  await Directory(path.join(docTestConsole, 'includes'))
      .create(recursive: true);
  await Directory(path.join(docTestConsole, 'js')).create(recursive: true);
  await Directory(path.join(docTestConsole, 'wasm')).create(recursive: true);
  await Directory(path.join(docWorkers, 'js')).create(recursive: true);
  await Directory(path.join(docWorkers, 'wasm')).create(recursive: true);

  // 3. Copy files and determine latest modified dates/times for compilation_date inc files
  await _publishDirectory(path.join(testRoot, 'test-console'), docTestConsole);
  await _publishDirectory(path.join(testRoot, 'test-console', 'css'),
      path.join(docTestConsole, 'css'));
  await _publishDirectory(path.join(testRoot, 'test-console', 'includes'),
      path.join(docTestConsole, 'includes'));
  await _publishDirectory(path.join(testRoot, 'test-console', 'js'),
      path.join(docTestConsole, 'js'));
  await _publishDirectory(path.join(testRoot, 'test-console', 'wasm'),
      path.join(docTestConsole, 'wasm'));
  await _publishDirectory(
      path.join(testRoot, 'workers', 'js'), path.join(docWorkers, 'js'));
  await _publishDirectory(
      path.join(testRoot, 'workers', 'wasm'), path.join(docWorkers, 'wasm'));

  // Update compilation dates based on latest modified file timestamps in respective directories/families
  await _updateCompilationDate(
      path.join(testRoot, 'test-console'),
      'Test Console',
      'compilation_date_runners.inc.html',
      path.join(docTestConsole, 'includes'));
  await _updateCompilationDate(
      path.join(testRoot, 'workers', 'js'),
      'JavaScript Workers',
      'compilation_date_js.inc.html',
      path.join(docTestConsole, 'includes'));
  await _updateCompilationDate(
      path.join(testRoot, 'workers', 'wasm'),
      'WebAssembly Workers',
      'compilation_date_wasm.inc.html',
      path.join(docTestConsole, 'includes'));

  print('Done publishing test console.');
}

Future<void> _publishDirectory(String srcDir, String destDir) async {
  final dir = Directory(srcDir);
  if (!dir.existsSync()) return;
  await for (final entity in dir.list(followLinks: false)) {
    if (entity is File && !entity.path.toLowerCase().endsWith('.dart')) {
      final filename = path.basename(entity.path);
      final destPath = path.join(destDir, filename);
      await entity.copy(destPath);
    }
  }
}

Future<void> _updateCompilationDate(String srcDir, String label,
    String incFileName, String includesDestDir) async {
  DateTime? latestDate;
  final dir = Directory(srcDir);
  if (dir.existsSync()) {
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final stat = await entity.stat();
        final modified = stat.modified.toUtc();
        if (latestDate == null || modified.isAfter(latestDate)) {
          latestDate = modified;
        }
      }
    }
  }
  latestDate ??= DateTime.now().toUtc();

  final content =
      '<span><b>$label</b> compiled on <b>${datePart(latestDate)} ${timePart(latestDate)} GMT</b></span>';

  // Write to doc test-console includes
  final destFile = File(path.join(includesDestDir, incFileName));
  await destFile.parent.create(recursive: true);
  await destFile.writeAsString(content);

  // Also update source test includes so it stays in sync
  final srcIncFile = File(
      path.join(projectRoot, 'test', 'test-console', 'includes', incFileName));
  await srcIncFile.parent.create(recursive: true);
  await srcIncFile.writeAsString(content);
}

String datePart(DateTime d) => '${d.year}-${nn(d.month)}-${nn(d.day)}';
String timePart(DateTime d) => '${nn(d.hour)}:${nn(d.minute)}:${nn(d.second)}';
String nn(int n) => n.toString().padLeft(2, '0');
