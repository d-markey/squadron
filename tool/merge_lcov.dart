import 'dart:io';

import 'package:path/path.dart' as path;

import '_helpers.dart';

class BranchKey implements Comparable<BranchKey> {
  final int line;
  final int block;
  final int branch;

  BranchKey(this.line, this.block, this.branch);

  @override
  int compareTo(BranchKey other) {
    var cmp = line.compareTo(other.line);
    if (cmp != 0) return cmp;
    cmp = block.compareTo(other.block);
    if (cmp != 0) return cmp;
    return branch.compareTo(other.branch);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BranchKey &&
          line == other.line &&
          block == other.block &&
          branch == other.branch;

  @override
  int get hashCode => Object.hash(line, block, branch);
}

bool isSquadronLibFile(String src) {
  try {
    String fileSystemPath;
    if (src.startsWith('package:squadron/')) {
      fileSystemPath = path.join(
          projectRoot, 'lib', src.substring('package:squadron/'.length));
    } else if (src.startsWith('file://')) {
      fileSystemPath = Uri.parse(src).toFilePath();
    } else {
      fileSystemPath = src;
    }

    if (!path.isAbsolute(fileSystemPath)) {
      fileSystemPath = path.join(projectRoot, fileSystemPath);
    }

    final normLib = path.canonicalize(path.join(projectRoot, 'lib'));
    final normSrc = path.canonicalize(fileSystemPath);

    return normSrc == normLib || path.isWithin(normLib, normSrc);
  } catch (_) {
    return false;
  }
}

const lcovFileName = 'squadron.lcov';

void main(List<String> args) async {
  final coverageDir = path.join(projectRoot, 'test', 'coverage');
  final lcovDir = Directory(coverageDir);
  final fileSet = <String>{};

  if (!lcovDir.existsSync()) {
    print('$lcovDir does not exist. Nothing to do.');
    exit(-1);
  }

  for (var file in lcovDir.listSync().whereType<File>()) {
    final name = path.basename(file.path), lcName = name.toLowerCase();
    if (lcName.endsWith('.lcov') && lcName != lcovFileName) {
      fileSet.add(name);
    }
  }

  final files = fileSet.toList()..sort();
  final mergedRecords = <String, Map<String, dynamic>>{};

  for (var file in files) {
    final lcovFile = File(path.join(coverageDir, file));

    print('Reading $lcovFile...');
    final lines = await lcovFile.readAsLines();

    String? currentSourceFile;
    var currentLines = <int, int>{}; // line -> hit count
    var currentFunctions = <String, int>{}; // function name -> hit count
    var currentBranches = <BranchKey, int>{}; // branch key -> hit count

    void saveRecord() {
      final src = currentSourceFile;
      if (src == null) return;

      final record = mergedRecords.putIfAbsent(
          src,
          () => {
                'lines': <int, int>{},
                'functions': <String, int>{},
                'branches': <BranchKey, int>{},
              });

      final mergedLines = record['lines'] as Map<int, int>;
      currentLines.forEach((line, hits) {
        mergedLines[line] = (mergedLines[line] ?? 0) + hits;
      });

      final mergedFuncs = record['functions'] as Map<String, int>;
      currentFunctions.forEach((func, hits) {
        mergedFuncs[func] = (mergedFuncs[func] ?? 0) + hits;
      });

      final mergedBranches = record['branches'] as Map<BranchKey, int>;
      currentBranches.forEach((key, hits) {
        mergedBranches[key] = (mergedBranches[key] ?? 0) + hits;
      });
    }

    for (var line in lines) {
      line = line.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('SF:')) {
        saveRecord();
        final src = line.substring(3).trim();
        if (isSquadronLibFile(src)) {
          currentSourceFile = src;
        } else {
          currentSourceFile = null;
        }
        currentLines = {};
        currentFunctions = {};
        currentBranches = {};
      } else if (currentSourceFile != null) {
        if (line.startsWith('DA:')) {
          // DA:<line>,<hit>[,<checksum>]
          final parts = line.substring(3).split(',');
          if (parts.length >= 2) {
            final lineNum = int.tryParse(parts[0].trim());
            final hits = int.tryParse(parts[1].trim());
            if (lineNum != null && hits != null) {
              currentLines[lineNum] = hits;
            }
          }
        } else if (line.startsWith('FNDA:')) {
          // FNDA:<hit>,<name>
          final parts = line.substring(5).split(',');
          if (parts.length >= 2) {
            final hits = int.tryParse(parts[0].trim());
            final name = parts[1].trim();
            if (hits != null) {
              currentFunctions[name] = hits;
            }
          }
        } else if (line.startsWith('BRDA:')) {
          // BRDA:<line>,<block>,<branch>,<taken>
          final parts = line.substring(5).split(',');
          if (parts.length >= 4) {
            final lineNum = int.tryParse(parts[0].trim());
            final blockNum = int.tryParse(parts[1].trim());
            final branchNum = int.tryParse(parts[2].trim());
            final takenStr = parts[3].trim();
            final hits = takenStr == '-' ? 0 : int.tryParse(takenStr);
            if (lineNum != null &&
                blockNum != null &&
                branchNum != null &&
                hits != null) {
              currentBranches[BranchKey(lineNum, blockNum, branchNum)] = hits;
            }
          }
        } else if (line == 'end_of_record') {
          saveRecord();
          currentSourceFile = null;
        }
      }
    }
    // Handle case where file doesn't end with end_of_record or has trailing data
    saveRecord();
  }

  if (mergedRecords.isEmpty) {
    print('No lcov records found to merge.');
    return;
  }

  final outputFilePath = path.join(coverageDir, lcovFileName);
  final outputFile = File(outputFilePath);
  final sink = outputFile.openWrite();

  for (var entry in mergedRecords.entries) {
    final sf = entry.key;
    final data = entry.value;
    final lines = data['lines'] as Map<int, int>;
    final funcs = data['functions'] as Map<String, int>;
    final branches = data['branches'] as Map<BranchKey, int>;

    sink.writeln('SF:$sf');

    if (funcs.isNotEmpty) {
      // Sort functions for deterministic output
      (funcs.keys.toList()..sort())
          .map((func) => 'FNDA:${funcs[func]},$func')
          .forEach(sink.writeln);
      sink.writeln('FNF:${funcs.length}');
      sink.writeln('FNH:${funcs.values.where((hits) => hits > 0).length}');
    }

    if (branches.isNotEmpty) {
      // Sort branches for deterministic output
      (branches.keys.toList()..sort())
          .map((b) => 'BRDA:${b.line},${b.block},${b.branch},${branches[b]}')
          .forEach(sink.writeln);
      sink.writeln('BRF:${branches.length}');
      sink.writeln('BRH:${branches.values.where((hits) => hits > 0).length}');
    }

    // Sort lines for deterministic output
    (lines.keys.toList()..sort())
        .map((lineNum) => 'DA:$lineNum,${lines[lineNum]}')
        .forEach(sink.writeln);
    sink.writeln('LF:${lines.length}');
    sink.writeln('LH:${lines.values.where((hits) => hits > 0).length}');

    sink.writeln('end_of_record');
  }

  await sink.close();
  print('Successfully merged lcov files into ${outputFile.projectPath}');
}
