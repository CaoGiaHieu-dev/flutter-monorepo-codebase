# Guide: Networking

## Goal

You call a new HTTP endpoint from a module. You declare the service with Retrofit, register it, and unwrap its responses into a `Result`. You also learn to opt a request out of auth, refresh or retry, to add a second client, to plug in token refresh, and to turn on certificate pinning.

## Prerequisites

- A module with a data layer — [`02_new_domain_data.md`](02_new_domain_data.md).
- What happens inside the client (interceptor order, refresh flow, when pinning is installed): [`../architecture/02_core.md`](../architecture/02_core.md).
- The endpoint's base URL in the flavor's env file (`BASE_URL` in `apps/mobile/env.dev`, …) — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).

---

## 1. Add the network dependencies

Declare them in the module's `pubspec.yaml`, as `modules/auth/pubspec.yaml` does. Write third-party entries without a version: versions live only in `pubspec_dependencies.yaml` (RULE-74), and `dart tools/dependency_sync.dart` fills them in.

```yaml
dependencies:
  platform_infra:
    path: ../../platform/infra
  dio:
  retrofit:
  injectable:

dev_dependencies:
  build_runner:
  injectable_generator:
  retrofit_generator:
```

`platform_infra` depends on `dio` but not on `retrofit`: the Retrofit annotations and generator belong to the module that declares the service. Add `json_annotation` / `json_serializable` when the models are generated too.

## 2. Put the endpoints in the owning module

```dart
// modules/auth/lib/src/data/utils/auth_constants.dart
class AuthApiConstants {
  AuthApiConstants._();

  static const String LOGIN = '/user/login';
  static const String REFRESH_TOKEN = '/user/refresh-token';
}
```

Endpoint constants live with the module that owns them, in `utils/` (RULE-09), never in a shared package.

## 3. Declare the Retrofit service

```dart
// modules/auth/lib/src/data/data_sources/remote/auth_remote_data_source.dart
@RestApi()
abstract class AuthRemoteDataSource {
  factory AuthRemoteDataSource(Dio dio, {String? baseUrl}) =
      _AuthRemoteDataSource;

  /// A public call: no bearer, and a 401 means wrong credentials, not an
  /// expired session, so it must not start a token refresh.
  @POST(AuthApiConstants.LOGIN)
  @Extra({
    NetworkConstants.EXTRA_NEED_AUTHENTICATION: false,
    NetworkConstants.EXTRA_CAN_REFRESH_TOKEN: false,
  })
  Future<BaseEntity<UserModel>> login(@Body() Map<String, dynamic> loginData);
}
```

The service returns the `BaseEntity<T>` envelope; the repository turns it into a `Result<T>` with `execute()` (RULE-42). Declare `part '<file>.g.dart';` in the file. `@Extra` sets the per-request flags of step 6.

## 4. Register the service through a `@module`

A Retrofit class is a factory constructor, not an `@injectable` class, so register it in a `@module` inside the module's `lib/src/data/di/`:

```dart
// modules/auth/lib/src/data/di/auth_data_di_module.dart
@module
abstract class AuthDataDiModule {
  @lazySingleton
  AuthRemoteDataSource authRemoteDataSource(Dio dio) =>
      AuthRemoteDataSource(dio);
}
```

The `Dio` it receives is the default client of `platform_infra` (`NetworkModule`, `platform/infra/lib/src/network/di/network_module.dart`), already carrying the whole interceptor chain. For a named client (step 7) annotate the parameter: `@Named('public_api') Dio dio`.

Without `@lazySingleton` the repository fails at boot with "is not registered". `flutter analyze` cannot see that; the app's DI smoke test does (RULE-63, [`05_di.md`](05_di.md)).

## 5. Generate the code

```bash
dart run build_runner build --workspace
```

`build_runner` writes Retrofit's `.g.dart` and the package's `module.module.dart`. A module's `lib/<id>.dart` is hand-written, so there is no barrel to regenerate.

## 6. Opt a single request out of auth, refresh or retry

Four flags live in `RequestOptions.extra` (`platform/infra/lib/src/network/utils/network_constants.dart`). Three default to `true` when absent; `EXTRA_IDEMPOTENT` defaults to `false`.

| Flag | Set it on | Effect |
|:--|:--|:--|
| `EXTRA_NEED_AUTHENTICATION: false` | a request that must not carry a token | no bearer is attached |
| `EXTRA_CAN_REFRESH_TOKEN: false` | login, refresh, any call whose `401` is not "session expired" | a `401` never starts a token refresh |
| `EXTRA_CAN_RETRY: false` | a call that must fail fast | no retry dialog on a timeout |
| `EXTRA_IDEMPOTENT: true` | a `POST` / `PATCH` the server deduplicates | may be replayed after a send or receive timeout |

A request that failed to connect is replayed for any method. One that timed out after it was sent may already have been processed, so a `POST` or `PATCH` is not replayed unless it is marked idempotent.

`AuthInterceptor` sends `Authorization: Bearer <token>` only to the API host: the host of `BASE_URL` or one of `NetworkProfile.authorizedHosts` ([`13_app_composition.md`](13_app_composition.md)). A request to a CDN or a presigned URL leaves without the token. A `language` header carries the upper-cased code of the language the app resolved (`EN`, `VI`), not `Accept-Language`.

## 7. Add a second client with its own rules

`platform_infra` registers one client, the default `Dio`. `ApiClient.createClient()` takes `baseUrl`, extra `interceptors` (appended after the defaults), `useDefaultInterceptors` (`false` skips the whole default chain) and `options`. Timeouts, extra headers, the redirect policy and `authorizedHosts` of the default client come from the app's `NetworkProfile`. A header that would defeat the auth interceptors (`authorization`, `cookie`, `content-type`, …) makes `ApiClient` throw when built, which the smoke test catches.

Register a second client under a name so it does not replace the default:

```dart
@module
abstract class CatalogDataDiModule {
  @Named('public_api')
  @lazySingleton
  Dio publicDio(ApiClient apiClient) => apiClient.createClient(
    useDefaultInterceptors: false,
    interceptors: [LoggingInterceptor(tag: 'PublicAPI')],
  );
}
```

Unnamed `Dio` parameters still get the default client. A name can be registered once per container: if two modules need the same client, move it into `network_module.dart`.

## 8. Unwrap the response envelopes

`BaseEntity<T>` (`platform/core/lib/src/domain/entities/base_entity.dart`) wraps a standard server response: `statusCode` (default 200), `data`, `message`. `isSuccess` is any 2xx. `PaginatedEntity<T>` carries a page plus `MetaPaginate`; a paged endpoint returns `BaseEntity<PaginatedEntity<T>>`. `BaseRequest<T>` is the paging request (`page`, `pageSize`). The repository unwraps them with `execute()`; a 200 whose envelope reports an error becomes a failure coded `ErrorCodes.RESPONSE_REJECTED` — [`02_new_domain_data.md`](02_new_domain_data.md).

### Show a failure to the user

`AppFailure.message` is an English diagnostic for logs; it never reaches the screen (RULE-34). Every failure carries a stable `code` (an `ErrorCodes` value, or the HTTP status). The UI maps the code to a translated sentence:

```dart
// modules/home/lib/src/feature/pages/home_page.dart
error: (failure) => Text(context.l10n.failureMessage(failure.code)),
```

| What happened | `failureMessage` reads |
|:--|:--|
| timeout | `connectionTimedOut` |
| no connection | `noInternetConnection` |
| certificate rejected, other transport failure, a cancelled request | `networkError` |
| `5xx` | `serverUnavailable` |
| anything else (`401`, `403`, `4xx`, a rejected 200, an unparsable body) | `somethingWentWrong` |

`DioFailureClassifier` (`platform/infra/lib/src/network/error/dio_failure_classifier.dart`) turns a `DioException` into an `AppFailure` (RULE-43); the codes are in `ErrorCodes` (`platform/core/lib/src/kernel/utils/error_codes.dart`): never compare against a literal. A feature that can say something more specific (wrong password) classifies the failure itself and uses its own ARB key.

### The sample sign-in contract

The sample `auth` module signs in against a REST backend this repository does not ship. `AuthRemoteDataSource` calls `POST /user/login` with `{"email", "password"}` and `POST /user/refresh-token` with the stored bearer token. Both expect:

```json
{
  "statusCode": 200,
  "message": "ok",
  "data": { "id": "u_123", "email": "ada@example.com", "name": "Ada", "token": "<access token>" }
}
```

`data.id` is required; `data.token` is required on sign-in (without it the sign-in is rejected and nothing is stored) and optional on renewal. Set `BASE_URL` in `apps/mobile/env.dev` to any server that answers like this; `env.dev` is committed, so never put a credential there. The Android emulator reaches the host at `10.0.2.2`, and plain `http://` is blocked on Android unless you allow it. To sign in against another API, keep `IAuthRepository`, `LoginParams` and `UserEntity` and change what sits behind them (`AuthApiConstants`, `UserModel`, or the data source). `modules/auth/test/data/auth_data_test.dart` tests the repository and gateway against fakes, so no server is needed.

## 9. Plug in token refresh

You do not wire the refresh interceptor yourself. `NetworkConfigImpl` installs it as soon as some module registers an `ISessionGateway` (`platform/core/lib/src/contracts/session/i_session_gateway.dart`; the sample is `AuthSessionGatewayImpl`). With none registered, a `401` reaches the caller unchanged.

To use your own backend, implement `ISessionGateway` (`readToken()`, `refreshToken()`, `clearSession()`) and register it `@LazySingleton(as: ISessionGateway)`. `refreshToken()` must answer in one of three ways:

| `refreshToken()` | Meaning | What happens |
|:--|:--|:--|
| a token | renewed | the failed request and every one waiting on it is replayed |
| `null` | the server refused (401/403, any 4xx, or a 200 whose envelope reports an error) | `onRefreshFailed` once, all waiting requests rejected |
| throws | no answer (no network, a pin rejection, a 5xx, cancelled) | all rejected, the session is kept |

Then mark the login and refresh calls `EXTRA_CAN_REFRESH_TOKEN: false` (step 6), or a `401` there waits on the refresh that waits on it.

## 10. Turn on SSL pinning

> [!WARNING]
> Pinning is a per-flavor decision of the app, and the template ships it as "off". `apps/mobile` and `apps/admin` declare `SslPinning.disabled('TEMPLATE PLACEHOLDER …')` for staging and prod, logged as a `WARNING` on every start on a platform that can pin. Until you replace it with pins, those builds accept any certificate the device trusts (RULE-48).

Get the SPKI SHA-256 hash of each key:

```sh
openssl s_client -servername <host> -connect <host>:443 </dev/null \
  | openssl x509 -pubkey -noout \
  | openssl pkey -pubin -outform der \
  | openssl dgst -sha256 -binary \
  | openssl enc -base64
```

Pin at least two distinct keys, the leaf plus a backup, so a certificate rotation does not lock installed clients out. The decision lives in `apps/<id>/lib/app/app_profile.dart` (RULE-80); nothing in `platform/` is edited:

```dart
sslPinning: SslPinningPolicy({
  Flavor.dev: SslPinning.disabled('development flavor: self-signed local server'),
  Flavor.prod: SslPinning.pinned('<leaf spki sha256 base64>', '<backup spki sha256 base64>'),
}),
```

`SslPinning.pinned(leaf, backup, [more])` takes the pins as arguments; `SslPinning.disabled('<reason>')` needs a reason. A platform that can pin (every one but the web) with no decision for the flavor stops the boot with `P04`. A hash that is not the base64 of 32 bytes stops it with `InvalidPinException`. Not sure of a hash yet? Declare two well-formed placeholders on a non-production flavor and make one request: the `CertificatePinningException` lists the hash of every certificate the server presented, leaf first.

Behaviour to know:

- **The pins cover every host the main isolate reaches through `dart:io`**, not only your API: an image CDN, a font host or a third-party endpoint whose certificate matches none of the pins fails its handshake too. Check those hosts before declaring pins, or declare `disabled` with a reason. Another isolate, and an SDK with its own networking (the Firebase SDKs), is not pinned.
- A debug build of the `dev` flavor bypasses validation for local servers. A missing or unknown flavor is treated as `prod`.
- Every request and redirect hop is checked again: an `http://` URL to a pinned host is refused (`InsecureConnectionException`). `Authorization` and cookie headers are dropped on a redirect to another origin.
- On Windows, macOS and Linux `dart:io` exposes only the leaf certificate, so pin the leaf key and make the backup a second leaf key, not a CA key.
- The web cannot pin: the browser owns TLS, nothing is installed and one `INFO` line says so.
- A pinned host that cannot be reached is probed three more times (about 1.2 s) before the request fails as `NETWORK_UNKNOWN`.

When pinning is installed and which builds bypass it: [`../architecture/02_core.md`](../architecture/02_core.md).

---

## Verify

```bash
dart run build_runner build --workspace                   # Retrofit .g.dart + module.module.dart
flutter analyze                                           # No issues found!
cd platform/infra && flutter test                         # the interceptor tests
cd platform/core && flutter test test/common/ssl_pinning_enforcement_test.dart   # pinning client, pin matching
cd apps/mobile && flutter test test/di_smoke_test.dart    # your data source resolves
```

Test a repository against a fake data source, as `modules/auth/test/data/` does, never a live server. A debug build logs every request through `LoggingInterceptor` with credentials redacted; the pinning decision is logged under the tag `Security`.

Review checklist:

- [ ] Endpoint constants live in the owning module's `utils/`
- [ ] Retrofit service declared with its `part`, registered in a `@module`, `build_runner` run
- [ ] Login, refresh and any call whose `401` is not "session expired" set `EXTRA_CAN_REFRESH_TOKEN = false`
- [ ] A failure shown to the user goes through `failureMessage(failure.code)`, never `failure.message`
- [ ] `sslPinning` decided for staging and prod: at least two pins, or `disabled` with a reason
- [ ] Every host the app reaches over `dart:io` is covered by the pinned keys
- [ ] No credential is ever logged verbatim

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `… is not registered` for the data source at boot | The Retrofit class has no `@module` registration, or codegen is stale | Register it (step 4), then `build_runner` (step 5) |
| Every request fails at once with a connection error | `BASE_URL` is empty in the flavor's env file | Set `BASE_URL` in `apps/mobile/env.<flavor>` |
| The app hangs after a `401` on login or refresh | The call lacks `EXTRA_CAN_REFRESH_TOKEN: false` | Add the `@Extra` (steps 3 and 6) |
| A `401` reaches the UI although the backend supports refresh | No `ISessionGateway` is registered | Implement and register one (step 9) |
| The user is signed out after a network blip | `refreshToken()` returned `null` for a transient error | Throw for "no answer"; return `null` only for a refusal (step 9) |
| The UI shows "Something went wrong" for an error you expected to be specific | `failureMessage` maps only generic codes | Classify the failure in the feature and use its own ARB key (step 8) |
| Boot stops with `P04` | The flavor has no `sslPinning` decision | Add `SslPinning.pinned(...)` or `SslPinning.disabled('<reason>')` (step 10) |
| `CertificatePinningException: No valid SPKI pins found for host …` | None of the pinned keys is on the server's chain | Pin one of the listed hashes (leaf first) and a backup |
| The same on Windows, macOS or Linux while the pins work on Android | Desktop sees the leaf only and the pins are CA keys | Pin the leaf key and a backup leaf key |
| `InvalidPinException` at boot | A hash is not the base64 of 32 bytes | Fix it in `app_profile.dart` |
| `NETWORK_UNKNOWN` with "Refusing to open a non-HTTPS connection" | An `http://` URL on a pinned flavor, or a redirect to `http://` | Use `https://`, or declare the flavor `disabled` |
| Images, fonts or an SDK fail with a TLS error on a pinned flavor | The pins apply to every `dart:io` host of the main isolate | Pin keys that cover it, serve it from a pinned host, or declare `disabled` |
| A `POST` times out and no retry dialog appears | A timed-out `POST` / `PATCH` is not replayed | Set `EXTRA_IDEMPOTENT: true` if the server deduplicates it |
| A request to a CDN carries no `Authorization` | The token goes only to the `BASE_URL` host and `authorizedHosts` | Add the host to `NetworkProfile.authorizedHosts` if it is your API |
| Two modules register the same named client and boot throws | A name can be registered once per container | Move it into `network_module.dart` (step 7) |

## Related

- Rules: RULE-09, RULE-34, RULE-41, RULE-42, RULE-43, RULE-48, RULE-63, RULE-66, RULE-74, RULE-80 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — the client's internals
- [`02_new_domain_data.md`](02_new_domain_data.md) — repository and `Result<T>` mapping
- [`05_di.md`](05_di.md) — registration order and the eager-singleton trap
- [`06_storage.md`](06_storage.md) — where the token is persisted
