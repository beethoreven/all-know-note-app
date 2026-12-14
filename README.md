# 全知筆記 Android App

個人用的筆記 App（Flutter）。筆記可以放圖片、會動的 GIF 和影片，用記事本、星號與標籤整理。文字存在手機上；登入 Google 後，可以同步到使用者自己的 Google 雲端硬碟，圖片與影片上傳後手機上只留最近看過的。

這個 repo 是 [all-know-note](https://github.com/beethoreven/all-know-note) 的一部分，規格寫在那裡的 `docs/SPEC.md`。

## 組成

| 資料夾 | 內容 |
|---|---|
| `lib/domain` | 筆記的資料格式、篩選條件、字體清單 |
| `lib/data` | 手機上的資料庫（drift／SQLite）與檔案 |
| `lib/services` | 登入、雲端同步、匯出匯入、圖片與影片、暫存清理 |
| `lib/state`、`lib/ui` | 狀態與畫面 |
| `android/app/src/main/kotlin` | 系統功能：影片壓縮、筆畫排序、除錯資料 |
| `assets` | 內建字型、使用者條款與隱私權政策、圖示原圖 |
| `tool/icon` | 產生 App 圖示的程式 |

## 需要的工具

- Flutter 3.50.3（版本寫在 `.fvmrc`，可以用 [fvm](https://fvm.app/) 安裝）
- JDK 17 以上
- Android SDK；App 支援 Android 11（API 30）以上

## 建置與測試

```bash
flutter pub get
```

改過 `lib/data/database.dart` 之後要重新產生資料庫程式：

```bash
dart run build_runner build
```

檢查與測試：

```bash
flutter analyze
```

```bash
flutter test
```

同步的隨機測試預設跑 40 輪，可以加長：

```bash
flutter test --dart-define=RUNS=1000 test/services/sync_random_test.dart
```

在手機或模擬器上執行：

```bash
flutter run
```

## 設定

Google 登入的用戶端 ID 與後端網址寫在 `lib/core/env.dart`，也可以在建置時用 `--dart-define=AKN_WEB_CLIENT_ID=…` 與 `--dart-define=AKN_API_BASE=…` 換掉。Android 用戶端要在同一個 Google Cloud 專案裡，用套件名稱 `tw.com.tutorarthur.allknownote` 和簽章金鑰的 SHA-1 建立。

## 打包正式版

1. 把簽章金鑰的資訊寫進 `android/key.properties`（不進版控）：`storeFile`、`storePassword`、`keyAlias`、`keyPassword`。
2. 建置，產生的檔案在 `build/app/outputs/flutter-apk/app-release.apk`，同時支援三種處理器：

```bash
flutter build apk --release
```

沒有金鑰時會停下來。只想在自己的模擬器上試正式版，可以設定環境變數 `AKN_ALLOW_DEBUG_SIGNING=1`。
