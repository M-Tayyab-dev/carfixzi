import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../constants/api_endpoints.dart';

/// Sends branded CARFIXZI emails through the backend (`POST /email/send`).
/// The backend needs an email provider configured (EMAIL_PROVIDER + EMAIL_API_KEY,
/// or SMTP settings); otherwise it only simulates sending.
class NotificationEmailService {
  static String _escape(String s) => const HtmlEscape().convert(s);

  /// Returns true when the backend reports the email as sent.
  static Future<bool> send({
    required String toEmail,
    required String subject,
    required String headline,
    required String greeting,
    required String bodyHtml,
    String? infoBox,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('${ApiEndpoints.liveApiUrl}/email/send'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'to_email': toEmail,
              'subject': subject,
              'headline': headline,
              'greeting': greeting,
              'body_text': bodyHtml,
              if (infoBox != null) 'info_box': infoBox,
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return false;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['status'] == 'success';
    } catch (e) {
      debugPrint('[NotificationEmailService] Email failed: $e');
      return false;
    }
  }

  /// Email to a workshop owner listing the documents an admin rejected.
  static Future<bool> sendDocumentsRejected({
    required String toEmail,
    required String businessName,
    required Map<String, String> rejectedDocs, // document label -> reason
    String? note,
  }) {
    final items = rejectedDocs.entries
        .map((e) => '<li><strong>${_escape(e.key)}</strong>: ${_escape(e.value)}</li>')
        .join();
    return send(
      toEmail: toEmail,
      subject: 'CARFIXZI: Please re-upload ${rejectedDocs.length} document${rejectedDocs.length == 1 ? '' : 's'}',
      headline: 'Action needed on your application',
      greeting: 'Dear ${_escape(businessName)}',
      bodyHtml: 'Our admin team reviewed your workshop application. The following '
          'document${rejectedDocs.length == 1 ? ' needs' : 's need'} to be uploaded again:'
          '<ul>$items</ul>'
          '${note != null && note.isNotEmpty ? '<p>Admin note: ${_escape(note)}</p>' : ''}'
          'Open the CARFIXZI app, go to <strong>Application Status</strong> and tap '
          '<strong>Re-upload Rejected Documents</strong>. Only these documents are needed.',
      infoBox: 'Your other documents were accepted and do not need to be uploaded again.',
    );
  }

  /// Email to a workshop owner about the final decision.
  static Future<bool> sendDecision({
    required String toEmail,
    required String businessName,
    required String status,
    String? note,
  }) {
    final approved = status == 'Approved';
    return send(
      toEmail: toEmail,
      subject: approved ? 'CARFIXZI: Your workshop is approved' : 'CARFIXZI: Application update',
      headline: approved ? 'Welcome to CARFIXZI!' : 'Application $status',
      greeting: 'Dear ${_escape(businessName)}',
      bodyHtml: approved
          ? 'Your workshop has been verified and is now live on CARFIXZI. Sign in to start receiving bookings.'
          : 'Your workshop application status is now <strong>${_escape(status)}</strong>.'
              '${note != null && note.isNotEmpty ? '<p>Admin note: ${_escape(note)}</p>' : ''}',
    );
  }

  /// Email when an admin revokes or restores a workshop's access.
  static Future<bool> sendAccessChanged({
    required String toEmail,
    required String businessName,
    required bool active,
  }) {
    return send(
      toEmail: toEmail,
      subject: active ? 'CARFIXZI: Your access is restored' : 'CARFIXZI: Your access has been suspended',
      headline: active ? 'Access restored' : 'Access suspended',
      greeting: 'Dear ${_escape(businessName)}',
      bodyHtml: active
          ? 'Your CARFIXZI workshop account is active again and visible to customers.'
          : 'Your CARFIXZI workshop account has been suspended by an admin and is hidden from customers. '
              'Please contact the CARFIXZI team for details.',
    );
  }
}
