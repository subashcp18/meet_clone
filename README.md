<div align="center">

<img src="assets/icon/icon.png" width="96" height="96" alt="Meet Clone app icon" />

# Meet Clone

**Video meetings, anywhere**

A full-stack Google Meet clone built with Flutter, Riverpod, Supabase, and LiveKit WebRTC featuring Google Sign-In, QR invite sharing, real-time waiting rooms, adaptive HD calls, in-call chat, and host moderation.

[![Flutter](https://img.shields.io/badge/Flutter-3.35.4-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.9.2-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![LiveKit](https://img.shields.io/badge/LiveKit-2.6.4-000000)](https://livekit.io)
[![Supabase](https://img.shields.io/badge/Supabase-2.18.3-3ECF8E?logo=supabase&logoColor=white)](https://supabase.com)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS-lightgrey)](#getting-started)
[![License](https://img.shields.io/badge/License-All%20Rights%20Reserved-red)](LICENSE)

[Screenshots](#screenshots) · [Architecture](#architecture) · [Getting Started](#getting-started) · [Download APK](https://github.com/subashcp18/meet_clone/releases/latest)

</div>

---

## Demo

<div align="center">
  <img src="docs/demo.gif" width="300" alt="Meet Clone app walkthrough" />
</div>

## Screenshots

<table>
  <tr>
    <td align="center">
      <img src="docs/screenshots/login_screen.png" width="200" alt="Login screen" /><br />
      <sub><b>Login</b></sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/home_screen.png" width="200" alt="Home screen" /><br />
      <sub><b>Home</b></sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/menu_screen.png" width="200" alt="Home navigation drawer" /><br />
      <sub><b>Navigation Drawer</b></sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/new_meet_screen.png" width="200" alt="New meeting sheet" /><br />
      <sub><b>New Meeting Sheet</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/screenshots/code_screen.png" width="200" alt="Join with code screen" /><br />
      <sub><b>Join with Code</b></sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/lobby_screen.png" width="200" alt="Pre-join lobby screen" /><br />
      <sub><b>Pre-Join Lobby</b></sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/call_screen.png" width="200" alt="In-call screen" /><br />
      <sub><b>In-Call Grid</b></sub>
    </td>
    <td align="center">
      <img src="docs/screenshots/settings_screen.png" width="200" alt="Settings screen" /><br />
      <sub><b>Settings</b></sub>
    </td>
  </tr>
</table>

---

## Features

### Authentication & Account
- **Google-Only Native Sign-In**: Authenticates via `google_sign_in` ID tokens exchanged with Supabase Auth (`signInWithIdToken`) and automatically syncs user metadata (`full_name`, `avatar_url`) into Postgres `profiles`.
- **Session Restore & Account Switcher**: Persistent session handling on startup, Google account popup on Home, and clear account details in Settings.

### Meetings, Invites & QR Codes
- **Instant & Scheduled Meetings**: Create instant `xxx-xxxx-xxx` meeting codes, schedule upcoming meetings (`ScheduleMeetingScreen`), and view recent/open meetings on Home.
- **QR Code Sharing & Scanning**: Generate and share meeting QR codes (`meetclone://join/<code>`) via `qr_flutter` and `share_plus`, or scan QR invites (`mobile_scanner`) with automatic code normalization.
- **Pre-Join Lobby & Waiting Room**: Preview camera and microphone, choose audio output route, share the meeting code or QR, and wait for host approval with live Realtime updates (`waiting`, `admitted`, `denied`).

### In-Call Experience
- **HD WebRTC Video & Audio**: Connects to LiveKit with 720p (`1280x720`, 30 fps `h720_169`) camera capture, 3-layer simulcast (`h180_169`, `h360_169`, `h720_169`), `adaptiveStream`, `dynacast`, and Opus audio (`presetMusic`, DTX, RED, AEC, noise suppression, AGC, high-pass filter).
- **Adaptive Grid & Self-View**: Responsive tile grid, tap-to-pin focus tile, active-speaker highlight, draggable Picture-in-Picture local preview, and camera flip (with front-camera mirroring).
- **Real-Time In-Call Chat**: Supabase Realtime `chat_messages` stream with client-side deduplication and an unread message counter badge on the call bar Chat button.
- **Sound Effects, Haptics & Lifecycle**: Preloaded low-latency audio cues (`audioplayers`) and `HapticFeedback` for participant join/leave and waiting-room requests, `wakelock_plus` during calls, and automatic camera pause when backgrounded.

### Host Moderation & Lifecycle
- **Server-Verified Host Controls**: Admit individual guests or admit all (`admit_all_waiting`), deny requests, mute participants remotely via the `livekit-moderation` Edge Function (`muted_by_host_at` synced to the guest with feedback), remove participants, or end the meeting for everyone.
- **Automated Cleanup**: Postgres scheduled jobs (`pg_cron`) prune stale admitted participants (90s heartbeat timeout), expire unanswered waiting-room requests (10m), end inactive meetings (24h), and purge old records after 7 days.

### UI, Navigation & Mock Mode
- **Theme & Transitions**: Light, Dark, and System themes persisted via `shared_preferences`, cross-platform Cupertino transitions (`go_router` + `pageTransitionsTheme`), and drawer access to Settings, Privacy, and Help & feedback.
- **Zero-Backend Mock Mode**: `USE_MOCK_API` defaults to `true`, letting you explore the complete UI flow offline without provisioning Supabase or LiveKit.

---

## Tech Stack

| Layer | Technology | Version in Repo |
| --- | --- | --- |
| Framework & Language | Flutter / Dart | `3.35.4` / `3.9.2` (`sdk: ^3.9.2`) |
| State Management | `flutter_riverpod`, `riverpod_annotation` | `3.1.0` / `4.0.0` |
| Navigation | `go_router` | `17.2.3` |
| Data Models & Codegen | `freezed_annotation`, `json_annotation`, `build_runner` | `3.1.0` / `4.9.0` |
| Backend & Realtime | `supabase_flutter` + Postgres + Edge Functions (Deno) | `2.18.3` |
| WebRTC SFU | `livekit_client` + `livekit-server-sdk` | `2.6.4` |
| Auth | `google_sign_in` | `7.2.0` |
| QR & Sharing | `qr_flutter`, `mobile_scanner`, `share_plus` | `4.1.0` / `7.5.0` / `12.0.2` |
| Audio, Permissions & System | `audioplayers`, `permission_handler`, `wakelock_plus`, `shared_preferences`, `flutter_secure_storage`, `url_launcher`, `package_info_plus` | `6.7.1` / `12.0.1` / `1.4.0` / `2.5.5` / `10.3.4` / `6.3.2` / `9.0.1` |
| Networking & Utilities | `dio`, `pretty_dio_logger`, `flutter_svg`, `intl`, `uuid` | `5.11.1` / `1.4.0` / `2.3.0` / `0.20.3` / `4.6.0` |

---

## Architecture

```mermaid
flowchart LR
  App["Flutter App (Riverpod + go_router)"] -->|"Google ID Token"| GAuth["Google Sign-In + Supabase Auth"]
  App -->|"RPCs, RLS & Realtime"| SupaDB["Supabase Postgres & Realtime"]
  App -->|"JWT-verified HTTPS"| Edge["Supabase Edge Functions"]
  Edge -->|"livekit-token & livekit-moderation"| LK["LiveKit Cloud SFU"]
  App <-->|"WebRTC Media (H720 Simulcast + Opus)"| LK
```

### Join & Admission Flow

```mermaid
sequenceDiagram
  actor Host
  actor Guest
  participant DB as Supabase Postgres / Realtime
  participant EF as Edge Function (livekit-token)
  participant LK as LiveKit SFU

  Host->>DB: Create meeting (generate_meeting_code RPC)
  Guest->>DB: Request join (status = waiting)
  DB-->>Host: Realtime notification + request chime
  Host->>DB: Admit guest (status = admitted)
  DB-->>Guest: Realtime admission event
  Guest->>EF: POST /functions/v1/livekit-token (JWT + code)
  EF->>DB: Verify JWT & is_meeting_member(meetingId)
  EF-->>Guest: Signed LiveKit token (2h TTL)
  Guest->>LK: Room.connect(url, token)
```

### Key Design Decisions
- **LiveKit Secrets Stay Server-Side**: `LIVEKIT_URL`, `LIVEKIT_API_KEY`, and `LIVEKIT_API_SECRET` live exclusively in Supabase Edge Function secrets (`supabase/functions/livekit-token` and `livekit-moderation`), both protected by `verify_jwt = true` in [`supabase/config.toml`](supabase/config.toml) and DB membership/host checks.
- **Database-Enforced Authorization**: Postgres Row Level Security, security-definer helpers (`is_meeting_member`, `is_meeting_host`), and column-level `UPDATE` grants enforce host-only moderation, waiting-room transitions, and chat access at the data layer.
- **Bandwidth-Aware WebRTC**: `RoomController` configures `adaptiveStream: true`, `dynacast: true`, `h720_169` capture, and `h180_169` / `h360_169` / `h720_169` simulcast layers inside bounded `VideoTrackRenderer` tiles so LiveKit subscribes only to the resolution each tile actually needs.
- **Compile-Time Configuration**: [`AppEnv`](lib/core/config/app_env.dart) reads `FLAVOR`, `USE_MOCK_API`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `GOOGLE_WEB_CLIENT_ID` via `--dart-define` / `--dart-define-from-file`, validating configuration before initializing external services.

---

## Project Structure

```text
meet_clone/
├── android/                  # Android Gradle config (minSdk 24, ProGuard keep rules)
├── assets/
│   ├── fonts/                # PlusJakartaSans font family (400-700)
│   ├── icon/                 # Launcher icon assets (1024x1024)
│   ├── images/               # Google logo SVG & login background grid images
│   └── sounds/               # Low-latency call sound effects (MP3)
├── docs/
│   ├── demo.gif              # App walkthrough animation
│   └── screenshots/          # App UI screenshots
├── ios/                      # iOS Runner config (iOS 13.0+ deployment target)
├── lib/
│   ├── core/
│   │   ├── config/           # Compile-time AppEnv & mock/prod validation
│   │   ├── constants/        # AppConstants (name, font, email) & AssetPaths
│   │   ├── network/          # ApiResult, ApiException, Dio & Supabase providers
│   │   ├── router/           # go_router routes & Cupertino/Fade page transitions
│   │   ├── services/         # GoogleAuthService, SoundService, AppInfoService
│   │   ├── theme/            # Light/Dark Material 3 theme tokens & ThemeProvider
│   │   ├── utils/            # QrPayload parser, validators, formatters, extensions
│   │   └── widgets/          # Shared buttons, avatars, draggable self-view, banners
│   ├── features/
│   │   ├── auth/             # Google Sign-In, Splash, Profile model & AuthRepository
│   │   ├── home/             # Home, Join with code, New meeting sheet, Drawer, Popup
│   │   ├── meeting/          # Lobby, In-Call, RoomController, Chat, Participants, QR
│   │   ├── schedule/         # Scheduled meetings creation & state
│   │   └── settings/         # Settings, Privacy, Help & feedback screens
│   ├── app.dart
│   └── main.dart
├── supabase/
│   ├── config.toml           # Edge Function JWT enforcement config
│   ├── functions/
│   │   ├── livekit-token/    # Mints 2-hour room tokens for admitted members
│   │   └── livekit-moderation/ # Executes host mute, remove & end-room actions
│   └── migrations/           # SQL schema, RLS policies, RPCs & pg_cron jobs (0001-0007)
└── test/                     # Widget & unit tests
```

---

## Getting Started

### Prerequisites
- **Flutter** `3.35.4` (Dart `3.9.2`)
- **Android**: Android SDK with `minSdk` 24+ (`com.meet.clone`)
- **iOS**: Xcode targeting iOS `13.0+`
- **Real backend only**: Supabase CLI, a Supabase project (with `pg_cron` enabled), a LiveKit Cloud project, and Google Cloud OAuth credentials

### Option A: Quick Start (Offline Mock Mode)

No backend credentials are required to run and test the UI. `USE_MOCK_API` defaults to `true` in [`lib/core/config/app_env.dart`](lib/core/config/app_env.dart):

```bash
flutter pub get
flutter run
```

### Option B: Full Backend Setup (Supabase + LiveKit + Google Sign-In)

<details>
<summary>1. Configure Supabase database, migrations (0001-0007), Realtime & Edge Functions</summary>

1. Link your Supabase project and enable the `pg_cron` extension in the Supabase Dashboard (used by [`0004_lifecycle_and_host_tools.sql`](supabase/migrations/0004_lifecycle_and_host_tools.sql) for meeting/participant cleanup).
2. Push all migrations (`0001_init.sql` through `0007_chat_client_id.sql`):
   ```bash
   supabase link --project-ref <your-project-ref>
   supabase db push
   ```
3. Set your LiveKit server credentials as Edge Function secrets:
   ```bash
   supabase secrets set \
     LIVEKIT_URL=wss://<your-livekit-host> \
     LIVEKIT_API_KEY=<your-livekit-api-key> \
     LIVEKIT_API_SECRET=<your-livekit-api-secret>
   ```
4. Deploy both Edge Functions (`verify_jwt = true` is configured in [`supabase/config.toml`](supabase/config.toml)):
   ```bash
   supabase functions deploy livekit-token
   supabase functions deploy livekit-moderation
   ```

</details>

<details>
<summary>2. Configure Google Sign-In & Supabase Google Auth Provider</summary>

1. In Google Cloud Console, create a **Web application** OAuth 2.0 Client ID (`*.apps.googleusercontent.com`) — this is your `GOOGLE_WEB_CLIENT_ID`.
2. In Supabase Dashboard -> **Authentication -> Providers -> Google**, enable Google Sign-In and paste your Web Client ID and Client Secret.
3. For **Android**, create an Android OAuth 2.0 Client ID in Google Cloud using package name `com.meet.clone` and your debug/release keystore SHA-1 fingerprints so Credential Manager can authenticate.
4. For **iOS**, create an iOS OAuth 2.0 Client ID and add `GIDClientID` plus the reversed client ID URL scheme (`CFBundleURLTypes`) to [`ios/Runner/Info.plist`](ios/Runner/Info.plist).

</details>

<details>
<summary>3. Create env.json and run or build the app</summary>

1. Copy [`env.example.json`](env.example.json) to `env.json` (gitignored):
   ```bash
   cp env.example.json env.json
   ```
2. Fill in your values in `env.json`:
   ```json
   {
     "FLAVOR": "prod",
     "USE_MOCK_API": false,
     "SUPABASE_URL": "https://your-project-ref.supabase.co",
     "SUPABASE_ANON_KEY": "your-supabase-anon-key",
     "GOOGLE_WEB_CLIENT_ID": "your-web-client-id.apps.googleusercontent.com"
   }
   ```
3. Run, profile, or build a release APK:
   ```bash
   flutter run --dart-define-from-file=env.json
   flutter run --profile --dart-define-from-file=env.json
   flutter build apk --release --dart-define-from-file=env.json
   ```

</details>

---

## Troubleshooting

| Issue | Cause | Fix |
| --- | --- | --- |
| `Invalid GOOGLE_WEB_CLIENT_ID` on startup | Missing or non-Web OAuth ID | Ensure `GOOGLE_WEB_CLIENT_ID` ends with `.apps.googleusercontent.com` and comes from a **Web application** OAuth client. |
| Google Sign-In fails on Android device | Package / SHA-1 mismatch | Register an Android OAuth client in Google Cloud with package `com.meet.clone` and your APK's SHA-1 fingerprint. |
| `Missing Supabase URL/anon key` or 404 Edge call | `SUPABASE_URL` includes a trailing path or `/` | Set `SUPABASE_URL` to the root project URL only (`https://<ref>.supabase.co`); [`AppEnv.edgeFunctionsBaseUrl`](lib/core/config/app_env.dart) appends `/functions/v1`. |
| LiveKit fails to join / `401` on `livekit-token` | Missing secrets or unlinked project | Verify `LIVEKIT_URL`, `LIVEKIT_API_KEY`, and `LIVEKIT_API_SECRET` via `supabase secrets list`, and ensure the user is admitted in `meeting_participants`. |
| Release build WebRTC crash | Minification stripping WebRTC classes | Release builds already apply [`android/app/proguard-rules.pro`](android/app/proguard-rules.pro) for `io.livekit.**` and `org.webrtc.**`; avoid removing those rules. |

---

## Limits & Costs

- **LiveKit Cloud**: Free tier limits participant connection minutes and concurrent tracks; monitor quota if scaling beyond small group tests.
- **Supabase**: Free tier limits active Realtime connections, Edge Function invocations, and Postgres storage; `pg_cron` cleanup in migration `0004` helps keep `meetings`, `meeting_participants`, and `chat_messages` bounded to a 7-day window.

---

## Roadmap

- Screen sharing track publishing and layout presentation
- End-to-end media encryption (E2EE)
- Push notifications for incoming meeting invites and waiting-room alerts
- Meeting recording and cloud egress

---

## License

Copyright (c) 2026 **Subash**. All rights reserved. See [`LICENSE`](LICENSE) for details.

## Author

**Subash**
- Email: [subashtechmaverick@gmail.com](mailto:subashtechmaverick@gmail.com)
- GitHub: [subashcp18/meet_clone](https://github.com/subashcp18/meet_clone)
