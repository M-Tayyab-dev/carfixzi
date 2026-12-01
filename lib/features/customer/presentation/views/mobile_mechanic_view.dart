import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/services/media_upload_service.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_typography.dart';
import '../../../../shared/widgets/carfixzi_card.dart';
import '../../../../shared/widgets/carfixzi_button.dart';
import '../../../../shared/widgets/carfixzi_text_field.dart';
import '../../../../shared/widgets/osm_location_picker.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../bookings/data/booking_repository.dart';

/// NEW-04: Mobile Mechanic Minor Issue Request Screen
/// On-demand minor roadside or home mechanic dispatch managed by partner workshop
class MobileMechanicView extends StatefulWidget {
  const MobileMechanicView({super.key});

  @override
  State<MobileMechanicView> createState() => _MobileMechanicViewState();
}

class _MobileMechanicViewState extends State<MobileMechanicView> {
  final _addressCtrl = TextEditingController(text: 'College Road, Near Stadium, Sahiwal');
  final _descriptionCtrl = TextEditingController();
  String _selectedIssue = 'Dead Battery / Jumpstart Required';
  final ImagePicker _imagePicker = ImagePicker();
  final MediaUploadService _mediaService = MediaUploadService();
  Uint8List? _photoBytes;
  String? _photoName;
  String? _photoUrl;
  bool _isUploadingPhoto = false;
  bool _isSubmitting = false;

  final List<String> _commonIssues = [
    'Dead Battery / Jumpstart Required',
    'Flat Tire / Wheel Replacement',
    'Engine Overheating / Coolant Leak',
    'Brake Jam / Unusual Grinding Noise',
    'Other Minor Mechanical Issue',
  ];

  @override
  void dispose() {
    _addressCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  void _choosePhotoSource() {
    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Attach Symptom Photo', style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: AppColors.primaryContainer),
                title: const Text('Take Photo with Camera'),
                onTap: () {
                  Get.back();
                  _pickPhoto(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: AppColors.primaryContainer),
                title: const Text('Choose from Gallery'),
                onTap: () {
                  Get.back();
                  _pickPhoto(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    Uint8List? bytes;
    try {
      final file = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null) return; // User cancelled the picker

      bytes = await file.readAsBytes();
      final name = file.name.isNotEmpty ? file.name : 'symptom_${DateTime.now().millisecondsSinceEpoch}.jpg';
      setState(() {
        _photoBytes = bytes;
        _photoName = name;
        _photoUrl = null;
        _isUploadingPhoto = true;
      });

      final result = await _mediaService.uploadBytes(
        bytes: bytes,
        filename: name,
        folder: 'carfixzi/mobile_mechanic',
        isPdf: false,
      );
      if (!mounted || !identical(_photoBytes, bytes)) return; // Removed or replaced meanwhile
      setState(() {
        _photoUrl = result.secureUrl;
        _isUploadingPhoto = false;
      });
    } catch (e) {
      if (!mounted) return;
      Get.snackbar(
        'Photo Upload Failed',
        'Could not attach your photo: $e',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: AppColors.errorContainer,
        colorText: AppColors.error,
      );
      if (bytes == null || identical(_photoBytes, bytes)) _removePhoto();
    }
  }

  void _removePhoto() {
    setState(() {
      _photoBytes = null;
      _photoName = null;
      _photoUrl = null;
      _isUploadingPhoto = false;
    });
  }

  void _handleSubmit() {
    if (_isUploadingPhoto) {
      Get.snackbar(
        'Photo Still Uploading',
        'Please wait until your symptom photo finishes uploading.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }
    if (_addressCtrl.text.trim().isEmpty) {
      Get.snackbar('Location Needed', 'Please enter where your vehicle is.', snackPosition: SnackPosition.BOTTOM);
      return;
    }
    setState(() => _isSubmitting = true);
    BookingRepository.create(
      type: BookingType.mobileMechanic,
      serviceTitle: 'Mobile Mechanic: $_selectedIssue',
      pricePaisa: 120000, // Rs 1,200 inspection callout
      vehicle: 'Customer Vehicle',
      address: _addressCtrl.text.trim(),
      notes: _descriptionCtrl.text.trim().isEmpty ? null : _descriptionCtrl.text.trim(),
      photoUrl: _photoUrl,
      scheduledDate: DateTime.now(),
      timeSlot: 'As soon as possible',
    ).then((id) {
      Get.offNamed(AppRoutes.serviceTracking, arguments: {'bookingId': id});
    }).catchError((Object e) {
      if (mounted) setState(() => _isSubmitting = false);
      Get.snackbar('Request Failed', e.toString().replaceFirst('Exception: ', ''),
          snackPosition: SnackPosition.BOTTOM, backgroundColor: AppColors.errorContainer, colorText: AppColors.error);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Mobile Mechanic', style: AppTypography.headlineSmall),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Notice Banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color.fromRGBO(45, 49, 66, 0.08)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.handyman_outlined, color: AppColors.primaryContainer, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Nearby verified partner workshops dispatch on-duty mechanics for minor roadside or doorstep repairs.',
                        style: AppTypography.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Issue Category Selector
              Text(
                '1. Select Primary Issue',
                style: AppTypography.headlineSmall.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              ..._commonIssues.map((issue) {
                final isSelected = issue == _selectedIssue;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: CarfixziCard(
                    color: isSelected ? AppColors.surfaceContainerLowest : AppColors.surfaceContainerLow,
                    border: Border.all(
                      color: isSelected ? AppColors.primaryContainer : const Color.fromRGBO(45, 49, 66, 0.1),
                      width: isSelected ? 2.0 : 1.0,
                    ),
                    onTap: () => setState(() => _selectedIssue = issue),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Icon(
                          isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                          size: 18,
                          color: isSelected ? AppColors.primaryContainer : AppColors.outline,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            issue,
                            style: AppTypography.labelMedium.copyWith(
                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 16),

              // Breakdown Location
              CarfixziTextField(
                label: 'Breakdown / Vehicle Location (Sahiwal)',
                hint: 'Street, Landmark, or Area',
                controller: _addressCtrl,
                prefixIcon: const Icon(Icons.pin_drop_outlined, color: AppColors.outline),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primaryContainer,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  ),
                  icon: const Icon(Icons.map_rounded, size: 16),
                  label: const Text('Pick Exact Pin on OpenStreetMap'),
                  onPressed: () async {
                    final result = await OsmLocationPicker.show(
                      context,
                      title: 'Pick Roadside Breakdown Location',
                    );
                    if (result != null) {
                      setState(() => _addressCtrl.text = result.address);
                    }
                  },
                ),
              ),
              const SizedBox(height: 10),

              // Problem Description
              CarfixziTextField(
                label: 'Symptoms Description (Optional)',
                hint: 'Describe sounds, warnings or specific behavior...',
                controller: _descriptionCtrl,
                maxLines: 3,
              ),
              const SizedBox(height: 14),

              // Symptom Photo Upload
              CarfixziCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.camera_alt_outlined, size: 24, color: AppColors.primaryContainer),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Symptom Photo', style: AppTypography.labelMedium.copyWith(fontWeight: FontWeight.w700)),
                              Text(
                                _photoBytes == null
                                    ? 'Attach picture of dashboard warning or engine bay'
                                    : _isUploadingPhoto
                                        ? 'Uploading $_photoName...'
                                        : 'Attached: $_photoName',
                                style: AppTypography.bodySmall.copyWith(
                                  color: _photoUrl != null ? AppColors.success : AppColors.outline,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (_photoBytes == null)
                          TextButton(onPressed: _choosePhotoSource, child: const Text('Attach'))
                        else ...[
                          TextButton(
                            onPressed: _isUploadingPhoto ? null : _choosePhotoSource,
                            child: const Text('Change'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: AppColors.error),
                            onPressed: _removePhoto,
                            child: const Text('Remove'),
                          ),
                        ],
                      ],
                    ),
                    if (_photoBytes != null) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          children: [
                            Image.memory(
                              _photoBytes!,
                              height: 160,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                            if (_isUploadingPhoto)
                              const Positioned.fill(
                                child: ColoredBox(
                                  color: Colors.black26,
                                  child: Center(child: CircularProgressIndicator(color: Colors.white)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Request Button
              CarfixziButton(
                text: 'Request Nearby Mechanic (Rs 1,200 Inspection)',
                icon: Icons.send_rounded,
                isLoading: _isSubmitting,
                onPressed: _handleSubmit,
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

