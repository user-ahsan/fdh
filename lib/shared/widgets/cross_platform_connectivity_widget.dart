import 'package:flutter/material.dart';
import 'dart:async';
import '../services/core/connectivity_service.dart';

/// Cross-platform connectivity status widget
class CrossPlatformConnectivityWidget extends StatefulWidget {
  final Widget child;
  final Widget? offlineWidget;
  final bool showStatusBar;

  const CrossPlatformConnectivityWidget({
    Key? key,
    required this.child,
    this.offlineWidget,
    this.showStatusBar = false,
  }) : super(key: key);

  @override
  State<CrossPlatformConnectivityWidget> createState() =>
      _CrossPlatformConnectivityWidgetState();
}

class _CrossPlatformConnectivityWidgetState
    extends State<CrossPlatformConnectivityWidget> {
  bool _isConnected = true;
  String _connectionType = 'Unknown';
  bool _overrideOffline = false;
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _isConnected = ConnectivityService.isConnected;
    _connectionType = _isConnected ? 'Online' : 'Offline';
    _sub = ConnectivityService.connectionStream.listen((connected) {
      if (!mounted) return;
      setState(() {
        _isConnected = connected;
        _connectionType = connected ? 'Online' : 'Offline';
      });
    });
  }

  Future<void> _retryProbe() async {
    // Trigger the service to re-check; UI listens via stream
    // No direct call needed; toggle state for quick feedback
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.showStatusBar) _buildStatusBar(),
        Expanded(
          child: (_isConnected || _overrideOffline)
              ? widget.child
              : (widget.offlineWidget ?? _buildDefaultOfflineWidget()),
        ),
      ],
    );
  }

  Widget _buildStatusBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: _isConnected ? Colors.green : Colors.red,
      child: Row(
        children: [
          Icon(
            _isConnected ? Icons.wifi : Icons.wifi_off,
            color: Colors.white,
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            _isConnected
                ? 'Connected via $_connectionType'
                : 'No Internet Connection',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          if (!_isConnected)
            TextButton(
              onPressed: _retryProbe,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  Widget _buildDefaultOfflineWidget() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No Internet Connection',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Please check your internet connection and try again.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _retryProbe,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry Connection'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _overrideOffline = true;
                });
              },
              icon: const Icon(Icons.offline_bolt),
              label: const Text('Continue Offline'),
            ),
            const SizedBox(height: 16),
            Text(
              'Note: You can still view and manage orders that were previously synced.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.grey[500],
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

/// Simple connectivity status indicator
class ConnectivityStatusIndicator extends StatelessWidget {
  final bool isConnected;
  final String connectionType;

  const ConnectivityStatusIndicator({
    Key? key,
    required this.isConnected,
    this.connectionType = 'Unknown',
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isConnected ? Colors.green : Colors.red,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isConnected ? Icons.wifi : Icons.wifi_off,
            color: Colors.white,
            size: 12,
          ),
          const SizedBox(width: 4),
          Text(
            isConnected ? connectionType : 'Offline',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
