class PosException implements Exception {
  const PosException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}
