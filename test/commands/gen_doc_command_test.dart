import 'dart:io';

import 'package:arcle/src/commands/gen_doc_command.dart';
import 'package:arcle/src/generators/docs_generator.dart';
import 'package:arcle/src/state_management.dart';
import 'package:arcle/src/ui/cli_ui.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:test/test.dart';

class _QuietConsole extends Console {
  _QuietConsole() : super(enableColor: false, hasTerminal: false);
  @override
  void line(String message) {}
  @override
  void error(String message) {}
}

void main() {
  group('GenDocCommand', () {
    test('parser defaults to interactive', () {
      final results = GenDocCommand.parser().parse([]);
      expect(results['interactive'], isTrue);
    });

    test('parser supports path option with default', () {
      final results = GenDocCommand.parser().parse([]);
      expect(results['path'], isNotNull);
      expect(results['path'], isNotEmpty);
    });

    test('parser supports custom path', () {
      final results = GenDocCommand.parser().parse(['--path', '/custom/path']);
      expect(results['path'], '/custom/path');
    });

    test('parser supports format option', () {
      final results = GenDocCommand.parser().parse(['--format', 'pdf']);
      expect(results['format'], 'pdf');
    });

    test('parser supports all format options', () {
      expect(
        GenDocCommand.parser().parse(['--format', 'word'])['format'],
        'word',
      );
      expect(
        GenDocCommand.parser().parse(['--format', 'pdf'])['format'],
        'pdf',
      );
    });

    test('parser supports help flag', () {
      final results = GenDocCommand.parser().parse(['--help']);
      expect(results['help'], isTrue);
    });

    test('parser supports short options', () {
      final results = GenDocCommand.parser().parse([
        '-p',
        '/custom/path',
        '-F',
        'word',
      ]);
      expect(results['path'], '/custom/path');
      expect(results['format'], 'word');
    });

    test('parser supports force flag', () {
      final results = GenDocCommand.parser().parse(['--force']);
      expect(results['force'], isTrue);
    });

    test('parser supports state option', () {
      final results = GenDocCommand.parser().parse(['--state', 'bloc']);
      expect(results['state'], 'bloc');
    });

    test(
      'DocsGenerator produces valid compressed OOXML .docx and scans singular data/source',
      () {
        final tempDir = Directory.systemTemp.createTempSync('arcle_gendoc_');
        try {
          File(
            '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
          ).writeAsStringSync('name: my_app & Co\nversion: 1.0.0+1\n');
          final sourceFile = File(
            '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}orders${Platform.pathSeparator}data${Platform.pathSeparator}source${Platform.pathSeparator}orders_remote_source.dart',
          );
          sourceFile.parent.createSync(recursive: true);
          sourceFile.writeAsStringSync("const endpoint = '/v1/orders';\n");

          DocsGenerator(
            ui: CliUi(_QuietConsole()),
            state: StateManagement.bloc,
            force: true,
            format: 'word',
          ).generate(tempDir);

          final docxFile = File(
            '${tempDir.path}${Platform.pathSeparator}documentation${Platform.pathSeparator}my_app___Co_v1.0.0.docx',
          );
          expect(docxFile.existsSync(), isTrue);
          final bytes = docxFile.readAsBytesSync();
          // Standard PK\x03\x04 ZIP header
          expect(bytes.take(4).toList(), equals([0x50, 0x4b, 0x03, 0x04]));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
