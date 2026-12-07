import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

final class _PlannerDataBlob extends Struct {
  @Uint32()
  external int length;

  external Pointer<Uint8> data;
}

enum PlannerWindowsVaultFailureKind {
  unavailable,
  invalidated,
}

class PlannerWindowsVaultFailure implements Exception {
  final PlannerWindowsVaultFailureKind kind;

  const PlannerWindowsVaultFailure(this.kind);

  @override
  String toString() {
    return 'PlannerWindowsVaultFailure(${kind.name})';
  }
}

class _VaultBindings {
  final DynamicLibrary kernel;
  final DynamicLibrary crypto;

  _VaultBindings(this.kernel, this.crypto);

  late final allocate = kernel.lookupFunction<
      Pointer<Void> Function(Uint32, UintPtr),
      Pointer<Void> Function(int, int)>('LocalAlloc');

  late final free = kernel.lookupFunction<
      Pointer<Void> Function(Pointer<Void>),
      Pointer<Void> Function(Pointer<Void>)>('LocalFree');

  late final protect = crypto.lookupFunction<
      Int32 Function(
        Pointer<_PlannerDataBlob>,
        Pointer<Uint16>,
        Pointer<_PlannerDataBlob>,
        Pointer<Void>,
        Pointer<Void>,
        Uint32,
        Pointer<_PlannerDataBlob>,
      ),
      int Function(
        Pointer<_PlannerDataBlob>,
        Pointer<Uint16>,
        Pointer<_PlannerDataBlob>,
        Pointer<Void>,
        Pointer<Void>,
        int,
        Pointer<_PlannerDataBlob>,
      )>('CryptProtectData');

  late final unprotect = crypto.lookupFunction<
      Int32 Function(
        Pointer<_PlannerDataBlob>,
        Pointer<Pointer<Uint16>>,
        Pointer<_PlannerDataBlob>,
        Pointer<Void>,
        Pointer<Void>,
        Uint32,
        Pointer<_PlannerDataBlob>,
      ),
      int Function(
        Pointer<_PlannerDataBlob>,
        Pointer<Pointer<Uint16>>,
        Pointer<_PlannerDataBlob>,
        Pointer<Void>,
        Pointer<Void>,
        int,
        Pointer<_PlannerDataBlob>,
      )>('CryptUnprotectData');
}

// Native Windows DPAPI wrapper.
// Only credentials belong here.
//
// Default user scope is retained.
// CRYPTPROTECT_LOCAL_MACHINE is not used.
//
// Native temporary buffers are wiped.
// Dart-managed copies are not guaranteed to be immediately erased.
class PlannerWindowsVault {
  static _VaultBindings? _shared;

  static const int maxPlaintextBytes = 32768;
  static const int maxProtectedBytes = 128 * 1024;

  final _VaultBindings _api;

  PlannerWindowsVault._(this._api);

  factory PlannerWindowsVault() {
    if (!Platform.isWindows ||
        sizeOf<Pointer<Void>>() != 8) {
      throw UnsupportedError(
        'The credential vault requires 64-bit Windows.',
      );
    }

    final root = Platform.environment['SystemRoot'] ??
        Platform.environment['WINDIR'];

    if (root == null ||
        root.isEmpty ||
        root.contains('\u0000') ||
        !Directory(root).isAbsolute) {
      throw const PlannerWindowsVaultFailure(
        PlannerWindowsVaultFailureKind.unavailable,
      );
    }

    final _VaultBindings api;

    try {
      api = _shared ??= _VaultBindings(
        DynamicLibrary.open(
          '$root\\System32\\kernel32.dll',
        ),
        DynamicLibrary.open(
          '$root\\System32\\crypt32.dll',
        ),
      );
    } catch (_) {
      throw const PlannerWindowsVaultFailure(
        PlannerWindowsVaultFailureKind.unavailable,
      );
    }

    return PlannerWindowsVault._(api);
  }

  void _checkKey(String key) {
    final pattern = RegExp(
      r'^planner\.v1/credential/[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$',
    );

    if (pattern.stringMatch(key) != key) {
      throw const FormatException(
        'Invalid credential binding.',
      );
    }
  }

  Pointer<Uint8> _allocate(int length) {
    // LMEM_FIXED | LMEM_ZEROINIT.
    // Always allocate at least one byte.
    final pointer = _api
        .allocate(
          0x0040,
          length == 0 ? 1 : length,
        )
        .cast<Uint8>();

    if (pointer.address == 0) {
      throw const PlannerWindowsVaultFailure(
        PlannerWindowsVaultFailureKind.unavailable,
      );
    }

    return pointer;
  }

  Pointer<_PlannerDataBlob> _emptyBlob() {
    return _allocate(
      sizeOf<_PlannerDataBlob>(),
    ).cast<_PlannerDataBlob>();
  }

  Pointer<_PlannerDataBlob> _inputBlob(
    List<int> bytes,
  ) {
    final blob = _emptyBlob();

    try {
      final pointer = _allocate(bytes.length);

      blob.ref.data = pointer;
      blob.ref.length = bytes.length;

      pointer
          .asTypedList(bytes.length)
          .setAll(0, bytes);

      return blob;
    } catch (_) {
      _releaseBlob(blob);
      rethrow;
    }
  }

  void _releaseBlob(
    Pointer<_PlannerDataBlob> blob,
  ) {
    if (blob.address == 0) return;

    final data = blob.ref.data;
    final length = blob.ref.length;

    if (data.address != 0) {
      final wipe = length > maxProtectedBytes
          ? maxProtectedBytes
          : length;

      if (wipe > 0) {
        data
            .asTypedList(wipe)
            .fillRange(0, wipe, 0);
      }

      _api.free(data.cast<Void>());
    }

    blob
        .cast<Uint8>()
        .asTypedList(sizeOf<_PlannerDataBlob>())
        .fillRange(
          0,
          sizeOf<_PlannerDataBlob>(),
          0,
        );

    _api.free(blob.cast<Void>());
  }

  Uint8List protect({
    required String key,
    required List<int> plaintext,
  }) {
    return _transform(
      key,
      plaintext,
      decrypt: false,
    );
  }

  Uint8List unprotect({
    required String key,
    required List<int> protectedBytes,
  }) {
    return _transform(
      key,
      protectedBytes,
      decrypt: true,
    );
  }

  Uint8List _transform(
    String key,
    List<int> bytes, {
    required bool decrypt,
  }) {
    _checkKey(key);

    final maximum = decrypt
        ? maxProtectedBytes
        : maxPlaintextBytes;

    if (bytes.length > maximum ||
        bytes.any(
          (value) => value < 0 || value > 255,
        )) {
      throw const FormatException(
        'Invalid credential byte buffer.',
      );
    }

    if (decrypt && bytes.isEmpty) {
      throw const PlannerWindowsVaultFailure(
        PlannerWindowsVaultFailureKind.invalidated,
      );
    }

    Pointer<_PlannerDataBlob> input = nullptr;
    Pointer<_PlannerDataBlob> entropy = nullptr;
    Pointer<_PlannerDataBlob> output = nullptr;

    try {
      input = _inputBlob(bytes);

      entropy = _inputBlob(
        utf8.encode(
          'com.planneryar.planner_flutter.vault.v1\u0000$key',
        ),
      );

      output = _emptyBlob();

      // CRYPTPROTECT_UI_FORBIDDEN only.
      // No machine-wide scope flag.
      final result = decrypt
          ? _api.unprotect(
              input,
              nullptr,
              entropy,
              nullptr,
              nullptr,
              1,
              output,
            )
          : _api.protect(
              input,
              nullptr,
              entropy,
              nullptr,
              nullptr,
              1,
              output,
            );

      if (result == 0) {
        throw PlannerWindowsVaultFailure(
          decrypt
              ? PlannerWindowsVaultFailureKind.invalidated
              : PlannerWindowsVaultFailureKind.unavailable,
        );
      }

      final length = output.ref.length;
      final pointer = output.ref.data;

      final outputMaximum = decrypt
          ? maxPlaintextBytes
          : maxProtectedBytes;

      if (length > outputMaximum ||
          (length > 0 && pointer.address == 0) ||
          (!decrypt && length == 0)) {
        throw PlannerWindowsVaultFailure(
          decrypt
              ? PlannerWindowsVaultFailureKind.invalidated
              : PlannerWindowsVaultFailureKind.unavailable,
        );
      }

      return length == 0
          ? Uint8List(0)
          : Uint8List.fromList(
              pointer.asTypedList(length),
            );
    } on PlannerWindowsVaultFailure {
      rethrow;
    } catch (_) {
      // Never expose native messages or credential contents.
      throw const PlannerWindowsVaultFailure(
        PlannerWindowsVaultFailureKind.unavailable,
      );
    } finally {
      _releaseBlob(output);
      _releaseBlob(entropy);
      _releaseBlob(input);
    }
  }

  bool probe() {
    Uint8List? restored;

    try {
      const sample = <int>[
        80,
        76,
        65,
        78,
        78,
        69,
        82,
        1,
      ];

      const key = 'planner.v1/credential/vault-probe';

      final encrypted = protect(
        key: key,
        plaintext: sample,
      );

      restored = unprotect(
        key: key,
        protectedBytes: encrypted,
      );

      if (restored.length != sample.length) {
        return false;
      }

      for (var i = 0; i < sample.length; i++) {
        if (restored[i] != sample[i]) {
          return false;
        }
      }

      return true;
    } catch (_) {
      return false;
    } finally {
      if (restored != null) {
        restored.fillRange(
          0,
          restored.length,
          0,
        );
      }
    }
  }
}