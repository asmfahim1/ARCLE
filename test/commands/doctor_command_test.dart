import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/doctor_command.dart';
import 'package:arcle/src/utils/console.dart';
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

void main() {
  group('DoctorCommand', () {
    test('parser supports fix flag', () {
      final results = DoctorCommand.parser().parse(['--fix']);
      expect(results['fix'], isTrue);
    });

    test('parser supports force flag', () {
      final results = DoctorCommand.parser().parse(['--force']);
      expect(results['force'], isTrue);
    });

    test('parser supports state option', () {
      final results = DoctorCommand.parser().parse(['--state', 'bloc']);
      expect(results['state'], 'bloc');
    });

    test('parser defaults interactive to true', () {
      final results = DoctorCommand.parser().parse([]);
      expect(results['interactive'], isTrue);
    });

    test('emits valid JSON payload with --json', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_doc_json_');
      try {
        final console = _BufferConsole();
        final cmd = DoctorCommand.parser().parse([
          '--path',
          tempDir.path,
          '--state',
          'riverpod',
          '--no-interactive',
          '--json',
        ]);
        final code = await DoctorCommand(console).run(cmd);
        expect(code, ExitCode.software.code);
        final payload =
            jsonDecode(console.lines.single) as Map<String, dynamic>;
        expect(payload['command'], 'doctor');
        expect(payload['ok'], isFalse);
        expect(payload['issues'], isA<List<dynamic>>());
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
