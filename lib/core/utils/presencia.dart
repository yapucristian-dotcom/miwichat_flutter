String etiquetaPresenciaDe({
  bool? online,
  String? ultimoVistoAt,
  DateTime? ahora,
}) {
  if (online == true) {
    return 'En línea';
  }
  final crudo = ultimoVistoAt;
  if (crudo == null || crudo.isEmpty) {
    return '';
  }
  final visto = DateTime.tryParse(crudo)?.toLocal();
  if (visto == null) {
    return '';
  }
  return 'Último visto ${_relativo(visto, ahora ?? DateTime.now())}';
}

String _relativo(DateTime visto, DateTime ahora) {
  final delta = ahora.difference(visto);
  if (delta.inMinutes < 1) {
    return 'hace un momento';
  }
  if (delta.inMinutes < 60) {
    return 'hace ${delta.inMinutes} min';
  }
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  final diaVisto = DateTime(visto.year, visto.month, visto.day);
  final hora = _hora(visto);
  if (diaVisto == hoy) {
    return 'hoy a las $hora';
  }
  if (diaVisto == hoy.subtract(const Duration(days: 1))) {
    return 'ayer a las $hora';
  }
  return '${visto.day.toString().padLeft(2, '0')}/${visto.month.toString().padLeft(2, '0')}/${visto.year} $hora';
}

String _hora(DateTime dt) {
  return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}
