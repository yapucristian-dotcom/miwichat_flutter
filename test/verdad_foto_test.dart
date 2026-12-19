import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/juegos/verdad/verdad_foto.dart';

Uint8List _jpegMinimo() => Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);

Uint8List _pngMinimo() => Uint8List.fromList([
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ]);

/// BMP 1x1 para forzar la conversión: no es jpg, png, gif ni webp.
Uint8List _bmpRojo() {
  return Uint8List.fromList([
    0x42, 0x4D, 0x3A, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x36, 0x00, 0x00, 0x00,
    0x28, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x00,
    0x18, 0x00, 0x00, 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0xFF, 0x00,
  ]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Reconoce jpg, png, gif y webp por el contenido', () {
    expect(extensionImagenVerdad(_jpegMinimo()), 'jpg');
    expect(extensionImagenVerdad(_pngMinimo()), 'png');
    expect(extensionImagenVerdad(Uint8List.fromList('GIF89a'.codeUnits)), 'gif');
    expect(
      extensionImagenVerdad(
        Uint8List.fromList([
          0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50,
        ]),
      ),
      'webp',
    );
    expect(extensionImagenVerdad(Uint8List.fromList([0, 0, 0, 0x18, 0x66, 0x74, 0x79, 0x70])), isNull);
  });

  test('Una foto JPEG de galería con nombre HEIC se sube como jpg', () async {
    final dir = await Directory.systemTemp.createTemp('verdad_foto_');
    addTearDown(() => dir.delete(recursive: true));
    final origen = File('${dir.path}${Platform.pathSeparator}IMG_1001.heic');
    await origen.writeAsBytes(_jpegMinimo());

    final lista = await prepararFotoVerdad(origen.path);

    expect(lista.nombre, 'respuesta.jpg');
    expect(extensionImagenVerdad(await File(lista.ruta).readAsBytes()), 'jpg');
  });

  test('Una foto de galería que no es jpg ni png se convierte a png', () async {
    final dir = await Directory.systemTemp.createTemp('verdad_bmp_');
    addTearDown(() => dir.delete(recursive: true));
    final origen = File('${dir.path}${Platform.pathSeparator}foto.bmp');
    await origen.writeAsBytes(_bmpRojo());

    final lista = await prepararFotoVerdad(origen.path);
    final bytes = await File(lista.ruta).readAsBytes();

    expect(lista.nombre, 'respuesta.png');
    expect(extensionImagenVerdad(bytes), 'png');

    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 1);
    expect(frame.image.height, 1);
    frame.image.dispose();
    codec.dispose();
  });
}
