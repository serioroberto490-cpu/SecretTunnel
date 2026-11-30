import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'identity.dart';
import 'knock_pairing.dart';
import 'models.dart';
import 'mix_check_guard.dart';
import 'mix_session.dart';
import 'mix_fault.dart';
import '../platform/mix_audio.dart';

const discoveryPort = 45871;
const defaultTransferPort = 45872;
const maxFileBytes = 10 * 1024 * 1024 * 1024;

typedef _PeerAddress = ({String host, int port});

class _PeerUnauthorized implements Exception {
  const _PeerUnauthorized();
}

class MixCheckDeferred implements Exception {
  @override
  String toString() => 'Check audio in corso: riprova il file dopo l’ascolto';
}

class TunnelService extends ChangeNotifier {
  TunnelService({
    required this.root,
    required this.secrets,
    this.preferredPort = defaultTransferPort,
    this.discovery = true,
    this.lanDiscoveryPort = discoveryPort,
    MixAudioPlatform? audioPlatform,
  }) : audioPlatform = audioPlatform ?? NativeMixAudio();

  final Directory root;
  final SecretStore secrets;
  final int preferredPort;
  final bool discovery;
  final int lanDiscoveryPort;
  final MixAudioPlatform audioPlatform;
  late final MixSession audio = MixSession(
    platform: audioPlatform,
    guard: mixCheck,
    transport: _jsonCall,
    isTrusted: (peer) => !_closed && peers.contains(peer),
    onError: inform,
  )..addListener(_changed);
  bool _blocksMixFiles(String peerId) =>
      mixCheck.blocksFiles(peerId) || audio.blocksFiles(peerId);
  final Map<String, int> _activeReceivePeers = {};
  final Set<String> _activeSendPeers = {};
  late final MixCheckGuard mixCheck = MixCheckGuard(
    hasActiveTransfer: (peerId) =>
        _activeSendPeers.contains(peerId) ||
        (_activeReceivePeers[peerId] ?? 0) > 0,
  )..addListener(_mixCheckChanged);

  void _mixCheckChanged() {
    // The audio engine, not a repaint/UI timer, will own the listening lease.
    _changed();
  }

  final Map<String, NearbyDevice> _nearby = {};
  List<NearbyDevice> get nearby => _nearby.values
      .where((d) => d.online && !peers.any((p) => p.id == d.id))
      .toList();
  bool visibleToNewDevices = true;
  late final KnockPairing knocks = KnockPairing(
    localId: () => id,
    localName: () => name,
    localPort: () => port,
    enabled: () => visibleToNewDevices && listening && !_closed,
    transport: _jsonCall,
    trust: (peer) async {
      if (peers.any((p) => p.id == peer.id)) {
        throw StateError(
          'Dispositivo già associato: revoca prima di riassociare',
        );
      }
      peers.add(peer);
      try {
        await _saveSecrets();
      } on Object {
        peers.remove(peer);
        rethrow;
      }
      _nearby.remove(peer.id);
      _changed();
    },
  )..addListener(_changed);
  final List<Peer> peers = [];
  final List<StagedFile> inbox = [];
  final List<SendJob> jobs = [];
  final Map<String, String> _receipts = {};
  final Set<String> _receiving = {};
  final Map<String, HttpRequest> _inboundRequests = {};
  final Set<String> _cancelledReceives = {};
  final Set<Peer> _probingSaved = {};
  final Map<Peer, _PeerAddress> _probingAnnounced = {};
  final Map<Peer, _PeerAddress> _pendingAnnouncement = {};
  final Set<HttpClient> _clients = {};
  final Set<Future<void>> _handlers = {};
  final Set<String> _cancelled = {};
  final Map<String, double> incomingProgress = {};
  final List<String> addresses = [];
  Map<String, dynamic> _credentials = {};
  Future<void> _writes = Future.value();
  Future<void> _secretWrites = Future.value();
  Future<void> _networkWrites = Future.value();
  Future<void>? _sendOperation;
  HttpServer? _server;
  RandomAccessFile? _instanceLock;
  RawDatagramSocket? _udp;
  Timer? _timer;
  Timer? _invitationTimer;
  DateTime? _invitationExpires;
  String? _invitationToken;
  int _reservedBytes = 0;
  int _requests = 0;
  bool _sending = false;
  bool _closed = false;
  int _lastPaint = 0;
  String name = Platform.isWindows ? Platform.localHostname : 'Bagno Android';
  String? message;
  bool ready = false;
  bool get listening => _server != null;
  bool get busy => _sending || _receiving.isNotEmpty;
  String get id => _credentials['id'] as String;
  int get port => _server?.port ?? preferredPort;
  int get usedBytes => inbox.fold(0, (sum, item) => sum + item.size);
  // Safety quota is shared by completed and currently receiving files.
  int quotaBytes = 10 * 1024 * 1024 * 1024;
  Directory get _inboxDir => Directory('${root.path}/inbox');
  Directory get _outboxDir => Directory('${root.path}/outbox');
  File inboxFile(StagedFile item) => File('${_inboxDir.path}/${item.id}.bin');
  File outboxFile(SendJob job) => File('${_outboxDir.path}/${job.id}.bin');

  void _changed({bool progressOnly = false}) {
    if (_closed) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (progressOnly && now - _lastPaint < 180) return;
    _lastPaint = now;
    notifyListeners();
  }

  void inform(String text) {
    message = text;
    _changed();
  }

  Future<void> initialize() async {
    await _inboxDir.create(recursive: true);
    await _outboxDir.create(recursive: true);
    _instanceLock = await File('${root.path}/instance.lock')
        .open(mode: FileMode.append);
    try {
      await _instanceLock!.lock(FileLock.exclusive);
    } on FileSystemException {
      await _instanceLock!.close();
      _instanceLock = null;
      throw StateError('Tunnel è già aperto per questo profilo utente.');
    }
    final saved = await secrets.read();
    if (saved == null) {
      _credentials = Map<String, dynamic>.from(await createIdentity());
      _credentials['name'] = name;
      _credentials['peers'] = <dynamic>[];
      await _saveSecrets();
    } else {
      _credentials = Map<String, dynamic>.from(jsonDecode(saved) as Map);
      name = _credentials['name'] as String;
      visibleToNewDevices =
          _credentials['visibleToNewDevices'] as bool? ?? true;
      peers.addAll(
        (_credentials['peers'] as List).map(
          (item) => Peer.fromJson(Map<String, dynamic>.from(item as Map)),
        ),
      );
    }
    final state = File('${root.path}/state.json');
    if (await state.exists()) {
      final data = jsonDecode(await state.readAsString()) as Map;
      inbox.addAll(
        (data['inbox'] as List).map(
          (item) => StagedFile.fromJson(Map<String, dynamic>.from(item as Map)),
        ),
      );
      jobs.addAll(
        (data['jobs'] as List).map(
          (item) => SendJob.fromJson(Map<String, dynamic>.from(item as Map)),
        ),
      );
      _receipts.addAll(Map<String, String>.from(data['receipts'] as Map));
      quotaBytes = (data['quotaBytes'] as int?) ?? quotaBytes;
    }
    // A partial file can never appear as successfully received after restart.
    await for (final entity in _inboxDir.list()) {
      if (entity is File && entity.path.endsWith('.part')) {
        await entity.delete();
      }
    }
    final missing = <StagedFile>[];
    for (final item in inbox) {
      if (!await inboxFile(item).exists()) missing.add(item);
    }
    inbox.removeWhere(missing.contains);
    final retainedInbox = inbox.map((item) => '${item.id}.bin').toSet();
    await for (final entity in _inboxDir.list()) {
      if (entity is File &&
          entity.path.endsWith('.bin') &&
          !retainedInbox.contains(entity.uri.pathSegments.last)) {
        await entity.delete();
      }
    }
    final retainedOutbox = jobs
        .where((j) => !j.complete)
        .map((j) => '${j.id}.bin')
        .toSet();
    await for (final entity in _outboxDir.list()) {
      if (entity is File &&
          entity.path.endsWith('.bin') &&
          !retainedOutbox.contains(entity.uri.pathSegments.last)) {
        await entity.delete();
      }
    }
    // Drafts have not been submitted; interrupted imports are temporary.
    final draftDir = Directory('${root.path}/drafts');
    if (await draftDir.exists()) {
      await for (final entity in draftDir.list()) {
        if (entity is File && entity.path.endsWith('.bin')) {
          await entity.delete();
        }
      }
    }
    await startNetwork();
    ready = true;
    _changed();
  }

  Future<void> _saveSecrets() async {
    _credentials['name'] = name;
    _credentials['visibleToNewDevices'] = visibleToNewDevices;
    _credentials['peers'] = peers.map((p) => p.toJson()).toList();
    final snapshot = jsonEncode(_credentials);
    final operation = _secretWrites.then((_) => secrets.write(snapshot));
    _secretWrites = operation.catchError((Object _) {});
    await operation;
  }

  Future<void> _persist() {
    // Take the snapshot now and serialize disk writes, including receive/send.
    final data = jsonEncode({
      'version': 1,
      'inbox': inbox.map((i) => i.toJson()).toList(),
      'jobs': jobs.map((j) => j.toJson()).toList(),
      'receipts': _receipts,
      'quotaBytes': quotaBytes,
    });
    final operation = _writes.then((_) async {
      final temporary = File('${root.path}/state.next');
      await temporary.writeAsString(data, flush: true);
      await temporary.rename('${root.path}/state.json');
    });
    // Recover the serialization chain, but propagate this failure to the caller.
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> rename(String value) async {
    final next = displayName(value);
    if (next.length > 40) throw ArgumentError('Massimo 40 caratteri');
    name = next;
    await _saveSecrets();
    _beacon();
    _changed();
  }

  Future<void> setVisibleToNewDevices(bool value) async {
    visibleToNewDevices = value;
    if (!value) {
      knocks.stop();
      _nearby.clear();
    }
    await _saveSecrets();
    _beacon();
    _changed();
  }

  Future<void> setQuota(int bytes) async {
    if (bytes < usedBytes + _reservedBytes || bytes < 1024 * 1024) {
      throw ArgumentError('Il limite deve superare lo spazio già occupato');
    }
    quotaBytes = bytes;
    await _persist();
    _changed();
  }

  Future<void> startNetwork() {
    final operation = _networkWrites.then((_) => _startNetwork());
    _networkWrites = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _startNetwork() async {
    if (_server != null || _closed) return;
    final context = SecurityContext()
      ..useCertificateChainBytes(
        utf8.encode(_credentials['certificate'] as String),
      )
      ..usePrivateKeyBytes(utf8.encode(_credentials['privateKey'] as String));
    try {
      _server = await HttpServer.bindSecure(
        InternetAddress.anyIPv4,
        preferredPort,
        context,
      );
    } on SocketException {
      // Also permits two local instances during automated loopback tests.
      _server = await HttpServer.bindSecure(
        InternetAddress.anyIPv4,
        0,
        context,
      );
    }
    _server!.idleTimeout = const Duration(seconds: 35);
    _server!.listen(
      (request) {
        final operation = _handle(request);
        _handlers.add(operation);
        unawaited(
          operation.whenComplete(() => _handlers.remove(operation)).catchError((
            Object error,
          ) {
            inform('Connessione interrotta: $error');
          }),
        );
      },
      onError: (Object error) {
        inform('Errore di rete: $error');
      },
    );
    addresses.clear();
    for (final interface in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    )) {
      addresses.addAll(interface.addresses.map((a) => a.address));
    }
    if (discovery) {
      try {
        _udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          lanDiscoveryPort,
          reuseAddress: true,
          reusePort: !Platform.isWindows,
        );
        _udp!.broadcastEnabled = true;
        _udp!.listen((event) {
          if (event == RawSocketEvent.read) {
            final packet = _udp?.receive();
            if (packet != null) _discovered(packet);
          }
        }, onError: (Object _) {});
      } on SocketException {
        inform(
          'Scoperta automatica non disponibile. Usa un invito con indirizzo.',
        );
      }
      _beacon();
      _timer = Timer.periodic(const Duration(seconds: 8), (_) {
        _nearby.removeWhere((_, device) => !device.online);
        _beacon();
        for (final peer in List<Peer>.of(peers)) {
          unawaited(probe(peer));
        }
        _changed();
      });
      for (final peer in peers) {
        unawaited(probe(peer));
      }
    }
    _changed();
  }

  Future<void> scanNetwork() async {
    if (!listening) {
      throw StateError('Apri la connessione locale per cercare dispositivi');
    }
    _nearby.removeWhere((_, device) => !device.online);
    _beacon(scan: true);
    await Future.wait(List<Peer>.of(peers).map(probe));
    _changed();
  }

  DateTime? _lastScanReply;

  void _beacon({bool scan = false, InternetAddress? replyTo}) {
    if (_udp == null || _server == null) return;
    final bytes = utf8.encode(
      jsonEncode({
        'app': 'tunnel-lan-v1',
        'id': id,
        'port': port,
        if (visibleToNewDevices) 'name': name,
        if (visibleToNewDevices) 'knock': 2,
        if (scan) 'scan': true,
      }),
    );
    try {
      _udp!.send(
        bytes,
        replyTo ?? InternetAddress('255.255.255.255'),
        lanDiscoveryPort,
      );
    } on SocketException {
      // Paired peers are also probed directly; broadcast is not mandatory.
    }
  }

  void _discovered(Datagram packet) {
    if (packet.data.length > 512) return;
    try {
      final data = jsonDecode(utf8.decode(packet.data)) as Map;
      if (data['app'] != 'tunnel-lan-v1' || data['id'] == id) return;
      final found = peers.where((p) => p.id == data['id']).firstOrNull;
      final candidatePort = data['port'];
      if (candidatePort is! int || candidatePort < 1 || candidatePort > 65535) {
        return;
      }
      if (data['scan'] == true &&
          data['id'] is String &&
          validId(data['id'] as String) &&
          (visibleToNewDevices || found != null)) {
        final now = DateTime.now();
        if (_lastScanReply == null ||
            now.difference(_lastScanReply!) >= const Duration(seconds: 1)) {
          _lastScanReply = now;
          _beacon(replyTo: packet.address);
        }
      }
      if (found == null) {
        final candidateId = data['id'];
        final candidateName = data['name'];
        if (!visibleToNewDevices ||
            data['knock'] != 2 ||
            candidateId is! String ||
            !validId(candidateId) ||
            candidateName is! String ||
            candidateName.length > 40) {
          return;
        }
        if (_nearby.length >= 64 && !_nearby.containsKey(candidateId)) return;
        final previous = _nearby[candidateId];
        final device = NearbyDevice(
          id: candidateId,
          name: displayName(candidateName),
          host: packet.address.address,
          port: candidatePort,
        );
        _nearby[candidateId] = device;
        if (previous == null ||
            !previous.online ||
            previous.host != device.host ||
            previous.port != device.port ||
            previous.name != device.name) {
          _changed();
        }
        return;
      }
      // Discovery data is untrusted: promote address only after a pinned TLS probe.
      unawaited(
        probe(found, host: packet.address.address, atPort: candidatePort),
      );
    } on Object {
      // Ignore unrelated or malformed LAN datagrams.
    }
  }

  HttpClient _client(String fingerprint) {
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 5)
      ..idleTimeout = const Duration(seconds: 5)
      ..findProxy = ((_) => 'DIRECT')
      ..badCertificateCallback = (certificate, host, port) =>
          sha256.convert(certificate.der).toString() == fingerprint;
    _clients.add(client);
    return client;
  }

  void _closeClient(HttpClient client) {
    client.close(force: true);
    _clients.remove(client);
  }

  Future<Map<String, dynamic>> _jsonCall({
    required String host,
    required int atPort,
    required String fingerprint,
    required String path,
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final client = _client(fingerprint);
    try {
      final request = await client
          .openUrl(
            body == null ? 'GET' : 'POST',
            Uri(scheme: 'https', host: host, port: atPort, path: path),
          )
          .timeout(const Duration(seconds: 8));
      request.followRedirects = false;
      if (token != null) {
        request.headers.set('authorization', 'Bearer $token');
        request.headers.set('x-tunnel-device', id);
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      final data = await _readJson(response);
      if (response.statusCode != 200) {
        if (path == '/v1/status' && response.statusCode == 401) {
          throw const _PeerUnauthorized();
        }
        if (path.startsWith('/v1/mix/')) {
          throw MixFault(
            response.statusCode == 401
                ? 'mix_unauthorized'
                : response.statusCode == 404
                ? 'mix_version'
                : (data['code'] is String &&
                          MixFault.messages.containsKey(data['code'])
                      ? data['code'] as String
                      : 'mix_unavailable'),
          );
        }
        throw HttpException(
          data['error'] as String? ?? 'Connessione rifiutata',
        );
      }
      return data;
    } finally {
      _closeClient(client);
    }
  }

  Future<void> probe(Peer peer, {String? host, int? atPort}) async {
    if (!listening || !peers.contains(peer)) return;
    final saved = (host: peer.host, port: peer.port);
    final target = (host: host ?? saved.host, port: atPort ?? saved.port);
    if (target == saved) {
      if (_probingAnnounced.containsKey(peer) || !_probingSaved.add(peer)) {
        return;
      }
      try {
        await _probeAddress(peer, target, saved);
      } finally {
        _probingSaved.remove(peer);
      }
      return;
    }
    // One extra probe per peer: never let a slow saved address block discovery,
    // or let repeated broadcasts spawn unbounded TLS connections.
    if (_probingAnnounced[peer] case final current?) {
      if (target != current) _pendingAnnouncement[peer] = target;
      return;
    }
    final server = _server;
    var next = target;
    try {
      while (identical(server, _server) && peers.contains(peer)) {
        _probingAnnounced[peer] = next;
        await _probeAddress(peer, next, (host: peer.host, port: peer.port));
        final pending = _pendingAnnouncement.remove(peer);
        if (pending == null || pending == (host: peer.host, port: peer.port)) {
          break;
        }
        next = pending;
      }
    } finally {
      _probingAnnounced.remove(peer);
      _pendingAnnouncement.remove(peer);
    }
  }

  Future<void> _probeAddress(
    Peer peer,
    _PeerAddress target,
    _PeerAddress saved,
  ) async {
    final server = _server;
    bool stillCurrent() =>
        identical(server, _server) &&
        peers.contains(peer) &&
        (host: peer.host, port: peer.port) == saved;
    try {
      final data = await _jsonCall(
        host: target.host,
        atPort: target.port,
        fingerprint: peer.id,
        path: '/v1/status',
        token: peer.sendToken,
      );
      if (data['id'] != peer.id || !stillCurrent()) return;
      final verifiedName = displayName(data['name'] as String);
      peer
        ..host = target.host
        ..port = target.port
        ..name = verifiedName
        ..seen = DateTime.now()
        ..associationRejected = false;
      peer.canSendMix = data['mixAudio'] == 'tmx1';
      peer.mixSourcePresent = data['mixSourcePresent'] == true;
      _changed();
      if (target != saved) {
        try {
          await _saveSecrets();
        } on Object {
          inform(
            'Indirizzo aggiornato per questa sessione; salvataggio non riuscito.',
          );
        }
      }
    } on _PeerUnauthorized {
      // A 401 is meaningful only after TLS has verified the peer certificate.
      if (!stillCurrent() || (target != saved && peer.online)) return;
      peer
        ..associationRejected = true
        ..seen = null
        ..mixSourcePresent = false;
      _changed();
    } on Object {
      if (!stillCurrent() || target != saved || !peer.mixSourcePresent) return;
      peer.mixSourcePresent = false;
      _changed();
      // No transfer retry; a probe only updates reachability.
    }
  }

  Invitation createInvitation(String host) {
    if (!listening) {
      throw StateError('Apri la connessione locale prima di associare');
    }
    _invitationToken = randomToken();
    _invitationExpires = DateTime.now().add(const Duration(minutes: 5));
    _invitationTimer?.cancel();
    _invitationTimer = Timer(const Duration(minutes: 5), cancelInvitation);
    return Invitation(
      host: host,
      port: port,
      fingerprint: id,
      token: _invitationToken!,
    );
  }

  void cancelInvitation() {
    _invitationToken = null;
    _invitationExpires = null;
    _invitationTimer?.cancel();
  }

  Future<void> pair(String link) async {
    final invitation = Invitation.parse(link);
    if (invitation.fingerprint == id) {
      throw ArgumentError('Questo invito appartiene al dispositivo corrente');
    }
    final receiveToken = randomToken();
    final result = await _jsonCall(
      host: invitation.host,
      atPort: invitation.port,
      fingerprint: invitation.fingerprint,
      path: '/v1/pair',
      body: {
        'invitation': invitation.token,
        'id': id,
        'name': name,
        'port': port,
        'token': receiveToken,
      },
    );
    if (result['id'] != invitation.fingerprint ||
        !validToken(result['token'] as String? ?? '')) {
      throw const FormatException('Risposta di associazione non valida');
    }
    final peer = Peer(
      id: result['id'] as String,
      name: displayName(result['name'] as String),
      host: invitation.host,
      port: invitation.port,
      sendToken: result['token'] as String,
      receiveToken: receiveToken,
    )..seen = DateTime.now();
    peers.removeWhere((p) => p.id == peer.id);
    peers.add(peer);
    await _saveSecrets();
    inform('Associato: ${peer.name}');
  }

  Future<void> revoke(Peer peer) async {
    if (audio.peer?.id == peer.id) await audio.stop();
    mixCheck.revoke(peer.id);
    peers.remove(peer);
    await _saveSecrets();
    inform('Associazione rimossa. ${peer.name} non può più inviare qui.');
  }

  Future<Map<String, dynamic>> _readJson(Stream<List<int>> stream) async {
    final bytes = <int>[];
    await for (final chunk in stream.timeout(const Duration(seconds: 15))) {
      if (bytes.length + chunk.length > 16384) {
        throw const FormatException('Messaggio troppo grande');
      }
      bytes.addAll(chunk);
    }
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)) as Map);
  }

  Future<void> _respond(
    HttpRequest request,
    int status,
    Map<String, dynamic> data,
  ) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..headers.set('connection', 'close')
      ..write(jsonEncode(data));
    await request.response.close();
  }

  Future<void> _handle(HttpRequest request) async {
    if (_requests >= 20) {
      await _respond(request, 503, {'error': 'Troppi collegamenti'});
      return;
    }
    _requests++;
    try {
      if (request.method == 'POST' &&
          request.uri.path.startsWith('$knockPath/')) {
        final body = await _readJson(request);
        if (request.uri.path == '$knockPath/request' &&
            peers.any((peer) => peer.id == body['id'])) {
          throw StateError('Dispositivo già associato');
        }
        final result = await knocks.handle(
          request.uri.path,
          body,
          request.connectionInfo!.remoteAddress.address,
        );
        await _respond(request, 200, result);
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/v1/pair') {
        await _acceptPair(request);
        return;
      }
      final peer = peers
          .where(
            (p) =>
                p.id == request.headers.value('x-tunnel-device') &&
                request.headers.value('authorization') ==
                    'Bearer ${p.receiveToken}',
          )
          .firstOrNull;
      if (peer == null) {
        await _respond(request, 401, {'error': 'Dispositivo non autorizzato'});
        return;
      }
      if (request.method == 'GET' && request.uri.path == '/v1/status') {
        var mixSourcePresent = false;
        if (audioPlatform.canSend) {
          try {
            mixSourcePresent = await audioPlatform.sourcePresent();
          } on Object {
            // An unavailable native probe must not break file reachability.
          }
        }
        await _respond(request, 200, {
          'id': id,
          'name': name,
          if (audioPlatform.canSend) 'mixAudio': 'tmx1',
          if (mixSourcePresent) 'mixSourcePresent': true,
        });
      } else if (request.method == 'POST' &&
          request.uri.path == '/v1/mix/start') {
        final offer = await audio.acceptStart(
          peer,
          request.connectionInfo!.remoteAddress.address,
          await _readJson(request),
        );
        await _respond(request, 200, offer);
      } else if (request.method == 'POST' &&
          request.uri.path == '/v1/mix/stop') {
        await audio.acceptStop(peer, await _readJson(request));
        await _respond(request, 200, {'stopped': true});
      } else if (request.method == 'GET' &&
          request.uri.path.startsWith('/v1/receipt/')) {
        final transfer = request.uri.path.split('/').last;
        if (!validToken(transfer)) {
          throw const FormatException('Invio non valido');
        }
        final key = sha256
            .convert(utf8.encode('${peer.id}:$transfer'))
            .toString();
        await _respond(request, 200, {
          'receipt': _receipts[key],
          if (_blocksMixFiles(peer.id)) 'audioBusy': true,
        });
      } else if (request.method == 'POST' &&
          request.uri.path.startsWith('/v1/file/')) {
        if (_blocksMixFiles(peer.id)) {
          await _respond(request, 423, {
            'error': 'Check audio in corso: riprova il file dopo l’ascolto',
          });
          return;
        }
        _activeReceivePeers.update(
          peer.id,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
        try {
          await _receive(request, peer);
        } finally {
          _activeReceivePeers.update(peer.id, (count) => count - 1);
          if (_activeReceivePeers[peer.id] == 0) {
            _activeReceivePeers.remove(peer.id);
          }
        }
      } else {
        await _respond(request, 404, {'error': 'Comando non valido'});
      }
    } on Object catch (error) {
      try {
        await _respond(request, error is MixFault ? 409 : 400, {
          if (error is MixFault) 'code': error.code,
          'error': request.uri.path.startsWith('/v1/mix/')
              ? (error is MixFault
                    ? error.message
                    : const MixFault('mix_unavailable').message)
              : 'Trasferimento rifiutato o interrotto',
        });
      } on Object {
        // The peer may already have closed the connection.
      }
      if (error is FileSystemException) {
        inform('Errore sul disco: controlla spazio libero e permessi.');
      }
    } finally {
      _requests--;
    }
  }

  Future<void> _acceptPair(HttpRequest request) async {
    final data = await _readJson(request);
    if (_invitationToken == null ||
        _invitationExpires == null ||
        DateTime.now().isAfter(_invitationExpires!) ||
        data['invitation'] != _invitationToken) {
      await _respond(request, 403, {
        'error': 'Invito scaduto o già utilizzato',
      });
      return;
    }
    final peerId = data['id'] as String? ?? '';
    final token = data['token'] as String? ?? '';
    final peerPort = data['port'];
    if (!validId(peerId) ||
        peerId == id ||
        !validToken(token) ||
        peerPort is! int ||
        peerPort < 1 ||
        peerPort > 65535) {
      throw const FormatException('Associazione non valida');
    }
    // Single use, consumed before any asynchronous storage operation.
    cancelInvitation();
    final remoteHost = request.connectionInfo!.remoteAddress.address;
    // Prove that the joining device actually owns the advertised identity.
    // No application data or credentials are sent on this reverse connection.
    final reverse = await SecureSocket.connect(
      remoteHost,
      peerPort,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (certificate) =>
          sha256.convert(certificate.der).toString() == peerId,
      timeout: const Duration(seconds: 5),
    );
    try {
      if (reverse.peerCertificate == null ||
          sha256.convert(reverse.peerCertificate!.der).toString() != peerId) {
        throw const FormatException(
          'Identità del nuovo dispositivo non verificata',
        );
      }
    } finally {
      reverse.destroy();
    }
    final peer = Peer(
      id: peerId,
      name: displayName(data['name'] as String),
      host: remoteHost,
      port: peerPort,
      sendToken: token,
      receiveToken: randomToken(),
    );
    peers.removeWhere((p) => p.id == peer.id);
    peers.add(peer);
    await _saveSecrets();
    await _respond(request, 200, {
      'id': id,
      'name': name,
      'token': peer.receiveToken,
    });
    unawaited(probe(peer));
    inform('Nuovo Bagno associato: ${peer.name}');
  }

  Future<void> _receive(HttpRequest request, Peer peer) async {
    final transfer = request.uri.path.split('/').last;
    final digest = request.headers.value('x-tunnel-sha256') ?? '';
    final encodedName = request.headers.value('x-tunnel-name') ?? '';
    final size = request.contentLength;
    if (!validToken(transfer) ||
        !validId(digest) ||
        encodedName.length > 2048 ||
        size < 0 ||
        size > maxFileBytes) {
      throw const FormatException('Metadati del file non validi');
    }
    final filename = displayName(utf8.decode(base64Url.decode(encodedName)));
    final key = sha256.convert(utf8.encode('${peer.id}:$transfer')).toString();
    final receipt = '$digest:$size:$filename';
    if (_receipts.containsKey(key)) {
      await _respond(request, _receipts[key] == receipt ? 200 : 409, {
        'received': _receipts[key] == receipt,
        'error': 'Identificativo già usato',
      });
      return;
    }
    if (_receiving.length >= 2 ||
        _receiving.contains(key) ||
        usedBytes + _reservedBytes + size > quotaBytes) {
      await _respond(request, 409, {
        'error': 'Vaschetta piena o occupata: libera spazio e premi Riprova',
      });
      return;
    }
    _receiving.add(key);
    _inboundRequests[key] = request;
    _reservedBytes += size;
    incomingProgress[filename] = 0;
    _changed();
    final partial = File('${_inboxDir.path}/$key.part');
    IOSink? sink;
    StagedFile? completed;
    try {
      sink = partial.openWrite();
      var count = 0;
      await for (final chunk in request.timeout(const Duration(seconds: 45))) {
        if (!peers.contains(peer) || _cancelledReceives.contains(key)) {
          throw StateError('Ricezione annullata o associazione revocata');
        }
        count += chunk.length;
        if (count > size) throw const FormatException('Dimensione non valida');
        sink.add(chunk);
        // Bounded buffering, even for files much larger than RAM.
        await sink.flush();
        incomingProgress[filename] = size == 0 ? 1 : count / size;
        _changed(progressOnly: true);
      }
      await sink.close();
      sink = null;
      if (count != size ||
          (await sha256.bind(partial.openRead()).first).toString() != digest) {
        throw const FormatException(
          'File incompleto o integrità non verificata',
        );
      }
      if (!peers.contains(peer) || _cancelledReceives.contains(key)) {
        throw StateError('Ricezione annullata o associazione revocata');
      }
      await partial.rename('${_inboxDir.path}/$key.bin');
      completed = StagedFile(
        id: key,
        name: filename,
        size: size,
        sender: peer.name,
        receivedAt: DateTime.now(),
        digest: digest,
      );
      inbox.insert(0, completed);
      _receipts[key] = receipt;
      try {
        await _persist();
      } on Object {
        inbox.remove(completed);
        _receipts.remove(key);
        await inboxFile(completed).delete();
        rethrow;
      }
      await _respond(request, 200, {'received': true});
      inform('Ricevuto da ${peer.name}: $filename');
    } finally {
      try {
        try {
          await sink?.close();
        } on Object {
          // flush/close errors have already failed the transfer.
        }
        if (await partial.exists()) await partial.delete();
      } finally {
        _reservedBytes -= size;
        _receiving.remove(key);
        _inboundRequests.remove(key);
        _cancelledReceives.remove(key);
        incomingProgress.remove(filename);
        _changed();
      }
    }
  }

  Future<SendJob> enqueue(
    File source,
    String filename,
    Iterable<String> targets,
  ) async {
    if (targets.isEmpty) throw ArgumentError('Scegli almeno un destinatario');
    final transfer = randomToken();
    final destination = File('${_outboxDir.path}/$transfer.bin');
    try {
      final size = await source.length();
      if (size > maxFileBytes) throw ArgumentError('Massimo 10 GB per file');
      await source.copy(destination.path);
      final digest = (await sha256.bind(destination.openRead()).first)
          .toString();
      final job = SendJob(
        id: transfer,
        name: displayName(filename),
        size: await destination.length(),
        digest: digest,
        targets: {for (final target in targets) target: false},
      );
      jobs.add(job);
      await _persist();
      _changed();
      return job;
    } on Object {
      if (await destination.exists()) await destination.delete();
      rethrow;
    }
  }

  Future<void> sendPending({Set<String>? only}) {
    if (_sending) return Future.value();
    final operation = _sendPending(only: only);
    _sendOperation = operation;
    return operation;
  }

  Future<void> _sendPending({Set<String>? only}) async {
    _sending = true;
    _changed();
    try {
      for (final job in List<SendJob>.of(jobs)) {
        if (only != null && !only.contains(job.id)) continue;
        if (_cancelled.contains(job.id)) continue;
        for (final target in job.targets.keys.toList()) {
          if (job.targets[target]! || _cancelled.contains(job.id)) continue;
          final peer = peers.where((p) => p.id == target).firstOrNull;
          if (peer == null) {
            job.error = 'Destinatario non più associato';
            job.status = 'In attesa';
            _changed();
            continue;
          }
          if (_blocksMixFiles(peer.id)) {
            job
              ..status = 'In attesa: check audio in corso'
              ..error = 'Riprova dopo l’ascolto su ${peer.name}';
            await _persist();
            _changed();
            continue;
          }
          job
            ..status = 'Invio a ${peer.name}'
            ..error = null
            ..progress = 0;
          _changed();
          try {
            _activeSendPeers.add(peer.id);
            await _send(job, peer);
            job.targets[target] = true;
            job.status = job.complete ? 'Consegnato' : 'Consegna parziale';
          } on MixCheckDeferred {
            job
              ..status = 'In attesa: check audio in corso'
              ..error = 'Riprova dopo l’ascolto su ${peer.name}';
          } on Object catch (error) {
            job.error = _cancelled.contains(job.id)
                ? 'Invio annullato'
                : 'Invio non riuscito a ${peer.name}: $error';
            job.status = 'In attesa: premi Riprova';
            peer.seen = null;
            inform(job.error!);
          } finally {
            _activeSendPeers.remove(peer.id);
          }
          await _persist();
          _changed();
        }
        if (job.complete) {
          final file = outboxFile(job);
          if (await file.exists()) await file.delete();
        }
      }
    } finally {
      _sending = false;
      _changed();
    }
  }

  Future<void> _send(SendJob job, Peer peer) async {
    final previous = await _jsonCall(
      host: peer.host,
      atPort: peer.port,
      fingerprint: peer.id,
      path: '/v1/receipt/${job.id}',
      token: peer.sendToken,
    );
    if (previous['receipt'] != null) {
      if (previous['receipt'] != '${job.digest}:${job.size}:${job.name}') {
        throw StateError('Identificativo invio già usato con un altro file');
      }
      job.progress = 1;
      peer.seen = DateTime.now();
      return;
    }
    if (previous['audioBusy'] == true) throw MixCheckDeferred();
    final file = outboxFile(job);
    if (!await file.exists()) {
      throw const FileSystemException(
        'Sorgente non disponibile: aggiungi di nuovo il file',
      );
    }
    final client = _client(peer.id);
    try {
      final request = await client
          .postUrl(
            Uri(
              scheme: 'https',
              host: peer.host,
              port: peer.port,
              path: '/v1/file/${job.id}',
            ),
          )
          .timeout(const Duration(seconds: 8));
      request
        ..followRedirects = false
        ..contentLength = job.size
        ..headers.set('authorization', 'Bearer ${peer.sendToken}')
        ..headers.set('x-tunnel-device', id)
        ..headers.set('x-tunnel-sha256', job.digest)
        ..headers.set('x-tunnel-name', base64Url.encode(utf8.encode(job.name)));
      var count = 0;
      await request
          .addStream(
            file.openRead().map((chunk) {
              if (_cancelled.contains(job.id) || !_serverIsAvailable) {
                throw StateError('Invio annullato');
              }
              count += chunk.length;
              job.progress = job.size == 0 ? 1 : count / job.size;
              _changed(progressOnly: true);
              return chunk;
            }),
          )
          .timeout(const Duration(minutes: 30));
      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      final data = await _readJson(response);
      if (response.statusCode != 200 || data['received'] != true) {
        throw HttpException(
          data['error'] as String? ?? 'Ricezione non confermata',
        );
      }
      peer.seen = DateTime.now();
    } finally {
      _closeClient(client);
    }
  }

  bool get _serverIsAvailable => _server != null && !_closed;

  Future<void> removeJob(SendJob job) async {
    if (_sending) {
      // UI enables removal only when no send operation is running.
      throw StateError('Attendi la fine del tentativo prima di rimuovere');
    }
    _cancelled.add(job.id);
    jobs.remove(job);
    await _persist();
    final file = outboxFile(job);
    if (await file.exists()) await file.delete();
    _changed();
  }

  void cancelSending() {
    for (final job in jobs.where((j) => !j.complete)) {
      _cancelled.add(job.id);
    }
    for (final client in List<HttpClient>.of(_clients)) {
      _closeClient(client);
    }
    inform('Annullamento richiesto. Nessun nuovo tentativo automatico.');
  }

  void cancelReceiving() {
    for (final entry in _inboundRequests.entries.toList()) {
      _cancelledReceives.add(entry.key);
      unawaited(
        entry.value.response
            .detachSocket()
            .then((socket) {
              socket.destroy();
            })
            .catchError((Object _) {}),
      );
    }
    inform('Interruzione delle ricezioni richiesta.');
  }

  Future<void> retryPending() async {
    if (_sending) return;
    _cancelled.clear();
    await sendPending();
  }

  Future<void> deleteReceived(StagedFile item) async {
    // Receipt ledger deliberately survives deletion: manual retries do not
    // bring back something the recipient has already cleaned.
    inbox.remove(item);
    await _persist();
    final file = inboxFile(item);
    if (await file.exists()) await file.delete();
    final opened = Directory('${root.path}/opened/${item.id}');
    if (await opened.exists()) await opened.delete(recursive: true);
    final dragged = Directory('${root.path}/dragExports/${item.id}');
    if (await dragged.exists()) await dragged.delete(recursive: true);
    _changed();
  }

  Future<void> clearInbox() async {
    // Snapshot: files completing during cleanup are not accidentally erased.
    for (final item in List<StagedFile>.of(inbox)) {
      await deleteReceived(item);
    }
  }

  Future<void> stopNetwork({bool preserveMix = false}) {
    final operation = _networkWrites.then(
      (_) => _stopNetwork(preserveMix: preserveMix),
    );
    _networkWrites = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _stopNetwork({bool preserveMix = false}) async {
    if (!preserveMix) {
      await audio.stop();
      mixCheck.stop();
    }
    knocks.stop();
    _nearby.clear();
    _timer?.cancel();
    _timer = null;
    cancelInvitation();
    _udp?.close();
    _udp = null;
    final server = _server;
    _server = null;
    for (final client in List<HttpClient>.of(_clients)) {
      _closeClient(client);
    }
    await server?.close(force: true);
    for (final peer in peers) {
      peer.seen = null;
    }
    _changed();
  }

  Future<void> shutdown() async {
    if (_closed) return;
    if (_sending) cancelSending();
    await stopNetwork();
    await _sendOperation;
    await Future.wait(_handlers.toList());
    await _writes;
    await _secretWrites;
    await _instanceLock?.close();
    _instanceLock = null;
    _closed = true;
    audio.dispose();
    mixCheck.dispose();
    knocks.dispose();
    super.dispose();
  }
}
