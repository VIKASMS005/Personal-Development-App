import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:grow_personal_dev/ai/ai_service.dart';
import 'package:grow_personal_dev/models/chat_message.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const reply =
      'data: {"candidates":[{"content":{"parts":[{"thought":true,"text":"hidden"},{"text":"O"}]}}]}\n\ndata: {"candidates":[{"content":{"parts":[{"text":"K"}]}}]}\n\n';
  test('setup placeholders do not count as configured credentials', () async {
    final ai = AiService(
        apiKey: 'your_gemini_api_key',
        client: MockClient((_) async => fail('unexpected network request')));
    expect(ai.isConfigured, isFalse);
    expect(await ai.checkAvailability(), isFalse);
  });
  test(
      'test and chat use the working model, stream only answer text and skip welcome',
      () async {
    final paths = <String>[];
    final ai = AiService(
        apiKey: '',
        client: MockClient((req) async {
          paths.add(req.url.path);
          expect(req.headers['x-goog-api-key'], 'temporary');
          expect(req.url.toString(), isNot(contains('temporary')));
          expect(req.url.host, 'generativelanguage.googleapis.com');
          final messages = jsonDecode(req.body)['contents'] as List;
          expect(messages.first['role'], 'user');
          if (paths.length <= 2) {
            expect(messages.single['parts'][0]['text'], 'Reply with OK.');
          }
          if (paths.length == 1) return http.Response('missing', 404);
          return http.Response(reply, 200);
        }));
    await ai.testConnection(candidate: ' temporary ');
    final seen = <String>[];
    final result = await ai.streamResponse(
        userMessage: 'Hello',
        history: [ChatMessage(sender: 'bot', text: 'Welcome')],
        onToken: (_, s) => seen.add(s));
    expect(result, 'OK');
    expect(seen, ['O', 'OK']);
    expect(paths, hasLength(3));
    expect(paths.first, isNot(paths[1]));
    expect(paths[1], paths.last);
  });
  for (final entry in {
    400: 'rejected the API key',
    403: 'denied access',
    429: 'quota',
    503: 'temporarily unavailable',
    200: 'no text',
    404: 'No compatible'
  }.entries) {
    test('safe error for HTTP ${entry.key} and preserve previous key',
        () async {
      final ai = AiService(
          apiKey: 'old',
          client: MockClient((req) async {
            if (req.headers['x-goog-api-key'] == 'old') {
              return http.Response(reply, 200);
            }
            return http.Response(
                entry.key == 400 ? 'API_KEY_INVALID secret' : 'secret',
                entry.key);
          }));
      await expectLater(
          ai.testConnection(candidate: 'secret'),
          throwsA(isA<AiUnavailableException>().having(
              (e) => e.reason,
              'reason',
              allOf(contains(entry.value), isNot(contains('secret'))))));
      expect(await ai.checkAvailability(), isTrue);
    });
  }
}
