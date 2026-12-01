import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/constants/firestore_paths.dart';

/// Writes two sample (dummy) workshops — with services and spare parts — into
/// Firestore so the customer map, booking and parts screens have real data.
/// Safe to run more than once: documents use fixed ids and are overwritten.
class SampleWorkshopsSeeder {
  static const sampleIds = ['sample_ws_alnoor', 'sample_ws_speedfix'];

  static final List<Map<String, dynamic>> _workshops = [
    {
      'id': 'sample_ws_alnoor',
      'name': 'Al-Noor Auto Workshop',
      'category': 'Engine, Brakes & Suspension Specialist',
      'address': 'Farid Town Road, Near Chowk Pakistan, Sahiwal',
      'phone': '+92 300 1112233',
      'lat': 30.6645,
      'lng': 73.1020,
      'rating': 4.8,
      'isOpen': true,
      'badge': 'Verified Partner',
      'tags': ['Certified Workshops', 'Brake & Suspension'],
      'services': [
        {'name': 'Engine Oil & Filter Change', 'category': 'Oil Change & Lube', 'price': 3500, 'minutes': 30},
        {'name': 'Front Brake Pad Replacement', 'category': 'Brakes & Suspension', 'price': 2800, 'minutes': 60},
        {'name': 'Computer Diagnostics Scan', 'category': 'Diagnostics & Scanning', 'price': 1500, 'minutes': 20},
        {'name': 'Suspension Check & Repair', 'category': 'Brakes & Suspension', 'price': 4500, 'minutes': 120},
      ],
      'parts': [
        {'sku': 'ALN-OIL-5W30', 'title': 'Synthetic Engine Oil 5W-30 (4L)', 'category': 'Fluids & Lubes', 'fits': 'Most petrol cars', 'price': 7800, 'stock': 24},
        {'sku': 'ALN-BRK-COR', 'title': 'Front Brake Pads Set', 'category': 'Braking', 'fits': 'Toyota Corolla 2014-2022', 'price': 5200, 'stock': 10},
        {'sku': 'ALN-FLT-AIR', 'title': 'Engine Air Filter', 'category': 'Filters', 'fits': 'Honda City / Civic', 'price': 1100, 'stock': 4},
      ],
    },
    {
      'id': 'sample_ws_speedfix',
      'name': 'SpeedFix Car Care & Wash',
      'category': 'Car Wash, Detailing & Electrical',
      'address': 'Jahaz Ground Road, Near Fareed Park, Sahiwal',
      'phone': '+92 321 4445566',
      'lat': 30.6750,
      'lng': 73.1215,
      'rating': 4.6,
      'isOpen': true,
      'badge': 'Mobile Wash Partner',
      'tags': ['Mobile Wash', 'Certified Workshops'],
      'services': [
        {'name': 'Exterior Express Wash', 'category': 'Car Wash & Detailing', 'price': 800, 'minutes': 30},
        {'name': 'Interior Vacuum & Sanitization', 'category': 'Car Wash & Detailing', 'price': 1200, 'minutes': 45},
        {'name': 'Battery Check & Replacement', 'category': 'Electrical & Battery', 'price': 1000, 'minutes': 20},
        {'name': 'AC Gas Refill', 'category': 'AC & Cooling', 'price': 3500, 'minutes': 60},
      ],
      'parts': [
        {'sku': 'SPF-BAT-55', 'title': 'Car Battery 55Ah (Maintenance Free)', 'category': 'Ignition', 'fits': 'Suzuki / Toyota / Honda', 'price': 18500, 'stock': 6},
        {'sku': 'SPF-WIP-22', 'title': 'Wiper Blade Pair 22"', 'category': 'Engine', 'fits': 'Universal', 'price': 1400, 'stock': 15},
        {'sku': 'SPF-PLG-IR', 'title': 'Iridium Spark Plugs (Set of 4)', 'category': 'Ignition', 'fits': 'Suzuki Cultus / Alto', 'price': 4200, 'stock': 3},
      ],
    },
  ];

  /// Returns the number of workshops written.
  static Future<int> seed() async {
    final db = FirebaseFirestore.instance;
    final batch = db.batch();
    final partners = db.collection(FirestorePaths.partners);

    for (final ws in _workshops) {
      final id = ws['id'] as String;
      final ref = partners.doc(id);
      batch.set(ref, {
        'partnerId': id,
        'name': ws['name'],
        'category': ws['category'],
        'address': ws['address'],
        'phone': ws['phone'],
        'location': GeoPoint(ws['lat'] as double, ws['lng'] as double),
        'rating': ws['rating'],
        'isOpen': ws['isOpen'],
        'badge': ws['badge'],
        'tags': ws['tags'],
        'published': true,
        'isSample': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final services = ws['services'] as List<Map<String, dynamic>>;
      for (var i = 0; i < services.length; i++) {
        final s = services[i];
        batch.set(ref.collection(FirestorePaths.services).doc('service_${i + 1}'), {
          'name': s['name'],
          'category': s['category'],
          'pricePaisa': (s['price'] as int) * 100,
          'durationMinutes': s['minutes'],
          'description': '',
          'active': true,
          'partnerId': id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      final parts = ws['parts'] as List<Map<String, dynamic>>;
      for (var i = 0; i < parts.length; i++) {
        final p = parts[i];
        batch.set(ref.collection(FirestorePaths.parts).doc('part_${i + 1}'), {
          'sku': p['sku'],
          'title': p['title'],
          'category': p['category'],
          'compatibility': p['fits'],
          'pricePaisa': (p['price'] as int) * 100,
          'stock': p['stock'],
          'minReserve': 5,
          'partnerId': id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    }

    await batch.commit();
    return _workshops.length;
  }
}
