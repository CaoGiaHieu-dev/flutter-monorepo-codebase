# Architecture overview

This page answers **"how is the repository laid out, and which package may import which?"** Read it once, then use it to place a new file and to check an `import`.

How to *do* a task: the [guides](../guides/01_new_feature.md). Every rule, with what enforces it: the [rule registry](../reference/01_rules.md).

---

## 1. The dependency rule

The project follows Clean Architecture: dependencies point inward, toward business logic. Business logic never knows about Flutter, Dio, Drift or SharedPreferences.

```mermaid
graph TD
    App["<b>Apps</b><br/><code>apps/mobile</code> · <code>apps/admin</code><br/><i>composition roots</i>"]
    subgraph Module["<b>A module</b> — <code>modules/&lt;id&gt;</code>, one package"]
        Feature["<b>feature</b><br/><i>pages, controllers, routes</i>"]
        Domain["<b>domain</b><br/><i>pure Dart</i>"]
        Data["<b>data</b><br/><i>models, data sources, repositories</i>"]
    end
    Platform["<b>Platform</b><br/><code>platform/*</code><br/><i>infrastructure</i>"]

    App --> Module
    App --> Platform
    Feature --> Domain
    Data --> Domain
    Feature --> Platform
    Data --> Platform

    style Domain fill:#2d6a4f,color:#fff
    style Platform fill:#1d3557,color:#fff
```

Read an arrow as "may import". Nothing points out of the domain, and nothing in `platform/` points at a module (RULE-01).

---

## 2. The packages

The workspace has 12 packages: 2 apps, 7 modules and 5 platform packages.

| Kind | Path | Owns | May import | Must not import |
|:--|:--|:--|:--|:--|
| **App** | `apps/<id>/` | `lib/app/app_profile.dart` (what the app is), `lib/app/app_hooks.dart`, `lib/di/injection.dart` (what it composes), `lib/main.dart` | platform packages; a module only from `lib/di/injection.dart` (RULE-05) | — |
| **Module** | `modules/<id>/` | one product area: its domain, data and feature, plus a public API in `lib/<id>.dart` | platform packages; another module only through its `lib/<id>.dart` (RULE-04) | another module's `src/` |
| **Platform** | `platform/<group>/` | infrastructure shared by every app: Result, DI helpers, network, storage, database, UI kit, boot and router | other platform packages, in the direction shown below (RULE-02) | any module (RULE-01) |

Each layer has its own page: [platform](02_core.md) · [domain](03_domain.md) · [data](04_data.md) · [feature](05_features.md) · [app shell](06_app_shell.md).

### Inside a module: three layers and a public API

A module is **one** package. Its layers are folders under `lib/src/`:

| Folder | Holds | May import |
|:--|:--|:--|
| `lib/src/domain/` | entities, repository interfaces, use cases, params | its own domain files and `package:platform_core/domain.dart` only (RULE-03) |
| `lib/src/data/` | models, `data_sources/{remote,local}`, repository implementations | its own domain, platform packages — never its own feature |
| `lib/src/feature/` | pages, `provider/` or `bloc/`, `routing/`, `utils/`, translations | its own domain and API, platform packages, another module's `lib/<id>.dart` — never its own data |
| `lib/src/api/` | contracts other modules use: navigators, action handlers | none of its own `domain`, `data` or `feature` |
| `lib/<id>.dart` | the public API: exports `src/api/**` only | — |

The feature never imports data: both meet at the domain's repository interface, and DI binds the implementation (`Feature → Domain ← Data`). `arch_check` R3 enforces this (RULE-04).

### Inside `platform/`: five groups, one direction

| Package | Path | Depends on |
|:--|:--|:--|
| `platform_core` | `platform/core` | nothing in the workspace |
| `platform_infra` | `platform/infra` | core |
| `platform_notifications` | `platform/notifications` | core, infra |
| `platform_ui` | `platform/ui` | core, infra |
| `platform_shell` | `platform/shell` | all four |

`arch_check` R11 enforces this direction (RULE-02). What each package contains: [02_core.md](02_core.md).

---

## 3. Why a Pub Workspace

The root `pubspec.yaml` lists every package under `workspace:`. One `flutter pub get` resolves them all against one lockfile, so every package uses the same version of every dependency. Versions live in one place, `pubspec_dependencies.yaml`, and `dart tools/dependency_sync.dart` writes them into each `pubspec.yaml` (RULE-74).

A package still declares what it imports (`arch_check` R5). That keeps boundaries visible: a module that does not list `platform_infra` cannot reach the network.

---

## 4. What enforces the boundaries

Review alone does not hold the layering. The gates do:

| Boundary | Rule | Gate |
|:--|:--|:--|
| Platform never reaches a module | RULE-01 | `arch_check` R1 |
| Platform group direction | RULE-02 | `arch_check` R11 |
| Domain is pure Dart | RULE-03 | `arch_check` R2 |
| Feature ↛ data; another module only through `lib/<id>.dart` | RULE-04 | `arch_check` R3 |
| Only `lib/di/injection.dart` imports a module | RULE-05 | `arch_check` R10 |
| A contract only a module implements is resolved with `getItOrNull` | RULE-12 | `arch_check` R8 |
| The DI order boots | RULE-13 | `apps/<id>/test/di_smoke_test.dart` |

Run them all with the commands in [`../reference/03_tooling.md`](../reference/03_tooling.md).

---

## 5. Where to go next

- What the platform packages offer: [02_core.md](02_core.md)
- How an app boots and composes modules: [06_app_shell.md](06_app_shell.md)
- Build your first module: [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md)
