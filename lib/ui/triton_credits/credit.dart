import 'package:intl/intl.dart';

class Credit {
  final String feature;
  final String ideaOwner;
  final String devName;
  final DateTime date;

  const Credit({required this.feature, required this.ideaOwner, required this.devName, required this.date});

  factory Credit.fromJson(Map<String, dynamic> json) => Credit(
    feature: json['feature'] as String,
    ideaOwner: json['ideaOwner'] as String,
    devName: _formatDevNames(json['devName']),
    date: DateTime.parse(json['date'] as String),
  );

  static String _formatDevNames(dynamic value) {
    if (value is String) return value;
    final names = (value as List).cast<String>();
    switch (names.length) {
      case 0:
        throw const FormatException('devName must contain at least one developer name.');
      case 1:
        return names.single;
      case 2:
        return names.join(' and ');
      default:
        return '${names.take(names.length - 1).join(', ')}, and ${names.last}';
    }
  }

  String get formattedDate => DateFormat.yMMMMd('en_US').format(date);

  String get description => 'Suggested by $ideaOwner and implemented by $devName on $formattedDate.';
}
