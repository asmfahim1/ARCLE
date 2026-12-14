import 'dart:io';

import 'package:arcle/src/commands/create_command.dart';
import 'package:arcle/src/generators/platform_config_patcher.dart';
import 'package:arcle/src/ui/cli_ui.dart';
import 'package:arcle/src/utils/console.dart';
import 'package:test/test.dart';

void main() {
  group('CreateCommand', () {
    test('parser defaults to interactive', () {
      final results = CreateCommand.parser().parse([]);
      expect(results['interactive'], isTrue);
    });

    test('parser has no-flutter-create flag', () {
      final results = CreateCommand.parser().parse(['--no-flutter-create']);
      expect(results['no-flutter-create'], isTrue);
    });

    test('parser no-flutter-create defaults to false', () {
      final results = CreateCommand.parser().parse([]);
      expect(results['no-flutter-create'], isFalse);
    });

    test('parser supports state option', () {
      final results = CreateCommand.parser().parse(['--state', 'bloc']);
      expect(results['state'], 'bloc');
    });

    test('parser supports all state options', () {
      expect(
        CreateCommand.parser().parse(['--state', 'bloc'])['state'],
        'bloc',
      );
      expect(
        CreateCommand.parser().parse(['--state', 'getx'])['state'],
        'getx',
      );
      expect(
        CreateCommand.parser().parse(['--state', 'riverpod'])['state'],
        'riverpod',
      );
    });

    test('parser rejects invalid state option', () {
      expect(
        () => CreateCommand.parser().parse(['--state', 'invalid']),
        throwsA(isA<FormatException>()),
      );
    });

    test('parser supports path option with default', () {
      final results = CreateCommand.parser().parse([]);
      expect(results['path'], isNotNull);
      expect(results['path'], isNotEmpty);
    });

    test('parser supports org option', () {
      final results = CreateCommand.parser().parse(['--org', 'com.example']);
      expect(results['org'], 'com.example');
    });

    test('parser supports state-version option', () {
      final results = CreateCommand.parser().parse([
        '--state-version',
        '^1.0.0',
      ]);
      expect(results['state-version'], '^1.0.0');
    });

    test('parser supports force flag', () {
      final results = CreateCommand.parser().parse(['--force']);
      expect(results['force'], isTrue);
    });

    test('parser supports help flag', () {
      final results = CreateCommand.parser().parse(['--help']);
      expect(results['help'], isTrue);
    });

    test('parser supports network option', () {
      expect(
        CreateCommand.parser().parse(['--network', 'dio'])['network'],
        'dio',
      );
      expect(
        CreateCommand.parser().parse(['--network', 'http'])['network'],
        'http',
      );
      expect(CreateCommand.parser().parse(['-n', 'http'])['network'], 'http');
    });

    test('parser rejects invalid network option', () {
      expect(
        () => CreateCommand.parser().parse(['--network', 'invalid']),
        throwsA(isA<FormatException>()),
      );
    });

    test('parser supports short options', () {
      expect(CreateCommand.parser().parse(['-s', 'bloc'])['state'], 'bloc');
      expect(CreateCommand.parser().parse(['-n', 'dio'])['network'], 'dio');
      expect(CreateCommand.parser().parse(['-f'])['force'], isTrue);
      expect(CreateCommand.parser().parse(['-h'])['help'], isTrue);
    });

    test('parser supports --native-flavors flag defaulting to false', () {
      expect(CreateCommand.parser().parse([])['native-flavors'], isFalse);
      expect(
        CreateCommand.parser().parse(['--native-flavors'])['native-flavors'],
        isTrue,
      );
    });

    test(
      'PlatformConfigPatcher injects productFlavors only when nativeFlavors is enabled',
      () {
        final tempDir = Directory.systemTemp.createTempSync('arcle_flavors_');
        try {
          final gradleKts = File(
            '${tempDir.path}${Platform.pathSeparator}android${Platform.pathSeparator}app${Platform.pathSeparator}build.gradle.kts',
          )..parent.createSync(recursive: true);
          gradleKts.writeAsStringSync('''
android {
    compileSdk = 34
    defaultConfig {
        minSdk = 21
        targetSdk = 34
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}
''');
          final ui = CliUi(Console(enableColor: false, hasTerminal: false));
          PlatformConfigPatcher(ui: ui, nativeFlavors: false).patchAll(tempDir);
          expect(
            gradleKts.readAsStringSync(),
            isNot(contains('productFlavors')),
          );

          PlatformConfigPatcher(ui: ui, nativeFlavors: true).patchAll(tempDir);
          final updated = gradleKts.readAsStringSync();
          expect(updated, contains('flavorDimensions += "default"'));
          expect(updated, contains('productFlavors'));
          expect(updated, contains('create("stag")'));
          expect(updated, contains('applicationIdSuffix = ".stag"'));
          expect(updated, contains('create("prod")'));
        } finally {
          tempDir.deleteSync(recursive: true);
        }
      },
    );
  });
}
