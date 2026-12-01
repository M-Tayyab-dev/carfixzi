import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../core/services/notification_email_service.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../shared/widgets/osm_location_picker.dart';

/// Workshop directory for Regional Admins and Super Admins:
/// view every workshop, add new ones, edit details, publish / hide them,
/// and inspect each workshop's services and spare parts.
class AdminWorkshopsView extends StatefulWidget {
  const AdminWorkshopsView({super.key});

  @override
  State<AdminWorkshopsView> createState() => _AdminWorkshopsViewState();
}

class _AdminWorkshopsViewState extends State<AdminWorkshopsView> {
  static const tagOptions = ['Certified Workshops', 'Mobile Wash', 'Brake & Suspension'];

  final _partnersRef = FirebaseFirestore.instance.collection(FirestorePaths.partners);
  String _search = '';
  String _visibility = 'All';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Workshops', style: AppTypography.headlineSmall),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showWorkshopEditor(),
        backgroundColor: AppColors.accentGold,
        foregroundColor: AppColors.darkSlate,
        icon: const Icon(Icons.add_business_rounded),
        label: const Text('Add Workshop'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _partnersRef.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _Centered('Could not load workshops: ${snapshot.error}', isError: true);
                }
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

                final all = snapshot.data!.docs.map(WorkshopRecord.fromDoc).toList()
                  ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                final q = _search.toLowerCase();
                final shown = all.where((w) {
                  final matchesSearch = q.isEmpty ||
                      w.name.toLowerCase().contains(q) ||
                      w.address.toLowerCase().contains(q) ||
                      w.category.toLowerCase().contains(q);
                  final matchesVisibility = _visibility == 'All' ||
                      (_visibility == 'Published' && w.published) ||
                      (_visibility == 'Hidden' && !w.published);
                  return matchesSearch && matchesVisibility;
                }).toList();

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _CountChip('Total', all.length, AppColors.primaryContainer),
                        _CountChip('Published', all.where((w) => w.published).length, AppColors.success),
                        _CountChip('Hidden', all.where((w) => !w.published).length, AppColors.outline),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: 'Search by name, area or category...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: AppColors.surfaceContainerLowest,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: ['All', 'Published', 'Hidden']
                          .map((v) => ChoiceChip(
                                label: Text(v),
                                selected: _visibility == v,
                                onSelected: (_) => setState(() => _visibility = v),
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 12),
                    if (shown.isEmpty)
                      _Centered(all.isEmpty
                          ? 'No workshops yet. Tap "Add Workshop", or approve a partner application.'
                          : 'No workshops match your search.')
                    else
                      ...shown.map((w) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _WorkshopCard(
                              workshop: w,
                              onView: () => Get.to(() => AdminWorkshopDetailsView(workshopId: w.id)),
                              onEdit: () => showWorkshopEditor(existing: w),
                              onTogglePublished: () => _setPublished(w, !w.published),
                              onToggleAccess: () => confirmWorkshopAccessChange(w),
                            ),
                          )),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _setPublished(WorkshopRecord w, bool published) async {
    try {
      await _partnersRef.doc(w.id).update({'published': published, 'updatedAt': FieldValue.serverTimestamp()});
      Get.snackbar(published ? 'Workshop Published' : 'Workshop Hidden',
          published ? '${w.name} is now visible to customers.' : '${w.name} is hidden from customers.',
          snackPosition: SnackPosition.BOTTOM);
    } catch (e) {
      Get.snackbar('Update Failed', '$e', snackPosition: SnackPosition.BOTTOM);
    }
  }
}

/// Revoke or restore a workshop owner's access (sign-in + customer visibility).
void confirmWorkshopAccessChange(WorkshopRecord w) {
  final revoking = !w.accessRevoked;
  Get.defaultDialog(
    title: revoking ? 'Revoke Workshop Access?' : 'Restore Workshop Access?',
    titleStyle: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
    contentPadding: const EdgeInsets.all(20),
    content: Text(
      revoking
          ? '${w.name} will be signed out, cannot use the partner app, and will be hidden from customers.'
          : '${w.name} will be able to sign in again and will be visible to customers.',
      style: AppTypography.bodySmall,
    ),
    confirm: ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: revoking ? AppColors.error : AppColors.success,
        foregroundColor: Colors.white,
      ),
      onPressed: () async {
        Get.back();
        try {
          final db = FirebaseFirestore.instance;
          final batch = db.batch();
          batch.update(db.collection(FirestorePaths.partners).doc(w.id), {
            'accessRevoked': revoking,
            'published': !revoking,
            'accessChangedBy': FirebaseAuth.instance.currentUser?.email,
            'accessChangedAt': FieldValue.serverTimestamp(),
          });
          if (w.hasOwnerAccount) {
            batch.update(db.collection(FirestorePaths.users).doc(w.ownerUid), {
              'isActive': !revoking,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
          await batch.commit();
          if (w.ownerEmail != null) {
            await NotificationEmailService.sendAccessChanged(
              toEmail: w.ownerEmail!,
              businessName: w.name,
              active: !revoking,
            );
          }
          Get.snackbar(revoking ? 'Access Revoked' : 'Access Restored',
              revoking ? '${w.name} can no longer sign in.' : '${w.name} is active again.',
              snackPosition: SnackPosition.BOTTOM);
        } catch (e) {
          Get.snackbar('Update Failed', '$e', snackPosition: SnackPosition.BOTTOM);
        }
      },
      child: Text(revoking ? 'Revoke Access' : 'Restore Access'),
    ),
    cancel: TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
  );
}

/// Add / edit workshop dialog (shared by the list and the details screen).
void showWorkshopEditor({WorkshopRecord? existing}) {
  final isEdit = existing != null;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final categoryCtrl = TextEditingController(text: existing?.category ?? '');
  final addressCtrl = TextEditingController(text: existing?.address ?? '');
  final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
  LatLng? point = existing?.point;
  final tags = <String>{...?existing?.tags};
  bool isOpen = existing?.isOpen ?? true;
  bool published = existing?.published ?? true;
  bool saving = false;

  InputDecoration deco(String label, [String? hint]) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      );

  Get.dialog(
    StatefulBuilder(builder: (context, setDialogState) {
      Future<void> save() async {
        final name = nameCtrl.text.trim();
        final address = addressCtrl.text.trim();
        if (name.isEmpty || address.isEmpty) {
          Get.snackbar('Validation Error', 'Please enter the workshop name and address.',
              snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.errorContainer, colorText: AppColors.error);
          return;
        }
        setDialogState(() => saving = true);
        final data = {
          'name': name,
          'category': categoryCtrl.text.trim().isEmpty ? 'General Auto Workshop' : categoryCtrl.text.trim(),
          'address': address,
          'phone': phoneCtrl.text.trim(),
          if (point != null) 'location': GeoPoint(point!.latitude, point!.longitude),
          'tags': tags.isEmpty ? ['Certified Workshops'] : tags.toList(),
          'isOpen': isOpen,
          'published': published,
          'badge': tags.contains('Mobile Wash') ? 'Mobile Wash Partner' : 'Verified Partner',
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': FirebaseAuth.instance.currentUser?.uid,
        };
        try {
          final ref = FirebaseFirestore.instance.collection(FirestorePaths.partners);
          if (isEdit) {
            await ref.doc(existing.id).set(data, SetOptions(merge: true));
          } else {
            final doc = ref.doc();
            await doc.set({
              ...data,
              'partnerId': doc.id,
              'rating': 4.5,
              'addedByAdmin': true,
              'createdAt': FieldValue.serverTimestamp(),
            });
          }
          Get.back();
          Get.snackbar(isEdit ? 'Workshop Updated' : 'Workshop Added', '$name saved.', snackPosition: SnackPosition.BOTTOM);
        } catch (e) {
          setDialogState(() => saving = false);
          Get.snackbar('Save Failed', '$e', snackPosition: SnackPosition.BOTTOM);
        }
      }

      return AlertDialog(
        title: Text(isEdit ? 'Edit Workshop' : 'Add Workshop',
            style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: nameCtrl, decoration: deco('Workshop Name', 'e.g. Al-Madina Motors')),
                const SizedBox(height: 12),
                TextField(controller: categoryCtrl, decoration: deco('Speciality', 'e.g. Engine & Transmission')),
                const SizedBox(height: 12),
                TextField(controller: addressCtrl, decoration: deco('Address & City', 'Street, area, city')),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.pin_drop_rounded, size: 16),
                    label: Text(point == null ? 'Pin on Map' : 'Map pin set — change'),
                    onPressed: () async {
                      final result = await OsmLocationPicker.show(context, title: 'Pin Workshop Location', initialPoint: point);
                      if (result != null) {
                        setDialogState(() {
                          point = result.point;
                          if (addressCtrl.text.trim().isEmpty) addressCtrl.text = result.address;
                        });
                      }
                    },
                  ),
                ),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: deco('Contact Phone', '+92 300 1234567'),
                ),
                const SizedBox(height: 12),
                Text('Shown under these filters', style: AppTypography.labelMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: _AdminWorkshopsViewState.tagOptions
                      .map((t) => FilterChip(
                            label: Text(t),
                            selected: tags.contains(t),
                            onSelected: (v) => setDialogState(() => v ? tags.add(t) : tags.remove(t)),
                          ))
                      .toList(),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Open now'),
                  value: isOpen,
                  onChanged: (v) => setDialogState(() => isOpen = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Published (visible to customers)'),
                  subtitle: point == null ? const Text('Add a map pin so it appears on the customer map') : null,
                  value: published,
                  onChanged: (v) => setDialogState(() => published = v),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: saving ? null : () => Get.back(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.accentGold, foregroundColor: AppColors.darkSlate),
            onPressed: saving ? null : save,
            child: Text(saving ? 'Saving...' : (isEdit ? 'Save Changes' : 'Add Workshop')),
          ),
        ],
      );
    }),
  );
}

class WorkshopRecord {
  final String id;
  final String name;
  final String category;
  final String address;
  final String phone;
  final LatLng? point;
  final List<String> tags;
  final bool isOpen;
  final bool published;
  final bool isSample;
  final double rating;
  final String? ownerUid;
  final String? ownerEmail;
  final bool accessRevoked;
  final String? approvedByEmail;

  /// True when a workshop owner account is linked (can sign in and be revoked).
  bool get hasOwnerAccount => ownerUid != null && ownerUid!.isNotEmpty;

  const WorkshopRecord({
    required this.id,
    required this.name,
    required this.category,
    required this.address,
    required this.phone,
    required this.point,
    required this.tags,
    required this.isOpen,
    required this.published,
    required this.isSample,
    required this.rating,
    this.ownerUid,
    this.ownerEmail,
    this.accessRevoked = false,
    this.approvedByEmail,
  });

  factory WorkshopRecord.fromMap(String id, Map<String, dynamic> d) {
    final geo = d['location'];
    return WorkshopRecord(
      id: id,
      name: (d['name'] ?? 'Unnamed Workshop').toString(),
      category: (d['category'] ?? 'Workshop').toString(),
      address: (d['address'] ?? '').toString(),
      phone: (d['phone'] ?? '').toString(),
      point: geo is GeoPoint ? LatLng(geo.latitude, geo.longitude) : null,
      tags: List<String>.from((d['tags'] as List?) ?? const []),
      isOpen: d['isOpen'] ?? true,
      published: d['published'] ?? false,
      isSample: d['isSample'] ?? false,
      rating: (d['rating'] as num?)?.toDouble() ?? 0,
      ownerUid: d['ownerUid'] as String?,
      ownerEmail: d['ownerEmail'] as String?,
      accessRevoked: d['accessRevoked'] ?? false,
      approvedByEmail: d['approvedByEmail'] as String?,
    );
  }

  factory WorkshopRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) =>
      WorkshopRecord.fromMap(doc.id, doc.data() ?? {});
}

class _WorkshopCard extends StatelessWidget {
  final WorkshopRecord workshop;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onTogglePublished;
  final VoidCallback onToggleAccess;

  const _WorkshopCard({
    required this.workshop,
    required this.onView,
    required this.onEdit,
    required this.onTogglePublished,
    required this.onToggleAccess,
  });

  @override
  Widget build(BuildContext context) {
    final w = workshop;
    return CarfixziCard(
      onTap: onView,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(w.name, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
              StatusBadge(
                label: w.published ? 'PUBLISHED' : 'HIDDEN',
                variant: w.published ? StatusBadgeVariant.success : StatusBadgeVariant.neutral,
              ),
              if (w.isSample) const StatusBadge(label: 'SAMPLE DATA', variant: StatusBadgeVariant.info),
              if (w.point == null) const StatusBadge(label: 'NO MAP PIN', variant: StatusBadgeVariant.warning),
              if (w.accessRevoked) const StatusBadge(label: 'ACCESS REVOKED', variant: StatusBadgeVariant.error),
            ],
          ),
          const SizedBox(height: 4),
          Text(w.category, style: AppTypography.bodySmall),
          Text(
            [w.address, w.phone].where((s) => s.isNotEmpty).join(' · '),
            style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
          ),
          if (w.approvedByEmail != null)
            Text('Approved by ${w.approvedByEmail}',
                style: AppTypography.bodySmall.copyWith(color: AppColors.outline, fontSize: 11)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(onPressed: onView, icon: const Icon(Icons.visibility_outlined, size: 18), label: const Text('View')),
              TextButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit')),
              TextButton.icon(
                onPressed: onTogglePublished,
                icon: Icon(w.published ? Icons.visibility_off_outlined : Icons.publish_rounded, size: 18),
                label: Text(w.published ? 'Hide' : 'Publish'),
              ),
              if (w.hasOwnerAccount)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: w.accessRevoked ? AppColors.success : AppColors.error),
                  onPressed: onToggleAccess,
                  icon: Icon(w.accessRevoked ? Icons.lock_open_rounded : Icons.block_rounded, size: 18),
                  label: Text(w.accessRevoked ? 'Restore Access' : 'Revoke Access'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Read-only detail page: workshop info, its services and its spare parts.
class AdminWorkshopDetailsView extends StatelessWidget {
  final String workshopId;

  const AdminWorkshopDetailsView({super.key, required this.workshopId});

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection(FirestorePaths.partners).doc(workshopId);

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text('Workshop Details', style: AppTypography.headlineSmall), centerTitle: true),
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: ref.snapshots(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final w = WorkshopRecord.fromDoc(snap.data!);
            return Center(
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
                            children: [
                              Expanded(
                                child: Text(w.name,
                                    style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
                              ),
                              IconButton(
                                tooltip: 'Edit',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => showWorkshopEditor(existing: w),
                              ),
                            ],
                          ),
                          Text(w.category, style: AppTypography.bodySmall),
                          const SizedBox(height: 8),
                          _info(Icons.location_on_outlined, w.address.isEmpty ? '—' : w.address),
                          _info(Icons.phone_outlined, w.phone.isEmpty ? '—' : w.phone),
                          _info(Icons.schedule_rounded, w.isOpen ? 'Open now' : 'Closed'),
                          _info(Icons.pin_drop_outlined,
                              w.point == null ? 'No map pin' : '${w.point!.latitude.toStringAsFixed(4)}, ${w.point!.longitude.toStringAsFixed(4)}'),
                          _info(Icons.visibility_outlined, w.published ? 'Visible to customers' : 'Hidden from customers'),
                          if (w.ownerEmail != null) _info(Icons.person_outline_rounded, 'Owner: ${w.ownerEmail}'),
                          if (w.approvedByEmail != null) _info(Icons.verified_user_outlined, 'Approved by ${w.approvedByEmail}'),
                          if (w.hasOwnerAccount) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.description_outlined, size: 18),
                                  label: const Text('View Uploaded Documents'),
                                  onPressed: () => Get.toNamed(AppRoutes.adminVerifications),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                      foregroundColor: w.accessRevoked ? AppColors.success : AppColors.error),
                                  icon: Icon(w.accessRevoked ? Icons.lock_open_rounded : Icons.block_rounded, size: 18),
                                  label: Text(w.accessRevoked ? 'Restore Access' : 'Revoke Access'),
                                  onPressed: () => confirmWorkshopAccessChange(w),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _CatalogSection(
                      title: 'Services',
                      query: ref.collection(FirestorePaths.services).orderBy('name'),
                      empty: 'This workshop has not listed any services yet.',
                      lineBuilder: (m) => (
                        title: (m['name'] ?? '').toString(),
                        subtitle: '${m['category'] ?? ''} · ${m['durationMinutes'] ?? '-'} min${m['active'] == false ? ' · paused' : ''}',
                        price: CurrencyUtils.formatPaisa((m['pricePaisa'] as num?)?.toInt() ?? 0),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _CatalogSection(
                      title: 'Spare Parts',
                      query: ref.collection(FirestorePaths.parts).orderBy('title'),
                      empty: 'This workshop has not listed any spare parts yet.',
                      lineBuilder: (m) => (
                        title: (m['title'] ?? '').toString(),
                        subtitle: '${m['sku'] ?? ''} · fits ${m['compatibility'] ?? 'Universal'} · ${m['stock'] ?? 0} in stock',
                        price: CurrencyUtils.formatPaisa((m['pricePaisa'] as num?)?.toInt() ?? 0),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _info(IconData icon, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppColors.outline),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: AppTypography.bodySmall)),
          ],
        ),
      );
}

class _CatalogSection extends StatelessWidget {
  final String title;
  final Query<Map<String, dynamic>> query;
  final String empty;
  final ({String title, String subtitle, String price}) Function(Map<String, dynamic>) lineBuilder;

  const _CatalogSection({required this.title, required this.query, required this.empty, required this.lineBuilder});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: query.snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return Text('Could not load: ${snap.error}', style: AppTypography.bodySmall);
            if (!snap.hasData) return const LinearProgressIndicator();
            if (snap.data!.docs.isEmpty) {
              return Text(empty, style: AppTypography.bodySmall.copyWith(color: AppColors.outline));
            }
            return CarfixziCard(
              child: Column(
                children: snap.data!.docs.map((d) {
                  final line = lineBuilder(d.data());
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(line.title, style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700)),
                    subtitle: Text(line.subtitle, style: AppTypography.bodySmall),
                    trailing: Text(line.price,
                        style: AppTypography.labelMedium.copyWith(color: AppColors.primaryContainer, fontWeight: FontWeight.w800)),
                  );
                }).toList(),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _CountChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _CountChip(this.label, this.count, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$count', style: AppTypography.labelLarge.copyWith(color: color, fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          Text(label, style: AppTypography.bodySmall),
        ],
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  final String text;
  final bool isError;

  const _Centered(this.text, {this.isError = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Text(text,
          textAlign: TextAlign.center,
          style: AppTypography.bodySmall.copyWith(color: isError ? AppColors.error : AppColors.outline)),
    );
  }
}
