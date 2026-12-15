import 'dart:convert';

import 'package:args/args.dart';

import 'console.dart';

/// Shared automation flag definitions and JSON output helpers across commands.
class CliOptions {
  const CliOptions._();

  /// Registers common `--json` and `--quiet` (plus optional `--dry-run`) flags.
  static ArgParser addOutputFlags(ArgParser parser, {bool dryRun = false}) {
    parser
      ..addFlag(
        'json',
        help: 'Emit machine-readable JSON output',
        negatable: false,
      )
      ..addFlag(
        'quiet',
        help: 'Suppress decorative progress output',
        negatable: false,
      );
    if (dryRun) {
      parser.addFlag(
        'dry-run',
        help: 'Preview planned changes without writing files',
        negatable: false,
      );
    }
    return parser;
  }

  /// Synchronizes output flags from [cmd] onto [console] and returns whether
  /// JSON output is active.
  static bool configureOutput(Console console, ArgResults cmd) {
    final jsonMode = readBool(cmd, 'json') || console.jsonOutput;
    final quietMode = readBool(cmd, 'quiet') || jsonMode || console.quietOutput;
    console.jsonOutput = jsonMode;
    console.quietOutput = quietMode;
    return jsonMode;
  }

  static bool readBool(ArgResults cmd, String name) {
    if (!cmd.options.contains(name)) return false;
    return cmd[name] == true;
  }

  static void printJson(Console console, Map<String, Object?> payload) {
    console.line(jsonEncode(payload));
  }

  /// Emits an error via JSON (`{"ok": false, ...}`) when [jsonMode] is active,
  /// or via [onTextError] otherwise, and returns [exitCode].
  static int fail(
    Console console, {
    required bool jsonMode,
    required String message,
    required int exitCode,
    void Function(String)? onTextError,
    String? command,
  }) {
    if (jsonMode) {
      printJson(console, {
        'ok': false,
        if (command != null) 'command': command,
        'error': message,
      });
    } else if (onTextError != null) {
      onTextError(message);
    } else {
      console.error(message);
    }
    return exitCode;
  }
}
