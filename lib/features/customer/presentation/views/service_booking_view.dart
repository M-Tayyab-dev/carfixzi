import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../core/constants/firestore_paths.dart';
import '../../../../core/utils/currency_utils.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/carfixzi_button.dart';
import '../../../../shared/widgets/carfixzi_text_field.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../bookings/data/booking_repository.dart';

/// D11: Service Booking & Slot Scheduling Screen
/// The customer picks a published workshop, one of its live services, a date and
/// time slot; the booking is saved in Firestore and the workshop sees it in its queue.
/// Optional route arguments: {'partnerId': String}
class ServiceBookingView extends StatefulWidget {
  const ServiceBookingView({super.key});

  @override
  State<ServiceBookingView> createState() => _ServiceBookingViewState();
}

class _WorkshopOption {
  final String id;
  final String name;
  final String address;

  const _WorkshopOption(this.id, this.name, this.address);
}

class _ServiceOption {
  final String id;
  final String name;
  final String category;
  final int pricePaisa;
  final int minutes;
  final String description;

  const _ServiceOption(this.id, this.name, this.category, this.pricePaisa, this.minutes, this.description);
}

class _ServiceBookingViewState extends State<ServiceBookingView> {
  static const _slots = ['09:00 AM', '10:30 AM', '12:00 PM', '01:30 PM', '03:00 PM', '04:30 PM', '06:00 PM'];

  final _vehicleDetailsCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  List<_WorkshopOption> _workshops = [];
  bool _loadingWorkshops = true;
  _WorkshopOption? _workshop;
  _ServiceOption? _service;
  bool _isMotorcycle = false;
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  String _slot = _slots[1];
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadWorkshops();
  }

  @override
  void dispose() {
    _vehicleDetailsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWorkshops() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection(FirestorePaths.partners)
          .where('published', isEqualTo: true)
          .get();
      final list = snap.docs
          .map((d) => _WorkshopOption(
                d.id,
                (d.data()['name'] ?? 'Workshop').toString(),
                (d.data()['address'] ?? '').toString(),
              ))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      final args = Get.arguments;
      final wanted = args is Map ? args['partnerId'] as String? : null;
      setState(() {
        _workshops = list;
        _workshop = list.firstWhereOrNull((w) => w.id == wanted) ?? (list.isNotEmpty ? list.first : null);
        _loadingWorkshops = false;
      });
    } catch (e) {
      setState(() => _loadingWorkshops = false);
      Get.snackbar('Could Not Load Workshops', '$e', snackPosition: SnackPosition.BOTTOM);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  String _formatDate(DateTime d) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
  }

  Future<void> _handleConfirmBooking() async {
    final workshop = _workshop;
    final service = _service;
    if (workshop == null || service == null) {
      Get.snackbar('Choose a Service', 'Please select a workshop and one of its services.',
          snackPosition: SnackPosition.BOTTOM);
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final details = _vehicleDetailsCtrl.text.trim();
      final id = await BookingRepository.create(
        type: BookingType.workshopService,
        partnerId: workshop.id,
        partnerName: workshop.name,
        serviceId: service.id,
        serviceTitle: service.name,
        pricePaisa: service.pricePaisa,
        vehicle: '${_isMotorcycle ? 'Motorcycle' : 'Car / SUV'}${details.isEmpty ? '' : ' · $details'}',
        scheduledDate: _date,
        timeSlot: _slot,
        address: workshop.address,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );
      Get.offNamed(AppRoutes.serviceTracking, arguments: {'bookingId': id});
      Get.snackbar('Booking Sent', '${workshop.name} will confirm your ${service.name} booking.',
          snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.successContainer, colorText: AppColors.success);
    } catch (e) {
      if (mounted) setState(() => _isSubmitting = false);
      Get.snackbar('Booking Failed', e.toString().replaceFirst('Exception: ', ''),
          snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.errorContainer, colorText: AppColors.error);
    }
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text, style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: Text('Book Service', style: AppTypography.headlineSmall), centerTitle: true),
      body: SafeArea(
        child: _loadingWorkshops
            ? const Center(child: CircularProgressIndicator())
            : _workshops.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No workshops are available for booking yet. Please check back soon.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _sectionTitle('1. Choose Workshop'),
                            DropdownButtonFormField<String>(
                              value: _workshop?.id,
                              isExpanded: true,
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.build_circle_rounded),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              items: _workshops
                                  .map((w) => DropdownMenuItem(
                                        value: w.id,
                                        child: Text(
                                          w.address.isEmpty ? w.name : '${w.name} · ${w.address}',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (id) => setState(() {
                                _workshop = _workshops.firstWhere((w) => w.id == id);
                                _service = null;
                              }),
                            ),
                            const SizedBox(height: 20),
                            _sectionTitle('2. Select Service'),
                            _buildServices(),
                            const SizedBox(height: 20),
                            _sectionTitle('3. Your Vehicle'),
                            Row(
                              children: [
                                Expanded(
                                  child: _VehicleChip(
                                    label: 'Car / SUV',
                                    icon: Icons.directions_car_rounded,
                                    isSelected: !_isMotorcycle,
                                    onTap: () => setState(() => _isMotorcycle = false),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _VehicleChip(
                                    label: 'Motorcycle',
                                    icon: Icons.two_wheeler_rounded,
                                    isSelected: _isMotorcycle,
                                    onTap: () => setState(() => _isMotorcycle = true),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            CarfixziTextField(
                              label: 'Make, Model & Number Plate (optional)',
                              hint: 'e.g. Toyota Corolla 2018 · LEA-1234',
                              controller: _vehicleDetailsCtrl,
                            ),
                            const SizedBox(height: 20),
                            _sectionTitle('4. Date & Time'),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(minimumSize: const Size(double.infinity, 46)),
                              icon: const Icon(Icons.calendar_month_rounded),
                              label: Text(_formatDate(_date)),
                              onPressed: _pickDate,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _slots
                                  .map((slot) => ChoiceChip(
                                        label: Text(slot),
                                        selected: slot == _slot,
                                        selectedColor: AppColors.primaryContainer,
                                        labelStyle: AppTypography.labelMedium.copyWith(
                                          color: slot == _slot ? Colors.white : AppColors.onSurface,
                                          fontWeight: slot == _slot ? FontWeight.w700 : FontWeight.w500,
                                        ),
                                        onSelected: (_) => setState(() => _slot = slot),
                                      ))
                                  .toList(),
                            ),
                            const SizedBox(height: 16),
                            CarfixziTextField(
                              label: 'Notes for the Workshop (optional)',
                              hint: 'Describe the problem or any special request',
                              controller: _notesCtrl,
                              maxLines: 3,
                            ),
                            const SizedBox(height: 20),
                            CarfixziCard(
                              color: AppColors.surfaceContainerLow,
                              child: Column(
                                children: [
                                  _summaryRow('Service',
                                      _service == null ? '—' : CurrencyUtils.formatPaisa(_service!.pricePaisa)),
                                  _summaryRow('When', '${_formatDate(_date)} · $_slot'),
                                  _summaryRow('Payment', 'Cash after the service', valueColor: AppColors.success),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            CarfixziButton(
                              text: 'Confirm Booking',
                              icon: Icons.event_available_rounded,
                              isLoading: _isSubmitting,
                              onPressed: _service == null ? null : _handleConfirmBooking,
                            ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppTypography.bodySmall)),
            Text(value,
                style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700, color: valueColor)),
          ],
        ),
      );

  Widget _buildServices() {
    final workshop = _workshop;
    if (workshop == null) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection(FirestorePaths.partners)
          .doc(workshop.id)
          .collection(FirestorePaths.services)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Text('Could not load services: ${snap.error}', style: AppTypography.bodySmall);
        if (!snap.hasData) return const LinearProgressIndicator();
        final services = snap.data!.docs
            .where((d) => d.data()['active'] != false)
            .map((d) {
              final m = d.data();
              return _ServiceOption(
                d.id,
                (m['name'] ?? 'Service').toString(),
                (m['category'] ?? '').toString(),
                (m['pricePaisa'] as num?)?.toInt() ?? 0,
                (m['durationMinutes'] as num?)?.toInt() ?? 0,
                (m['description'] ?? '').toString(),
              );
            })
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));

        if (services.isEmpty) {
          return Text('${workshop.name} has not listed any services yet. Please choose another workshop.',
              style: AppTypography.bodySmall.copyWith(color: AppColors.outline));
        }
        return Column(
          children: services.map((srv) {
            final isSelected = srv.id == _service?.id;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CarfixziCard(
                color: isSelected ? AppColors.surfaceContainerLowest : AppColors.surfaceContainerLow,
                border: Border.all(
                  color: isSelected ? AppColors.primaryContainer : const Color.fromRGBO(45, 49, 66, 0.1),
                  width: isSelected ? 2.0 : 1.0,
                ),
                onTap: () => setState(() => _service = srv),
                child: Row(
                  children: [
                    Icon(isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                        color: isSelected ? AppColors.primaryContainer : AppColors.outline),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(srv.name, style: AppTypography.labelLarge.copyWith(fontWeight: FontWeight.w700)),
                          if (srv.description.isNotEmpty) Text(srv.description, style: AppTypography.bodySmall),
                          const SizedBox(height: 4),
                          Text(
                            '${CurrencyUtils.formatPaisa(srv.pricePaisa)} · about ${srv.minutes} min'
                            '${srv.category.isEmpty ? '' : ' · ${srv.category}'}',
                            style: AppTypography.labelMedium
                                .copyWith(color: AppColors.primaryContainer, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _VehicleChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _VehicleChip({required this.label, required this.icon, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? AppColors.primary : const Color.fromRGBO(45, 49, 66, 0.12)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: isSelected ? Colors.white : AppColors.darkSlate),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelMedium.copyWith(
                  color: isSelected ? Colors.white : AppColors.darkSlate,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
