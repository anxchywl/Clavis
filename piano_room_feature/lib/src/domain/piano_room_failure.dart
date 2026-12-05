enum PianoRoomFailureCode {
  offline,
  serviceUnavailable,
  campusAccountRequired,
  conflict,
  quota,
  windowClosed,
  past,
  releaseDeadline,
  notOwner,
  invalidRequest,
  unavailable,
}

class PianoRoomFailure implements Exception {
  const PianoRoomFailure(this.code);
  final PianoRoomFailureCode code;
}
