import 'package:flutter/material.dart';
import 'package:miwichat_flutter/core/theme/aero.dart';

abstract final class AppTheme {
  static TextStyle _texto(
    double size,
    FontWeight peso, {
    double altura = 1.35,
    double espacio = 0,
  }) => TextStyle(
    fontFamily: Aero.fuente,
    fontSize: size,
    fontWeight: peso,
    height: altura,
    letterSpacing: espacio,
    color: Aero.tinta,
  );

  static final _tipografia = TextTheme(
    headlineLarge: _texto(32, FontWeight.w800, altura: 1.2, espacio: -0.8),
    headlineMedium: _texto(28, FontWeight.w800, altura: 1.2, espacio: -0.6),
    headlineSmall: _texto(24, FontWeight.w700, altura: 1.25, espacio: -0.4),
    titleLarge: _texto(22, FontWeight.w700, altura: 1.25, espacio: -0.4),
    titleMedium: _texto(17, FontWeight.w700, espacio: -0.2),
    titleSmall: _texto(15, FontWeight.w600),
    bodyLarge: _texto(16, FontWeight.w400, altura: 1.45),
    bodyMedium: _texto(14, FontWeight.w400, altura: 1.45),
    bodySmall: _texto(13, FontWeight.w400, altura: 1.4),
    labelLarge: _texto(16, FontWeight.w700),
    labelMedium: _texto(14, FontWeight.w600),
    labelSmall: _texto(12, FontWeight.w600),
  );
  static const _forma = RoundedRectangleBorder(borderRadius: Aero.bordes);
  static const _formaBoton = RoundedRectangleBorder(
    borderRadius: Aero.bordesBoton,
  );
  static const _minimoBoton = Size(64, Aero.altoBoton);
  static const _rellenoBoton = EdgeInsets.symmetric(
    horizontal: Espacio.base,
    vertical: Espacio.md,
  );
  static const _menu = MenuStyle(
    backgroundColor: WidgetStatePropertyAll(Aero.blanco),
    surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
    elevation: WidgetStatePropertyAll(3),
    shadowColor: WidgetStatePropertyAll(Aero.sombra),
    shape: WidgetStatePropertyAll(_forma),
  );

  static OutlineInputBorder _borde(Color color, [double ancho = 1]) =>
      OutlineInputBorder(
        borderRadius: Aero.bordesCampo,
        borderSide: BorderSide(color: color, width: ancho),
      );

  static final ThemeData claro = _crearTema();

  static ThemeData _crearTema() {
    const esquema = ColorScheme(
      brightness: Brightness.light,
      primary: Aero.naranja,
      onPrimary: Aero.tinta,
      primaryContainer: Aero.durazno,
      onPrimaryContainer: Aero.tinta,
      secondary: Aero.aqua,
      onSecondary: Aero.tinta,
      secondaryContainer: Aero.cielo,
      onSecondaryContainer: Aero.tinta,
      tertiary: Aero.menta,
      onTertiary: Aero.tinta,
      error: Aero.error,
      onError: Aero.blanco,
      errorContainer: Aero.errorSuave,
      onErrorContainer: Aero.error,
      surface: Aero.blanco,
      surfaceContainerLow: Aero.naranjaSuave,
      surfaceContainer: Aero.reposo,
      surfaceContainerHighest: Aero.linea,
      onSurface: Aero.tinta,
      onSurfaceVariant: Aero.secundaria,
      outline: Aero.contorno,
      outlineVariant: Aero.linea,
      shadow: Aero.sombra,
      scrim: Aero.velo,
      inverseSurface: Aero.tinta,
      onInverseSurface: Aero.blanco,
      inversePrimary: Aero.durazno,
      surfaceTint: Colors.transparent,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
      fontFamily: Aero.fuente,
      textTheme: _tipografia,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: Aero.blanco,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashColor: Aero.acento.withValues(alpha: 0.10),
      highlightColor: Aero.acento.withValues(alpha: 0.06),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: Aero.acento,
        selectionColor: Aero.durazno,
        selectionHandleColor: Aero.acento,
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: Colors.transparent,
        foregroundColor: Aero.tinta,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: _tipografia.titleLarge,
      ),
      cardTheme: const CardThemeData(
        color: Aero.cristal,
        elevation: 2,
        margin: EdgeInsets.zero,
        shadowColor: Aero.sombra,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: Aero.bordes,
          side: BorderSide(color: Aero.blanco),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Aero.naranjaSuave,
        selectedColor: Aero.durazno,
        checkmarkColor: Aero.acento,
        labelStyle: _tipografia.labelMedium,
        padding: const EdgeInsets.symmetric(
          horizontal: Espacio.sm,
          vertical: Espacio.xs,
        ),
        side: BorderSide.none,
        shape: const StadiumBorder(),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: Aero.blanco,
        contentPadding: const EdgeInsets.all(Espacio.base),
        labelStyle: _tipografia.bodyLarge?.copyWith(color: Aero.secundaria),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => _tipografia.labelLarge!.copyWith(
            color: states.contains(WidgetState.error)
                ? Aero.error
                : Aero.acento,
          ),
        ),
        hintStyle: _tipografia.bodyMedium?.copyWith(color: Aero.secundaria),
        errorStyle: _tipografia.bodySmall?.copyWith(color: Aero.error),
        prefixIconColor: Aero.secundaria,
        suffixIconColor: Aero.secundaria,
        border: _borde(Aero.linea),
        enabledBorder: _borde(Aero.linea),
        focusedBorder: _borde(Aero.acento, 1.6),
        disabledBorder: _borde(Aero.reposo),
        errorBorder: _borde(Aero.error),
        focusedErrorBorder: _borde(Aero.error, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Aero.naranja,
          foregroundColor: Aero.tinta,
          disabledBackgroundColor: Aero.reposo,
          disabledForegroundColor: Aero.secundaria,
          // Mantener la misma estructura conserva la transición del indicador
          // de carga al deshabilitar el botón durante el envío.
          backgroundBuilder: (context, states, child) => Ink(
            decoration: states.contains(WidgetState.disabled)
                ? const BoxDecoration(color: Aero.reposo)
                : Aero.botonBrillo,
            child: child,
          ),
          foregroundBuilder: (context, states, child) => AnimatedScale(
            scale: states.contains(WidgetState.pressed) ? 0.97 : 1,
            duration: Aero.duracion(context, Aero.rapido),
            curve: Curves.easeOut,
            child: child,
          ),
          minimumSize: _minimoBoton,
          padding: _rellenoBoton,
          animationDuration: Aero.rapido,
          elevation: 0,
          shape: _formaBoton,
          textStyle: _tipografia.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Aero.tinta,
          minimumSize: _minimoBoton,
          padding: _rellenoBoton,
          side: const BorderSide(color: Aero.linea),
          backgroundColor: Aero.blanco,
          shape: _formaBoton,
          textStyle: _tipografia.labelLarge,
          animationDuration: Aero.rapido,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: Aero.acento,
          textStyle: _tipografia.labelMedium,
          animationDuration: Aero.rapido,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: Aero.naranja,
        foregroundColor: Aero.tinta,
        elevation: 2,
        shape: _formaBoton,
        extendedIconLabelSpacing: Espacio.sm,
        extendedTextStyle: _tipografia.labelLarge,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: Aero.acento,
        textColor: Aero.blanco,
        textStyle: _tipografia.labelSmall,
        largeSize: 20,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
        indicatorColor: Aero.naranjaRico,
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final activo = states.contains(WidgetState.selected);
          return _tipografia.labelSmall!.copyWith(
            fontWeight: activo ? FontWeight.w700 : FontWeight.w500,
            color: activo ? Aero.acento : Aero.secundaria,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? Aero.tinta
                : Aero.secundaria,
            size: Aero.icono,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Aero.blanco,
        modalBarrierColor: Aero.velo,
        dragHandleColor: Aero.linea,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Aero.radioPanel),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Aero.blanco,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: _forma,
        titleTextStyle: _tipografia.titleLarge,
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(menuStyle: _menu),
      menuTheme: const MenuThemeData(style: _menu),
      popupMenuTheme: const PopupMenuThemeData(
        color: Aero.blanco,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shape: _forma,
      ),
      datePickerTheme: const DatePickerThemeData(
        backgroundColor: Aero.blanco,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: Aero.durazno,
        headerForegroundColor: Aero.tinta,
        shape: _forma,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Aero.tinta,
        contentTextStyle: _tipografia.bodyMedium?.copyWith(color: Aero.blanco),
        actionTextColor: Aero.durazno,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(borderRadius: Aero.bordesCampo),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return null;
          return states.contains(WidgetState.selected)
              ? Aero.tinta
              : Aero.contorno;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return null;
          return states.contains(WidgetState.selected)
              ? Aero.naranja
              : Aero.reposo;
        }),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: Aero.naranjaRico,
        inactiveTrackColor: Aero.linea,
        thumbColor: Aero.acento,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: Aero.acento,
        circularTrackColor: Aero.durazno,
        linearTrackColor: Aero.durazno,
        borderRadius: BorderRadius.all(Radius.circular(Espacio.sm)),
      ),
      dividerTheme: const DividerThemeData(color: Aero.linea, space: 1),
      listTileTheme: const ListTileThemeData(
        iconColor: Aero.acento,
        selectedColor: Aero.acento,
        selectedTileColor: Aero.naranjaSuave,
        textColor: Aero.tinta,
        shape: _forma,
      ),
      iconTheme: const IconThemeData(color: Aero.tinta, size: Aero.icono),
    );
  }
}
