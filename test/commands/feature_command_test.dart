import 'package:arcle/src/commands/feature_command.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:io/io.dart';
import 'package:test/test.dart';

class _QuietConsole extends Console {
  _QuietConsole() : super(enableColor: false, hasTerminal: false);
  final errors = <String>[];
  @override
  void line(String message) {}
  @override
  void error(String message) => errors.add(message);
}

void main() {
  group('FeatureCommand', () {
    test('parser supports create subcommand', () {
      final results = FeatureCommand.parser().parse(['create', 'demo']);
      expect(results.command?.name, 'create');
    });

    test('parser has create subcommand in commands', () {
      final parser = FeatureCommand.parser();
      expect(parser.commands.containsKey('create'), isTrue);
    });

    test('parser supports help flag', () {
      final results = FeatureCommand.parser().parse(['--help']);
      expect(results['help'], isTrue);
    });

    test('create subcommand supports state option', () {
      final results = FeatureCommand.parser().parse([
        'create',
        '--state',
        'bloc',
        'auth',
      ]);
      expect(results.command!['state'], 'bloc');
    });

    test('create subcommand supports all state options', () {
      expect(
        FeatureCommand.parser().parse([
          'create',
          '--state',
          'bloc',
          'auth',
        ]).command!['state'],
        'bloc',
      );
      expect(
        FeatureCommand.parser().parse([
          'create',
          '--state',
          'getx',
          'auth',
        ]).command!['state'],
        'getx',
      );
      expect(
        FeatureCommand.parser().parse([
          'create',
          '--state',
          'riverpod',
          'auth',
        ]).command!['state'],
        'riverpod',
      );
    });

    test('create subcommand supports force flag', () {
      final results = FeatureCommand.parser().parse([
        'create',
        '--force',
        'auth',
      ]);
      expect(results.command!['force'], isTrue);
    });

    test('create subcommand defaults force to false', () {
      final results = FeatureCommand.parser().parse(['create', 'auth']);
      expect(results.command!['force'], isFalse);
      expect(results.command!['skip-codegen'], isFalse);
    });

    test('supports --skip-codegen flag', () {
      final results = FeatureCommand.parser().parse(['--skip-codegen', 'auth']);
      expect(results['skip-codegen'], isTrue);
    });

    test(
      'root command accepts direct options and rejects unsafe feature names',
      () async {
        final results = FeatureCommand.parser().parse([
          '--state',
          'getx',
          '--no-interactive',
          '../evil',
        ]);
        final console = _QuietConsole();
        final code = await FeatureCommand(console).run(results);
        expect(code, ExitCode.usage.code);
        expect(console.errors.join('\n'), contains('path separators'));
      },
    );
  });
}
