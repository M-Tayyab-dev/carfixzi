import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../core/utils/download_utils.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../app/routes/app_routes.dart';

/// Lets a workshop partner view everything they submitted, download each
/// document, and edit / resubmit while the application is not yet approved.
class PartnerApplicationDetailsView extends StatefulWidget {
  const PartnerApplicationDetailsView({super.key});

  @override
  State<PartnerApplicationDetailsView> createState() => _PartnerApplicationDetailsViewState();
}

class _PartnerApplicationDetailsViewState extends State<PartnerApplicationDetailsView> {
  bool _showBankNumber = false;

  String _mask(String value) {
    final v = value.replaceAll(' ', '');
    if (v.length <= 4) return '••••';
    return '${'•' * (v.length - 4)}${v.substring(v.length - 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('My Application', style: AppTypography.headlineSmall),
        centerTitle: true,
      ),
      body: SafeArea(
        child: uid == null
            ? const Center(child: Text('Please sign in to view your application.'))
            : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance.collection(FirestorePaths.partnerApplications).doc(uid).snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text('Could not load your application: ${snapshot.error}'));
                  }
                  if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                  final data = snapshot.data!.data();
                  if (data == null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('You have not submitted an application yet.', style: AppTypography.bodyMedium),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () => Get.offNamed(AppRoutes.partnerOnboarding),
                              child: const Text('Start Registration'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final status = (data['status'] as String?) ?? 'Pending Review';
                  final canEdit = status != 'Approved';
                  final note = (data['reviewNote'] as String?)?.trim() ?? '';
                  final submitted = (data['submittedAt'] as Timestamp?)?.toDate();

                  final answers = ((data['answers'] as Map<String, dynamic>?) ?? {}).entries.map((e) {
                    final m = (e.value as Map<String, dynamic>?) ?? {};
                    return (
                      id: e.key,
                      label: (m['label'] ?? e.key).toString(),
                      type: (m['type'] ?? '').toString(),
                      value: (m['value'] ?? '').toString(),
                      order: (m['order'] as num?)?.toInt() ?? 0,
                    );
                  }).toList()
                    ..sort((a, b) => a.order.compareTo(b.order));

                  final docs = ((data['media'] as Map<String, dynamic>?) ?? {}).entries.map((e) {
                    final m = (e.value as Map<String, dynamic>?) ?? {};
                    return (
                      label: (m['label'] ?? e.key).toString(),
                      type: (m['type'] ?? '').toString(),
                      url: (m['url'] ?? '').toString(),
                      order: (m['order'] as num?)?.toInt() ?? 0,
                      status: (m['status'] ?? 'pending').toString(),
                      reason: (m['rejectionReason'] ?? '').toString(),
                    );
                  }).where((d) => d.url.isNotEmpty).toList()
                    ..sort((a, b) => a.order.compareTo(b.order));

                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 820),
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          CarfixziCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        (data['businessName'] as String?) ?? 'My Workshop',
                                        style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    StatusBadge(
                                      label: status,
                                      variant: status == 'Approved'
                                          ? StatusBadgeVariant.success
                                          : status == 'Rejected'
                                              ? StatusBadgeVariant.error
                                              : StatusBadgeVariant.warning,
                                    ),
                                  ],
                                ),
                                if (submitted != null)
                                  Text(
                                    'Submitted on ${submitted.day}/${submitted.month}/${submitted.year}',
                                    style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                                  ),
                                if (note.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.warningContainer,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text('Admin note: $note', style: AppTypography.bodySmall),
                                  ),
                                ],
                                if (!canEdit) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Your application is approved. To change these details, contact the CARFIXZI admin team.',
                                    style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text('Business & Bank Details',
                              style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          CarfixziCard(
                            child: Column(
                              children: answers.map((a) {
                                final sensitive = a.type == 'iban';
                                final shown = sensitive && !_showBankNumber ? _mask(a.value) : a.value;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 5),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 2,
                                        child: Text(a.label,
                                            style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
                                      ),
                                      Expanded(
                                        flex: 3,
                                        child: SelectableText(
                                          shown.isEmpty ? '—' : shown,
                                          style: AppTypography.bodySmall
                                              .copyWith(color: AppColors.darkSlate, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                      if (sensitive)
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          tooltip: _showBankNumber ? 'Hide' : 'Show',
                                          icon: Icon(_showBankNumber ? Icons.visibility_off : Icons.visibility, size: 18),
                                          onPressed: () => setState(() => _showBankNumber = !_showBankNumber),
                                        ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text('Documents', style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          LayoutBuilder(builder: (context, constraints) {
                            final columns = constraints.maxWidth > 560 ? 2 : 1;
                            final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
                            return Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: docs.map((d) {
                                final isPdf = d.type == 'taxReturn' || d.url.contains('/raw/upload/');
                                return SizedBox(
                                  width: width,
                                  child: CarfixziCard(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(d.label,
                                                  style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700),
                                                  overflow: TextOverflow.ellipsis),
                                            ),
                                            StatusBadge(
                                              label: d.status == 'accepted'
                                                  ? 'ACCEPTED'
                                                  : d.status == 'rejected'
                                                      ? 'REJECTED'
                                                      : 'IN REVIEW',
                                              variant: d.status == 'accepted'
                                                  ? StatusBadgeVariant.success
                                                  : d.status == 'rejected'
                                                      ? StatusBadgeVariant.error
                                                      : StatusBadgeVariant.warning,
                                            ),
                                          ],
                                        ),
                                        if (d.status == 'rejected' && d.reason.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.only(top: 4),
                                            child: Text('Reason: ${d.reason}',
                                                style: AppTypography.bodySmall.copyWith(color: AppColors.error)),
                                          ),
                                        const SizedBox(height: 8),
                                        InkWell(
                                          onTap: () => DownloadUtils.open(d.url),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(8),
                                            child: Container(
                                              height: 140,
                                              width: double.infinity,
                                              color: AppColors.surfaceContainerHigh,
                                              child: isPdf
                                                  ? const Center(
                                                      child: Icon(Icons.picture_as_pdf_rounded,
                                                          size: 44, color: AppColors.error),
                                                    )
                                                  : Image.network(
                                                      d.url,
                                                      fit: BoxFit.cover,
                                                      errorBuilder: (_, _, _) => const Center(
                                                        child: Icon(Icons.broken_image_rounded, color: AppColors.outline),
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.end,
                                          children: [
                                            TextButton.icon(
                                              icon: const Icon(Icons.open_in_new_rounded, size: 16),
                                              label: const Text('View'),
                                              onPressed: () => DownloadUtils.open(d.url),
                                            ),
                                            TextButton.icon(
                                              icon: const Icon(Icons.download_rounded, size: 16),
                                              label: const Text('Download'),
                                              onPressed: () => DownloadUtils.download(d.url),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            );
                          }),
                          const SizedBox(height: 20),
                          if (canEdit)
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.accentGold,
                                foregroundColor: AppColors.darkSlate,
                                minimumSize: const Size(double.infinity, 48),
                              ),
                              icon: const Icon(Icons.edit_note_rounded),
                              label: const Text('Edit & Resubmit'),
                              onPressed: () => Get.toNamed(AppRoutes.partnerOnboarding),
                            ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
