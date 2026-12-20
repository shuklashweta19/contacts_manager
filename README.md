# Contacts Manager

Offline-first Flutter Contacts Manager backed by a local SQLite database (`drift`) and a persistent sync outbox against the [DummyJSON Users API](https://dummyjson.com/users). The local database is the single source of truth; the UI only reads streams from the database and never talks directly to the network.

## Demo

Demo recording: <link to be added>

## Features

- Browse cached contacts immediately, including offline, with pull-to-refresh and infinite scroll pagination (`pageSize = 20`).
- Debounced (350 ms) local search by first name, last name, full name, or email — works fully offline.
- Create, view, edit, and delete contacts optimistically; mutations persist locally first and queue in a durable outbox.
- Per-row sync status badges (`pending` / `failed`), a pending count strip, and a failed-sync banner with manual **Retry**.
- Distinct UI states: initial loading, loaded, empty (normal and search), first-launch offline empty state, error with retry, and load-more footer with retry.
- Material 3 light theme with `go_router` routes (`/`, `/contact/new`, `/contact/:id`, `/contact/:id/edit`).

## Setup & Run

- **Flutter:** `3.47.0` (channel `stable`, revision `4cf2416426`)
- **Dart:** `3.13.0`
- **DevTools:** `2.60.0`
- **Verified runtime target:** Chrome (web)

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run -d chrome
```

To build a web bundle on this machine, pass `--no-tree-shake-icons`:

```bash
flutter build web --no-tree-shake-icons
```

### Web SQLite assets

`drift` on web loads `web/sqlite3.wasm` and `web/drift_worker.js` at runtime (configured via `DriftWebOptions` in `app_database.dart`). Both files are committed under `web/` and must match the locked versions in `pubspec.lock`:

- `drift`: `2.30.1`
- `drift_flutter`: `0.2.8`
- `sqlite3`: `2.9.4`
- `sqlite3_flutter_libs`: `0.5.42`
- `path_provider_foundation`: `2.4.2` (overridden)

If you upgrade `drift` or `sqlite3`, replace `web/sqlite3.wasm` and `web/drift_worker.js` with matching builds from the `drift` / `sqlite3` releases.

## Architecture

The project follows a layered structure (`presentation -> domain -> data`) under `lib/features/contacts/` plus shared infrastructure in `lib/core/`:

```mermaid
flowchart TD
  subgraph Presentation["presentation/"]
    Pages["Pages\nContactsListPage\nContactDetailPage\nContactFormPage"]
    Widgets["Widgets\nContactAvatar, SyncStatusBadge\nState views, Validators"]
    Providers["Riverpod Providers\nContactsListController\ncontactsStreamProvider\ncontactByIdProvider\ncontactsActionsProvider"]
    Pages --> Widgets
    Pages --> Providers
  end

  subgraph Domain["domain/"]
    RepoIf["ContactsRepository\n(abstract interface)"]
    Entity["Contact & SyncStatus"]
  end

  subgraph Data["data/"]
    DI["contacts_data_providers.dart"]
    RepoImpl["ContactsRepositoryImpl"]
    Sync["SyncEngine"]
    ContactsDao["ContactsDao"]
    OutboxDao["SyncOutboxDao"]
    DB["AppDatabase (drift / SQLite)"]
    Remote["ContactsRemoteDataSourceImpl (dio)"]
    Conn["ConnectivityPlusService\n(core/network/)"]

    DI --> RepoImpl
    DI --> Sync
    RepoImpl --> ContactsDao
    RepoImpl --> OutboxDao
    RepoImpl --> Remote
    RepoImpl --> Conn
    Sync --> ContactsDao
    Sync --> OutboxDao
    Sync --> Remote
    Sync --> Conn
    ContactsDao --> DB
    OutboxDao --> DB
  end

  Providers --> RepoIf
  Providers -.-> DI
  RepoImpl -.implements.-> RepoIf
  RepoIf --> Entity
```

- **`core/`**: Typed sealed `Failure` / `Result` types (`errors/failures.dart`), `ConnectivityService` abstraction (`network/connectivity_service.dart`), `Debouncer` (`utils/debouncer.dart`), `GoRouter` config (`router/app_router.dart`), and Material 3 light theme (`theme/app_theme.dart`).
- **`domain/`**: Immutable `Contact` entity (`equatable`), `SyncStatus` enum (`synced`, `pending`, `failed`), and the `ContactsRepository` interface. The `domain/usecases/` directory currently holds only `.gitkeep`; the presentation layer calls `ContactsRepository` directly to avoid pass-through boilerplate.
- **`data/`**: `AppDatabase` with `Contacts` and `SyncOutbox` tables and their DAOs, `ContactDto` / `ContactsPageDto`, `ContactsRemoteDataSourceImpl` (`dio` with 10s connect/receive timeouts), `ContactsRepositoryImpl` (transactions + outbox coalescing), `SyncEngine`, and `contacts_data_providers.dart` (Riverpod DI wiring).
- **`presentation/`**: Pages, reusable widgets, validators, and Riverpod `Notifier` / `StreamProvider` bindings. Widgets never import or call `dio` or `drift` classes directly.

## State Management & Database

- **Riverpod (`flutter_riverpod`, no codegen):** Keeps dependency injection and reactive DB streams simple and testable—widgets watch typed `Notifier`/`StreamProvider` state and tests override `contactsRepositoryProvider` or `contactsActionsProvider` with zero global singletons.
- **drift (with `drift_flutter` / `sqlite3_flutter_libs`):** Gives compile-time checked SQLite queries, transactional writes, and reactive `watch()` streams that update the UI automatically after any local mutation or sync, while also running in memory (`NativeDatabase.memory()`) for unit tests and on web via `sqlite3.wasm`.

## Offline-First & Sync Queue

Every create, update, and delete runs inside a single SQLite transaction that updates the `Contacts` table and the `SyncOutbox` table together (`id`, `contactLocalId`, `opType`, `payload`, `attempts`, `nextRetryAt`, `lastError`, `createdAt`).

- **Per-row sync status:**
  - `synced`: matches the latest completed server sync (no badge shown on list rows).
  - `pending`: waiting to be sent or currently retrying (clock icon badge on list rows; pending strip at the top of the list).
  - `failed`: exhausted retries (error icon badge on list rows; error banner with a manual **Retry** button at the top of the list).
- **Triggers:** `SyncEngine` starts in `ContactsManagerApp` and flushes:
  1. On app start (`start()` calls `flush()` immediately).
  2. When connectivity transitions to online (`onConnectivityChanged`).
  3. On a periodic **15-second** poll (`pollInterval = Duration(seconds: 15)`).
  4. Immediately after each local mutation (`onMutation` callback).
- **Ordering & concurrency:** Due ops (`nextRetryAt` is null or `<= now`) are processed in ascending `createdAt` order. An `_isFlushing` flag prevents two concurrent `flush()` calls from sending the same op twice.
- **Retries & exponential backoff:** On retryable failures (`ServerFailure`, `TimeoutFailure`, `ParseFailure`), `attempts` increments and `nextRetryAt` is pushed forward using `2^attempts` seconds: **2s, 4s, 8s, 16s, 32s**, capped at **60s**.
- **Max attempts:** After **5** failed attempts, a non-delete op marks its contact `failed`. The op stays in `SyncOutbox`, and automatic flushes skip it (`op.attempts >= maxAttempts`) until the user taps **Retry**.
- **Offline / `NetworkFailure`:** If the device is offline before flushing, `flush()` returns early without touching the queue. If a `NetworkFailure` happens mid-flush, the loop stops immediately **without incrementing `attempts`**, leaving the op intact for when connectivity returns.
- **Manual Retry:** `retryFailed()` resets `attempts = 0`, `nextRetryAt = null`, and `lastError = null` for all failed ops, sets non-delete contacts back to `pending`, and immediately calls `flush()`.

## Conflict & Ordering Cases

| Case | What happens |
| --- | --- |
| **Create + Edit (before sync)** | Merged in place into the existing `create` op with the latest payload (original `createdAt` kept; `attempts`, `nextRetryAt`, and `lastError` reset). A single `POST /users/add` is sent. |
| **Create + Delete (before sync)** | Both the local contact row and the pending `create` op are deleted inside the transaction. Nothing is sent to the server. |
| **Edit + Edit** | Merged in place into the existing `update` op with the latest payload (`attempts`, `nextRetryAt`, and `lastError` reset). |
| **Edit + Delete (synced contact)** | All existing ops for the contact are removed and replaced with a single `delete` op carrying `remoteId`. |
| **Duplicate Delete** | If a `delete` op already exists for the contact, the second delete is a no-op. |
| **Edit while a sync request is in flight** | Before deleting an op or marking a contact `synced` after the remote call succeeds, `SyncEngine` re-reads the outbox row and compares `current.payload` to `sentOp.payload`. If they differ (because a coalesced edit updated the row mid-flight), it leaves the op queued and the contact `pending` so the next flush sends the newer data. |

## Edge Cases Checklist

- **First launch offline:** Empty local DB plus `NetworkFailure` shows `ContactsOfflineEmptyView` with a **Retry** button — never an infinite spinner.
- **Refresh failure with cached data:** Keeps all cached rows on screen and displays a dismissible banner with **Retry**.
- **Pagination / load more:** Triggers when scrolling within 200 px of the bottom (disabled while searching), shows a footer spinner while fetching, and shows an inline **Retry** button on failure.
- **Server upsert protection:** `upsertRemoteBatch` skips local rows marked `pending` or `failed`, and preserves the existing local UUID when updating `synced` rows matched by `remoteId`.
- **Long names, small screens, text scale 2.0:** List tiles clamp title and subtitle lines with `maxLines: 1` and `TextOverflow.ellipsis`; empty/error/detail/form views scroll safely inside `SafeArea`; the load-more error footer uses `Wrap`.
- **Search debounce & stale results:** Input is debounced by 350 ms via `Debouncer`. `contactsStreamProvider` is keyed by `debouncedQuery`, so Riverpod cancels the previous stream subscription whenever the query changes and stale emissions cannot overwrite newer ones.
- **Form validation:** First name required; email validated with a regex; phone allows digits, `+`, `-`, spaces, and parentheses with 7–15 digits. Inline errors appear after the first submit attempt and then update on user interaction.
- **Double-submit prevention:** `_submit()` guards synchronously with `_isSubmitting` before any `await`, disables all fields and the **Save** button, and shows a small progress indicator while saving.
- **Delete confirmation & missing contact:** Deleting prompts an `AlertDialog` and removes the row optimistically. Navigating to a missing or deleted contact ID renders a "Contact not found" view with a back button.
- **Avatars:** Missing, loading, or failing avatar URLs fall back to an initials circle using `runes.first` so surrogate-pair characters are not split.
- **Malformed payloads:** `ContactDto.fromJson` parses missing/null/unexpected field types defensively; non-map API responses return `ParseFailure`. Corrupted outbox JSON is caught and handled as a retryable `ParseFailure`.
- **Hard delete vs. `isDeleted` flag:** The brief mentioned an optional soft-delete flag; this implementation deletes the local row immediately and queues a `delete` op holding only `remoteId`, which keeps list/search queries simple.

## Testing

```bash
flutter test --no-pub
```

To regenerate coverage:

```bash
flutter test --no-pub --coverage
```

Last run: **28 / 28 tests passed**, `flutter analyze --no-pub`: **0 issues**.

Line coverage from `coverage/lcov.info` (excluding generated `*.g.dart` files):

| Scope | Lines hit / total | Coverage |
| --- | --- | --- |
| `lib/features/contacts/data` | 336 / 522 | 64.4% |
| `lib/features/contacts/domain` | 18 / 29 | 62.1% |
| **Combined `data + domain`** | **354 / 551** | **64.2%** |
| `contacts_dao.dart` | 50 / 50 | 100.0% |
| `contacts_repository_impl.dart` | 127 / 135 | 94.1% |
| `sync_engine.dart` | 93 / 114 | 81.6% |
| `sync_outbox_dao.dart` | 36 / 46 | 78.3% |
| `contact_validators.dart` | 15 / 15 | 100.0% |
| `contact_dto.dart` | 26 / 55 | 47.3% |
| `contacts_remote_datasource.dart` | 0 / 67 | 0.0% |

Notes:
- Repository and sync engine tests use an in-memory SQLite database (`NativeDatabase.memory()`) and mock `ContactsRemoteDataSource` with `mocktail`, so `contacts_remote_datasource.dart` is not covered by unit tests.
- Widget tests cover the list page (empty state, error-with-retry, long name at 320 dp width with `textScaler: 2.0`) and the contact form (empty validation errors, invalid email/phone errors, single `createContact` call on rapid double-tap).
- No live-network integration tests are included.

## Completed / Skipped / Known Issues

### Completed
- Offline-first local caching with drift/SQLite (list, detail, search, pagination, create, edit, delete).
- Transactional outbox queue, coalescing rules, mid-flight edit guard, exponential backoff, max-attempt failure state, and manual retry.
- Material 3 UI with `go_router`, sync status badges/banners, form validation, and double-submit guard.
- Unit and widget test suite (28 tests) with `mocktail` and in-memory SQLite.

### Not done (explicitly skipped)
- Theme persistence
- CI
- Golden tests
- Sorting
- Illustrations
- Cursor pagination

### Known issues / limitations
- Verified on **Chrome (web)** and in automated tests only. No Android, iOS, or Windows build was run because the Android SDK and Visual Studio were unavailable on this machine.
- `drift`, `sqlite3`, `drift_flutter`, `sqlite3_flutter_libs`, and `path_provider_foundation` versions are pinned to avoid native-asset build hooks blocked by Windows Application Control.
- `flutter build web` requires `--no-tree-shake-icons` on this machine.
- `presentation/providers/contacts_providers.dart` imports `data/contacts_data_providers.dart` for Riverpod DI wiring; widgets and pages never import data-layer classes directly.
- Deleting synced contacts locally can shift the `skip` offset computed by `countWithRemoteId()` on subsequent `loadNextPage()` calls; idempotent upserts absorb any overlapping rows, though a gap is theoretically possible if rows were deleted right at a page boundary.

## Assumptions

- DummyJSON simulates `POST /users/add`, `PUT /users/{id}`, and `DELETE /users/{id}` without persisting changes server-side, so HTTP `404` on update or delete is treated as a successful sync instead of retrying forever.
- `remoteId` is intentionally **not** marked `UNIQUE` in SQLite because DummyJSON returns repeated simulated IDs on `POST /users/add`.
- A client-generated UUID (`id`) is the primary key for every contact.
- `Contacts` does not store a soft-delete column; local deletes remove the row immediately and store `remoteId` inside the outbox `delete` payload.
