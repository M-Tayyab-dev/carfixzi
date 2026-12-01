import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Queues branded CARFIXZI emails in the Firestore `mail` collection.
///
/// No login token is sent anywhere: Firestore security rules only let active
/// admins add documents to `mail`, and the Firebase "Trigger Email from
/// Firestore" extension (firebase/firestore-send-email) delivers them.
class NotificationEmailService {
  static String _escape(String s) => const HtmlEscape().convert(s);

  static String _template({
    required String headline,
    required String greeting,
    required String bodyHtml,
    String? infoBox,
  }) {
    final info = infoBox == null
        ? ''
        : '<div style="margin-top:16px;padding:12px;background:#FFF6E5;border-left:4px solid #E5A93C;'
            'border-radius:6px">${_escape(infoBox)}</div>';
    return '<div style="background:#F8F9FA;padding:24px;font-family:Segoe UI,Helvetica,Arial,sans-serif;color:#2D3142">'
        '<div style="max-width:560px;margin:0 auto;background:#ffffff;border-radius:12px;overflow:hidden">'
        '<div style="background:#1B365D;padding:20px 24px;color:#ffffff;font-size:20px;font-weight:800;'
        'letter-spacing:1px">CARFIXZI</div>'
        '<div style="padding:24px">'
        '<h2 style="margin:0 0 12px;color:#1B365D">${_escape(headline)}</h2>'
        '<p style="margin:0 0 12px">$greeting,</p>'
        '<div style="line-height:1.6">$bodyHtml</div>'
        '$info'
        '</div>'
        '<div style="padding:16px 24px;font-size:12px;color:#6B7280;border-top:1px solid #EEEEEE">'
        'CARFIXZI - Verified Automotive Services &amp; Marketplace</div>'
        '</div></div>';
  }

  /// Returns true when the email was queued for delivery.
  static Future<bool> send({
    required String toEmail,
    required String subject,
    required String headline,
    required String greeting,
    required String bodyHtml,
    String? infoBox,
  }) async {
    try {
      await FirebaseFirestore.instance.collection('mail').add({
        'to': toEmail,
        'message': {
          'subject': subject,
          'html': _template(headline: headline, greeting: greeting, bodyHtml: bodyHtml, infoBox: infoBox),
        },
        'createdBy': FirebaseAuth.instance.currentUser?.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      debugPrint('[NotificationEmailService] Could not queue email: $e');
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
