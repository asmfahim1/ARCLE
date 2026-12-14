import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../state_management.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/cli_options.dart';
import '../utils/console.dart';
import '../utils/process_runner.dart';
import '../utils/report_writer.dart';
import '../utils/state_picker.dart';

class VerifyCommand {
  VerifyCommand(this.console, {ProcessRunner? processRunner})
    : _processRunner = processRunner ?? const SystemProcessRunner();

  final Console console;
  final ProcessRunner _processRunner;

  static ArgParser parser() {
    final p = ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addOption(
        'state',
        abbr: 's',
        allowed: const ['bloc', 'getx', 'riverpod'],
        help: 'State management option (bloc, getx, riverpod)',
      )
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Directory of an ARCLE Flutter project',
        defaultsTo: Directory.current.path,
      )
      ..addFlag('skip-analyze', help: 'Skip flutter analyze', negatable: false)
      ..addFlag('skip-test', help: 'Skip flutter test', negatable: false)
      ..addFlag(
        'skip-codegen',
        help: 'Skip build_runner check for BLoC projects',
        negatable: false,
      )
      ..addFlag(
        'include-boilerplate-tests',
        help:
            'Include ARCLE-generated widget boilerplate tests during flutter test',
        negatable: false,
      )
      ..addFlag(
        'check-16kb',
        help: 'Inspect release APK/AAB for static 16 KB page-size alignment',
        negatable: false,
      )
      ..addOption(
        'artifact',
        help:
            'Existing .apk or .aab artifact path to inspect during --check-16kb',
      )
      ..addFlag(
        'check-features',
        help: 'Check that each feature module has all required ARCLE layers',
        negatable: false,
      )
      ..addFlag(
        'check-assets',
        help:
            'Check that all asset paths declared in pubspec.yaml exist on disk',
        negatable: false,
      )
      ..addFlag(
        'check-l10n',
        help:
            'Check that each feature has a localization key in the translation files',
        negatable: false,
      )
      ..addFlag(
        'full',
        help:
            'Run all checks including --check-features, --check-assets and --check-l10n',
        negatable: false,
      )
      ..addFlag(
        'interactive',
        abbr: 'i',
        help: 'Prompt for any missing values',
        defaultsTo: true,
      );
    return CliOptions.addOutputFlags(p);
  }

  Future<int> run(ArgResults cmd) async {
    final jsonMode = CliOptions.configureOutput(console, cmd);
    final ui = CliUi(console);
    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }

    final targetDir = Directory(cmd['path'] as String);
    final config = ArcleConfig.readFrom(targetDir);
    final stateInput = cmd['state'] as String?;
    final interactive = (cmd['interactive'] as bool) && !jsonMode;

    StateManagement? state;
    if (stateInput != null && stateInput.trim().isNotEmpty) {
      state = StatePicker(console).resolve(stateInput, interactive: false);
    } else if (config?.state != null) {
      state = config!.state;
      ui.info(
        'Detected state management from ${ArcleConfig.filename}: ${state.label}.',
      );
    } else {
      state = StatePicker(console).resolve(null, interactive: interactive);
    }

    ui.section('Project Verify');
    ui.step('PATH    ', targetDir.path);
    if (state != null) {
      ui.step('STATE   ', state.label);
    }

    var failed = false;
    final report = <String>[];

    if (cmd['skip-analyze'] != true) {
      final passed = await _runStep(ui, 'ANALYZE ', 'flutter', const [
        'analyze',
      ], targetDir);
      failed = !passed || failed;
      report.add('Analyze: ${passed ? 'passed' : 'failed'}');
    }

    if (cmd['skip-test'] != true) {
      final testArgs = _resolveTestArgs(
        targetDir,
        includeBoilerplateTests: cmd['include-boilerplate-tests'] == true,
      );
      if (testArgs == null) {
        ui.warn('No non-boilerplate tests selected; skipping flutter test.');
      } else {
        final passed = await _runStep(
          ui,
          'TEST    ',
          'flutter',
          testArgs,
          targetDir,
        );
        failed = !passed || failed;
        report.add('Tests: ${passed ? 'passed' : 'failed'}');
      }
    }

    if (state == StateManagement.bloc && cmd['skip-codegen'] != true) {
      final passed = await _runStep(ui, 'CODEGEN ', 'dart', const [
        'run',
        'build_runner',
        'build',
        '--force-jit',
      ], targetDir);
      failed = !passed || failed;
      report.add('Code generation: ${passed ? 'passed' : 'failed'}');
    }

    final fullCheck = cmd['full'] == true;

    if (cmd['check-16kb'] == true || fullCheck) {
      final artifactPath = (cmd['artifact'] as String?)?.trim();
      final passed = await _run16KbCheck(
        ui,
        targetDir,
        artifactPath: artifactPath,
      );
      failed = !passed || failed;
      report.add('16 KB check: ${passed ? 'passed' : 'failed'}');
    }

    if ((cmd['check-features'] == true || fullCheck) && state != null) {
      final passed = _runFeatureCheck(ui, targetDir, state);
      failed = !passed || failed;
      report.add('Feature structure check: ${passed ? 'passed' : 'failed'}');
    }

    if (cmd['check-assets'] == true || fullCheck) {
      final passed = _runAssetCheck(ui, targetDir);
      failed = !passed || failed;
      report.add('Asset check: ${passed ? 'passed' : 'failed'}');
    }

    if ((cmd['check-l10n'] == true || fullCheck) && state != null) {
      final passed = _runL10nCheck(ui, targetDir, state);
      failed = !passed || failed;
      report.add('Localization check: ${passed ? 'passed' : 'failed'}');
    }

    ReportWriter.write(targetDir, 'verify', [
      'Path: `${targetDir.path}`',
      'State management: ${state?.label ?? 'unknown'}',
      ...report,
      'Summary: ${failed ? 'failed' : 'passed'}',
    ]);
    if (jsonMode) {
      CliOptions.printJson(console, {
        'ok': !failed,
        'command': 'verify',
        'path': targetDir.path,
        'state': state?.label,
        'checks': report,
        'reportFile': 'docs/${ReportWriter.filenameFor('verify')}',
      });
    } else {
      ui.success('Report saved to ${ReportWriter.filenameFor('verify')}');
      if (failed) {
        ui.error('Verification failed.');
      } else {
        ui.success('Verification passed.');
      }
    }

    return failed ? ExitCode.software.code : ExitCode.success.code;
  }

  Future<bool> _run16KbCheck(
    CliUi ui,
    Directory targetDir, {
    String? artifactPath,
  }) async {
    File? artifact;
    if (artifactPath != null && artifactPath.isNotEmpty) {
      artifact = File(
        File(artifactPath).isAbsolute
            ? artifactPath
            : _join(targetDir.path, artifactPath),
      );
      if (!artifact.existsSync()) {
        ui.error('16 KB check failed: artifact not found at ${artifact.path}.');
        return false;
      }
    } else {
      ui.step('16KB    ', 'flutter build apk --release');
      final buildResult = await _runProcess('flutter', const [
        'build',
        'apk',
        '--release',
      ], targetDir);
      if (buildResult.exitCode != 0) {
        _printFailureOutput(ui, buildResult);
        ui.error('16 KB check failed because release APK build failed.');
        return false;
      }
      artifact = _findReleaseArtifact(targetDir);
      if (artifact == null) {
        ui.error('16 KB check failed: release APK/AAB was not found.');
        return false;
      }
    }

    ui.step('16KBART ', artifact.path);

    final report = _analyzeArtifact16Kb(artifact);
    for (final line in report.details) {
      ui.raw(line);
    }

    switch (report.status) {
      case _SixteenKbStatus.pass:
        ui.success('16 KB static checks passed.');
        return true;
      case _SixteenKbStatus.fail:
        ui.error('16 KB static checks failed.');
        return false;
      case _SixteenKbStatus.unknown:
        ui.warn('16 KB static checks are inconclusive.');
        return false;
    }
  }

  Future<bool> _runStep(
    CliUi ui,
    String label,
    String executable,
    List<String> args,
    Directory targetDir,
  ) async {
    ui.step(label, '$executable ${args.join(' ')}');
    try {
      final result = await _runProcess(executable, args, targetDir);
      if (result.exitCode != 0) {
        _printFailureOutput(ui, result);
        ui.error('$executable ${args.first} failed.');
        return false;
      }
      ui.success('$executable ${args.first} passed.');
      return true;
    } catch (error) {
      ui.error('Failed to run $executable: $error');
      return false;
    }
  }

  Future<ProcessResult> _runProcess(
    String executable,
    List<String> args,
    Directory targetDir,
  ) {
    return _processRunner.run(
      executable,
      args,
      workingDirectory: targetDir.path,
      runInShell: true,
    );
  }

  void _printFailureOutput(CliUi ui, ProcessResult result) {
    final stdout = result.stdout.toString().trim();
    final stderr = result.stderr.toString().trim();
    if (stdout.isNotEmpty) {
      ui.raw(stdout);
    }
    if (stderr.isNotEmpty) {
      ui.raw(stderr);
    }
  }

  File? _findReleaseArtifact(Directory targetDir) {
    final candidates = [
      _join(targetDir.path, 'build/app/outputs/flutter-apk/app-release.apk'),
      _join(targetDir.path, 'build/app/outputs/apk/release/app-release.apk'),
      _join(targetDir.path, 'build/app/outputs/bundle/release/app-release.aab'),
    ];
    for (final path in candidates) {
      final file = File(path);
      if (file.existsSync()) return file;
    }
    return null;
  }

  List<String>? _resolveTestArgs(
    Directory targetDir, {
    required bool includeBoilerplateTests,
  }) {
    final testDir = Directory(_join(targetDir.path, 'test'));
    if (!testDir.existsSync()) {
      return null;
    }

    final allTests =
        testDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('_test.dart'))
            .map((file) => _relativePath(targetDir.path, file.path))
            .toList()
          ..sort();

    if (allTests.isEmpty) {
      return null;
    }

    if (includeBoilerplateTests) {
      return ['test', ...allTests];
    }

    final selectedTests = allTests
        .where((path) => !_generatedBoilerplateTests.contains(path))
        .toList();

    if (selectedTests.isEmpty) {
      return null;
    }

    return ['test', ...selectedTests];
  }

  String _relativePath(String basePath, String fullPath) {
    final normalizedBase = basePath.replaceAll('\\', '/');
    final normalizedFull = fullPath.replaceAll('\\', '/');
    final baseWithSlash = normalizedBase.endsWith('/')
        ? normalizedBase
        : '$normalizedBase/';
    if (normalizedFull.startsWith(baseWithSlash)) {
      return normalizedFull.substring(baseWithSlash.length);
    }
    return normalizedFull;
  }

  _SixteenKbReport _analyzeArtifact16Kb(File artifactFile) {
    RandomAccessFile? raf;
    try {
      final isAab = artifactFile.path.toLowerCase().endsWith('.aab');
      raf = artifactFile.openSync(mode: FileMode.read);
      final fileLength = raf.lengthSync();
      final entries = _readZipEntries(raf, fileLength);
      final soPattern = RegExp(r'^([^/]+/)?lib/.*\.so$');
      final nativeEntries =
          entries
              .where(
                (entry) => isAab
                    ? soPattern.hasMatch(entry.fileName)
                    : (entry.fileName.startsWith('lib/') &&
                          entry.fileName.endsWith('.so')),
              )
              .toList()
            ..sort((a, b) => a.fileName.compareTo(b.fileName));

      if (nativeEntries.isEmpty) {
        return _SixteenKbReport(_SixteenKbStatus.unknown, [
          'No native .so libraries were found in the ${isAab ? 'AAB' : 'APK'}.',
        ]);
      }

      final details = <String>[
        isAab
            ? 'Static 16 KB AAB checks inspect ELF PT_LOAD segment alignment (APK ZIP alignment is applied by Play/bundletool).'
            : 'Static 16 KB APK checks inspect APK entry alignment and ELF PT_LOAD alignment.',
      ];
      var hasFailure = false;
      var hasUnknown = false;

      for (final entry in nativeEntries) {
        final issues = <String>[];
        if (!isAab) {
          if (entry.dataOffset % 16384 != 0) {
            issues.add(
              'APK entry data offset ${entry.dataOffset} is not 16 KB aligned',
            );
          }

          if (entry.compressionMethod != 0) {
            issues.add(
              'APK entry uses ZIP compression method ${entry.compressionMethod}; expected stored/uncompressed for mmap-friendly loading',
            );
          }
        }

        List<int> libraryBytes;
        try {
          libraryBytes = _extractZipEntry(raf, entry);
        } catch (error) {
          hasUnknown = true;
          details.add(
            'UNKNOWN ${entry.fileName}: could not read library bytes ($error)',
          );
          continue;
        }

        final elfResult = _analyzeElf16Kb(libraryBytes);
        if (elfResult.error != null) {
          hasUnknown = true;
          details.add('UNKNOWN ${entry.fileName}: ${elfResult.error}');
          continue;
        }

        issues.addAll(elfResult.issues);
        if (issues.isEmpty) {
          details.add('PASS ${entry.fileName}');
        } else {
          hasFailure = true;
          details.add('FAIL ${entry.fileName}: ${issues.join('; ')}');
        }
      }

      if (hasFailure) {
        return _SixteenKbReport(_SixteenKbStatus.fail, details);
      }
      if (hasUnknown) {
        return _SixteenKbReport(_SixteenKbStatus.unknown, details);
      }
      return _SixteenKbReport(_SixteenKbStatus.pass, details);
    } catch (error) {
      return _SixteenKbReport(_SixteenKbStatus.unknown, [
        'Could not inspect artifact for 16 KB compatibility: $error',
      ]);
    } finally {
      raf?.closeSync();
    }
  }

  List<_ZipEntry> _readZipEntries(RandomAccessFile raf, int fileLength) {
    final tailStart = fileLength > (0x10000 + 22)
        ? fileLength - (0x10000 + 22)
        : 0;
    raf.setPositionSync(tailStart);
    final tailBytes = raf.readSync(fileLength - tailStart);
    final eocdRel = _findEndOfCentralDirectory(tailBytes);
    if (eocdRel < 0) {
      throw const FormatException('ZIP end of central directory not found');
    }

    final tailData = ByteData.sublistView(tailBytes);
    var totalEntries = tailData.getUint16(eocdRel + 10, Endian.little);
    var centralDirectoryOffset = tailData.getUint32(
      eocdRel + 16,
      Endian.little,
    );
    var centralDirectorySize = tailData.getUint32(eocdRel + 12, Endian.little);

    // Handle ZIP64 archives when 16/32-bit fields contain sentinel values or a
    // ZIP64 End of Central Directory Locator precedes EOCD.
    if (totalEntries == 0xFFFF ||
        centralDirectoryOffset == 0xFFFFFFFF ||
        centralDirectorySize == 0xFFFFFFFF) {
      final locatorPos = (tailStart + eocdRel) - 20;
      if (locatorPos >= 0) {
        raf.setPositionSync(locatorPos);
        final locBytes = raf.readSync(20);
        final locData = ByteData.sublistView(locBytes);
        if (locBytes.length == 20 &&
            locData.getUint32(0, Endian.little) == 0x07064b50) {
          final eocd64Offset = locData.getUint64(8, Endian.little);
          raf.setPositionSync(eocd64Offset);
          final eocd64Bytes = raf.readSync(56);
          final eocd64Data = ByteData.sublistView(eocd64Bytes);
          if (eocd64Bytes.length == 56 &&
              eocd64Data.getUint32(0, Endian.little) == 0x06064b50) {
            totalEntries = eocd64Data.getUint64(32, Endian.little);
            centralDirectorySize = eocd64Data.getUint64(40, Endian.little);
            centralDirectoryOffset = eocd64Data.getUint64(48, Endian.little);
          }
        }
      }
    }

    if (centralDirectoryOffset + centralDirectorySize > fileLength) {
      throw const FormatException('ZIP central directory exceeds file bounds');
    }
    raf.setPositionSync(centralDirectoryOffset);
    final cdBytes = raf.readSync(centralDirectorySize);
    final data = ByteData.sublistView(cdBytes);

    final entries = <_ZipEntry>[];
    var offset = 0;
    for (var i = 0; i < totalEntries; i++) {
      if (offset + 46 > cdBytes.length) {
        throw const FormatException('Truncated ZIP central directory entry');
      }
      final signature = data.getUint32(offset, Endian.little);
      if (signature != 0x02014b50) {
        throw FormatException(
          'Invalid ZIP central directory signature at CD offset $offset',
        );
      }

      final compressionMethod = data.getUint16(offset + 10, Endian.little);
      var compressedSize = data.getUint32(offset + 20, Endian.little);
      var uncompressedSize = data.getUint32(offset + 24, Endian.little);
      final fileNameLength = data.getUint16(offset + 28, Endian.little);
      final extraFieldLength = data.getUint16(offset + 30, Endian.little);
      final fileCommentLength = data.getUint16(offset + 32, Endian.little);
      var localHeaderOffset = data.getUint32(offset + 42, Endian.little);

      final nameStart = offset + 46;
      final extraStart = nameStart + fileNameLength;
      if (extraStart + extraFieldLength + fileCommentLength > cdBytes.length) {
        throw const FormatException(
          'ZIP central directory entry out of bounds',
        );
      }
      final fileName = utf8.decode(
        cdBytes.sublist(nameStart, extraStart),
        allowMalformed: true,
      );

      // Parse ZIP64 Extended Information Extra Field (header ID 0x0001) when
      // any size/offset field uses 0xFFFFFFFF.
      if (uncompressedSize == 0xFFFFFFFF ||
          compressedSize == 0xFFFFFFFF ||
          localHeaderOffset == 0xFFFFFFFF) {
        var extraOffset = extraStart;
        final extraEnd = extraStart + extraFieldLength;
        while (extraOffset + 4 <= extraEnd) {
          final headerId = data.getUint16(extraOffset, Endian.little);
          final chunkSize = data.getUint16(extraOffset + 2, Endian.little);
          if (headerId == 0x0001 && extraOffset + 4 + chunkSize <= extraEnd) {
            var pos = extraOffset + 4;
            if (uncompressedSize == 0xFFFFFFFF && pos + 8 <= extraEnd) {
              uncompressedSize = data.getUint64(pos, Endian.little);
              pos += 8;
            }
            if (compressedSize == 0xFFFFFFFF && pos + 8 <= extraEnd) {
              compressedSize = data.getUint64(pos, Endian.little);
              pos += 8;
            }
            if (localHeaderOffset == 0xFFFFFFFF && pos + 8 <= extraEnd) {
              localHeaderOffset = data.getUint64(pos, Endian.little);
            }
            break;
          }
          extraOffset += 4 + chunkSize;
        }
      }

      final dataOffset = _zipEntryDataOffset(raf, localHeaderOffset);

      entries.add(
        _ZipEntry(
          fileName: fileName,
          compressionMethod: compressionMethod,
          compressedSize: compressedSize,
          uncompressedSize: uncompressedSize,
          localHeaderOffset: localHeaderOffset,
          dataOffset: dataOffset,
        ),
      );

      offset += 46 + fileNameLength + extraFieldLength + fileCommentLength;
    }

    return entries;
  }

  int _findEndOfCentralDirectory(List<int> bytes) {
    final minOffset = bytes.length >= 22 ? bytes.length - 22 : 0;
    for (var offset = minOffset; offset >= 0; offset--) {
      if (bytes[offset] == 0x50 &&
          bytes[offset + 1] == 0x4b &&
          bytes[offset + 2] == 0x05 &&
          bytes[offset + 3] == 0x06) {
        return offset;
      }
    }
    return -1;
  }

  int _zipEntryDataOffset(RandomAccessFile raf, int localHeaderOffset) {
    raf.setPositionSync(localHeaderOffset);
    final header = raf.readSync(30);
    if (header.length < 30) {
      throw const FormatException('Truncated ZIP local file header');
    }
    final data = ByteData.sublistView(header);
    final signature = data.getUint32(0, Endian.little);
    if (signature != 0x04034b50) {
      throw FormatException(
        'Invalid ZIP local header signature at offset $localHeaderOffset',
      );
    }
    final fileNameLength = data.getUint16(26, Endian.little);
    final extraFieldLength = data.getUint16(28, Endian.little);
    return localHeaderOffset + 30 + fileNameLength + extraFieldLength;
  }

  List<int> _extractZipEntry(RandomAccessFile raf, _ZipEntry entry) {
    raf.setPositionSync(entry.dataOffset);
    final compressedBytes = raf.readSync(entry.compressedSize);
    if (compressedBytes.length != entry.compressedSize) {
      throw FormatException('Truncated ZIP data for ${entry.fileName}');
    }

    switch (entry.compressionMethod) {
      case 0:
        return compressedBytes;
      case 8:
        final decoded = ZLibDecoder(raw: true).convert(compressedBytes);
        if (decoded.length != entry.uncompressedSize) {
          throw FormatException(
            'Unexpected uncompressed size for ${entry.fileName}: '
            'expected ${entry.uncompressedSize}, got ${decoded.length}',
          );
        }
        return decoded;
      default:
        throw UnsupportedError(
          'Unsupported ZIP compression method ${entry.compressionMethod}',
        );
    }
  }

  _ElfCheckResult _analyzeElf16Kb(List<int> bytes) {
    if (bytes.length < 16 ||
        bytes[0] != 0x7f ||
        bytes[1] != 0x45 ||
        bytes[2] != 0x4c ||
        bytes[3] != 0x46) {
      return const _ElfCheckResult(error: 'file is not a valid ELF library');
    }

    final elfClass = bytes[4];
    final elfData = bytes[5];
    final endian = switch (elfData) {
      1 => Endian.little,
      2 => Endian.big,
      _ => null,
    };
    if (endian == null) {
      return const _ElfCheckResult(error: 'ELF endianness is unsupported');
    }

    final byteList = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    final data = ByteData.sublistView(byteList);
    final issues = <String>[];

    late final int phoff;
    late final int phentsize;
    late final int phnum;

    if (elfClass == 1) {
      if (bytes.length < 52) {
        return const _ElfCheckResult(error: 'ELF32 header is truncated');
      }
      phoff = data.getUint32(28, endian);
      phentsize = data.getUint16(42, endian);
      phnum = data.getUint16(44, endian);
    } else if (elfClass == 2) {
      if (bytes.length < 64) {
        return const _ElfCheckResult(error: 'ELF64 header is truncated');
      }
      final phoff64 = data.getUint64(32, endian);
      if (phoff64 > bytes.length) {
        return const _ElfCheckResult(
          error: 'ELF64 program header offset is invalid',
        );
      }
      phoff = phoff64.toInt();
      phentsize = data.getUint16(54, endian);
      phnum = data.getUint16(56, endian);
    } else {
      return _ElfCheckResult(error: 'unsupported ELF class $elfClass');
    }

    if (phnum == 0) {
      return const _ElfCheckResult(error: 'ELF file has no program headers');
    }

    for (var i = 0; i < phnum; i++) {
      final entryOffset = phoff + (i * phentsize);
      if (entryOffset + phentsize > bytes.length) {
        return _ElfCheckResult(
          error: 'program header $i extends beyond the ELF file',
        );
      }

      late final int type;
      late final int offset;
      late final int vaddr;
      late final int align;

      if (elfClass == 1) {
        type = data.getUint32(entryOffset, endian);
        offset = data.getUint32(entryOffset + 4, endian);
        vaddr = data.getUint32(entryOffset + 8, endian);
        align = data.getUint32(entryOffset + 28, endian);
      } else {
        type = data.getUint32(entryOffset, endian);
        final offset64 = data.getUint64(entryOffset + 8, endian);
        final vaddr64 = data.getUint64(entryOffset + 16, endian);
        final align64 = data.getUint64(entryOffset + 48, endian);
        if (offset64 > bytes.length || vaddr64 > 0x7fffffffffffffff) {
          return _ElfCheckResult(
            error:
                'program header $i contains values that are too large to inspect',
          );
        }
        offset = offset64.toInt();
        vaddr = vaddr64.toInt();
        align = align64 > 0x7fffffffffffffff ? 0 : align64.toInt();
      }

      if (type != 1) continue;

      if (align < 16384) {
        issues.add('PT_LOAD[$i] has p_align=$align, expected at least 16384');
      }
      if (align > 0 && (offset % 16384) != (vaddr % 16384)) {
        issues.add(
          'PT_LOAD[$i] has mismatched p_offset/p_vaddr modulo 16384 (${offset % 16384} vs ${vaddr % 16384})',
        );
      }
    }

    return _ElfCheckResult(issues: issues);
  }

  // ─── Feature structure check ───────────────────────────────────────────────

  bool _runFeatureCheck(CliUi ui, Directory targetDir, StateManagement state) {
    ui.step('FEATURES', 'Checking feature module completeness...');
    final featuresDir = Directory(_join(targetDir.path, 'lib/features'));
    if (!featuresDir.existsSync()) {
      ui.warn('lib/features not found — skipping feature check.');
      return true;
    }

    final features = featuresDir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    if (features.isEmpty) {
      ui.info('No feature modules found.');
      return true;
    }

    final customFeatures = features.where((dir) {
      final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      return name != 'demo' && name != 'settings';
    }).toList();

    if (customFeatures.isEmpty) {
      ui.info(
        'No custom feature modules found (skipped built-in demo/settings).',
      );
      return true;
    }

    var allPassed = true;
    for (final featureDir in customFeatures) {
      final name = featureDir.uri.pathSegments.where((s) => s.isNotEmpty).last;
      final missing = _missingFeatureFiles(featureDir, name, state);
      if (missing.isEmpty) {
        ui.success('feature/$name — complete');
      } else {
        allPassed = false;
        ui.warn('feature/$name — missing ${missing.length} file(s):');
        for (final m in missing) {
          ui.raw('       • $m');
        }
      }
    }

    if (allPassed) {
      ui.success('All feature modules are complete.');
    } else {
      ui.error('Some feature modules have missing files.');
    }
    return allPassed;
  }

  List<String> _missingFeatureFiles(
    Directory featureDir,
    String name,
    StateManagement state,
  ) {
    final required = <String>[
      'data/model/${name}_model.dart',
      'data/source/${name}_remote_source.dart',
      'data/repository/${name}_repository_impl.dart',
      'domain/entity/${name}_entity.dart',
      'domain/repository/${name}_repository.dart',
      'domain/usecase/${name}_usecase.dart',
      'presentation/pages/${name}_screen.dart',
    ];

    switch (state) {
      case StateManagement.bloc:
        required.addAll([
          'presentation/bloc/${name}_bloc.dart',
          'presentation/bloc/${name}_event.dart',
          'presentation/bloc/${name}_state.dart',
        ]);
        break;
      case StateManagement.getx:
        required.addAll([
          'presentation/controller/${name}_controller.dart',
          'presentation/bindings/${name}_binding.dart',
        ]);
        break;
      case StateManagement.riverpod:
        required.addAll([
          'presentation/providers/${name}_providers.dart',
          'presentation/state/${name}_state.dart',
        ]);
        break;
    }

    return required.where((rel) {
      final norm = rel.replaceAll('/', Platform.pathSeparator);
      final full = '${featureDir.path}${Platform.pathSeparator}$norm';
      return !File(full).existsSync();
    }).toList();
  }

  // ─── Asset existence check ─────────────────────────────────────────────────

  bool _runAssetCheck(CliUi ui, Directory targetDir) {
    ui.step('ASSETS  ', 'Checking pubspec.yaml asset paths...');
    final pubspecFile = File(_join(targetDir.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      ui.warn('pubspec.yaml not found — skipping asset check.');
      return true;
    }

    final assetPaths = _parseAssetPaths(pubspecFile.readAsStringSync());
    if (assetPaths.isEmpty) {
      ui.info('No asset paths declared in pubspec.yaml.');
      return true;
    }

    var allPassed = true;
    for (final assetPath in assetPaths) {
      final norm = assetPath.replaceAll('/', Platform.pathSeparator);
      final full = '${targetDir.path}${Platform.pathSeparator}$norm';
      final type = FileSystemEntity.typeSync(full);
      if (type == FileSystemEntityType.notFound) {
        allPassed = false;
        ui.warn('Missing asset path: $assetPath');
      }
    }

    if (allPassed) {
      ui.success(
        'All declared asset paths exist (${assetPaths.length} checked).',
      );
    } else {
      ui.error('Some declared asset paths are missing.');
    }
    return allPassed;
  }

  List<String> _parseAssetPaths(String pubspecContent) {
    final paths = <String>[];
    final lines = pubspecContent.split('\n');
    var inFlutter = false;
    var inAssets = false;

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed == 'flutter:' && !line.startsWith(' ')) {
        inFlutter = true;
        inAssets = false;
        continue;
      }
      if (inFlutter) {
        if (line.isNotEmpty && !line.startsWith(' ')) {
          inFlutter = false;
          inAssets = false;
          continue;
        }
        if (trimmed == 'assets:') {
          inAssets = true;
          continue;
        }
        if (inAssets) {
          if (trimmed.isNotEmpty &&
              !trimmed.startsWith('-') &&
              !trimmed.startsWith('#')) {
            inAssets = false;
            continue;
          }
          if (trimmed.startsWith('- ')) {
            paths.add(trimmed.substring(2).trim());
          }
        }
      }
    }

    return paths;
  }

  // ─── Localization key check ────────────────────────────────────────────────

  bool _runL10nCheck(CliUi ui, Directory targetDir, StateManagement state) {
    ui.step('L10N    ', 'Checking localization key coverage...');
    final featuresDir = Directory(_join(targetDir.path, 'lib/features'));
    if (!featuresDir.existsSync()) {
      ui.warn('lib/features not found — skipping l10n check.');
      return true;
    }

    final features =
        featuresDir
            .listSync()
            .whereType<Directory>()
            .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last)
            .toList()
          ..sort();

    if (features.isEmpty) {
      ui.info('No feature modules found.');
      return true;
    }

    if (state == StateManagement.getx) {
      return _checkGetxL10nKeys(ui, targetDir, features);
    }
    return _checkJsonL10nKeys(ui, targetDir, features);
  }

  bool _checkJsonL10nKeys(
    CliUi ui,
    Directory targetDir,
    List<String> features,
  ) {
    final enFile = File(_join(targetDir.path, 'assets/langs/en.json'));
    if (!enFile.existsSync()) {
      ui.warn('assets/langs/en.json not found — run "arcle localization add".');
      return false;
    }

    Map<String, dynamic> enMap;
    try {
      enMap = json.decode(enFile.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      ui.error('Could not parse assets/langs/en.json.');
      return false;
    }

    var allPassed = true;
    for (final feature in features) {
      final key = _expectedL10nKey(feature);
      if (enMap.containsKey(key)) {
        ui.success('$feature — key "$key" found');
      } else {
        allPassed = false;
        ui.warn('$feature — missing key "$key" in en.json');
      }
    }

    if (allPassed) {
      ui.success('All feature localization keys are present.');
    } else {
      ui.error('Some features are missing localization keys.');
    }
    return allPassed;
  }

  bool _checkGetxL10nKeys(
    CliUi ui,
    Directory targetDir,
    List<String> features,
  ) {
    final getxFile = File(
      _join(targetDir.path, 'lib/core/localization/getx_localization.dart'),
    );
    if (!getxFile.existsSync()) {
      ui.warn(
        'lib/core/localization/getx_localization.dart not found — run "arcle localization add".',
      );
      return false;
    }

    final content = getxFile.readAsStringSync();
    var allPassed = true;
    for (final feature in features) {
      final key = _expectedL10nKey(feature);
      if (content.contains("'$key'")) {
        ui.success('$feature — key "$key" found');
      } else {
        allPassed = false;
        ui.warn('$feature — missing key "$key" in getx_localization.dart');
      }
    }

    if (allPassed) {
      ui.success('All feature localization keys are present.');
    } else {
      ui.error('Some features are missing localization keys.');
    }
    return allPassed;
  }

  String _expectedL10nKey(String feature) {
    switch (feature) {
      case 'demo':
        return 'login_title';
      case 'settings':
        return 'settings';
      default:
        return '${feature}_title';
    }
  }

  // ─────────────────────────────────────────────────────────────────────────

  String _join(String base, String relative) {
    final normalized = relative.replaceAll('/', Platform.pathSeparator);
    return '$base${Platform.pathSeparator}$normalized';
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle verify [options]',
      '',
      'Options:',
      parser().usage,
      '',
      'Examples:',
      '  arcle verify                        # run all verification checks',
    ].join('\n');
  }
}

const Set<String> _generatedBoilerplateTests = {
  'test/widget_test.dart',
  'test/features/auth/login_screen_test.dart',
  'test/features/settings/settings_screen_test.dart',
};

enum _SixteenKbStatus { pass, fail, unknown }

class _SixteenKbReport {
  const _SixteenKbReport(this.status, this.details);

  final _SixteenKbStatus status;
  final List<String> details;
}

class _ZipEntry {
  const _ZipEntry({
    required this.fileName,
    required this.compressionMethod,
    required this.compressedSize,
    required this.uncompressedSize,
    required this.localHeaderOffset,
    required this.dataOffset,
  });

  final String fileName;
  final int compressionMethod;
  final int compressedSize;
  final int uncompressedSize;
  final int localHeaderOffset;
  final int dataOffset;
}

class _ElfCheckResult {
  const _ElfCheckResult({this.issues = const [], this.error});

  final List<String> issues;
  final String? error;
}
