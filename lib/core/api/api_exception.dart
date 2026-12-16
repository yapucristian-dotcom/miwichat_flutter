class ApiException implements Exception {
  const ApiException(this.mensaje, {this.campoErrores = const {}, this.codigo});

  final String mensaje;
  final Map<String, List<String>> campoErrores;
  final int? codigo;

  bool get noEncontrado => codigo == 404;

  /// El servidor nos corto por exceso de peticiones: hay que aflojar el ritmo,
  /// no dar la operacion por perdida.
  bool get limiteExcedido => codigo == 429;

  String get detalle {
    if (campoErrores.isEmpty) {
      return mensaje;
    }
    return campoErrores.values.expand((e) => e).join('\n');
  }

  @override
  String toString() => detalle;
}
