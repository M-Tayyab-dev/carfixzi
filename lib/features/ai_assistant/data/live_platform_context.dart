import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/currency_utils.dart';

/// Builds a short text summary of the live CARFIXZI database (published
/// workshops with their services and spare parts) for the AI assistant prompt.
class LivePlatformContext {
  static String? _cached;
  static DateTime? _cachedAt;

  static Future<String> load() async {
    if (_cached != null && _cachedAt != null && DateTime.now().difference(_cachedAt!) < const Duration(minutes: 5)) {
      return _cached!;
    }
    try {
      final partners = await FirebaseFirestore.instance
          .collection(FirestorePaths.partners)
          .where('published', isEqualTo: true)
          .limit(15)
          .get()
          .timeout(const Duration(seconds: 6));

      final buffer = StringBuffer();
      for (final doc in partners.docs) {
        final d = doc.data();
        buffer.writeln('- ${d['name'] ?? 'Workshop'} (${d['category'] ?? 'Workshop'}), '
            '${d['address'] ?? ''}, phone ${d['phone'] ?? 'n/a'}, ${d['isOpen'] == false ? 'currently closed' : 'open'}');

        final services = await doc.reference.collection(FirestorePaths.services).limit(10).get();
        final active = services.docs.where((s) => s.data()['active'] != false).toList();
        if (active.isNotEmpty) {
          buffer.writeln('  Services: ${active.map((s) {
            final m = s.data();
            return '${m['name']} ${CurrencyUtils.formatPaisa((m['pricePaisa'] as num?)?.toInt() ?? 0)}';
          }).join('; ')}');
        }

        final parts = await doc.reference.collection(FirestorePaths.parts).limit(10).get();
        if (parts.docs.isNotEmpty) {
          buffer.writeln('  Spare parts: ${parts.docs.map((p) {
            final m = p.data();
            final stock = (m['stock'] as num?)?.toInt() ?? 0;
            return '${m['title']} ${CurrencyUtils.formatPaisa((m['pricePaisa'] as num?)?.toInt() ?? 0)}'
                '${stock > 0 ? '' : ' (out of stock)'}';
          }).join('; ')}');
        }
      }

      _cached = buffer.isEmpty ? '' : buffer.toString();
      _cachedAt = DateTime.now();
      return _cached!;
    } catch (e) {
      debugPrint('[LivePlatformContext] Could not load live data: $e');
      return '';
    }
  }
}
