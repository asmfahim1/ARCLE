import 'dart:convert';
import 'dart:io';

import 'package:arcle/src/commands/add_command.dart';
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
  group('AddCommand', () {
    test('scaffolds first locale and appends second locale with --json', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_add_loc_');
      try {
        File(
          '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
        ).writeAsStringSync(
          'name: loc_app\nversion: 1.0.0+1\ndependencies:\n  flutter:\n    sdk: flutter\nflutter:\n  uses-material-design: true\n',
        );
        File(
          '${tempDir.path}${Platform.pathSeparator}arcle.yaml',
        ).writeAsStringSync('state: riverpod\nnetwork: dio\n');

        final c1 = _BufferConsole();
        final code1 = await AddCommand(c1).run(
          AddCommand.parser().parse([
            'locale',
            'en',
            '--path',
            tempDir.path,
            '--json',
          ]),
        );
        expect(code1, ExitCode.success.code);
        final json1 = jsonDecode(c1.lines.single) as Map<String, dynamic>;
        expect(json1['ok'], isTrue);
        expect(json1['locale'], 'en');
        expect(json1['createdInfrastructure'], isTrue);

        final c2 = _BufferConsole();
        final code2 = await AddCommand(c2).run(
          AddCommand.parser().parse([
            'loc',
            'fr',
            '--path',
            tempDir.path,
            '--json',
          ]),
        );
        expect(code2, ExitCode.success.code);
        final json2 = jsonDecode(c2.lines.single) as Map<String, dynamic>;
        expect(json2['ok'], isTrue);
        expect(json2['locale'], 'fr');
        expect(json2['createdInfrastructure'], isFalse);

        final enJson = File(
          '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs${Platform.pathSeparator}en.json',
        );
        final frJson = File(
          '${tempDir.path}${Platform.pathSeparator}assets${Platform.pathSeparator}langs${Platform.pathSeparator}fr.json',
        );
        expect(enJson.existsSync(), isTrue);
        expect(frJson.existsSync(), isTrue);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('rejects invalid locale codes with JSON error', () async {
      final c = _BufferConsole();
      final code = await AddCommand(
        c,
      ).run(AddCommand.parser().parse(['locale', '1234', '--json']));
      expect(code, ExitCode.usage.code);
      final payload = jsonDecode(c.lines.single) as Map<String, dynamic>;
      expect(payload['ok'], isFalse);
      expect(payload['error'], contains('Invalid locale code'));
    });
  });
}
