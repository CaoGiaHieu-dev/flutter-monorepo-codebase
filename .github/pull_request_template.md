## Summary

<!-- What does this change and why? Link the issue it closes: "Closes #123". -->

## Type of change

- [ ] `fix` — bug fix
- [ ] `feat` — new capability
- [ ] `refactor` — no behaviour change
- [ ] `docs` — documentation only
- [ ] `chore` / `build` / `ci` — tooling, dependencies, pipelines
- [ ] **Breaking** — projects built on the template must change code or layout (MAJOR bump)

## Checklist

Full list: [`docs/en/reference/04_review_checklist.md`](../docs/en/reference/04_review_checklist.md).
Tick what applies; delete lines that do not.

**Gates** — the commands are in [CONTRIBUTING.md § 3](../CONTRIBUTING.md#3-checks-to-run-before-opening-a-pr).

- [ ] The `pr_quality_check.yml` gates pass locally: `arch_check`, `flutter analyze`, tests in every package with a `test/`, `dependency_sync --check`, `docs_check`
- [ ] `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev` passes (analyze does not cover generated code)

**Architecture**

- [ ] Domain stays pure Dart — no Flutter, Dio, Retrofit; only `package:platform_core/domain.dart` from the workspace
- [ ] Feature never imports data (or the reverse); another module only through its `lib/<id>.dart`; no `platform/*` package depends on a module
- [ ] Feature controllers are `@injectable` (never singleton) and created at the route, not inside the page
- [ ] Routes and cross-module calls go through `platform_core` contracts and the owner's `lib/src/api/` — nothing hardcoded in `app_router.dart`
- [ ] The module is still removable: optional lookups use `getItOrNull` / `getAllOrEmpty`
- [ ] All sizing goes through `context.w/h/sp/r`; layouts pick by window size class, not by device
- [ ] All user-facing strings are translated (feature ARBs, `lowerCamelCase` keys)
- [ ] A new `StorageValue` / table is owned by its module and registered as a singleton

**Hygiene**

- [ ] Every imported package is declared in `dependencies`; versions changed only in `pubspec_dependencies.yaml`
- [ ] No hand edits to generated files or to a platform barrel's exports; barrels regenerated after codegen; a new module is wired into each app's `lib/di/injection.dart` and `pubspec.yaml`
- [ ] Docs updated in **both** `docs/en` and `docs/vi` (and `README.md` / `README.vi.md` if touched)

## Notes for reviewers

<!-- Anything non-obvious: trade-offs, follow-ups, screenshots for UI changes. -->
