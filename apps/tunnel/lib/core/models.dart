import 'dart:convert';
import 'dart:math';

String randomToken() {
  final random = Random.secure();
  return base64Url
      .encode(List.generate(32, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

String displayName(String value) {
  var cleaned = value
      .replaceAll(RegExp(r'[\x00-\x1f\x7f/\\<>:"|?*]'), '_')
      .trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
    return 'documento';
  }
  if (RegExp(
    r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)',
    caseSensitive: false,
  ).hasMatch(cleaned)) {
    cleaned = '_$cleaned';
  }
  return cleaned.length > 180 ? cleaned.substring(0, 180) : cleaned;
}

bool validId(String value) => RegExp(r'^[a-f0-9]{64}$').hasMatch(value);
bool validToken(String value) => RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(value);

class Peer {
  Peer({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.sendToken,
    required this.receiveToken,
  });

  final String id;
  String name;
  String host;
  int port;
  final String sendToken;
  final String receiveToken;
  DateTime? seen;
  // Transient capability learned only from an authenticated, pinned probe.
  bool canSendMix = false;
  bool mixSourcePresent = false;
  bool associationRejected = false;
  bool get showMixListen => online && canSendMix && mixSourcePresent;

  bool get online =>
      seen != null &&
      DateTime.now().difference(seen!) < const Duration(seconds: 24);

  factory Peer.fromJson(Map<String, dynamic> json) => Peer(
    id: json['id'] as String,
    name: json['name'] as String,
    host: json['host'] as String,
    port: json['port'] as int,
    sendToken: json['sendToken'] as String,
    receiveToken: json['receiveToken'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'host': host,
    'port': port,
    'sendToken': sendToken,
    'receiveToken': receiveToken,
  };
}

class StagedFile {
  StagedFile({
    required this.id,
    required this.name,
    required this.size,
    required this.sender,
    required this.receivedAt,
    required this.digest,
  });

  final String id;
  final String name;
  final int size;
  final String sender;
  final DateTime receivedAt;
  final String digest;

  factory StagedFile.fromJson(Map<String, dynamic> json) => StagedFile(
    id: json['id'] as String,
    name: json['name'] as String,
    size: json['size'] as int,
    sender: json['sender'] as String,
    receivedAt: DateTime.parse(json['receivedAt'] as String),
    digest: json['digest'] as String,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'size': size,
    'sender': sender,
    'receivedAt': receivedAt.toIso8601String(),
    'digest': digest,
  };
}

class SendJob {
  SendJob({
    required this.id,
    required this.name,
    required this.size,
    required this.digest,
    required this.targets,
  });

  final String id;
  final String name;
  final int size;
  final String digest;
  // peer id -> confirmed delivery
  final Map<String, bool> targets;
  String status = 'Pronto';
  String? error;
  double progress = 0;
  bool get complete => targets.values.every((value) => value);

  factory SendJob.fromJson(Map<String, dynamic> json) {
    final job = SendJob(
      id: json['id'] as String,
      name: json['name'] as String,
      size: json['size'] as int,
      digest: json['digest'] as String,
      targets: Map<String, bool>.from(json['targets'] as Map),
    );
    job.status = job.complete ? 'Consegnato' : 'In attesa: premi Riprova';
    return job;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'size': size,
    'digest': digest,
    'targets': targets,
  };
}

class Invitation {
  Invitation({
    required this.host,
    required this.port,
    required this.fingerprint,
    required this.token,
  });
  final String host;
  final int port;
  final String fingerprint;
  final String token;

  String get link => Uri(
    scheme: 'tunnel',
    host: 'pair',
    queryParameters: {
      'host': host,
      'port': '$port',
      'fp': fingerprint,
      'token': token,
    },
  ).toString();

  factory Invitation.parse(String value) {
    final uri = Uri.parse(value.trim());
    final q = uri.queryParameters;
    final port = int.tryParse(q['port'] ?? '') ?? 0;
    if (uri.scheme != 'tunnel' ||
        uri.host != 'pair' ||
        !validId(q['fp'] ?? '') ||
        !validToken(q['token'] ?? '') ||
        port < 1 ||
        port > 65535 ||
        (q['host'] ?? '').isEmpty) {
      throw const FormatException('Invito non valido');
    }
    return Invitation(
      host: q['host']!,
      port: port,
      fingerprint: q['fp']!,
      token: q['token']!,
    );
  }
}

String sizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
