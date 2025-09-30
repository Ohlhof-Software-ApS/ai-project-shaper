enum JsonPropertyType {
  number,
  array,
  string,
}

abstract class JsonPropery {
  final String name;
  final JsonPropertyType type;
  final bool required;

  JsonPropery(this.name, this.type, {this.required = true});

  Map<String, dynamic> toJson();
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
  Map<String, dynamic> toJson() {
    Map<String, dynamic> result = {'type': type.name};
    if (minimum != null) result.putIfAbsent('minimum', () => minimum);
    if (maximum != null) result.putIfAbsent('maximum', () => maximum);
    return result;
  }
}

class ArrayPropery extends JsonPropery {
  final JsonPropertyType itemsType;
  final int maxItems;
  final int itemsMaxLength;

  ArrayPropery(String name, {required this.itemsType, required this.maxItems, this.itemsMaxLength = 200})
      : super(
          name,
          JsonPropertyType.array,
        );

  @override
  Map<String, dynamic> toJson() {
    Map<String, dynamic> result = {
      'type': type.name,
      'items': {'type': itemsType.name, 'maxLength': itemsMaxLength},
      'maxItems': maxItems,
    };
    return result;
  }
}

class StringPropery extends JsonPropery {
  final int maxLength;

  StringPropery(String name, {required this.maxLength}) : super(name, JsonPropertyType.string);

  @override
  Map<String, dynamic> toJson() {
    Map<String, dynamic> result = {
      'type': type.name,
      'maxLength': maxLength,
    };
    return result;
  }
}
