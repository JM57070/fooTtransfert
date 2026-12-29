Map<String, dynamic>? asMap(dynamic value) =>
    value is Map<String, dynamic> ? value : null;

List<Map<String, dynamic>> asMapList(dynamic value) {
  if (value is! List) return [];
  return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
}

int intValue(dynamic value) => value is num ? value.toInt() : 0;

String matchStatusLabel(String status) => switch (status) {
  'live' => 'En direct',
  'finished' => 'Terminé',
  'postponed' => 'Reporté',
  'cancelled' => 'Annulé',
  _ => 'À venir',
};

String formatMatchDate(DateTime? date) {
  if (date == null) return 'Horaire à confirmer';
  const weekdays = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  const months = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  return '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]} ${date.year}';
}
