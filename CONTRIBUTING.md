# Contributing

Thanks for helping improve this template. This page is the short version of what a pull request
needs. Every rule is stated once, with a stable `RULE-NN` id, in the registry at
[`docs/en/reference/01_rules.md`](docs/en/reference/01_rules.md); the review checklist is
[`docs/en/reference/04_review_checklist.md`](docs/en/reference/04_review_checklist.md).

By taking part you agree to the [Code of Conduct](CODE_OF_CONDUCT.md). Security problems go
through [SECURITY.md](SECURITY.md), never a public issue.

## 1. Set up

Follow [`docs/en/getting-started/01_setup.md`](docs/en/getting-started/01_setup.md) (Vietnamese:
[`docs/vi/getting-started/01_setup.md`](docs/vi/getting-started/01_setup.md)). In short:

```bash
dart tools/workspace_setup/configure.dart --stub-firebase   # pub get → gen-l10n → build_runner → barrels → runners
```

`--stub-firebase` writes compile-only stand-ins for the gitignored Firebase files (setup guide § 3
has the real ones). FVM is optional: write commands bare and add `fvm ` yourself if you use it.

## 2. Branches and commits

- Branch from `main`; name the branch `<type>/<short-topic>` (e.g. `fix/refresh-deadlock`).
- Commits follow [Conventional Commits](https://www.conventionalcommits.org/):
  `<type>(<scope>): <summary>` — lowercase, no trailing period.
  - Types: `feat`, `fix`, `refactor`, `docs`, `test`, `chore`, `build`, `ci`, `style`.
  - Scope is the package or area touched: `platform_core`, `auth`, `tools`, `composer`,
    `module_generator`, `ci`, … Omit it for cross-cutting changes.
  - The body says **why**.
- Keep a PR to one concern. Fill in the [PR template](.github/pull_request_template.md).

## 3. Checks to run before opening a PR

These mirror [`.github/workflows/pr_quality_check.yml`](.github/workflows/pr_quality_check.yml),
in its order, from the repository root:

```bash
dart tools/arch_check/check.dart                     # Gate 1 — layering and hygiene rules
(cd tools && dart test)                              # Gate 1 — the gate tools' own tests
dart tools/workspace_setup/configure.dart --stub-firebase   # codegen (skip if you just ran it)
git status --short -- '*.dart'                       # barrel drift (RULE-75) — must be empty
flutter analyze                                      # Gate 2
# Gate 3 — flutter test in every package that has a test/ directory, except ./tools
for p in $(find . -name pubspec.yaml -not -path './.git/*' -not -path '*/build/*' \
             -not -path '*/.dart_tool/*' | sort); do
  d=$(dirname "$p"); [ -d "$d/test" ] || continue
  [ "$d" = "./tools" ] && continue
  (cd "$d" && flutter test) || echo "FAILED: $d"
done
dart tools/dependency_sync.dart --check              # Gate 4
dart tools/docs_check/check.dart                     # Gate 5
dart tools/unused_checker/check_unused_packages.dart # declared but never imported (exit 2 = findings)

# The separate `build` job — the proof generated code compiles
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev
```

A clean `flutter analyze` does not mean the app builds: generated files are excluded from analysis
(RULE-77).

## 4. House rules that trip people up

Each is a registry row — read it there.

- **Composition is a short hand-written list** (RULE-16): an app's `pubspec.yaml` path
  dependencies and `lib/di/injection.dart`. `tools/module_generator/generate.dart` and
  `tools/sample_cleanup/remove_sample.dart` edit both for you; `composer new` creates a whole app.
- **Per-app values live in the app** (RULE-80, RULE-82): `lib/app/app_profile.dart` and
  `lib/app/app_hooks.dart` — never a constant in `platform/` or a new platform fork. Guide:
  [`13_app_composition.md`](docs/en/guides/13_app_composition.md).
- **Modules talk through their public API** (RULE-04, RULE-12): `package:<id>/<id>.dart`, which
  exports only `lib/src/api/`, resolved with `getItOrNull`.
- **Versions live in the catalog** (RULE-74). Lock files are generated and git-ignored.
- **Generated files** are never committed (RULE-76); platform barrels are, regenerated after codegen
  (RULE-75).
- **The analyzer is strict** (RULE-70) and `// ignore:` is not a fix (RULE-71).
- **DI changes are proven by the smoke test** (RULE-13, RULE-63) and the APK build (RULE-77).
- **Tools** print with `stdout.writeln` / `stderr.writeln` (RULE-65); no PowerShell (RULE-72).
- **Sample modules** (auth, home, settings, …) are reference code. Fix them when they teach the
  wrong pattern; do not grow them into product features.

## 5. Documentation contract

These rules keep the docs true (RULE-79):

1. **Docs ship in the same PR as the code.**
2. **Source of truth, most authoritative first:** the code → the rule registry
   (`docs/en/reference/01_rules.md`) → `docs/en/**` → `CLAUDE.md`, `.agents/AGENTS.md` and
   `.claude/skills/` → `README.md` → `docs/vi/**`. When two disagree, fix the lower one.
3. **State a rule once**, in the registry. Everywhere else cite `RULE-NN` and link there.
   `docs_check` fails on an id the registry does not define. Never renumber or reuse an id; retire
   it in place.
4. **Say what enforces a rule** — `arch_check Rn`, a test file, a CI gate, or `review`.
5. **`docs/vi/**` mirrors `docs/en/**`**: same filenames, headings, fenced code blocks and table rows,
   in the same PR (`README.md` / `README.vi.md` likewise). `docs_check` enforces the shape;
   intentional differences go in `tools/docs_check/parity_allowlist.txt` with a reason. After
   syncing a translation, commit the English change, then stamp it:
   `dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md`.
6. **Never document an intention.** Code samples are copied from real files; limitations are stated
   plainly; every path named exists.
7. **Keep it short.** Say how to do the thing and why; history belongs in `docs/history/`
   (English only, outside the parity check).

## 6. Reporting bugs and proposing features

Use the [issue forms](.github/ISSUE_TEMPLATE). Questions about how to do something are usually
answered in the [docs hub](docs/en/README.md).

## License

Contributions are accepted under the repository's [BSD 3-Clause License](LICENSE).
