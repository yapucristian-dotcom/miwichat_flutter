import 'package:flutter/material.dart';

/// Valores compartidos de MIWI. Las pantallas obtienen los estilos de Material
/// desde Theme.of(context); las composiciones propias usan estos mismos valores.
abstract final class Aero {
  static const fuente = 'Inter';
  static const cielo = Color(0xFFBDECF2);
  static const durazno = Color(0xFFFFE2C9);
  static const naranja = Color(0xFFFFA76F);
  static const naranjaRico = Color(0xFFF58B56);
  static const tinta = Color(0xFF302923);
  static const blanco = Colors.white;

  // El naranja de marca es para superficies; el oscuro, para texto sobre claro.
  static const acento = Color(0xFF943E19);
  static const secundaria = Color(0xFF645950);
  static const contorno = Color(0xFF867970);
  static const linea = Color(0xFFE7DED7);
  static const reposo = Color(0xFFF2EFEC);
  static const naranjaSuave = Color(0xFFFFF1E6);
  static const aqua = Color(0xFF81D6E0);
  static const menta = Color(0xFFCCF1E2);
  static const visto = Color(0xFF126447);
  static const conectado = Color(0xFF15835E);
  static const error = Color(0xFFAD3040);
  static const errorSuave = Color(0xFFFFE9EA);
  static const cristal = Color(0xEFFFFFFF);
  static const sombra = Color(0x10302923);
  static const velo = Color(0x66302923);

  static const radioCampo = 18.0;
  static const radio = 22.0;
  static const radioPanel = 24.0;
  static const radioPill = 24.0;
  static const altoBoton = 52.0;
  static const icono = 22.0;
  static const bordes = BorderRadius.all(Radius.circular(radio));
  static const bordesCampo = BorderRadius.all(Radius.circular(radioCampo));
  static const bordesBoton = BorderRadius.all(Radius.circular(radioPill));
  static const rapido = Duration(milliseconds: 150);
  static const transicion = Duration(milliseconds: 220);

  static Duration duracion(
    BuildContext context, [
    Duration tiempo = transicion,
  ]) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : tiempo;

  static const fondo = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [cielo, Color(0xFFEDF9F8), Color(0xFFFFF7F0), durazno],
    stops: [0, 0.38, 0.65, 1],
  );
  static const degradadoBoton = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [naranja, naranjaRico],
  );
  static const sombraSuave = [
    BoxShadow(color: sombra, blurRadius: 18, offset: Offset(0, 5)),
  ];
  static const cristalCaja = BoxDecoration(
    borderRadius: bordes,
    color: cristal,
    border: Border.fromBorderSide(BorderSide(color: blanco)),
    boxShadow: sombraSuave,
  );
  static const botonBrillo = BoxDecoration(
    borderRadius: bordesBoton,
    gradient: degradadoBoton,
  );
}

abstract final class Espacio {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const base = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

abstract final class IconosMiwi {
  static const vacio = Icons.forum_outlined;
  static const error = Icons.error_outline_rounded;
  static const buscar = Icons.search_rounded;
  static const desplegar = Icons.keyboard_arrow_down_rounded;
  static const seleccionado = Icons.check_rounded;
  static const fotoNoDisponible = Icons.image_not_supported_outlined;
}
