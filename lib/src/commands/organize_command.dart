import 'dart:io';

import 'package:args/args.dart';
import 'package:io/io.dart';

import '../ui/cli_ui.dart';
import '../utils/console.dart';
import '../utils/dart_import_normalizer.dart';
import '../utils/pubspec_editor.dart';

class OrganizeCommand {
  OrganizeCommand(this.console);

  final Console console;

  static ArgParser parser() {
    final imports = ArgParser()
      ..addOption(
        'path',
        abbr: 'p',
        help: 'Directory of an ARCLE Flutter project',
        defaultsTo: Directory.current.path,
      )
      ..addFlag(
        'check',
        help: 'Show files that would change without writing them',
        negatable: false,
      );

    return ArgParser()
      ..addFlag('help', abbr: 'h', negatable: false)
      ..addCommand('imports', imports);
  }

  Future<int> run(ArgResults cmd) async {
    final ui = CliUi(console);
    if (cmd['help'] == true) {
      console.line(_usage());
      return ExitCode.success.code;
    }
    if (cmd.command?.name != 'imports') {
      ui.error('Missing organize target.');
      console.line(_usage());
      return ExitCode.usage.code;
    }

    final imports = cmd.command!;
    final project = Directory(imports['path'] as String);
    if (!project.existsSync()) {
      ui.error('Directory not found: ${project.path}');
      return ExitCode.usage.code;
    }

    final packageName = _packageName(project);
    if (packageName == null) {
      ui.error('pubspec.yaml with a valid package name was not found.');
      return ExitCode.usage.code;
    }

    final checkOnly = imports['check'] == true;
    final files = _dartFiles(project);
    var changed = 0;
    ui.section(checkOnly ? 'Checking Imports' : 'Organizing Imports');
    ui.step('PROJECT ', project.path);
    ui.step('PACKAGE ', packageName);

    for (final file in files) {
      final original = file.readAsStringSync();
      final relative = _relativePath(project, file);
      final updated = DartImportNormalizer.normalizeContent(
        original,
        relativeFilePath: relative,
        packageName: packageName,
        projectDir: project,
      );
      if (updated == original) continue;
      changed++;
      if (checkOnly) {
        ui.warn('Would update $relative');
      } else {
        file.writeAsStringSync(updated);
        ui.itemUpdated(relative);
      }
    }

    if (changed == 0) {
      ui.success('Imports are already organized.');
    } else if (checkOnly) {
      ui.info('$changed file(s) need import organization.');
      return ExitCode.software.code;
    } else {
      ui.success('Organized imports in $changed file(s).');
    }
    return ExitCode.success.code;
  }

  List<File> _dartFiles(Directory project) {
    final files = <File>[];
    for (final entity in project.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final normalized = entity.path.replaceAll('\\', '/');
      if (normalized.contains('/.dart_tool/') ||
          normalized.contains('/build/') ||
          normalized.contains('/.git/')) {
        continue;
      }
      files.add(entity);
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  String? _packageName(Directory project) {
    final pubspec = File(_join(project.path, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final name = PubspecEditor.readValue(pubspec.readAsStringSync(), 'name');
    if (name == null || name.isEmpty) return null;
    return name;
  }

  String _relativePath(Directory project, File file) {
    final base = project.absolute.path.replaceAll('\\', '/');
    final path = file.absolute.path.replaceAll('\\', '/');
    return path.startsWith('$base/')
        ? path.substring(base.length + 1)
        : file.path.replaceAll('\\', '/');
  }

  String _join(String base, String relative) {
    return '$base${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}';
  }

  String _usage() {
    return [
      'Usage:',
      '  arcle organize imports [options]',
      '',
      'Convert project-relative lib imports to package imports and organize them.',
      '',
      'Options:',
      parser().commands['imports']!.usage,
    ].join('\n');
  }
}
