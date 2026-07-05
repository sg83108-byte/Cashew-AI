import 'dart:convert';
import 'package:budget/struct/settings.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:http/http.dart' as http;

// Thrown when generating an AI summary fails. [message] is safe to show to the
// user (it never contains the API key).
class AISummaryException implements Exception {
  final String message;
  AISummaryException(this.message);
  @override
  String toString() => message;
}

// Calls the Anthropic Messages API to turn the aggregated spending data
// ([promptData]) into a short natural-language summary of the user's spending
// habits. The user supplies their own API key, stored in appStateSettings.
Future<String> generateSpendingSummary(String promptData) async {
  final String apiKey = (appStateSettings["aiApiKey"] ?? "").toString().trim();
  if (apiKey.isEmpty) {
    throw AISummaryException("ai-summary-missing-key".tr());
  }

  final String model =
      (appStateSettings["aiModel"] ?? "claude-opus-4-8").toString();

  const String systemPrompt =
      "You are a personal finance assistant. Given a summary of a user's "
      "spending and income over a period, write a concise, friendly analysis "
      "of their spending habits. Highlight the largest spending categories, "
      "any notable patterns, the balance between income and expenses, and give "
      "one or two practical, non-judgmental suggestions. Use short paragraphs "
      "or bullet points. Do not restate every number; focus on insights.";

  http.Response response;
  try {
    response = await http.post(
      Uri.parse("https://api.anthropic.com/v1/messages"),
      headers: {
        "x-api-key": apiKey,
        "anthropic-version": "2023-06-01",
        "content-type": "application/json",
        // Allow the request to work from the Flutter web build (browsers block
        // the Anthropic API without this opt-in header); ignored on native.
        "anthropic-dangerous-direct-browser-access": "true",
      },
      body: json.encode({
        "model": model,
        "max_tokens": 1024,
        "system": systemPrompt,
        "messages": [
          {
            "role": "user",
            "content": "Here is my spending summary:\n\n$promptData",
          }
        ],
      }),
    );
  } catch (e) {
    throw AISummaryException("ai-summary-network-error".tr());
  }

  if (response.statusCode != 200) {
    String detail = "";
    try {
      final decoded = json.decode(response.body);
      detail = decoded?["error"]?["message"]?.toString() ?? "";
    } catch (_) {}
    throw AISummaryException(
      "ai-summary-request-failed".tr(namedArgs: {
        "code": response.statusCode.toString(),
      }) +
          (detail.isNotEmpty ? "\n$detail" : ""),
    );
  }

  try {
    final decoded = json.decode(utf8.decode(response.bodyBytes));
    final List<dynamic> content = decoded["content"] ?? [];
    final buffer = StringBuffer();
    for (final block in content) {
      if (block is Map && block["type"] == "text") {
        buffer.write(block["text"] ?? "");
      }
    }
    final result = buffer.toString().trim();
    if (result.isEmpty) {
      throw AISummaryException("ai-summary-empty-response".tr());
    }
    return result;
  } on AISummaryException {
    rethrow;
  } catch (e) {
    throw AISummaryException("ai-summary-parse-error".tr());
  }
}
