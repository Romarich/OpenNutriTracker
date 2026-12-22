import 'package:equatable/equatable.dart';

/// What an invitation QR code holds: where the server is, and a single-use
/// code that opens an account on it.
class HouseholdInvite extends Equatable {
  static const _scheme = 'ont-household';

  final Uri server;
  final String code;

  const HouseholdInvite({required this.server, required this.code});

  /// Null when [text] is not an invitation (some other QR code).
  static HouseholdInvite? tryParse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != _scheme) return null;
    final server = parseServer(uri.queryParameters['u'] ?? '');
    final code = uri.queryParameters['c'] ?? '';
    if (server == null || code.isEmpty) return null;
    return HouseholdInvite(server: server, code: code);
  }

  /// Reads an address the way people type one: `192.168.1.20` means
  /// `http://192.168.1.20:8090`, PocketBase's port.
  static Uri? parseServer(String typed) {
    var text = typed.trim();
    if (text.isEmpty) return null;
    final hasScheme = text.contains('://');
    if (!hasScheme) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    // `Uri` forgets a port that is the scheme's default, `:80` included.
    final hasPort = hasScheme || RegExp(r':\d+/*$').hasMatch(text);
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: hasPort ? uri.port : defaultPort,
    );
  }

  static const defaultPort = 8090;

  @override
  String toString() => Uri(
    scheme: _scheme,
    host: 'join',
    queryParameters: {'u': '$server', 'c': code},
  ).toString();

  @override
  List<Object?> get props => ['$server', code];
}
