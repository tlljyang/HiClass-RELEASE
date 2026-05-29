import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../config/ai_config.dart';

class AiService {
  final AiConfig config;
  late final http.Client _client;

  AiService(this.config) {
    final ioClient = HttpClient()
      ..badCertificateCallback = (_, __, ___) => true;
    _client = IOClient(ioClient);
  }

  Future<String> searchSearXng(String query) async {
    if (config.searXngUrl.isEmpty) return '[Debug] SearXNG URL is empty, skipping web search.\n';
    try {
      final url = '${config.searXngUrl}?q=${Uri.encodeQueryComponent(query)}&format=json';
      final resp = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) return '[Debug] SearXNG returned status ${resp.statusCode}\n';

      final doc = jsonDecode(resp.body) as Map<String, dynamic>;
      final results = doc['results'] as List<dynamic>? ?? [];

      final sb = StringBuffer();
      var count = 0;
      for (final item in results) {
        if (count >= config.maxResults) break;
        final itemMap = item as Map<String, dynamic>;
        final title = itemMap['title'] as String? ?? '';
        final content = itemMap['content'] as String? ?? '';
        sb.writeln('[${count + 1}] $title');
        sb.writeln(content);
        sb.writeln();
        count++;
      }
      return sb.toString();
    } catch (e) {
      return '[Debug] SearXNG search failed: $e\n';
    }
  }

  Future<String> ask(String question, String searchContext) async {
    final prompt = StringBuffer();
    prompt.writeln('Answer the following question concisely and helpfully.');
    if (searchContext.isNotEmpty) {
      prompt.writeln();
      prompt.writeln('Here are some web search results for reference:');
      prompt.writeln(searchContext);
    }
    prompt.writeln();
    prompt.writeln('Question: $question');

    final body = jsonEncode({
      'model': config.model,
      'input': [
        {
          'role': 'user',
          'content': [
            {'type': 'input_text', 'text': prompt.toString()}
          ]
        }
      ]
    });

    final req = http.Request('POST', Uri.parse(config.apiUrl));
    req.headers['Authorization'] = 'Bearer ${config.apiKey}';
    req.headers['Content-Type'] = 'application/json';
    req.body = body;

    final resp = await _client.send(req);
    final responseBody = await resp.stream.bytesToString();

    if (resp.statusCode != 200) {
      return '[Debug] API returned HTTP ${resp.statusCode}\n'
          '[Debug] Response body: ${responseBody.length > 500 ? responseBody.substring(0, 500) + "..." : responseBody}\n'
          '[Debug] Request URL: ${config.apiUrl}\n'
          '[Debug] Model: ${config.model}';
    }

    final json = jsonDecode(responseBody) as Map<String, dynamic>;

    final output = json['output'] as List<dynamic>? ?? [];
    for (final item in output) {
      final itemMap = item as Map<String, dynamic>;
      final content = itemMap['content'] as List<dynamic>?;
      if (content != null) {
        for (final c in content) {
          final cMap = c as Map<String, dynamic>;
          if (cMap.containsKey('text')) {
            return cMap['text'] as String? ?? '(empty response)';
          }
        }
      }
    }
    return '[Debug] No text in API response.\n'
        '[Debug] Full response: ${responseBody.length > 500 ? responseBody.substring(0, 500) + "..." : responseBody}';
  }

  Future<String> askAboutTeacher(String teacherName, String courseContext) async {
    final searchResults = await searchSearXng('$teacherName UIC BNBU professor');
    var question = 'Who is teacher $teacherName? Please introduce this person as a university instructor.';
    if (courseContext.isNotEmpty) {
      question += ' They teach the following courses: $courseContext.';
    }
    question += ' If you don\'t have specific information about this person, give a general introduction based on the courses they teach and the search results provided.';
    return await ask(question, searchResults);
  }

  Future<String> askAboutCourse(String courseCode, String courseTitle) async {
    final searchResults = await searchSearXng('$courseTitle UIC BNBU course syllabus');
    var question = 'What is the course "$courseTitle"? Please describe the typical course content, key topics, syllabus, and learning objectives for this university course.';
    if (courseCode.isNotEmpty) {
      question += ' The course code is $courseCode.';
    }
    return await ask(question, searchResults);
  }
}
