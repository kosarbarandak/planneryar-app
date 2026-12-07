// File 67 of the access client. The ONLY place that actually checks a
// signature. No crypto is implemented here: Ed25519 comes from the
// cryptography package, which is a real, reviewed implementation.
//
// DartEd25519 (the pure-Dart implementation from that package) is chosen
// explicitly instead of the platform default. Reason: Flutter web builds do
// not all expose Ed25519 through WebCrypto, and the answer must be identical
// on web, Windows and Android. DartEd25519 depends on no dart:io and no
// browser API.
//
// Nothing here talks to the network, stores anything, or decides whether an
// entitlement is active. It answers exactly one question: was this body
// signed by the holder of the shipped public key?

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

import 'planner_access_document.dart';

class PlannerEd25519Verifier implements PlannerAccessSignatureVerifier {
  final Ed25519 _algorithm;

  PlannerEd25519Verifier({Ed25519? algorithm})
      : _algorithm = algorithm ?? DartEd25519();

  @override
  Future<bool> verify({
    required List<int> message,
    required List<int> signature,
    required List<int> publicKey,
  }) async {
    // Ed25519 has fixed sizes. Reject anything else before calling the library.
    if (message.isEmpty || publicKey.length != 32 || signature.length != 64) {
      return false;
    }

    try {
      return await _algorithm.verify(
        message,
        signature: Signature(
          List<int>.unmodifiable(signature),
          publicKey: SimplePublicKey(
            List<int>.unmodifiable(publicKey),
            type: KeyPairType.ed25519,
          ),
        ),
      );
    } catch (_) {
      // A malformed key/signature must be a clean "not authentic", never an
      // exception that could be mistaken for a network failure.
      return false;
    }
  }
}
