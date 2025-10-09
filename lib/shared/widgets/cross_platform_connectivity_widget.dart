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
  bool _isRetrying = false;
  String? _retryMessage;
  StreamSubscription<bool>? _sub;
  StreamSubscription<ConnectionError?>? _errorSub;
  String? _errorMessage;
  String? _errorCode;
  String? _errorDetails;

  @override
  void initState() {
    super.initState();
    _isConnected = ConnectivityService.isConnected;
    _connectionType = _isConnected ? 'Online' : 'Offline';
    _errorMessage = ConnectivityService.lastErrorMessage;
    _errorCode = ConnectivityService.lastErrorCode;

    _sub = ConnectivityService.connectionStream.listen((connected) {
      if (!mounted) return;
      setState(() {
        _isConnected = connected;
        _connectionType = connected ? 'Online' : 'Offline';
        if (connected) {
          _errorMessage = null;
          _errorCode = null;
          _errorDetails = null;
        }
      });
    });

    _errorSub = ConnectivityService.errorStream.listen((error) {
      if (!mounted) return;
      setState(() {
        if (error != null) {
          _errorMessage = error.message;
          _errorCode = error.code;
          _errorDetails = error.technicalDetails;
        } else {
          _errorMessage = null;
          _errorCode = null;
          _errorDetails = null;
        }
      });
    });
  }

  Future<void> _retryProbe() async {
    setState(() {
      _isRetrying = true;
      _retryMessage = 'Checking connection...';
    });

    try {
      await ConnectivityService.initialize(forceCheck: true);

      if (mounted) {
        final isNowConnected = ConnectivityService.isConnected;
        final errorMsg = ConnectivityService.lastErrorMessage;
        final errorCode = ConnectivityService.lastErrorCode;

        setState(() {
          _isConnected = isNowConnected;
          _connectionType = isNowConnected ? 'Online' : 'Offline';
          _isRetrying = false;
          _errorMessage = errorMsg;
          _errorCode = errorCode;

          if (isNowConnected) {
            _retryMessage = 'Connected successfully!';
            _errorMessage = null;
            _errorCode = null;
            _errorDetails = null;
            Future.delayed(const Duration(seconds: 2), () {
              if (mounted) {
                setState(() {
                  _retryMessage = null;
                });
              }
            });
          } else {
            if (errorMsg != null) {
              _retryMessage = 'Connection failed: $errorMsg';
            } else {
              _retryMessage = 'Still offline. Please check your connection.';
            }
            Future.delayed(const Duration(seconds: 3), () {
              if (mounted) {
                setState(() {
                  _retryMessage = null;
                });
              }
            });
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isRetrying = false;
          _retryMessage = 'Connection check failed: $e';
          Future.delayed(const Duration(seconds: 3), () {
            if (mounted) {
              setState(() {
                _retryMessage = null;
              });
            }
          });
        });
      }
    }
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
    final bool isAuthError =
        _errorCode == 'NOT_AUTHENTICATED' || _errorCode == 'TOKEN_EXPIRED';
    final Color barColor = _isConnected
        ? (isAuthError ? Colors.orange : Colors.green)
        : Colors.red;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: barColor,
      child: Row(
        children: [
          Icon(
            _isConnected
                ? (isAuthError ? Icons.info_outline : Icons.wifi)
                : Icons.wifi_off,
            color: Colors.white,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isConnected
                  ? (isAuthError
                        ? _errorMessage ?? 'Authentication required'
                        : 'Connected via $_connectionType')
                  : (_errorMessage ?? 'No Internet Connection'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (!_isConnected || isAuthError)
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
              'Connection Failed',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.withOpacity(0.3)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_errorCode != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Error Code: $_errorCode',
                        style: TextStyle(
                          color: Colors.red[700],
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                    if (_errorDetails != null) ...[
                      const SizedBox(height: 8),
                      ExpansionTile(
                        title: const Text(
                          'Technical Details',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.grey[200],
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _errorDetails!,
                              style: const TextStyle(
                                fontSize: 10,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              Text(
                'Unable to connect to the server. Please check your connection.',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: Colors.grey[500]),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _isRetrying ? null : _retryProbe,
              icon: _isRetrying
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_isRetrying ? 'Checking...' : 'Retry Connection'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _isRetrying
                  ? null
                  : () {
                      setState(() {
                        _overrideOffline = true;
                      });
                    },
              icon: const Icon(Icons.offline_bolt),
              label: const Text('Continue Offline'),
            ),
            if (_retryMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _retryMessage!.contains('success')
                      ? Colors.green.withOpacity(0.1)
                      : Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _retryMessage!.contains('success')
                        ? Colors.green
                        : Colors.red,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _retryMessage!.contains('success')
                          ? Icons.check_circle
                          : Icons.error_outline,
                      color: _retryMessage!.contains('success')
                          ? Colors.green
                          : Colors.red,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _retryMessage!,
                        style: TextStyle(
                          color: _retryMessage!.contains('success')
                              ? Colors.green[800]
                              : Colors.red[800],
                          fontSize: 14,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
    _errorSub?.cancel();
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
