import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/ai_config.dart';
import '../services/ai_service.dart';

final aiConfigProvider = Provider<AiConfig>((ref) => AiConfig.load());

final aiServiceProvider = Provider<AiService?>((ref) {
  final config = ref.watch(aiConfigProvider);
  if (config.apiUrl.isEmpty) return null;
  return AiService(config);
});

enum AiQueryType { teacher, course }

class AiQuery {
  final AiQueryType type;
  final String identifier;
  final String? extra;

  AiQuery({required this.type, required this.identifier, this.extra});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiQuery &&
          type == other.type &&
          identifier == other.identifier &&
          extra == other.extra;

  @override
  int get hashCode => Object.hash(type, identifier, extra);
}

final aiResponseProvider = FutureProvider.family<String, AiQuery>((ref, query) async {
  final service = ref.watch(aiServiceProvider);
  if (service == null) return 'AI service not configured.\n\n[Debug] ai_config.dart: apiUrl is empty. Please set a valid API URL.';

  final debugInfo = StringBuffer();
  debugInfo.writeln('[Debug] API URL: ${service.config.apiUrl}');
  debugInfo.writeln('[Debug] Model: ${service.config.model}');
  debugInfo.writeln('[Debug] SearXNG URL: ${service.config.searXngUrl}');
  debugInfo.writeln('[Debug] Query type: ${query.type.name}');
  debugInfo.writeln('[Debug] Identifier: ${query.identifier}');
  debugInfo.writeln('[Debug] Extra: ${query.extra ?? "(none)"}');
  debugInfo.writeln();

  try {
    final Future<String> Function(String, String) askFn =
        query.type == AiQueryType.teacher
            ? service.askAboutTeacher
            : service.askAboutCourse;

    final result = await askFn(query.identifier, query.extra ?? '')
        .timeout(const Duration(minutes: 1), onTimeout: () {
      return '${debugInfo}[TIMEOUT] AI request timed out after 60 seconds.\n\n'
          'Possible causes:\n'
          '1. API server is unreachable or slow\n'
          '2. Network connection issue\n'
          '3. API key may be invalid or rate-limited\n\n'
          'Debug info above may help diagnose the issue.';
    });

    return result;
  } catch (e, st) {
    return '${debugInfo}[ERROR] $e\n\nStack trace:\n$st';
  }
});
