import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import '../constants/ai_prompts.dart';
import '../models/chat_message.dart' as grow;

class AiUnavailableException implements Exception {
  final String reason;
  final bool isNetworkIssue;
  const AiUnavailableException(this.reason, {this.isNetworkIssue = false});
}

class AiService {
  static final instance = AiService();
  final http.Client _client;
  final String? _configuredKey;
  String? _sessionKey;
  String? _workingModel;
  AiService({http.Client? client, String? apiKey})
      : _client = client ?? http.Client(),
        _configuredKey = apiKey;

  static String cleanKey(String? raw) {
    final key =
        (raw ?? '').trim().replaceAll(RegExp(r'''^["']|["']$'''), '').trim();
    if (['your_gemini_api_key', 'your_gemini_api_key_here', 'your_key']
        .contains(key.toLowerCase())) {
      return '';
    }
    return key;
  }

  String get _key {
    if (_sessionKey != null) return _sessionKey!;
    if (_configuredKey != null) return cleanKey(_configuredKey);
    const define = String.fromEnvironment('GEMINI_API_KEY');
    if (cleanKey(define).isNotEmpty) return cleanKey(define);
    return cleanKey(
        dotenv.isInitialized ? dotenv.maybeGet('GEMINI_API_KEY') : null);
  }

  bool get isConfigured => _key.isNotEmpty;

  static const _models = [
    'gemini-3.6-flash',
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
    'gemini-2.5-flash'
  ];
  static const _timeout = Duration(seconds: 35);

  static Map<String, Object> _turn(String role, String text) => {
        'role': role,
        'parts': [
          {'text': text}
        ]
      };

  Future<String> streamResponse({
    required String userMessage,
    required List<grow.ChatMessage> history,
    String? contextBlock,
    required void Function(String token, String accumulated) onToken,
  }) async {
    final recent = history.where((m) => m.text.trim().isNotEmpty).toList();
    final turns = recent
        .skip(recent.length > 16 ? recent.length - 16 : 0)
        .skipWhile((m) => !m.isUser);
    final contents = [
      for (final m in turns) _turn(m.isUser ? 'user' : 'model', m.text),
      _turn(
          'user',
          contextBlock == null
              ? userMessage
              : '$contextBlock\n\nUser question: $userMessage'),
    ];
    return _generate(_key, contents, onToken);
  }

  // Only a successful probe replaces the current key. Never persist it in chat.
  Future<String> testConnection({String? candidate}) async {
    final key = cleanKey(candidate).isEmpty ? _key : cleanKey(candidate);
    await _generate(key, [_turn('user', 'Reply with OK.')], (_, __) {});
    if (cleanKey(candidate).isNotEmpty) _sessionKey = key;
    return 'Gemini replied using $_workingModel.';
  }

  Future<bool> checkAvailability() async {
    try {
      await testConnection();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String> _generate(String key, List<Map<String, Object>> contents,
      void Function(String, String) emit) async {
    if (key.isEmpty) {
      throw const AiUnavailableException(AiPrompts.apiKeyMissingMessage);
    }
    if (RegExp(r'\s').hasMatch(key)) {
      throw const AiUnavailableException('Remove spaces from your Gemini key.');
    }
    final body = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': AiPrompts.baseSystemPrompt}
        ]
      },
      'contents': contents,
      'generationConfig': {'maxOutputTokens': 4096},
    });
    final models = {if (_workingModel != null) _workingModel!, ..._models};
    for (final model in models) {
      final output = StringBuffer();
      try {
        final uri = Uri.https('generativelanguage.googleapis.com',
            '/v1beta/models/$model:streamGenerateContent', {'alt': 'sse'});
        final req = http.Request('POST', uri)
          ..followRedirects = false
          ..headers.addAll({
            'Content-Type': 'application/json; charset=utf-8',
            'x-goog-api-key': key
          })
          ..body = body;
        final response = await _client.send(req).timeout(_timeout);
        if (response.statusCode != 200) {
          final error = await response.stream.bytesToString().timeout(_timeout);
          final code = response.statusCode;
          if (code == 404 ||
              (code == 400 &&
                  error.contains('is not supported for generateContent'))) {
            continue;
          }
          throw _failure(code, error);
        }
        final lines = response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .timeout(_timeout);
        await for (final line in lines) {
          if (!line.startsWith('data:')) continue;
          final data = line.substring(5).trim();
          if (data == '[DONE]') break;
          if (data.isEmpty) continue;
          final chunk = jsonDecode(data) as Map<String, dynamic>;
          if (chunk['error'] != null) {
            throw _failure(chunk['error']['code'] ?? 500, data);
          }
          final candidate = (chunk['candidates'] as List?)?.firstOrNull;
          if (chunk['promptFeedback']?['blockReason'] != null ||
              candidate?['finishReason'] == 'SAFETY') {
            throw const AiUnavailableException(
                'Gemini blocked this response. Try rephrasing the question.');
          }
          for (final part in candidate?['content']?['parts'] ?? const []) {
            final text = part['text'];
            if (part['thought'] == true || text is! String || text.isEmpty) {
              continue;
            }
            output.write(text);
            emit(text, output.toString());
          }
        }
        if (output.toString().trim().isEmpty) {
          throw const AiUnavailableException(
              'Gemini returned no text. Try a shorter request.');
        }
        _workingModel = model;
        return output.toString();
      } on AiUnavailableException {
        rethrow;
      } on TimeoutException {
        throw const AiUnavailableException(
            'Gemini timed out. Please try again.');
      } on IOException {
        throw const AiUnavailableException(
            'Could not connect to Gemini. Check your network.',
            isNetworkIssue: true);
      } on http.ClientException {
        throw const AiUnavailableException(
            'Could not connect to Gemini. Check your network.',
            isNetworkIssue: true);
      } catch (_) {
        throw const AiUnavailableException(
            'Unexpected Gemini response. Please try again.');
      }
    }
    throw const AiUnavailableException(
        'No compatible Gemini Flash model was available for this project.');
  }

  // Raw errors may echo credentials or personal data. Only surface safe messages.
  static AiUnavailableException _failure(int code, String body) {
    final lower = body.toLowerCase();
    if (code == 401 ||
        lower.contains('api_key_invalid') ||
        lower.contains('api key not valid') ||
        lower.contains('api key expired') ||
        lower.contains('reported as leaked')) {
      return const AiUnavailableException(
          'Gemini rejected the API key. Check or replace it in Google AI Studio.');
    }
    if (code == 429) {
      return const AiUnavailableException(
          'Gemini quota or rate limit reached. Wait before retrying and check your project quota.');
    }
    if (code == 403) {
      return const AiUnavailableException(
          'Gemini denied access. Check project permissions and API key restrictions.');
    }
    if (code >= 500) {
      return const AiUnavailableException(
          'Gemini is temporarily unavailable. Please try again later.');
    }
    if (lower.contains('user location')) {
      return const AiUnavailableException(
          'Gemini is unavailable in your region.');
    }
    return AiUnavailableException(
        'Gemini rejected the request (HTTP $code). Try a shorter message or a new chat.');
  }
}
