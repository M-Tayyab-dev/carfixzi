import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/constants/firestore_paths.dart';

/// Firestore locations for a workshop partner's own catalog:
///   partners/{uid}/services/{serviceId}
///   partners/{uid}/parts/{partId}
class PartnerCatalogRefs {
  static String? get currentUid {
    try {
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static DocumentReference<Map<String, dynamic>> partnerDoc(String uid) =>
      FirebaseFirestore.instance.collection(FirestorePaths.partners).doc(uid);

  static CollectionReference<Map<String, dynamic>> services(String uid) =>
      partnerDoc(uid).collection(FirestorePaths.services);

  static CollectionReference<Map<String, dynamic>> parts(String uid) =>
      partnerDoc(uid).collection(FirestorePaths.parts);
}
