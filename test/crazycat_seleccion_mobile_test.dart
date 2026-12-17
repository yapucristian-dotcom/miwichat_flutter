import 'package:crazy_game/widgets/retrato_mobile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miwichat_flutter/features/juegos/crazycat/crazycat_seleccion_mobile_page.dart';

void main() {
  testWidgets('Al elegir un mobile se ve su retrato', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: CrazycatSeleccionMobilePage()),
    );

    expect(find.text('Ovillotanque'), findsWidgets);
    expect(_retratoDe('mobile_ovillotanque'), findsOneWidget);
    final marco = tester.getSize(find.byType(RetratoMobile));
    expect(marco.width, lessThan(180));
    expect(marco.height, lessThan(180));
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Pezcohete'));
    await tester.pump();

    expect(find.text('Capitán Bigotes'), findsOneWidget);
    expect(_retratoDe('mobile_pezcohete'), findsOneWidget);
    expect(_retratoDe('mobile_ovillotanque'), findsNothing);
  });
}

Finder _retratoDe(String archivo) {
  return find.byWidgetPredicate((widget) {
    if (widget is! Image) {
      return false;
    }
    final provider = widget.image;
    return provider is AssetImage && provider.assetName.contains(archivo);
  });
}
