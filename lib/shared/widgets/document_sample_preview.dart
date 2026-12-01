import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

/// Which kind of upload the example illustration shows.
enum DocumentSampleKind { storefront, cnicFront, cnicBack, taxReturn, selfie }

/// Drawn "what we need" example shown under an empty upload field, so partners
/// know what a good photo looks like. Clearly marked SAMPLE; uploads themselves
/// still go to Cloudinary.
class DocumentSamplePreview extends StatelessWidget {
  final DocumentSampleKind kind;

  const DocumentSamplePreview({super.key, required this.kind});

  String get _tip {
    switch (kind) {
      case DocumentSampleKind.storefront:
        return 'Daylight photo from the street showing your signboard and entrance.';
      case DocumentSampleKind.cnicFront:
        return 'Whole card visible, flat, no glare — name, photo and CNIC number readable.';
      case DocumentSampleKind.cnicBack:
        return 'Back side with address and barcode fully inside the frame.';
      case DocumentSampleKind.taxReturn:
        return 'FBR acknowledgement or NTN certificate (PDF or clear photo of every page).';
      case DocumentSampleKind.selfie:
        return 'Face the camera in good light, no sunglasses or mask, face filling the circle.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Text('Example of what we need',
            style: AppTypography.labelSmall.copyWith(color: AppColors.outline, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            children: [
              Container(
                height: 130,
                width: double.infinity,
                color: AppColors.surfaceContainerLow,
                alignment: Alignment.center,
                child: _illustration(),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(4)),
                  child: const Text('SAMPLE',
                      style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.lightbulb_outline_rounded, size: 14, color: AppColors.outline),
            const SizedBox(width: 4),
            Expanded(child: Text(_tip, style: AppTypography.bodySmall.copyWith(fontSize: 11))),
          ],
        ),
      ],
    );
  }

  Widget _line(double width, {double height = 6, Color? color}) => Container(
        width: width,
        height: height,
        margin: const EdgeInsets.only(bottom: 5),
        decoration: BoxDecoration(color: color ?? Colors.black26, borderRadius: BorderRadius.circular(2)),
      );

  Widget _illustration() {
    switch (kind) {
      case DocumentSampleKind.cnicFront:
        return _card(
          color: const Color(0xFFDCEFD8),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 58,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                child: const Icon(Icons.person_rounded, color: Colors.black38, size: 36),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('PAKISTAN · NATIONAL IDENTITY CARD',
                        style: TextStyle(fontSize: 7, fontWeight: FontWeight.w800, color: Color(0xFF1B5E20))),
                    const SizedBox(height: 6),
                    _line(90),
                    _line(70),
                    const Text('00000-0000000-0',
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.black54)),
                  ],
                ),
              ),
            ],
          ),
        );
      case DocumentSampleKind.cnicBack:
        return _card(
          color: const Color(0xFFDCEFD8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _line(150),
              _line(120),
              _line(140),
              const SizedBox(height: 4),
              Row(
                children: List.generate(
                  26,
                  (i) => Container(width: i.isEven ? 2 : 3, height: 18, margin: const EdgeInsets.only(right: 2), color: Colors.black54),
                ),
              ),
            ],
          ),
        );
      case DocumentSampleKind.taxReturn:
        return Container(
          width: 96,
          height: 116,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.black12),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('FBR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1B5E20))),
              const Text('Tax Return / NTN', style: TextStyle(fontSize: 7, color: Colors.black54)),
              const SizedBox(height: 6),
              _line(70, height: 4),
              _line(60, height: 4),
              _line(74, height: 4),
              _line(50, height: 4),
              const Spacer(),
              Align(
                alignment: Alignment.bottomRight,
                child: Icon(Icons.verified_rounded, size: 18, color: Colors.green.shade700),
              ),
            ],
          ),
        );
      case DocumentSampleKind.selfie:
        return Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: AppColors.primaryContainer, width: 3),
          ),
          child: const Icon(Icons.face_rounded, size: 70, color: Colors.black38),
        );
      case DocumentSampleKind.storefront:
        return SizedBox(
          width: 180,
          height: 110,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: 170,
                height: 24,
                alignment: Alignment.center,
                color: AppColors.primary,
                child: const Text('YOUR WORKSHOP NAME',
                    style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
              ),
              Container(
                width: 170,
                height: 70,
                color: const Color(0xFFE0E0E0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(width: 60, height: 56, color: Colors.black26),
                    const Icon(Icons.car_repair_rounded, size: 34, color: Colors.black45),
                  ],
                ),
              ),
              Container(width: 180, height: 6, color: Colors.black38),
            ],
          ),
        );
    }
  }

  Widget _card({required Color color, required Widget child}) => Container(
        width: 200,
        height: 112,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 2))],
        ),
        child: child,
      );
}
