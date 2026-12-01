import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:carfixzi/theme/app_colors.dart';
import 'package:carfixzi/theme/app_typography.dart';
import 'package:carfixzi/shared/widgets/carfixzi_card.dart';
import 'package:carfixzi/shared/widgets/status_badge.dart';
import 'package:carfixzi/shared/widgets/carfixzi_text_field.dart';
import 'package:carfixzi/features/partner/domain/entities/form_field_config.dart';
import 'package:carfixzi/features/partner/presentation/controllers/form_builder_controller.dart';
import 'package:carfixzi/features/auth/presentation/controllers/auth_controller.dart';
import 'publish_schema_review_view.dart';

/// Super Admin Exclusive: Workshop Form Field Retirement & Governance
/// Complies with Section 4.2A, FR-28 & FR-29:
/// - Exclusive Field Retirement & Restoration capabilities
/// - Mandatory typed confirmation and explicit audit reason
/// - Logical soft-retirement preserves historical submissions and protected media
class SuperAdminFormGovernanceView extends StatefulWidget {
  const SuperAdminFormGovernanceView({super.key});

  @override
  State<SuperAdminFormGovernanceView> createState() => _SuperAdminFormGovernanceViewState();
}

class _SuperAdminFormGovernanceViewState extends State<SuperAdminFormGovernanceView> {
  late FormBuilderController _controller;

  @override
  void initState() {
    super.initState();
    if (!Get.isRegistered<FormBuilderController>()) {
      _controller = Get.put(FormBuilderController());
    } else {
      _controller = Get.find<FormBuilderController>();
    }
  }

  void _toggleRequired(FormFieldConfig field, bool required) {
    if (field.lockedByPolicy && !required) {
      Get.defaultDialog(
        title: 'Make ${field.label} optional?',
        titleStyle: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
        contentPadding: const EdgeInsets.all(20),
        content: Text(
          'This is a baseline legal verification field. If it is optional, workshops can register without it. '
          'The change only takes effect after you publish the schema.',
          style: AppTypography.bodySmall,
        ),
        confirm: ElevatedButton(
          onPressed: () {
            Get.back();
            _controller.toggleRequired(field.fieldId, false, asSuperAdmin: true);
          },
          child: const Text('Make Optional'),
        ),
        cancel: TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
      );
      return;
    }
    _controller.toggleRequired(field.fieldId, required, asSuperAdmin: true);
  }

  void _showEditFieldDialog(FormFieldConfig field) {
    final labelCtrl = TextEditingController(text: field.label);
    final helpCtrl = TextEditingController(text: field.helpText ?? '');
    final optionsCtrl = TextEditingController(text: (field.options ?? const []).join('\n'));
    bool required = field.required;

    Get.dialog(StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(
        title: Text('Edit Field', style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CarfixziTextField(label: 'Field Name (shown to workshops)', hint: field.label, controller: labelCtrl),
                const SizedBox(height: 12),
                CarfixziTextField(label: 'Help Text', hint: 'Short instruction', controller: helpCtrl, maxLines: 2),
                if (field.type == FormFieldType.dropdown) ...[
                  const SizedBox(height: 12),
                  CarfixziTextField(
                    label: 'Options (one per line)',
                    hint: 'Option 1',
                    controller: optionsCtrl,
                    maxLines: 5,
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Required'),
                  value: required,
                  onChanged: (v) => setDialogState(() => required = v),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.accentGold, foregroundColor: AppColors.darkSlate),
            onPressed: () {
              final label = labelCtrl.text.trim();
              if (label.isEmpty) return;
              final options = optionsCtrl.text.split('\n').map((o) => o.trim()).where((o) => o.isNotEmpty).toList();
              _controller.updateField(
                field.copyWith(
                  label: label,
                  helpText: helpCtrl.text.trim(),
                  required: required,
                  options: field.type == FormFieldType.dropdown ? options : field.options,
                ),
                asSuperAdmin: true,
              );
              Get.back();
            },
            child: const Text('Save Field'),
          ),
        ],
      );
    }));
  }

  void _showAddFieldDialog() {
    final labelCtrl = TextEditingController();
    final helpCtrl = TextEditingController();
    final optionsCtrl = TextEditingController();
    FormFieldType type = FormFieldType.text;
    bool required = true;
    const addable = [
      FormFieldType.text,
      FormFieldType.multiline,
      FormFieldType.number,
      FormFieldType.phone,
      FormFieldType.email,
      FormFieldType.dropdown,
      FormFieldType.businessPhoto,
      FormFieldType.taxReturn,
    ];

    Get.dialog(StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(
        title: Text('Add New Field', style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CarfixziTextField(label: 'Field Name', hint: 'e.g. Number of Service Bays', controller: labelCtrl),
                const SizedBox(height: 12),
                DropdownButtonFormField<FormFieldType>(
                  value: type,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Answer Type',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  items: addable
                      .map((t) => DropdownMenuItem(
                            value: t,
                            child: Text(t == FormFieldType.businessPhoto
                                ? 'Photo Upload'
                                : t == FormFieldType.taxReturn
                                    ? 'Document Upload (PDF / photo)'
                                    : t.label),
                          ))
                      .toList(),
                  onChanged: (v) => setDialogState(() => type = v!),
                ),
                const SizedBox(height: 12),
                CarfixziTextField(label: 'Help Text (optional)', hint: 'Short instruction', controller: helpCtrl, maxLines: 2),
                if (type == FormFieldType.dropdown) ...[
                  const SizedBox(height: 12),
                  CarfixziTextField(label: 'Options (one per line)', hint: 'Option 1', controller: optionsCtrl, maxLines: 5),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Required'),
                  value: required,
                  onChanged: (v) => setDialogState(() => required = v),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.accentGold, foregroundColor: AppColors.darkSlate),
            onPressed: () {
              final label = labelCtrl.text.trim();
              final options = optionsCtrl.text.split('\n').map((o) => o.trim()).where((o) => o.isNotEmpty).toList();
              if (label.isEmpty || (type == FormFieldType.dropdown && options.isEmpty)) {
                Get.snackbar('Missing Details', 'Enter a field name (and options for a dropdown).',
                    snackPosition: SnackPosition.BOTTOM);
                return;
              }
              Get.back();
              _controller.addField(
                label: label,
                type: type,
                required: required,
                helpText: helpCtrl.text.trim().isEmpty ? null : helpCtrl.text.trim(),
                options: type == FormFieldType.dropdown ? options : null,
              );
            },
            child: const Text('Add Field'),
          ),
        ],
      );
    }));
  }

  void _showRetireFieldDialog(FormFieldConfig field) {
    final reasonCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    Get.defaultDialog(
      title: 'Retire Field: ${field.label}',
      titleStyle: AppTypography.headlineSmall.copyWith(
        color: AppColors.error,
        fontWeight: FontWeight.w700,
      ),
      contentPadding: const EdgeInsets.all(20),
      content: StatefulBuilder(
        builder: (context, setDialogState) {
          return SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Impact Notice: This field will be removed from all FUTURE workshop onboarding forms. Historical partner submissions and uploaded documents will remain preserved in the audit database.',
                  style: AppTypography.bodySmall,
                ),
                if (field.lockedByPolicy) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Warning: this is a baseline legal verification field. Workshops will no longer be asked for it.',
                    style: AppTypography.bodySmall.copyWith(color: AppColors.error, fontWeight: FontWeight.w700),
                  ),
                ],
                const SizedBox(height: 16),
                CarfixziTextField(
                  label: 'Retirement Audit Reason',
                  hint: 'e.g. Replaced by commercial tax certificate check',
                  controller: reasonCtrl,
                ),
                const SizedBox(height: 12),
                CarfixziTextField(
                  label: 'Type "RETIRE" to confirm',
                  hint: 'RETIRE',
                  controller: confirmCtrl,
                ),
              ],
            ),
          );
        },
      ),
      confirm: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.error,
          foregroundColor: Colors.white,
        ),
        onPressed: () {
          if (confirmCtrl.text.trim() == 'RETIRE' && reasonCtrl.text.trim().isNotEmpty) {
            final authCtrl = Get.find<AuthController>();
            _controller.retireFieldSuperAdminOnly(
              fieldId: field.fieldId,
              reason: reasonCtrl.text.trim(),
              actorUid: authCtrl.user?.uid ?? 'super_admin',
            );
            Get.back();
          } else {
            Get.snackbar(
              'Confirmation Failed',
              'You must type "RETIRE" and provide an explicit audit reason.',
              snackPosition: SnackPosition.BOTTOM,
              backgroundColor: Colors.red.shade100,
              colorText: Colors.red.shade900,
              margin: const EdgeInsets.all(16),
            );
          }
        },
        child: const Text('Confirm Soft-Retire'),
      ),
      cancel: TextButton(
        onPressed: () => Get.back(),
        child: const Text('Cancel'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.error,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'SUPER ADMIN ROOT',
                style: AppTypography.labelSmall.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'Form Schema Governance & Retirement',
                style: AppTypography.headlineSmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          Obx(
            () => Tooltip(
              message: 'Review changes and make this field list the official form for new workshops',
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentGold,
                  foregroundColor: AppColors.darkSlate,
                ),
                icon: const Icon(Icons.publish_rounded, size: 20),
                label: Text(_controller.isLoading.value ? 'Publishing...' : 'Publish Schema'),
                onPressed: _controller.isLoading.value
                    ? null
                    : () => Get.to(() => const PublishSchemaReviewView()),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'Active & Configured Registration Fields',
                    style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryContainer,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add Field'),
                    onPressed: _showAddFieldDialog,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Obx(
                () => Text(
                  'These are the fields workshops fill in when they register. Add, edit, mark required or optional, '
                  'or remove fields, then use "Publish Schema" to make the changes live. '
                  'Live form version: ${_controller.currentVersion.value.versionId}.',
                  style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                ),
              ),
              const SizedBox(height: 12),

              Obx(() {
                final fields = _controller.editableFields;
                return ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: fields.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final field = fields[index];
                    return CarfixziCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: field.active ? AppColors.surfaceContainerHigh : AppColors.errorContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(
                                  field.active ? Icons.check_circle_outline_rounded : Icons.block_rounded,
                                  size: 20,
                                  color: field.active ? AppColors.primaryContainer : AppColors.error,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          field.label,
                                          style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700),
                                        ),
                                        if (field.lockedByPolicy)
                                          const StatusBadge(label: 'BASELINE PROTECTED', variant: StatusBadgeVariant.neutral),
                                        if (!field.active)
                                          const StatusBadge(label: 'RETIRED', variant: StatusBadgeVariant.error)
                                        else
                                          StatusBadge(
                                            label: field.required ? 'REQUIRED' : 'OPTIONAL',
                                            variant: field.required ? StatusBadgeVariant.info : StatusBadgeVariant.neutral,
                                          ),
                                      ],
                                    ),
                                    Text(
                                      '${field.type.label} · ID: ${field.fieldId}',
                                      style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                                    ),
                                    if (field.helpText != null && field.helpText!.isNotEmpty)
                                      Text(field.helpText!, style: AppTypography.bodySmall),
                                    if (!field.active && field.retirementReason != null)
                                      Text(
                                        'Reason: ${field.retirementReason}',
                                        style: AppTypography.bodySmall.copyWith(color: AppColors.error),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.end,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            children: [
                              if (field.active) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Required', style: AppTypography.bodySmall),
                                    Switch(
                                      value: field.required,
                                      onChanged: (v) => _toggleRequired(field, v),
                                    ),
                                  ],
                                ),
                                TextButton.icon(
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  label: const Text('Edit'),
                                  onPressed: () => _showEditFieldDialog(field),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                  label: const Text('Remove'),
                                  onPressed: () => _showRetireFieldDialog(field),
                                ),
                              ] else
                                TextButton.icon(
                                  style: TextButton.styleFrom(foregroundColor: AppColors.success),
                                  icon: const Icon(Icons.restore_rounded, size: 18),
                                  label: const Text('Restore Field'),
                                  onPressed: () => _controller.updateField(
                                    field.copyWith(active: true),
                                    asSuperAdmin: true,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
