import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

/// The two things we ask the phone itself to do. Overridden in tests.

/// A photo from the camera or the gallery, or null if the customer backed out.
typedef PhotoPick = Future<XFile?> Function({required bool camera});

/// Shrunk on the phone, so uploads stay small.
final photoPickProvider = Provider<PhotoPick>(
  (ref) =>
      ({required camera}) => ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 640,
        maxHeight: 640,
        imageQuality: 80,
      ),
);

/// Opens the phone's dialler with the number filled in; the customer presses
/// call. False if there's no dialler.
typedef Dial = Future<bool> Function(String number);

final dialProvider = Provider<Dial>(
  (ref) => (number) async {
    try {
      return await launchUrl(Uri(scheme: 'tel', path: number));
    } catch (_) {
      return false;
    }
  },
);
