# Voice Assistant Implementation Plan (`khemra_ai_live_test`)

> **Status:** Draft for Review — No application code has been modified yet.

---

## 1. Objective & Feasibility Summary

Build a **multilingual (Khmer & English) Voice Assistant** in the Flutter app (`khemra_ai_live_test`) that lets users speak naturally to navigate screens, query data, and execute actions—similar to Google Assistant and Apple Siri—while reusing existing APIs, controllers, and services.

### Feasibility on Android & iOS
| Capability | Feasibility | Notes |
| :--- | :---: | :--- |
| **Tap-to-talk microphone activation** | ✅ Full | Works identically on Android & iOS with zero idle battery drain. |
| **Khmer & English Speech-to-Text** | ✅ Full | Best achieved via existing backend **Google Speech-to-Text** (more reliable than native iOS/Android STT for Khmer). |
| **Natural Language Intent & Follow-up** | ✅ Full | Backend LLM with structured tool/function calling handles KH, EN, and mixed Khmer–English. |
| **In-app Navigation & Action Execution** | ✅ Full | Reuses existing controllers, services, and a centralized `AppNavigator`. |
| **Khmer & English Voice Feedback (TTS)** | ✅ Full | Backend Cloud TTS played via existing `just_audio` package (+ optional `flutter_tts` fallback). |
| **Always-on Background Wake-Word ("Hey Khemra" when app is closed)** | ⚠️ OS-Restricted | Apple restricts background audio recording (App Store rejects wake-word abuse); Android 11+ requires a persistent foreground service notification that drains battery. |
| **Hands-Free Launch (App Closed)** | ✅ Supported via OS | Use **iOS App Intents (Siri Shortcuts)** and **Android App Actions (Google Assistant)**. |
| **Foreground-only Wake-Word (App Open)** | ✅ Optional | Possible with an on-device keyword spotter (e.g., Porcupine) while the app is open, with explicit user opt-in. |

---

## 2. Existing Project Architecture Analysis

The current codebase is a clean Flutter app (`minSdk >= 24`, iOS supported) talking to the Django backend (`https://khemra-dev-api.khemranexus.com`).

* **State Management (`lib/app.dart`)**:
  * Uses Flutter’s built-in `ChangeNotifier` + `ListenableBuilder` (no external state-management framework).
  * Root controllers owned by `_KhemraAiLiveAppState`:
    * `AuthController` (`lib/controllers/auth_controller.dart`)
    * `AiLiveController` (`lib/controllers/ai_live_controller.dart`)
    * `SessionHistoryController` (`lib/controllers/session_history_controller.dart`)
    * `MinuteTrackerController` (`lib/controllers/minute_tracker_controller.dart`)
* **Navigation (`lib/screens/ai_live_screen.dart`, `lib/widgets/khemra_menu_drawer.dart`)**:
  * Imperative `Navigator.of(context).push(MaterialPageRoute(...))`. No global `NavigatorKey` or centralized route helper exists yet.
* **API Client (`lib/services/khemra_api_client.dart`)**:
  * Single HTTP client handling JWT Bearer auth, automatic token refresh (`/api/v1/auth/token/refresh/`), `ApiException`, and `DebugLogStore` logging.
  * Existing API domains:
    * **Auth & Profile**: `/api/v1/public/user/my-profile`, OTP login, admin login, logout.
    * **AI Live Sessions**: `/api/v18/public/ai-live-session/{add,end,get-list,get-detail}`.
    * **AI Minute Tracker**: `/api/v19/public/meeting/*` (meetings, S3 upload, transcripts, speakers, tasks, notes, export-to-khemra, next-meeting).
* **Existing Audio & Real-Time Voice Stack (`pubspec.yaml`)**:
  * Already installed: `record` (mic capture + amplitude), `just_audio` (audio playback), `permission_handler`, `livekit_client` (WebRTC).
  * `AiLiveController` already listens to a custom LiveKit data channel (`ai_live.ui`) handling `transcript` and `chart` JSON packets—this can later be extended with `type: "action"` packets.
* **Permissions Already Declared**:
  * Android (`android/app/src/main/AndroidManifest.xml`): `INTERNET`, `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `ACCESS_NETWORK_STATE`, `BLUETOOTH_CONNECT`.
  * iOS (`ios/Runner/Info.plist`): `NSMicrophoneUsageDescription`, `UIBackgroundModes: [audio]`.

---

## 3. Recommended Technology Stack

| Layer | Technology | Rationale |
| :--- | :--- | :--- |
| **Audio Capture** | `record` *(already in `pubspec.yaml`)* | Captures 16 kHz mono audio (`m4a`/`wav`) + real-time amplitude for waveform UI on Android & iOS. |
| **Speech-to-Text (STT)** | **Existing Backend Google Speech-to-Text API** (`km-KH` + `en-US`) | Native iOS `SFSpeechRecognizer` lacks reliable Khmer support; Android native STT varies by device/Google App language packs. Backend Google STT guarantees consistent Khmer & English quality. |
| **Intent & Entity Recognition (NLU)** | **Backend LLM with Structured Outputs / Function Calling** (e.g., Gemini Flash / GPT-4o-mini) | Handles natural phrasing, Khmer/English code-switching, parameter extraction, and multi-turn clarification without brittle regex/keyword matching. |
| **Text-to-Speech (TTS)** | **Backend Cloud TTS** played via `just_audio` *(already installed)* + optional `flutter_tts` offline fallback | iOS `AVSpeechSynthesizer` has no high-quality built-in Khmer voice. Backend TTS streamed/played via `just_audio` provides natural Khmer & English speech on both OSes. |
| **Action Execution** | Modular `VoiceActionRegistry` + `AppNavigator` (`GlobalKey<NavigatorState>`) | Reuses existing controllers and `KhemraApiClient` without duplicating business logic. |

---

## 4. Proposed Voice Assistant Architecture

### 4.1 Proposed Folder Structure (Flutter)

```text
lib/
├── navigation/
│   └── app_navigator.dart                 # GlobalKey<NavigatorState> + centralized screen navigation
├── voice_assistant/
│   ├── models/
│   │   ├── voice_assistant_state.dart     # Enum: idle, listening, processing, awaitingClarification,
│   │   │                                  #       awaitingConfirmation, executing, completed, failed
│   │   ├── voice_command_request.dart     # Audio/text + language_code + current_screen + conversation_id
│   │   └── voice_command_response.dart    # Transcript, intent, params, status, confirmation, reply, tts_url
│   ├── services/
│   │   ├── voice_input_service.dart       # Wraps `record` package + amplitude stream + auto-stop silence timer
│   │   └── voice_feedback_service.dart    # Wraps `just_audio` (+ optional `flutter_tts` fallback)
│   ├── actions/
│   │   ├── voice_action_handler.dart      # Abstract interface: intentName, requiresConfirmation, canExecute, execute
│   │   ├── voice_action_registry.dart     # Pluggable registry mapping intent -> handler
│   │   ├── navigation_action_handlers.dart# Profile, Analytics, Session History, Minute Tracker, AI Live
│   │   └── meeting_action_handlers.dart   # List/search/create/delete meetings, add tasks/notes
│   ├── controllers/
│   │   └── voice_assistant_controller.dart# ChangeNotifier orchestrating the full state machine
│   └── widgets/
│       ├── voice_assistant_overlay.dart   # Siri/Google Assistant-style modal bottom sheet
│       └── voice_confirmation_card.dart   # Explicit Confirm / Cancel UI for sensitive actions
```

### 4.2 Assistant State Machine

```text
idle
  └─▶ listening              (recording user voice + live waveform)
        └─▶ processing       (uploading audio -> STT -> LLM intent recognition)
              ├─▶ awaitingClarification  (missing params; speaks follow-up & re-listens)
              ├─▶ awaitingConfirmation   (sensitive action; waits for tap or "Yes/No")
              ├─▶ executing              (runs VoiceActionHandler via existing controllers)
              │     ├─▶ completed        (shows result + speaks confirmation via TTS)
              │     └─▶ failed           (shows error + speaks recovery message)
              └─▶ failed                 (network/STT/permission/unsupported error)
```

### 4.3 Backend API Contract (Proposed)

**Endpoint:** `POST /api/v18/public/voice-assistant/command` (JWT authenticated, reuses `KhemraApiClient` headers & refresh)

**Request (Multipart Form Data or JSON when text-only):**
* `audio`: audio file (`audio/mp4` or `audio/wav`, optional if `text` is provided)
* `text`: string (optional, used for text fallback or verbal confirmation testing)
* `language_code`: `"KH"` | `"EN"`
* `current_screen`: e.g. `"ai_live"`, `"analytics"`, `"minute_tracker"`, `"session_history"`
* `conversation_id`: string (optional, returned by backend during multi-turn clarification)

**Response (`200 OK` JSON):**
```json
{
  "messages": {
    "status": "success",
    "data": {
      "conversation_id": "va_9f82a1",
      "transcript": "Create a new meeting called Weekly Sync",
      "detected_language": "EN",
      "intent": "create_meeting",
      "parameters": {
        "title": "Weekly Sync"
      },
      "status": "ready",
      "requires_confirmation": false,
      "permission_required": "meeting.create",
      "reply_text": "Opening the new meeting recorder for Weekly Sync.",
      "tts_audio_url": "https://.../tts/va_9f82a1.mp3"
    }
  }
}
```

**Supported `status` values:**
* `ready`: Intent & parameters are complete; execute immediately (unless `requires_confirmation: true`).
* `needs_clarification`: Backend needs missing info (e.g., *"Which meeting would you like to delete?"*); client plays `reply_text` / `tts_audio_url` and re-opens mic with the same `conversation_id`.
* `needs_confirmation`: Action is sensitive/destructive; client displays confirmation prompt before executing.
* `unsupported`: Command is outside supported app capabilities; client shows/speaks `reply_text`.

---

## 5. End-to-End Voice Command Workflow

```mermaid
flowchart TD
    A["User Taps Mic / Activates Assistant"] --> B["State: Listening (Record Audio via 'record')"]
    B --> C["User Finishes Speaking (Tap Stop / Silence Detected)"]
    C --> D["State: Processing (POST /voice-assistant/command)"]
    D --> E["Backend: Google Speech-to-Text (KH / EN)"]
    E --> F["Backend: LLM Intent & Parameter Extraction"]
    F --> G{"Status?"}
    G -- "needs_clarification" --> H["Play TTS Follow-up & Show Text"]
    H --> B
    G -- "unsupported" --> S["State: Failed / Info (Speak & Show Help)"]
    G -- "ready / needs_confirmation" --> I{"Permission & Auth Valid?"}
    I -- "No" --> J["State: Failed (Show & Speak Access Denied)"]
    I -- "Yes" --> K{"Sensitive Action?"}
    K -- "Yes (Delete / Payment / Submit)" --> L["State: Awaiting Confirmation (Show Confirm UI + Speak Prompt)"]
    L --> M{"User Confirms?"}
    M -- "Cancel" --> N["State: Idle (Action Cancelled)"]
    M -- "Confirm" --> O["State: Executing (VoiceActionRegistry)"]
    K -- "No" --> O
    O --> P["Execute via Existing Controllers / APIs / AppNavigator"]
    P --> Q{"Execution Succeeded?"}
    Q -- "Yes" --> R["State: Completed (Show Result + Play TTS Feedback)"]
    Q -- "No" --> T["State: Failed (Show Error + Speak Recovery Message)"]
```

---

## 6. Intent Catalog & Mapping to Existing Features

### Available Immediately (Mapped to Existing Codebase)
| Intent Name | Example Commands (EN / KH) | Existing Target | Confirmation Required? |
| :--- | :--- | :--- | :---: |
| `show_profile` | *"Show me my profile"* / *"បង្ហាញព័ត៌មានគណនីខ្ញុំ"* | `AuthController.userProfile` + Profile sheet/view | No |
| `open_analytics` | *"Open analytics"* / *"បង្ហាញរបាយការណ៍វិភាគ"* | `AppNavigator.openAnalytics()` | No |
| `open_session_history` | *"Show my chat history"* / *"បង្ហាញប្រវត្តិការជជែក"* | `AppNavigator.openSessionHistory()` | No |
| `start_ai_live` | *"Start live voice call"* / *"ចាប់ផ្តើមសំឡេងផ្ទាល់"* | `AiLiveController.startCall(...)` | No |
| `open_meetings` | *"Show my meetings"* / *"បង្ហាញកិច្ចប្រជុំរបស់ខ្ញុំ"* | `AppNavigator.openMinuteTracker()` + `MinuteTrackerController.loadInitial()` | No |
| `search_meetings` | *"Find meeting about Q4"* / *"ស្វែងរកកិច្ចប្រជុំ Q4"* | `MinuteTrackerController.setSearchQuery(...)` | No |
| `create_meeting` | *"Create a new meeting"* / *"បង្កើតកិច្ចប្រជុំថ្មី"* | Opens `RecordOrUploadMeetingSheet` with prefilled title | No |
| `add_meeting_task` | *"Add task follow up with client"* | `KhemraApiClient.addMeetingTask(...)` | No |
| `delete_meeting` | *"Delete meeting #12"* / *"លុបកិច្ចប្រជុំ #12"* | `MinuteTrackerController.deleteMeeting(...)` | **Yes** |
| `switch_language` | *"Switch to English / ប្តូរទៅភាសាខ្មែរ"* | `AuthController.setLanguageCode(...)` | No |

### Future Extensibility (Plug-in Ready)
When screens/APIs for **Transactions**, **Notifications**, and **Payments** are added to the app, each only requires registering a new `VoiceActionHandler` in `VoiceActionRegistry` (e.g., `find_latest_transactions`, `show_notifications`, `navigate_payment`, `make_payment` with `requiresConfirmation: true`).

---

## 7. Security, Privacy, Battery & Conflict Handling

* **Privacy & Consent**: Microphone is **only** active while in `listening` state with a visible live waveform indicator. No silent background recording.
* **Audio Session Conflict Prevention**: If `AiLiveController.isInCall` is `true`, the standalone command recorder will not hijack the microphone (the user is already in a LiveKit call).
* **Permissions & Authorization**:
  * Client checks `AuthController.isAuthenticated` and handler-level permission guards before execution.
  * Backend enforces authoritative JWT + role/shop authorization on every API call.
* **Sensitive Actions**: Any destructive or financial intent (`delete_*`, `payment_*`, `submit_*`) enforces `requiresConfirmation: true` both on the backend response and in the client `VoiceActionHandler` definition (defense-in-depth).
* **Battery & Network**:
  * Audio recorded in compact compressed format (`audio/mp4`, 16 kHz mono) with automatic silence/max-duration cutoff (e.g., 15 seconds max per command).
  * Graceful offline/timeout handling with clear state transitions to `failed` and retry option.

---

## 8. Dependencies Summary

* **Already in `pubspec.yaml` (Reused)**:
  * `record: ^7.2.0`
  * `just_audio: ^0.10.6`
  * `permission_handler: ^13.1.1`
  * `http: ^1.7.0`
  * `livekit_client: ^2.15.0`
* **Optional New Package**:
  * `flutter_tts` *(only if offline/on-device TTS fallback is desired alongside backend Cloud TTS)*.

---

## 9. Phased Implementation Plan

### Phase 1 — Navigation Bridge & Core Contracts
* Add `GlobalKey<NavigatorState>` and `lib/navigation/app_navigator.dart` in `lib/app.dart` without altering existing UX.
* Create `VoiceAssistantState`, `VoiceCommandRequest`, `VoiceCommandResponse`, `VoiceActionHandler`, and `VoiceActionRegistry`.
* **Verification:** `flutter analyze` and existing `flutter test` pass with zero regressions.

### Phase 2 — Audio Capture, API Client & Assistant Overlay UI
* Implement `VoiceInputService` using `record` (permission check, start/stop recording, amplitude stream, max-duration guard).
* Add `sendVoiceCommand(...)` to `KhemraApiClient` (plus a pluggable mock/stub backend mode if the Django endpoint is not yet deployed).
* Build `VoiceAssistantController` and `VoiceAssistantOverlay` bottom sheet displaying all 6+ states (`Idle`, `Listening`, `Processing`, `Confirming`, `Executing`, `Completed`, `Failed`), live waveform, transcript, and reply text.
* Wire activation trigger into `KhemraBottomBar` (and accessible from other screens).
* **Verification:** Widget tests for overlay state rendering + manual test on Android/iOS emulator/device.

### Phase 3 — Action Handlers, Multi-Turn Clarification & Confirmation Guard
* Implement `navigation_action_handlers.dart` and `meeting_action_handlers.dart` wired to existing controllers.
* Implement `needs_clarification` loop (re-listening with `conversation_id`) and `awaitingConfirmation` UI (`VoiceConfirmationCard`) for sensitive actions.
* **Verification:** Unit tests for every handler, permission denial, confirmation accept/cancel, and clarification flow.

### Phase 4 — TTS Voice Feedback & Multilingual Polish (KH / EN)
* Implement `VoiceFeedbackService` playing backend `tts_audio_url` via `just_audio` (with optional `flutter_tts` fallback and mute toggle).
* Polish Khmer & English localized status labels, error messages, and accessibility semantics.
* **Verification:** End-to-end test in both `KH` and `EN` modes; `flutter analyze` + full `flutter test`.

### Phase 5 — Optional Enhancements (Post-MVP)
* **LiveKit `ai_live.ui` Action Bridge**: Extend `AiLiveController.handleUiDataPacket` to handle `type: "action"` packets so the live WebRTC agent can also trigger `VoiceActionRegistry` actions.
* **OS Hands-Free Launch**: Add iOS **App Intents (Siri Shortcuts)** and Android **App Actions** so users can launch commands while the app is closed.
* **Foreground Wake-Word**: Evaluate on-device keyword spotting (e.g., Picovoice Porcupine) only while the app is open, behind an opt-in setting.

---

## 10. Open Decisions Before Implementation Starts

Please confirm the following before Phase 1 begins:

1. **Backend Endpoint Status**: Is `POST /api/v18/public/voice-assistant/command` already available on your Django server, or should we implement Phases 1–3 with a toggleable **Mock/Stub NLU mode** first so you can test the full voice UI and action execution right away?
2. **Mic Button Behavior on `AiLiveScreen`**: Should the **Mic icon** on `KhemraBottomBar` open this new Voice Assistant command overlay while the **Live Voice (waveform) button** continues starting LiveKit calls?
3. **Offline TTS Fallback**: Do you want `flutter_tts` added as an offline fallback, or rely exclusively on backend Cloud TTS via `just_audio`?
