import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:carfixzi/core/constants/firestore_paths.dart';
import 'package:image_picker/image_picker.dart';
import 'package:carfixzi/theme/app_colors.dart';
import 'package:carfixzi/theme/app_typography.dart';
import 'package:carfixzi/shared/widgets/carfixzi_card.dart';
import 'package:carfixzi/shared/widgets/carfixzi_button.dart';
import 'package:carfixzi/shared/widgets/carfixzi_text_field.dart';
import 'package:carfixzi/shared/widgets/status_badge.dart';
import 'package:carfixzi/shared/widgets/document_sample_preview.dart';
import 'package:carfixzi/app/routes/app_routes.dart';
import 'package:carfixzi/core/services/media_upload_service.dart';
import 'package:carfixzi/shared/widgets/osm_location_picker.dart';
import 'package:carfixzi/features/partner/presentation/controllers/form_builder_controller.dart';
import 'package:carfixzi/features/partner/domain/entities/form_field_config.dart';

/// D18: Dynamic Workshop Registration & Document Verification Form (Partner Android)
/// Complies with Section 4.2 & 4.2A:
/// - Renders active published schema version
/// - Validates mandatory baseline verification media:
///   1. Storefront Photo
///   2. Owner CNIC Front
///   3. Owner CNIC Back
///   4. Current Tax-Year Return Document
/// - Stores answers keyed by stable fieldId with schema version reference
class PartnerOnboardingView extends StatefulWidget {
  const PartnerOnboardingView({super.key});

  @override
  State<PartnerOnboardingView> createState() => _PartnerOnboardingViewState();
}

class _PartnerOnboardingViewState extends State<PartnerOnboardingView> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String> _uploadedMedia = {}; // fieldId -> Cloudinary secure_url
  final Set<String> _uploadingFields = {};
  final Map<String, String> _dropdownValues = {}; // fieldId -> selected option
  final MediaUploadService _mediaService = MediaUploadService();
  late FormBuilderController _formCtrl;
  bool _isSubmitting = false;
  bool _loadingExisting = true;
  bool _isResubmission = false;
  String? _reviewNote;

  /// Documents rejected by an admin (fieldId -> reason). When not empty the form
  /// only asks for these documents again.
  final Map<String, String> _rejectedDocs = {};
  final Map<String, String> _originalMedia = {};
  bool get _isFixMode => _rejectedDocs.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<FormBuilderController>()) {
      _formCtrl = Get.put(FormBuilderController());
    } else {
      _formCtrl = Get.find<FormBuilderController>();
    }

    _init();
  }

  Future<void> _init() async {
    await _formCtrl.ready; // Use the live published form
    // Initialize controllers for active fields
    for (var f in _formCtrl.currentVersion.value.activeFields) {
      _controllers[f.fieldId] = TextEditingController();
    }
    await _loadExistingApplication();
  }

  /// Pre-fills the form when the partner is editing an application they already submitted.
  Future<void> _loadExistingApplication() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final doc = await FirebaseFirestore.instance.collection(FirestorePaths.partnerApplications).doc(uid).get();
      final data = doc.data();
      if (data == null || !mounted) return;

      final answers = (data['answers'] as Map<String, dynamic>?) ?? {};
      final media = (data['media'] as Map<String, dynamic>?) ?? {};
      setState(() {
        _isResubmission = true;
        final note = (data['reviewNote'] as String?)?.trim() ?? '';
        _reviewNote = note.isEmpty ? null : note;
        for (final f in _formCtrl.currentVersion.value.activeFields) {
          final answer = answers[f.fieldId] as Map<String, dynamic>?;
          final value = answer?['value']?.toString() ?? '';
          if (f.type == FormFieldType.dropdown) {
            if (value.isNotEmpty && (f.options ?? const []).contains(value)) _dropdownValues[f.fieldId] = value;
          } else if (value.isNotEmpty) {
            _controllers.putIfAbsent(f.fieldId, () => TextEditingController()).text = value;
          }
          final entry = media[f.fieldId] as Map<String, dynamic>?;
          final url = entry?['url'] as String?;
          if (url != null && url.isNotEmpty) {
            _uploadedMedia[f.fieldId] = url;
            _originalMedia[f.fieldId] = url;
          }
          if (data['status'] == 'Changes Required' && entry?['status'] == 'rejected') {
            _rejectedDocs[f.fieldId] = (entry?['rejectionReason'] as String?) ?? 'Please upload this document again.';
          }
        }
      });
    } catch (e) {
      debugPrint('[PartnerOnboarding] Could not load existing application: $e');
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  DocumentSampleKind? _sampleKindFor(FormFieldType type) {
    switch (type) {
      case FormFieldType.businessPhoto:
        return DocumentSampleKind.storefront;
      case FormFieldType.cnicFront:
        return DocumentSampleKind.cnicFront;
      case FormFieldType.cnicBack:
        return DocumentSampleKind.cnicBack;
      case FormFieldType.taxReturn:
        return DocumentSampleKind.taxReturn;
      case FormFieldType.liveSelfie:
        return DocumentSampleKind.selfie;
      default:
        return null;
    }
  }

  String? _validateText(FormFieldConfig field, String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return field.required ? '${field.label} is required' : null;
    switch (field.type) {
      case FormFieldType.ntn:
        return RegExp(r'^\d{7}-?\d$').hasMatch(value) ? null : 'Enter a valid NTN, e.g. 1234567-8';
      case FormFieldType.iban:
        final compact = value.replaceAll(' ', '').toUpperCase();
        final isIban = RegExp(r'^PK\d{2}[A-Z]{4}\d{16}$').hasMatch(compact);
        final isAccount = RegExp(r'^\d{8,20}$').hasMatch(compact);
        return isIban || isAccount ? null : 'Enter a 24-character IBAN (PK..) or an 8-20 digit account number';
      case FormFieldType.phone:
        return RegExp(r'^(\+92|0)?3\d{2}-?\d{7}$').hasMatch(value.replaceAll(' ', ''))
            ? null
            : 'Enter a valid Pakistani mobile number, e.g. 03001234567';
      default:
        return null;
    }
  }

  @override
  void dispose() {
    for (var c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _handleMediaUpload(String fieldId, String label, FormFieldType type) async {
    if (type == FormFieldType.liveSelfie) {
      // Live photo only: open the front camera directly, no gallery option.
      await _pickImageFromSource(fieldId, label, ImageSource.camera, preferredCamera: CameraDevice.front);
      return;
    }
    if (type == FormFieldType.taxReturn) {
      // PDF or Document picker
      try {
        setState(() => _uploadingFields.add(fieldId));
        final result = await _mediaService.pickAndUploadDocument();
        if (result != null) {
          setState(() {
            _uploadedMedia[fieldId] = result.secureUrl;
          });
          Get.snackbar(
            'Document Uploaded',
            '$label uploaded to verified Cloudinary storage.',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: AppColors.successContainer,
            colorText: AppColors.success,
          );
        }
      } catch (e) {
        Get.snackbar(
          'Upload Failed',
          'Failed to upload $label: $e',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.errorContainer,
          colorText: AppColors.error,
        );
      } finally {
        setState(() => _uploadingFields.remove(fieldId));
      }
    } else {
      // Photo picker modal (Camera vs Gallery)
      Get.bottomSheet(
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Upload $label',
                style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: AppColors.primaryContainer),
                title: const Text('Take Photo with Camera'),
                onTap: () async {
                  Get.back();
                  await _pickImageFromSource(fieldId, label, ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: AppColors.primaryContainer),
                title: const Text('Choose from Gallery'),
                onTap: () async {
                  Get.back();
                  await _pickImageFromSource(fieldId, label, ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      );
    }
  }

  Future<void> _pickImageFromSource(
    String fieldId,
    String label,
    ImageSource source, {
    CameraDevice preferredCamera = CameraDevice.rear,
  }) async {
    try {
      setState(() => _uploadingFields.add(fieldId));
      final result = await _mediaService.pickAndUploadImage(
        source: source,
        folder: 'carfixzi/onboarding/$fieldId',
        preferredCamera: preferredCamera,
      );
      if (result != null) {
        setState(() {
          _uploadedMedia[fieldId] = result.secureUrl;
        });
        Get.snackbar(
          'Photo Uploaded',
          '$label uploaded to Cloudinary.',
          snackPosition: SnackPosition.BOTTOM,
          backgroundColor: AppColors.successContainer,
          colorText: AppColors.success,
        );
      }
    } catch (e) {
      Get.snackbar(
        'Upload Failed',
        'Could not upload $label: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.errorContainer,
        colorText: AppColors.error,
      );
    } finally {
      setState(() => _uploadingFields.remove(fieldId));
    }
  }

  /// Re-upload mode: only the rejected documents are sent back for review.
  Future<void> _submitRejectedDocuments() async {
    final notReplaced = _rejectedDocs.keys.where((id) => _uploadedMedia[id] == _originalMedia[id]).toList();
    if (notReplaced.isNotEmpty) {
      final labels = _formCtrl.currentVersion.value.activeFields
          .where((f) => notReplaced.contains(f.fieldId))
          .map((f) => f.label)
          .join(', ');
      Get.snackbar('Upload New Documents', 'Please upload a new file for: $labels',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: Colors.red.shade100, colorText: Colors.red.shade900);
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final fields = {for (final f in _formCtrl.currentVersion.value.activeFields) f.fieldId: f};
      final update = <String, dynamic>{
        'status': 'Pending Review',
        'rejectedFields': [],
        'reviewNote': null,
        'resubmission': true,
        'submittedAt': FieldValue.serverTimestamp(),
      };
      for (final id in _rejectedDocs.keys) {
        final f = fields[id];
        update['media.$id'] = {
          'label': f?.label ?? id,
          'type': f?.type.name ?? '',
          'url': _uploadedMedia[id],
          'order': f?.order ?? 0,
          'status': 'pending',
        };
      }
      await FirebaseFirestore.instance.collection(FirestorePaths.partnerApplications).doc(uid).update(update);
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      Get.offNamed(AppRoutes.partnerReviewStatus);
      Get.snackbar('Documents Resubmitted', 'Thank you! Our admins will review your new documents.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.successContainer, colorText: AppColors.success);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      Get.snackbar('Submission Failed', 'Could not resubmit: $e',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.errorContainer, colorText: AppColors.error);
    }
  }

  void _handleSubmit() {
    if (_isFixMode) {
      _submitRejectedDocuments();
      return;
    }
    if (_formKey.currentState?.validate() ?? false) {
      // Validate mandatory verification uploads
      final activeFields = _formCtrl.currentVersion.value.activeFields;
      for (var f in activeFields) {
        if (f.type == FormFieldType.dropdown && f.required && !_dropdownValues.containsKey(f.fieldId)) {
          Get.snackbar(
            'Required Field Missing',
            'Please select your ${f.label}.',
            snackPosition: SnackPosition.BOTTOM,
            backgroundColor: Colors.red.shade100,
            colorText: Colors.red.shade900,
            margin: const EdgeInsets.all(16),
          );
          return;
        }
        if (f.type.isMediaUpload && f.required) {
          if (!_uploadedMedia.containsKey(f.fieldId)) {
            Get.snackbar(
              'Required Document Missing',
              'Please attach your ${f.label} before submitting.',
              snackPosition: SnackPosition.BOTTOM,
              backgroundColor: Colors.red.shade100,
              colorText: Colors.red.shade900,
              margin: const EdgeInsets.all(16),
            );
            return;
          }
        }
      }

      _submitApplication(activeFields);
    }
  }

  /// Persists the application (answers + uploaded document URLs) to Firestore
  /// so regional admins can review the actual documents.
  Future<void> _submitApplication(List<FormFieldConfig> activeFields) async {
    setState(() => _isSubmitting = true);
    try {
      final answers = <String, dynamic>{};
      final media = <String, dynamic>{};
      for (final f in activeFields) {
        if (f.type.isMediaUpload) {
          final url = _uploadedMedia[f.fieldId];
          if (url != null) {
            media[f.fieldId] = {
              'label': f.label,
              'type': f.type.name,
              'url': url,
              'order': f.order,
            };
          }
        } else {
          answers[f.fieldId] = {
            'label': f.label,
            'type': f.type.name,
            'value': f.type == FormFieldType.dropdown
                ? (_dropdownValues[f.fieldId] ?? '')
                : (_controllers[f.fieldId]?.text.trim() ?? ''),
            'order': f.order,
          };
        }
      }

      String valueOf(String id) => (answers[id]?['value'] as String?) ?? '';
      final user = FirebaseAuth.instance.currentUser;
      final collection = FirebaseFirestore.instance.collection(FirestorePaths.partnerApplications);
      final doc = user != null ? collection.doc(user.uid) : collection.doc();

      await doc.set({
        'applicationId': doc.id,
        'ownerUid': user?.uid,
        'ownerEmail': user?.email,
        'businessName': valueOf('business_name'),
        'businessAddress': valueOf('business_address'),
        'contactPhone': valueOf('contact_phone'),
        'schemaVersion': _formCtrl.currentVersion.value.versionId,
        'answers': answers,
        'media': media,
        'status': 'Pending Review',
        'reviewNote': null,
        'submittedAt': FieldValue.serverTimestamp(),
        'resubmission': _isResubmission,
      });

      if (!mounted) return;
      setState(() => _isSubmitting = false);
      Get.offNamed(AppRoutes.partnerReviewStatus);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      Get.snackbar(
        'Submission Failed',
        'Could not submit your application: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.errorContainer,
        colorText: AppColors.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final allFields = _formCtrl.currentVersion.value.activeFields;
    final activeFields = _isFixMode ? allFields.where((f) => _rejectedDocs.containsKey(f.fieldId)).toList() : allFields;
    final schemaVer = _formCtrl.currentVersion.value.versionId;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text(
          _isFixMode ? 'Re-upload Documents' : (_isResubmission ? 'Edit Application' : 'Workshop Onboarding'),
          style: AppTypography.headlineSmall,
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: _loadingExisting
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Step Banner
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    const StatusBadge(
                      label: 'STEP 2 OF 2 · VERIFICATION',
                      variant: StatusBadgeVariant.info,
                    ),
                    Text(
                      'Schema $schemaVer',
                      style: AppTypography.labelSmall.copyWith(color: AppColors.outline),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Text(
                  'Partner Identity & Storefront Submission',
                  style: AppTypography.headlineMedium.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Submit your official business credentials. Documents are protected and reviewed solely by authorized platform administrators.',
                  style: AppTypography.bodySmall,
                ),
                if (_isFixMode) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: AppColors.errorContainer, borderRadius: BorderRadius.circular(8)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Only ${_rejectedDocs.length} document${_rejectedDocs.length == 1 ? '' : 's'} need${_rejectedDocs.length == 1 ? 's' : ''} to be uploaded again:',
                          style: AppTypography.labelMedium.copyWith(color: AppColors.error, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        ...allFields.where((f) => _rejectedDocs.containsKey(f.fieldId)).map((f) => Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text('• ${f.label}: ${_rejectedDocs[f.fieldId]}',
                                  style: AppTypography.bodySmall.copyWith(color: AppColors.darkSlate)),
                            )),
                        const SizedBox(height: 4),
                        Text('Your other documents were accepted.', style: AppTypography.bodySmall),
                      ],
                    ),
                  ),
                ],
                if (_reviewNote != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warningContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Admin note: $_reviewNote',
                        style: AppTypography.bodySmall.copyWith(color: AppColors.darkSlate, fontWeight: FontWeight.w600)),
                  ),
                ],
                const SizedBox(height: 24),

                // Dynamically Rendered Fields based on Active Schema Version
                ...activeFields.map((field) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: _buildDynamicField(field),
                  );
                }),

                const SizedBox(height: 16),

                // Submit Button
                CarfixziButton(
                  text: _isFixMode
                      ? 'Resubmit ${_rejectedDocs.length} Document${_rejectedDocs.length == 1 ? '' : 's'}'
                      : (_isResubmission ? 'Save & Resubmit for Review' : 'Submit Application for Review'),
                  icon: Icons.send_rounded,
                  isLoading: _isSubmitting || _uploadingFields.isNotEmpty,
                  onPressed: _handleSubmit,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDynamicField(FormFieldConfig field) {
    // Media Upload Fields (Storefront Photo, CNIC Front, CNIC Back, Tax Return)
    if (field.type == FormFieldType.dropdown) {
      final options = field.options ?? const <String>[];
      return CarfixziCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.account_balance_rounded, size: 20, color: AppColors.primaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(field.label, style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700)),
                ),
                if (field.required)
                  Text('*Required', style: AppTypography.labelSmall.copyWith(color: AppColors.error)),
              ],
            ),
            if (field.helpText != null) ...[
              const SizedBox(height: 4),
              Text(field.helpText!, style: AppTypography.bodySmall),
            ],
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _dropdownValues[field.fieldId],
              isExpanded: true,
              hint: Text('Select ${field.label.toLowerCase()}'),
              items: options
                  .map((o) => DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) => setState(() {
                if (v != null) _dropdownValues[field.fieldId] = v;
              }),
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ],
        ),
      );
    }

    if (field.type.isMediaUpload) {
      final isAttached = _uploadedMedia.containsKey(field.fieldId);
      final isUploading = _uploadingFields.contains(field.fieldId);
      final mediaUrl = _uploadedMedia[field.fieldId] ?? '';

      return CarfixziCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  field.type == FormFieldType.liveSelfie
                      ? Icons.face_retouching_natural_rounded
                      : field.type.isProtectedDocument
                          ? Icons.shield_outlined
                          : Icons.storefront_outlined,
                  size: 20,
                  color: AppColors.primaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    field.label,
                    style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (field.required)
                  Text(
                    '*Required',
                    style: AppTypography.labelSmall.copyWith(color: AppColors.error),
                  ),
              ],
            ),
            if (field.helpText != null) ...[
              const SizedBox(height: 4),
              Text(field.helpText!, style: AppTypography.bodySmall),
            ],
            const SizedBox(height: 12),
            if (isUploading)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primaryContainer),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Uploading securely...',
                      style: AppTypography.bodySmall.copyWith(color: AppColors.primaryContainer, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            else if (isAttached)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          field.type == FormFieldType.taxReturn ? 'Document attached' : 'Photo attached',
                          style: AppTypography.bodySmall.copyWith(color: AppColors.success),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: () => _handleMediaUpload(field.fieldId, field.label, field.type),
                        child: Text(field.type == FormFieldType.liveSelfie ? 'Retake' : 'Replace'),
                      ),
                    ],
                  ),
                  if (field.type != FormFieldType.taxReturn && mediaUrl.startsWith('http')) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        mediaUrl,
                        height: field.type == FormFieldType.liveSelfie ? 160 : 90,
                        width: field.type == FormFieldType.liveSelfie ? 160 : double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ],
              )
            else ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 44),
                  side: const BorderSide(color: AppColors.primaryContainer),
                ),
                icon: Icon(
                  field.type == FormFieldType.liveSelfie ? Icons.photo_camera_front_rounded : Icons.cloud_upload_outlined,
                  size: 18,
                ),
                label: Text(
                  field.type == FormFieldType.liveSelfie
                      ? 'Open Camera & Take Live Photo'
                      : 'Upload ${field.type == FormFieldType.taxReturn ? "PDF Document" : "Photo"}',
                ),
                onPressed: () => _handleMediaUpload(field.fieldId, field.label, field.type),
              ),
              if (field.lockedByPolicy && _sampleKindFor(field.type) != null)
                DocumentSamplePreview(kind: _sampleKindFor(field.type)!),
            ],
          ],
        ),
      );
    }

    // Interactive OpenStreetMap Location Pin for Shop Address
    if (field.type == FormFieldType.addressMap) {
      final controller = _controllers.putIfAbsent(field.fieldId, () => TextEditingController());

      return CarfixziCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.map_rounded, size: 20, color: AppColors.primaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    field.label,
                    style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (field.required)
                  Text('*Required', style: AppTypography.labelSmall.copyWith(color: AppColors.error)),
              ],
            ),
            if (field.helpText != null) ...[
              const SizedBox(height: 4),
              Text(field.helpText!, style: AppTypography.bodySmall),
            ],
            const SizedBox(height: 10),
            TextFormField(
              controller: controller,
              decoration: InputDecoration(
                hintText: 'Enter street or pin on OpenStreetMap',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
              validator: field.required
                  ? (v) => v == null || v.trim().isEmpty ? '${field.label} is required' : null
                  : null,
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.surfaceContainerHigh,
                foregroundColor: AppColors.primaryContainer,
                elevation: 0,
                minimumSize: const Size(double.infinity, 40),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              icon: const Icon(Icons.pin_drop_rounded, size: 18),
              label: const Text('Pin Workshop on OpenStreetMap (Sahiwal)'),
              onPressed: () async {
                final result = await OsmLocationPicker.show(
                  context,
                  title: 'Pin Workshop Location',
                );
                if (result != null) {
                  controller.text = result.address;
                  Get.snackbar(
                    'Location Selected',
                    'Pinned at: ${result.address}',
                    snackPosition: SnackPosition.BOTTOM,
                    duration: const Duration(seconds: 2),
                  );
                }
              },
            ),
          ],
        ),
      );
    }

    // Standard Text / Phone / Multiline inputs
    final controller = _controllers.putIfAbsent(field.fieldId, () => TextEditingController());

    return CarfixziTextField(
      label: '${field.label}${field.required ? ' *' : ''}',
      hint: field.helpText ?? 'Enter ${field.label.toLowerCase()}',
      controller: controller,
      keyboardType: field.type == FormFieldType.phone
          ? TextInputType.phone
          : (field.type == FormFieldType.number ? TextInputType.number : TextInputType.text),
      maxLines: field.type == FormFieldType.multiline ? 3 : 1,
      validator: (v) => _validateText(field, v),
    );
  }
}
