import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  final root = Directory.current.path;
  final master = _brandIcon(1024);
  _write(root, 'assets/miudo_logo.png', master);

  for (final entry in <(String, int)>[
    ('android/app/src/main/res/mipmap-mdpi/ic_launcher.png', 48),
    ('android/app/src/main/res/mipmap-hdpi/ic_launcher.png', 72),
    ('android/app/src/main/res/mipmap-xhdpi/ic_launcher.png', 96),
    ('android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png', 144),
    ('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png', 192),
  ]) {
    _write(
      root,
      entry.$1,
      img.copyResize(master, width: entry.$2, height: entry.$2),
    );
  }

  final iosSizes = <String, int>{
    'Icon-App-20x20@1x.png': 20,
    'Icon-App-20x20@2x.png': 40,
    'Icon-App-20x20@3x.png': 60,
    'Icon-App-29x29@1x.png': 29,
    'Icon-App-29x29@2x.png': 58,
    'Icon-App-29x29@3x.png': 87,
    'Icon-App-40x40@1x.png': 40,
    'Icon-App-40x40@2x.png': 80,
    'Icon-App-40x40@3x.png': 120,
    'Icon-App-60x60@2x.png': 120,
    'Icon-App-60x60@3x.png': 180,
    'Icon-App-76x76@1x.png': 76,
    'Icon-App-76x76@2x.png': 152,
    'Icon-App-83.5x83.5@2x.png': 167,
    'Icon-App-1024x1024@1x.png': 1024,
  };
  for (final entry in iosSizes.entries) {
    _write(
      root,
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/${entry.key}',
      img.copyResize(master, width: entry.value, height: entry.value),
    );
  }

  for (final size in <int>[192, 512]) {
    final icon = img.copyResize(master, width: size, height: size);
    _write(root, 'web/icons/Icon-$size.png', icon);
    _write(root, 'web/icons/Icon-maskable-$size.png', icon);
  }
  _write(
    root,
    'web/favicon.png',
    img.copyResize(master, width: 64, height: 64),
  );
}

img.Image _brandIcon(int size) {
  final image = img.Image(width: size, height: size);
  final background = img.ColorRgba8(23, 107, 85, 255);
  final white = img.ColorRgba8(255, 255, 255, 255);
  final radius = size * 0.22;
  img.fill(image, color: background);

  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final cx = x < radius
          ? radius
          : (x >= size - radius ? size - radius - 1 : x);
      final cy = y < radius
          ? radius
          : (y >= size - radius ? size - radius - 1 : y);
      if ((x < radius || x >= size - radius) &&
          (y < radius || y >= size - radius) &&
          (x - cx) * (x - cx) + (y - cy) * (y - cy) > radius * radius) {
        image.setPixelRgba(x, y, 0, 0, 0, 0);
      }
    }
  }

  // A crisp, centered M monogram with enough weight for launcher sizes.
  final thickness = size * 0.075;
  for (final (x1, y1, x2, y2) in <(double, double, double, double)>[
    (0.25, 0.70, 0.25, 0.32),
    (0.25, 0.32, 0.50, 0.53),
    (0.50, 0.53, 0.75, 0.32),
    (0.75, 0.32, 0.75, 0.70),
  ]) {
    img.drawLine(
      image,
      x1: (x1 * size).round(),
      y1: (y1 * size).round(),
      x2: (x2 * size).round(),
      y2: (y2 * size).round(),
      color: white,
      antialias: true,
      thickness: thickness,
    );
  }
  return image;
}

void _write(String root, String relativePath, img.Image image) {
  final file = File(
    '$root${Platform.pathSeparator}${relativePath.replaceAll('/', Platform.pathSeparator)}',
  );
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(img.encodePng(image));
}
