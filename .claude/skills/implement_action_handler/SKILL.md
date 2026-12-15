---
name: implement_action_handler
description: Use when module A must trigger a UI-bound action owned by module B without importing its internals — e.g. "call logout from settings", "add an action handler", "trigger another module's dialog, bottom sheet or provider method". Declares I*ActionHandler in the owner's lib/src/api/, exports it from lib/<id>.dart, implements it in the owner's feature handlers/ (a dialog or sheet is its own widget class), and resolves it with getItOrNull.
---

# Skill: Implement a cross-module action handler

Use this skill when module A must trigger a one-shot, UI-bound action that module B owns: "call logout from
settings", "open another module's bottom sheet", "trigger its provider method".

**Guide:** [`10_cross_feature.md`](../../../docs/en/guides/10_cross_feature.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-04, RULE-12, RULE-23, RULE-25, RULE-36,
RULE-78. Cite them; do not restate them.

## When to use

| Need | Prefer |
| :--- | :--- |
| Navigate to another module's screen | a **navigator** (`AuthNavigator`, `HomeNavigator`): [`implement_navigation_route`](../implement_navigation_route/SKILL.md) |
| Shared business logic without UI | a **domain use case** |
| Observe the session | `ISessionStatusStream` / `ISessionState` in `platform_core` |
| Inject a widget or scope | `IAppTreeWrapper` (`platform_core`) or a widget-builder interface in the owner's `lib/src/api/` |
| Trigger B's Provider method, dialog or sheet from A | **action handler** (`I*ActionHandler`) |

The sample: `settings` depends on `auth` and shows its logout row only when `getItOrNull<IAuthActionHandler>()` is
non-null (`modules/settings/lib/src/feature/pages/settings_page.dart`).

## Step 1: Declare the interface in the owner's `src/api/`

`modules/<owner>/lib/src/api/actions/i_<name>_action_handler.dart` (it imports Flutter at most, nothing from the
module's other layers, R3). Real code, `modules/auth/lib/src/api/actions/i_auth_action_handler.dart`:

```dart
import 'package:flutter/widgets.dart';

/// Auth actions another module may trigger (settings' logout row).
///
/// Resolve with `getItOrNull<IAuthActionHandler>()` and hide the action when
/// it is null: `auth` implements it and is removable (RULE-12).
abstract class IAuthActionHandler {
  /// Signs the user out; the app shell navigates to sign-in on its own.
  Future<void> logout(BuildContext context);
}
```

Export it from the module's public library, `modules/<owner>/lib/<owner>.dart`:
`export 'src/api/actions/i_auth_action_handler.dart';` ([`create_api_package`](../create_api_package/SKILL.md)).

## Step 2: Implement it in the owner's feature

`modules/<owner>/lib/src/feature/handlers/<name>_action_handler_impl.dart`
(`modules/auth/lib/src/feature/handlers/auth_action_handler_impl.dart`):

```dart
@Injectable(as: IAuthActionHandler)
class AuthActionHandlerImpl implements IAuthActionHandler {
  @override
  Future<void> logout(BuildContext context) =>
      context.read<AuthProvider>().logout();
}
```

A handler that opens a dialog or a bottom sheet **names a widget class**, never an inline builder (RULE-36): the
class lives in its own `*_dialog.dart` / `*_bottom_sheet.dart` file in the owner's feature.

```dart
@Injectable(as: INoteActionHandler)
class NoteActionHandlerImpl implements INoteActionHandler {
  @override
  Future<void> newNote(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => const NewNoteBottomSheet(),
  );
}
```

Its strings come from the owner's ARB ([`localize_feature`](../localize_feature/SKILL.md)). Handler classes are
`*ActionHandlerImpl`; the `I` prefix belongs to the interface only (RULE-78, R15).

## Step 3: Call it from the consuming module

The consumer lists the owner under `dependencies:` (`auth:` with `path: ../auth`), imports
`package:<owner>/<owner>.dart` from its `src/feature/` and never imports the owner's `src/`:

```dart
final authActions = getItOrNull<IAuthActionHandler>();
// …
if (authActions != null) ListTile(onTap: () => authActions.logout(context))
```

`getItOrNull`, never `getIt` (RULE-12, R8). When the owner is absent, hide the control or show a fallback instead of
letting the widget throw. Pass `BuildContext` straight from the widget (RULE-23).

## Step 4: Codegen

```bash
dart run build_runner build --workspace
```

Then restart the app: hot reload does not pick up new DI registrations.

## Naming

| Kind | File | Class |
| :--- | :--- | :--- |
| Interface | `i_<name>_action_handler.dart` | `I*ActionHandler` |
| Implementation | `<name>_action_handler_impl.dart` | `*ActionHandlerImpl` |

## Verify

```bash
dart run build_runner build --workspace
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R3 consumer imports only the public library, R8 getItOrNull, R15 I prefix
cd modules/<consumer> && flutter test                    # with and without a fake handler registered
cd apps/mobile && flutter test test/di_smoke_test.dart   # the handler factory builds from the real graph
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
