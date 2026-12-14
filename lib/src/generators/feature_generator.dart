import 'dart:io';

import '../state_management.dart';
import '../templates/feature_templates.dart';
import '../ui/cli_ui.dart';
import '../utils/arcle_config.dart';
import '../utils/dart_import_normalizer.dart';
import '../utils/endpoint_injector.dart';
import '../utils/file_writer.dart';
import '../utils/history_writer.dart';
import '../utils/localization_injector.dart';
import '../utils/process_runner.dart';
import '../utils/pubspec_editor.dart';
import '../utils/string_helpers.dart';
import 'bloc_providers_updater.dart';
import 'riverpod_providers_updater.dart';
import 'route_updater.dart';

class FeatureGenerator {
  FeatureGenerator({
    required this.ui,
    required this.state,
    required this.force,
    this.processRunner = const SystemProcessRunner(),
  });

  final CliUi ui;
  final StateManagement state;
  final bool force;
  final ProcessRunner processRunner;

  void createFeature(Directory base, String featureName) {
    final safeName = StringHelpers.snakeCase(featureName);
    ui.step('GENERATE', 'Creating feature structure...');
    final writer = FileWriter(
      force: force,
      onWrite: (path) => ui.itemCreated(path),
      onSkip: (path) => ui.itemSkipped(path),
    );

    final config = ArcleConfig.readFrom(base);
    final network = config?.network ?? NetworkClient.dio;
    final files = FeatureTemplates.files(state, safeName, network: network);
    final packageName = _readPackageName(base);
    ui.raw('');
    for (final entry in files.entries) {
      final content = (packageName != null && entry.key.endsWith('.dart'))
          ? DartImportNormalizer.normalizeContent(
              entry.value,
              relativeFilePath: entry.key,
              packageName: packageName,
              projectDir: base,
            )
          : entry.value;
      writer.write(base, entry.key, content);
    }

    RouteUpdater(
      stdout: ui.log,
      stderr: ui.logError,
    ).addFeatureRoute(base, safeName, state);

    if (state == StateManagement.bloc) {
      BlocProvidersUpdater(
        stdout: ui.log,
        stderr: ui.logError,
      ).addFeatureBlocProvider(base, safeName);
    }

    if (state == StateManagement.riverpod) {
      RiverpodProvidersUpdater(
        stdout: ui.log,
        stderr: ui.logError,
      ).addFeatureProviders(base, safeName);
    }

    EndpointInjector.inject(base, safeName);
    LocalizationInjector.inject(base, safeName, state);

    HistoryWriter.appendRoot(
      base,
      summary: 'Feature "$safeName" scaffolded.',
      feature: safeName,
    );

    ui.raw('');
    ui.success('✨ Feature "$safeName" created with all layers!');
    ui.info('Includes: data/domain/presentation + routing + DI wiring');
  }

  /// Formats `lib` and `test` inside [base] using `dart format` when available.
  Future<void> formatProject(Directory base) {
    return DartImportNormalizer.formatProjectDir(processRunner, base);
  }

  String? _readPackageName(Directory base) {
    final pubspec = File('${base.path}${Platform.pathSeparator}pubspec.yaml');
    if (!pubspec.existsSync()) return null;
    final name = PubspecEditor.readValue(pubspec.readAsStringSync(), 'name');
    return (name == null || name.isEmpty) ? null : name;
  }
}
