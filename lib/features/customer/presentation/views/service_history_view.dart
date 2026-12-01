import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../bookings/data/booking_repository.dart';
import 'service_tracking_view.dart';

/// D16: Service History & Receipts — the signed-in customer's real bookings.
class ServiceHistoryView extends StatefulWidget {
  const ServiceHistoryView({super.key});

  @override
  State<ServiceHistoryView> createState() => _ServiceHistoryViewState();
}

class _ServiceHistoryViewState extends State<ServiceHistoryView> {
  String _filter = 'All';

  bool _matches(Booking b) {
    switch (_filter) {
      case 'Active':
        return b.isActive;
      case 'Completed':
        return b.status == BookingStatus.completed;
      case 'Cancelled':
        return b.status == BookingStatus.cancelled;
      default:
        return true;
    }
  }

  void _showDisputeDialog(Booking b) {
    final reasonCtrl = TextEditingController();
    Get.dialog(AlertDialog(
      title: const Text('File Warranty Dispute'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('CARFIXZI 7-Day / 500 km Guarantee',
                style: AppTypography.labelLarge.copyWith(color: AppColors.primaryContainer, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
              'If the problem comes back after service at ${b.partnerName ?? 'the workshop'}, '
              'a CARFIXZI admin will mediate and arrange a re-inspection.',
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Describe the issue',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () async {
            final reason = reasonCtrl.text.trim();
            if (reason.isEmpty) return;
            Get.back();
            try {
              await FirebaseFirestore.instance.collection(FirestorePaths.disputes).add({
                'bookingId': b.id,
                'bookingReference': b.reference,
                'customerUid': FirebaseAuth.instance.currentUser?.uid,
                'customerEmail': FirebaseAuth.instance.currentUser?.email,
                'partnerId': b.partnerId,
                'partnerName': b.partnerName,
                'serviceTitle': b.serviceTitle,
                'reason': reason,
                'status': 'open',
                'createdAt': FieldValue.serverTimestamp(),
              });
              Get.snackbar('Dispute Filed', 'Our admin team will contact you about ${b.reference}.',
                  snackPosition: SnackPosition.BOTTOM);
            } catch (e) {
              Get.snackbar('Could Not File Dispute', '$e', snackPosition: SnackPosition.BOTTOM);
            }
          },
          child: const Text('Submit'),
        ),
      ],
    ));
  }

  String _date(DateTime? d) {
    if (d == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text('My Bookings', style: AppTypography.headlineSmall), centerTitle: true),
      body: SafeArea(
        child: StreamBuilder<List<Booking>>(
          stream: BookingRepository.watchMyBookings(),
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text('Could not load your bookings: ${snap.error}'));
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final all = snap.data!;
            final shown = all.where(_matches).toList();
            final spent = all
                .where((b) => b.status == BookingStatus.completed)
                .fold<int>(0, (total, b) => total + b.pricePaisa);

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    CarfixziCard(
                      child: Row(
                        children: [
                          Expanded(child: _stat('Bookings', '${all.length}')),
                          Expanded(child: _stat('Active', '${all.where((b) => b.isActive).length}')),
                          Expanded(child: _stat('Total Spent', CurrencyUtils.formatPaisa(spent))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: ['All', 'Active', 'Completed', 'Cancelled']
                          .map((f) => ChoiceChip(
                                label: Text(f),
                                selected: _filter == f,
                                onSelected: (_) => setState(() => _filter = f),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          children: [
                            Text(all.isEmpty ? 'You have not made any bookings yet.' : 'No bookings in this list.',
                                textAlign: TextAlign.center, style: AppTypography.bodyMedium),
                            if (all.isEmpty) ...[
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () => Get.toNamed(AppRoutes.serviceBooking),
                                child: const Text('Book a Service'),
                              ),
                            ],
                          ],
                        ),
                      )
                    else
                      ...shown.map((b) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: CarfixziCard(
                              onTap: () => Get.to(() => Scaffold(
                                    appBar: AppBar(title: Text(b.reference)),
                                    body: SafeArea(
                                      child: StreamBuilder<Booking?>(
                                        stream: BookingRepository.watch(b.id),
                                        initialData: b,
                                        builder: (context, s) => s.data == null
                                            ? const Center(child: Text('This booking no longer exists.'))
                                            : BookingProgress(booking: s.data!),
                                      ),
                                    ),
                                  )),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(b.serviceTitle,
                                            style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                                      ),
                                      StatusBadge(
                                        label: BookingStatus.label(b.status).toUpperCase(),
                                        variant: b.status == BookingStatus.completed
                                            ? StatusBadgeVariant.success
                                            : b.status == BookingStatus.cancelled
                                                ? StatusBadgeVariant.error
                                                : StatusBadgeVariant.warning,
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '${b.partnerName ?? 'Awaiting partner'} · ${BookingType.label(b.type)} · ${_date(b.createdAt)}',
                                    style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Text(CurrencyUtils.formatPaisa(b.pricePaisa),
                                          style: AppTypography.labelLarge.copyWith(
                                              color: AppColors.primaryContainer, fontWeight: FontWeight.w800)),
                                      const Spacer(),
                                      Text(b.reference, style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
                                    ],
                                  ),
                                  if (b.status == BookingStatus.completed)
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton.icon(
                                        icon: const Icon(Icons.report_problem_outlined, size: 16),
                                        label: const Text('Report a Problem'),
                                        onPressed: () => _showDisputeDialog(b),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          )),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
        children: [
          Text(value, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w800, color: AppColors.primaryContainer)),
          Text(label, style: AppTypography.bodySmall),
        ],
      );
}
