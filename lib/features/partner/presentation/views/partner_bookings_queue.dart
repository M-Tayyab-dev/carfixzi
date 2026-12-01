import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../core/utils/download_utils.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../bookings/data/booking_repository.dart';

/// Workshop bookings queue: the workshop's own jobs plus open doorstep wash /
/// mobile mechanic requests it can accept. All data comes from Firestore.
class WorkshopBookingsQueue extends StatefulWidget {
  const WorkshopBookingsQueue({super.key});

  @override
  State<WorkshopBookingsQueue> createState() => _WorkshopBookingsQueueState();
}

class _WorkshopBookingsQueueState extends State<WorkshopBookingsQueue> {
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  String _partnerName = FirebaseAuth.instance.currentUser?.displayName ?? 'Workshop';
  bool _showOpen = false;
  String _filter = 'Active';

  @override
  void initState() {
    super.initState();
    _loadPartnerName();
  }

  Future<void> _loadPartnerName() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final doc = await FirebaseFirestore.instance.collection(FirestorePaths.partners).doc(uid).get();
      final name = doc.data()?['name'] as String?;
      if (name != null && name.isNotEmpty && mounted) setState(() => _partnerName = name);
    } catch (_) {}
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    try {
      await action();
      Get.snackbar('Booking Updated', success, snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      Get.snackbar('Update Failed', '$e',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.errorContainer, colorText: AppColors.error);
    }
  }

  void _decline(Booking b) {
    final reasonCtrl = TextEditingController();
    Get.dialog(AlertDialog(
      title: Text('Decline ${b.reference}?'),
      content: TextField(
        controller: reasonCtrl,
        decoration: const InputDecoration(labelText: 'Reason for the customer'),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('Back')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
          onPressed: () {
            Get.back();
            _run(
              () => BookingRepository.cancel(b,
                  reason: reasonCtrl.text.trim().isEmpty ? 'Declined by $_partnerName' : reasonCtrl.text.trim()),
              '${b.reference} was declined.',
            );
          },
          child: const Text('Decline'),
        ),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null) return const Center(child: Text('Please sign in with your workshop account.'));

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text('Bookings', style: AppTypography.headlineSmall), centerTitle: true),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('My Jobs'), icon: Icon(Icons.assignment_outlined)),
                  ButtonSegment(value: true, label: Text('Open Requests'), icon: Icon(Icons.campaign_outlined)),
                ],
                selected: {_showOpen},
                onSelectionChanged: (s) => setState(() => _showOpen = s.first),
              ),
            ),
            if (!_showOpen)
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  children: ['Active', 'Completed', 'Cancelled', 'All']
                      .map((f) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(f),
                              selected: _filter == f,
                              onSelected: (_) => setState(() => _filter = f),
                            ),
                          ))
                      .toList(),
                ),
              ),
            Expanded(
              child: StreamBuilder<List<Booking>>(
                stream: _showOpen ? BookingRepository.watchOpenRequests() : BookingRepository.watchWorkshopBookings(uid),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return _centered('Could not load bookings: ${snap.error}');
                  }
                  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                  var list = snap.data!;
                  if (_showOpen) {
                    list = list.where((b) => b.isOpenRequest).toList();
                  } else {
                    list = list.where((b) {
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
                    }).toList();
                  }
                  if (list.isEmpty) {
                    return _centered(_showOpen
                        ? 'No open doorstep wash or mobile mechanic requests right now.'
                        : 'No bookings in this list yet. New customer bookings appear here instantly.');
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _BookingJobCard(
                      booking: list[i],
                      actions: _actionsFor(list[i], uid),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _actionsFor(Booking b, String uid) {
    ButtonStyle filled(Color c) => ElevatedButton.styleFrom(backgroundColor: c, foregroundColor: Colors.white);
    if (b.isOpenRequest) {
      return [
        ElevatedButton.icon(
          style: filled(AppColors.success),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Accept Request'),
          onPressed: () => _run(() => BookingRepository.accept(b, partnerId: uid, partnerName: _partnerName),
              'You accepted ${b.reference}.'),
        ),
      ];
    }
    switch (b.status) {
      case BookingStatus.requested:
        return [
          OutlinedButton(onPressed: () => _decline(b), child: const Text('Decline')),
          ElevatedButton.icon(
            style: filled(AppColors.success),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: const Text('Confirm'),
            onPressed: () => _run(() => BookingRepository.setStatus(b, BookingStatus.confirmed), '${b.reference} confirmed.'),
          ),
        ];
      case BookingStatus.confirmed:
        return [
          OutlinedButton(onPressed: () => _decline(b), child: const Text('Cancel')),
          ElevatedButton.icon(
            style: filled(AppColors.primaryContainer),
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text('Start Job'),
            onPressed: () => _run(() => BookingRepository.setStatus(b, BookingStatus.inProgress), '${b.reference} started.'),
          ),
        ];
      case BookingStatus.inProgress:
        return [
          ElevatedButton.icon(
            style: filled(AppColors.success),
            icon: const Icon(Icons.payments_outlined, size: 18),
            label: Text('Complete · Cash ${CurrencyUtils.formatPaisa(b.pricePaisa)} Received'),
            onPressed: () => Get.defaultDialog(
              title: 'Complete ${b.reference}?',
              middleText: 'Confirm the job is finished and you received ${CurrencyUtils.formatPaisa(b.pricePaisa)} '
                  'in cash from ${b.customerName}.',
              textConfirm: 'Yes, Complete',
              textCancel: 'Back',
              onConfirm: () {
                Get.back();
                _run(() => BookingRepository.completeWithCash(b), '${b.reference} completed.');
              },
            ),
          ),
        ];
      default:
        return const [];
    }
  }

  Widget _centered(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
        ),
      );
}

class _BookingJobCard extends StatelessWidget {
  final Booking booking;
  final List<Widget> actions;

  const _BookingJobCard({required this.booking, required this.actions});

  String _date(DateTime? d) {
    if (d == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final b = booking;
    return CarfixziCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${b.reference} · ${BookingType.label(b.type)}',
                    style: AppTypography.labelSmall.copyWith(color: AppColors.outline)),
              ),
              StatusBadge(
                label: b.isOpenRequest ? 'NEW REQUEST' : BookingStatus.label(b.status).toUpperCase(),
                variant: b.status == BookingStatus.completed
                    ? StatusBadgeVariant.success
                    : b.status == BookingStatus.cancelled
                        ? StatusBadgeVariant.error
                        : b.status == BookingStatus.inProgress
                            ? StatusBadgeVariant.info
                            : StatusBadgeVariant.warning,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(b.serviceTitle, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
          Text('${b.customerName} · ${b.vehicle}', style: AppTypography.bodySmall),
          if (b.scheduledDate != null)
            Text('${_date(b.scheduledDate)}${b.timeSlot == null ? '' : ' · ${b.timeSlot}'}',
                style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
          if (b.address != null && b.address!.isNotEmpty)
            Text(b.address!, style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
          if (b.notes != null && b.notes!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Note: ${b.notes}', style: AppTypography.bodySmall.copyWith(fontStyle: FontStyle.italic)),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(CurrencyUtils.formatPaisa(b.pricePaisa),
                  style: AppTypography.labelLarge.copyWith(color: AppColors.primaryContainer, fontWeight: FontWeight.w800)),
              Text('Platform commission ${CurrencyUtils.formatPaisa(b.commissionPaisa)}',
                  style: AppTypography.bodySmall.copyWith(color: AppColors.outline, fontSize: 11)),
              if (b.photoUrl != null)
                TextButton.icon(
                  icon: const Icon(Icons.photo_outlined, size: 16),
                  label: const Text('Customer Photo'),
                  onPressed: () => DownloadUtils.open(b.photoUrl!),
                ),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}
