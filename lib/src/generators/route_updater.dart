import 'dart:io';

import '../state_management.dart';
import '../utils/dart_import_normalizer.dart';

class RouteUpdater {
  RouteUpdater({required this.stdout, required this.stderr});

  final void Function(String message) stdout;
  final void Function(String message) stderr;

  void addFeatureRoute(
    Directory base,
    String featureName,
    StateManagement state,
  ) {
    _addAppRouteConstant(base, featureName);
    if (state == StateManagement.getx) {
      _addGetxRoute(base, featureName);
      return;
    }
    _addAppRouterRoute(base, featureName);
  }

  void _addAppRouteConstant(Directory base, String featureName) {
    final routesFile = File(
      '${base.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core'
      '${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_routes.dart',
    );
    if (!routesFile.existsSync()) {
      return;
    }

    final content = routesFile.readAsStringSync();
    const marker = '// arcle:feature_routes';
    if (!content.contains(marker)) return;

    final name = _camelCase(_pascalCase(featureName));
    final line = "  static const $name = '/$featureName';";
    if (content.contains(line)) return;

    final updated = content.replaceFirst(marker, '$line\n  $marker');
    routesFile.writeAsStringSync(updated);
    stdout('Updated: lib/core/route_handler/app_routes.dart');
  }

  void _addAppRouterRoute(Directory base, String featureName) {
    final routerFile = File(
      '${base.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core'
      '${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_router.dart',
    );

    if (!routerFile.existsSync()) {
      stderr('app_router.dart not found; skipping router update.');
      return;
    }

    var content = routerFile.readAsStringSync();
    const importMarker = '// arcle:feature_imports';
    const caseMarker = '// arcle:feature_cases';
    if (!content.contains(importMarker) || !content.contains(caseMarker)) {
      stderr('app_router.dart markers not found; skipping router update.');
      return;
    }

    final className = _pascalCase(featureName);
    final routeName = _camelCase(className);
    final importLine =
        "import '../../features/$featureName/presentation/pages/${featureName}_screen.dart';";
    final caseLines =
        '''
      case AppRoutes.$routeName:
        return MaterialPageRoute(builder: (_) => const ${className}Screen());''';

    if (!content.contains(importLine)) {
      content = content.replaceFirst(
        importMarker,
        '$importMarker\n$importLine',
      );
    }

    if (!content.contains(caseLines)) {
      content = content.replaceFirst(
        caseMarker,
        '$caseLines\n      $caseMarker',
      );
    }

    content = _normalizeRouterImports(base, content);
    routerFile.writeAsStringSync(content);
    stdout('Updated: lib/core/route_handler/app_router.dart');
  }

  void _addGetxRoute(Directory base, String featureName) {
    final routerFile = File(
      '${base.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core'
      '${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_router.dart',
    );

    if (!routerFile.existsSync()) {
      stderr('app_router.dart not found; skipping route update.');
      return;
    }

    final className = _pascalCase(featureName);
    final importLine =
        "import '../../features/$featureName/presentation/pages/${featureName}_screen.dart';";
    final bindingImport =
        "import '../../features/$featureName/presentation/bindings/${featureName}_binding.dart';";
    final entryLine =
        "    GetPage(name: AppRoutes.${_camelCase(className)}, page: () => const ${className}Screen(), binding: ${className}Binding(), middlewares: [AppRouter.guardMiddleware]),";

    var content = routerFile.readAsStringSync();

    const importMarker = '// arcle:feature_imports';
    const pageMarker = '// arcle:feature_pages';
    if (!content.contains(importMarker) || !content.contains(pageMarker)) {
      stderr('app_router.dart markers not found; skipping route update.');
      return;
    }

    if (!content.contains(importLine)) {
      content = content.replaceFirst(
        importMarker,
        '$importMarker\n$importLine\n$bindingImport',
      );
    }

    if (!content.contains(entryLine)) {
      content = content.replaceFirst(pageMarker, '$entryLine\n    $pageMarker');
    }

    content = _normalizeRouterImports(base, content);
    routerFile.writeAsStringSync(content);
    stdout('Updated: lib/core/route_handler/app_router.dart');
  }

  /// Removes route constant, router case/GetPage, and screen imports for [featureName].
  bool removeFeatureRoute(
    Directory base,
    String featureName,
    StateManagement state,
  ) {
    var changed = false;
    final snake = _snake(featureName);
    final className = _pascalCase(snake);
    final routeName = _camelCase(className);

    final routesFile = File(
      '${base.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core'
      '${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_routes.dart',
    );
    if (routesFile.existsSync()) {
      final original = routesFile.readAsStringSync();
      final linePattern = RegExp(
        '[ \\t]*static const ${RegExp.escape(routeName)}\\s*=[^;]+;[ \\t]*\\r?\\n?',
      );
      var updated = original.replaceAll(linePattern, '');
      updated = updated.replaceAllMapped(
        RegExp(
          'static String authenticatedRoute = ${RegExp.escape(routeName)};',
        ),
        (_) => 'static String authenticatedRoute = settings;',
      );
      if (updated != original) {
        routesFile.writeAsStringSync(updated);
        stdout('Updated: lib/core/route_handler/app_routes.dart');
        changed = true;
      }
    }

    final routerFile = File(
      '${base.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core'
      '${Platform.pathSeparator}route_handler${Platform.pathSeparator}app_router.dart',
    );
    if (routerFile.existsSync()) {
      final original = routerFile.readAsStringSync();
      var updated = DartImportNormalizer.removeFeatureDirectives(
        original,
        snake,
      );
      if (state == StateManagement.getx) {
        updated = DartImportNormalizer.removeBalancedCall(
          updated,
          RegExp(
            'GetPage(?:<[^>]+>)?\\(\\s*name:\\s*AppRoutes\\.${RegExp.escape(routeName)}\\b',
          ),
        );
      } else {
        final casePattern = RegExp(
          '[ \\t]*case AppRoutes\\.${RegExp.escape(routeName)}:[ \\t]*\\r?\\n\\s*return\\s+MaterialPageRoute(?:<[^>]+>)?\\([\\s\\S]*?\\);[ \\t]*\\r?\\n?',
        );
        updated = updated.replaceAll(casePattern, '');
      }
      if (updated != original) {
        updated = _normalizeRouterImports(base, updated);
        routerFile.writeAsStringSync(updated);
        stdout('Updated: lib/core/route_handler/app_router.dart');
        changed = true;
      }
    }

    return changed;
  }

  String _snake(String input) {
    return input
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m[1]}_${m[2]}',
        )
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '')
        .toLowerCase();
  }

  String _normalizeRouterImports(Directory base, String content) {
    return DartImportNormalizer.normalizeContentWithMarker(
      content,
      projectDir: base,
      relativeFilePath: 'lib/core/route_handler/app_router.dart',
    );
  }

  String _pascalCase(String input) {
    final normalized = input.trim().replaceAll(RegExp(r'[^A-Za-z0-9]+'), ' ');
    final parts = normalized.split(RegExp(r'\s+'));
    return parts.map((part) {
      if (part.isEmpty) return '';
      return part[0].toUpperCase() + part.substring(1);
    }).join();
  }

  String _camelCase(String input) {
    if (input.isEmpty) return input;
    return input[0].toLowerCase() + input.substring(1);
  }
}
