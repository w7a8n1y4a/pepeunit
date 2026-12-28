import 'dart:convert';
import 'dart:typed_data';

import '../instances/portrait.dart';

class FederationSummary {
  FederationSummary.fromJson(Map<String, Object?> json)
    : keyHash = json['instance_key_hash'] as String? ?? '',
      local = json['is_local'] == true,
      enabled = json['enabled'] == true,
      total = json['total_count'] as int? ?? 0,
      connected = json['connected_count'] as int? ?? 0,
      trusted = json['trust_count'] as int? ?? 0,
      pending = json['pending_count'] as int? ?? 0,
      newPeers = json['new_count'] as int? ?? 0,
      blocked = json['blocked_count'] as int? ?? 0,
      users = json['user_count'] as int? ?? 0,
      repos = json['repo_count'] as int? ?? 0,
      units = json['unit_count'] as int? ?? 0,
      topics = json['unit_io_count'] as int? ?? 0,
      internalLinks = json['internal_link_count'] as int? ?? 0,
      externalLinks = json['external_link_count'] as int? ?? 0;

  final String keyHash;
  final bool local, enabled;
  final int total, connected, trusted, pending, newPeers, blocked;
  final int users, repos, units, topics, internalLinks, externalLinks;
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$',
  caseSensitive: false,
);
final _hash = RegExp(r'^[0-9a-f]{64}$', caseSensitive: false);

bool isFingerprint(String value) => _hash.hasMatch(value);

String shortFingerprint(String hash) => hash.length < 16
    ? hash
    : '${hash.substring(0, 7)}…${hash.substring(hash.length - 7)}';

/// Links copied from the application can identify an IO, a Unit, or a user.
String? directoryUuid(String query) {
  if (_uuid.hasMatch(query)) return query.toLowerCase();
  final uri = Uri.tryParse(query);
  if (uri == null) return null;
  final uuid = uri.queryParameters['uuid'] ?? uri.pathSegments.lastOrNull;
  return uuid != null && _uuid.hasMatch(uuid) ? uuid.toLowerCase() : null;
}

Map<String, Object?> directoryFilter(
  String text, {
  bool user = false,
  bool byIo = false,
}) {
  final query = text.trim();
  if (query.isEmpty) return {};
  final id = directoryUuid(query);
  if (id != null) {
    final io = !user && (byIo || query.contains('/io/'));
    return {
      io ? 'unit_io_uuids' : 'uuids': [id],
    };
  }
  if (user && isFingerprint(query)) {
    return {'hash_public_key': query.toLowerCase()};
  }
  return {'search_string': query};
}

Uint8List? federationImage(Object? value) {
  if (value is! String || value.isEmpty) return null;
  try {
    return base64Decode(value);
  } on FormatException {
    return null;
  }
}

class PeerUser {
  PeerUser.fromJson(Map<String, Object?> json)
    : uuid = json['uuid']! as String,
      login = json['login'] as String?,
      owner = json['hash_public_key']! as String,
      image = federationImage(json['image_bin']);

  final String uuid, owner;
  final String? login;
  final Uint8List? image;

  String get label => login ?? shortFingerprint(owner);
}

class PeerUnit {
  PeerUnit.fromJson(Map<String, Object?> json)
    : uuid = json['uuid']! as String,
      name = json['name']! as String,
      repo = json['repo_name'] as String?,
      offline = json['is_offline'] == true,
      image = federationImage(json['image_bin']);

  final String uuid, name;
  final String? repo;
  final bool offline;
  final Uint8List? image;
}

class PeerIo {
  PeerIo.fromJson(Map<String, Object?> json)
    : uuid = json['uuid']! as String,
      name = json['name']! as String,
      type = json['type']! as String;

  final String uuid, name, type;
}

typedef PeerTopics = ({String owner, List<PeerIo> topics});
typedef RemoteInput = ({PeerHead peer, PeerUnit unit, PeerIo io, String owner});
