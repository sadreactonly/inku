import 'dart:io';
import 'dart:math';
import 'package:image/image.dart' as img;

void main(List<String> args) {
  final dir = args.single;
  final output = File('$dir/covers.bin').openSync(mode: FileMode.write);
  final records = <String>[];
  final hashes = <String>{};
  const titles = [
    'Night',
    'Dawn',
    'Harbor',
    'Ice',
    'Spring',
    'Rain',
    'Forest',
    'Echo',
    'Desert',
    'Ocean',
    'Summit',
    'Cloud',
    'Field',
    'Signal',
    'River',
    'Rust',
    'Sky',
    'Wind',
  ];
  const names = [
    'Lane',
    'Moss',
    'Vale',
    'Hale',
    'Park',
    'Stone',
    'Lee',
    'Cole',
    'Moon',
    'Roy',
    'Hall',
    'Wells',
    'Baker',
    'Ray',
  ];
  final random = Random(4218);
  for (int i = 0; i < 252; i++) {
    final title = '${titles[i % 18]} ${i ~/ 18 + 1}';
    final author = '${String.fromCharCode(65 + i % 18)}. ${names[i ~/ 18]}';
    final image = img.Image(width: 144, height: 192, numChannels: 3);
    final cx = random.nextInt(90) + 27, cy = random.nextInt(64) + 50;
    final radius = random.nextInt(23) + 13;
    final phase = random.nextDouble() * 6.28;
    for (final p in image) {
      final x = p.x, y = p.y;
      var v = 110 + i % 6 * 16 + y ~/ 5;
      if (pow(x - cx, 2) + pow(y - cy, 2) < radius * radius) v = 251;
      for (int layer = 0; layer < 4; layer++) {
        if (y >
            96 +
                layer * 21 +
                19 * sin(phase + layer + x / (14 + i % 21)) +
                6 * sin(x / 7 + layer))
          v = 111 - layer * 32;
      }
      if (y < 30 || y >= 169) v = 21;
      final gray = (v + random.nextInt(13) - 6).clamp(0, 255);
      p.setRgb(gray, gray, gray);
    }
    img.drawString(
      image,
      title,
      x: 8,
      y: 4,
      font: img.arial14,
      color: img.ColorUint8.rgb(255, 255, 255),
    );
    img.drawString(
      image,
      author,
      x: 8,
      y: 170,
      font: img.arial14,
      color: img.ColorUint8.rgb(255, 255, 255),
    );
    final bytes = img.encodeJpg(image, quality: 86);
    if (!hashes.add(String.fromCharCodes(bytes)))
      throw StateError('Duplicate JPEG');
    records.add('${output.positionSync()}\t${bytes.length}\t$title\t$author');
    output.writeFromSync(bytes);
  }
  output.closeSync();
  File('$dir/books.tsv').writeAsStringSync('${records.join("\n")}\n');
  print('${hashes.length} unique JPEGs');
}
