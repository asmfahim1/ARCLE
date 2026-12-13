import '../../state_management.dart';
import 'agent_templates.dart';

class GeminiTemplates {
  static String geminiMd(String projectName, StateManagement state) =>
      '''
# GEMINI.md — Mandatory ARCLE Development Workflow Rules

This file is the mandatory entry point for Google Gemini in **$projectName**.
Before starting any task-specific investigation or code modifications, you MUST read this file and the applicable shared rules in `.ai/`.

## 1. Mandatory Shared Rule Loading

Before any task-specific work:
1. Read `.ai/project-context.md` for architecture overview, layer boundaries, and directory layout.
2. Read `.ai/architecture-rules.md` for layer contracts, dependency flow, and state management rules.
3. Read `.ai/coding-rules.md` for code style, widget design, and design system standards.
4. Read `.ai/security-rules.md` for secrets, tokens, and input validation.

If any of these rule files are missing, run `arcle ai init` or `arcle configure-ai` to restore them, and report the missing files to the user before proceeding.

## 2. Project Discovery & Context

- **Project**: $projectName (Flutter Clean Architecture)
- **State Management**: ${state.label}
- **Architecture**: Clean Architecture (data / domain / presentation)

Before making any changes:
- Inspect `git status --short --branch` and recent diffs.
- Preserve all existing user modifications.
- Inspect `docs/PLAN.md` and recent entries in `docs/HISTORY.md` (and feature-level `lib/features/<feature_name>/docs/` if working on a specific feature).
- Verify files, APIs, commands, and packages before relying on them.

${AgentTemplates.sharedTaskPlanningSection(3)}

${AgentTemplates.sharedUiDesignSection(4)}

${AgentTemplates.sharedCleanArchSection(5, state)}

${AgentTemplates.sharedCodingSecuritySection(6)}

${AgentTemplates.sharedVerificationSection(7)}

${AgentTemplates.sharedWorkTrackingSection(8, 'gemini')}

${AgentTemplates.sharedSwitchingSection(9, 'Claude, Codex, or Gemini')}

${AgentTemplates.sharedCompletionReportSection(10)}
''';

  static String geminiSettings(StateManagement state) => r'''
{
  "model": {
    "name": "gemini-2.5-flash"
  },
  "context_files": [
    ".gemini/GEMINI.md",
    ".ai/settings.yaml",
    ".ai/project-context.md",
    ".ai/architecture-rules.md",
    ".ai/coding-rules.md",
    ".ai/security-rules.md"
  ]
}
''';
}
