enum JsonPropertyType {
  number,
  array,
  string,
  object,
}

abstract class JsonPropery {
  final String name;
  final JsonPropertyType type;
  final bool required;

  JsonPropery(this.name, this.type, {this.required = true});

  Map<String, dynamic> toJson({bool compatibilityMode = false});
}

class NumberPropery extends JsonPropery {
  final double? minimum;
  final double? maximum;

  NumberPropery(String name, {this.maximum, this.minimum})
      : super(
          name,
          JsonPropertyType.number,
        );

  @override
  Map<String, dynamic> toJson({bool compatibilityMode = false}) {
    final result = <String, dynamic>{'type': type.name};

    // Gemini does not support min/max range validation in JsonSchema
    if (!compatibilityMode) {
      if (minimum != null) result['minimum'] = minimum;
      if (maximum != null) result['maximum'] = maximum;
    }

    return result;
  }
}

class ObjectPropery extends JsonPropery {
  final Map<String, JsonPropery> properties;
  final List<String>? requiredProperties;
  final bool additionalProperties;

  ObjectPropery(
    String name, {
    required this.properties,
    this.requiredProperties,
    this.additionalProperties = false,
  }) : super(name, JsonPropertyType.object) {
    assert(properties.isNotEmpty, 'ObjectPropery "$name" must have at least one property');
  }

  @override
  Map<String, dynamic> toJson({bool compatibilityMode = false}) {
    final req = requiredProperties ?? properties.keys.toList(growable: false);

    final result = <String, dynamic>{
      'type': type.name,
      // IMPORTANT: Pass compatibilityMode recursively to children
      'properties': properties.map((k, v) => MapEntry(k, v.toJson(compatibilityMode: compatibilityMode))),
      'required': req,
    };

    // Gemini does not support additionalProperties
    if (!compatibilityMode) {
      result['additionalProperties'] = additionalProperties;
    }

    return result;
  }
}

class ArrayPropery extends JsonPropery {
  final JsonPropertyType itemsType;
  final int maxItems;

  // Used when itemsType == string
  final int itemsMaxLength;

  // Used when itemsType == object
  final Map<String, JsonPropery> objectProperties;
  final List<String>? requiredItemProperties;
  final bool itemsAdditionalProperties;

  ArrayPropery(
    String name, {
    required this.itemsType,
    required this.maxItems,
    this.itemsMaxLength = 200,
    Map<String, JsonPropery>? objectProperties,
    this.requiredItemProperties,
    this.itemsAdditionalProperties = false,
  })  : objectProperties = objectProperties ?? const {},
        super(name, JsonPropertyType.array) {
    if (itemsType == JsonPropertyType.object) {
      assert(this.objectProperties.isNotEmpty,
          'ArrayPropery "$name" with itemsType object requires non-empty objectProperties');
      if (requiredItemProperties != null) {
        assert(
          requiredItemProperties!.every(this.objectProperties.containsKey),
          'All requiredItemProperties must be present in objectProperties for ArrayPropery "$name".',
        );
      }
    }
  }

  @override
  Map<String, dynamic> toJson({bool compatibilityMode = false}) {
    final result = <String, dynamic>{
      'type': type.name,
    };

    // Gemini does not support maxItems on arrays
    if (!compatibilityMode) {
      result['maxItems'] = maxItems;
    }

    // Build the items schema based on itemsType
    Map<String, dynamic> itemsSchema;
    switch (itemsType) {
      case JsonPropertyType.string:
        itemsSchema = {
          'type': JsonPropertyType.string.name,
        };
        // Gemini does not support maxLength on strings
        if (!compatibilityMode) {
          itemsSchema['maxLength'] = itemsMaxLength;
        }
        break;

      case JsonPropertyType.number:
        itemsSchema = {
          'type': JsonPropertyType.number.name,
        };
        break;

      case JsonPropertyType.object:
        final req = requiredItemProperties ?? objectProperties.keys.toList(growable: false);
        itemsSchema = {
          'type': JsonPropertyType.object.name,
          // Recursively pass compatibilityMode
          'properties':
              objectProperties.map((k, v) => MapEntry(k, v.toJson(compatibilityMode: compatibilityMode))),
          'required': req,
        };
        // Gemini does not support additionalProperties
        if (!compatibilityMode) {
          itemsSchema['additionalProperties'] = itemsAdditionalProperties;
        }
        break;

      case JsonPropertyType.array:
        itemsSchema = {
          'type': JsonPropertyType.array.name,
        };
        break;
    }

    result['items'] = itemsSchema;
    return result;
  }
}

class StringPropery extends JsonPropery {
  final int maxLength;

  StringPropery(String name, {required this.maxLength}) : super(name, JsonPropertyType.string);

  @override
  Map<String, dynamic> toJson({bool compatibilityMode = false}) {
    final result = <String, dynamic>{
      'type': type.name,
    };

    // Gemini does not support maxLength
    if (!compatibilityMode) {
      result['maxLength'] = maxLength;
    }

    return result;
  }
}
//TODO Update `StringPropery` constructor to accept a named argument `bool required = true` and pass it to the super constructor.
