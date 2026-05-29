# DCN Android Client — Flutter App

Android mobile client for the DCN Course Timetable Inquiry System, rewritten in **Flutter/Dart** with Material Design 3.

## Tech Stack

| Component       | Technology                                    |
|:----------------|:----------------------------------------------|
| Framework       | Flutter 3.x (Dart 3.12+)                      |
| State Management| Riverpod 2.x                                  |
| Navigation      | GoRouter 14.x                                 |
| Encryption      | PointyCastle (AES-256-GCM + PBKDF2-HMAC-SHA256)|
| HTTP            | http package                                  |
| Screenshot      | screenshot package (timetable PNG export)     |

## Project Structure

```
AndroidApp/
├── lib/
│   ├── main.dart              # Entry point (ProviderScope + HiClassApp)
│   ├── app.dart               # MaterialApp + GoRouter routes
│   ├── screens/
│   │   ├── login_screen.dart  # Login with IP/Port/Username/Password
│   │   ├── query_screen.dart  # Course query, timetable, AI chat
│   │   ├── admin_screen.dart  # Admin CRUD operations
│   │   └── sudo_screen.dart   # Sudo user management (create/update/disable-enable/delete)
│   ├── models/
│   │   ├── course.dart        # Course data model (10 fields)
│   │   ├── protocol.dart      # Protocol request/response builders
│   │   └── course_display_item.dart
│   ├── services/
│   │   ├── network_service.dart  # TCP socket + AES-256-GCM encryption
│   │   ├── crypto_service.dart   # PBKDF2 key derivation (PointyCastle)
│   │   ├── cache_service.dart    # Local query result caching
│   │   └── ai_service.dart       # SearXNG + LLM AI queries
│   ├── providers/
│   │   ├── network_provider.dart # Connection state management
│   │   ├── course_provider.dart  # Course search results
│   │   ├── timetable_provider.dart # Selected courses grid
│   │   └── ai_provider.dart      # AI query state
│   ├── widgets/
│   │   ├── search_bar.dart       # Chip-based search mode selector
│   │   ├── course_card.dart      # Course info display card
│   │   ├── timetable_grid.dart   # Weekly timetable grid (Mon-Fri, 8AM-10PM)
│   │   ├── ai_dialog.dart        # AI teacher/course inquiry dialog
│   │   └── status_toast.dart     # Status message overlay
│   ├── config/
│   │   ├── app_config.dart       # Server IP/port, crypto parameters
│   │   └── ai_config.dart        # AI service endpoint config
│   └── theme/
│       ├── app_theme.dart        # Material Design 3 theme
│       └── colors.dart           # Color palette
├── pubspec.yaml                  # Dependencies
└── pubspec.lock
```

## Features

- **Login** — IP, port, username, password with connection status
- **Course Query** — By code, instructor, time slot, or view all
- **Timetable Grid** — Weekly view with color-coded course blocks, PNG export
- **Course Validation** — Prerequisite (`must`) and conflict (`mustnot`) color-coded indicators
- **AI Queries** — Ask about teachers or courses via SearXNG + LLM
- **Admin CRUD** — Add, update, delete courses with conflict detection
- **Sudo User Management** — Create, update, enable/disable, delete user accounts
- **Profile Update** — Change own username and password
- **Course Blocking** — Block/unblock courses to personalize search results
- **Data Caching** — Local cache for offline query support
- **Real-time Updates** — Auto-refresh on admin data changes
- **Pull-to-Refresh** — Swipe to refresh course lists

## Build & Run

### Prerequisites

- Flutter SDK 3.12+
- Dart SDK 3.12+
- Android SDK (via Android Studio)

### Setup

```bash
cd Code/Modified/AndroidApp

# Install dependencies
flutter pub get

# Configure server IP
# Edit lib/config/app_config.dart — set serverHost to your C++ server IP

# Run in debug mode
flutter run

# Build release APK
flutter build apk --release
```

### AI Configuration

To enable AI-powered queries, edit `lib/config/ai_config.dart` and configure:

- `searxngUrl` — SearXNG instance URL
- `llmUrl` — OpenAI-compatible LLM API URL
- `llmApiKey` — API key for the LLM
- `llmModel` — Model name (e.g., `gpt-3.5-turbo`)

## Communication Protocol

Same protocol as the C++ server and Windows client:

- **Transport**: TCP, default port 50000
- **Wire format**: 8-byte fixed header (`[0xDC 0xA1][0x01][flags][uint32_BE len]`) + encrypted Protobuf payload
- **Encryption**: AES-256-GCM (PointyCastle), PBKDF2-HMAC-SHA256 with 310K iterations, salt `DCN2026SALT`
- **Serialization**: Protocol Buffers (Protobuf) binary format, defined in `dcn.proto`
- **Request types**: 18 total (auth, query, course admin, user management, profile update, course blocking)
