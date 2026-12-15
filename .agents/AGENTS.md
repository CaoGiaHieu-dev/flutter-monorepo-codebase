# AGENTS.md

Entry point for AI coding agents (Codex, Gemini, Copilot, Cursor, …) working in this repository.
It is a pointer, not a copy: it holds no rule and no command list of its own.

## The repository

A Flutter **Pub Workspaces monorepo template** — Clean Architecture + SOLID + MVVM, Provider and
BLoC, GetIt/injectable DI, go_router. Three territories: `apps/<id>/` (composition roots: a typed
profile and hooks in `lib/app/`, a hand-written DI list in `lib/di/injection.dart`), `modules/<id>/`
(one package per bounded context, layers as folders under `lib/src/{api,domain,data,feature}`; the
shipped ones are sample code) and `platform/<group>` (five infrastructure packages: core, infra,
notifications, ui, shell). `tools/` holds the CI gates and generators.

## Where things are

| You need | Read |
|:--|:--|
| **The rules** — each once, with why, what enforces it and how to verify | [`docs/en/reference/01_rules.md`](../docs/en/reference/01_rules.md) (Vietnamese: [`docs/vi/reference/01_rules.md`](../docs/vi/reference/01_rules.md)) |
| The agent brief — the rules that get violated, layout, commands, workflows | [`CLAUDE.md`](../CLAUDE.md) |
| Architecture and how-to guides | [`docs/en/README.md`](../docs/en/README.md) |
| Every tool in `tools/`, its arguments and exit codes | [`docs/en/reference/03_tooling.md`](../docs/en/reference/03_tooling.md) |
| Configuring an app — platforms, flavors, pins, languages, hooks; a third app | [`docs/en/guides/13_app_composition.md`](../docs/en/guides/13_app_composition.md) |
| Task recipes (skills) | [`.claude/skills/`](../.claude/skills/) — each `SKILL.md` is plain Markdown any agent can follow |
| Documentation contract, commits, PR checks | [`CONTRIBUTING.md`](../CONTRIBUTING.md) |

## Before you finish

Run the gates `CLAUDE.md` lists under **Commands** for what you touched, the debug APK build after a
DI, dependency or type-location change (RULE-77), and the boot test of each platform a
platform-touching change touches (RULE-83). Docs change in the same PR as the code, in `docs/en`
and `docs/vi` (RULE-79).
