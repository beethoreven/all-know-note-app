import '../core/text.dart';
import '../core/time.dart';
import 'note.dart';

enum NoteSort {
  updated('updated', '最近修改'),
  created('created', '建立時間'),
  title('title', '標題');

  const NoteSort(this.code, this.label);

  final String code;
  final String label;

  static NoteSort parse(String? code) => values.firstWhere((s) => s.code == code, orElse: () => updated);
}

/// Where to look for the text.
enum SearchScope {
  all('全部'),
  title('標題'),
  body('內文');

  const SearchScope(this.label);

  final String label;
}

/// Days from [from] to [to], both included; null leaves that side open.
class DayRange {
  const DayRange(this.from, this.to);

  final Day? from;
  final Day? to;

  /// The first moment, and the first moment after it, in ms.
  int? get startMs => from == null ? null : _ms(from!);
  int? get endMs => to == null ? null : _ms(to!.addDays(1));

  static int _ms(Day d) => d.asUtc.subtract(TimeRules.taipeiOffset).millisecondsSinceEpoch;

  String get label => from == null && to == null
      ? '不限'
      : from == to
          ? _short(from!)
          : '${from == null ? '' : _short(from!)}～${to == null ? '' : _short(to!)}';

  static String _short(Day d) => d.label.split('（').first;

  @override
  bool operator ==(Object other) => other is DayRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// Which notes a list shows. Everything set has to hold; the kinds in [media] are alternatives.
class NoteFilter {
  const NoteFilter(
      {this.text = '',
      this.scope = SearchScope.all,
      this.notebookId,
      this.tag,
      this.created,
      this.updated,
      this.starred = false,
      this.hasReminder = false,
      this.media = const {},
      this.trashed = false});

  /// Ends trimmed; spaces in the middle must match exactly; English letters match in either case.
  final String text;
  final SearchScope scope;
  final String? notebookId;
  final String? tag;
  final DayRange? created;
  final DayRange? updated;
  final bool starred;
  final bool hasReminder;

  /// [MediaKind.image], [MediaKind.animation], [MediaKind.video].
  final Set<MediaKind> media;

  /// The trash instead of the notes.
  final bool trashed;

  String get query => TextRules.clean(text);

  /// Nothing to look for.
  bool get isEmpty =>
      query.isEmpty &&
      notebookId == null &&
      tag == null &&
      created == null &&
      updated == null &&
      !starred &&
      !hasReminder &&
      media.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is NoteFilter &&
      other.query == query &&
      other.scope == scope &&
      other.notebookId == notebookId &&
      other.tag == tag &&
      other.created == created &&
      other.updated == updated &&
      other.starred == starred &&
      other.hasReminder == hasReminder &&
      other.media.length == media.length &&
      other.media.containsAll(media) &&
      other.trashed == trashed;

  @override
  int get hashCode => Object.hash(query, scope, notebookId, tag, created, updated, starred, hasReminder,
      Object.hashAllUnordered(media), trashed);
}
