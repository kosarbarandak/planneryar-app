import 'planner_bank_sms_parser.dart';
import 'planner_documents.dart';
import 'planner_sms_bridge.dart';
import 'planner_sms_importer.dart';
import 'planner_storage.dart';

class PlannerSmsDrain {
  final int imported;
  final int alreadyPresent;
  final int unsupported;
  final bool morePending;

  const PlannerSmsDrain({
    required this.imported,
    required this.alreadyPresent,
    required this.unsupported,
    required this.morePending,
  });

  bool get needsFormatReview => unsupported > 0;
}

// Account-bound capture/import controller. No automatic permission prompt.
//
// Startup/resume may call enable then drain if the stored setting is on
// and permission is already granted. This controller starts no timer.
//
// Unsupported messages remain encrypted in the queue. They are NOT
// zero-value transactions and are never silently discarded.
class PlannerSmsController {
  final PlannerSmsBridge bridge;
  final String accountId;
  final List<String> _senders;

  late final PlannerSmsImporter _importer;

  Future<void> _tail = Future<void>.value();
  Future<void>? _closeFuture;
  bool _closing = false;
  bool _enabled = false;

  PlannerSmsController({
    required PlannerDocuments documents,
    required this.bridge,
    required List<String> allowedSenders,
  }) : accountId = documents.repository.accountId,
       _senders = List<String>.unmodifiable(
         allowedSenders,
       ) {
    _importer = PlannerSmsImporter(
      documents: documents,
      parser: PlannerBankSmsParser(
        allowedSenders: _senders,
      ),
    );
  }

  bool get enabled => _enabled;

  bool get supported => bridge.supported;

  Future<T> _serial<T>(
    Future<T> Function() operation,
  ) {
    if (_closing) {
      return Future<T>.error(
        const PlannerStorageFailure(
          'The SMS controller is closed.',
        ),
      );
    }

    final result = _tail.then<T>(
      (_) => operation(),
    );

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  Future<void> enable() {
    return _serial(() async {
      if (_senders.isEmpty) {
        throw const FormatException(
          'No approved SMS senders configured.',
        );
      }

      final permission = await bridge.permissionStatus();

      if (!permission.granted) {
        throw const PlannerSmsFailure(
          PlannerSmsFailureKind.permissionRequired,
        );
      }

      await bridge.configure(
        accountId: accountId,
        senders: _senders,
      );

      _enabled = true;
    });
  }

  Future<void> disable() {
    return _serial(() async {
      await bridge.configure(
        accountId: null,
        senders: const [],
      );

      _enabled = false;
    });
  }

  Future<PlannerSmsDrain> drain({
    int maxBatches = 50,
  }) {
    return _serial(() async {
      if (!_enabled) {
        throw const PlannerStorageFailure(
          'SMS processing is not enabled.',
        );
      }

      if (maxBatches < 1 || maxBatches > 1000) {
        throw const FormatException(
          'Invalid SMS processing work limit.',
        );
      }

      var imported = 0;
      var alreadyPresent = 0;
      final unsupported = <String>{};

      for (
        var batch = 0;
        batch < maxBatches;
        batch++
      ) {
        final messages = await bridge.peek(
          accountId: accountId,
        );

        if (messages.isEmpty) {
          return PlannerSmsDrain(
            imported: imported,
            alreadyPresent: alreadyPresent,
            unsupported: unsupported.length,
            morePending: false,
          );
        }

        var acknowledged = 0;

        for (final message in messages) {
          if (message.accountId != accountId) {
            throw const PlannerStorageFailure(
              'SMS queue account mismatch.',
            );
          }

          final result = await _importer.importMessage(
            sourceId: message.sourceId,
            sender: message.sender,
            body: message.body,
            receivedAtUtc: message.receivedAtUtc,
          );

          if (
            result.kind ==
            PlannerSmsImportKind.unsupported
          ) {
            unsupported.add(message.sourceId);
            continue;
          }

          // Import returned only after durable save/verified duplicate.
          //
          // ACK one exact message. If ACK fails, its ID stays unchanged.
          // The next explicit run safely verifies the duplicate.
          await bridge.acknowledge(
            accountId: accountId,
            sourceIds: [
              message.sourceId,
            ],
          );

          acknowledged++;

          if (
            result.kind ==
            PlannerSmsImportKind.imported
          ) {
            imported++;
          } else {
            alreadyPresent++;
          }
        }

        // Avoid endlessly reading an unsupported page.
        // Later items may wait until the bank format is supported.
        if (acknowledged == 0) {
          break;
        }
      }

      final remaining = await bridge.peek(
        accountId: accountId,
        limit: 1,
      );

      return PlannerSmsDrain(
        imported: imported,
        alreadyPresent: alreadyPresent,
        unsupported: unsupported.length,
        morePending: remaining.isNotEmpty,
      );
    });
  }

  // Before switching accounts/signing out:
  // await close(disableCapture: true).
  //
  // Disabling must succeed before another account takes ownership.
  //
  // Normal shutdown keeps background capture for the same cached account.
  // Never close this object merely because the app is paused.
  Future<void> close({
    bool disableCapture = false,
  }) {
    final existing = _closeFuture;
    if (existing != null) return existing;

    _closing = true;

    final result = _tail.then<void>((_) async {
      if (disableCapture && bridge.supported) {
        await bridge.configure(
          accountId: null,
          senders: const [],
        );
      }

      _enabled = false;
    });

    _closeFuture = result;
    return result;
  }
}