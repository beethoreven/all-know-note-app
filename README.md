# 中文

## 全知筆記 — Android App

個人用的 Android 筆記 App（Flutter）。這份文件分成兩個獨立的部分，請依需求閱讀：

- **[專案報告](#專案報告)**：App 做什麼、資料放在哪裡、為什麼這樣設計
- **[架設 SOP](#架設-sop)**：在本機建置、測試、打包正式版的步驟

這兩部分刻意分開，不要交叉閱讀；報告是背景知識，SOP 是操作手冊。

---

## 專案報告

### 這是什麼

寫筆記，可以放圖片、會動的 GIF 與影片，用記事本、星號、標籤整理，用搜尋與篩選找回來，也可以設定提醒。不登入也能用；登入 Google 之後才有雲端同步、匯出匯入、檢查更新與意見回饋。

### 系統架構

```
all-know-note/                   ← meta repo，本身不部署；規格在 spec/SPEC.md
├── all-know-note-app/           ← 本 repo，Flutter Android App
├── all-know-note-web/           ← 網站與管理後台（GitHub Pages）
└── router-backend/              ← 共用後端（Render），全知筆記的 API 在 /all-know-note
```

App 只在三件事上用到後端：每天的檢查（強制更新、公告、字體清單、新版本）、意見回饋，以及用 Google 登入換 App 自己的通行證。筆記內容不會送到後端。

### 手機不被筆記塞滿

文字同步到雲端硬碟裡只有 App 能讀取的區域（`drive.appdata`），圖片、GIF 與影片放在看得到的「全知筆記」資料夾（`drive.file`）。檔案上傳後，雲端回報的 MD5 跟手機上的一致，手機那份才會移到暫存區，7 天沒看就刪，要看時再下載。雲端沒有回報、問不到或登入的是別的帳號時，手機那份都留著。

### 兩支手機改到同一則，兩份都留

每則筆記的內容與屬性各有一個隨機的版本編號，並記住上次同步時雲端的編號，所以分得出「這支比較舊」和「兩邊都改了」。兩邊都改了內容時，較新的當正本，另一份變成「標題（衝突副本）」。

### 雲端的檔案由任何一支手機清理

每天第一次同步成功後，App 拿雲端的檔案跟全部筆記比對。沒有筆記用到、而且超過 7 天的丟進雲端硬碟的垃圾桶，不直接永久刪除；還用到卻在垃圾桶的會還原。只要有一則筆記沒抓到或看不懂，當天就不比對。

### 存到手機相簿

檢視筆記時點開的圖片、GIF 與影片，可以複製一份到相簿的「全知筆記」。檔案一個位元組都不改；有原檔的存原檔。Android 10 起把檔案加進相簿不用權限，所以由 `AlbumChannel.kt` 直接寫進系統的媒體庫，不用套件。複製出去的那一份跟 App 分開，App 不會刪它。

### 匯出檔整份加密

匯出可以選全部或單獨一本，都是一個 `.akn` 檔，用 AES-256-GCM 分段加密；金鑰在使用者雲端硬碟裡只有 App 能讀取的區域，所以只有同一個 Google 帳號能匯入。匯入另外接受內容相同、沒加密的 zip，用來從其他 App 搬筆記。格式的樣本是 `test/fixtures/export_v1.json`，測試確認匯出的內容跟它一致。

### 檔案結構

| 資料夾 | 內容 |
|---|---|
| `lib/domain` | 筆記的資料格式、篩選條件、字體清單 |
| `lib/data` | 手機上的資料庫（drift／SQLite）與檔案 |
| `lib/services` | 登入、雲端同步、匯出匯入、圖片與影片、提醒、暫存清理 |
| `lib/state`、`lib/ui` | 狀態與畫面 |
| `android/app/src/main/kotlin` | 系統功能：影片壓縮、存到相簿、筆畫排序、除錯資料 |
| `assets` | 內建字型、使用者條款與隱私權政策、圖示原圖 |
| `tool/icon` | 產生 App 圖示的程式 |

### 已知限制

- 只支援 Android 11 以上、直向畫面、繁體中文。
- 沒有表格、勾選框、錄音與 PDF。
- 在另一支手機設定的提醒，要這支手機打開 App 同步過才會響。

---

## 架設 SOP

### 需要的工具

- Flutter 3.50.3（版本寫在 `.fvmrc`，可以用 [fvm](https://fvm.app/) 安裝）
- JDK 17 以上
- Android SDK（平台 37）

### 建置與測試

1. 取得套件：
   ```bash
   flutter pub get
   ```
2. 改過 `lib/data/database.dart` 之後，重新產生資料庫程式：
   ```bash
   dart run build_runner build
   ```
3. 檢查與測試：
   ```bash
   flutter analyze
   ```
   ```bash
   flutter test
   ```
4. 同步的隨機測試預設跑 40 輪，可以加長：
   ```bash
   flutter test --dart-define=RUNS=1000 test/services/sync_random_test.dart
   ```
5. 在手機或模擬器上執行：
   ```bash
   flutter run
   ```

### 設定

Google 登入的用戶端 ID 與後端網址寫在 `lib/core/env.dart`，也可以在建置時用 `--dart-define=AKN_WEB_CLIENT_ID=…` 與 `--dart-define=AKN_API_BASE=…` 換掉。簽章金鑰的 SHA-1 要在同一個 Google Cloud 專案建立 Android 用戶端，否則登入會失敗。

### 打包正式版

1. 第一次要先產生簽章金鑰。程式會在 `android/` 產生 `all-know-note-release.jks` 與 `key.properties`（隨機密碼，都不進版控），並印出 Google Cloud 要填的 SHA-1。這兩個檔案要備份：遺失就不能再更新已經安裝的 App。
   ```bash
   tool/make_release_key.sh
   ```
2. 建置，產生的 `build/app/outputs/flutter-apk/app-release.apk` 同時支援三種處理器：
   ```bash
   flutter build apk --release
   ```

沒有金鑰時會停下來。只想試正式版，可以設定環境變數 `AKN_ALLOW_DEBUG_SIGNING=1` 用除錯金鑰簽章；之後換成正式金鑰要先移除 App，手機上的筆記會一起刪除。

---

# English

## all-know-note — Android App

A personal note-taking app for Android (Flutter). This document has two separate parts:

- **[Project Report](#project-report)**: what the app does, where data lives and why it is designed this way
- **[Setup Guide](#setup-guide)**: building, testing and packaging a release

They are kept apart on purpose: the report is background, the guide is a manual.

---

## Project Report

### What it is

Notes with pictures, moving GIFs and videos, organised with notebooks, stars and tags, found again with search and filters, with reminders. It works without signing in; signing in with Google adds cloud sync, export and import, update checks and feedback.

### Architecture

```
all-know-note/                   ← meta repo, not deployed; the spec is spec/SPEC.md
├── all-know-note-app/           ← this repo, the Flutter Android app
├── all-know-note-web/           ← website and admin console (GitHub Pages)
└── router-backend/              ← shared backend (Render); this app's API is under /all-know-note
```

The app uses the backend for three things only: the daily check (forced update, announcement, font list, new version), feedback, and exchanging the Google sign-in for the app's own pass. Notes never reach it.

### Notes don't fill the phone

Text syncs to the area of the user's Drive that only the app can read (`drive.appdata`); pictures, GIFs and videos go to a visible folder 「全知筆記」 (`drive.file`). Only when the MD5 that Drive reports equals the phone's does the phone's copy move to a cache, where it is deleted after 7 days without being looked at and downloaded again on demand. When Drive reports nothing, can't be asked, or another account is signed in, the phone's copy stays.

### Two phones changing the same note: both texts stay

The content and the properties of a note each carry a random version id, and the phone remembers which ones the cloud had at the last sync, so "this one is older" and "both changed" can be told apart. When both changed the text, the later one stays and the other becomes 「title（衝突副本）」.

### Any phone clears up the cloud

After the first successful sync of a day the app compares the files in Drive with all notes. Files no note uses and that are older than 7 days go to Drive's trash, never straight to permanent deletion; files still used but in the trash are taken out. If a single note couldn't be fetched or read, nothing is compared that day.

### Saving to the phone's album

Pictures, GIFs and videos opened while viewing a note can be copied to the 全知筆記 album, byte for byte; where there is an original, the original. From Android 10 on, adding a file to the album needs no permission, so `AlbumChannel.kt` writes it to the system's media store itself, without a package. The copy is separate from the app, which never deletes it.

### Exports are encrypted as a whole

An export holds everything or one notebook, always as one `.akn` file, encrypted in chunks with AES-256-GCM. The key is in the app-only area of the user's Drive, so only the same Google account can import it. Import also takes an unencrypted zip of the same content, for moving notes from other apps. `test/fixtures/export_v1.json` is the sample of the format that the tests hold exports to.

### File structure

| Folder | Content |
|---|---|
| `lib/domain` | Note format, filters, font list |
| `lib/data` | The phone's database (drift/SQLite) and files |
| `lib/services` | Sign-in, sync, export and import, pictures and videos, reminders, clean-up |
| `lib/state`, `lib/ui` | State and screens |
| `android/app/src/main/kotlin` | System features: shrinking videos, saving to the album, sorting by stroke count, diagnostics |
| `assets` | Bundled font, terms and privacy policy, icon artwork |
| `tool/icon` | The program that draws the app icon |

### Known limits

- Android 11 and up, portrait, Traditional Chinese only.
- No tables, checkboxes, recordings or PDFs.
- A reminder set on another phone only rings after this phone's app was opened and has synced.

---

## Setup Guide

### Tools

- Flutter 3.50.3 (pinned in `.fvmrc`; [fvm](https://fvm.app/) installs it)
- JDK 17 or later
- Android SDK (platform 37)

### Build and test

1. Get the packages:
   ```bash
   flutter pub get
   ```
2. After changing `lib/data/database.dart`, generate the database code again:
   ```bash
   dart run build_runner build
   ```
3. Check and test:
   ```bash
   flutter analyze
   ```
   ```bash
   flutter test
   ```
4. The random sync test runs 40 rounds by default and can run longer:
   ```bash
   flutter test --dart-define=RUNS=1000 test/services/sync_random_test.dart
   ```
5. Run it on a phone or emulator:
   ```bash
   flutter run
   ```

### Settings

The Google client ID and the backend's address are in `lib/core/env.dart` and can be replaced at build time with `--dart-define=AKN_WEB_CLIENT_ID=…` and `--dart-define=AKN_API_BASE=…`. The signing key's SHA-1 needs an Android client in the same Google Cloud project, or sign-in fails.

### Packaging a release

1. The first time, make the signing key. The script makes `all-know-note-release.jks` and `key.properties` in `android/` (a random password, neither in version control) and prints the SHA-1 for Google Cloud. Back both files up: without them, installed apps can never be updated.
   ```bash
   tool/make_release_key.sh
   ```
2. Build. `build/app/outputs/flutter-apk/app-release.apk` supports all three processor types:
   ```bash
   flutter build apk --release
   ```

Without the key the build stops. To try a release build only, set the environment variable `AKN_ALLOW_DEBUG_SIGNING=1` to sign with the debug key; changing to the real key later means removing the app first, which deletes the notes on that phone.
