import '../../state_management.dart';
import 'agent_templates.dart';

class ClaudeTemplates {
  static String claudeMd(
    String projectName,
    StateManagement state, [
    NetworkClient network = NetworkClient.dio,
  ]) =>
      '''
# CLAUDE.md — Mandatory ARCLE Development Workflow Rules

This file is the mandatory entry point for Claude Code in **$projectName**.
Before starting any task-specific investigation or code modifications, you MUST read this file and the applicable shared rules in `.ai/`.

## 1. Mandatory Shared Rule Loading

Before any task-specific work:
1. Read `.ai/project-context.md` for architecture overview, layer boundaries, and directory layout.
2. Read `.ai/architecture-rules.md` for layer contracts, dependency flow, and state management rules.
3. Read `.ai/coding-rules.md` for code style, widget design, and design system standards.
4. Read `.ai/security-rules.md` for secrets, tokens, and input validation.

If any of these rule files are missing, run `arcle ai init` or `arcle configure-ai` to restore them, and report the missing files to the user before proceeding.

## 2. Project Overview & Context

- **Project**: $projectName (Flutter Clean Architecture)
- **State Management**: ${state.label}
- **Architecture**: Clean Architecture (data / domain / presentation)
- **Routing**: Named route handler
- **API**: ${network.isHttp ? 'HTTP client' : 'Dio client'} with error/response handlers

Before making any changes:
- Inspect `git status --short --branch` and recent diffs.
- Preserve all existing user modifications.
- Inspect `docs/PLAN.md` and recent entries in `docs/HISTORY.md` (and feature-level `lib/features/<feature_name>/docs/` if working on a specific feature).
- Verify files, APIs, commands, and packages before relying on them.

## 3. Key Commands

```bash
# Run the app
flutter run

# Add a new feature
arcle feature <name>

# Run all checks
arcle verify --full

# Build release APK
arcle build apk --release

# Add a locale
arcle add locale <code>
```

${AgentTemplates.sharedTaskPlanningSection(4)}

${AgentTemplates.sharedUiDesignSection(5)}

${AgentTemplates.sharedCleanArchSection(6, state)}

${AgentTemplates.sharedCodingSecuritySection(7)}

${AgentTemplates.sharedVerificationSection(8)}

${AgentTemplates.sharedWorkTrackingSection(9, 'claude')}

${AgentTemplates.sharedSwitchingSection(10, 'Codex, Gemini, or Claude')}

${AgentTemplates.sharedCompletionReportSection(11)}

## 12. Claude Preferences

- Use single quotes for strings
- Use `const` constructors wherever possible
- Use trailing commas in multi-line expressions
- Use package imports (`package:<app>/...`), not relative `../` for cross-feature imports
''';

  static String claudeSettings() => r'''
{
  "permissions": {
    "allow": [
      "Read(**)",
      "Edit(**)",
      "Write(**)",
      "Bash(flutter analyze)",
      "Bash(flutter pub get)",
      "Bash(dart format .)",
      "Bash(flutter test)",
      "Bash(arcle history add*)"
    ],
    "deny": [
      "Bash(rm -rf *)",
      "Bash(git push --force)"
    ]
  }
}
''';
}
