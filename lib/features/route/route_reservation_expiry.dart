import 'dart:convert';

class RouteReservationExpiry {
  RouteReservationExpiry._();

  static const duration = Duration(hours: 1);

  static bool hasExpired(DateTime expiresAt, DateTime now) =>
      !expiresAt.isAfter(now);

  static Map<int, DateTime> decode(String? value) {
    if (value == null || value.isEmpty) return {};
    try {
      final parsed = jsonDecode(value);
      if (parsed is! Map<String, dynamic>) return {};
      return {
        for (final entry in parsed.entries)
          if (int.tryParse(entry.key) case final int id)
            if (entry.value is String)
              if (DateTime.tryParse(entry.value as String)
                  case final DateTime expiresAt)
                id: expiresAt,
      };
    } on FormatException {
      return {};
    }
  }

  static String encode(Map<int, DateTime> values) => jsonEncode({
    for (final entry in values.entries)
      entry.key.toString(): entry.value.toUtc().toIso8601String(),
  });
}
