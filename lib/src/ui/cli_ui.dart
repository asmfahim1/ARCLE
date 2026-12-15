import '../utils/console.dart';
import '../utils/version.dart';

class CliUi {
  CliUi(this.console);

  final Console console;

  bool get _quiet => console.suppressDecorations;

  void showWelcome() {
    if (_quiet) return;
    _banner(
      title: '   🚀 ARCLE Version : $arcleVersion',
      subtitle: 'Build scalable, production-ready apps with ease.',
      compact: true,
    );
    console.line('');
  }

  void showFirstRunGreeting() {
    if (_quiet) return;
    _banner(
      title: '   🚀 ARCLE Version : $arcleVersion',
      subtitle: 'Your companion for clean, scalable Flutter apps.',
      compact: false,
    );
    console.line('');
    console.line(
      console.color(
        '  👋 Welcome! Looks like this is your first time using Arcle.',
        ConsoleColor.green,
      ),
    );
    console.line('');
    console.line(console.bold('  💡 Quick Start:'));
    console.line(
      '     ${console.color('→', ConsoleColor.cyan)} arcle create my_app    Create a new Flutter project',
    );
    console.line(
      '     ${console.color('→', ConsoleColor.cyan)} arcle feature login    Add a feature module',
    );
    console.line(
      '     ${console.color('→', ConsoleColor.cyan)} arcle --help           See all commands',
    );
    console.line('');
  }

  void section(String title) {
    if (_quiet) return;
    console.line('');
    console.line(console.bold('━━━ $title ━━━'));
  }

  void step(String label, String message) {
    if (_quiet) return;
    console.line('  ${_tag(label, ConsoleColor.cyan)} $message');
  }

  void info(String message) {
    if (_quiet) return;
    console.line('  ${console.color('ℹ', ConsoleColor.magenta)}  $message');
  }

  void success(String message) {
    if (_quiet) return;
    console.line('  ${console.color('✓', ConsoleColor.green)}  $message');
  }

  void warn(String message) {
    if (_quiet) return;
    console.line('  ${console.color('⚠', ConsoleColor.yellow)}  $message');
  }

  void error(String message) {
    if (console.jsonOutput) return;
    console.error('  ${console.color('✗', ConsoleColor.red)}  $message');
  }

  void progress(
    String label,
    int percent, {
    String message = '',
    int width = 24,
  }) {
    if (_quiet) return;
    final clamped = percent.clamp(0, 100);
    final filled = ((clamped / 100) * width).round();
    final bar =
        '[${console.color('█' * filled, ConsoleColor.green)}${'░' * (width - filled)}]';
    final suffix = message.trim().isEmpty ? '' : ' → ${message.trim()}';
    final icon = clamped >= 100 ? '✓' : '◐';
    console.write(
      '\r  ${_tag(label, ConsoleColor.cyan)} $bar $clamped% $icon$suffix',
    );
    if (clamped >= 100) {
      console.write('\n');
    }
  }

  void raw(String message) {
    if (_quiet) return;
    console.line(message);
  }

  void itemCreated(String path) {
    if (_quiet) return;
    console.line('    ${console.color('+', ConsoleColor.green)} $path');
  }

  void itemUpdated(String path) {
    if (_quiet) return;
    console.line('    ${console.color('~', ConsoleColor.cyan)} $path');
  }

  void itemSkipped(String path) {
    if (_quiet) return;
    console.line(
      '    ${console.color('○', ConsoleColor.yellow)} $path ${console.color('(exists)', ConsoleColor.yellow)}',
    );
  }

  void nextSteps(List<String> steps, {String? projectPath}) {
    if (_quiet) return;
    console.line('');
    console.line(console.bold('🎯 What\'s Next?'));
    console.line('');
    for (var i = 0; i < steps.length; i++) {
      console.line(
        '   ${console.color('${i + 1})', ConsoleColor.cyan)} ${steps[i]}',
      );
    }
    console.line('');
    if (projectPath != null) {
      console.line(
        console.color(
          '   📖 Check docs/PLAN.md & HISTORY.md (run "arcle gen-doc" for documentation/)',
          ConsoleColor.yellow,
        ),
      );
      console.line('');
    }
  }

  void log(String message) {
    if (message.startsWith('Created: ')) {
      itemCreated(message.substring('Created: '.length));
      return;
    }
    if (message.startsWith('Updated: ')) {
      itemUpdated(message.substring('Updated: '.length));
      return;
    }
    if (message.startsWith('Skipped (exists): ')) {
      itemSkipped(message.substring('Skipped (exists): '.length));
      return;
    }
    if (message.toLowerCase().contains('skipping')) {
      warn(message);
      return;
    }
    raw(message);
  }

  void logError(String message) {
    if (message.toLowerCase().contains('skipping') ||
        message.startsWith('Skipped')) {
      warn(message);
      return;
    }
    error(message);
  }

  void _banner({
    required String title,
    String? subtitle,
    required bool compact,
  }) {
    const innerWidth = 58;
    final border = console.color('║', ConsoleColor.cyan);
    final lineBorder = '═' * innerWidth;
    console.line('');
    console.line(console.color('  ╔$lineBorder╗', ConsoleColor.cyan));
    console.line(
      '  $border ${console.bold(_padVisible(title, innerWidth - 2))} $border',
    );
    if (subtitle != null && subtitle.trim().isNotEmpty) {
      console.line(
        '  $border ${_padVisible(' $subtitle', innerWidth - 2)} $border',
      );
    }
    console.line(console.color('  ╚$lineBorder╝', ConsoleColor.cyan));
  }

  String _padVisible(String text, int width) {
    final len = text.length;
    if (len >= width) return text;
    return '$text${' ' * (width - len)}';
  }

  String _tag(String label, ConsoleColor color) {
    return console.color('[$label]', color);
  }
}
