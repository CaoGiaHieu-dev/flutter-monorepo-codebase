# Documentation

🌍 *Language:* **English** | [Tiếng Việt](../vi/README.md)

Everything you need to work in this Flutter monorepo, organised by **what you are trying to do**. A code sample taken from a file names that file, so you can open the original.

---

## Where do I start?

| If you… | Go to |
|---|---|
| 🚀 **Just cloned the repo** and want it running | [`getting-started/`](getting-started/01_setup.md) |
| 🧭 **Want to understand the system** — layers, boundaries, why | [`architecture/`](architecture/01_overview.md) |
| 🔨 **Want to build something** — a screen, an API, a table | [`guides/`](guides/01_new_feature.md) |
| 📖 **Need a quick answer** — naming, a rule, a command | [`reference/`](reference/01_rules.md) |
| 🚢 **Need to build, sign or ship** | [`operations/`](operations/01_cicd.md) |

New to the project? Read in this order: **`getting-started/01` → `04` (the tutorial: your first module, end to end) → `02` → `architecture/01` → the guide for whatever you are building.**

---

## 🚀 Getting started

Zero to a running app, and the daily rhythm afterwards.

| Page | Answers |
|---|---|
| [`01_setup.md`](getting-started/01_setup.md) | What do I need installed, what exact commands take me from `git clone` to a running app, and what do I rename to make it mine? |
| [`02_project_tour.md`](getting-started/02_project_tour.md) | What is every folder for, which package owns what, and where do I change a given thing? |
| [`03_daily_workflow.md`](getting-started/03_daily_workflow.md) | Which command do I run, and when? What breaks if I skip it? |
| [`04_first_feature_tutorial.md`](getting-started/04_first_feature_tutorial.md) | How do I build, test and remove a small module end to end — in 30 minutes, every command verified? |

---

## 🧭 Architecture

How the system is laid out and why. Read these to place a new file, or to check whether an `import` is allowed.

| Page | Answers |
|---|---|
| [`01_overview.md`](architecture/01_overview.md) | How is the repository laid out — apps, modules, platform — and which may import which? |
| [`02_core.md`](architecture/02_core.md) | What is in each of the five platform packages, and which one do I need? |
| [`03_domain.md`](architecture/03_domain.md) | What goes in a module's `lib/src/domain/`, why it is pure Dart, and what `Result<T>` gives you? |
| [`04_data.md`](architecture/04_data.md) | How does a module's `lib/src/data/` implement the domain's repositories, and what must a data source never do? |
| [`05_features.md`](architecture/05_features.md) | How is a module's `lib/src/feature/` organised, how does it plug into the shell, and how does it use another module? |
| [`06_app_shell.md`](architecture/06_app_shell.md) | How does an app boot, how are its packages composed, and what does the shell do when a module is missing? |

---

## 🔨 Guides

Step by step, with working code. Each guide goes **Goal → Prerequisites → steps → Verify → Troubleshooting → Related**. The *why* lives in `architecture/`.

| Page | Answers |
|---|---|
| [`01_new_feature.md`](guides/01_new_feature.md) | How do I add a new module with its screens, end to end — and remove one? |
| [`02_new_domain_data.md`](guides/02_new_domain_data.md) | How do I add a new business capability — entities, use cases, repository, data sources? |
| [`03_state_management.md`](guides/03_state_management.md) | Which state-management branch should I use for a screen, and how do I write a controller in it? |
| [`04_routing.md`](guides/04_routing.md) | How do I add a screen or a tab, and how do I navigate to one owned by another module? |
| [`05_di.md`](guides/05_di.md) | Which annotation do I use, how does an app compose my module, and why does the app throw "not registered" at startup? |
| [`06_storage.md`](guides/06_storage.md) | How do I persist a value so it survives restarts — without letting another package read or overwrite it? |
| [`07_database.md`](guides/07_database.md) | How do I store relational data so that deleting my package deletes its database with it? |
| [`08_networking.md`](guides/08_networking.md) | How do I call a new endpoint, opt a request out of auth or retry, plug in token refresh and turn on certificate pinning? |
| [`09_localization_theming.md`](guides/09_localization_theming.md) | How does a module ship its own translations, and how do colours, fonts and dimensions stay consistent? |
| [`10_cross_feature.md`](guides/10_cross_feature.md) | Module A needs something from module B — how, without reaching into its internals? |
| [`11_design_system.md`](guides/11_design_system.md) | Where is every colour, font, spacing step and radius defined — which file do I edit to rebrand the app, and how does the UI scale and adapt on tablets, foldables and split screen? |
| [`12_module_isolation.md`](guides/12_module_isolation.md) | How does a module keep its internals private, and what does it expose through `lib/<id>.dart`? |
| [`13_app_composition.md`](guides/13_app_composition.md) | What does an app declare in its profile and hooks, how does it compose modules, and how do I create a third app? |

---

## 📖 Reference

Short, dense, built for Ctrl+F.

| Page | Answers |
|---|---|
| [`01_rules.md`](reference/01_rules.md) | The rule registry — every rule once, as `RULE-NN`, with why, what enforces it and how to verify. |
| [`02_naming.md`](reference/02_naming.md) | What do I call this file, this class, this folder? |
| [`03_tooling.md`](reference/03_tooling.md) | Which script do I run, with what arguments, and when? |
| [`04_review_checklist.md`](reference/04_review_checklist.md) | What must hold before this PR merges? |

---

## 🚢 Operations

Building, signing and shipping.

| Page | Answers |
|---|---|
| [`01_cicd.md`](operations/01_cicd.md) | What pipelines exist, what do they check, and what secrets do they need? |
| [`02_fastlane_release.md`](operations/02_fastlane_release.md) | Which Fastlane lanes exist, how is the app signed, and what is the full release procedure? |

---

## I want to… → read this

| Task | Start here | Then |
|---|---|---|
| Add a new screen | [`guides/01_new_feature.md`](guides/01_new_feature.md) | [`guides/04_routing.md`](guides/04_routing.md) |
| Call a new API endpoint | [`guides/02_new_domain_data.md`](guides/02_new_domain_data.md) | [`guides/08_networking.md`](guides/08_networking.md) |
| Add a database table | [`guides/07_database.md`](guides/07_database.md) | [`architecture/04_data.md`](architecture/04_data.md) |
| Store a token or a flag | [`guides/06_storage.md`](guides/06_storage.md) | [`guides/05_di.md`](guides/05_di.md) |
| Add a translated string | [`guides/09_localization_theming.md`](guides/09_localization_theming.md) | — |
| Add a locale | [`guides/09_localization_theming.md`](guides/09_localization_theming.md) § 2 | — |
| Configure an app — platforms, flavors, pins, languages, hooks — or create a third one | [`guides/13_app_composition.md`](guides/13_app_composition.md) | [`architecture/06_app_shell.md`](architecture/06_app_shell.md) |
| Change theme, colours or spacing | [`guides/11_design_system.md`](guides/11_design_system.md) | [`architecture/02_core.md`](architecture/02_core.md) |
| Lay out a screen for tablets, foldables or split screen | [`guides/11_design_system.md`](guides/11_design_system.md) § 7 | [`architecture/02_core.md`](architecture/02_core.md) |
| Share state between two modules | [`guides/10_cross_feature.md`](guides/10_cross_feature.md) | [`guides/05_di.md`](guides/05_di.md) |
| Remove a module | [`guides/01_new_feature.md`](guides/01_new_feature.md) | [`reference/03_tooling.md`](reference/03_tooling.md) |
| Choose Provider or BLoC | [`guides/03_state_management.md`](guides/03_state_management.md) | — |
| Fix "not registered" at startup | [`guides/05_di.md`](guides/05_di.md) | [`architecture/06_app_shell.md`](architecture/06_app_shell.md) |
| Fix a red CI run | [`operations/01_cicd.md`](operations/01_cicd.md) | [`reference/03_tooling.md`](reference/03_tooling.md) |
| Ship a release build | [`operations/02_fastlane_release.md`](operations/02_fastlane_release.md) | [`operations/01_cicd.md`](operations/01_cicd.md) |
| Review someone's PR | [`reference/04_review_checklist.md`](reference/04_review_checklist.md) | [`reference/01_rules.md`](reference/01_rules.md) |
| Know if an `import` is legal | [`reference/01_rules.md`](reference/01_rules.md) | [`architecture/01_overview.md`](architecture/01_overview.md) |

---

## Documentation contract

The full contract is in [`CONTRIBUTING.md` § 5](../../CONTRIBUTING.md#5-documentation-contract). In short:

1. **Source of truth, most authoritative first:** the code → the rule registry ([`reference/01_rules.md`](reference/01_rules.md)) → `docs/en/**` → `CLAUDE.md` / `.agents/AGENTS.md` / skills → `README.md` → `docs/vi/**`. When two disagree, fix the lower one.
2. **A rule is stated once**, in the registry. Everywhere else cites its `RULE-NN` and links there; `docs_check` fails on an id the registry does not define.
3. **`docs/vi` mirrors `docs/en`** — same files, headings, code blocks and table rows, in the same PR. After syncing a translation, stamp it: `dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md`.
4. **Never document an intention.** Code samples are copied from real files; commands run against the tree in that commit; limitations are stated plainly.

History that is no longer current guidance lives in [`../history/`](../history/restructure-log.md), English only.

---

## Conventions in these pages

- **Every link is relative.** They work on GitHub, in an IDE preview, and on a local docs server alike.
- **A code block that comes from a file names it** in a leading comment — open the file to see the current version.
- Callouts carry weight: `> [!NOTE]` is context, `> [!WARNING]` is something that will bite you, `> [!CAUTION]` is something that can lose data or ship a broken build.

> [!NOTE]
> The seven modules shipped here (auth, cache, home, settings, onboarding, splash, dashboard) are **sample code**: patterns to copy or delete, not production logic. AI agents start from [`../../CLAUDE.md`](../../CLAUDE.md) or [`../../.agents/AGENTS.md`](../../.agents/AGENTS.md), which cite the registry rather than restate it.
