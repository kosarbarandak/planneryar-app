import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'planner_models.dart';
import 'planner_notifications.dart';

class PlannerWindowsReminderStatus {
  final int pending;
  final bool taskRegistered;
  final bool hasPlan;

  const PlannerWindowsReminderStatus._(
    this.pending,
    this.taskRegistered,
    this.hasPlan,
  );
}

// Built-in Windows PowerShell/.NET/Task Scheduler.
// No downloaded package/service, password or administrator elevation.
//
// Runs only in this Windows user's interactive session.
// The tray balloon is generic; private text stays inside the app.
// Focus Assist/Windows settings may suppress it. This is NOT a toast plugin.
class PlannerWindowsNotifications {
  Future<void> _tail = Future<void>.value();

  bool get supported => !kIsWeb && Platform.isWindows;

  Future<T> _serial<T>(
    Future<T> Function() action,
  ) {
    final result = _tail.then<T>(
      (_) => action(),
    );

    _tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );

    return result;
  }

  String _encoded(String value) {
    final bytes = ByteData(value.length * 2);
    final units = value.codeUnits;

    for (var i = 0; i < units.length; i++) {
      bytes.setUint16(
        i * 2,
        units[i],
        Endian.little,
      );
    }

    return base64Encode(
      bytes.buffer.asUint8List(),
    );
  }

  Future<PlannerWindowsReminderStatus> _run(
    Map<String, Object?> request,
  ) async {
    if (!supported) {
      throw const PlannerNotificationFailure(
        PlannerNotificationFailureKind.unsupported,
      );
    }

    final local = Platform.environment['LOCALAPPDATA'];
    final system = Platform.environment['SystemRoot'];

    if (local == null ||
        local.isEmpty ||
        system == null ||
        system.isEmpty ||
        !Directory(local).isAbsolute ||
        !Directory(system).isAbsolute) {
      throw const PlannerNotificationFailure(
        PlannerNotificationFailureKind.unavailable,
      );
    }

    final root = Directory(
      '$local\\Planneryar\\PlannerFlutter\\reminders_v1',
    );

    final executable =
        '$system\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';

    Process? process;

    try {
      await root.create(recursive: true);

      // Public worker logic only. No private reminder/SMS text.
      final worker = File(
        '${root.path}\\worker_v1.ps1',
      );

      final expectedWorker = '$_common\n$_worker';

      if (await worker.exists()) {
        if (await worker.length() > 131072 ||
            await worker.readAsString(
                  encoding: utf8,
                ) !=
                expectedWorker) {
          throw const PlannerNotificationFailure(
            PlannerNotificationFailureKind.storageFailed,
          );
        }
      } else {
        final temporary = File(
          '${root.path}\\worker.${plannerNewId()}.tmp',
        );

        try {
          await temporary.writeAsString(
            expectedWorker,
            encoding: utf8,
            flush: true,
          );

          await temporary.rename(worker.path);
        } finally {
          if (await temporary.exists()) {
            await temporary.delete();
          }
        }
      }

      final command = _encoded(
        '$_common\n$_control',
      );

      process = await Process.start(
        executable,
        [
          '-NoLogo',
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-EncodedCommand',
          command,
        ],
        runInShell: false,
      );

      var streamFailed = false;
      var oversized = false;

      final output = process.stdout
          .fold<List<int>>(
            <int>[],
            (bytes, chunk) {
              if (bytes.length + chunk.length > 65536) {
                oversized = true;
              } else if (!oversized) {
                bytes.addAll(chunk);
              }

              return bytes;
            },
          )
          .then<List<int>>(
            (value) => value,
            onError: (Object _, StackTrace __) {
              streamFailed = true;
              return <int>[];
            },
          );

      final errors = process.stderr.drain<void>().then<void>(
        (_) {},
        onError: (Object _, StackTrace __) {
          streamFailed = true;
        },
      );

      // Input through stdin, never task XML or command-line arguments.
      process.stdin.write(jsonEncode(request));

      await process.stdin.close().timeout(
        const Duration(seconds: 45),
      );

      final code = await process.exitCode.timeout(
        const Duration(seconds: 45),
      );

      final bytes = await output;
      await errors;

      if (code != 0 || streamFailed || oversized) {
        throw const PlannerNotificationFailure(
          PlannerNotificationFailureKind.storageFailed,
        );
      }

      final raw = jsonDecode(
        utf8.decode(bytes).trim(),
      );

      if (raw is! Map ||
          raw['schema'] != 1 ||
          raw['ok'] != true ||
          raw['pending'] is! int ||
          (raw['pending'] as int) < 0 ||
          (raw['pending'] as int) > 400 ||
          raw['taskRegistered'] is! bool ||
          raw['hasPlan'] is! bool) {
        throw const PlannerNotificationFailure(
          PlannerNotificationFailureKind.invalidResponse,
        );
      }

      return PlannerWindowsReminderStatus._(
        raw['pending'] as int,
        raw['taskRegistered'] as bool,
        raw['hasPlan'] as bool,
      );
    } on PlannerNotificationFailure {
      rethrow;
    } catch (_) {
      // A timed-out write/registration may already be durable.
      // Reload status instead of automatically retrying or claiming success.
      throw const PlannerNotificationFailure(
        PlannerNotificationFailureKind.storageFailed,
      );
    } finally {
      process?.kill();
    }
  }

  Future<PlannerWindowsReminderStatus> status() {
    return _serial(
      () => _run({'mode': 'status'}),
    );
  }

  Future<PlannerWindowsReminderStatus> replace({
    required String accountId,
    required List<PlannerReminder> reminders,
  }) {
    if (!supported) {
      return Future<PlannerWindowsReminderStatus>.error(
        const PlannerNotificationFailure(
          PlannerNotificationFailureKind.unsupported,
        ),
      );
    }

    final id = PlannerRecordKey(
      'accounts',
      accountId,
    ).id;

    final frozen = List<PlannerReminder>.unmodifiable(
      reminders,
    );

    if (frozen.length > 400 ||
        frozen.map((item) => item.id).toSet().length !=
            frozen.length ||
        frozen
                .map(
                  (item) =>
                      item.atUtc.millisecondsSinceEpoch,
                )
                .toSet()
                .length !=
            frozen.length) {
      throw const FormatException(
        'Invalid Windows reminder plan.',
      );
    }

    final dates = <String>{};

    for (final reminder in frozen) {
      final date = reminder.atUtc.toLocal();

      if (!dates.add(
        '${date.year}-${date.month}-${date.day}',
      )) {
        throw const FormatException(
          'Only one Windows reminder per local day is supported.',
        );
      }
    }

    return _serial(
      () => _run({
        'mode': 'replace',
        'accountId': id,
        'appExe': Platform.resolvedExecutable,
        'entries': frozen
            .map(
              (item) => {
                'id': item.id,
                'atMillis':
                    item.atUtc.millisecondsSinceEpoch,
              },
            )
            .toList(),
      }),
    );
  }

  // Disabled/sign-out/account switch only, not ordinary app close.
  Future<PlannerWindowsReminderStatus> cancel() {
    return _serial(
      () => _run({'mode': 'cancel'}),
    );
  }

  Future<PlannerWindowsReminderStatus> refresh() {
    return _serial(
      () => _run({'mode': 'refresh'}),
    );
  }

  static const String _common = r'''
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
Add-Type -AssemblyName System.Security
$root = Join-Path $env:LOCALAPPDATA 'Planneryar\PlannerFlutter\reminders_v1'
$planPath = Join-Path $root 'plan.bin'
$disabledPath = Join-Path $root 'disabled.flag'
$workerPath = Join-Path $root 'worker_v1.ps1'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$taskName = 'Planneryar.PlannerFlutter.Reminders.v1.' + $identity.User.Value
$entropy = [Text.Encoding]::UTF8.GetBytes('planner.windows.reminders.v1')

function Empty-Plan {
    return @{ schema=1; accountId=$null; entries=@() }
}

function Read-Plan {
    if ([IO.File]::Exists($disabledPath) -or ![IO.File]::Exists($planPath)) {
        return (Empty-Plan)
    }

    $info = New-Object IO.FileInfo($planPath)

    if ($info.Length -gt 524288) {
        throw 'Invalid plan size'
    }

    $bytes = [IO.File]::ReadAllBytes($planPath)
    $plain = [Security.Cryptography.ProtectedData]::Unprotect(
        $bytes,
        $entropy,
        [Security.Cryptography.DataProtectionScope]::CurrentUser
    )

    try {
        $plan = [Text.Encoding]::UTF8.GetString($plain) | ConvertFrom-Json

        if (
            $plan.schema -ne 1 -or
            $null -eq $plan.entries -or
            @($plan.entries).Count -gt 400
        ) {
            throw 'Invalid plan schema'
        }

        return $plan
    } finally {
        [Array]::Clear($plain, 0, $plain.Length)
    }
}

function Write-Plan($plan) {
    $plain = [Text.Encoding]::UTF8.GetBytes(
        ($plan | ConvertTo-Json -Depth 20 -Compress)
    )

    try {
        $bytes = [Security.Cryptography.ProtectedData]::Protect(
            $plain,
            $entropy,
            [Security.Cryptography.DataProtectionScope]::CurrentUser
        )
    } finally {
        [Array]::Clear($plain, 0, $plain.Length)
    }

    $temporary = $planPath + '.' + [Guid]::NewGuid().ToString() + '.tmp'

    try {
        [IO.File]::WriteAllBytes($temporary, $bytes)

        if ([IO.File]::Exists($planPath)) {
            [IO.File]::Replace($temporary, $planPath, $null)
        } else {
            [IO.File]::Move($temporary, $planPath)
        }
    } finally {
        if ([IO.File]::Exists($temporary)) {
            [IO.File]::Delete($temporary)
        }
    }
}

function Task-Folder {
    $service = New-Object -ComObject 'Schedule.Service'
    $service.Connect()
    return $service.GetFolder('\')
}

function Find-Task {
    $folder = Task-Folder

    foreach ($task in $folder.GetTasks(1)) {
        if ($task.Name -eq $taskName) {
            return $task
        }
    }

    return $null
}

function Remove-Task {
    if ($null -ne (Find-Task)) {
        (Task-Folder).DeleteTask($taskName, 0)
    }
}

function Invoke-Locked([scriptblock]$action) {
    $mutex = New-Object Threading.Mutex(
        $false,
        ('Local\' + $taskName)
    )

    $held = $false

    try {
        try {
            $held = $mutex.WaitOne(20000)
        } catch [Threading.AbandonedMutexException] {
            $held = $true
        }

        if (!$held) {
            throw 'Reminder lock timeout'
        }

        & $action
    } finally {
        if ($held) {
            $mutex.ReleaseMutex()
        }

        $mutex.Dispose()
    }
}

function Register-Plan($plan) {
    $next = @(
        $plan.entries |
            Sort-Object { [long]$_.atMillis } |
            Select-Object -First 1
    )

    if ($next.Count -eq 0) {
        Remove-Task
        return
    }

    $service = New-Object -ComObject 'Schedule.Service'
    $service.Connect()

    $definition = $service.NewTask(0)

    $definition.RegistrationInfo.Description =
        'Planneryar daily reminder for the current Windows user'

    $definition.Principal.UserId = $identity.Name
    $definition.Principal.LogonType = 3
    $definition.Principal.RunLevel = 0

    $definition.Settings.MultipleInstances = 2
    $definition.Settings.DisallowStartIfOnBatteries = $false
    $definition.Settings.StopIfGoingOnBatteries = $false
    $definition.Settings.StartWhenAvailable = $true
    $definition.Settings.Hidden = $true
    $definition.Settings.ExecutionTimeLimit = 'PT2M'

    $daily = $definition.Triggers.Create(2)
    $daily.DaysInterval = 1

    $at = [DateTimeOffset]::FromUnixTimeMilliseconds(
        [long]$next[0].atMillis
    ).LocalDateTime

    $daily.StartBoundary = $at.ToString("yyyy-MM-dd'T'HH:mm:ss")

    $logon = $definition.Triggers.Create(9)
    $logon.UserId = $identity.Name

    $unlock = $definition.Triggers.Create(11)
    $unlock.StateChange = 8
    $unlock.UserId = $identity.Name

    $action = $definition.Actions.Create(0)

    $action.Path = Join-Path $env:SystemRoot `
        'System32\WindowsPowerShell\v1.0\powershell.exe'

    $loader = '$p=Join-Path $env:LOCALAPPDATA ''Planneryar\PlannerFlutter\reminders_v1\worker_v1.ps1''; & ([scriptblock]::Create([IO.File]::ReadAllText($p,[Text.Encoding]::UTF8)))'

    $encoded = [Convert]::ToBase64String(
        [Text.Encoding]::Unicode.GetBytes($loader)
    )

    $action.Arguments =
        '-NoLogo -NoProfile -NonInteractive -STA -WindowStyle Hidden -EncodedCommand ' +
        $encoded

    [void]$service.GetFolder('\').RegisterTaskDefinition(
        $taskName,
        $definition,
        6,
        $identity.Name,
        $null,
        3,
        $null
    )
}
''';

  static const String _control = r'''
try {
    $request = [Console]::In.ReadToEnd() | ConvertFrom-Json

    Invoke-Locked {
        switch ($request.mode) {
            'cancel' {
                [IO.File]::WriteAllBytes(
                    $disabledPath,
                    [byte[]]@()
                )

                Remove-Task

                if ([IO.File]::Exists($planPath)) {
                    [IO.File]::Delete($planPath)
                }
            }

            'replace' {
                [void](Read-Plan)

                if (
                    $request.accountId -notmatch '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$' -or
                    @($request.entries).Count -gt 400 -or
                    ![IO.File]::Exists([string]$request.appExe) -or
                    [IO.Path]::GetExtension([string]$request.appExe) -ine '.exe'
                ) {
                    throw 'Invalid replacement'
                }

                foreach ($entry in @($request.entries)) {
                    if (
                        [long]$entry.atMillis -le 0 -or
                        [long]$entry.atMillis -gt 9007199254740991 -or
                        $entry.id -notmatch '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}$'
                    ) {
                        throw 'Invalid entry'
                    }
                }

                [IO.File]::WriteAllBytes(
                    $disabledPath,
                    [byte[]]@()
                )

                $plan = @{
                    schema=1
                    accountId=[string]$request.accountId
                    appExe=[string]$request.appExe
                    entries=@($request.entries)
                }

                Write-Plan $plan
                Register-Plan $plan
                [IO.File]::Delete($disabledPath)
            }

            'refresh' {
                $plan = Read-Plan

                if (@($plan.entries).Count -gt 0) {
                    Register-Plan $plan
                    $task = Find-Task

                    if ($null -ne $task) {
                        [void]$task.Run($null)
                    }
                }
            }

            'status' {
            }

            default {
                throw 'Invalid operation'
            }
        }

        $state = Read-Plan
        $present = $null -ne (Find-Task)

        @{
            schema=1
            ok=$true
            pending=@($state.entries).Count
            taskRegistered=$present
            hasPlan=(@($state.entries).Count -gt 0)
        } | ConvertTo-Json -Compress
    }

    exit 0
} catch {
    [Console]::Out.WriteLine('{"schema":1,"ok":false}')
    exit 1
}
''';

  static const String _worker = r'''
try {
    Invoke-Locked {
        $state = Read-Plan

        if (@($state.entries).Count -eq 0) {
            Remove-Task
            return
        }

        $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()

        $due = @(
            $state.entries |
                Where-Object {
                    [long]$_.atMillis -le $now -and
                    ($now - [long]$_.atMillis) -le 21600000
                } |
                Sort-Object { [long]$_.atMillis } -Descending |
                Select-Object -First 1
        )

        $remaining = @(
            $state.entries |
                Where-Object {
                    [long]$_.atMillis -gt $now
                }
        )

        $icon = $null

        try {
            if ($due.Count -gt 0) {
                Add-Type -AssemblyName System.Windows.Forms
                Add-Type -AssemblyName System.Drawing

                $icon = New-Object System.Windows.Forms.NotifyIcon
                $icon.Icon = [Drawing.SystemIcons]::Information
                $icon.Visible = $true
                $icon.BalloonTipIcon = [Windows.Forms.ToolTipIcon]::Info
                $icon.BalloonTipTitle = 'پلنر'
                $icon.BalloonTipText =
                    'یک یادآور داری. برای دیدن جزئیات پلنر را باز کن.'

                $exe = [string]$state.appExe

                $icon.add_BalloonTipClicked({
                    if ([IO.File]::Exists($exe)) {
                        Start-Process -FilePath $exe
                    }
                }.GetNewClosure())

                $icon.ShowBalloonTip(12000)
            }

            $state.entries = $remaining
            Write-Plan $state

            if ($remaining.Count -eq 0) {
                Remove-Task
            }

            if ($null -ne $icon) {
                $watch = [Diagnostics.Stopwatch]::StartNew()

                while ($watch.ElapsedMilliseconds -lt 15000) {
                    [Windows.Forms.Application]::DoEvents()
                    Start-Sleep -Milliseconds 200
                }
            }
        } finally {
            if ($null -ne $icon) {
                $icon.Dispose()
            }
        }
    }
} catch {
    # No private content or exception details in logs.
    # Keep encrypted state on error.
    exit 1
}
''';
}