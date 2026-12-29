/// Keeps the portal's transit colors without passing CIM symbols to the native
/// renderer or legend swatch generator.
Map<String, dynamic> simplifyTransitRenderer(Map<String, dynamic> renderer) {
  Object? simplify(Object? value) {
    if (value is List) return value.map(simplify).toList();
    if (value is! Map<String, dynamic>) return value;
    if (value['type'] == 'CIMSymbolReference') {
      final symbol = value['symbol'] as Map<String, dynamic>;
      final layers = (symbol['symbolLayers'] as List).cast<Map<String, dynamic>>();
      if (symbol['type'] == 'CIMLineSymbol') {
        // Arrow markers have darker fills; the route color is the line stroke.
        final stroke = layers.firstWhere((layer) => layer['type'] == 'CIMSolidStroke' && layer['enable'] != false);
        return {'type': 'esriSLS', 'style': 'esriSLSSolid', 'color': stroke['color'], 'width': stroke['width']};
      }
      if (symbol['type'] == 'CIMPointSymbol') {
        // Use the colored marker's fill, rather than its black outline or the
        // white center marker.
        final marker = layers.firstWhere((layer) => layer['type'] == 'CIMVectorMarker' && layer['enable'] != false);
        final graphics = (marker['markerGraphics'] as List).cast<Map<String, dynamic>>();
        final fills = graphics.expand(
          (graphic) => (graphic['symbol']['symbolLayers'] as List).cast<Map<String, dynamic>>(),
        );
        final fill = fills.firstWhere((layer) => layer['type'] == 'CIMSolidFill' && layer['enable'] != false);
        return {
          'type': 'esriSMS',
          'style': 'esriSMSCircle',
          'color': fill['color'],
          'size': marker['size'],
          'outline': {
            'type': 'esriSLS',
            'style': 'esriSLSSolid',
            'color': [255, 255, 255, 255],
            'width': 1,
          },
        };
      }
      throw FormatException('Unsupported transit symbol: ${symbol['type']}');
    }
    return value.map((key, entry) => MapEntry(key, simplify(entry)));
  }

  return simplify(renderer) as Map<String, dynamic>;
}
