import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/history_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _BufferConsole extends Console {
  _BufferConsole() : super(enableColor: false, hasTerminal: false);
  final lines = <String>[];
  final errors = <String>[];

  @override
  void line(String message) => lines.add(message);

  @override
  void error(String message) => errors.add(message);
}

void main() {
  group('HistoryCommand', () {
    test('returns usage JSON when --summary is missing', () async {
      final console = _BufferConsole();
      final code = await HistoryCommand(
        console,
      ).run(HistoryCommand.parser().parse(['add', '--json']));
      expect(code, ExitCode.usage.code);
      final json = jsonDecode(console.lines.single) as Map<String, dynamic>;
      expect(json['ok'], isFalse);
      expect(json['error'], contains('--summary'));
    });

    test('appends root and feature history entries with --json', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_hist_cmd_');
      try {
        final console = _BufferConsole();
        final code = await HistoryCommand(console).run(
          HistoryCommand.parser().parse([
            'add',
            '--path',
            tempDir.path,
            '--feature',
            'orders',
            '--summary',
            'Added offline cache',
            '--agent',
            'gemini',
            '--json',
          ]),
        );
        expect(code, ExitCode.success.code);
        final json = jsonDecode(console.lines.single) as Map<String, dynamic>;
        expect(json['ok'], isTrue);
        expect(json['feature'], 'orders');

        final rootHistory = File(
          '${tempDir.path}${Platform.pathSeparator}docs${Platform.pathSeparator}HISTORY.md',
        ).readAsStringSync();
        expect(rootHistory, contains('Added offline cache'));
        expect(rootHistory, contains('gemini'));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
