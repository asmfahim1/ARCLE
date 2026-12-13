import 'dart:io';

import 'package:arcle/src/commands/organize_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _BufferConsole extends Console {
  _BufferConsole() : super(enableColor: false, hasTerminal: false);
  @override
  void line(String message) {}
  @override
  void error(String message) {}
}

void main() {
  group('OrganizeCommand', () {
    test('parser has imports subcommand', () {
      final parser = OrganizeCommand.parser();
      expect(parser.commands.containsKey('imports'), isTrue);
    });

    test('imports supports path and check options', () {
      final result = OrganizeCommand.parser().parse([
        'imports',
        '--path',
        'example',
        '--check',
      ]);
      expect(result.command!['path'], 'example');
      expect(result.command!['check'], isTrue);
    });

    test('imports --check returns fail exit code then fixes cleanly', () async {
      final tempDir = Directory.systemTemp.createTempSync('arcle_organize_');
      try {
        File(
          '${tempDir.path}${Platform.pathSeparator}pubspec.yaml',
        ).writeAsStringSync('name: my_app\n');
        final file = File(
          '${tempDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}features${Platform.pathSeparator}demo${Platform.pathSeparator}screen.dart',
        );
        file.parent.createSync(recursive: true);
        file.writeAsStringSync('''
import '../../core/app.dart';
import 'package:flutter/material.dart'
    show Widget, BuildContext;
import 'dart:async';

class DemoScreen {}
''');

        final checkCmd = OrganizeCommand.parser().parse([
          'imports',
          '--path',
          tempDir.path,
          '--check',
        ]);
        final checkCode = await OrganizeCommand(_BufferConsole()).run(checkCmd);
        expect(checkCode, ExitCode.software.code);

        final fixCmd = OrganizeCommand.parser().parse([
          'imports',
          '--path',
          tempDir.path,
        ]);
        final fixCode = await OrganizeCommand(_BufferConsole()).run(fixCmd);
        expect(fixCode, ExitCode.success.code);

        final normalized = file.readAsStringSync();
        expect(normalized, contains("import 'dart:async';"));
        expect(normalized, contains("import 'package:my_app/core/app.dart';"));
        expect(normalized, contains('show Widget, BuildContext;'));
        expect(
          normalized.indexOf("import 'dart:async';"),
          lessThan(normalized.indexOf('package:flutter')),
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
