# Taskly: How It's Built and Why

This guide explains the technologies in Taskly v2, how the code is organised, why it's written the way it is, and how it gets from your machine to users. Read it top to bottom once; after that, use it as a reference.

For *what* is planned next, see [ROADMAP.md](ROADMAP.md). This document is about *how* and *why*.

**Contents**

1. [The big picture](#1-the-big-picture)
2. [The tech stack](#2-the-tech-stack)
3. [What happens when the app starts](#3-what-happens-when-the-app-starts)
4. [Folder structure](#4-folder-structure)
5. [Core concepts, explained with our code](#5-core-concepts-explained-with-our-code)
6. [Testing](#6-testing)
7. [Configuration, secrets and security](#7-configuration-secrets-and-security)
8. [CI/CD: from commit to production](#8-cicd-from-commit-to-production)
9. [Building for each platform](#9-building-for-each-platform)
10. [Recipe: adding a new feature](#10-recipe-adding-a-new-feature)
11. [Firestore primer (read before Phase 2)](#11-firestore-primer-read-before-phase-2)
12. [Debugging and troubleshooting](#12-debugging-and-troubleshooting)
13. [Command cheat sheet](#13-command-cheat-sheet)
14. [Glossary](#14-glossary)
15. [Where to learn more](#15-where-to-learn-more)

---

## 1. The big picture

Taskly is a single Flutter codebase that runs on the web, Android, iOS, macOS and Windows. It has no server of its own. Instead it talks directly to Firebase, Google's backend-as-a-service, for sign-in and data storage.

```
                      ┌──────────────────────────────┐
                      │         Firebase (Google)     │
                      │  ┌────────────┐ ┌──────────┐ │
                      │  │    Auth    │ │ Firestore│ │
                      │  │ (accounts) │ │  (data)  │ │
                      │  └─────▲──────┘ └────▲─────┘ │
                      └────────┼─────────────┼───────┘
                               │  HTTPS / WebSocket
         ┌─────────────────────┴─────────────┴─────────────────────┐
         │                  Taskly Flutter app                      │
         │   one Dart codebase → web, Android, iOS, macOS, Windows  │
         └──────────────────────────▲──────────────────────────────┘
                                    │ served as static files (web)
┌──────────────┐  push  ┌───────────┴──────────┐  deploy  ┌──────────────┐
│ Your machine ├───────►│ GitHub + Actions (CI)├─────────►│ GitHub Pages │
└──────────────┘        └──────────────────────┘          └──────────────┘
```

Three consequences of this design:

- **There's no backend code to write or host.** Firebase handles accounts, storage, real-time sync and scaling.
- **Security lives in Firestore security rules, not in the app.** Anyone can open the browser dev tools and call Firebase directly with your project's config. The rules (Phase 2) decide what each signed-in user may read and write. See [section 7](#7-configuration-secrets-and-security).
- **The web version is just static files** (HTML, JS, fonts), so any static host can serve it. We use GitHub Pages.

---

## 2. The tech stack

| Technology | What it is | Why we use it | Alternatives |
|---|---|---|---|
| **Flutter 3.47** | Google's UI toolkit. You describe the UI as a tree of *widgets*; Flutter draws every pixel itself. | One codebase for web, mobile and desktop. You already knew it from v1. | React Native, native Swift/Kotlin |
| **Dart 3.13** | The language Flutter uses. | Sound null safety, records, patterns, sealed classes. v1 was Dart 2.7, which had none of these. | – |
| **Firebase Auth** | Hosted user accounts (email/password, Google sign-in…). | Secure, free at our scale, no server needed. | Supabase Auth, Auth0 |
| **Cloud Firestore** | Hosted NoSQL document database with real-time updates. | Live sync between users for free, offline cache, security rules. | Supabase (Postgres), a custom API |
| **FlutterFire CLI** | Command-line tool that registers your app with Firebase and writes the config file. | Replaces the hand-pasted `<script>` config v1 had in `index.html`. | Manual setup |
| **Riverpod 3** | State management and dependency injection. | Compile-safe, easy to test, handles loading and error states for you. It's the successor to `provider`, which v1 used. | Provider, Bloc, GetX |
| **go_router 18** | URL-based navigation, maintained by the Flutter team. | Real URLs on web (`/projects`), browser back button, deep links, auth redirects in one place. | Navigator 1.0 (v1), auto_route |
| **Material 3** | Google's current design system, built into Flutter. | Modern look, dark mode and accessibility for free. | Cupertino, custom design |
| **connectivity_plus** | Tells the app whether the device has a network. | For the "You're offline" banner, and to stop forms waiting for a server that can't be reached. | Pinging a server, `internet_connection_checker` |
| **web** | Dart's typed access to browser APIs. | Only `core/data/web_app_browser.dart` uses it, to talk to the service worker and to hear the browser's offer to install the app. | `dart:html` (removed from Flutter web), hand-written JavaScript |
| **share_plus** | Opens the phone's share sheet. | To hand an exported file to the user on Android and iOS, where an app can't just "download" one. In a browser the app downloads the file itself (`core/data/file_export_browser.dart`). | `file_saver`, `path_provider` plus a file picker |
| **Bundled fonts** | Local SIL OFL `.ttf` files (`Space Grotesk` + `DM Sans`) in `assets/fonts/`. | Offline-ready Studio Pinboard typography with zero runtime font fetches or flash. | `google_fonts` |
| **flutter_lints** | Recommended static analysis rules. | Catches bugs and style issues before they run. | very_good_analysis |
| **GitHub Actions** | CI/CD: runs scripts on GitHub's machines when you push. | Free for public repos, lives next to the code. | GitLab CI, Codemagic |
| **GitHub Pages** | Free static website hosting. | Zero cost, same place as the repo. | Firebase Hosting (Phase 5), Netlify |

### Dart 3 features you'll see in the code

Look out for these, because they weren't in the v1 code:

```dart
// Null safety: `?` means "may be null". The compiler forces you to handle it.
final String? email;                         // lib/features/auth/domain/app_user.dart

// Records: lightweight anonymous data types, no class needed.
typedef _Destination = ({IconData icon, IconData selectedIcon, String label});   // app_shell.dart

// Patterns: "if email is not null, bind it to `email`".
if (user?.email case final email?) Text(email)                                   // app_shell.dart

// `abstract final class`: a namespace for constants that can't be instantiated or extended.
abstract final class Routes { static const home = '/home'; }                    // router.dart
```

---

## 3. What happens when the app starts

Everything begins in [`lib/main.dart`](lib/main.dart). Here's each line and why it's there:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
```
Flutter's engine must be ready before any plugin (like Firebase) talks to native code. You only need this when `main` does async work before `runApp`.

```dart
  usePathUrlStrategy();
```
By default Flutter web URLs look like `example.com/#/projects`. This switches to clean URLs like `example.com/projects`. The trade-off is that the web host must serve `index.html` for *any* path. [Section 8](#8-cicd-from-commit-to-production) shows how we do that on GitHub Pages.

```dart
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
```
Connects to *our* Firebase project. `DefaultFirebaseOptions.currentPlatform` (from the generated `lib/firebase_options.dart`) picks the right config for web, Android, iOS and so on.

```dart
  await FirebaseAuth.instance.authStateChanges().first;
```
When you reload the page, Firebase restores your saved session asynchronously. Without this line, the router would briefly think you're signed out and flash the login page. Waiting for the first auth event means the very first screen is the right one.

```dart
  runApp(const ProviderScope(child: TasklyApp()));
}
```
`ProviderScope` is where Riverpod stores all provider state. Every widget below it can read providers. `TasklyApp` ([`lib/app/app.dart`](lib/app/app.dart)) then builds `MaterialApp.router` with our theme and router.

Put together:

```
main()
 ├─ Firebase.initializeApp            → connected to Firebase
 ├─ wait for the saved session        → know if the user is signed in
 └─ ProviderScope
     └─ TasklyApp
         └─ MaterialApp.router
             ├─ theme: appThemeProvider    (lib/app/theme/app_theme.dart)
             └─ routerConfig: routerProvider (lib/app/router.dart)
                 ├─ redirect → public pages or the signed-in shell
                 └─ AppShell (nav bar / rail / drawer)
                     └─ HomePage | ProjectsPage | TasksPage | SharedPage
```

---

## 4. Folder structure

```
taskly-flutter/
├── lib/                      ← all app code
│   ├── main.dart             ← entry point (section 3)
│   ├── firebase_options.dart ← GENERATED by FlutterFire CLI. Don't hand-edit.
│   ├── app/                  ← app-wide wiring: the "skeleton" that holds features together
│   │   ├── app.dart          ← MaterialApp.router
│   │   ├── router.dart       ← all routes + auth redirect
│   │   ├── app_shell.dart    ← responsive navigation around signed-in pages
│   │   ├── not_found_page.dart
│   │   └── theme/            ← colours, fonts, spacing tokens
│   ├── core/                 ← building blocks shared by several features
│   │   ├── domain/           ← Priority, TaskStatus (used by projects AND tasks)
│   │   ├── data/             ← Firestore helpers, firestoreProvider, emulator switch
│   │   └── widgets/          ← EmptyState, ErrorState, Skeleton, dialogs
│   └── features/             ← one folder per product feature
│       ├── auth/
│       │   ├── domain/       ← plain Dart models (AppUser)
│       │   ├── data/         ← talks to Firebase (AuthRepository)
│       │   └── presentation/ ← screens and widgets (LoginPage, SignUpPage)
│       ├── projects/  tasks/  sharing/  profile/
│       │   ├── domain/       ← Project, Task, Invite, UserProfile
│       │   ├── data/         ← *_firestore.dart: typed collections + converters
│       │   └── presentation/ ← pages and widgets
│       ├── my_tasks/         ← the Tasks page: your tasks from everywhere, filtered
│       ├── account/          ← deleting your account, and everything of yours with it
│       └── home/  landing/
│           └── presentation/
├── test/                     ← mirrors lib/ (test/app ↔ lib/app, etc.)
│   └── helpers/              ← fakes and pumpApp(), shared by all tests
├── web/  android/  ios/  macos/  windows/   ← platform "host" projects
├── assets/images/            ← images bundled into the app (landing page screenshots)
├── assets/icon/              ← app icon sources; `dart run flutter_launcher_icons` sizes them
├── tool/                     ← one-off scripts (make_icons.py draws the icon)
├── .github/workflows/main.yml ← CI/CD pipeline
├── pubspec.yaml              ← dependencies and app metadata
├── pubspec.lock              ← exact resolved versions (committed)
├── analysis_options.yaml     ← lint rules
├── firebase.json             ← Firebase CLI config: rules/index files, emulator ports, FlutterFire app IDs
├── .firebaserc               ← which Firebase project the CLI talks to (taskly-9ef7d)
├── firestore.rules           ← server-side security rules (section 11)
├── firestore.indexes.json    ← composite indexes, deployed with the rules
├── rules_test/               ← Node.js tests for firestore.rules, run against the emulator
├── ROADMAP.md                ← the plan
└── devops.md                 ← this file
```

### Why "feature-first"?

v1 was organised **by layer**: `Model/`, `Screens/`, `Services/`, `Widgets/`. To work on "tasks" you had to touch files in four folders, and `Services/Database.dart` grew to 353 lines because *everything* went there.

v2 is organised **by feature**. Everything about projects lives in `features/projects/`. That gives you:

- **Locality.** A change to one feature touches one folder.
- **Rewritable.** This is exactly why the "rewrite one feature at a time" plan works.
- **Deletable.** Removing a feature means removing a folder.

### Why `domain / data / presentation` inside a feature?

This is the standard layered architecture from the Flutter team's own guidance. The layers have one rule: **dependencies point inward**.

```
presentation  ──►  data  ──►  domain
 (widgets)       (Firebase)   (plain Dart)
```

| Layer | Contains | May import | Example |
|---|---|---|---|
| `domain/` | Models and business rules | Nothing app-specific. No Firebase, and ideally no Flutter widgets. | `AppUser`, and later `Project`, `Task`, `Priority` |
| `data/` | Repositories that talk to Firebase and convert its data into domain models | `domain/`, Firebase packages | `AuthRepository` |
| `presentation/` | Pages, widgets, and later Riverpod notifiers for UI state | `domain/`, `data/` (via providers), `core/`, `app/theme` | `LoginPage` |

**Why bother?** Look at `AppUser` in [`lib/features/auth/domain/app_user.dart`](lib/features/auth/domain/app_user.dart). The rest of the app never sees Firebase's `User` class, only our own `AppUser`. So:

- **Tests don't need Firebase.** `FakeAuthRepository` hands out `AppUser`s directly.
- **Swapping Firebase for something else later** only touches `data/`.
- **Firebase API changes** (like the three major versions v1 skipped) are contained in one place.

### `app/` vs `core/` vs `features/`

- `features/` knows about the product ("projects", "tasks").
- `core/` holds what several features share. `core/widgets` and `core/data` know nothing about the product (`EmptyState` could be copied into any app). `core/domain` is the exception: `Priority`, `TaskStatus` and `ProjectRole` are product vocabulary, but several features use them, and putting them in one feature would make the others depend on it.
- `app/` is the glue that knows about *all* features (the router imports every page), so nothing in `features/` should import from `app/` except the theme and `Routes` constants.

**A feature's public API is its `domain/` models and its repository provider.** Other features may use those, but never its `*_firestore.dart` files. Widgets are private too, with one kind of exception: a widget built *for* another feature to embed. For example:

- `ProjectRole` lived in `projects/domain` until invites needed it too. The projects feature embeds sharing's widgets, so sharing importing projects would have made a cycle; the role moved to `core/domain` instead.
- Sign-up (in `auth`) creates the user's profile through `userProfileRepositoryProvider` from `profile/data`. It never touches the `users` collection directly, so the profile feature stays free to change how profiles are stored.
- The project page shows `ProjectTaskList` from `tasks/presentation`. It takes plain values (`projectId`, `uid`, `canEdit`, `members`), not a `Project`, so `tasks` doesn't depend on `projects`. Dependencies between features should point one way; if two features need each other, something belongs in `core/`.
- The same goes for sharing: the project page embeds `ProjectInvites` and opens `showInviteForm`, and the Shared page (in `projects`, since it lists projects) embeds `ReceivedInvites`. All take plain values. So the arrows are `projects → sharing, tasks, profile` and `sharing → profile, auth`, never back.
- The Tasks page lists personal tasks *and* project tasks assigned to you, so it needs both features. It can't live in `tasks` (that would point `tasks → projects`), so it has its own feature, `my_tasks`, which depends on both. Home uses its `myTasksProvider` too. `TaskCard` takes the project's name as a plain `projectName` string for the same reason.
- Deleting an account touches nearly everything: it leaves projects, deletes projects, tasks and the profile, then the account ([`account_deletion.dart`](lib/features/account/data/account_deletion.dart)). The Profile page can't own that (`projects` and `sharing` already depend on `profile`, for people's names), so it lives in `account`, which depends on the rest and which nothing depends on. The router hands its "Delete account" card to the Profile page as a `footer` widget. The order inside matters: check the password first (Firebase refuses to delete an account that hasn't signed in recently, and finding that out after the data was gone would leave an empty account), and delete the account last (without it, the rules would refuse the rest).

### Why models and Firestore code are separate files

`Project` (in `domain/`) doesn't import Firestore. The conversion lives in `projects/data/project_firestore.dart`:

```dart
CollectionReference<Project> projectsCollection(FirebaseFirestore db) => db
    .collection('projects')
    .withConverter(fromFirestore: projectFromFirestore, toFirestore: projectToFirestore);
```

`withConverter` means every read from that collection returns a `Project`, never a raw `Map`, so typos in field names can only happen in one file. Things worth noticing in those converters:

- **Defensive reads** (`core/data/firestore_fields.dart`). `data.string('name')` returns `''` if the field is missing or isn't a string. Firestore has no schema, so one malformed document shouldn't crash a whole list.
- **Enums stored by name, parsed with a fallback.** `Priority.fromName('urgent')` gives `medium`, so an older app version won't crash on a value a newer version added.
- **Timestamps from the server.** `updatedAt` is always `FieldValue.serverTimestamp()`. The rules reject anything else.
- **Derived, not stored.** A task's `projectId` comes from its path (`projects/{id}/tasks/…`), so it can never disagree with where the task actually is.

We chose hand-written classes over code generators like `freezed` and `json_serializable`. There are only four models, and Dart 3 patterns keep the parsing short. Generators pay off with dozens of models, at the cost of a build step and generated files to read around.

### Where did the v1 code go?

The v1 code wasn't null-safe, so it couldn't compile alongside Dart 3 code. During Phase 3 it lived in `legacy/lib/`, excluded from analysis, as a reference; each file was deleted once its feature was rewritten, and the folder went at the end of Phase 3. To read it now, check out any commit from before then.

### The platform folders

`web/`, `android/`, `ios/`, `macos/`, `windows/` are small native "host" projects generated by `flutter create`. They start the Flutter engine and hold platform settings (app icons, permissions, bundle IDs). You rarely edit them. The ones you're most likely to touch:

| File | Why you'd touch it |
|---|---|
| `web/index.html`, `web/manifest.json` | Page title, description, PWA colours and icons |
| `web/sw.js`, `web/flutter_bootstrap.js` | The service worker that keeps the web app on the device and finds updates, and the loader that starts Flutter without its own worker (section 9) |
| `android/app/build.gradle.kts` | Android app ID (`com.jaival.taskly`), SDK versions |
| `android/app/google-services.json` | Android Firebase config, generated by FlutterFire |
| `ios/Runner/Info.plist` | iOS permissions (camera, notifications…) |

---

## 5. Core concepts, explained with our code

### 5.1 Widgets and immutability

In Flutter, a widget is a **description** of part of the UI, not the UI itself. Flutter rebuilds widgets often (on every state change), then works out the minimal set of screen changes.

That's why you'll see `const` everywhere:

```dart
const EmptyState(icon: Icons.folder_outlined, title: 'No projects yet', ...)
```

A `const` widget is created once at compile time and reused on every rebuild, which is free performance. It's also why models are `@immutable` with `final` fields: immutable data can't change underneath you, so there are no "who modified this?" bugs. v1 models had mutable fields like `String taskName;`.

`AppUser` also overrides `==` and `hashCode`. Riverpod and Flutter compare old and new values to decide whether to rebuild, and without these, two identical users would count as "different".

### 5.2 Riverpod: state and dependency injection

A **provider** is a globally declared, lazily created, cached value. Widgets ask for it, and Riverpod builds it on first use and tracks who depends on what.

From [`lib/features/auth/data/auth_repository.dart`](lib/features/auth/data/auth_repository.dart):

```dart
// A plain object, created once.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(FirebaseAuth.instance),
);

// A live stream, exposed as AsyncValue (loading / data / error).
final authStateProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authRepositoryProvider).userChanges(),
);

// Who is signed in, as a plain value. This is the one to read.
final currentUserProvider = Provider<AppUser?>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  final state = ref.watch(authStateProvider);
  return state.hasValue ? state.value : repository.currentUser;
});
```

Providers can depend on other providers (`ref.watch(authRepositoryProvider)`). That builds a **dependency graph** Riverpod manages for you: no singletons, no passing objects through constructors.

**`ref.watch` vs `ref.read`.** This is the most important Riverpod rule. From `_AccountMenu` in [`lib/app/app_shell.dart`](lib/app/app_shell.dart):

```dart
final user = ref.watch(currentUserProvider);                 // in build(): rebuild when it changes
...
onPressed: () => ref.read(authRepositoryProvider).signOut(), // in a callback: just get it once
```

| | Use in | Effect |
|---|---|---|
| `ref.watch` | `build()` methods, provider bodies | Subscribes, so the widget rebuilds when the value changes |
| `ref.read` | Button handlers and other callbacks | One-off read, no subscription |

Using `watch` in a callback, or `read` in `build`, is a classic bug.

**Why `currentUserProvider` and not `authStateProvider.value`.** A `StreamProvider` is "loading" until its stream's first event, and while loading `.value` is null. `main()` has already waited for the saved session by then, so "null" was wrong for a moment at every start: each list asked for nobody's data, got an empty list, and Home showed "0 projects" and "No tasks yet." before the real numbers arrived. `currentUserProvider` asks the repository directly until the stream has spoken, so everything starts with the right user and shows its skeleton instead. The general rule: "loading" and "none" are different answers, and `.value` on an `AsyncValue` hides the difference.

**`AsyncValue`.** A `StreamProvider` or `FutureProvider` gives you an `AsyncValue<T>` that is exactly one of loading, data or error. That replaces v1's pattern of `initialData: null` followed by `if (data == null) return Loading();`, which couldn't tell "loading" from "failed" from "empty". From Phase 3 on you'll write:

```dart
return switch (ref.watch(projectsProvider)) {
  AsyncData(:final value) when value.isEmpty => const EmptyState(...),
  AsyncData(:final value) => ProjectGrid(value),
  AsyncError() => ErrorState(onRetry: () => ref.invalidate(projectsProvider)),
  _ => const ProjectGridSkeleton(),
};
```

**Overrides make testing easy.** Because everything comes from providers, tests can replace any piece. `test/helpers/pump_app.dart` swaps real Firebase auth for a fake:

```dart
ProviderContainer(overrides: [
  authRepositoryProvider.overrideWithValue(fakeAuth),
]);
```

The whole app then runs against the fake, with no Firebase and no network.

**Families, `autoDispose`, and dead listeners.** `projectProvider('p1')` is a *family*: one provider per argument. Providers are cached until disposed, and a plain family is never disposed. That bit us: Ada opened a project and signed out, the security rules then denied her listener (Firestore stops a denied listener for good), and the provider turned the error into "not found". Bob signed in on the same device, accepted an invite to that project, and got the cached "not found".

The fix, in [`project_repository.dart`](lib/features/projects/data/project_repository.dart):

```dart
final projectProvider = StreamProvider.autoDispose.family<Project?, String>((ref, id) {
  ref
    ..watch(currentUserProvider.select((user) => user?.uid))      // new user: new listener
    ..watch(projectsProvider.select(                                // joined or left: new listener
        (projects) => projects.value?.any((project) => project.id == id)));
  return ref.watch(projectRepositoryProvider).watchProject(id)...;
});
```

- `autoDispose` drops the provider once no widget watches it, so the next visit starts fresh.
- Watching the user's ID rebuilds it (and so re-listens) when the account changes.
- Watching membership re-listens when you join, even if the "not found" page stayed open meanwhile.

Rule of thumb: any per-ID stream the rules might deny should be `autoDispose` and depend on the signed-in user. `test/features/projects/project_provider_test.dart` fakes the rules' behaviour to pin this down.

### 5.3 Routing with go_router

All navigation is defined in one place: [`lib/app/router.dart`](lib/app/router.dart).

**Declarative routes.** Each URL maps to a page:

```dart
GoRoute(path: Routes.login, builder: (context, state) => const LoginPage()),
```

Route paths live in the `Routes` class, so a typo becomes a compile error instead of a broken link.

**`go` vs `push`:**
- `context.go('/projects')` means "make the URL this", replacing the history to match. Use it for top-level navigation.
- `context.push('/profile')` adds a page on top, so Back returns to where you were. The account menu uses `push` for Profile.

**The auth redirect.** Instead of v1's `Wrapper` widget, the router checks every navigation:

```
             signed out                         signed in
public page  (/, /login, /signup) → allow       → go to ?from= target, or /home
app page     (/home, /projects…)  → /login?from=<where you were going>   → allow
```

The logic is a **pure function**, `authRedirect()`: no widgets, no Firebase, just inputs → output. That makes it trivially unit-testable (see `test/app/router_test.dart`), which is why it's pulled out and marked `@visibleForTesting`.

**Security detail: open redirects.** The `?from=` parameter comes from the URL, so anyone can craft a link. `_isSafeReturnPath` only accepts in-app paths starting with a single `/`. Without it, `taskly.app/login?from=https://evil.com` would bounce users to a phishing site right after they sign in. This is a real, common vulnerability class.

**Re-running the redirect when auth changes.** go_router only re-checks `redirect` when a `Listenable` it's watching fires. `_StreamListenable` turns the auth stream into one, so signing out anywhere immediately redirects to login.

**`StatefulShellRoute.indexedStack`.** The four main tabs (Home, Projects, Tasks, Shared) are *branches* of a shell. Each branch keeps its own navigation stack alive in an `IndexedStack`, so if you scroll down Projects, switch to Tasks and come back, your scroll position is still there. `AppShell` wraps all of them with the navigation UI.

**Nested routes.** A project's page, `/projects/:id`, is a child `GoRoute` of the projects branch (`path: ':id'`), and `state.pathParameters['id']` holds the ID. Because it lives *inside* the branch, the navigation bar stays visible and the Projects tab stays selected. The shell hides its own app bar on nested pages (`showAppBar: state.uri.pathSegments.length <= 1`), because the detail page brings its own with a back button. That back button pops if there's something to pop, and otherwise goes to `/projects`. The second case happens when you opened the page from a link or a refresh on the web.

Two consequences of pages living inside a branch:

- **Safe areas.** Without the shell's app bar, whatever is at the top of the body sits under the phone's status bar. `VerifyEmailBanner` wraps the page, so when it shows it takes the status-bar padding itself and removes it from the page below (`MediaQuery.removePadding`). Otherwise the page's own app bar would leave a second gap under the banner.
- **Modals go on the root navigator.** `context` inside a branch belongs to that branch's `Navigator`. A bottom sheet opened there appears *inside* the tab, under the navigation bar, which stays tappable. `showAdaptiveSheet` passes `useRootNavigator: true` so sheets cover the whole app, as dialogs already do.

### 5.4 Responsive layout

[`lib/app/app_shell.dart`](lib/app/app_shell.dart) picks the navigation style from the window width, using the Material 3 "window size classes" in `Breakpoints` (`lib/app/theme/app_spacing.dart`):

| Width | Layout | Widget |
|---|---|---|
| < 600 | Phone | `NavigationBar` at the bottom |
| 600 – 1199 | Tablet / small window | `NavigationRail` on the side |
| ≥ 1200 | Desktop | `NavigationDrawer`, always visible |

It uses `MediaQuery.sizeOf(context)` rather than `MediaQuery.of(context).size`. `sizeOf` only rebuilds the widget when the *size* changes, not when anything else in `MediaQuery` changes (like the keyboard opening). It's a small but real performance habit.

v1 used `MediaQuery.of(context).size.width / 5` for panel widths, so nothing reflowed on small screens.

### 5.5 Theming and design tokens

Rule: **widgets never hard-code colours, font sizes or spacing.** v1 had `Color.fromRGBO(252, 239, 249, 1)` and `fontSize: 35.0` in dozens of places, which made dark mode impossible and any restyle a hunt through every file.

Instead, values come from one of three places:

1. **`ColorScheme.fromSeed(seedColor: brandSeedColor)`** in [`app_theme.dart`](lib/app/theme/app_theme.dart). Material 3 generates a full, accessible palette (primary, surface, error, and their "on" colours) for light *and* dark mode from one brand colour. Read it with `Theme.of(context).colorScheme.primary`.
2. **Design tokens** in [`app_spacing.dart`](lib/app/theme/app_spacing.dart): `AppSpacing.md` instead of `16`, and `AppRadius.mdAll` instead of `BorderRadius.circular(12)`. Changing spacing app-wide becomes a one-line edit.
3. **`ThemeExtension`** for colours Material doesn't know about, like `PriorityColors` in [`priority_colors.dart`](lib/app/theme/priority_colors.dart). It has light and dark variants, and `lerp` lets Flutter animate smoothly between them when the theme switches.

`AppTheme` takes a `textThemeBuilder` parameter instead of calling Google Fonts directly. Google Fonts downloads fonts over the network, which tests can't do, so tests pass a builder that keeps the default font. This is **dependency injection**: pass in what might change instead of hard-wiring it.

### 5.6 Accessibility built in

- `Skeleton` checks `MediaQuery.disableAnimationsOf(context)` and stops pulsing if the user turned on "reduce motion" in their OS.
- `IconButton(tooltip: 'Account')`: tooltips double as screen-reader labels, and tests find widgets by them (`find.byTooltip('Account')`).
- `showAdaptiveSheet` pads the bottom sheet by `MediaQuery.viewInsetsOf(context).bottom` so the on-screen keyboard never covers form fields.

### 5.7 Forms and async actions

The login and sign-up pages (`lib/features/auth/presentation/`) show the pattern every form in the app follows:

- **`ConsumerStatefulWidget`**, because the form owns state: text controllers, a "submitting" flag, and an error message. Controllers are created once as fields and disposed in `dispose()`. v1 created them inside `build()`, which wiped what you'd typed whenever anything rebuilt.
- **Validate first, then submit.** `_formKey.currentState!.validate()` runs each field's `validator` (from `core/forms/validators.dart`) and shows messages under the fields. Nothing is sent until they pass.
- **Errors the user can act on.** The repository turns `FirebaseAuthException` codes into an `AuthFailure` with a readable message (`auth/data/auth_failures.dart`). The page catches only `AuthFailure` and shows it in a `FormError`, which screen readers announce. v1 printed errors to the console and returned `null`.
- **No double submits.** `ProgressButton` disables itself and shows a spinner while `_submitting` is true.
- **`if (mounted)` after every `await`.** Signing in makes the router leave the page, so by the time the `await` returns the widget may be gone, and calling `setState` on it would throw. For the same reason, sign-up reads its providers and form values *before* the first `await`: `ref` and the controllers are unusable once the page is disposed.
- **Autofill.** `AutofillGroup`, `autofillHints` and `TextInput.finishAutofillContext()` let password managers fill in and save logins.

Two security details:

- **"Forgot password" never says whether an account exists.** Both the message and the reset dialog read the same either way. Otherwise anyone could type emails in and learn who uses Taskly (*account enumeration*).
- **Email verification** is needed for invites, because the rules match invites by email. The banner in the shell resends the email, and "I've verified" calls `reloadUser()`. That refreshes the ID token too, so the rules see `email_verified` straight away. This is also why the app listens to `userChanges()` rather than `authStateChanges()`: only `userChanges()` fires when the user's details change without signing in or out.

### 5.8 Putting it together: what happens when you sign out

This traces one user action through every piece above.

1. You tap **Sign out** in the account menu. `_AccountMenu` calls `ref.read(authRepositoryProvider).signOut()`. It's `read`, not `watch`, because this is a callback.
2. `AuthRepository.signOut()` calls Firebase, which clears the saved session.
3. Firebase's `userChanges()` stream emits `null`. Two things are listening to it:
   - `_StreamListenable` in `router.dart` calls `notifyListeners()`, which makes go_router re-run `redirect`.
   - `authStateProvider` updates, so any widget that `watch`es it rebuilds.
4. `authRedirect(signedIn: false, uri: /projects)` returns `/login?from=/projects`, and go_router navigates there. The shell and its tabs are disposed.
5. When you sign in again, the stream emits the user, `redirect` runs again, and `authRedirect` sends you back to `/projects` using `from`.

Notice that no page contains "if signed out, go to login" code. Pages don't know auth exists; the router handles it in one place. v1 needed a `Wrapper` widget for this.

**Why the router doesn't `watch` `authStateProvider`.** It would feel natural to write `ref.watch(authStateProvider)` inside `routerProvider`. But then every sign-in or sign-out would re-run the provider, building a brand-new `GoRouter` and throwing away the navigation stack and every tab's state. Instead the router is created once, and auth changes reach it through `refreshListenable`. The general rule: a provider that creates a long-lived object (a router, a controller, a connection) should only `watch` things that really require a new object.

### 5.9 Deleting with Undo

A confirmation dialog stops accidents, but an **Undo** snackbar is kinder. Projects get both (a project takes its tasks with it); tasks get only Undo. Both use `deleteWithUndo()` from `core/widgets/undo_delete.dart`:

1. The user confirms. The document's path (e.g. `projects/abc`) goes into `pendingDeletionsProvider`, and lists hide anything in that set. Nothing is deleted yet.
2. A snackbar shows "Deleted "Launch"." with **Undo** for six seconds.
3. `await snackBar.closed` says why it closed. If the reason is `SnackBarClosedReason.action`, Undo was pressed, so the path is removed from the set and the item reappears. If it closed any other way, the delete really runs.

Why not delete straight away and re-create the project on Undo? Because the rules (rightly) refuse to create a project that already has other members, or one whose `createdAt` isn't now. Waiting is simpler and always correct.

Three details:

- **Capture before the gap.** The `ScaffoldMessenger`, the repository and the notifier are read *before* the snackbar shows. If you delete from the detail page, that page is gone six seconds later and its `ref` and `context` can't be used any more.
- **`persist: false`.** In current Flutter, a snackbar with an action stays open until it's dismissed, for accessibility. This one must close on its own, because closing is what confirms the delete.
- **Tests fast-forward time.** `tester.pump(const Duration(seconds: 7))` lets the snackbar time out without the test waiting seven real seconds.

### 5.10 Keyboard shortcuts

`N` adds a task, `/` searches, `?` lists the shortcuts. Flutter splits a shortcut in two ([`app_shortcuts.dart`](lib/app/app_shortcuts.dart)):

- **`Shortcuts`** maps a key to an **intent**, a small object that names what the user wants (`NewTaskIntent`).
- **`Actions`** maps an intent to the code that does it.

A key press goes to the widget that has the **focus**, then up through its parents until one handles it. Three things follow from that:

- **Typing still works.** Each action is disabled while the focus is in a text field (`_UnlessTyping`). A disabled action doesn't handle the key, so it carries on and "n" is typed. Without this you couldn't type a word with an "n" in it.
- **They're off in a dialog.** Forms and dialogs open on the root navigator, above the shell, so their keys never pass through the shell's `Shortcuts`. That's what we want: `N` inside a form shouldn't open another one.
- **The focus has to stay inside the shell.** When the widget that had the focus goes away (you leave a tab), the focus falls back to the nearest `FocusScope` above it. `AppShortcuts` adds one, or it would land on the route *above* the shell and every shortcut would stop working. A test caught this.

`/` and `?` are matched with `CharacterActivator`, by the character typed, because they're on different keys on different keyboard layouts. `N` uses `SingleActivator`, which also checks that Ctrl isn't held, so the browser's Ctrl+N still opens a window.

`/` can be pressed on any page, but the search box belongs to the Tasks page. So the shell switches tab and leaves a request in `taskSearchRequestProvider`; the search box takes the focus once its page is in front. `Esc` needs no code for dialogs and menus (Flutter closes them); the search box adds its own, to clear the search.


---

## 6. Testing

There are four test suites:

- **Dart tests** (`test/`, 432 tests): run with `flutter test`. Takes a minute or so.
- **Service worker tests** (`web_test/`, 19 tests): run with `node --test "web_test/*.test.mjs"`. No install step: they load `web/sw.js` into an imitation of a browser (section 9).
- **Integration test** (`integration_test/`, 1 test): the real app against the Firebase emulators, on a phone or in Chrome. See [below](#the-integration-test).
- **Security rules tests** (`rules_test/`, 75 tests): run with `npm test` inside `rules_test/`. This starts the Firestore emulator, runs the tests, and stops it. If the emulators are already running (you'd get "port taken"), use them instead: `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm run test:only`. The tests load `firestore.rules` fresh each run. See [section 11](#11-firestore-primer-read-before-phase-2).

### The testing pyramid

```
        ▲  fewer, slower, more realistic
       ╱ ╲      integration test   (real app + Firebase emulators)
      ╱   ╲
     ╱─────╲    widget tests       (render widgets, tap, check the screen)
    ╱       ╲
   ╱─────────╲  unit tests         (pure Dart functions, milliseconds each)
  ▼  many, fast, focused
```

| File | Kind | What it proves |
|---|---|---|
| `test/features/auth/app_user_test.dart` | Unit | Avatar initials logic |
| `test/app/router_test.dart` → `authRedirect` group | Unit | Every redirect rule, including the open-redirect guard |
| `test/app/router_test.dart` → `navigation` group | Widget | Deep links, sign-in continues to the target, sign-out, 404 |
| `test/app/app_shell_test.dart` | Widget | Right nav widget at each width, tabs switch, profile back button |
| `test/app/page_title_test.dart` | Widget | The browser title follows the visible page, including after Back and tab switches |
| `test/app/accessibility_test.dart` | Widget | Every main page in light and dark mode meets Flutter's contrast, tap-target and label guidelines; nothing overflows with text at 200%; logging in and ticking off a task work with only a keyboard |
| `test/core/dialogs_test.dart` | Widget | Sheet vs dialog by width, confirm returns true/false |
| `test/core/domain/enums_test.dart` | Unit | Enum parsing and fallbacks, one colour per priority |
| `test/features/*/…_test.dart` (projects, tasks, sharing, profile) | Unit | Models, and converters round-tripping through `FakeFirebaseFirestore` (including malformed documents) |
| `test/features/*/…_repository_test.dart` | Unit | Each repository's reads and writes against `FakeFirebaseFirestore` |
| `test/features/*/…_page_test.dart`, `sharing_test.dart` | Widget | Each feature's pages, forms and cards through the real app: create, edit, delete with Undo, roles, invites, layouts at phone and desktop widths |
| `test/features/projects/project_provider_test.dart` | Unit | Per-project listeners restart after a switch of account or a join (section 5.2) |
| `integration_test/app_test.dart` | Integration | Sign up, create a project, add a task and complete it, in the real app with real Firebase (emulated) and the real rules; then reads the result back from the server |
| `rules_test/firestore.test.js` | Integration | Every security rule, allowed *and* denied cases, against the real rules engine in the emulator |

### The integration test

Widget tests fake Firebase, so they can't catch a write the rules refuse, a plugin that fails on a device, or a field the converter forgets. `integration_test/app_test.dart` runs one user's first minutes in the real app instead: sign up, create a project, add a task, tick it off. Then it reads the project and task back from the server, so it fails if the rules quietly refused something the screen showed. Each run signs up a new user, so runs don't depend on each other or on a wiped database.

It can't use `pumpAndSettle`: real network calls take an unknown time and the loading skeletons never settle. `pumpUntilFound` pumps frames until what it's waiting for appears, for up to 30 seconds.

With the emulators running (`firebase emulators:start --only auth,firestore`):

```bash
# On an Android emulator or phone
flutter test integration_test -d emulator-5554 --dart-define=USE_FIREBASE_EMULATORS=true

# In Chrome, which `flutter test` can't drive: start chromedriver (matching
# your Chrome version) on port 4444 first
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/app_test.dart -d web-server --browser-name=chrome --headless --dart-define=USE_FIREBASE_EMULATORS=true
```

It refuses to run without `USE_FIREBASE_EMULATORS=true`, so it can never sign up test users in the real project. CI runs it in Chrome, starting the emulators itself with `firebase emulators:exec`, which needs no Firebase login.

### Fakes, not mocks

`test/helpers/fake_auth_repository.dart` is a small working in-memory implementation of `AuthRepository`. You can call `fake.emit(testUser)` to simulate signing in. A fake behaves like the real thing, so tests read like real usage. Mocks (as in `mockito`) instead script individual calls ("when X is called, return Y"), which is more brittle. Use fakes by default.

### How `pumpApp` works

`test/helpers/pump_app.dart` is used by almost every widget test:

1. Sets the test window size, so you can test phone vs desktop layouts.
2. Creates a `ProviderContainer` with the fake auth and a test-friendly theme.
3. Pumps the real `TasklyApp`, the same widget users get.
4. Navigates to the requested URL and waits for animations to settle (`pumpAndSettle`).

Because it pumps the *real* app with only the edges faked, these tests catch real wiring bugs, not just bugs in isolated widgets.

### Testing security rules

Rules are code, and the most dangerous code in the project: a mistake there leaks data, and nothing in the app would notice. So `rules_test/` checks each rule twice. One test proves the rule **allows** the intended action, and another proves it **denies** the attack (a stranger reading, a viewer editing, an invitee picking a better role…).

```js
test("an editor can't change roles", async () => {
  await assertFails(updateDoc(doc(as('bob'), 'projects/p1'), {
    'roles.carol': 'editor',
    updatedAt: serverTimestamp(),
  }));
});
```

`as('bob')` gives a Firestore client signed in as Bob, and `seed()` writes starting data with the rules switched off. These tests are in JavaScript because Google's rules-testing library only exists for Node.js.

**How do you know a test really guards a rule?** Delete the rule and run the tests: at least one should fail. This is *mutation testing*, done by hand. When `invite.status == 'pending'` was removed during Phase 2, the first version of "an invite works only once" still passed, because a different rule happened to block the same write. The test was fixed to isolate the case.

### Rule of thumb

Every bug you fix gets a test that would have caught it. The v1 bugs listed in the roadmap and the ones found on a device in Phase 3 have tests: see "choosing a priority keeps what was typed", "deleting a project deletes its tasks, and nobody else's", `retried deletes` in the rules tests, and `project_provider_test.dart`.

---

## 7. Configuration, secrets and security

### The Firebase config files

| File | Generated by | Used by | Commit it? |
|---|---|---|---|
| `lib/firebase_options.dart` | `flutterfire configure` | `Firebase.initializeApp` on every platform | Yes |
| `firebase.json` | `flutterfire configure` (later also `firebase deploy`) | The CLIs, to remember which Firebase app belongs to which platform | Yes |
| `android/app/google-services.json` | `flutterfire configure` | The Google Services Gradle plugin, applied in `android/app/build.gradle.kts` | Yes |

To regenerate after adding a platform or changing IDs:

```powershell
flutterfire configure --project=taskly-9ef7d --platforms=android,ios,macos,windows,web
```

### "Isn't the API key in `firebase_options.dart` a secret?"

No. A Firebase API key only **identifies** your project, much like a username. Every web visitor downloads it anyway; it's in the JavaScript. Firebase's own docs say it's safe to commit.

What *actually* protects your data:

1. **Firestore security rules (Phase 2).** Server-side rules like "you can read a project only if your uid is in its `memberIds`". Without good rules, anyone with the key can read everything. This was v1's real weakness.
2. **API key restrictions.** In Google Cloud Console, limit the web key to your domains so it can't be used from other websites.
3. **App Check.** Makes Firebase verify that requests come from your genuine app, not a script.

Things that **are** secret and must never be committed: service account JSON files, third-party API keys (for example an LLM key for the Phase 4 AI feature), and signing keystores for Android and iOS releases. Those go in GitHub Actions *secrets* or Cloud Functions config, never in the repo.

### Turning on Google sign-in

"Continue with Google" is in the code, but Firebase refuses it until the provider is switched on. Once, in the Firebase console:

1. **Authentication → Sign-in method → Add new provider → Google**, enable it and pick a support email.
2. **Authentication → Settings → Authorised domains**: add the domain the site is served from (`localhost` is there already).

It's web only for now. In a browser Firebase opens Google's window itself (`signInWithPopup`), so there's nothing to install. Android and iOS need the `google_sign_in` package plus a SHA-1 fingerprint (Android) and a URL scheme (iOS) registered in the console, so `AuthRepository.supportsGoogleSignIn` is false there and the button isn't shown.

Someone who signs in with Google has no Taskly password. `AppUser.hasPassword` is false for them: the Profile page says so instead of offering "Change password", and deleting the account confirms with Google's window instead of a password.

### Line endings

`.gitattributes` has `* text=auto`, so Git stores files with LF line endings and converts them to CRLF on checkout on Windows. The `LF will be replaced by CRLF` warnings you see on `git add` are expected and harmless.

---

## 8. CI/CD: from commit to production

**CI (Continuous Integration)** automatically checks every change. **CD (Continuous Deployment)** automatically ships changes that pass. Both are defined in [`.github/workflows/main.yml`](.github/workflows/main.yml).

```
 push to a PR branch                         push / merge to main
        │                                            │
        ▼                                            ▼
 ┌──────────────── job: check ─────────────────────────────┐
 │ checkout → install Flutter 3.47.5 (cached)               │
 │ → flutter pub get                                        │
 │ → dart format --set-exit-if-changed   (style)            │
 │ → flutter analyze                     (lints, types)     │
 │ → flutter test                        (behaviour)        │
 └──────────────────────────┬──────────────────────────────┘
 ┌──────────────── job: rules (runs in parallel) ──────────┐
 │ Java 21 + Node 24 → npm ci → npm test                   │
 │ (Firestore emulator + 75 security rules tests)          │
 └──────────────────────────┬──────────────────────────────┘
 ┌──────────────── job: web (runs in parallel) ────────────┐
 │ Node 24 → node --test   (19 service worker tests)       │
 └──────────────────────────┬──────────────────────────────┘
 ┌──────────────── job: wasm (runs in parallel) ───────────┐
 │ flutter build web --wasm   (keeps it compiling)         │
 └──────────────────────────┬──────────────────────────────┘
 ┌──────────────── job: integration (runs in parallel) ────┐
 │ Flutter, Java 21, Node 24 → Auth + Firestore emulators  │
 │ → the app in headless Chrome: sign up → task → done     │
 └──────────────────────────┬──────────────────────────────┘
                            │ only if ALL passed AND branch is main
                            ▼
 ┌──────────────── job: deploy ────────────────────────────┐
 │ flutter build web --base-href /taskly-flutter/           │
 │ → copy index.html to 404.html                            │
 │ → upload artifact → deploy to GitHub Pages               │
 └─────────────────────────────────────────────────────────┘
```

### Why each piece is there

- **`on: pull_request`:** checks run *before* code is merged, so broken code never reaches `main`.
- **`flutter-version: 3.47.5` (pinned):** CI uses exactly your local version. Otherwise a new Flutter release could break the build without you changing anything. Bump it deliberately, matching `flutter --version` locally.
- **`cache: true`:** reuses the Flutter SDK download between runs, which saves about a minute per run.
- **`concurrency` + `cancel-in-progress`:** if you push twice quickly, the first run is cancelled instead of wasting minutes.
- **`permissions: contents: read`** at the top, with `pages: write` only on the deploy job: the *principle of least privilege*. A compromised step in `check` can't publish anything.
- **`needs: [check, rules, web]`:** deploy only runs if every check passed. The three run at the same time on separate machines, so the pipeline takes as long as the slowest one.
- **`actions/cache` for `~/.cache/firebase/emulators`:** the Firestore emulator is a large download; caching it makes the rules job much faster after the first run.
- **`npm ci` (not `npm install`):** installs exactly what `package-lock.json` says and fails if it's out of date. It's the npm version of committing `pubspec.lock`.
- **`dart format --set-exit-if-changed`:** fails if any file isn't formatted. Run `dart format lib test` before pushing.
- **Commit messages (PRs only):** every commit has to start with a type like `feat:` or `fix:`, because releases are worked out from them. See "Releases" below. It isn't in deploy's `needs`, because it doesn't run on pushes to `main` and a skipped job would skip the deploy too.

### GitHub Pages specifics

- **`--base-href /taskly-flutter/`:** the site is served at `jaival.github.io/taskly-flutter/`, not at the domain root. The base href tells the browser where to load `main.dart.js`, fonts and assets from. `web/index.html` contains the `$FLUTTER_BASE_HREF` placeholder that this flag fills in.
- **`404.html` trick:** with clean URLs, refreshing `…/taskly-flutter/projects` asks the server for a file called `projects`, which doesn't exist. GitHub Pages then serves `404.html`, and since that's a copy of `index.html`, the app boots and go_router shows `/projects`. Real hosts like Firebase Hosting do this properly with a "rewrite all paths to index.html" rule, which is one reason Phase 5 moves there.
- **One-time setup:** repo Settings → Pages → Source: **GitHub Actions**.

**Windows tip:** Git Bash rewrites arguments that look like paths, so `--base-href /taskly-flutter/` becomes `C:/Program Files/Git/taskly-flutter/`. Run that command in PowerShell, or prefix it with `MSYS_NO_PATHCONV=1` in Git Bash.

### Releases

Releases are made by [release-please](https://github.com/googleapis/release-please), from the commit messages. Nobody edits a version number or pushes a tag by hand.

**1. Write commit messages that say what kind of change they are** ([Conventional Commits](https://www.conventionalcommits.org/)):

| Commit message | Next version from 2.1.0 | In the changelog |
|---|---|---|
| `fix: keep edits made offline` | 2.1.1 | Bug Fixes |
| `feat: add labels to tasks` | 2.2.0 | Features |
| `feat!: drop the v1 data format`, or a `BREAKING CHANGE:` line in the body | 3.0.0 | ⚠ Breaking Changes |
| `docs:`, `refactor:`, `test:`, `build:`, `ci:`, `chore:`, `style:` | no release on their own | hidden |

A scope in brackets is optional: `fix(sync): …`. The **Commit messages** job in CI fails a PR with a commit that doesn't follow this. To fix one, `git commit --amend` (the last commit) or `git rebase -i` (older ones), then force-push the branch.

**2. release-please keeps a release PR open.** On every push to `main`, [`.github/workflows/release.yml`](.github/workflows/release.yml) opens or updates a PR called *chore(main): release 2.2.0*. It sets `version:` in `pubspec.yaml`, adds the new section to `CHANGELOG.md`, and updates `.release-please-manifest.json`, which records the last version released. Its settings are in `release-please-config.json`.

**3. Release it.** Either:

- merge the release PR, or
- **Actions → Release → Run workflow** with the version left empty. This merges the release PR and releases it in one click (or one command: `gh workflow run release.yml`).

Then release-please tags the merge commit (`v2.2.0`) and makes a **draft** GitHub Release with the changelog as its notes. [`build.yml`](.github/workflows/build.yml) builds every platform, and the release gets the files and is published.

**Picking the version yourself:** Run workflow with a version, like `3.0.0` or `3.0.0-beta.1`. This adds an empty commit to `main` with the line `Release-As: 3.0.0`, and the release PR switches to that version. Release it as above. A version with a hyphen becomes a pre-release.

```
 push to main ─┐                      Run workflow (version empty) ─┐
               ▼                                                    ▼
 ┌── release-please ──────────────────────────────────────────────────────┐
 │ no release PR merged:  open/update "chore(main): release 2.2.0"        │
 │ release PR merged:     tag v2.2.0, draft GitHub Release with notes     │
 └──────────────────────────────┬─────────────────────────────────────────┘
                                │ only when it made a release
 ┌── test ─────┬── build.yml: android ── ios ── macos ── windows ── web ──┐   (all in parallel)
 │ analyze,    │ .apk .aab    .ipa     .dmg     .zip       .zip         │
 │ flutter test│ built as 2.2.0, build number = commits so far          │
 └─────────────┴─────────────────────────────────────────────────────────┘
                                │ only if every job passed
 ┌── publish ──┐   upload the files, title "Taskly 2.2.0", draft → published
```

Why it's put together this way:

- **The version comes from the release, not from a hand edit.** release-please works out the version, and the builds get it as `--build-name`. The **build number** (`--build-number`, the Android version code) is the number of commits on `main`, from `git rev-list --count`. It goes up on every release by itself, and the same commit always gets the same number. That's why `pubspec.yaml` has no `+N`: a local build gets build number 1, which is fine for trying things out.
- **The build is a reusable workflow.** `build.yml` runs with `on: workflow_call`, so the release calls it, and you can also run it on its own with **Actions → Build → Run workflow** to build any branch without publishing anything. Use that to try the pipeline, or a new secret; the files are on the run's page under *Artifacts*.
- **The release starts as a draft**, so nobody sees a release without its files. If a build fails, open the run and **Re-run failed jobs**: the draft waits. `force-tag-creation` in the config makes the tag exist right away anyway, because GitHub only tags a draft when it's published, and without a tag release-please can't find the last release.
- **Everything runs with the workflow's own `GITHUB_TOKEN`**, so there's no personal token to store or renew. The catch: GitHub doesn't start workflows for things that token does, so CI doesn't run on the release PR (it only changes the version and the changelog), and a release PR merged with Run workflow doesn't redeploy GitHub Pages. For both, switch to a GitHub App token ([`actions/create-github-app-token`](https://github.com/actions/create-github-app-token)) passed to release-please as `token:`.
- **Commits made by the workflow are signed by GitHub.** The release PR's commit and the `Release-As` commit are made through the API, so they show as *Verified* without anyone's own key.
- **One-time setup:** Settings → Actions → General → Workflow permissions → **Allow GitHub Actions to create and approve pull requests** has to be on, so release-please can open its PR.

#### Checking a download: attestations

Every file in a release comes with a **build provenance attestation**, made by [`actions/attest`](https://github.com/actions/attest) in `build.yml`. It's a signed statement: "the file with this SHA-256 was built by `Jaival/taskly-flutter`'s `build.yml`, at this commit, for this run." Anyone can check a file they downloaded:

```
gh attestation verify taskly-2.2.0-android.apk --repo Jaival/taskly-flutter   --signer-workflow Jaival/taskly-flutter/.github/workflows/build.yml
```

It prints the commit and the workflow run the file came from. It fails if even one byte is different, or if the file was built anywhere else, like someone's laptop or a fork.

- **How it's signed:** there's no key to look after. The job proves who it is to [Sigstore](https://www.sigstore.dev/) with its GitHub OIDC token (that's what `id-token: write` is for), and gets a certificate that's valid for a few minutes. For a public repo, the signature is also written to Sigstore's public, append-only transparency log, and the attestation is kept by GitHub (`attestations: write`). They're listed under the repo's **Actions → Attestations**.
- **Why in `build.yml`, not `release.yml`:** the signer is then the reusable build workflow itself, and `--signer-workflow` checks for exactly that file. A build that can't be changed by whatever calls it is SLSA Build Level 3; attesting in the calling workflow would be Level 2.
- **Last step in each job:** the hash has to be of the final file, so the attestation comes after anything that changes it, like stapling the notarization ticket to the `.dmg`.
- **Only for releases:** `release.yml` passes `attest: true`. A build started with Run workflow isn't attested, so test builds can't be mistaken for releases.
- **What it doesn't do:** it says where a file came from, not that the code is safe. It doesn't replace code signing either: Windows SmartScreen and macOS Gatekeeper don't read it.
- **Cost:** free for public repos on every plan, and a few seconds per job. Private repos need GitHub Enterprise Cloud.

Each job builds on a machine with that platform's tools: iOS and macOS need Xcode, so they run on GitHub's Macs. Write permissions go only to the two jobs that need them: release-please (`contents`, `pull-requests` and `issues`, for the PR, its labels and the tag) and publish (`contents`, for the release). The builds, which run the most third-party code, can only read.

#### Signing secrets

A release is only as useful as its signatures. They're kept in **Settings → Secrets and variables → Actions**. Each platform works without its secrets, but gives you something worse and says so with a warning on the run:

| Platform | Without secrets | Secrets |
|---|---|---|
| Android | Signed with the debug key: installs from the file, but the Play Store won't take it, and a later build signed with your real key can't update it. | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` |
| iOS | `taskly-…-ios-unsigned.ipa`. Installable only through a sideloading tool (AltStore, Sideloadly) that signs it with your own Apple ID. | `IOS_CERTIFICATE_P12_BASE64`, `IOS_CERTIFICATE_PASSWORD`, `IOS_PROVISIONING_PROFILE_BASE64` |
| macOS | `taskly-…-macos-unsigned.zip`. Opens after a trip to System Settings → Privacy & Security, but **signing in fails**: Firebase Auth needs Keychain Sharing, which needs a signed app. | `MACOS_CERTIFICATE_P12_BASE64`, `MACOS_CERTIFICATE_PASSWORD`, `MACOS_PROVISIONING_PROFILE_BASE64`, plus for notarization `APP_STORE_CONNECT_API_KEY_BASE64`, `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID` |
| Windows, web | Nothing to sign. Windows will warn about an unknown publisher (SmartScreen) until the app has a code-signing certificate. | none |

Secrets hold text, so binary files go in as base64. On Windows:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$env:USERPROFILE\upload-keystore.jks")) | Set-Clipboard
```

On a Mac: `base64 -i file | pbcopy`. Paste the result as the secret's value.

**Android.** The upload key from [section 9](#releasing-on-android). `ANDROID_KEY_PASSWORD` can be left out if it's the same as the keystore's.

**iOS** (on a Mac, with the paid Apple Developer account):

1. developer.apple.com → Certificates → **+** → *Apple Distribution*. Install it, then in Keychain Access, right-click it → *Export* as `.p12` with a password. Export the certificate, not the key under it: the `.p12` needs both, and exporting the certificate includes its key. → `IOS_CERTIFICATE_P12_BASE64`, `IOS_CERTIFICATE_PASSWORD`.
2. Identifiers → register `com.jaival.taskly` if it isn't there.
3. Profiles → **+** → the kind decides what the `.ipa` is good for. The workflow reads the profile and exports to match:
   - **Ad Hoc**: installs on the devices listed in the profile (add them under Devices first). The useful kind for a GitHub Release.
   - **App Store Connect**: only for uploading to TestFlight or the App Store.

   Download it → `IOS_PROVISIONING_PROFILE_BASE64`.

**macOS:**

1. Certificates → **+** → *Developer ID Application* (only the account holder can make one). Export as `.p12` as above → `MACOS_CERTIFICATE_P12_BASE64`, `MACOS_CERTIFICATE_PASSWORD`.
2. Profiles → **+** → *Developer ID* (under Distribution), platform macOS, for `com.jaival.taskly` → `MACOS_PROVISIONING_PROFILE_BASE64`. Keychain Sharing is a restricted entitlement, and only a profile can grant it.
3. For notarization, App Store Connect → Users and Access → Integrations → **App Store Connect API** → generate a key with the *Developer* role. It downloads once, as `AuthKey_XXXX.p8` → `APP_STORE_CONNECT_API_KEY_BASE64`; its Key ID → `APP_STORE_CONNECT_KEY_ID`; the Issuer ID above the list → `APP_STORE_CONNECT_ISSUER_ID`.

What the workflow does with them, so a failure makes sense:

- **`tool/ci/apple_signing.sh`** imports the certificate into a keychain of its own (unlocked, so nothing waits for a password prompt), installs the profile, and works out the team, the identity and the export method.
- **`tool/ci/sign_xcode_target.rb`** switches the Runner target's Release configuration to manual signing with them. The checked-in projects stay on automatic signing with no team, so they still build on any Mac. The setting has to go on the target: on the `xcodebuild` command line it would reach every Swift package too, and those can't take a provisioning profile.
- **macOS only:** the build adds Keychain Sharing to `Release.entitlements`, signs the app again with the *hardened runtime* and a secure timestamp (both required for notarization), packs it in a `.dmg`, and sends that to Apple. Notarization takes a few minutes; `notarytool` waits for it, and prints Apple's log if it's refused. Then `stapler` attaches the ticket to the `.dmg`, so it opens without asking Apple first.

None of the Apple signing could be tried from a Windows machine, so expect the first signed run to need a fix or two. **Actions → Build → Run workflow** is the way to find out without a release.

### Branches, commits and the changelog

Releases are worked out from the commit messages (see "Releases" above), so these conventions do real work. CI checks the commit messages; the branch names are a convention.

#### The flow

```
main ───●───────────●──────────●─────────────●──►  always deployable, auto-deployed
         \         /  \        /              ↑
          ●──●──●─┘    ●──●──┘               │ merge it to release
          feat/labels  fix/offline-sync      release PR, kept up to date by release-please
```

1. Branch off an up-to-date `main`: `git switch main && git pull && git switch -c feat/quick-add`.
2. Commit in small steps, each with a Conventional Commit message.
3. Push and open a PR against `main`. CI runs every check, including **Commit messages**.
4. Merge it. Which button matters, because the changelog is made from what lands on `main`:
   - **Create a merge commit** (what Taskly has used so far): every commit lands as it is, so each `feat:` and `fix:` is its own line in the changelog. Good for a PR that holds several features, one commit each. Every commit message has to be fit for the changelog, including a `fix:` for a bug that only ever existed on the branch.
   - **Squash and merge** (what release-please recommends): the PR becomes one commit, named after the **PR title**, so give the PR a Conventional Commit title. You get one changelog line per PR, a straight history that `git bisect` can walk, and fixable notes (`BEGIN_COMMIT_OVERRIDE`, below). Best for a PR that does one thing.
5. Delete the branch. When you want to release, merge the release PR (see "Releases").

#### Naming branches

`<type>/<short-description>`, all lowercase, words joined with hyphens:

| Branch | For |
|---|---|
| `feat/quick-add` | a new feature |
| `fix/offline-sync` | a bug fix |
| `fix/42-calendar-timezone` | a fix for issue #42: the number goes first |
| `docs/readme-screenshots` | documentation only |
| `refactor/task-repository` | restructuring that doesn't change behaviour |
| `test/sharing-rules` | tests only |
| `perf/board-drag` | faster, same behaviour |
| `ci/release-please` | workflows and the pipeline |
| `build/flutter-3-48` | the toolchain, dependencies and platform folders |
| `chore/delete-old-firebase-project` | anything else that isn't user-facing |

- The type is the same word the commits on it start with, so the branch name says what the PR will do to the version.
- Keep it short: two to four words is enough. The PR explains the rest.
- Don't use your name, a date or `wip`, and don't reuse a branch after it's merged; start a new one.
- `release-please--branches--main` belongs to release-please. Don't push to it: it rewrites that branch on every run.
- `v1-internship`, `v2.0.0`, … are **tags**, not branches: permanent bookmarks on a release. `git checkout v1-internship` shows the original 2021 code at any time.

#### Writing commit messages

```
<type>(<optional scope>)<optional !>: <summary>

<optional body: what changed and why, wrapped at 72 columns>

<optional footers: BREAKING CHANGE: …, Refs: #42, Co-authored-by: …>
```

| Type | Use it for | Release | Changelog |
|---|---|---|---|
| `feat` | something new a user can see or do | minor (2.1.0 → 2.2.0) | Features |
| `fix` | a bug a user could hit | patch (2.1.0 → 2.1.1) | Bug Fixes |
| `perf` | the same thing, faster | patch | Performance |
| `revert` | undoing an earlier commit | patch | Reverts |
| `docs` | README, devops.md, comments | none | hidden |
| `refactor` | restructuring with no change in behaviour | none | hidden |
| `test` | adding or fixing tests | none | hidden |
| `build` | dependencies, Flutter version, platform folders | none | hidden |
| `ci` | `.github/workflows`, `tool/ci` | none | hidden |
| `style` | formatting only | none | hidden |
| `chore` | anything else | none | hidden |

A `!` after the type, or a `BREAKING CHANGE:` footer, makes it a **major** release (2.1.0 → 3.0.0) whatever the type. Use it when existing data, links or settings stop working, not just because a change is big.

**Scope** (optional) is the part of the app, in lowercase: `auth`, `profile`, `projects`, `tasks`, `home`, `sharing`, `labels`, `calendar`, `settings`, `offline`, `rules`, `web`, `android`, `ios`, `macos`, `windows`, `deps`. It shows in bold in the changelog.

**The summary** is the changelog line, so write it for someone who uses the app:

- Say what changes for the user, in the imperative ("add", not "added" or "adds"), starting in lowercase: `feat(tasks): add quick add to the Tasks page`.
- Up to about 72 characters, with no full stop at the end.
- One change per commit. If the summary needs "and", it's probably two commits.

| Instead of | Write |
|---|---|
| `Fixed bug` | `fix(offline): keep edits made while offline after a reload` |
| `feat: update TaskCard widget` | `feat(tasks): show the checklist progress on each task row` |
| `chore: misc changes` | separate commits, each with its own type |
| `feat: Add themes.` | `feat(settings): add six colour themes` |

**The body** says *why*, which the diff can't. For example: what was broken and how it showed, or why this approach and not the obvious one. Wrap it at 72 columns.

**Footers** go after a blank line: `BREAKING CHANGE: <what breaks and what to do>`, `Refs: #42` or `Fixes: #42` (GitHub closes the issue on merge), `Co-authored-by: Name <email>`, and `Release-As: 3.0.0` to choose the next version (the Release workflow's Run workflow button adds that for you).

**When the check fails:** `git commit --amend` fixes the last message. For older ones, `git rebase -i main`, mark them `reword`, then `git push --force-with-lease`.

#### The changelog

[`CHANGELOG.md`](CHANGELOG.md) is written by release-please, from the `feat`, `fix`, `perf` and `revert` commits, when it prepares a release PR. Don't edit the release PR or the newest section by hand: release-please rewrites its branch on every run. To change what a release will say:

- **Before it's merged:** reword the commits on your branch (`git rebase -i`), since they're the source.
- **Already on `main`, not released yet:** for a PR that was **squash-merged**, edit that PR's description and add the corrected messages. release-please uses them on its next run instead of the commit:
  ```
  BEGIN_COMMIT_OVERRIDE
  feat(tasks): add quick add to the Tasks page
  fix(tasks): keep the quick add text after an error
  END_COMMIT_OVERRIDE
  ```
  This doesn't work for merge commits, because release-please can't tell which of the PR's commits to replace. For those, fix the wording after the release.
- **After release:** edit `CHANGELOG.md` and the GitHub Release notes in a normal `docs:` PR. release-please only ever adds new sections at the top, so older ones stay as you leave them.

The sections for 1.0.0 to 2.1.0 were written by hand when release-please was set up, from the history behind each tag.

---

## 9. Building for each platform

| Platform | Run in development | Release build | Needs |
|---|---|---|---|
| Web | `flutter run -d chrome` | `flutter build web` (add `--wasm` for WebAssembly, which is faster) | Chrome |
| Android | `flutter run -d <device>` | `flutter build appbundle` | Android Studio + SDK, emulator or phone |
| iOS | `flutter run -d <iPhone>` | `flutter build ipa` | **A Mac** with Xcode |
| macOS | `flutter run -d macos` | `flutter build macos` | **A Mac** with Xcode |
| Windows | `flutter run -d windows` | `flutter build windows` | Visual Studio "Desktop development with C++" + Windows **Developer Mode** |

`flutter devices` lists what's available, and `flutter doctor` tells you what's missing.

Hot reload: while `flutter run` is running, press `r` to reload code changes in under a second while keeping app state, and `R` for a full restart.

### Releasing on Android

`flutter run` installs a **debug** build: slow, big, and signed with a key every Android SDK has. A phone or the Play Store wants a **release** build signed with a key that's yours. The project is set up so that the key is the only missing piece.

1. **Make the upload key**, once. Keep the file and its password somewhere safe and out of the project; without them you can't publish updates.
   ```
   keytool -genkey -v -keystore %USERPROFILE%\upload-keystore.jks -keyalg RSA -storetype JKS -keysize 2048 -validity 10000 -alias upload
   ```
   (`keytool` comes with Java: Android Studio's is in its `jbr\bin` folder.)
2. **Tell the build where it is**, in a new file `android/key.properties`. It's in `.gitignore`: it holds passwords.
   ```properties
   storePassword=<the password you chose>
   keyPassword=<the same>
   keyAlias=upload
   storeFile=C:/Users/you/upload-keystore.jks
   ```
   Use forward slashes in the path. In this kind of file a backslash starts an escape, so `C:\Users\...` silently becomes something else and the build fails.
3. **Build.** `flutter build appbundle` for the Play Store (an `.aab`), or `flutter build apk --release` for a file you can install directly.

`android/app/build.gradle.kts` reads `key.properties` if it exists and signs with that key. If it doesn't, release builds are signed with the debug key, so `flutter run --release` still works on any machine, but the Play Store refuses such a build.

Each upload needs a higher **version code** than the last. Release builds get the number of commits as their version code (see 8, "Releases"), so it always goes up. A local build has version code 1 unless you pass `--build-number`.

Two things that only show up in release builds:

- **The code is shrunk** (unused classes are removed), which is where apps using Firebase tend to break. Taskly's release build has been tried: signing in, reading and writing.
- **Plain `http://` is blocked.** That's what you want in production, where everything is `https://`, but the Firebase emulators speak plain HTTP, so a release build can't use them: signing in fails with "Something went wrong", and the device log says `Cleartext HTTP traffic to 10.0.2.2 not permitted`. Debug builds allow it (`android/app/src/debug/AndroidManifest.xml`). To try a release build against the emulators, add `android:usesCleartextTraffic="true"` to `<application>` in the main manifest for the test, and take it out again.

### Installing the app, and updating it

On the web, Taskly is a **PWA** (progressive web app): a site the browser can install like an app, and that opens without a connection. Two files make it one.

**`web/manifest.json`** tells the browser the app's name, icons and colours. With it, Chrome and Edge offer to install the site. That offer arrives as an event, possibly before Flutter has loaded, so a few lines in `web/index.html` keep it, and the account menu shows "Install app" while there is one.

**`web/sw.js`** is a **service worker**: a script the browser runs *between* the page and the network, even when no tab is open. Ours answers the app's requests from a cache it keeps on the device. Flutter used to generate one; it no longer does, and its docs say to write your own. What it does:

```
 page asks for /projects/abc          worker                      network
 ───────────────────────────►  "that's the app" ──► cache "taskly-app": index.html
 page asks for main.dart.js    ──────────────────►  cache "taskly-app"
 page asks for a font          ──────────────────►  cache "taskly-libraries"
 page talks to Firestore       "not mine" ─────────────────────────────►
```

- **Everything a running page gets comes from one cache**, `taskly-app`, so the files always belong to the same version. A page that got a new `index.html` with an old `main.dart.js` is the classic way these break.
- **Finding an update needs no version number.** When a page asks (a few seconds after it opens, and when you return to a tab that's been open half an hour), the worker fetches the four core files and compares them, byte for byte, with what it has. If they differ it stores the new set in a second cache, `taskly-next`, and tells every open tab. The comparison costs four small "not changed" answers from the server.
- **Switching is the user's choice.** The tabs show "A new version of Taskly is ready" with Reload (`core/widgets/update_banner.dart`). Reload asks the worker to move `taskly-next` into `taskly-app`, and the worker tells that tab to reload. Other tabs keep running until they're reloaded too. If nobody presses it, the switch happens the next time the app is opened with no other tab on the old version.
- **Firebase is left alone.** Requests to Firestore and Auth go straight to the network; their offline behaviour is Firestore's own (section 11). So are the paths under `/__/`, which Firebase Hosting uses for signing in with Google.

The Dart side is `core/data/web_app.dart`: a `WebApp` with `updateReady`, `canInstall`, `applyUpdate()` and `install()`. On every platform but the web it's an object where nothing ever happens. In a browser, a **conditional import** swaps in `web_app_browser.dart`, the only file that touches browser APIs:

```dart
import 'web_app_none.dart' if (dart.library.js_interop) 'web_app_browser.dart';
```

Tests use neither: `pumpApp(webApp: ...)` passes a fake that plays the browser.

Things that will save you an afternoon:

- **`flutter run` never uses the worker.** It's only registered in release builds, because a worker answering from its cache would hide every code change. A release build served on `localhost` doesn't use it either, unless you ask in the browser's console: `localStorage.setItem('taskly.serviceWorker', 'on')`, then reload. To try a whole update: `flutter build web`, serve `build/web` (`python -m http.server --directory build/web`), opt in, then build again and watch the banner appear.
- **`web/flutter_bootstrap.js` exists to *not* do something.** Flutter's default still registers `flutter_service_worker.js`, a leftover that only unregisters itself. Two workers can't share a site, and that one would evict ours, so our bootstrap loads Flutter without it.
- **A broken worker is fixed by deploying a fixed one.** The browser re-fetches `sw.js` itself on every visit, bypassing the worker, and replaces it when the bytes differ. The caches stay, so a new worker doesn't mean a new app version. To get rid of it entirely on your own machine: DevTools → Application → Service workers → Unregister, then Storage → Clear site data.
- **Each deploy is an update,** even one that changed nothing you can see: the compiled files differ. And since the comparison happens against whatever the server sends, a host that serves a half-finished deploy could be mistaken for a version. A missing file is ignored and tried again later; GitHub Pages and Firebase Hosting both switch versions in one step.
- **Safari and Firefox** don't offer installation the way Chrome does, so the menu item never appears there. The worker and the update banner are standard and should work, but have only been tried in Chrome.

---

## 10. Recipe: adding a new feature

This is the pattern every Phase 3 rewrite follows. Using "projects" as the example:

1. **Domain model:** `features/projects/domain/project.dart`. An immutable class with `final` fields, `==`/`hashCode`, and enums instead of strings (`Priority.high`, not `"High"`).
2. **Repository:** `features/projects/data/project_repository.dart`. The *only* file that imports `cloud_firestore` for projects. It converts Firestore documents into `Project`s and back, and exposes methods like `watchProjects()`, `create()`, `update()` and `delete()`.
3. **Providers:** next to the repository. For example `projectRepositoryProvider`, and `projectsProvider` as a `StreamProvider<List<Project>>`.
4. **Presentation:** `features/projects/presentation/`. The page `ref.watch`es the providers and `switch`es on `AsyncValue` for loading, error, empty and data states. It uses `core/widgets` and theme tokens, never raw colours.
5. **Route:** add the path to `Routes` and a `GoRoute` in `router.dart`, wrapped in `PageTitle('…')` so the browser tab is named. Nested paths like `/projects/:id` go under the projects branch.
6. **Tests:** repository tests with `fake_cloud_firestore`, and widget tests with `pumpApp` plus an overridden repository provider.
7. **Run the checks** (`dart format`, `flutter analyze`, `flutter test`), then open a PR.

---

## 11. Firestore primer (read before Phase 2)

Firestore works very differently from the SQL databases most courses teach. v1's sharing bugs came from treating it like one, so these ideas are worth understanding before we design the schema.

### Documents and collections

- A **document** is a small JSON-like map of fields (strings, numbers, booleans, timestamps, arrays, maps), up to 1 MiB.
- A **collection** is a set of documents. Documents can hold **subcollections**, so paths alternate: `projects/{projectId}/tasks/{taskId}`.
- There's no fixed schema. Two documents in the same collection can have different fields, so our Dart models are what keep the shape consistent.

### Design for your queries, not your entities

Firestore has **no joins**. A query reads from one collection (or one collection group) and filters on fields in those documents. So you design the data around the screens you need to render, and duplicate small bits of data when that saves a lookup (*denormalisation*).

Example from the Phase 2 schema in the roadmap: every project stores `memberIds: [uid, uid, …]`. "Show me my projects", whether owned or shared, is then a single query:

```dart
projects.where('memberIds', arrayContains: uid)
```

v1 kept shared projects in a separate `SharedProjects` collection matched on free-text usernames. That needed extra reads, broke when a name changed, and couldn't be secured by rules.

### Security rules

Rules run on Google's servers for every read and write, and nothing in the app can bypass them. They live in `firestore.rules` (added in Phase 2):

```
match /projects/{projectId} {
  allow read: if request.auth != null
              && request.auth.uid in resource.data.memberIds;
}
```

Two things surprise almost everyone:

- **Rules are not filters.** `projects.get()` (all projects) is *rejected*, even if you're allowed to read some of them. Firestore refuses any query that *could* return a document you can't read. Your query must include the same condition as the rule, which is exactly what the `arrayContains: uid` query above does.
- **Rules can read other documents** with `get()` and `exists()`, for example "you may edit a task if you're a member of its parent project". Each lookup counts as a billed read, so keep them few.

A third surprise, found by testing on a device: **writes can arrive twice.** If the server applies a write but the acknowledgement is lost (a flaky network, or the emulator dropping a connection), the SDK sends it again. For a delete, the second attempt finds no document, so `resource` is `null` and a rule like `resource.data.ownerId == uid()` fails. The SDK then treats the delete as rejected and rolls back its local copy, and the app shows a project that no longer exists. That's why every `allow delete` in our rules starts with `isAlreadyDeleted()`: deleting something that isn't there changes nothing, so it's always allowed.

### Subcollections are not deleted with their parent

Deleting `projects/abc` does **not** delete `projects/abc/tasks/*`. The orphaned tasks stay, invisible but still stored. `ProjectRepository.deleteProject()` fetches the tasks once and deletes them in batches of up to 500 (Firestore's limit per batch), then deletes the project. The order matters: the rules check the parent project to decide who may delete a task, so once the project is gone nobody can. A Cloud Function could do this on the server instead, but that needs the paid plan.

The same goes one level down: a task's comments live in `projects/abc/tasks/t1/activity/*`, so `TaskRepository.deleteTask()` deletes those with the task, and `deleteProject()` collects them for every task.

### Writing two documents together

A project task has an **activity log**: one small document per comment or change, in the task's `activity` subcollection. "Alex moved this to In progress" is only worth showing if it's true, so the repository never writes the change and its log entry separately. Both go in one `WriteBatch`, which Firestore applies completely or not at all (offline too: the batch waits and is sent as one).

```dart
final batch = _db.batch()
  ..update(_doc(task), {'status': status.name, ...});
_log(batch, task.projectId, task.id, {ActivityKind.status: status.name});
return batch.commit();
```

The rules see the batch as a whole. `existsAfter(...)` asks "will this document exist once the batch is done?", which is how an entry is refused for a task that doesn't exist, yet allowed in the very batch that creates the task. What the rules *can't* check is that a logged change matches what really changed, so they guarantee less: an entry is always in the caller's own name, with the server's time, and is never edited afterwards.

Each entry stores its author's name next to their ID. That's **denormalising**: copying data to where it's read, instead of looking it up. The cost is that renaming yourself doesn't rename your old comments. The gain is one read instead of one per author, and a name that survives the author leaving the project or deleting their account.

### Real-time listeners

`.snapshots()` returns a `Stream` that emits every time the result changes, on any device. A `StreamProvider` turns it into an `AsyncValue`, and Riverpod cancels the subscription when nobody's watching any more. v1 attached listeners by hand and never cancelled them (the roadmap's "endless delete listener" bug).

Firestore also keeps a local cache, so the app can show data offline and queue writes until it reconnects.

### Working offline

Three things make the app usable without a connection:

1. **The data is on the device.** Phones cache by default. Browsers don't, so `main()` calls `keepDataOnDevice()` before anything else touches Firestore: `Settings(persistenceEnabled: true, webPersistentTabManager: WebPersistentMultipleTabManager())`. The tab manager lets several tabs share one copy; without it only the first tab gets the cache.
2. **Writes don't wait for a server that isn't there.** A Firestore write is saved locally and shown at once, but the `Future` it returns only completes when the *server* has it. Offline, `await doc.set(...)` never returns, and a form waiting on it spins until the connection is back. So every repository takes an `AwaitWrite` and wraps its writes in it: `await _saved(batch.commit())`. In the app that's `Connection.sentOrQueued` (`core/data/connection.dart`), which waits while online and returns immediately offline, or when the connection drops mid-wait. In tests it defaults to plain waiting.
3. **The user is told.** `OfflineBanner` in the shell listens to the same `Connection`.

Limits worth knowing:

- `connectivity_plus` reports whether there's a *network*, not whether the internet is reachable. On a Wi-Fi with a login page the app thinks it's online and waits, as it did before.
- A write queued offline can still be refused by the rules once it's sent. Nobody is waiting for that answer by then; Firestore undoes the change locally. Fine for a to-do app, not for a bank.
- Auth needs a connection. You stay signed in offline, but can't sign in.
- The copy in the browser stays after signing out. Queries only return what matches the signed-in user, but on a shared computer the data is still on disk. Clearing it means `terminate()` then `clearPersistence()` and rebuilding every provider that holds the Firestore instance, which isn't done here.
- Tests override `connectivityProvider` with a plain stream (`pumpApp(online: ...)`): the real plugin needs a device.

### Timestamps

Use `FieldValue.serverTimestamp()` for `createdAt` and `updatedAt`, not `DateTime.now()`. Device clocks are often wrong, and a rule can check that the client didn't fake the value.

A **due date** is different: it's a calendar day, not a moment. A `Timestamp` is always a moment, so "due Friday" is stored as midnight UTC on Friday (`dueDateToFirestore` in [`task_firestore.dart`](lib/features/tasks/data/task_firestore.dart)) and read back by taking that UTC date's year, month and day. Storing local midnight instead would make the task due on Thursday for someone further west. Comparisons ("overdue", "in 3 days") use `daysUntil` in [`due_date.dart`](lib/features/tasks/domain/due_date.dart), which counts calendar days, so a daylight-saving change can't make a day 23 hours long.

A task also has **`completedAt`**, a server timestamp like `updatedAt`, set when the status becomes Complete and set back to null when the task is reopened (`_completedAt` in [`task_repository.dart`](lib/features/tasks/data/task_repository.dart)). `updatedAt` can't stand in for it: renaming a task finished last month would make it look finished today. The rules keep the two in step, allowing `completedAt` only while the status is `complete`, so every write that changes the status has to write `completedAt` too. Home's "done in the last 7 days" counts by the local calendar day of that moment ([`task_stats.dart`](lib/features/tasks/domain/task_stats.dart)).

### Lists inside a document

A task's **checklist** is a list of `{text, done}` maps in the task document itself, not a subcollection. It's small, it's only ever shown with its task, and one document means one read, one listener and no extra rules. The costs: the whole list is rewritten on every change (two people editing the same checklist at once: the last save wins), and a document can't grow past 1 MB, so the rules cap the list at 50 items. Something that grows without limit or is queried on its own belongs in a subcollection, which is where a task's comments are.

### Labels

A task's **labels** are another list inside it: `{name, color}` maps, the colour by name (`blue`), so the theme decides the shade ([`label_colors.dart`](lib/app/theme/label_colors.dart)). There's no `labels` collection. The labels of a project are simply the ones its tasks use (`labelsInUse` in [`task_label.dart`](lib/features/tasks/domain/task_label.dart)), and two with the same name, ignoring case, are the same label.

That keeps a task readable in one read, works the same for personal tasks, and needs no rules beyond "a list of at most 10". The cost is renaming: a label's name and colour are copied onto every task that has it, so renaming, recolouring or deleting one rewrites all those tasks (`editLabel` in [`task_repository.dart`](lib/features/tasks/data/task_repository.dart)), in batches of 500. That's fine for a project's worth of tasks; a team with tens of thousands would want a label collection and IDs on the tasks instead.

### Recurring tasks

A repeating task isn't one task with a list of dates. Each time is its own task document, and completing one adds the next (`setStatus` and `updateDetails` in [`task_repository.dart`](lib/features/tasks/data/task_repository.dart)). That way everything else keeps working without knowing about repetition: the next one has its own comments, checklist, status and due date, and lists, the calendar, stats and export see ordinary tasks. The date logic is in [`task_repeat.dart`](lib/features/tasks/domain/task_repeat.dart).

Three things make it safe:

- **One batch.** The completion and the new task are written together, or neither is.
- **The schedule moves.** The batch takes `repeat` off the completed task and puts it on the new one. Unticking and ticking the old task again adds nothing, and two devices completing it at once can't both start a new series from it.
- **Viewers.** A viewer can't normally create tasks. The rules make one exception, `isNextInSeries` in [`firestore.rules`](firestore.rules): a new task with `repeatedFrom` pointing at a task that was assigned to them and repeating before this write (`get`), and is complete without a schedule after it (`getAfter`). The new task must be a copy of it, still assigned to them and not started. The rules can't compare checklists item by item, so only the number of items has to match. Labels are compared whole (`==` works on lists), so they must be the same.

`repeatedFrom` is written only for that check; the app never reads it.

### Indexes

Single-field queries work automatically. A query that filters on one field and sorts by another needs a **composite index**. The first time you run one, Firestore throws an error containing a link that creates the index. We'll also record them in `firestore.indexes.json` so they're deployed from the repo.

**The emulator doesn't check indexes.** A query that needs a missing index works locally and fails in production. So whenever a query adds a `where` on one field and an `orderBy` on another, add the index to `firestore.indexes.json` in the same commit. For example, "tasks assigned to me in this project, in list order" (`assigneeId ==`, `orderBy('order')`) has its own entry.

**Why not one query for all my assigned tasks?** A *collection-group* query (`collectionGroup('tasks').where('assigneeId', '==', uid)`) reads every `tasks` collection at once. But the rules can only allow a query when every possible result passes, and "is a member of the project in this document's path" can't be checked that way. Someone who left a project and still has tasks assigned there would see them. So the Tasks page asks each of your projects separately: a few more listeners, and rules that stay simple.

### Cost

Firestore bills per document **read, write and delete**, not per query or per megabyte. A listener is charged for each document that changes. The free tier (50,000 reads, 20,000 writes and 20,000 deletes per day) is plenty for Taskly, but a screen that loads 500 documents to show 10 adds up fast. Paginate and limit queries.

### The Emulator Suite

The Firebase CLI can run Auth and Firestore on your machine, with a web UI at http://localhost:4000 to browse data and users. You can wipe and re-seed data freely, test security rules, and never touch real users' data during development.

**Requirements:** Java 21 or newer (the Firestore emulator is a Java program). Your default Java is 17, so use the JDK bundled with Android Studio for emulator commands:

```powershell
# PowerShell, once per terminal
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
```

**Terminal 1**, start the emulators (ports come from `firebase.json`):

```powershell
firebase emulators:start --only auth,firestore
# add --import=emulator-data --export-on-exit to keep data between runs
```

**Terminal 2**, run the app against them:

```powershell
flutter run -d emulator-5554 --dart-define=USE_FIREBASE_EMULATORS=true
```

`--dart-define` sets a compile-time constant. `lib/core/data/firebase_emulators.dart` reads it with `bool.fromEnvironment`, and `main.dart` calls `connectToFirebaseEmulators()` right after `Firebase.initializeApp`, before anything else touches Firebase. Without the flag, the app uses the real project.

**How the Android emulator reaches your PC.** Inside the Android emulator, `localhost` means the emulator itself. The host computer is `10.0.2.2`, and FlutterFire translates `localhost` to it automatically. For a physical phone, add `--dart-define=FIREBASE_EMULATOR_HOST=<your PC's LAN IP>` and start the emulators with `host: 0.0.0.0` in `firebase.json`. The emulators speak plain HTTP, which Android blocks by default, so `android/app/src/debug/AndroidManifest.xml` allows it for debug builds only.

The rules tests use the project ID `demo-taskly`. Any ID starting with `demo-` tells the Firebase tools there is no real project behind it, so a mistake can't reach production.

### Deploying the rules

The rules in the repo do nothing until they're deployed:

```powershell
firebase login                      # once
firebase deploy --only firestore    # rules + indexes to taskly-9ef7d
```

Always run the rules tests first. The Firebase console also has a "Rules Playground" for one-off checks, but the tests are the source of truth.

---

## 12. Debugging and troubleshooting

### Tools

- **Flutter DevTools.** `flutter run` prints a DevTools link, and VS Code and Android Studio can open it from the debug toolbar. The **Widget Inspector** shows the widget tree and why something is sized the way it is. **Performance** shows janky frames, and **Network** shows HTTP traffic.
- **Hot reload vs hot restart.** Hot reload (`r`) keeps app state but doesn't re-run `main()` or re-initialise top-level variables, which includes our provider declarations. If a change "doesn't show up", try hot restart (`R`).
- **Logging.** Use `debugPrint` or `dart:developer`'s `log`, not `print` (the linter flags `print`). Riverpod's `ProviderObserver` can log every provider change if you need to see state flow.

### Problems you're likely to hit

| Symptom | Cause | Fix |
|---|---|---|
| `Building with plugins requires symlink support` | Windows blocks the symlinks Flutter makes for plugins | Turn on Developer Mode: `start ms-settings:developers` |
| `--base-href` turns into `C:/Program Files/Git/…` | Git Bash rewrites path-like arguments | Use PowerShell, or `MSYS_NO_PATHCONV=1` in Git Bash |
| `UnsupportedError: DefaultFirebaseOptions have not been configured for …` | That platform isn't in `firebase_options.dart` (we skip Linux) | Run `flutterfire configure` including that platform |
| Blank white page on GitHub Pages, 404s for `main.dart.js` | Wrong `--base-href` | It must match the repo name, with slashes on both sides |
| `[cloud_firestore/permission-denied]` | A security rule rejected the request, often a query without the matching `where` | Check the rules, and check the query includes the rule's condition |
| `The query requires an index` | Composite query without an index | Follow the link in the error, then add it to `firestore.indexes.json` |
| CI fails at the format step | Code wasn't formatted | `dart format lib test`, then commit |
| A widget test times out in `pumpAndSettle` | Something animates forever (`Skeleton`, a spinner), so it never "settles" | Use `tester.pump(const Duration(...))` instead |
| Odd build errors after upgrading packages or Flutter | Stale build cache | `flutter clean && flutter pub get` |
| `firebase-tools no longer supports Java version before 21` | Default `JAVA_HOME` is JDK 17 | Point `JAVA_HOME` at Android Studio's `jbr` folder for that terminal (section 11) |
| Android build: `Could not close incremental caches … compileDebugKotlin` | Kotlin's incremental cache can't handle the project (`D:`) and pub cache (`C:`) being on different drives | Already fixed: `kotlin.incremental=false` in `android/gradle.properties` |
| `Could not start Firestore Emulator, port taken` | An earlier emulator is still running (closing the terminal window doesn't always stop the Java process) | Stop emulators with Ctrl+C. Otherwise find the process with `netstat -ano \| findstr :8080` and end it in Task Manager |
| "Couldn't load your tasks." in a browser but not on a phone; the console says `Expandos are not allowed on … null` | On the web, asking a top-level collection for its `parent` throws inside the Firestore plugin (cloud_firestore_web 5.7), where other platforms return null | Already fixed: a task's project comes from its path (`projectIdFromTaskPath`), not from `reference.parent.parent`. Don't call `.parent` on a collection that might be top-level |
| "That way of signing in isn't enabled for this app yet." after Continue with Google | The Google provider is off in the Firebase console | Section 7, "Turning on Google sign-in" |
| A form's Save button spins for ever with no connection | A repository write that isn't wrapped in `_saved(...)`, so it waits for the server | Wrap it (section 11, "Working offline") |
| Lists flash "nothing yet" when the app starts, then fill in | Something reads the user from `authStateProvider`'s `.value`, which is null while the stream is still loading | Read `currentUserProvider` instead (section 5) |
| Running with the emulators in a browser: you're signed out, a seeded login is "incorrect", and there's no red "Running in emulator mode" strip at the bottom | A new tab that still has a saved emulator session. The auth plugin checks that session against the *real* project before `main()` can point it at the emulator, and then quietly ignores the request to switch. Until the page is reloaded, sign-in and sign-up in that tab go to production | Reload the tab once (the plugin remembers the emulator per tab after the first try). Don't sign up while the red strip is missing |
| The web app shows an old version after a deploy | That's the service worker doing its job: the page comes from the copy on the device until the update is applied | Wait for the "new version" banner, or close every Taskly tab and reopen. To check what's there: DevTools → Application → Cache storage (section 9) |
| A release build on `localhost` never shows the update banner | The service worker is off on localhost unless asked for | `localStorage.setItem('taskly.serviceWorker', 'on')` in the console, reload (section 9) |
| A release build on Android can't sign in when run with the emulators; the log says `Cleartext HTTP traffic to 10.0.2.2 not permitted` | Release builds only allow `https://`, and the emulators are plain HTTP | Expected. Use a debug build with the emulators (section 9, "Releasing on Android") |
| An exported spreadsheet shows `'=…` or `'-…` with an apostrophe in front | On purpose: a cell that starts with `=`, `+`, `-` or `@` is run as a formula by spreadsheet programs, and task titles are typed by other people | Nothing. See `_csvCell` in `my_tasks/domain/task_export.dart` |
| App on the emulator can't reach the Firebase emulators | Emulators not running, or the app was started without the flag | Start them first; run with `--dart-define=USE_FIREBASE_EMULATORS=true` |

---

## 13. Command cheat sheet

```bash
# Everyday
flutter run -d chrome                 # run the web app with hot reload
flutter test                          # run all tests
flutter test test/app/router_test.dart  # run one file
dart format lib test                  # format code (CI fails if you skip this)
flutter analyze                       # lints and type errors

# Run exactly what CI runs
dart format --output=none --set-exit-if-changed lib test integration_test test_driver && flutter analyze && flutter test

# Dependencies
flutter pub get                       # install what's in pubspec.lock
flutter pub add <package>             # add a dependency
flutter pub add --dev <package>       # add a dev/test-only dependency
flutter pub outdated                  # see what can be upgraded
flutter pub upgrade                   # upgrade within pubspec.yaml constraints

# Builds
flutter build web --release
flutter build appbundle               # Android (Play Store)

# Troubleshooting
flutter doctor -v                     # what's installed or missing
flutter clean && flutter pub get      # "have you tried turning it off and on again"

# Firebase
flutterfire configure                 # (re)generate lib/firebase_options.dart
firebase login:list                   # which Google account the CLI uses
firebase emulators:start --only auth,firestore      # local Firebase (needs Java 21+)
flutter run --dart-define=USE_FIREBASE_EMULATORS=true   # app → local Firebase
firebase deploy --only firestore      # publish rules + indexes

# Integration test (emulators running; see section 6 for Chrome)
flutter test integration_test -d emulator-5554 --dart-define=USE_FIREBASE_EMULATORS=true

# Security rules tests (in rules_test/)
npm ci                                # first time, or after package-lock.json changes
npm test                              # start emulator, run tests, stop it
```

`pubspec.yaml` says what you *want* (`go_router: ^18.0.1` means "18.0.1 or newer, but below 19"). `pubspec.lock` records exactly what you *got*. Apps commit the lock file so every machine and CI builds with identical versions.

---

## 14. Glossary

| Term | Meaning |
|---|---|
| **Widget** | An immutable description of part of the UI. Flutter rebuilds them cheaply and often. |
| **`const`** | Created at compile time and shared, so rebuilds reuse it for free. |
| **Null safety** | Types don't allow `null` unless marked with `?`. The compiler catches null errors. |
| **Provider (Riverpod)** | A declared, cached, lazily created value that widgets and other providers can depend on. |
| **`AsyncValue`** | Loading, data or error: the result of async work, as one value. |
| **Repository** | A class that hides where data comes from (Firebase) behind simple methods returning domain models. |
| **Domain model** | A plain Dart class describing a business concept (`AppUser`, `Project`), with no framework code. |
| **Dependency injection** | Passing dependencies in (via providers or constructors) instead of creating them inside, so they can be swapped, for example in tests. |
| **Fake** | A simple working test implementation of a dependency (like `FakeAuthRepository`). |
| **Redirect / guard** | Router logic that sends users elsewhere based on state (like sign-in). |
| **Deep link** | A URL straight to an inner page, such as `/projects/123`. |
| **Shell route** | A route that wraps child pages in shared UI (our navigation bar, rail or drawer). |
| **Breakpoint** | A window width at which the layout changes. |
| **Design token** | A named design value (`AppSpacing.md`) used instead of a raw number. |
| **Open redirect** | A vulnerability where a URL parameter sends users to an attacker's site. |
| **CI / CD** | Continuous Integration (auto-check every change) / Continuous Deployment (auto-ship passing changes). |
| **Workflow / job / step** | GitHub Actions terms: a workflow file contains jobs (separate machines), and jobs contain steps (commands). |
| **Artifact** | A file bundle produced by one CI step and consumed by another (our built website). |
| **Base href** | The URL path the web app is served under (`/taskly-flutter/`). |
| **SPA** | Single-page application. One `index.html`, with the app handling every URL itself. |
| **Security rules** | Firestore's server-side access control. The real security boundary for our data. |
| **Document / collection / subcollection** | Firestore's storage units: a map of fields, a set of documents, and a collection nested under a document. |
| **Denormalisation** | Deliberately duplicating data (like `memberIds` on a project) so a screen needs one query instead of several. |
| **Composite index** | A Firestore index over several fields, needed for queries that filter and sort on different fields. |
| **Emulator Suite** | Local copies of Firebase services for development and tests. |
| **Hot reload / hot restart** | Swap in code changes keeping app state (`r`), or restart the app from `main()` (`R`). |
| **App Check** | A Firebase feature that verifies requests come from your genuine app. |
| **Tag** | A permanent named pointer to a commit (`v1-internship`). |

---

## 15. Where to learn more

Official sources, in roughly the order you'll need them:

- **Dart language tour:** https://dart.dev/language (null safety, records, patterns)
- **Flutter docs:** https://docs.flutter.dev. Start with "Layouts" and "Adaptive and responsive design".
- **Flutter app architecture guide:** https://docs.flutter.dev/app-architecture. This is where the `domain/data/presentation` layering comes from.
- **Riverpod:** https://riverpod.dev. Read "Essentials" first.
- **go_router:** https://pub.dev/packages/go_router. Look at the examples tab, especially `StatefulShellRoute` and redirection.
- **Material 3:** https://m3.material.io (design) and the "Material 3" section of the Flutter docs.
- **Firebase for Flutter:** https://firebase.google.com/docs/flutter/setup
- **Firestore data modelling and security rules:** https://firebase.google.com/docs/firestore/manage-data/structure-data and https://firebase.google.com/docs/firestore/security/get-started. Essential reading before Phase 2.
- **Flutter testing:** https://docs.flutter.dev/testing/overview
- **GitHub Actions:** https://docs.github.com/actions

**Suggested learning path:** Dart null safety and records → Flutter layouts → Riverpod essentials → go_router redirects → Firestore data modelling and security rules → widget testing. Then read the code files in the order of [section 3](#3-what-happens-when-the-app-starts): `main.dart` → `app.dart` → `router.dart` → `app_shell.dart` → a page → its test.
