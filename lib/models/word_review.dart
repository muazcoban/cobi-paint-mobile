import 'dart:math' as math;

/// When a word the child has met comes back (spaced repetition; second
/// learning round, 10 Dec 2026). One meeting with a new word does not
/// stick at two or three (Horst and Samuelson 2008), and hearings spread
/// over days teach more than the same hearings in one sitting (Vlach et al.
/// 2008, 2014). So each word keeps the day it was last heard on time and
/// how many such days it has had; the next one is due 1, 3, 7 and 14 days
/// later, then every 30 days. Hearing it again before then changes nothing.
///
/// Nothing of this is shown to the child (no count, no calendar, no "words
/// left"): it only decides which word "listen and find" asks for and which
/// words the Parents' Say Together list puts first. It stays on the device.
class WordReview {
  const WordReview({required this.step, required this.day});

  /// A word met now for the first time, or heard for the first time since
  /// this record was kept (words met before it have none and are due).
  factory WordReview.first(DateTime now) => WordReview(step: 0, day: dayOf(now));

  /// Days from one hearing on time to the next.
  static const intervals = [1, 3, 7, 14, 30];

  /// How many hearings on time the word has had after the first, counted
  /// up to the last interval (it waits 30 days from then on).
  final int step;

  /// The calendar day it was last heard on time, at local midnight.
  final DateTime day;

  static DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

  /// The first day it is due again. Counted in calendar days, so a word
  /// heard at night is due the next morning and a clock change moves nothing.
  DateTime get due => DateTime(day.year, day.month, day.day + intervals[math.min(step, intervals.length - 1)]);

  /// Due on or after [due]. A day after today (the clock was set forward,
  /// then back) also counts as due, so the word never sticks until then.
  bool isDue(DateTime now) => day.isAfter(dayOf(now)) || !dayOf(now).isBefore(due);

  /// A hearing at [now]: the next step when the word was due, else the same.
  /// A day after today is only pulled back to today, the step unchanged.
  /// The step stops at the last interval, so a long life never overflows.
  WordReview heard(DateTime now) {
    final today = dayOf(now);
    if (day.isAfter(today)) return WordReview(step: step, day: today);
    if (!isDue(now)) return this;
    return WordReview(step: math.min(step + 1, intervals.length - 1), day: today);
  }

  Map<String, Object> toJson() => {
        'step': step,
        'day': '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
      };

  /// Null for a value this version cannot read; the word is then simply due.
  static WordReview? fromJson(Object? json) {
    if (json is! Map) return null;
    final step = json['step'];
    final day = DateTime.tryParse('${json['day']}');
    if (step is! int || step < 0 || day == null || day.year < 2000 || day.year > 9999) return null;
    return WordReview(step: math.min(step, intervals.length - 1), day: dayOf(day));
  }
}
