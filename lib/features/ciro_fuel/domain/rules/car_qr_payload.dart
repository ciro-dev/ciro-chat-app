/// Parses the car QR code. The code is the car's `nfcId` (API.md §5,
/// `GET /cars/qr/:qrCode`), optionally after `ciro-fuel:car:`
/// (contracts/nfc-qr.md §2). Returns the tag id to send, or `null` for
/// anything that can't be one: a device id is 1 to 64 of `A-Z a-z 0-9 : _ -`
/// (API.md §2.4).
///
/// A hex-only id is upper-cased, as the NFC reader writes it
/// (contracts/nfc-qr.md §1); any other id goes out as printed.
String? parseCarQrPayload(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  final lower = text.toLowerCase();
  const car = 'ciro-fuel:car:';
  final String id;
  if (lower.startsWith(car)) {
    id = text.substring(car.length);
  } else if (lower.startsWith('ciro-fuel:')) {
    return null; // another Ciro Fuel code, not a car
  } else {
    id = text;
  }
  if (!_deviceId.hasMatch(id)) return null;
  return _hex.hasMatch(id) ? id.toUpperCase() : id;
}

final _deviceId = RegExp(r'^[A-Za-z0-9:_-]{1,64}$');
final _hex = RegExp(r'^[0-9A-Fa-f]+$');

/// Whether the Ciro code on the step 1 photo belongs to the car the session
/// started with (PU-032, research R38). Both sides are normalized like
/// [parseCarQrPayload]; `null` when either is missing or isn't a car code.
bool? ciroCodeMatches(String? codeOnPhoto, String? startId) {
  final photo = parseCarQrPayload(codeOnPhoto);
  final start = parseCarQrPayload(startId);
  if (photo == null || start == null) return null;
  return photo == start;
}
