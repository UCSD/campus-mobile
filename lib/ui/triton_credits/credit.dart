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
    devName: json['devName'] as String,
    date: DateTime.parse(json['date'] as String),
  );

  String get formattedDate => DateFormat.yMMMMd('en_US').format(date);

  String get description => '$feature was suggested by $ideaOwner and implemented by $devName on $formattedDate.';
}
