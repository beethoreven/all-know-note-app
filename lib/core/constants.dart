/// Limits and timings in one place.
library;

abstract final class Limits {
  /// Title: optional, single line, at most 100 characters (an emoji counts as one).
  static const titleMaxChars = 100;

  static const notebookNameMaxChars = 30;
  static const tagMaxChars = 20;
  static const tagsPerNote = 20;

  /// User name shown as「名字的筆記」: at most 8 characters.
  static const userNameMaxChars = 8;

  static const searchMaxChars = 50;

  /// Pictures added in one go. A note itself takes any number.
  static const picturesAtOnce = 10;

  /// The largest files a note takes: a moving picture is held in memory while it plays.
  static const animationMaxBytes = 50 * 1024 * 1024;
  static const originalMaxBytes = 100 * 1024 * 1024;

  /// Feedback: description ≤ 1000 characters, 3 a day, unsent reports kept 30 days
  /// and retried at most 5 times a day.
  static const feedbackMaxChars = 1000;
  static const feedbackPerDay = 3;
  static const feedbackQueueDays = 30;
  static const feedbackRetriesPerDay = 5;

  /// Update checks (automatic and by hand together): 10 a day per account, counted by the server.
  /// Only shown to the user; the server's count is what decides.
  static const checksPerDay = 10;
}

abstract final class Timing {
  /// A note in the trash is deleted for good after this long.
  static const trashKeep = Duration(days: 30);

  /// While writing, an unsaved draft is written to the phone this often.
  static const draftSaveInterval = Duration(seconds: 3);

  /// Cloud: compare with the cloud on opening the app or returning to it, at most once a minute;
  /// failed syncs retry every 5 minutes, at most 10 times per half day.
  static const syncMinInterval = Duration(minutes: 1);
  static const syncRetryInterval = Duration(minutes: 5);
  static const syncRetriesPerHalfDay = 10;

  /// The end of every temporary file, whatever it is. For an image or video that is in the cloud it counts
  /// from when somebody last looked at the phone's copy (or added it).
  static const cacheKeep = Duration(days: 7);

  /// A file in the user's Drive that no note uses goes to Drive's trash once it has been there this long.
  static const cloudUnusedKeep = Duration(days: 7);

  /// Returning to the app clears what is over by its age at most this often.
  static const housekeepingInterval = Duration(hours: 1);

  /// A `.part` file untouched for this long belongs to work that is over (the app was closed during
  /// it): nothing writes to one that rarely.
  static const partAbandoned = Duration(hours: 1);

  /// Bringing every image and video back from the cloud can break off part-way. What is back stays on
  /// the phone for this long, so that the next try goes on from there.
  static const switchOffGoesOn = Duration(days: 1);

  /// Daily check failures: at least 2 hours apart, at most 5 retries a day.
  static const dailyCheckRetryGap = Duration(hours: 2);
  static const dailyCheckRetriesPerDay = 5;

  /// The diagnostic log keeps 7 days, at most 2 MB.
  static const logRetention = Duration(days: 7);
  static const logMaxBytes = 2 * 1024 * 1024;

  /// "The app closed unexpectedly last time" is offered at most once a day.
  static const crashPromptGap = Duration(days: 1);
}

/// Feedback attachment limits; always below the server's (1 MiB compressed, 4 MiB decompressed).
abstract final class FeedbackSpec {
  static const logcatLines = 500;
  static const traceMaxBytes = 512 * 1024;
  static const uploadMaxCompressed = 1000 * 1000;
}

/// An image shown from the cloud waits at most this long, then shows 「無法顯示」 instead of spinning
/// forever; the next time it's opened it tries again.
abstract final class ImageSpec {
  static const loadTimeout = Duration(seconds: 45);
}

/// Note videos.
abstract final class VideoSpec {
  /// A video in a note is at most this long; a longer one is trimmed when it is added.
  static const maxLength = Duration(minutes: 2);

  /// The shortest piece the trim screen lets through.
  static const minLength = Duration(seconds: 1);

  /// Stored videos are H.264 at this many bits per pixel per frame (about 2 Mbit/s at 1080×608,
  /// 30 frames a second), never below [minBitrate]; frames above [maxFrameRate] are dropped.
  static const bitsPerPixelPerFrame = 0.1;
  static const minBitrate = 400 * 1000;
  static const maxFrameRate = 30;

  /// Sound is AAC at this bitrate when it has to be re-encoded.
  static const audioBitrate = 128 * 1000;

  /// The cover (first frame) is stored as a JPEG of this quality, like other note images.
  static const coverQuality = 85;

  /// Playing a video that is only in the cloud downloads it first (tens of megabytes), waiting at
  /// most this long.
  static const loadTimeout = Duration(minutes: 10);
}

/// Editor formatting choices.
abstract final class EditorSpec {
  /// Font sizes in points. Stored in the note as the point number ("12").
  static const fontSizes = [8, 10, 12, 14, 16, 18, 20];
  static const defaultFontSize = 12;

  /// Points are drawn at 4/3 logical pixels each (the CSS pt→px ratio), so 12 pt reads like
  /// body text in other apps. Applied as a text scale around the body only; images aren't scaled.
  static const pointToPixel = 4 / 3;

  /// The built-in font. Not deletable, and the fallback for anything missing.
  static const defaultFontFamily = 'NotoSansTC';
  static const defaultFontName = 'Noto Sans TC';
}
