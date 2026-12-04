/// Type-safe codec for encoding/decoding custom data to/from JSON maps.
class JsonCodec<T> {
  /// Creates a [JsonCodec] with the given [encode] and [decode] functions.
  const JsonCodec({required this.encode, required this.decode});

  /// Encodes a [T] value to a JSON-compatible map.
  final Map<String, dynamic> Function(T value) encode;

  /// Decodes a JSON map to a [T] value.
  final T Function(Map<String, dynamic> json) decode;

  /// Persists an optional payload without silently losing unconfigured data.
  static Map<String, dynamic>? encodeValue<T>(
    T? value,
    Map<String, dynamic> Function(T)? encode,
    String codecName,
  ) {
    if (value == null) return null;
    if (encode == null) {
      throw StateError('A $codecName is required to save application data');
    }
    return encode(value);
  }

  /// Requires the matching application codec when a payload is present.
  static T? decodeValue<T>(
    Object? value,
    T Function(Map<String, dynamic>)? decode,
    String codecName,
  ) {
    if (value == null) return null;
    if (decode == null) {
      throw FormatException('A $codecName is required for dynamic_data');
    }
    return decode(value as Map<String, dynamic>);
  }
}
