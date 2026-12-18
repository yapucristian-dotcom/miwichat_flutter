import 'package:crazy_game/game/core/models/mobile_catalogo.dart';
import 'package:crazy_game/widgets/retrato_mobile.dart';
import 'package:flutter/material.dart';

/// Detalle de un mobile: piloto, stats y los tres tiros.
class CrazycatSeleccionMobilePage extends StatefulWidget {
  const CrazycatSeleccionMobilePage({super.key, this.inicial = 'ovillotanque'});

  final String inicial;

  @override
  State<CrazycatSeleccionMobilePage> createState() => _CrazycatSeleccionMobilePageState();
}

class _CrazycatSeleccionMobilePageState extends State<CrazycatSeleccionMobilePage> {
  late String _id = widget.inicial;

  @override
  Widget build(BuildContext context) {
    final mobile = CatalogoMobiles.de(_id);
    return Scaffold(
      appBar: AppBar(title: const Text('Elige tu mobile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(child: RetratoMobile(id: _id, lado: 128)),
          const SizedBox(height: 12),
          Text(mobile.nombre, style: Theme.of(context).textTheme.headlineSmall),
          Text(mobile.piloto),
          const SizedBox(height: 8),
          Text(mobile.descripcion),
          const SizedBox(height: 12),
          for (final barra in [
            ('Ataque', mobile.stats[0]),
            ('Defensa', mobile.stats[1]),
            ('Movilidad', mobile.stats[2]),
            ('Dificultad', mobile.stats[3]),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  SizedBox(width: 96, child: Text(barra.$1)),
                  Expanded(
                    child: LinearProgressIndicator(value: barra.$2 / 5),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          for (final tiro in mobile.tiros)
            ListTile(
              title: Text(tiro.nombre),
              subtitle: Text(
                tiro.rayos > 1
                    ? '${tiro.rayos} rayos de ${tiro.dano.round()}'
                    : tiro.rayos == 1
                        ? '1 rayo · daño ${tiro.dano.round()}'
                        : 'Daño ${tiro.dano.round()}  ·  cráter ${tiro.radio.round()}',
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final otro in CatalogoMobiles.todos)
                ChoiceChip(
                  label: Text(otro.nombre),
                  selected: otro.id == _id,
                  onSelected: (_) => setState(() => _id = otro.id),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_id),
            child: Text('ELEGIR ${mobile.nombre.toUpperCase()}'),
          ),
        ],
      ),
    );
  }
}
