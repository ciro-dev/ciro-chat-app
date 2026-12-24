/// The backend's exact error messages (API.md; the checkout ones are the
/// payment module's). A test fails when one of these stops appearing in the
/// backend source. Some are a stable part of a longer message.
class FuelErrorMessages {
  FuelErrorMessages._();

  static const carNotFound = 'Car not found';

  /// `No station exists within 10 meters of this location`. The distance is a
  /// server setting.
  static const noStationNearby = 'meters of this location';
  static const notCarDriver = 'Driver is not assigned to this car';

  /// `complete` after the owner took the driver off the car.
  static const noLongerCarDriver = 'Driver is no longer assigned to this car';

  /// `complete` after the car was sold mid-session: the session expires.
  static const carChangedOwner = 'The car changed owner during verification';
  static const carFuelTypeMissing = 'Car fuel type is not configured';
  static const carTankMissing = 'Car tank capacity is not configured';
  static const carBusy = 'This car already has an active verification session';
  static const sessionExpired = 'Payment verification session expired';
  static const stepOutOfOrder = 'Payment verification step is out of order';
  static const alreadyComplete = 'Payment verification is already complete';
  static const evidenceMissing = 'Required verification evidence is missing';
  static const verificationNotFound = 'Payment verification not found';
  static const priceNotConfigured =
      'Fuel price is not configured for this fuel type';
  static const tankLevelTooHigh = 'Current tank level cannot exceed';
  static const imageRequired = 'Image file is required';
  static const imageUnsupported = 'Unsupported image type';
  static const imageContentMismatch =
      'File content does not match a supported image type';
  static const fileTooLarge = 'File too large';
  static const checkoutEmailRequired =
      'An email address is required to start an EdfaPay checkout';
  static const checkoutProfileIncomplete =
      'A name and phone number are required to start an EdfaPay checkout';
  static const checkoutUncertain =
      'EdfaPay checkout outcome is unknown; check the payment status';
  static const checkoutRejected = 'EdfaPay rejected checkout initialization';
  static const checkoutNotConfigured = 'EdfaPay checkout is not configured';
  static const transactionNotFound = 'Fuel transaction not found';
  static const paymentNotFound = 'Payment order not found';
  static const idempotencyDifferentAmount =
      'Idempotency key was already used with a different amount';
  static const checkoutInProgress =
      'Checkout initialization is already in progress for this idempotency key';

  static const plateTaken = 'A car with this license plate already exists';
  static const tagTaken = 'This NFC tag is already assigned to a car';

  /// `Driver invitation already accepted|rejected`.
  static const inviteAnswered = 'Driver invitation already';
  static const inviteStale = 'Car has a new owner, invitation is stale';
  static const inviteExpired = 'Driver invitation has expired';
  static const invitePending = 'A pending invitation already exists';
  static const driverAlreadyOnCar = 'Driver is already assigned to this car';
  static const ownerDriversNotFound = 'Owner drivers not found';

  static const all = <String>[
    carNotFound,
    noStationNearby,
    notCarDriver,
    noLongerCarDriver,
    carChangedOwner,
    carFuelTypeMissing,
    carTankMissing,
    carBusy,
    sessionExpired,
    stepOutOfOrder,
    alreadyComplete,
    evidenceMissing,
    verificationNotFound,
    priceNotConfigured,
    tankLevelTooHigh,
    imageRequired,
    imageUnsupported,
    imageContentMismatch,
    checkoutEmailRequired,
    checkoutProfileIncomplete,
    checkoutUncertain,
    checkoutRejected,
    checkoutNotConfigured,
    transactionNotFound,
    paymentNotFound,
    idempotencyDifferentAmount,
    checkoutInProgress,
    plateTaken,
    tagTaken,
    inviteAnswered,
    inviteStale,
    inviteExpired,
    invitePending,
    driverAlreadyOnCar,
    ownerDriversNotFound,
  ];
}
