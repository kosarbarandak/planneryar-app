// File 66 of the access client. Pure Dart: no network, no storage, no crypto
// library import. It knows what a signed access document MEANS, and it refuses
// to turn an unsigned/untrusted/inconsistent token into permission.
//
// Authenticity (the Ed25519 check) is injected as PlannerAccessSignatureVerifier
// so this file can be read and tested on its own. The real verifier is the next
// file and uses the cryptography package.
//
// Deliberate choices:
//  * Trusted public keys are SHIPPED with the app. A network answer can add
//    information but never a new root of trust.
//  * verify() checks authenticity only, not time. An expired signed document
//    is still a valid document: it must be stored and reported as expired,
//    not confused with a network failure.
//  * A network answer can never extend a running trial, downgrade a permanent
//    entitlement, or go back to an older revision.
//  * Time is checked against max(device clock, local high-water mark). This
//    limits clock rollback; a signature proves authenticity, NOT that the
//    device clock is correct.

import 'dart:convert';

const String plannerAccessProduct = 'planneryar';
const int plannerAccessDocVersion = 1;
const int plannerTrialSeconds = 240 * 60 * 60;

// kid -> base64url raw Ed25519 public key. These are compiled into the app.
// The kid is the first 22 chars of base64url(SHA-256(raw public key)), so a
// key rotation adds a line here; old lines stay so old documents still verify.
const Map<String, String> plannerTrustedPublicKeys = <String, String>{
  'A0bnWaYi16z4u-oT89WAgS':
      'm7GGfMXC6os1ffuSLetc-qDTQjFbxxhCQ84XGYmmH28',
};

const int _maxSafeInteger = 9007199254740991;
const int _maxTokenChars = 8192;
const int _maxBodyBytes = 4096;
const int _clockSkewSeconds = 60;

enum PlannerAccessKind { trial, permanent }

enum PlannerAccessProblem {
  malformed,
  unknownKid,
  badSignature,
  wrongProduct,
  wrongVersion,
  invalidPayload,
  wrongAccount,
  noDocument,
  notYetValid,
  expired,
  stale,
  wouldExtendTrial,
  wouldDowngrade,
}

class PlannerAccessFailure implements Exception {
  final PlannerAccessProblem problem;

  const PlannerAccessFailure(this.problem);

  String get code => 'access_${problem.name}';

  @override
  String toString() => 'PlannerAccessFailure(${problem.name})';
}

// Implemented by the real Ed25519 verifier. Message is the exact ASCII bytes
// of the first token part; the signature is over those bytes, not over a
// re-serialised JSON object.
abstract interface class PlannerAccessSignatureVerifier {
  Future<bool> verify({
    required List<int> message,
    required List<int> signature,
    required List<int> publicKey,
  });
}

class PlannerAccessDocument {
  /// The exact token as received. Stored verbatim and re-verified on load.
  final String token;
  final String signedBody;
  final int version;
  final String audience;
  final String subject;
  final PlannerAccessKind kind;
  final int revision;
  final int issuedAt;
  final int notBefore;
  final String kid;

  /// null for a permanent entitlement; epoch seconds for a trial.
  final int? expiresAt;

  const PlannerAccessDocument._({
    required this.token,
    required this.signedBody,
    required this.version,
    required this.audience,
    required this.subject,
    required this.kind,
    required this.revision,
    required this.issuedAt,
    required this.notBefore,
    required this.kid,
    required this.expiresAt,
  });

  bool get isPermanent => kind == PlannerAccessKind.permanent;

  @override
  String toString() => 'PlannerAccessDocument(redacted)';

  /// Parse and authenticate one token. Throws PlannerAccessFailure on any
  /// problem. Never returns a document whose signature was not checked.
  static Future<PlannerAccessDocument> verify(
    String token, {
    required PlannerAccessSignatureVerifier verifier,
  }) async {
    if (token.isEmpty ||
        token.length > _maxTokenChars ||
        token.codeUnits.any((unit) => unit < 33 || unit > 126)) {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    final dot = token.indexOf('.');
    if (dot <= 0 ||
        dot == token.length - 1 ||
        dot != token.lastIndexOf('.')) {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    final body = token.substring(0, dot);
    final signatureText = token.substring(dot + 1);

    final bodyBytes = _decodeB64u(
      body,
      maxBytes: _maxBodyBytes,
    );
    final signatureBytes = _decodeB64u(
      signatureText,
      maxBytes: 64,
    );

    if (signatureBytes.length != 64) {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(
        utf8.decode(bodyBytes, allowMalformed: false),
      );
    } on FormatException {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    if (decoded is! Map || decoded.keys.any((key) => key is! String)) {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    final payload = Map<String, Object?>.from(decoded);

    // Exact shape: an unknown field is a different, unrecognised document.
    const fields = <String>{
      'v', 'aud', 'sub', 'kind', 'rev', 'iat', 'nbf', 'kid', 'exp',
    };
    if (payload.length != fields.length ||
        payload.keys.any((key) => !fields.contains(key))) {
      throw const PlannerAccessFailure(PlannerAccessProblem.invalidPayload);
    }

    if (payload['v'] is! int || payload['v'] != plannerAccessDocVersion) {
      throw const PlannerAccessFailure(PlannerAccessProblem.wrongVersion);
    }
    if (payload['aud'] is! String ||
        payload['aud'] != plannerAccessProduct) {
      throw const PlannerAccessFailure(PlannerAccessProblem.wrongProduct);
    }

    final subject = payload['sub'];
    if (subject is! String ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$')
            .hasMatch(subject)) {
      throw const PlannerAccessFailure(PlannerAccessProblem.invalidPayload);
    }

    final kindText = payload['kind'];
    final PlannerAccessKind kind;
    if (kindText == 'trial') {
      kind = PlannerAccessKind.trial;
    } else if (kindText == 'permanent') {
      kind = PlannerAccessKind.permanent;
    } else {
      throw const PlannerAccessFailure(PlannerAccessProblem.invalidPayload);
    }

    final revision = _integer(payload['rev'], minimum: 1);
    final issuedAt = _integer(payload['iat'], minimum: 0);
    final notBefore = _integer(payload['nbf'], minimum: 0);

    final kid = payload['kid'];
    if (kid is! String || !plannerTrustedPublicKeys.containsKey(kid)) {
      throw const PlannerAccessFailure(PlannerAccessProblem.unknownKid);
    }

    final int? expiresAt;
    if (kind == PlannerAccessKind.permanent) {
      if (payload['exp'] != null) {
        throw const PlannerAccessFailure(PlannerAccessProblem.invalidPayload);
      }
      expiresAt = null;
    } else {
      // An already-expired trial still has a valid, signed exp in the past.
      // Do not reject it here; evaluate() reports it as expired.
      expiresAt = _integer(payload['exp'], minimum: 0);
    }

    final publicKeyText = plannerTrustedPublicKeys[kid]!;
    final publicKeyBytes = _decodeB64u(publicKeyText, maxBytes: 32);
    if (publicKeyBytes.length != 32) {
      throw const PlannerAccessFailure(PlannerAccessProblem.unknownKid);
    }

    final bool authentic;
    try {
      authentic = await verifier.verify(
        // The signature was made over the ASCII body, not over the decoded
        // bytes and not over a re-encoded JSON map.
        message: ascii.encode(body),
        signature: signatureBytes,
        publicKey: publicKeyBytes,
      );
    } catch (_) {
      throw const PlannerAccessFailure(PlannerAccessProblem.badSignature);
    }
    if (!authentic) {
      throw const PlannerAccessFailure(PlannerAccessProblem.badSignature);
    }

    return PlannerAccessDocument._(
      token: token,
      signedBody: body,
      version: plannerAccessDocVersion,
      audience: plannerAccessProduct,
      subject: subject,
      kind: kind,
      revision: revision,
      issuedAt: issuedAt,
      notBefore: notBefore,
      kid: kid,
      expiresAt: expiresAt,
    );
  }

  static int _integer(Object? value, {required int minimum}) {
    if (value is! int || value < minimum || value > _maxSafeInteger) {
      throw const PlannerAccessFailure(PlannerAccessProblem.invalidPayload);
    }
    return value;
  }

  static List<int> _decodeB64u(
    String text, {
    required int maxBytes,
  }) {
    if (text.isEmpty ||
        text.length > _maxTokenChars ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(text)) {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    final padded = text + '=' * ((4 - text.length % 4) % 4);
    late final List<int> bytes;
    try {
      bytes = base64Url.decode(padded);
    } on FormatException {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    // Canonical encoding only: no alternate base64 spelling of the same bytes.
    final reencoded = base64Url.encode(bytes).replaceAll('=', '');
    if (reencoded != text || bytes.length > maxBytes) {
      throw const PlannerAccessFailure(PlannerAccessProblem.malformed);
    }

    return List<int>.unmodifiable(bytes);
  }

  /// Pick the document to keep. The result is never less restrictive than the
  /// document already stored, so no network response can extend a trial or
  /// take away a permanent entitlement.
  ///
  /// A rejected incoming document is not an error that blocks the app: the
  /// previously stored document simply stays in force. [problem] explains why
  /// for logging/UI. It is null when the incoming document was accepted.
  static PlannerAccessReplacement chooseReplacement({
    required PlannerAccessDocument? current,
    required PlannerAccessDocument incoming,
  }) {
    if (current == null) {
      return PlannerAccessReplacement(incoming, null);
    }

    if (current.subject != incoming.subject) {
      return PlannerAccessReplacement(
        current,
        PlannerAccessProblem.wrongAccount,
      );
    }

    if (current.isPermanent && !incoming.isPermanent) {
      return PlannerAccessReplacement(
        current,
        PlannerAccessProblem.wouldDowngrade,
      );
    }

    if (incoming.revision < current.revision) {
      return PlannerAccessReplacement(
        current,
        PlannerAccessProblem.stale,
      );
    }

    if (current.isPermanent) {
      return PlannerAccessReplacement(
        incoming.revision > current.revision ? incoming : current,
        null,
      );
    }

    if (!incoming.isPermanent) {
      // Same trial, same end: a refresh may carry a newer revision, but the
      // 240-hour end can never move.
      if (incoming.expiresAt != current.expiresAt) {
        return PlannerAccessReplacement(
          current,
          PlannerAccessProblem.wouldExtendTrial,
        );
      }
      return PlannerAccessReplacement(
        incoming.revision > current.revision ? incoming : current,
        null,
      );
    }

    // trial -> permanent is the one legitimate change, and the server raises
    // the revision when an admin does it.
    if (incoming.revision <= current.revision) {
      return PlannerAccessReplacement(
        current,
        PlannerAccessProblem.wouldDowngrade,
      );
    }
    return PlannerAccessReplacement(incoming, null);
  }
}

class PlannerAccessReplacement {
  final PlannerAccessDocument document;
  final PlannerAccessProblem? problem;

  const PlannerAccessReplacement(this.document, this.problem);

  bool get accepted => problem == null;
}

class PlannerAccessDecision {
  final bool allowed;
  final PlannerAccessProblem? problem;
  final PlannerAccessDocument? document;
  final int effectiveNowSeconds;

  const PlannerAccessDecision._({
    required this.allowed,
    required this.problem,
    required this.document,
    required this.effectiveNowSeconds,
  });

  PlannerAccessKind? get kind => document?.kind;
  int? get expiresAt => document?.expiresAt;
  int get revision => document?.revision ?? 0;
  bool get isPermanent => document?.isPermanent ?? false;

  int? get remainingSeconds {
    final end = expiresAt;
    return end == null ? null : end - effectiveNowSeconds;
  }

  /// The clock value the client should persist as its high-water mark.
  int get highWaterSeconds => effectiveNowSeconds;
}

/// The only place that answers "may this account use the planner right now".
/// No network, no token expiry, no account password status is consulted here.
PlannerAccessDecision plannerAccessDecision({
  required PlannerAccessDocument? document,
  required String accountId,
  required int deviceNowSeconds,
  required int highWaterSeconds,
}) {
  final now = deviceNowSeconds > highWaterSeconds
      ? deviceNowSeconds
      : highWaterSeconds;

  PlannerAccessDecision denied(PlannerAccessProblem problem) =>
      PlannerAccessDecision._(
        allowed: false,
        problem: problem,
        document: document,
        effectiveNowSeconds: now,
      );

  if (document == null) {
    return denied(PlannerAccessProblem.noDocument);
  }
  if (document.subject != accountId) {
    return denied(PlannerAccessProblem.wrongAccount);
  }

  // Permanent access is not locked by offline use, an expired login token, or
  // a missing server.
  if (document.isPermanent) {
    return PlannerAccessDecision._(
      allowed: true,
      problem: null,
      document: document,
      effectiveNowSeconds: now,
    );
  }

  if (now < document.notBefore - _clockSkewSeconds) {
    return denied(PlannerAccessProblem.notYetValid);
  }

  final end = document.expiresAt;
  if (end == null || now >= end) {
    return denied(PlannerAccessProblem.expired);
  }

  return PlannerAccessDecision._(
    allowed: true,
    problem: null,
    document: document,
    effectiveNowSeconds: now,
  );
}
