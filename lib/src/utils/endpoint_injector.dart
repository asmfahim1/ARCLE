import 'dart:io';

import 'string_helpers.dart';

class EndpointInjector {
  static void inject(Directory base, String featureName) {
    final file = File(
      '${base.path}${Platform.pathSeparator}lib/core/utils/endpoints.dart',
    );
    if (!file.existsSync()) {
      return;
    }

    final content = file.readAsStringSync();
    const marker = '// arcle:feature_endpoints';
    if (!content.contains(marker)) return;

    final snake = StringHelpers.snakeCase(featureName);
    final camel = StringHelpers.camelCase(featureName);

    if (content.contains('${camel}List')) return;

    final block =
        '''
  // ----- $snake endpoints -----
  static const ${camel}List = '/$snake';
  static const ${camel}Detail = '/$snake/{id}';
  // ----- end $snake -----
''';

    final updated = content.replaceFirst(marker, '$block  $marker');
    file.writeAsStringSync(updated);
  }

  /// Removes previously injected endpoints for [featureName].
  static bool remove(Directory base, String featureName) {
    final file = File(
      '${base.path}${Platform.pathSeparator}lib/core/utils/endpoints.dart',
    );
    if (!file.existsSync()) return false;

    final original = file.readAsStringSync();
    final snake = StringHelpers.snakeCase(featureName);
    final camel = StringHelpers.camelCase(featureName);

    final blockPattern = RegExp(
      '\\r?\\n?[ \\t]*// ----- ${RegExp.escape(snake)} endpoints -----[\\s\\S]*?// ----- end ${RegExp.escape(snake)} -----[ \\t]*\\r?\\n?',
    );
    var updated = original.replaceAll(blockPattern, '\n');
    if (updated == original) {
      final linePattern = RegExp(
        '(?:[ \\t]*//[ \\t]*Users endpoints[ \\t]*\\r?\\n)?'
        '[ \\t]*static const (?:String\\s+)?${RegExp.escape(camel)}(?:List|Detail)\\s*=[^;]+;[ \\t]*\\r?\\n?',
      );
      updated = original.replaceAll(linePattern, '');
    }

    if (updated == original) return false;
    file.writeAsStringSync(updated);
    return true;
  }
}
