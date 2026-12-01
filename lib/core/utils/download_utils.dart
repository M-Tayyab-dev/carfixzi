import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens or downloads files stored on Cloudinary.
class DownloadUtils {
  /// Cloudinary images download (instead of opening) when `fl_attachment` is added.
  /// Raw files such as PDFs are returned unchanged.
  static String downloadUrl(String url) {
    const marker = '/image/upload/';
    if (url.contains(marker) && !url.contains('fl_attachment')) {
      return url.replaceFirst(marker, '${marker}fl_attachment/');
    }
    return url;
  }

  static Future<void> open(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) Get.snackbar('Cannot open file', url, snackPosition: SnackPosition.BOTTOM);
  }

  static Future<void> download(String url) => open(downloadUrl(url));
}
