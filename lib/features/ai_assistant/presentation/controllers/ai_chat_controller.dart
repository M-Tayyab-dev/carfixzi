import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import '../../domain/entities/chat_message.dart';
import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/constants/app_constants.dart';
import '../../data/live_platform_context.dart';
import '../../../../core/constants/app_secrets.dart';
import '../../../auth/domain/contracts/auth_repository.dart';

/// GetxController managing the GroqCloud grounded AI chat assistant
class AiChatController extends GetxController {
  final AuthRepository _authRepository;

  AiChatController(this._authRepository);

  final RxList<ChatMessage> messages = <ChatMessage>[].obs;
  final RxBool isLoading = false.obs;
  final RxString errorBanner = ''.obs;

  @override
  void onInit() {
    super.onInit();
    // Welcome message with suggested pilot questions
    messages.add(
      ChatMessage(
        id: 'welcome_01',
        text:
            'Hello! I am CARFIXZI AI Assistant powered by Groq. I can help answer questions regarding certified workshops in Sahiwal, vehicle troubleshooting, service booking guidelines, mobile wash procedures, and cash-on-service policies.\n\nHow can I help your vehicle today?',
        isUser: false,
        timestamp: DateTime.now(),
        suggestedActions: const [
          SuggestedAction(label: '📅 Book a Service Now', route: '/customer/booking'),
          SuggestedAction(label: '📍 Sahiwal Certified Workshops', route: '/customer/workshops'),
          SuggestedAction(label: '🧼 Doorstep Car Wash (Rs 800)', route: '/customer/wash-booking'),
          SuggestedAction(label: '🚨 Emergency Roadside Mechanic', route: '/customer/mobile-mechanic'),
        ],
      ),
    );
  }

  Future<void> sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    final userMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: text.trim(),
      isUser: true,
      timestamp: DateTime.now(),
    );
    messages.add(userMsg);
    isLoading.value = true;
    errorBanner.value = '';

    // Dynamically build smart actions based on user intent
    final lower = text.toLowerCase();
    final List<SuggestedAction> actions = [];
    if (lower.contains('wash') || lower.contains('clean') || lower.contains('detail')) {
      actions.add(const SuggestedAction(label: '🧼 Book Mobile Wash (Rs 800)', route: '/customer/wash-booking'));
    }
    if (lower.contains('emergency') || lower.contains('stuck') || lower.contains('puncture') || lower.contains('battery')) {
      actions.add(const SuggestedAction(label: '🚨 Call Emergency Mechanic', route: '/customer/mobile-mechanic'));
    }
    if (lower.contains('part') || lower.contains('filter') || lower.contains('pad') || lower.contains('oil') || lower.contains('price')) {
      actions.add(const SuggestedAction(label: '🛒 Browse Parts Catalog', route: '/customer/parts'));
    }
    // Always provide direct booking action
    actions.add(const SuggestedAction(label: '📅 Confirm & Book Service', route: '/customer/booking'));
    actions.add(const SuggestedAction(label: '📍 Select Workshop in Sahiwal', route: '/customer/workshops'));

    // 0. Questions about who built the app / which AI it is get the official answer.
    if (AppConstants.isCreditsQuestion(text)) {
      messages.add(
        ChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          text: AppConstants.aiCreditsAnswer,
          isUser: false,
          timestamp: DateTime.now(),
        ),
      );
      isLoading.value = false;
      return;
    }

    // 1. First attempt direct Groq Cloud API
    try {
      final groqResponse = await _queryGroq(text.trim());
      if (groqResponse != null && groqResponse.isNotEmpty) {
        messages.add(
          ChatMessage(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            text: groqResponse,
            isUser: false,
            timestamp: DateTime.now(),
            sources: const [
              SourceCitation(
                title: 'CARFIXZI Pilot Knowledge Base',
                type: 'ai_groq',
              ),
            ],
            suggestedActions: actions,
          ),
        );
        isLoading.value = false;
        return;
      }
    } catch (e) {
      debugPrint('Groq API direct query error: $e');
    }

    // 2. Fallback to Local Python FastAPI backend if available
    try {
      final token = await _authRepository.getIdToken();
      final baseUrl = kIsWeb ? ApiEndpoints.webBaseApiUrl : ApiEndpoints.baseApiUrl;
      final uri = Uri.parse('$baseUrl${ApiEndpoints.aiChat}');

      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              if (token != null) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'message': text.trim(),
              'locale': 'en',
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final answer = data['answer'] as String? ?? 'I could not find an answer in verified records.';
        final rawSources = data['sources'] as List<dynamic>? ?? [];
        final sources = rawSources.map((s) {
          final m = s as Map<String, dynamic>;
          return SourceCitation(
            title: m['title'] ?? 'Verified Record',
            type: m['type'] ?? 'faq',
            route: m['route'],
          );
        }).toList();

        messages.add(
          ChatMessage(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            text: answer,
            isUser: false,
            timestamp: DateTime.now(),
            sources: sources.isNotEmpty ? sources : null,
          ),
        );
        return;
      }
    } catch (_) {}

    // 3. Fallback to offline platform knowledge base
    _handleFallback(
      'CARFIXZI Assistant is currently operating in offline mode. Here is verified help information.',
    );
    isLoading.value = false;
  }

  Future<String?> _queryGroq(String userPrompt) async {
    final uri = Uri.parse(AppSecrets.groqApiUrl);
    final liveData = await LivePlatformContext.load();
    final response = await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer ${AppSecrets.groqApiKey}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': AppSecrets.groqModel,
            'messages': [
              {
                'role': 'system',
                'content':
                    'You are CARFIXZI AI Assistant, the official automotive expert of the CARFIXZI platform serving car and bike owners across Pakistan '
                    '(Sahiwal is the first pilot city, but answer for any city in Pakistan). '
                    'Help with: workshop repairs and diagnostics, doorstep car and bike wash, emergency roadside mechanics, '
                    'genuine spare parts and their prices in PKR, cash-on-service payments (pay after the job is inspected), '
                    'choosing the right service and workshop, and troubleshooting vehicle problems. '
                    'How to answer: 1) First use the live CARFIXZI data below when it is relevant, and name the matching workshops, services and prices. '
                    '2) If the CARFIXZI data does not cover the question (another city, a part or service not listed, general car advice), '
                    'still give a complete helpful answer from your own automotive knowledge, with typical Pakistani market prices in PKR, '
                    'and say that those are general estimates and the workshop will confirm the final price. Never refuse just because data is missing. '
                    'When users want to book, suggest suitable workshops or services and ask if they want to proceed. '
                    'Be polite, friendly and practical. Use short paragraphs and bullet points. Always mention prices in PKR. '
                    'Pilot reference prices: doorstep wash from Rs 800, battery jumpstart Rs 1,200, tyre change Rs 1,500, '
                    'brake pads Rs 2,400-5,500, oil filters Rs 350-800, air filters Rs 450-1,200. '
                    '${AppConstants.aiIdentityRules}'
                    '${liveData.isEmpty ? '' : '\n\nLive CARFIXZI workshops, services and spare parts:\n$liveData'}',
              },
              {
                'role': 'user',
                'content': userPrompt,
              },
            ],
            'temperature': 0.7,
            'max_tokens': 1500,
            'reasoning_effort': 'low',
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 200) {
      final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final choices = json['choices'] as List<dynamic>?;
      if (choices != null && choices.isNotEmpty) {
        final firstChoice = choices[0] as Map<String, dynamic>;
        final message = firstChoice['message'] as Map<String, dynamic>?;
        return message?['content'] as String?;
      }
    } else if (response.statusCode == 404 || response.statusCode == 400) {
      // Retry with fallback model if main model differs
      final fallbackResponse = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer ${AppSecrets.groqApiKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': AppSecrets.groqFallbackModel,
              'messages': [
                {
                  'role': 'system',
                  'content': 'You are CARFIXZI AI Assistant for automotive services across Pakistan. '
                      'Answer from your own automotive knowledge when you have no CARFIXZI data, with prices in PKR. '
                      '${AppConstants.aiIdentityRules}',
                },
                {
                  'role': 'user',
                  'content': userPrompt,
                },
              ],
              'temperature': 0.7,
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (fallbackResponse.statusCode == 200) {
        final json = jsonDecode(utf8.decode(fallbackResponse.bodyBytes)) as Map<String, dynamic>;
        final choices = json['choices'] as List<dynamic>?;
        if (choices != null && choices.isNotEmpty) {
          final firstChoice = choices[0] as Map<String, dynamic>;
          final message = firstChoice['message'] as Map<String, dynamic>?;
          return message?['content'] as String?;
        }
      }
    }
    return null;
  }

  void _handleFallback(String notice) {
    messages.add(
      ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        text:
            '$notice\n\n📌 Quick Answers from Verified Pilot Policy:\n• Workshops: All workshops must be approved by regional Admin before appearing.\n• Payment: Pay in cash directly to the technician or workshop upon satisfactory completion.\n• Disputes: Open an in-app dispute within 48 hours for admin review.',
        isUser: false,
        timestamp: DateTime.now(),
        isError: true,
        suggestedActions: const [
          SuggestedAction(label: 'Browse Verified Workshops', route: '/customer/workshops'),
          SuggestedAction(label: 'Book Service', route: '/customer/booking'),
        ],
      ),
    );
  }
}

