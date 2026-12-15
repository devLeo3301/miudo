import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

class AvatarHelper {
  const AvatarHelper._();

  /// Picks an image from the user's device/gallery, center-crops it to a square,
  /// resizes to 200x200, encodes as compact JPEG, and returns its Base64 string.
  static Future<String?> pickAndCompressAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (picked == null) {
      return null;
    }

    final rawBytes = await picked.readAsBytes();
    return compressImageBytesToBase64(rawBytes);
  }

  static String compressImageBytesToBase64(Uint8List rawBytes) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Formato de imagem não suportado.');
    }

    final side = min(decoded.width, decoded.height);
    final offsetX = (decoded.width - side) ~/ 2;
    final offsetY = (decoded.height - side) ~/ 2;

    final cropped = img.copyCrop(
      decoded,
      x: offsetX,
      y: offsetY,
      width: side,
      height: side,
    );

    final resized = img.copyResize(
      cropped,
      width: 200,
      height: 200,
      interpolation: img.Interpolation.average,
    );

    final jpgBytes = img.encodeJpg(resized, quality: 78);
    return base64Encode(jpgBytes);
  }
}
