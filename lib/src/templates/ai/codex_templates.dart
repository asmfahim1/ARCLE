import '../../state_management.dart';
import 'agent_templates.dart';

class CodexTemplates {
  /// Primary instruction generator for OpenAI Codex (.codex/CODEX.md).
  static String codexMd(String projectName, StateManagement state) =>
      '''
# CODEX.md — Mandatory ARCLE Development Workflow Rules

This file is the mandatory entry point for OpenAI Codex in **$projectName**.
Before starting any task-specific investigation or code modifications, you MUST read this file and the applicable shared rules in `.ai/`.

## 1. Mandatory Shared Rule Loading

Before any task-specific work:
1. Read `.ai/project-context.md` for architecture overview, layer boundaries, and directory layout.
2. Read `.ai/architecture-rules.md` for layer contracts, dependency flow, and state management rules.
3. Read `.ai/coding-rules.md` for code style, widget design, and design system standards.
4. Read `.ai/security-rules.md` for secrets, tokens, and input validation.

If any of these rule files are missing, run `arcle ai init` or `arcle configure-ai` to restore them, and report the missing files to the user before proceeding.

## 2. Project Discovery & Context

Before making any changes:
- Inspect `git status --short --branch` and recent diffs.
- Preserve all existing user modifications.
- Inspect `docs/PLAN.md` and recent entries in `docs/HISTORY.md` (and feature-level `lib/features/<feature_name>/docs/` if working on a specific feature).
- Identify the project's actual state management (${state.label}), routing, DI, and conventions before editing.
- Verify files, APIs, commands, and packages before relying on them.

${AgentTemplates.sharedTaskPlanningSection(3)}

${AgentTemplates.sharedUiDesignSection(4)}

${AgentTemplates.sharedCleanArchSection(5, state)}

${AgentTemplates.sharedCodingSecuritySection(6)}

${AgentTemplates.sharedVerificationSection(7)}

${AgentTemplates.sharedWorkTrackingSection(8, 'codex')}

${AgentTemplates.sharedSwitchingSection(9, 'Claude, Gemini, or Codex')}

${AgentTemplates.sharedCompletionReportSection(10)}
''';

  /// Legacy alias for backward compatibility.
  static String instructionsMd(String projectName, StateManagement state) =>
      codexMd(projectName, state);

  static String codexSettings(StateManagement state) => r'''
{
  "model": {
    "name": "gpt-5"
  },
  "context_files": [
    ".codex/CODEX.md",
    ".ai/settings.yaml",
    ".ai/project-context.md",
    ".ai/architecture-rules.md",
    ".ai/coding-rules.md",
    ".ai/security-rules.md"
  ]
}
''';
}
