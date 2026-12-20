import 'address_bar_stub.dart'
    if (dart.library.js_interop) 'address_bar_web.dart'
    as browser;

/// Puts the web page's address back to the app's root without loading it
/// again, so a ticket that came in it is not left in the address for the
/// counters to read or for the visitor to pass on. Nothing on a phone.
void clearAddress() => browser.clearAddress();
