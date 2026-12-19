import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Foto lista para subir: el nombre coincide con el contenido real.
class FotoVerdadLista {
  const FotoVerdadLista({required this.ruta, required this.nombre});

  final String ruta;
  final String nombre;
}

/// Extensión que el servidor acepta para una foto, según los bytes.
String? extensionImagenVerdad(Uint8List bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
    return 'jpg';
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'png';
  }
  if (bytes.length >= 6 && bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
    return 'gif';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'webp';
  }
  return null;
}

/// La galería del teléfono suele entregar HEIC. El servidor solo acepta
/// jpg, png, gif y webp, y además exige que el nombre coincida con el contenido.
Future<FotoVerdadLista> prepararFotoVerdad(String ruta, {int lado = 1280}) async {
  final origen = File(ruta);
  final bytes = await origen.readAsBytes();
  if (bytes.isEmpty) {
    throw const FormatException('La foto está vacía.');
  }

  var salida = bytes;
  var extension = extensionImagenVerdad(bytes);
  if (extension == null) {
    salida = await _pngDesdeFoto(bytes, lado: lado);
    extension = 'png';
  }

  final destino = File(
    '${origen.parent.path}${Platform.pathSeparator}verdad_respuesta.$extension',
  );
  await destino.writeAsBytes(salida, flush: true);
  return FotoVerdadLista(ruta: destino.path, nombre: 'respuesta.$extension');
}

Future<Uint8List> _pngDesdeFoto(Uint8List bytes, {required int lado}) async {
  final medidaCodec = await ui.instantiateImageCodec(bytes);
  final medida = await medidaCodec.getNextFrame();
  final ancho = medida.image.width;
  final alto = medida.image.height;
  medida.image.dispose();
  medidaCodec.dispose();

  final mayor = ancho > alto ? ancho : alto;
  final codec = mayor > lado
      ? await ui.instantiateImageCodec(
          bytes,
          targetWidth: ancho >= alto ? lado : null,
          targetHeight: alto > ancho ? lado : null,
        )
      : await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final datos = await frame.image.toByteData(format: ui.ImageByteFormat.png);
  frame.image.dispose();
  codec.dispose();
  if (datos == null) {
    throw const FormatException('No se pudo convertir la foto.');
  }
  return datos.buffer.asUint8List();
}
