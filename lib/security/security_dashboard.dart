import 'dart:async';

import 'package:flutter/material.dart';

import 'device_security_monitor.dart';
import 'security_event.dart';

/// Shows the live status of every security check plus a history of warnings.
class SecurityDashboard extends StatefulWidget {
  const SecurityDashboard({super.key});

  @override
  State<SecurityDashboard> createState() => _SecurityDashboardState();
}

class _SecurityDashboardState extends State<SecurityDashboard>
    with WidgetsBindingObserver {
  static const _maxHistory = 200;

  final _monitor = DeviceSecurityMonitor.instance;
  StreamSubscription<SecurityEvent>? _subscription;

  /// Latest event for each category: drives the status cards.
  final Map<SecurityEventType, SecurityEvent> _latest = {};

  /// Newest first.
  final List<SecurityEvent> _history = [];

  bool _showOnlyWarnings = true;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Subscribe before starting so no early event is missed.
    _subscription = _monitor.events.listen(_onEvent);
    _monitor.start();
  }

  void _onEvent(SecurityEvent event) {
    if (!mounted) return;

    setState(() {
      _latest[event.type] = event;
      _history.insert(0, event);
      if (_history.length > _maxHistory) _history.removeLast();
    });

    if (event.detected && event.level != SecurityLevel.info) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: _levelColor(event.level),
            behavior: SnackBarBehavior.floating,
            content: Text('${event.title}\n${event.message}'),
          ),
        );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        // start() runs the checks itself; if already running, just re-check.
        _monitor.start().then((_) => _monitor.refresh());
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _monitor.stop();
      default:
        // `inactive` also fires while the permission dialog is open,
        // so don't stop monitoring there.
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    _monitor.stop();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      await _monitor.refresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  List<SecurityEvent> get _activeWarnings => _latest.values
      .where((e) => e.detected && e.level != SecurityLevel.info)
      .toList();

  @override
  Widget build(BuildContext context) {
    final visibleHistory = _showOnlyWarnings
        ? _history.where((e) => e.detected).toList()
        : _history;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Device Security'),
        actions: [
          IconButton(
            tooltip: 'Re-run checks',
            onPressed: _refreshing ? null : _refresh,
            icon: _refreshing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Clear history',
            onPressed: _history.isEmpty
                ? null
                : () => setState(() => _history.clear()),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _OverallBanner(warnings: _activeWarnings),
            ),
            const SliverToBoxAdapter(child: _SectionTitle('Current status')),
            SliverList.list(
              children: [
                for (final type in _categories)
                  _StatusCard(type: type, event: _latest[type]),
              ],
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                child: Row(
                  children: [
                    Text(
                      'Warning history',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    FilterChip(
                      label: const Text('Warnings only'),
                      selected: _showOnlyWarnings,
                      onSelected: (v) => setState(() => _showOnlyWarnings = v),
                    ),
                  ],
                ),
              ),
            ),
            if (visibleHistory.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('No warnings yet')),
                ),
              )
            else
              SliverList.builder(
                itemCount: visibleHistory.length,
                itemBuilder: (context, i) =>
                    _HistoryTile(event: visibleHistory[i]),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }
}

const _categories = [
  SecurityEventType.call,
  SecurityEventType.remoteAccess,
  SecurityEventType.accessibility,
  SecurityEventType.screenCapture,
  SecurityEventType.screenshot,
  SecurityEventType.deviceSecurity,
];

String _typeLabel(SecurityEventType type) => switch (type) {
      SecurityEventType.call => 'Phone / VoIP call',
      SecurityEventType.remoteAccess => 'Remote access apps',
      SecurityEventType.accessibility => 'Accessibility services',
      SecurityEventType.screenCapture => 'Screen recording / mirroring',
      SecurityEventType.screenshot => 'Screenshots',
      SecurityEventType.deviceSecurity => 'Device integrity',
    };

IconData _typeIcon(SecurityEventType type) => switch (type) {
      SecurityEventType.call => Icons.call,
      SecurityEventType.remoteAccess => Icons.connected_tv,
      SecurityEventType.accessibility => Icons.accessibility_new,
      SecurityEventType.screenCapture => Icons.screen_share,
      SecurityEventType.screenshot => Icons.screenshot,
      SecurityEventType.deviceSecurity => Icons.phonelink_lock,
    };

Color _levelColor(SecurityLevel level) => switch (level) {
      SecurityLevel.info => Colors.green.shade700,
      SecurityLevel.warning => Colors.orange.shade800,
      SecurityLevel.high => Colors.red.shade700,
    };

String _formatTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

class _OverallBanner extends StatelessWidget {
  const _OverallBanner({required this.warnings});

  final List<SecurityEvent> warnings;

  @override
  Widget build(BuildContext context) {
    final hasHigh = warnings.any((e) => e.level == SecurityLevel.high);
    final safe = warnings.isEmpty;

    final color = safe
        ? Colors.green.shade700
        : hasHigh
            ? Colors.red.shade700
            : Colors.orange.shade800;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            safe ? Icons.verified_user : Icons.gpp_maybe,
            color: color,
            size: 44,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  safe
                      ? 'No active warnings'
                      : '${warnings.length} active warning'
                          '${warnings.length == 1 ? '' : 's'}',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(color: color, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  safe
                      ? 'Monitoring calls, remote access and screen sharing.'
                      : warnings.map((e) => e.title).join(' • '),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.type, required this.event});

  final SecurityEventType type;
  final SecurityEvent? event;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final color = e == null ? Colors.grey : _levelColor(e.level);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(_typeIcon(type), color: color),
        ),
        title: Text(_typeLabel(type)),
        subtitle: Text(
          e == null ? 'Waiting for data…' : '${e.title}\n${e.message}',
        ),
        isThreeLine: e != null,
        trailing: e == null
            ? null
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Icon(
                    e.detected ? Icons.warning_amber_rounded : Icons.check,
                    color: color,
                  ),
                  Text(
                    _formatTime(e.timestamp),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.event});

  final SecurityEvent event;

  @override
  Widget build(BuildContext context) {
    final color = _levelColor(event.level);

    return ListTile(
      dense: true,
      leading: Icon(
        event.detected ? Icons.warning_amber_rounded : Icons.check_circle,
        color: color,
      ),
      title: Text(event.title),
      subtitle: Text(event.message),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_formatTime(event.timestamp)),
          Text(
            event.level.name.toUpperCase(),
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
