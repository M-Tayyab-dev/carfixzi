import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../firebase_options.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/status_badge.dart';

/// NEW-15: Super Admin Staff & Admin Provisioning (Web / Desktop)
///
/// Regional Admin and Super Admin accounts can ONLY be created here — the public
/// sign-up screen only creates customer and workshop accounts. New staff receive an
/// email to set their own password, so the Super Admin never handles passwords.
class SuperAdminAdminsView extends StatefulWidget {
  const SuperAdminAdminsView({super.key});

  @override
  State<SuperAdminAdminsView> createState() => _SuperAdminAdminsViewState();
}

class _SuperAdminAdminsViewState extends State<SuperAdminAdminsView> {
  static const _regions = [
    'Sahiwal District (Pilot Core)',
    'Chichawatni & Harappa Sector',
    'Okara West Corridor',
    'Pakpattan Northern Sector',
    'All Regions',
  ];

  final _usersRef = FirebaseFirestore.instance.collection(FirestorePaths.users);

  @override
  Widget build(BuildContext context) {
    final stream = _usersRef.where('role', whereIn: ['admin', 'super_admin']).snapshots();

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Admin Provisioning & Staff Governance',
            style: AppTypography.headlineSmall, overflow: TextOverflow.ellipsis),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showProvisionDialog,
        backgroundColor: AppColors.accentGold,
        foregroundColor: AppColors.darkSlate,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Admin'),
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _Message(
                icon: Icons.error_outline_rounded,
                color: AppColors.error,
                text: 'Could not load staff accounts: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

            final staff = snapshot.data!.docs.map(_AdminStaff.fromDoc).toList()
              ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Regional Admin and Super Admin accounts can only be created here. '
                    'The new staff member receives an email to set their own password.',
                    style: AppTypography.bodySmall,
                  ),
                ),
                const SizedBox(height: 16),
                if (staff.isEmpty)
                  const _Message(
                    icon: Icons.group_off_rounded,
                    color: AppColors.outline,
                    text: 'No staff accounts yet. Tap "Add Admin" to create one.',
                  )
                else
                  ...staff.map((admin) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _AdminCard(
                          admin: admin,
                          isProtected: admin.isOwner || admin.uid == FirebaseAuth.instance.currentUser?.uid,
                          onToggleStatus: () => _toggleAdminStatus(admin),
                        ),
                      )),
              ],
            );
          },
        ),
      ),
    );
  }

  String _generateTempPassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%*';
    final rnd = Random.secure();
    return List.generate(24, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  /// Separate Firebase app so creating the staff account does not sign the
  /// Super Admin out of their own session.
  Future<FirebaseAuth> _provisioningAuth() async {
    const name = 'staffProvisioning';
    final existing = Firebase.apps.where((a) => a.name == name);
    final app = existing.isNotEmpty
        ? existing.first
        : await Firebase.initializeApp(name: name, options: DefaultFirebaseOptions.currentPlatform);
    return FirebaseAuth.instanceFor(app: app);
  }

  Future<String> _provisionStaff({
    required String name,
    required String email,
    required String role,
    required String region,
  }) async {
    final me = FirebaseAuth.instance.currentUser;

    // Existing CARFIXZI user with this email? Promote their profile instead.
    final existing = await _usersRef.where('email', isEqualTo: email).limit(1).get();
    if (existing.docs.isNotEmpty) {
      await existing.docs.first.reference.update({
        'role': role,
        'region': region,
        'displayName': name,
        'isActive': true,
        'provisionedBy': me?.uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return '$email already had an account. It now has ${role == 'super_admin' ? 'Super Admin' : 'Regional Admin'} access.';
    }

    final auth = await _provisioningAuth();
    try {
      final cred = await auth.createUserWithEmailAndPassword(email: email, password: _generateTempPassword());
      final newUser = cred.user!;
      await newUser.updateDisplayName(name);

      await _usersRef.doc(newUser.uid).set({
        'uid': newUser.uid,
        'email': email,
        'displayName': name,
        'phone': null,
        'phoneVerified': false,
        'role': role,
        'region': region,
        'partnerType': null,
        'partnerStatus': null,
        'partnerId': null,
        'isActive': true,
        'provisionedBy': me?.uid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await newUser.sendEmailVerification();
      await auth.sendPasswordResetEmail(email: email);
      return 'Account created. $email will receive emails to verify the address and set a password.';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw Exception(
          'This email already has a sign-in account but no CARFIXZI profile. '
          'Ask the person to sign in once, then add them again.',
        );
      }
      throw Exception(e.message ?? e.code);
    } finally {
      await auth.signOut();
    }
  }

  void _showProvisionDialog() {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    String selectedRegion = _regions.first;
    String selectedRole = 'admin';
    bool saving = false;

    Get.dialog(
      StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> submit() async {
            final name = nameCtrl.text.trim();
            final email = emailCtrl.text.trim().toLowerCase();
            if (name.isEmpty || !GetUtils.isEmail(email)) {
              Get.snackbar(
                'Validation Error',
                'Please enter the staff member\'s full name and a valid email.',
                snackPosition: SnackPosition.BOTTOM,
                backgroundColor: AppColors.errorContainer,
                colorText: AppColors.error,
              );
              return;
            }
            setDialogState(() => saving = true);
            try {
              final message = await _provisionStaff(
                name: name,
                email: email,
                role: selectedRole,
                region: selectedRegion,
              );
              Get.back();
              Get.snackbar(
                'Admin Added',
                message,
                snackPosition: SnackPosition.BOTTOM,
                backgroundColor: AppColors.successContainer,
                colorText: AppColors.success,
                duration: const Duration(seconds: 6),
              );
            } catch (e) {
              setDialogState(() => saving = false);
              Get.snackbar(
                'Could Not Add Admin',
                e.toString().replaceFirst('Exception: ', ''),
                snackPosition: SnackPosition.BOTTOM,
                backgroundColor: AppColors.errorContainer,
                colorText: AppColors.error,
                duration: const Duration(seconds: 6),
              );
            }
          }

          InputDecoration deco(String label, [String? hint]) => InputDecoration(
                labelText: label,
                hintText: hint,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              );

          return AlertDialog(
            title: Text('Add Staff Account', style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(controller: nameCtrl, decoration: deco('Full Name', 'e.g. Asad Mehmood')),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: deco('Official Email', 'asad.ops@carfixzi.pk'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedRole,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(value: 'admin', child: Text('Regional Admin')),
                        DropdownMenuItem(value: 'super_admin', child: Text('Super Admin')),
                      ],
                      onChanged: (v) => setDialogState(() => selectedRole = v!),
                      decoration: deco('Access Level'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedRegion,
                      isExpanded: true,
                      items: _regions.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                      onChanged: (v) => setDialogState(() => selectedRegion = v!),
                      decoration: deco('Regional Jurisdiction'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Get.back(), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentGold,
                  foregroundColor: AppColors.darkSlate,
                ),
                onPressed: saving ? null : submit,
                child: Text(saving ? 'Creating...' : 'Create Account'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _toggleAdminStatus(_AdminStaff admin) {
    final isRevoking = admin.isActive;
    Get.defaultDialog(
      title: isRevoking ? 'Revoke Admin Access?' : 'Restore Admin Access?',
      titleStyle: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
      contentPadding: const EdgeInsets.all(20),
      content: Text(
        isRevoking
            ? '${admin.name} will be signed out on their next action and can no longer review workshops or change settings.'
            : 'Restore administrative access for ${admin.name}?',
        style: AppTypography.bodySmall,
      ),
      confirm: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: isRevoking ? AppColors.error : AppColors.success,
          foregroundColor: Colors.white,
        ),
        onPressed: () async {
          Get.back();
          try {
            await _usersRef.doc(admin.uid).update({
              'isActive': !isRevoking,
              'updatedAt': FieldValue.serverTimestamp(),
            });
            Get.snackbar('Access Updated', '${admin.name} is now ${isRevoking ? 'revoked' : 'active'}.',
                snackPosition: SnackPosition.BOTTOM);
          } catch (e) {
            Get.snackbar('Update Failed', '$e', snackPosition: SnackPosition.BOTTOM);
          }
        },
        child: Text(isRevoking ? 'Revoke Access' : 'Restore Access'),
      ),
      cancel: TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
    );
  }
}

class _AdminStaff {
  final String uid;
  final String name;
  final String email;
  final String role;
  final String region;
  final bool isActive;
  final DateTime? createdAt;

  const _AdminStaff({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.region,
    required this.isActive,
    required this.createdAt,
  });

  bool get isSuperAdmin => role == 'super_admin';
  bool get isOwner => email.toLowerCase() == AppConstants.bootstrapSuperAdminEmail;

  factory _AdminStaff.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return _AdminStaff(
      uid: doc.id,
      name: (d['displayName'] as String?)?.trim().isNotEmpty == true ? d['displayName'] as String : 'Unnamed Staff',
      email: (d['email'] ?? '').toString(),
      role: (d['role'] ?? 'admin').toString(),
      region: (d['region'] as String?) ?? 'All Regions',
      isActive: d['isActive'] ?? true,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class _AdminCard extends StatelessWidget {
  final _AdminStaff admin;
  final bool isProtected;
  final VoidCallback onToggleStatus;

  const _AdminCard({required this.admin, required this.isProtected, required this.onToggleStatus});

  @override
  Widget build(BuildContext context) {
    final created = admin.createdAt;
    final assigned = created == null ? '—' : '${created.day}/${created.month}/${created.year}';

    return CarfixziCard(
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: admin.isActive ? AppColors.primaryContainer : AppColors.surfaceDim,
            child: Icon(
              admin.isSuperAdmin ? Icons.admin_panel_settings_rounded : Icons.shield_rounded,
              color: admin.isActive ? Colors.white : AppColors.outline,
              size: 20,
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
                    Text(admin.name, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                    StatusBadge(
                      label: admin.isSuperAdmin ? 'SUPER ADMIN' : 'REGIONAL ADMIN',
                      variant: StatusBadgeVariant.info,
                    ),
                    StatusBadge(
                      label: admin.isActive ? 'Active' : 'Revoked',
                      variant: admin.isActive ? StatusBadgeVariant.success : StatusBadgeVariant.error,
                    ),
                  ],
                ),
                Text(admin.email, style: AppTypography.bodySmall),
                Text(
                  'Jurisdiction: ${admin.region} · Added: $assigned',
                  style: AppTypography.bodySmall.copyWith(color: AppColors.outline, fontSize: 11),
                ),
              ],
            ),
          ),
          if (isProtected)
            Tooltip(
              message: 'Platform owner or your own account cannot be revoked',
              child: const Icon(Icons.lock_rounded, color: AppColors.outline, size: 20),
            )
          else
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: admin.isActive ? AppColors.error : AppColors.success,
                side: BorderSide(color: admin.isActive ? AppColors.error : AppColors.success),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: const Size(0, 32),
              ),
              onPressed: onToggleStatus,
              child: Text(admin.isActive ? 'Revoke' : 'Restore'),
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _Message({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: color),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: AppTypography.bodySmall),
        ],
      ),
    );
  }
}
