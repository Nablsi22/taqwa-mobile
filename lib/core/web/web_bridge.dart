/// The few browser facts the web build needs, behind one Dart API.
///
/// On Android/iOS every member is a harmless default (see
/// web_bridge_stub.dart), so shared code can call it without `kIsWeb`
/// checks scattered around and without importing browser libraries that do
/// not exist on mobile.
library;

export 'web_bridge_stub.dart'
    if (dart.library.js_interop) 'web_bridge_web.dart';
