import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../data/partner_catalog_refs.dart';

/// Workshop Services Catalog
/// Lets a workshop partner list the services it offers (name, category, price,
/// duration), edit them, pause them, or remove them. Stored in
/// partners/{uid}/services so customers can discover them.
class PartnerServicesView extends StatefulWidget {
  const PartnerServicesView({super.key});

  @override
  State<PartnerServicesView> createState() => _PartnerServicesViewState();
}

class _PartnerServicesViewState extends State<PartnerServicesView> {
  static const _categories = [
    'Mechanical Repair',
    'Oil Change & Lube',
    'Brakes & Suspension',
    'Electrical & Battery',
    'AC & Cooling',
    'Body & Paint',
    'Tyres & Alignment',
    'Car Wash & Detailing',
    'Diagnostics & Scanning',
    'Other',
  ];

  final String? _uid = PartnerCatalogRefs.currentUid;
  String _filter = 'All';

  void _showError(String title, Object e) {
    Get.snackbar(title, '$e',
        snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.errorContainer, colorText: AppColors.error);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('My Services', style: AppTypography.headlineSmall),
        centerTitle: true,
      ),
      floatingActionButton: _uid == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showServiceDialog(),
              backgroundColor: AppColors.accentGold,
              foregroundColor: AppColors.darkSlate,
              icon: const Icon(Icons.add_rounded),
              label: Text('Add Service', style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
            ),
      body: SafeArea(
        child: _uid == null
            ? const _CenteredText('Please sign in with your workshop account to manage services.')
            : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: PartnerCatalogRefs.services(_uid).orderBy('name').snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _CenteredText('Could not load your services: ${snapshot.error}', isError: true);
                  }
                  if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

                  final all = snapshot.data!.docs.map(_ServiceItem.fromDoc).toList();
                  final shown = _filter == 'All' ? all : all.where((s) => s.category == _filter).toList();
                  final activeCount = all.where((s) => s.active).length;
                  final usedCategories = ['All', ..._categories.where((c) => all.any((s) => s.category == c))];

                  return Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        color: AppColors.surfaceContainerLowest,
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            _Stat(label: 'Services', value: '${all.length}', color: AppColors.primaryContainer),
                            _Stat(label: 'Live', value: '$activeCount', color: AppColors.success),
                            _Stat(label: 'Paused', value: '${all.length - activeCount}', color: AppColors.outline),
                          ],
                        ),
                      ),
                      if (usedCategories.length > 2)
                        SizedBox(
                          height: 50,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            children: usedCategories
                                .map((c) => Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ChoiceChip(
                                        label: Text(c),
                                        selected: _filter == c,
                                        onSelected: (_) => setState(() => _filter = c),
                                      ),
                                    ))
                                .toList(),
                          ),
                        ),
                      Expanded(
                        child: shown.isEmpty
                            ? _CenteredText(all.isEmpty
                                ? 'No services yet. Tap "Add Service" to list what your workshop offers, with prices.'
                                : 'No services in this category.')
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                                itemCount: shown.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 12),
                                itemBuilder: (context, i) => _ServiceCard(
                                  item: shown[i],
                                  onEdit: () => _showServiceDialog(existing: shown[i]),
                                  onToggle: (v) async {
                                    try {
                                      await PartnerCatalogRefs.services(_uid).doc(shown[i].id).update({
                                        'active': v,
                                        'updatedAt': FieldValue.serverTimestamp(),
                                      });
                                    } catch (e) {
                                      _showError('Update Failed', e);
                                    }
                                  },
                                ),
                              ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  void _showServiceDialog({_ServiceItem? existing}) {
    final uid = _uid;
    if (uid == null) return;
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final priceCtrl = TextEditingController(text: existing != null ? '${existing.pricePaisa ~/ 100}' : '');
    final durationCtrl = TextEditingController(text: existing != null ? '${existing.durationMinutes}' : '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String category = existing != null && _categories.contains(existing.category) ? existing.category : _categories.first;
    bool active = existing?.active ?? true;
    bool saving = false;

    InputDecoration deco(String label, [String? hint]) => InputDecoration(
          labelText: label,
          hintText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        );

    Get.dialog(
      StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> save() async {
            final name = nameCtrl.text.trim();
            final price = int.tryParse(priceCtrl.text.trim()) ?? 0;
            final duration = int.tryParse(durationCtrl.text.trim()) ?? 0;
            if (name.isEmpty || price <= 0 || duration <= 0) {
              Get.snackbar('Validation Error', 'Please enter a service name, price and duration.',
                  snackPosition: SnackPosition.BOTTOM,
                  backgroundColor: AppColors.errorContainer,
                  colorText: AppColors.error);
              return;
            }
            setDialogState(() => saving = true);
            final data = {
              'name': name,
              'category': category,
              'pricePaisa': price * 100,
              'durationMinutes': duration,
              'description': descCtrl.text.trim(),
              'active': active,
              'partnerId': uid,
              'updatedAt': FieldValue.serverTimestamp(),
            };
            try {
              final ref = PartnerCatalogRefs.services(uid);
              if (isEdit) {
                await ref.doc(existing.id).update(data);
              } else {
                await ref.add({...data, 'createdAt': FieldValue.serverTimestamp()});
              }
              Get.back();
              Get.snackbar(isEdit ? 'Service Updated' : 'Service Added', '$name saved to your services.',
                  snackPosition: SnackPosition.BOTTOM, duration: const Duration(seconds: 2));
            } catch (e) {
              setDialogState(() => saving = false);
              _showError('Save Failed', e);
            }
          }

          Future<void> delete() async {
            setDialogState(() => saving = true);
            try {
              await PartnerCatalogRefs.services(uid).doc(existing!.id).delete();
              Get.back();
              Get.snackbar('Service Removed', '${existing.name} removed.',
                  snackPosition: SnackPosition.BOTTOM, duration: const Duration(seconds: 2));
            } catch (e) {
              setDialogState(() => saving = false);
              _showError('Delete Failed', e);
            }
          }

          return AlertDialog(
            title: Text(isEdit ? 'Edit Service' : 'Add Service',
                style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(controller: nameCtrl, decoration: deco('Service Name', 'e.g. Engine Oil Change')),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: category,
                      isExpanded: true,
                      items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                      onChanged: (v) => setDialogState(() => category = v!),
                      decoration: deco('Category'),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: priceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: deco('Price (Rs)', '2500'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: durationCtrl,
                            keyboardType: TextInputType.number,
                            decoration: deco('Time (minutes)', '45'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      decoration: deco('Description (optional)', 'What is included in this service?'),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show to customers'),
                      subtitle: const Text('Turn off to pause this service'),
                      value: active,
                      onChanged: (v) => setDialogState(() => active = v),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (isEdit)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  onPressed: saving ? null : delete,
                  child: const Text('Delete'),
                ),
              TextButton(onPressed: saving ? null : () => Get.back(), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.accentGold, foregroundColor: AppColors.darkSlate),
                onPressed: saving ? null : save,
                child: Text(saving ? 'Saving...' : (isEdit ? 'Save Changes' : 'Add Service')),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ServiceItem {
  final String id;
  final String name;
  final String category;
  final int pricePaisa;
  final int durationMinutes;
  final String description;
  final bool active;

  const _ServiceItem({
    required this.id,
    required this.name,
    required this.category,
    required this.pricePaisa,
    required this.durationMinutes,
    required this.description,
    required this.active,
  });

  factory _ServiceItem.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return _ServiceItem(
      id: doc.id,
      name: (d['name'] ?? '').toString(),
      category: (d['category'] ?? 'Other').toString(),
      pricePaisa: (d['pricePaisa'] as num?)?.toInt() ?? 0,
      durationMinutes: (d['durationMinutes'] as num?)?.toInt() ?? 0,
      description: (d['description'] ?? '').toString(),
      active: d['active'] ?? true,
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final _ServiceItem item;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;

  const _ServiceCard({required this.item, required this.onEdit, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return CarfixziCard(
      onTap: onEdit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(item.category, style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
              ),
              StatusBadge(
                label: item.active ? 'LIVE' : 'PAUSED',
                variant: item.active ? StatusBadgeVariant.success : StatusBadgeVariant.neutral,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(item.name, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
          if (item.description.isNotEmpty)
            Text(item.description,
                style: AppTypography.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                CurrencyUtils.formatPaisa(item.pricePaisa),
                style: AppTypography.labelLarge.copyWith(color: AppColors.primaryContainer, fontWeight: FontWeight.w800),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.schedule_rounded, size: 16, color: AppColors.outline),
              const SizedBox(width: 4),
              Text('${item.durationMinutes} min', style: AppTypography.bodySmall.copyWith(color: AppColors.outline)),
              const Spacer(),
              Switch(value: item.active, onChanged: onToggle),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _Stat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value, style: AppTypography.labelLarge.copyWith(color: color, fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          Text(label, style: AppTypography.bodySmall),
        ],
      ),
    );
  }
}

class _CenteredText extends StatelessWidget {
  final String text;
  final bool isError;

  const _CenteredText(this.text, {this.isError = false});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: AppTypography.bodySmall.copyWith(color: isError ? AppColors.error : AppColors.outline),
        ),
      ),
    );
  }
}
