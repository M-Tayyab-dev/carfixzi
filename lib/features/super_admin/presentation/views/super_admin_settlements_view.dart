import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../shared/widgets/carfixzi_receipt_dialog.dart';

/// NEW-14: Super Admin Manual Settlement Recording
/// Records audited manual cash settlements against partner commission liabilities.
/// Since CARFIXZI is a cash-on-service model, partners physically collect cash and
/// owe commission to the platform. This screen lets the super admin record when
/// partners submit their commission payments (via bank transfer, cash, cheque, etc.)
///
/// Records are stored in Firestore `settlements`. Only Super Admins can open this
/// screen, and firestore.rules only let Super Admins change or delete records.
/// Every deletion is written to `auditLogs`.
class SuperAdminSettlementsView extends StatefulWidget {
  const SuperAdminSettlementsView({super.key});

  @override
  State<SuperAdminSettlementsView> createState() => _SuperAdminSettlementsViewState();
}

class _SuperAdminSettlementsViewState extends State<SuperAdminSettlementsView> {
  final _ref = FirebaseFirestore.instance.collection(FirestorePaths.settlements);
  String _filterStatus = 'All';

  static const _methods = ['Bank Transfer', 'Physical Cash', 'Cheque', 'JazzCash', 'EasyPaisa'];

  void _toast(String title, String msg, {bool error = false}) {
    Get.snackbar(title, msg,
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: error ? AppColors.errorContainer : AppColors.successContainer,
        colorText: error ? AppColors.error : AppColors.success);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Settlements Ledger', style: AppTypography.headlineSmall),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Record New Settlement',
            icon: const Icon(Icons.add_circle_outline, color: AppColors.success),
            onPressed: _showRecordSettlementDialog,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _ref.orderBy('createdAt', descending: true).snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _Centered('Could not load settlements: ${snapshot.error}', isError: true);
            }
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

            final all = snapshot.data!.docs.map(_SettlementRecord.fromDoc).toList();
            final filtered = _filterStatus == 'All' ? all : all.where((s) => s.status == _filterStatus).toList();
            final outstanding =
                all.where((s) => s.status == 'Outstanding').fold<int>(0, (total, s) => total + s.amountPaisa);
            final settled = all.where((s) => s.status == 'Settled').fold<int>(0, (total, s) => total + s.amountPaisa);

            return Column(
              children: [
                // Summary Bar
                Container(
                  padding: const EdgeInsets.all(16),
                  color: AppColors.surfaceContainerLowest,
                  child: Row(
                    children: [
                      Expanded(
                        child: _SummaryTile(
                          label: 'Outstanding',
                          amount: CurrencyUtils.formatPaisa(outstanding),
                          color: AppColors.error,
                          icon: Icons.warning_amber_rounded,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SummaryTile(
                          label: 'Settled (All Time)',
                          amount: CurrencyUtils.formatPaisa(settled),
                          color: AppColors.success,
                          icon: Icons.check_circle_outline,
                        ),
                      ),
                    ],
                  ),
                ),

                // Status filter
                SizedBox(
                  height: 50,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    children: ['All', 'Outstanding', 'Settled', 'Disputed'].map((status) {
                      final isSelected = status == _filterStatus;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(status),
                          selected: isSelected,
                          labelStyle: AppTypography.labelSmall.copyWith(
                            color: isSelected ? Colors.white : AppColors.onSurfaceVariant,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                          ),
                          selectedColor: AppColors.primaryContainer,
                          backgroundColor: AppColors.surfaceContainerLowest,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
                          side: BorderSide(
                            color: isSelected ? Colors.transparent : const Color.fromRGBO(45, 49, 66, 0.1),
                          ),
                          onSelected: (_) => setState(() => _filterStatus = status),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // Settlements List
                Expanded(
                  child: all.isEmpty
                      ? _EmptyLedger(onAddSamples: _importSampleRecords, onRecord: _showRecordSettlementDialog)
                      : filtered.isEmpty
                          ? const _Centered('No settlements match this filter.')
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final record = filtered[index];
                                return _SettlementRecordCard(
                                  record: record,
                                  onMarkSettled: record.status == 'Settled' ? null : () => _markAsSettled(record),
                                  onToggleDispute: record.status == 'Settled' ? null : () => _toggleDispute(record),
                                  onDelete: () => _confirmDelete(record),
                                );
                              },
                            ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ---- Actions ---------------------------------------------------------------

  void _markAsSettled(_SettlementRecord record) {
    Get.defaultDialog(
      title: 'Confirm Settlement',
      titleStyle: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
      contentPadding: const EdgeInsets.all(20),
      content: Column(
        children: [
          Text(
            'Mark ${record.partnerName}\'s commission of '
            '${CurrencyUtils.formatPaisa(record.amountPaisa)} as settled?',
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: AppColors.warningContainer, borderRadius: BorderRadius.circular(6)),
            child: Text(
              'Ensure physical payment (bank transfer/cash/cheque) has been received.',
              style: AppTypography.bodySmall.copyWith(color: AppColors.warning, fontSize: 11),
            ),
          ),
        ],
      ),
      confirm: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.success,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        ),
        onPressed: () async {
          Get.back();
          try {
            await _ref.doc(record.id).update({
              'status': 'Settled',
              'settledAt': FieldValue.serverTimestamp(),
              'settledBy': FirebaseAuth.instance.currentUser?.email,
            });
            _toast('Settlement Recorded',
                '${record.partnerName} — ${CurrencyUtils.formatPaisa(record.amountPaisa)} marked as settled.');
          } catch (e) {
            _toast('Update Failed', '$e', error: true);
          }
        },
        child: const Text('Confirm Settlement'),
      ),
      cancel: TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
    );
  }

  Future<void> _toggleDispute(_SettlementRecord record) async {
    final next = record.status == 'Disputed' ? 'Outstanding' : 'Disputed';
    try {
      await _ref.doc(record.id).update({'status': next, 'updatedAt': FieldValue.serverTimestamp()});
      _toast('Status Updated', '${record.partnerName} is now $next.');
    } catch (e) {
      _toast('Update Failed', '$e', error: true);
    }
  }

  void _confirmDelete(_SettlementRecord record) {
    final reasonCtrl = TextEditingController();
    Get.dialog(
      AlertDialog(
        title: const Text('Delete Settlement Record?'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${record.partnerName} · ${record.period} · ${CurrencyUtils.formatPaisa(record.amountPaisa)} '
                '(${record.status}) will be permanently removed from the ledger. This cannot be undone.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(
                  labelText: 'Reason (kept in the audit log)',
                  hintText: 'e.g. Duplicate entry',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            icon: const Icon(Icons.delete_forever_rounded, size: 18),
            label: const Text('Delete'),
            onPressed: () async {
              final reason = reasonCtrl.text.trim();
              if (reason.isEmpty) {
                _toast('Reason Required', 'Please give a reason for deleting this record.', error: true);
                return;
              }
              Get.back();
              try {
                final db = FirebaseFirestore.instance;
                final batch = db.batch();
                batch.set(db.collection(FirestorePaths.auditLogs).doc(), {
                  'action': 'settlement_deleted',
                  'settlementId': record.id,
                  'record': record.toMap(),
                  'reason': reason,
                  'by': FirebaseAuth.instance.currentUser?.email,
                  'byUid': FirebaseAuth.instance.currentUser?.uid,
                  'at': FieldValue.serverTimestamp(),
                });
                batch.delete(_ref.doc(record.id));
                await batch.commit();
                _toast('Record Deleted', '${record.partnerName} · ${record.period} was removed.');
              } catch (e) {
                _toast('Delete Failed', '$e', error: true);
              }
            },
          ),
        ],
      ),
    );
  }

  List<String> _recentPeriods() {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final now = DateTime.now();
    return List.generate(6, (i) {
      final d = DateTime(now.year, now.month - i);
      return '${months[d.month - 1]} ${d.year}';
    });
  }

  Future<void> _showRecordSettlementDialog() async {
    // Partner names from the workshop directory, with a manual fallback.
    List<String> partners = [];
    try {
      final snap = await FirebaseFirestore.instance.collection(FirestorePaths.partners).get();
      partners = snap.docs.map((d) => (d.data()['name'] ?? '').toString()).where((n) => n.isNotEmpty).toList()..sort();
    } catch (_) {}
    if (partners.isEmpty) partners = ['Apex GT Motorwerks', 'Royal Auto Detailing Hub', 'PakWheels Express Bay'];

    final amountCtrl = TextEditingController();
    final periods = _recentPeriods();
    String partner = partners.first;
    String period = periods.first;
    String method = _methods.first;
    String status = 'Settled';

    InputDecoration deco(String label) =>
        InputDecoration(labelText: label, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)));

    Get.dialog(StatefulBuilder(builder: (context, setDialogState) {
      return AlertDialog(
        title: Text('Record Settlement', style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: partner,
                  isExpanded: true,
                  items: partners.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                  onChanged: (v) => setDialogState(() => partner = v!),
                  decoration: deco('Partner'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: period,
                  isExpanded: true,
                  items: periods.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                  onChanged: (v) => setDialogState(() => period = v!),
                  decoration: deco('Commission Period'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: deco('Amount (Rs)').copyWith(hintText: 'e.g. 25000', prefixText: 'Rs '),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: method,
                  isExpanded: true,
                  items: _methods.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                  onChanged: (v) => setDialogState(() => method = v!),
                  decoration: deco('Payment Method'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: status,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'Settled', child: Text('Settled (payment received)')),
                    DropdownMenuItem(value: 'Outstanding', child: Text('Outstanding (still owed)')),
                  ],
                  onChanged: (v) => setDialogState(() => status = v!),
                  decoration: deco('Status'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.accentGold, foregroundColor: AppColors.darkSlate),
            onPressed: () async {
              final amount = int.tryParse(amountCtrl.text.trim()) ?? 0;
              if (amount <= 0) {
                _toast('Invalid Amount', 'Enter a valid settlement amount.', error: true);
                return;
              }
              Get.back();
              try {
                await _ref.add({
                  'partnerName': partner,
                  'period': period,
                  'amountPaisa': amount * 100,
                  'method': method,
                  'status': status,
                  if (status == 'Settled') 'settledAt': FieldValue.serverTimestamp(),
                  'recordedBy': FirebaseAuth.instance.currentUser?.email,
                  'createdAt': FieldValue.serverTimestamp(),
                });
                _toast('Settlement Recorded', '$partner — ${CurrencyUtils.formatPaisa(amount * 100)} via $method');
              } catch (e) {
                _toast('Save Failed', '$e', error: true);
              }
            },
            child: const Text('Record'),
          ),
        ],
      );
    }));
  }

  /// Adds the earlier demo records to the database (only offered when the ledger is empty).
  Future<void> _importSampleRecords() async {
    final batch = FirebaseFirestore.instance.batch();
    final samples = [
      ['Apex GT Motorwerks', 'October 2026', 2890000, 'Bank Transfer', 'Outstanding'],
      ['Royal Auto Detailing Hub', 'October 2026', 1250000, 'Physical Cash', 'Outstanding'],
      ['Apex GT Motorwerks', 'September 2026', 3125000, 'Bank Transfer', 'Settled'],
      ['Royal Auto Detailing Hub', 'September 2026', 980000, 'JazzCash', 'Settled'],
      ['PakWheels Express Bay', 'September 2026', 720000, 'EasyPaisa', 'Settled'],
    ];
    for (var i = 0; i < samples.length; i++) {
      final s = samples[i];
      batch.set(_ref.doc('sample_${i + 1}'), {
        'partnerName': s[0],
        'period': s[1],
        'amountPaisa': s[2],
        'method': s[3],
        'status': s[4],
        if (s[4] == 'Settled') 'settledAt': FieldValue.serverTimestamp(),
        'isSample': true,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    try {
      await batch.commit();
      _toast('Sample Records Added', '${samples.length} sample settlements were added.');
    } catch (e) {
      _toast('Could Not Add Samples', '$e', error: true);
    }
  }
}

// ---- Model -------------------------------------------------------------------

class _SettlementRecord {
  final String id;
  final String partnerName;
  final String period;
  final int amountPaisa;
  final String method;
  final String status; // 'Outstanding', 'Settled', 'Disputed'
  final DateTime? settledAt;
  final String? recordedBy;

  const _SettlementRecord({
    required this.id,
    required this.partnerName,
    required this.period,
    required this.amountPaisa,
    required this.method,
    required this.status,
    this.settledAt,
    this.recordedBy,
  });

  String? get settledDate {
    final d = settledAt;
    if (d == null) return status == 'Settled' ? 'Just now' : null;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]} ${d.year}';
  }

  Map<String, dynamic> toMap() => {
        'partnerName': partnerName,
        'period': period,
        'amountPaisa': amountPaisa,
        'method': method,
        'status': status,
      };

  factory _SettlementRecord.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return _SettlementRecord(
      id: doc.id,
      partnerName: (d['partnerName'] ?? 'Partner').toString(),
      period: (d['period'] ?? '').toString(),
      amountPaisa: (d['amountPaisa'] as num?)?.toInt() ?? 0,
      method: (d['method'] ?? '').toString(),
      status: (d['status'] ?? 'Outstanding').toString(),
      settledAt: (d['settledAt'] as Timestamp?)?.toDate(),
      recordedBy: d['recordedBy'] as String?,
    );
  }
}

// ---- Widgets -----------------------------------------------------------------

class _SettlementRecordCard extends StatelessWidget {
  final _SettlementRecord record;
  final VoidCallback? onMarkSettled;
  final VoidCallback? onToggleDispute;
  final VoidCallback onDelete;

  const _SettlementRecordCard({
    required this.record,
    required this.onDelete,
    this.onMarkSettled,
    this.onToggleDispute,
  });

  @override
  Widget build(BuildContext context) {
    final isOutstanding = record.status == 'Outstanding';
    final isDisputed = record.status == 'Disputed';

    return CarfixziCard(
      onTap: () {
        CarfixziReceiptDialog.show(
          context: context,
          receiptNumber: 'STL-${record.id.toUpperCase()}',
          title: 'Partner Commission Settlement Audit',
          partyName: record.partnerName,
          partyRole: 'Workshop Partner',
          vehicleOrMeta: 'Cycle: ${record.period}',
          date: record.settledDate ?? 'Pending',
          totalPaisa: record.amountPaisa,
          paymentMethod: record.method,
          status: record.status,
          items: [
            ReceiptItem(label: 'Partner Name', amount: record.partnerName),
            ReceiptItem(label: 'Settlement Period', amount: record.period),
            ReceiptItem(label: 'Audited Commission Amount', amount: CurrencyUtils.formatPaisa(record.amountPaisa)),
            ReceiptItem(label: 'Settlement Channel', amount: record.method),
            ReceiptItem(label: 'Audit Status', amount: record.status),
          ],
        );
      },
      border: isOutstanding ? Border.all(color: AppColors.error.withOpacity(0.3), width: 1.5) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(record.partnerName, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      '${record.period} · ${record.method}',
                      style: AppTypography.bodySmall.copyWith(color: AppColors.outline),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: record.status,
                variant: isOutstanding
                    ? StatusBadgeVariant.error
                    : isDisputed
                        ? StatusBadgeVariant.warning
                        : StatusBadgeVariant.success,
              ),
              IconButton(
                tooltip: 'Delete record (Super Admin)',
                icon: const Icon(Icons.delete_outline_rounded, color: AppColors.error),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                CurrencyUtils.formatPaisa(record.amountPaisa),
                style: AppTypography.headlineSmall.copyWith(
                  color: isOutstanding ? AppColors.error : AppColors.primaryContainer,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (record.settledDate != null)
                Text(
                  'Settled: ${record.settledDate}',
                  style: AppTypography.bodySmall.copyWith(color: AppColors.success, fontSize: 11),
                ),
              if (onMarkSettled != null)
                Wrap(
                  spacing: 8,
                  children: [
                    if (onToggleDispute != null)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.warning,
                          minimumSize: const Size(0, 34),
                        ),
                        onPressed: onToggleDispute,
                        child: Text(isDisputed ? 'Clear Dispute' : 'Mark Disputed'),
                      ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: const Size(0, 34),
                      ),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Mark Settled'),
                      onPressed: onMarkSettled,
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyLedger extends StatelessWidget {
  final VoidCallback onAddSamples;
  final VoidCallback onRecord;

  const _EmptyLedger({required this.onAddSamples, required this.onRecord});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.outline),
            const SizedBox(height: 10),
            Text('No settlement records yet.', style: AppTypography.bodyMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Record Settlement'),
                  onPressed: onRecord,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.dataset_outlined),
                  label: const Text('Add Sample Records'),
                  onPressed: onAddSamples,
                ),
              ],
            ),
          ],
        ),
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

class _SummaryTile extends StatelessWidget {
  final String label;
  final String amount;
  final Color color;
  final IconData icon;

  const _SummaryTile({
    required this.label,
    required this.amount,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 6),
          Text(amount, style: AppTypography.labelLarge.copyWith(color: color, fontWeight: FontWeight.w800)),
          Text(label, style: AppTypography.bodySmall.copyWith(color: color, fontSize: 10)),
        ],
      ),
    );
  }
}
