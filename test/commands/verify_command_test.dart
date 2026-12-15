import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arcle/src/commands/verify_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:arcle/src/utils/process_runner.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _BufferConsole extends Console {
  _BufferConsole() : super(enableColor: false, hasTerminal: false);
  final lines = <String>[];
  @override
  void line(String message) => lines.add(message);
  @override
  void error(String message) => lines.add(message);
}

class _FakeProcessRunner implements ProcessRunner {
  final recordedArgs = <List<String>>[];

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) async {
    recordedArgs.add([executable, ...arguments]);
    return ProcessResult(0, 0, '', '');
  }

  @override
  Future<ProcessResult> runWithStdin(
    String executable,
    List<String> arguments, {
    required String stdinInput,
    String? workingDirectory,
    bool runInShell = false,
  }) async {
    return ProcessResult(0, 0, '', '');
  }

  @override
  Future<Process> start(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) {
    throw UnimplementedError();
  }
}

void main() {
  group('VerifyCommand', () {
    test('parser supports skip flags', () {
      final results = VerifyCommand.parser().parse([
        '--skip-analyze',
        '--skip-test',
        '--skip-codegen',
        '--include-boilerplate-tests',
      ]);
      expect(results['skip-analyze'], isTrue);
      expect(results['skip-test'], isTrue);
      expect(results['skip-codegen'], isTrue);
      expect(results['include-boilerplate-tests'], isTrue);
    });

    test('parser supports state option', () {
      final results = VerifyCommand.parser().parse(['--state', 'riverpod']);
      expect(results['state'], 'riverpod');
    });

    test('parser defaults interactive to true', () {
      final results = VerifyCommand.parser().parse([]);
      expect(results['interactive'], isTrue);
    });

    test('without --full skips 16KB/feature/asset/l10n checks', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_verify_');
      try {
        File(
          '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
        ).writeAsStringSync('state: bloc\nnetwork: dio\n');

        final runner = _FakeProcessRunner();
        final console = _BufferConsole();
        final cmd = VerifyCommand.parser().parse([
          '--path',
          tempDir.path,
          '--no-interactive',
        ]);
        final code = await VerifyCommand(
          console,
          processRunner: runner,
        ).run(cmd);

        expect(code, ExitCode.success.code);
        expect(
          runner.recordedArgs.any((args) => args.contains('apk')),
          isFalse,
        );
        expect(
          runner.recordedArgs.any((args) => args.contains('--force-jit')),
          isTrue,
        );
        final report = File(
          '${tempDir.path}${Platform.pathSeparator}docs${Platform.pathSeparator}verify_report.md',
        );
        expect(report.existsSync(), isTrue);
        expect(report.readAsStringSync(), contains('Code generation: passed'));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test(
      '--check-features and --check-l10n handle built-in demo/settings cleanly',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_verify_fn_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync('state: riverpod\n');
          Directory(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}demo',
          ).createSync(recursive: true);
          Directory(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}settings',
          ).createSync(recursive: true);
          Directory(
            '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs',
          ).createSync(recursive: true);
          File(
            '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs${Platform.pathSeparator}en.json',
          ).writeAsStringSync('{"login_title":"Login","settings":"Settings"}');

          final runner = _FakeProcessRunner();
          final cmd = VerifyCommand.parser().parse([
            '--path',
            tempDir.path,
            '--skip-analyze',
            '--skip-test',
            '--check-features',
            '--check-l10n',
            '--no-interactive',
          ]);
          final code = await VerifyCommand(
            _BufferConsole(),
            processRunner: runner,
          ).run(cmd);
          expect(code, ExitCode.success.code);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      '--check-16kb validates aligned APK, compressed AAB, and ZIP64 + emits JSON',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_v16kb_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync('state: bloc\n');

          final goodSo = _buildElf64So(align: 16384);
          final badSo = _buildElf64So(align: 4096);

          // 1. Valid 16 KB APK (stored .so aligned at 16384 offset + 16 KB ELF).
          final goodApk =
              File('${tempDir.path}${Platform.pathSeparator}good.apk')
                ..writeAsBytesSync(
                  _buildSingleEntryZip(
                    entryName: 'lib/arm64-v8a/libapp.so',
                    payload: goodSo,
                    alignData16Kb: true,
                  ),
                );
          final apkConsole = _BufferConsole();
          final apkCode =
              await VerifyCommand(
                apkConsole,
                processRunner: _FakeProcessRunner(),
              ).run(
                VerifyCommand.parser().parse([
                  '--path',
                  tempDir.path,
                  '--skip-analyze',
                  '--skip-test',
                  '--skip-codegen',
                  '--check-16kb',
                  '--artifact',
                  goodApk.path,
                  '--no-interactive',
                  '--json',
                ]),
              );
          expect(apkCode, ExitCode.success.code);
          final apkJson =
              jsonDecode(apkConsole.lines.last) as Map<String, dynamic>;
          expect(apkJson['ok'], isTrue);

          // 2. Deflated AAB with valid 16 KB ELF + ZIP64 headers passes.
          final goodAab =
              File('${tempDir.path}${Platform.pathSeparator}good.aab')
                ..writeAsBytesSync(
                  _buildSingleEntryZip(
                    entryName: 'base/lib/arm64-v8a/libapp.so',
                    payload: goodSo,
                    compressionMethod: 8,
                    useZip64: true,
                  ),
                );
          final aabConsole = _BufferConsole();
          final aabCode =
              await VerifyCommand(
                aabConsole,
                processRunner: _FakeProcessRunner(),
              ).run(
                VerifyCommand.parser().parse([
                  '--path',
                  tempDir.path,
                  '--skip-analyze',
                  '--skip-test',
                  '--skip-codegen',
                  '--check-16kb',
                  '--artifact',
                  goodAab.path,
                  '--no-interactive',
                  '--json',
                ]),
              );
          expect(aabCode, ExitCode.success.code);

          // 3. AAB with 4 KB PT_LOAD alignment fails cleanly.
          final badAab = File('${tempDir.path}${Platform.pathSeparator}bad.aab')
            ..writeAsBytesSync(
              _buildSingleEntryZip(
                entryName: 'base/lib/arm64-v8a/libapp.so',
                payload: badSo,
              ),
            );
          final badCode =
              await VerifyCommand(
                _BufferConsole(),
                processRunner: _FakeProcessRunner(),
              ).run(
                VerifyCommand.parser().parse([
                  '--path',
                  tempDir.path,
                  '--skip-analyze',
                  '--skip-test',
                  '--skip-codegen',
                  '--check-16kb',
                  '--artifact',
                  badAab.path,
                  '--no-interactive',
                ]),
              );
          expect(badCode, ExitCode.software.code);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      '--check-16kb auto-passes --flavor=prod and inspects app-prod-release.apk',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_vflavor_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('name: vflavor_app\n');
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync(
            'state: riverpod\nstate_option: 3\ncreated_at: 2026-12-14T10:00:00.000\n',
          );
          final gradleKts = File(
            '${tempDir.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle.kts',
          )..parent.createSync(recursive: true);
          gradleKts.writeAsStringSync('''
android {
    flavorDimensions += "default"
    productFlavors {
        create("stag") { dimension = "default" }
        create("prod") { dimension = "default" }
    }
}
''');
          final goodSo = _buildElf64So(align: 16384);
          final apk = File(
            '${tempDir.path}${Platform.pathSeparator}build${Platform.pathSeparator}app${Platform.pathSeparator}outputs${Platform.pathSeparator}flutter-apk${Platform.pathSeparator}app-prod-release.apk',
          )..parent.createSync(recursive: true);
          apk.writeAsBytesSync(
            _buildSingleEntryZip(
              entryName: 'lib/arm64-v8a/libapp.so',
              payload: goodSo,
              alignData16Kb: true,
            ),
          );

          final runner = _FakeProcessRunner();
          final console = _BufferConsole();
          final code = await VerifyCommand(console, processRunner: runner).run(
            VerifyCommand.parser().parse([
              '--path',
              tempDir.path,
              '--skip-analyze',
              '--skip-test',
              '--skip-codegen',
              '--check-16kb',
              '--no-interactive',
              '--json',
            ]),
          );

          expect(code, ExitCode.success.code);
          expect(runner.recordedArgs.single, contains('--flavor=prod'));
          final payload =
              jsonDecode(console.lines.single) as Map<String, dynamic>;
          expect(payload['ok'], isTrue);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );

    test(
      '--check-features requires *_local_source.dart and 32-bit ELF32 notes do not fail 16 KB check',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('arcle_vlocal_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
          ).writeAsStringSync('state: riverpod\n');
          final featureDir = Directory(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}orders',
          );
          for (final rel in const [
            'data/model/orders_model.dart',
            'data/source/orders_remote_source.dart',
            'data/repository/orders_repository_impl.dart',
            'domain/entity/orders_entity.dart',
            'domain/repository/orders_repository.dart',
            'domain/usecase/orders_usecase.dart',
            'presentation/pages/orders_screen.dart',
            'presentation/providers/orders_providers.dart',
            'presentation/state/orders_state.dart',
          ]) {
            File(
                '${featureDir.path}${Platform.pathSeparator}${rel.replaceAll('/', Platform.pathSeparator)}',
              )
              ..parent.createSync(recursive: true)
              ..writeAsStringSync('// ok');
          }

          final failCode =
              await VerifyCommand(
                _BufferConsole(),
                processRunner: _FakeProcessRunner(),
              ).run(
                VerifyCommand.parser().parse([
                  '--path',
                  tempDir.path,
                  '--skip-analyze',
                  '--skip-test',
                  '--skip-codegen',
                  '--check-features',
                  '--no-interactive',
                ]),
              );
          expect(failCode, ExitCode.software.code);

          // 32-bit armeabi-v7a 4 KB alignment inside AAB passes with note.
          final elf32Bytes = Uint8List(52 + 32);
          final d = ByteData.sublistView(elf32Bytes);
          elf32Bytes[0] = 0x7f;
          elf32Bytes[1] = 0x45;
          elf32Bytes[2] = 0x4c;
          elf32Bytes[3] = 0x46;
          elf32Bytes[4] = 1; // ELF32
          elf32Bytes[5] = 1;
          elf32Bytes[6] = 1;
          d.setUint32(28, 52, Endian.little);
          d.setUint16(42, 32, Endian.little);
          d.setUint16(44, 1, Endian.little);
          d.setUint32(52, 1, Endian.little);
          d.setUint32(80, 4096, Endian.little);

          final aab32 =
              File('${tempDir.path}${Platform.pathSeparator}armeabi32.aab')
                ..writeAsBytesSync(
                  _buildSingleEntryZip(
                    entryName: 'base/lib/armeabi-v7a/libapp.so',
                    payload: elf32Bytes,
                    compressionMethod: 8,
                  ),
                );
          final code32 =
              await VerifyCommand(
                _BufferConsole(),
                processRunner: _FakeProcessRunner(),
              ).run(
                VerifyCommand.parser().parse([
                  '--path',
                  tempDir.path,
                  '--skip-analyze',
                  '--skip-test',
                  '--skip-codegen',
                  '--check-16kb',
                  '--artifact',
                  aab32.path,
                  '--no-interactive',
                ]),
              );
          expect(code32, ExitCode.success.code);
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}

Uint8List _buildElf64So({required int align}) {
  final bytes = Uint8List(64 + 56);
  final data = ByteData.sublistView(bytes);
  bytes[0] = 0x7f;
  bytes[1] = 0x45;
  bytes[2] = 0x4c;
  bytes[3] = 0x46;
  bytes[4] = 2; // ELF64
  bytes[5] = 1; // little-endian
  bytes[6] = 1;
  data.setUint64(32, 64, Endian.little); // e_phoff
  data.setUint16(54, 56, Endian.little); // e_phentsize
  data.setUint16(56, 1, Endian.little); // e_phnum

  // PT_LOAD program header at offset 64
  data.setUint32(64, 1, Endian.little); // p_type = PT_LOAD
  data.setUint64(72, 0, Endian.little); // p_offset
  data.setUint64(80, 0, Endian.little); // p_vaddr
  data.setUint64(112, align, Endian.little); // p_align
  return bytes;
}

Uint8List _buildSingleEntryZip({
  required String entryName,
  required Uint8List payload,
  int compressionMethod = 0,
  bool alignData16Kb = false,
  bool useZip64 = false,
}) {
  final nameBytes = utf8.encode(entryName);
  final encodedPayload = compressionMethod == 8
      ? Uint8List.fromList(ZLibCodec(raw: true).encode(payload))
      : payload;
  final extraLen = alignData16Kb
      ? ((16384 - ((30 + nameBytes.length) % 16384)) % 16384)
      : 0;

  final out = BytesBuilder();

  // Local file header
  final lfh = ByteData(30);
  lfh.setUint32(0, 0x04034b50, Endian.little);
  lfh.setUint16(4, 20, Endian.little);
  lfh.setUint16(8, compressionMethod, Endian.little);
  lfh.setUint32(18, encodedPayload.length, Endian.little);
  lfh.setUint32(22, payload.length, Endian.little);
  lfh.setUint16(26, nameBytes.length, Endian.little);
  lfh.setUint16(28, extraLen, Endian.little);
  out.add(lfh.buffer.asUint8List());
  out.add(nameBytes);
  if (extraLen > 0) out.add(Uint8List(extraLen));
  out.add(encodedPayload);

  final cdOffset = out.length;
  final cdh = ByteData(46);
  cdh.setUint32(0, 0x02014b50, Endian.little);
  cdh.setUint16(4, 20, Endian.little);
  cdh.setUint16(6, 20, Endian.little);
  cdh.setUint16(10, compressionMethod, Endian.little);
  cdh.setUint32(20, encodedPayload.length, Endian.little);
  cdh.setUint32(24, payload.length, Endian.little);
  cdh.setUint16(28, nameBytes.length, Endian.little);
  out.add(cdh.buffer.asUint8List());
  out.add(nameBytes);
  final cdSize = out.length - cdOffset;

  if (useZip64) {
    final eocd64Offset = out.length;
    final eocd64 = ByteData(56);
    eocd64.setUint32(0, 0x06064b50, Endian.little);
    eocd64.setUint64(4, 44, Endian.little);
    eocd64.setUint16(12, 45, Endian.little);
    eocd64.setUint16(14, 45, Endian.little);
    eocd64.setUint64(24, 1, Endian.little);
    eocd64.setUint64(32, 1, Endian.little);
    eocd64.setUint64(40, cdSize, Endian.little);
    eocd64.setUint64(48, cdOffset, Endian.little);
    out.add(eocd64.buffer.asUint8List());

    final loc = ByteData(20);
    loc.setUint32(0, 0x07064b50, Endian.little);
    loc.setUint64(8, eocd64Offset, Endian.little);
    loc.setUint32(16, 1, Endian.little);
    out.add(loc.buffer.asUint8List());
  }

  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054b50, Endian.little);
  eocd.setUint16(8, useZip64 ? 0xFFFF : 1, Endian.little);
  eocd.setUint16(10, useZip64 ? 0xFFFF : 1, Endian.little);
  eocd.setUint32(12, useZip64 ? 0xFFFFFFFF : cdSize, Endian.little);
  eocd.setUint32(16, useZip64 ? 0xFFFFFFFF : cdOffset, Endian.little);
  out.add(eocd.buffer.asUint8List());

  return out.toBytes();
}
