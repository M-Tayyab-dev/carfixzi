import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';

/// D25: Partner Application Verification Queue (Admin Responsive Web)
/// Regional admin workflow to review the legal documents partners submitted
/// (storefront photo, CNIC front/back, tax return) and approve or reject them.
class AdminVerificationsView extends StatelessWidget {
  const AdminVerificationsView({super.key});

  @override
  Widget build(BuildContext context) {
    final stream = FirebaseFirestore.instance
        .collection(FirestorePaths.partnerApplications)
        .orderBy('submittedAt', descending: true)
        .snapshots();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Partner Verification Queue', style: AppTypography.headlineSmall),
        centerTitle: true,
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _CenteredMessage(
                icon: Icons.error_outline_rounded,
                color: AppColors.error,
                title: 'Could not load applications',
                message: '${snapshot.error}',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final apps = snapshot.data!.docs.map(_PartnerApplication.fromDoc).toList();
            if (apps.isEmpty) {
              return const _CenteredMessage(
                icon: Icons.inbox_rounded,
                color: AppColors.outline,
                title: 'No applications yet',
                message: 'Partner applications appear here as soon as a workshop submits its documents.',
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: apps.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final app = apps[index];
                return _ApplicationCard(
                  app: app,
                  onReview: () => Get.to(() => _ApplicationReviewPage(app: app)),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Data model
// ---------------------------------------------------------------------------

class _SubmittedDocument {
  final String fieldId;
  final String label;
  final String type;
  final String url;
  final int order;

  const _SubmittedDocument({
    required this.fieldId,
    required this.label,
    required this.type,
    required this.url,
    required this.order,
  });

  bool get isPdf => type == 'taxReturn' || url.toLowerCase().split('?').first.endsWith('.pdf') || url.contains('/raw/upload/');
}

class _SubmittedAnswer {
  final String label;
  final String value;
  final int order;

  const _SubmittedAnswer({required this.label, required this.value, required this.order});
}

class _PartnerApplication {
  final String id;
  final String businessName;
  final String businessAddress;
  final String contactPhone;
  final String? ownerEmail;
  final String? ownerUid;
  final String status;
  final String? reviewNote;
  final DateTime? submittedAt;
  final List<_SubmittedDocument> documents;
  final List<_SubmittedAnswer> answers;
  final DocumentReference<Map<String, dynamic>> ref;

  const _PartnerApplication({
    required this.id,
    required this.businessName,
    required this.businessAddress,
    required this.contactPhone,
    required this.ownerEmail,
    required this.ownerUid,
    required this.status,
    required this.reviewNote,
    required this.submittedAt,
    required this.documents,
    required this.answers,
    required this.ref,
  });

  factory _PartnerApplication.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();

    final media = (data['media'] as Map<String, dynamic>?) ?? {};
    final documents = media.entries.map((e) {
      final m = (e.value as Map<String, dynamic>?) ?? {};
      return _SubmittedDocument(
        fieldId: e.key,
        label: (m['label'] as String?) ?? e.key,
        type: (m['type'] as String?) ?? '',
        url: (m['url'] as String?) ?? '',
        order: (m['order'] as num?)?.toInt() ?? 0,
      );
    }).where((d) => d.url.isNotEmpty).toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    final rawAnswers = (data['answers'] as Map<String, dynamic>?) ?? {};
    final answers = rawAnswers.entries.map((e) {
      final m = (e.value as Map<String, dynamic>?) ?? {};
      return _SubmittedAnswer(
        label: (m['label'] as String?) ?? e.key,
        value: (m['value'] ?? '').toString(),
        order: (m['order'] as num?)?.toInt() ?? 0,
      );
    }).toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    return _PartnerApplication(
      id: doc.id,
      businessName: (data['businessName'] as String?)?.trim().isNotEmpty == true
          ? data['businessName'] as String
          : 'Unnamed Workshop',
      businessAddress: (data['businessAddress'] as String?) ?? '',
      contactPhone: (data['contactPhone'] as String?) ?? '',
      ownerEmail: data['ownerEmail'] as String?,
      ownerUid: data['ownerUid'] as String?,
      status: (data['status'] as String?) ?? 'Pending Review',
      reviewNote: data['reviewNote'] as String?,
      submittedAt: (data['submittedAt'] as Timestamp?)?.toDate(),
      documents: documents,
      answers: answers,
      ref: doc.reference,
    );
  }
}

String _formatDate(DateTime? d) {
  if (d == null) return '—';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';
}

StatusBadgeVariant _statusVariant(String status) {
  switch (status) {
    case 'Approved':
      return StatusBadgeVariant.success;
    case 'Rejected':
      return StatusBadgeVariant.error;
    case 'Changes Required':
      return StatusBadgeVariant.info;
    default:
      return StatusBadgeVariant.warning;
  }
}

Future<void> _openExternally(String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!ok) {
    Get.snackbar('Cannot open document', url, snackPosition: SnackPosition.BOTTOM);
  }
}

// ---------------------------------------------------------------------------
// Queue card
// ---------------------------------------------------------------------------

class _ApplicationCard extends StatelessWidget {
  final _PartnerApplication app;
  final VoidCallback onReview;

  const _ApplicationCard({required this.app, required this.onReview});

  @override
  Widget build(BuildContext context) {
    return CarfixziCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  app.id.toUpperCase(),
                  style: AppTypography.labelSmall.copyWith(color: AppColors.outline),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              StatusBadge(label: app.status, variant: _statusVariant(app.status)),
            ],
          ),
          const SizedBox(height: 8),
          Text(app.businessName, style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
          Text(
            [app.contactPhone, app.businessAddress].where((s) => s.isNotEmpty).join(' · '),
            style: AppTypography.bodySmall,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.attach_file_rounded, size: 16, color: AppColors.outline),
              const SizedBox(width: 4),
              Text(
                '${app.documents.length} document${app.documents.length == 1 ? '' : 's'} submitted',
                style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                'Submitted: ${_formatDate(app.submittedAt)}',
                style: AppTypography.bodySmall.copyWith(color: AppColors.outline, fontSize: 11),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryContainer,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.assignment_turned_in_rounded, size: 16),
                label: const Text('Review Documents'),
                onPressed: onReview,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Review page with document viewer
// ---------------------------------------------------------------------------

class _ApplicationReviewPage extends StatefulWidget {
  final _PartnerApplication app;

  const _ApplicationReviewPage({required this.app});

  @override
  State<_ApplicationReviewPage> createState() => _ApplicationReviewPageState();
}

class _ApplicationReviewPageState extends State<_ApplicationReviewPage> {
  late final TextEditingController _noteCtrl = TextEditingController(text: widget.app.reviewNote ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _decide(String status) async {
    if (status != 'Approved' && _noteCtrl.text.trim().isEmpty) {
      Get.snackbar(
        'Note Required',
        'Please write a note so the workshop knows what to fix or why it was declined.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final reviewer = FirebaseAuth.instance.currentUser;
      final batch = FirebaseFirestore.instance.batch();
      batch.update(widget.app.ref, {
        'status': status,
        'reviewNote': _noteCtrl.text.trim(),
        'reviewedBy': reviewer?.uid,
        'reviewedByEmail': reviewer?.email,
        'reviewedAt': FieldValue.serverTimestamp(),
      });
      // Keep the workshop's own account in sync so login routes it correctly.
      final ownerUid = widget.app.ownerUid;
      if (ownerUid != null) {
        final partnerStatus = switch (status) {
          'Approved' => 'approved',
          'Rejected' => 'rejected',
          'Changes Required' => 'changes_required',
          _ => 'pending_review',
        };
        batch.update(FirebaseFirestore.instance.collection(FirestorePaths.users).doc(ownerUid), {
          'partnerStatus': partnerStatus,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (status == 'Approved') {
          batch.set(
            FirebaseFirestore.instance.collection(FirestorePaths.partners).doc(ownerUid),
            {
              'partnerId': ownerUid,
              'name': widget.app.businessName,
              'address': widget.app.businessAddress,
              'phone': widget.app.contactPhone,
              'published': true,
              'approvedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
        }
      }
      await batch.commit();
      Get.back();
      Get.snackbar(
        status == 'Approved' ? 'Partner Approved' : status == 'Changes Required' ? 'Changes Requested' : 'Application Rejected',
        '${widget.app.businessName} marked as $status.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: status == 'Approved' ? AppColors.successContainer : AppColors.errorContainer,
        colorText: status == 'Approved' ? AppColors.success : AppColors.error,
      );
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      Get.snackbar('Update failed', '$e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Review: ${app.businessName}', style: AppTypography.headlineSmall),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CarfixziCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Application Details',
                              style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                          StatusBadge(label: app.status, variant: _statusVariant(app.status)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...app.answers.map((a) => _DetailRow(label: a.label, value: a.value)),
                      if (app.ownerEmail != null) _DetailRow(label: 'Account Email', value: app.ownerEmail!),
                      _DetailRow(label: 'Submitted', value: _formatDate(app.submittedAt)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('Submitted Documents',
                    style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
                Text('Tap a document to view it full size.', style: AppTypography.bodySmall),
                const SizedBox(height: 12),
                if (app.documents.isEmpty)
                  Text('No documents were attached to this application.',
                      style: AppTypography.bodySmall.copyWith(color: AppColors.error))
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth > 600 ? 2 : 1;
                      final itemWidth = (constraints.maxWidth - (columns - 1) * 12) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: app.documents
                            .map((d) => SizedBox(width: itemWidth, child: _DocumentTile(doc: d)))
                            .toList(),
                      );
                    },
                  ),
                const SizedBox(height: 20),
                TextField(
                  controller: _noteCtrl,
                  decoration: InputDecoration(
                    labelText: 'Inspection Notes / Justification',
                    hintText: 'e.g. CNIC matches owner. Physical site inspection completed.',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  maxLines: 3,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 200,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                          minimumSize: const Size(0, 46),
                        ),
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('Reject'),
                        onPressed: _saving ? null : () => _decide('Rejected'),
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primaryContainer,
                          side: const BorderSide(color: AppColors.primaryContainer),
                          minimumSize: const Size(0, 46),
                        ),
                        icon: const Icon(Icons.edit_note_rounded),
                        label: const Text('Request Changes'),
                        onPressed: _saving ? null : () => _decide('Changes Required'),
                      ),
                    ),
                    SizedBox(
                      width: 240,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 46),
                        ),
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.check_rounded),
                        label: const Text('Approve & Activate'),
                        onPressed: _saving ? null : () => _decide('Approved'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 170,
            child: Text(label, style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
          ),
          Expanded(
            child: SelectableText(
              value.isEmpty ? '—' : value,
              style: AppTypography.bodySmall.copyWith(color: AppColors.darkSlate, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  final _SubmittedDocument doc;

  const _DocumentTile({required this.doc});

  void _open() {
    if (doc.isPdf) {
      _openExternally(doc.url);
    } else {
      Get.to(() => _ImageViewerPage(title: doc.label, url: doc.url), fullscreenDialog: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CarfixziCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(doc.isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                  size: 18, color: AppColors.primaryContainer),
              const SizedBox(width: 6),
              Expanded(
                child: Text(doc.label,
                    style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: _open,
            borderRadius: BorderRadius.circular(8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: 180,
                width: double.infinity,
                color: AppColors.surfaceContainerHigh,
                child: doc.isPdf
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.picture_as_pdf_rounded, size: 48, color: AppColors.error),
                          const SizedBox(height: 8),
                          Text('Tap to open PDF', style: AppTypography.bodySmall),
                        ],
                      )
                    : Image.network(
                        doc.url,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, progress) => progress == null
                            ? child
                            : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                        errorBuilder: (_, _, _) => Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.broken_image_rounded, size: 40, color: AppColors.outline),
                            const SizedBox(height: 6),
                            Text('Preview unavailable — open original', style: AppTypography.bodySmall),
                          ],
                        ),
                      ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Open original'),
              onPressed: () => _openExternally(doc.url),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImageViewerPage extends StatelessWidget {
  final String title;
  final String url;

  const _ImageViewerPage({required this.title, required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Open original',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () => _openExternally(url),
          ),
        ],
      ),
      body: InteractiveViewer(
        minScale: 0.5,
        maxScale: 6,
        child: Center(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) =>
                progress == null ? child : const CircularProgressIndicator(color: Colors.white),
            errorBuilder: (_, _, _) =>
                const Icon(Icons.broken_image_rounded, color: Colors.white54, size: 64),
          ),
        ),
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _CenteredMessage({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: 12),
            Text(title, style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(message, style: AppTypography.bodySmall, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
