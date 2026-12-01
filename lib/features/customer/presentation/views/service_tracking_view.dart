import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../shared/widgets/carfixzi_receipt_dialog.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../bookings/data/booking_repository.dart';

/// D14: Live booking progress for the customer.
/// Route arguments: {'bookingId': String}. Without an id it shows the latest
/// active booking of the signed-in customer.
class ServiceTrackingView extends StatelessWidget {
  const ServiceTrackingView({super.key});

  @override
  Widget build(BuildContext context) {
    final args = Get.arguments;
    final bookingId = args is Map ? args['bookingId'] as String? : null;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Booking Progress', style: AppTypography.headlineSmall),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'All my bookings',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => Get.toNamed(AppRoutes.serviceHistory),
          ),
        ],
      ),
      body: SafeArea(
        child: bookingId != null
            ? StreamBuilder<Booking?>(
                stream: BookingRepository.watch(bookingId),
                builder: (context, snap) {
                  if (snap.hasError) return _Message('Could not load this booking: ${snap.error}');
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final booking = snap.data;
                  if (booking == null) return const _Message('This booking no longer exists.');
                  return BookingProgress(booking: booking);
                },
              )
            : StreamBuilder<List<Booking>>(
                stream: BookingRepository.watchMyBookings(),
                builder: (context, snap) {
                  if (snap.hasError) return _Message('Could not load your bookings: ${snap.error}');
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  final active = snap.data!.where((b) => b.isActive).toList();
                  if (active.isEmpty) return const _Message('You have no active bookings right now.');
                  return BookingProgress(booking: active.first);
                },
              ),
      ),
    );
  }
}

/// Booking details + status timeline (also used from booking history).
class BookingProgress extends StatelessWidget {
  final Booking booking;

  const BookingProgress({super.key, required this.booking});

  String _date(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${months[d.month - 1]}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  String _stepDescription(String status) {
    final who = booking.partnerName ?? 'the workshop';
    switch (status) {
      case BookingStatus.requested:
        return booking.partnerId == null
            ? 'Request sent — waiting for a nearby verified partner to accept.'
            : 'Request sent to $who.';
      case BookingStatus.confirmed:
        return '$who confirmed your booking.';
      case BookingStatus.inProgress:
        return 'Work on your vehicle has started.';
      case BookingStatus.completed:
        return 'Job finished. Pay ${CurrencyUtils.formatPaisa(booking.pricePaisa)} in cash after inspecting the work.';
      default:
        return '';
    }
  }

  StatusBadgeVariant get _variant {
    switch (booking.status) {
      case BookingStatus.completed:
        return StatusBadgeVariant.success;
      case BookingStatus.cancelled:
        return StatusBadgeVariant.error;
      case BookingStatus.inProgress:
        return StatusBadgeVariant.info;
      default:
        return StatusBadgeVariant.warning;
    }
  }

  void _confirmCancel() {
    final reasonCtrl = TextEditingController();
    Get.dialog(AlertDialog(
      title: const Text('Cancel this booking?'),
      content: TextField(
        controller: reasonCtrl,
        decoration: const InputDecoration(labelText: 'Reason (optional)'),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('Keep Booking')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
          onPressed: () async {
            Get.back();
            try {
              await BookingRepository.cancel(booking,
                  reason: reasonCtrl.text.trim().isEmpty ? 'Cancelled by customer' : reasonCtrl.text.trim());
            } catch (e) {
              Get.snackbar('Could Not Cancel', '$e', snackPosition: SnackPosition.BOTTOM);
            }
          },
          child: const Text('Cancel Booking'),
        ),
      ],
    ));
  }

  void _showReceipt(BuildContext context) {
    CarfixziReceiptDialog.show(
      context: context,
      receiptNumber: booking.reference,
      title: booking.serviceTitle,
      partyName: booking.partnerName ?? 'CARFIXZI Partner',
      partyRole: 'Workshop Partner',
      vehicleOrMeta: booking.vehicle,
      date: booking.createdAt == null ? '' : _date(booking.createdAt!),
      totalPaisa: booking.pricePaisa,
      paymentMethod: 'Cash on Service',
      status: booking.paymentStatus == 'cash_received' ? 'Paid in Cash' : 'Completed',
      items: [
        ReceiptItem(label: booking.serviceTitle, amount: CurrencyUtils.formatPaisa(booking.pricePaisa)),
        ReceiptItem(label: 'Booking Type', amount: BookingType.label(booking.type)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final reachedIndex = BookingStatus.flow.indexOf(b.status);
    final eventFor = {for (final e in b.timeline) e.status: e};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [AppColors.primary, AppColors.primaryContainer]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(b.reference,
                              style: AppTypography.labelSmall.copyWith(color: Colors.white70, letterSpacing: 1)),
                        ),
                        StatusBadge(label: BookingStatus.label(b.status).toUpperCase(), variant: _variant),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(b.serviceTitle,
                        style: AppTypography.headlineSmall.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                    Text(
                      b.partnerName ?? 'Finding a nearby verified partner…',
                      style: AppTypography.bodySmall.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 10),
                    Text(CurrencyUtils.formatPaisa(b.pricePaisa),
                        style: AppTypography.headlineMedium
                            .copyWith(color: AppColors.accentGold, fontWeight: FontWeight.w800)),
                    Text('Pay in cash after the service', style: AppTypography.bodySmall.copyWith(color: Colors.white70)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              CarfixziCard(
                child: Column(
                  children: [
                    _row(Icons.category_outlined, BookingType.label(b.type)),
                    _row(Icons.directions_car_outlined, b.vehicle),
                    if (b.scheduledDate != null)
                      _row(Icons.event_outlined,
                          '${_date(b.scheduledDate!).split(',').first}${b.timeSlot == null ? '' : ' · ${b.timeSlot}'}'),
                    if (b.address != null && b.address!.isNotEmpty) _row(Icons.location_on_outlined, b.address!),
                    if (b.notes != null && b.notes!.isNotEmpty) _row(Icons.notes_rounded, b.notes!),
                  ],
                ),
              ),
              if (b.photoUrl != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(b.photoUrl!, height: 160, width: double.infinity, fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink()),
                ),
              ],
              const SizedBox(height: 20),
              Text('Progress', style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (b.status == BookingStatus.cancelled)
                CarfixziCard(
                  color: AppColors.errorContainer,
                  child: Text(
                    'This booking was cancelled.${eventFor[BookingStatus.cancelled]?.note == null ? '' : ' ${eventFor[BookingStatus.cancelled]!.note}'}',
                    style: AppTypography.bodySmall.copyWith(color: AppColors.error),
                  ),
                )
              else
                ...List.generate(BookingStatus.flow.length, (i) {
                  final step = BookingStatus.flow[i];
                  final done = i <= reachedIndex;
                  final event = eventFor[step];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Icon(done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                              color: done ? AppColors.success : AppColors.outline),
                          if (i < BookingStatus.flow.length - 1)
                            Container(width: 2, height: 36, color: done ? AppColors.success : AppColors.surfaceDim),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(BookingStatus.label(step),
                                  style: AppTypography.labelLarge.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: done ? AppColors.darkSlate : AppColors.outline,
                                  )),
                              Text(_stepDescription(step), style: AppTypography.bodySmall),
                              if (event != null)
                                Text(_date(event.at),
                                    style: AppTypography.bodySmall.copyWith(color: AppColors.outline, fontSize: 11)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                }),
              const SizedBox(height: 12),
              if (b.status == BookingStatus.requested || b.status == BookingStatus.confirmed)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    minimumSize: const Size(double.infinity, 46),
                  ),
                  icon: const Icon(Icons.close_rounded),
                  label: const Text('Cancel Booking'),
                  onPressed: _confirmCancel,
                ),
              if (b.status == BookingStatus.completed)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentGold,
                    foregroundColor: AppColors.darkSlate,
                    minimumSize: const Size(double.infinity, 46),
                  ),
                  icon: const Icon(Icons.receipt_long_rounded),
                  label: const Text('View Receipt'),
                  onPressed: () => _showReceipt(context),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: AppColors.outline),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: AppTypography.bodySmall.copyWith(color: AppColors.darkSlate))),
          ],
        ),
      );
}

class _Message extends StatelessWidget {
  final String text;

  const _Message(this.text);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center, style: AppTypography.bodyMedium),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Get.offNamed(AppRoutes.serviceBooking),
              child: const Text('Book a Service'),
            ),
          ],
        ),
      ),
    );
  }
}
