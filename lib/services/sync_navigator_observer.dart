import 'package:flutter/material.dart';
import 'websocket_pi_client.dart';

/// NavigatorObserver der automatisch alle Navigationen
/// über WebSocket an andere Clients synchronisiert.
///
/// Verwendung in MaterialApp:
/// ```dart
/// MaterialApp(
///   navigatorObservers: [
///     SyncNavigatorObserver(webSocketClient),
///   ],
/// )
/// ```
class SyncNavigatorObserver extends NavigatorObserver {
  final WebSocketPiClient client;

  SyncNavigatorObserver(this.client);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _syncRoute(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) {
      _syncRoute(previousRoute);
    }
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) {
      _syncRoute(newRoute);
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) {
      _syncRoute(previousRoute);
    }
  }

  void _syncRoute(Route<dynamic> route) {
    // Nicht senden wenn Navigation vom Server kam (verhindert Endlosschleife)
    if (client.isRemoteNavigation) return;

    final routeName = route.settings.name;

    // Nur benannte Routen synchronisieren
    if (routeName != null && routeName.isNotEmpty && client.isConnected) {
      // Args extrahieren falls vorhanden
      Map<String, dynamic>? args;
      if (route.settings.arguments != null) {
        if (route.settings.arguments is Map<String, dynamic>) {
          args = route.settings.arguments as Map<String, dynamic>;
        } else if (route.settings.arguments is Map) {
          args = Map<String, dynamic>.from(route.settings.arguments as Map);
        }
      }

      client.sendNavigate(routeName, args);
    }
  }
}