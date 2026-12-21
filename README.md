# Khemra AI Live — Flutter Mobile Test App (`khemra_ai_live_test`)

Standalone Flutter client built against [AI_LIVE_MOBILE_TEST_GUIDE.md](../AI_LIVE_MOBILE_TEST_GUIDE.md) to test **Khemra AI Live Voice Conversations** end-to-end with Django (`/api/v1` & `/api/v18/public/ai-live-session/*`) and LiveKit Cloud WebRTC.

## Features Implemented

1. **Login Screen**
   - Editable, locally persisted `API_BASE_URL` defaulting to **`https://khemra-dev-api.khemranexus.com`** with quick presets (`Dev Server`, `LAN Wi-Fi`, `USB / Localhost`, `Android Emulator`).
   - **Phone OTP Login** (`POST /api/v1/public/send-to-phone` -> `POST /api/v1/public/register-user` JSON, pre-filled `123456` dev OTP).
   - **Admin / Staff Login** toggle (`POST /api/v1/auth/login`).
   - Profile verification (`GET /api/v1/public/user/my-profile`) and automatic JWT access-token refresh (`POST /api/v1/auth/token/refresh/`).

2. **AI Live Screen (`ខេមរាបុត្រ`)**
   - Matches the Khemra navy/ice-blue UI design with right-hand slide-over navigation menu (`ការជជែកថ្មី`, `សំឡេងផ្ទាល់`, `របាយការណ៍វិភាគ`, `ប្រវត្តិការជជែក`).
   - Language switcher (`KH` / `EN`) and optional `ecom_shop_chanel_id` selector.
   - Real-time **LiveKit WebRTC** audio room (`POST /add`, mic permission, speakerphone toggle, mute/unmute, countdown timer, remote disconnect handling, `POST /end`).
   - Real-time **Live Captions** (`lk.transcription` text stream handler distinguishing `user` vs `assistant`, interim vs final).
   - **409 Conflict Recovery** (`AiLiveSessionConflict409`) with inline "Force End Previous & Retry" action.
   - **Collapsible Debug Log Drawer** showing HTTP status codes, LiveKit room events, transcription streams, and errors.

3. **Session History & Transcript Detail**
   - Paginated session list (`GET /get-list`) with `ALL / ACTIVE / PENDING / COMPLETED / FAILED / EXPIRED` filters and inline **End** button for stuck open sessions.
   - Session detail (`GET /get-detail`) with duration, `billed_minutes`, `estimated_cost_usd`, ordered persisted `transcripts`, Pull-to-Refresh, and automatic 2.5s delayed refetch after ending a call.

4. **Analytics Screen**
   - Khemra business overview UI (dark navy KPI card, 6-month revenue vs expense grouped bar chart, top-selling ranked bars) plus a live **AI Live Usage** tab aggregated from your sessions.

## Quick Start

```bash
cd khemra_ai_live_test
flutter pub get
```

### Dev Server (Default)
- Default `API_BASE_URL` on all platforms is `https://khemra-dev-api.khemranexus.com`.
- Run:
  ```bash
  flutter run
  ```
- Tap **`Test /health/`** on the Login screen to verify `200 OK` before logging in.

### Local Backend (Optional)
- **Android Emulator**: tap **`Emulator (10.0.2.2)`** (`http://10.0.2.2:8000`).
- **Physical Phone over Same Wi-Fi LAN**: ensure port `8000` is open (`sudo ufw allow 8000/tcp` on Ubuntu if needed) and tap **`LAN Wi-Fi (172.16.10.197)`** (or enter your host LAN IP).
- **Physical Android over USB**:
  ```bash
  adb reverse tcp:8000 tcp:8000
  flutter run
  ```
  Then tap **`USB / Localhost (127.0.0.1)`** on the Login screen.

### Run Automated Checks
```bash
flutter analyze
flutter test
```
# khemra-live
