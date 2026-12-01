import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:carfixzi/theme/app_colors.dart';
import 'package:carfixzi/theme/app_typography.dart';
import 'package:carfixzi/shared/widgets/carfixzi_card.dart';
import 'package:carfixzi/shared/widgets/status_badge.dart';
import 'package:carfixzi/features/partner/domain/entities/form_field_config.dart';
import 'package:carfixzi/features/partner/presentation/controllers/form_builder_controller.dart';
import 'package:carfixzi/features/auth/presentation/controllers/auth_controller.dart';

/// Review screen shown before publishing a new workshop registration form version.
///
/// "Publishing the schema" turns the current list of registration fields into the
/// official form that NEW workshop partners fill in. Applications already submitted
/// keep the version they were made with.
class PublishSchemaReviewView extends StatelessWidget {
  const PublishSchemaReviewView({super.key});

  List<_SchemaChange> _computeChanges(List<FormFieldConfig> live, List<FormFieldConfig> draft) {
    final liveById = {for (final f in live) f.fieldId: f};
    final changes = <_SchemaChange>[];

    for (final f in draft) {
      final before = liveById[f.fieldId];
      if (before == null) {
        if (f.active) changes.add(_SchemaChange(Icons.add_circle_outline_rounded, AppColors.success, 'Added "${f.label}"'));
        continue;
      }
      if (before.active && !f.active) {
        changes.add(_SchemaChange(
          Icons.block_rounded,
          AppColors.error,
          'Retired "${f.label}"${f.retirementReason != null ? ' — ${f.retirementReason}' : ''}',
        ));
      } else if (!before.active && f.active) {
        changes.add(_SchemaChange(Icons.restore_rounded, AppColors.success, 'Restored "${f.label}"'));
      }
      if (before.label != f.label) {
        changes.add(_SchemaChange(Icons.edit_rounded, AppColors.primaryContainer, 'Renamed "${before.label}" to "${f.label}"'));
      }
      if (before.required != f.required) {
        changes.add(_SchemaChange(
          Icons.rule_rounded,
          AppColors.primaryContainer,
          '"${f.label}" is now ${f.required ? 'required' : 'optional'}',
        ));
      }
    }

    final liveOrder = live.where((f) => f.active).map((f) => f.fieldId).toList();
    final draftOrder = draft
        .where((f) => f.active && liveById.containsKey(f.fieldId))
        .map((f) => f.fieldId)
        .toList();
    final commonLive = liveOrder.where(draftOrder.contains).toList();
    if (commonLive.join('|') != draftOrder.join('|')) {
      changes.add(_SchemaChange(Icons.swap_vert_rounded, AppColors.primaryContainer, 'Field order changed'));
    }
    return changes;
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<FormBuilderController>();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Review & Publish Form', style: AppTypography.headlineSmall),
        centerTitle: true,
      ),
      body: Obx(() {
        final live = controller.currentVersion.value;
        final draft = controller.editableFields.toList();
        final changes = _computeChanges(live.fields, draft);
        final nextVersion = 'v${live.versionNo + 1}.0';
        final visibleFields = draft.where((f) => f.active).toList();
        final retiredFields = draft.where((f) => !f.active).toList();

        return SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  // What does publishing mean?
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.primaryContainer.withOpacity(0.2)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded, color: AppColors.primaryContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('What does "Publish Schema" do?',
                                  style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              Text(
                                'The schema is the list of fields a workshop fills in when it registers as a partner. '
                                'Publishing makes the fields below the official registration form for every NEW workshop. '
                                'Applications that were already submitted keep the version they used, and their documents stay safe.',
                                style: AppTypography.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Version summary
                  CarfixziCard(
                    child: Wrap(
                      spacing: 24,
                      runSpacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _VersionTag(label: 'Live now', value: live.versionId, color: AppColors.outline),
                        const Icon(Icons.arrow_forward_rounded, color: AppColors.outline),
                        _VersionTag(label: 'Will publish', value: nextVersion, color: AppColors.primaryContainer),
                        _VersionTag(label: 'Fields shown', value: '${visibleFields.length}', color: AppColors.darkSlate),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Changes
                  Text('Changes since ${live.versionId}',
                      style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  if (changes.isEmpty)
                    Text(
                      'No changes yet. Add, edit, reorder or retire fields first — publishing now would create an identical version.',
                      style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                    )
                  else
                    CarfixziCard(
                      child: Column(
                        children: changes
                            .map((c) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    children: [
                                      Icon(c.icon, size: 18, color: c.color),
                                      const SizedBox(width: 10),
                                      Expanded(child: Text(c.text, style: AppTypography.bodySmall)),
                                    ],
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                  const SizedBox(height: 20),

                  // Preview of what partners will see
                  Text('Form new workshops will see',
                      style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  ...visibleFields.asMap().entries.map((entry) {
                    final f = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: CarfixziCard(
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 14,
                              backgroundColor: AppColors.surfaceContainerHigh,
                              child: Text('${entry.key + 1}',
                                  style: AppTypography.labelSmall.copyWith(fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(f.label, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                                  Text(f.type.label, style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
                                ],
                              ),
                            ),
                            StatusBadge(
                              label: f.required ? 'REQUIRED' : 'OPTIONAL',
                              variant: f.required ? StatusBadgeVariant.info : StatusBadgeVariant.neutral,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),

                  if (retiredFields.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text('Retired (hidden from new registrations)',
                        style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700, color: AppColors.error)),
                    const SizedBox(height: 6),
                    ...retiredFields.map((f) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('• ${f.label}', style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
                        )),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        );
      }),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Obx(() {
            final live = controller.currentVersion.value;
            final hasChanges = _computeChanges(live.fields, controller.editableFields.toList()).isNotEmpty;
            final busy = controller.isLoading.value;
            return Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed: busy ? null : () => Get.back(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentGold,
                      foregroundColor: AppColors.darkSlate,
                      minimumSize: const Size(0, 48),
                    ),
                    icon: busy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.publish_rounded),
                    label: Text('Publish v${live.versionNo + 1}.0'),
                    onPressed: busy || !hasChanges
                        ? null
                        : () async {
                            final uid = Get.find<AuthController>().user?.uid ?? 'super_admin_root';
                            try {
                              await controller.publishNewVersion(uid);
                              Get.back();
                            } catch (_) {
                              // Error already shown by the controller.
                            }
                          },
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _SchemaChange {
  final IconData icon;
  final Color color;
  final String text;

  const _SchemaChange(this.icon, this.color, this.text);
}

class _VersionTag extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _VersionTag({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppTypography.labelSmall.copyWith(color: AppColors.outline)),
        Text(value, style: AppTypography.headlineSmall.copyWith(color: color, fontWeight: FontWeight.w800)),
      ],
    );
  }
}
