import 'package:web/web.dart' as web;

void clearAddress() => web.window.history.replaceState(null, '', '/');
