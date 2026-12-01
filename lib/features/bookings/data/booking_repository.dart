import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/constants/firestore_paths.dart';

/// Booking kinds offered on CARFIXZI.
class BookingType {
  static const workshopService = 'workshop_service';
  static const mobileWash = 'mobile_wash';
  static const mobileMechanic = 'mobile_mechanic';

  static String label(String type) {
    switch (type) {
      case mobileWash:
        return 'Doorstep Wash';
      case mobileMechanic:
        return 'Mobile Mechanic';
      default:
        return 'Workshop Service';
    }
  }

  /// Default platform commission (basis points) per booking kind.
  static int commissionBps(String type) {
    switch (type) {
      case mobileWash:
        return 1200; // 12%
      case mobileMechanic:
        return 1500; // 15%
      default:
        return 1000; // 10%
    }
  }
}

/// Booking lifecycle.
class BookingStatus {
  static const requested = 'requested';
  static const confirmed = 'confirmed';
  static const inProgress = 'in_progress';
  static const completed = 'completed';
  static const cancelled = 'cancelled';

  static const flow = [requested, confirmed, inProgress, completed];

  static String label(String status) {
    switch (status) {
      case requested:
        return 'Requested';
      case confirmed:
        return 'Confirmed';
      case inProgress:
        return 'In Progress';
      case completed:
        return 'Completed';
      case cancelled:
        return 'Cancelled';
      default:
        return status;
    }
  }
}

class BookingEvent {
  final String status;
  final DateTime at;
  final String? note;
  final String? by;

  const BookingEvent({required this.status, required this.at, this.note, this.by});

  Map<String, dynamic> toMap() => {
        'status': status,
        'at': Timestamp.fromDate(at),
        if (note != null) 'note': note,
        if (by != null) 'by': by,
      };

  factory BookingEvent.fromMap(Map<String, dynamic> m) => BookingEvent(
        status: (m['status'] ?? '').toString(),
        at: (m['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
        note: m['note'] as String?,
        by: m['by'] as String?,
      );
}

class Booking {
  final String id;
  final String type;
  final String customerUid;
  final String customerName;
  final String? customerEmail;
  final String? partnerId;
  final String? partnerName;
  final String serviceTitle;
  final String? serviceId;
  final int pricePaisa;
  final String vehicle;
  final DateTime? scheduledDate;
  final String? timeSlot;
  final String? address;
  final String? notes;
  final String? photoUrl;
  final String status;
  final String paymentStatus; // unpaid | cash_received
  final int commissionBps;
  final List<BookingEvent> timeline;
  final DateTime? createdAt;

  const Booking({
    required this.id,
    required this.type,
    required this.customerUid,
    required this.customerName,
    required this.customerEmail,
    required this.partnerId,
    required this.partnerName,
    required this.serviceTitle,
    required this.serviceId,
    required this.pricePaisa,
    required this.vehicle,
    required this.scheduledDate,
    required this.timeSlot,
    required this.address,
    required this.notes,
    required this.photoUrl,
    required this.status,
    required this.paymentStatus,
    required this.commissionBps,
    required this.timeline,
    required this.createdAt,
  });

  bool get isActive => status != BookingStatus.completed && status != BookingStatus.cancelled;
  bool get isOpenRequest => partnerId == null && status == BookingStatus.requested;
  int get commissionPaisa => (pricePaisa * commissionBps / 10000).round();
  String get reference => 'CFX-${id.substring(0, id.length < 6 ? id.length : 6).toUpperCase()}';

  factory Booking.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return Booking(
      id: doc.id,
      type: (d['type'] ?? BookingType.workshopService).toString(),
      customerUid: (d['customerUid'] ?? '').toString(),
      customerName: (d['customerName'] ?? 'Customer').toString(),
      customerEmail: d['customerEmail'] as String?,
      partnerId: d['partnerId'] as String?,
      partnerName: d['partnerName'] as String?,
      serviceTitle: (d['serviceTitle'] ?? 'Service').toString(),
      serviceId: d['serviceId'] as String?,
      pricePaisa: (d['pricePaisa'] as num?)?.toInt() ?? 0,
      vehicle: (d['vehicle'] ?? '').toString(),
      scheduledDate: (d['scheduledDate'] as Timestamp?)?.toDate(),
      timeSlot: d['timeSlot'] as String?,
      address: d['address'] as String?,
      notes: d['notes'] as String?,
      photoUrl: d['photoUrl'] as String?,
      status: (d['status'] ?? BookingStatus.requested).toString(),
      paymentStatus: (d['paymentStatus'] ?? 'unpaid').toString(),
      commissionBps: (d['commissionBps'] as num?)?.toInt() ?? BookingType.commissionBps((d['type'] ?? '').toString()),
      timeline: ((d['timeline'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => BookingEvent.fromMap(Map<String, dynamic>.from(m)))
          .toList(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Reads and writes bookings in Firestore (`bookings` collection).
class BookingRepository {
  static CollectionReference<Map<String, dynamic>> get _ref =>
      FirebaseFirestore.instance.collection(FirestorePaths.bookings);

  static User? get _user => FirebaseAuth.instance.currentUser;

  /// Creates a booking for the signed-in customer and returns its id.
  static Future<String> create({
    required String type,
    required String serviceTitle,
    required int pricePaisa,
    required String vehicle,
    String? partnerId,
    String? partnerName,
    String? serviceId,
    DateTime? scheduledDate,
    String? timeSlot,
    String? address,
    String? notes,
    String? photoUrl,
  }) async {
    final user = _user;
    if (user == null) throw Exception('Please sign in to make a booking.');
    final now = DateTime.now();
    final doc = await _ref.add({
      'type': type,
      'customerUid': user.uid,
      'customerName': user.displayName?.trim().isNotEmpty == true ? user.displayName : (user.email ?? 'Customer'),
      'customerEmail': user.email,
      'partnerId': partnerId, // null = open request any matching workshop can accept
      'partnerName': partnerName,
      'serviceId': serviceId,
      'serviceTitle': serviceTitle,
      'pricePaisa': pricePaisa,
      'vehicle': vehicle,
      if (scheduledDate != null) 'scheduledDate': Timestamp.fromDate(scheduledDate),
      'timeSlot': timeSlot,
      'address': address,
      'notes': notes,
      'photoUrl': photoUrl,
      'status': BookingStatus.requested,
      'paymentStatus': 'unpaid',
      'commissionBps': BookingType.commissionBps(type),
      'timeline': [BookingEvent(status: BookingStatus.requested, at: now, by: user.email).toMap()],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  static Stream<Booking?> watch(String id) =>
      _ref.doc(id).snapshots().map((d) => d.exists ? Booking.fromDoc(d) : null);

  /// Newest first (sorted on the device so no composite index is needed).
  static List<Booking> _sorted(QuerySnapshot<Map<String, dynamic>> snap) =>
      snap.docs.map(Booking.fromDoc).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));

  static Stream<List<Booking>> watchMyBookings() {
    final uid = _user?.uid;
    if (uid == null) return Stream.value(const []);
    return _ref.where('customerUid', isEqualTo: uid).snapshots().map(_sorted);
  }

  static Stream<List<Booking>> watchWorkshopBookings(String partnerId) =>
      _ref.where('partnerId', isEqualTo: partnerId).snapshots().map(_sorted);

  /// Unassigned doorstep wash / mobile mechanic requests any workshop can accept.
  static Stream<List<Booking>> watchOpenRequests() =>
      _ref.where('partnerId', isNull: true).snapshots().map(_sorted);

  static Future<void> _update(Booking b, Map<String, dynamic> fields, String status, {String? note}) {
    return _ref.doc(b.id).update({
      ...fields,
      'status': status,
      'timeline': FieldValue.arrayUnion([
        BookingEvent(status: status, at: DateTime.now(), note: note, by: _user?.email).toMap(),
      ]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// A workshop takes an open request.
  static Future<void> accept(Booking b, {required String partnerId, required String partnerName}) =>
      _update(b, {'partnerId': partnerId, 'partnerName': partnerName}, BookingStatus.confirmed,
          note: 'Accepted by $partnerName');

  static Future<void> setStatus(Booking b, String status, {String? note}) => _update(b, {}, status, note: note);

  /// Workshop completes the job and confirms the cash was received.
  static Future<void> completeWithCash(Booking b) =>
      _update(b, {'paymentStatus': 'cash_received', 'completedAt': FieldValue.serverTimestamp()},
          BookingStatus.completed, note: 'Cash received');

  static Future<void> cancel(Booking b, {String? reason}) =>
      _update(b, {'cancelReason': reason}, BookingStatus.cancelled, note: reason);
}
