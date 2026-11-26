/// Preferencias de viaje revisadas por el usuario antes de crear el borrador.
class ItineraryDraft {
  factory ItineraryDraft({
    required String name,
    required String destination,
    required DateTime start,
    required DateTime end,
    required int budgetCents,
    required Iterable<String> interests,
  }) {
    final labels = interests.map((value) => value.trim()).toSet();
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    if (!validTitle(name) ||
        !validTitle(destination) ||
        start.year < 1 ||
        end.year > 9999 ||
        last.isBefore(first) ||
        !validBudget(budgetCents) ||
        labels.isEmpty ||
        labels.contains('')) {
      throw const FormatException('Las preferencias del viaje no son válidas.');
    }
    return ItineraryDraft._(
      name.trim(),
      destination.trim(),
      first,
      last,
      budgetCents,
      List.unmodifiable(labels),
    );
  }

  const ItineraryDraft._(
    this.name,
    this.destination,
    this.start,
    this.end,
    this.budgetCents,
    this.interests,
  );

  final String name;
  final String destination;
  final DateTime start;
  final DateTime end;
  final int budgetCents;
  final List<String> interests;

  num get budget => budgetCents / 100;
  Map<String, Object> get preferences => {'intereses': interests};

  static bool validTitle(String? value) {
    final title = value?.trim() ?? '';
    return title.isNotEmpty && title.runes.length <= 150;
  }

  static bool validBudget(int? cents) =>
      cents != null && cents >= 0 && cents <= 9999999999;

  static String calendarDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
