import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/enums/application_status.dart';
import '../../../../shared/widgets/carfixzi_button.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../../core/constants/firestore_paths.dart';
import 'partner_application_details_view.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

/// Partner Onboarding Review Status Screen (Android Mobile)
/// Displays the verification state machine:
/// - draft -> pending_review -> approved | rejected | changes_required
class PartnerReviewStatusView extends StatefulWidget {
  const PartnerReviewStatusView({super.key});

  @override
  State<PartnerReviewStatusView> createState() => _PartnerReviewStatusViewState();
}

class _PartnerReviewStatusViewState extends State<PartnerReviewStatusView> {
  ApplicationStatus _status = ApplicationStatus.pending_review;
  String? _reviewNote;

  static ApplicationStatus _fromLabel(String? label) {
    switch (label) {
      case 'Approved':
        return ApplicationStatus.approved;
      case 'Rejected':
        return ApplicationStatus.rejected;
      case 'Changes Required':
        return ApplicationStatus.changes_required;
      default:
        return ApplicationStatus.pending_review;
    }
  }

  @override
  Widget build(BuildContext context) {
    final authCtrl = Get.find<AuthController>();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Application Status', style: AppTypography.headlineSmall),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => authCtrl.signOut(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: uid == null
              ? const Stream.empty()
              : FirebaseFirestore.instance.collection(FirestorePaths.partnerApplications).doc(uid).snapshots(),
          builder: (context, snapshot) {
            if (uid != null && !snapshot.hasData && !snapshot.hasError) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data?.data();
            final hasApplication = data != null;
            _status = _fromLabel(data?['status'] as String?);
            final note = (data?['reviewNote'] as String?)?.trim() ?? '';
            _reviewNote = note.isEmpty ? null : note;

            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          color: hasApplication ? _getStatusBgColor() : AppColors.surfaceContainerHigh,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Icon(
                            hasApplication ? _getStatusIcon() : Icons.assignment_outlined,
                            size: 50,
                            color: hasApplication ? _getStatusColor() : AppColors.primaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (hasApplication) ...[
                        StatusBadge(label: _status.label, variant: _getBadgeVariant()),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        hasApplication ? _getStatusTitle() : 'Complete Your Workshop Registration',
                        textAlign: TextAlign.center,
                        style: AppTypography.headlineMedium.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        hasApplication
                            ? _getStatusDescription()
                            : 'Submit your business details, CNIC, NTN, live photo and bank details so our admins can verify your workshop.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium,
                      ),
                      const SizedBox(height: 32),
                      if (!hasApplication)
                        CarfixziButton(
                          text: 'Start Registration',
                          icon: Icons.app_registration_rounded,
                          onPressed: () => Get.toNamed(AppRoutes.partnerOnboarding),
                        )
                      else ...[
                        if (_status == ApplicationStatus.approved)
                          CarfixziButton(
                            text: 'Enter Partner Dashboard',
                            icon: Icons.dashboard_rounded,
                            onPressed: () => Get.offAllNamed(AppRoutes.partnerDashboard),
                          )
                        else if (_status == ApplicationStatus.changes_required ||
                            _status == ApplicationStatus.rejected)
                          CarfixziButton(
                            text: _status == ApplicationStatus.changes_required
                                ? 'Re-upload Rejected Documents'
                                : 'Edit & Resubmit Documents',
                            icon: Icons.edit_note_rounded,
                            onPressed: () => Get.toNamed(AppRoutes.partnerOnboarding),
                          ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 48),
                            side: const BorderSide(color: AppColors.primaryContainer),
                          ),
                          icon: const Icon(Icons.description_outlined),
                          label: const Text('View, Edit & Download My Application'),
                          onPressed: () => Get.to(() => const PartnerApplicationDetailsView()),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Color _getStatusBgColor() {
    switch (_status) {
      case ApplicationStatus.approved:
        return AppColors.successContainer;
      case ApplicationStatus.changes_required:
      case ApplicationStatus.pending_review:
        return AppColors.warningContainer;
      case ApplicationStatus.rejected:
      case ApplicationStatus.suspended:
        return AppColors.errorContainer;
      default:
        return AppColors.surfaceContainerHigh;
    }
  }

  Color _getStatusColor() {
    switch (_status) {
      case ApplicationStatus.approved:
        return AppColors.success;
      case ApplicationStatus.changes_required:
      case ApplicationStatus.pending_review:
        return AppColors.warning;
      case ApplicationStatus.rejected:
      case ApplicationStatus.suspended:
        return AppColors.error;
      default:
        return AppColors.primaryContainer;
    }
  }

  IconData _getStatusIcon() {
    switch (_status) {
      case ApplicationStatus.approved:
        return Icons.verified_user_rounded;
      case ApplicationStatus.changes_required:
        return Icons.assignment_late_rounded;
      case ApplicationStatus.rejected:
      case ApplicationStatus.suspended:
        return Icons.cancel_rounded;
      case ApplicationStatus.pending_review:
      default:
        return Icons.hourglass_top_rounded;
    }
  }

  StatusBadgeVariant _getBadgeVariant() {
    switch (_status) {
      case ApplicationStatus.approved:
        return StatusBadgeVariant.success;
      case ApplicationStatus.changes_required:
      case ApplicationStatus.pending_review:
        return StatusBadgeVariant.warning;
      case ApplicationStatus.rejected:
      case ApplicationStatus.suspended:
        return StatusBadgeVariant.error;
      default:
        return StatusBadgeVariant.info;
    }
  }

  String _getStatusTitle() {
    switch (_status) {
      case ApplicationStatus.approved:
        return 'Workshop Approved & Published';
      case ApplicationStatus.changes_required:
        return 'Corrections Requested';
      case ApplicationStatus.rejected:
        return 'Application Declined';
      case ApplicationStatus.pending_review:
      default:
        return 'Verification Under Review';
    }
  }

  String _getStatusDescription() {
    switch (_status) {
      case ApplicationStatus.approved:
        return 'Congratulations! Your workshop profile is now discoverable on the Sahiwal map and ready to accept bookings.';
      case ApplicationStatus.changes_required:
        return _reviewNote != null
            ? 'Admin note: "$_reviewNote"'
            : 'An admin asked you to correct some details. Please review and resubmit your application.';
      case ApplicationStatus.rejected:
        return _reviewNote != null
            ? 'Your application was declined. Admin note: "$_reviewNote"'
            : 'Your application could not be verified under the pilot program criteria.';
      case ApplicationStatus.pending_review:
      default:
        return 'Our regional administrators in Sahiwal are reviewing your legal credentials and storefront images. You will receive an in-app notice once approved.';
    }
  }
}

