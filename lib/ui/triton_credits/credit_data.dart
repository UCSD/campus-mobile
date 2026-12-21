import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:campus_mobile_experimental/ui/triton_credits/credit.dart';

Future<List<Credit>> loadCredits() async {
  // V2 can replace this asset read with a hosted JSON request.
  final source = await rootBundle.loadString('lib/ui/triton_credits/credits.json');
  return (jsonDecode(source) as List).map((entry) => Credit.fromJson(entry as Map<String, dynamic>)).toList();
}
