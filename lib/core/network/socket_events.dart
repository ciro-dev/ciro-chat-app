class SocketEvents {
  // Listen events
  static const String messageSent = 'messageSent';

  /// The server refused a message for good: `{clientMessageId, chatRoomId,
  /// reason}`. Sending it again gets the same answer.
  static const String messageFailed = 'messageFailed';
  static const String messageDelivered = 'messageDelivered';
  static const String messageRead = 'messageRead';
  static const String receiveMessage = 'receiveMessage';
  static const String newMessage = 'newMessage';
  static const String userTyping = 'userTyping';
  static const String incomingCall = 'incomingCall';
  static const String callAccepted = 'callAccepted';
  static const String callRejected = 'callRejected';
  static const String callError = 'callError';
  static const String callEnded = 'callEnded';
  static const String userStatus = 'userStatus';
  static const String statusReceived = 'statusReceived';
  static const String statusUploaded = 'statusUploaded';
  static const String statusViewerAdded = 'statusViewerAdded';
  static const String statusReacted = 'statusReacted';
  static const String messageDeleted = 'messageDeleted';
  static const String messageDeleteFailed = 'messageDeleteFailed';

  /// The server revoked this device's session (logout elsewhere, replaced).
  static const String sessionRevoked = 'sessionRevoked';

  // Group call — server → client
  static const String incomingGroupCall = 'incomingGroupCall';
  static const String groupCallParticipantJoined = 'groupCallParticipantJoined';
  static const String groupCallParticipantLeft = 'groupCallParticipantLeft';
  static const String groupCallRecordingStateChanged =
      'groupCallRecordingStateChanged';
  // FR-038: active-call state (broadcast on start/end; replayed on socket reconnect)
  static const String groupCallActive = 'groupCallActive';
  static const String groupCallEnded = 'groupCallEnded';

  // Kids allowance (026) — server → client only
  static const String allowanceUpdated = 'allowanceUpdated';
  static const String allowanceRequestCreated = 'allowanceRequestCreated';
  static const String allowanceRequestResolved = 'allowanceRequestResolved';
  static const String familyLinkClaimed = 'familyLinkClaimed';

  // Emit events
  static const String joinRoom = 'joinRoom';
  static const String typing = 'typing';
  static const String sendMessage = 'sendMessage';
  static const String markDelivered = 'markDelivered';
  static const String markRead = 'markRead';
  static const String requestCall = 'requestCall';
  static const String acceptCall = 'acceptCall';
  static const String rejectCall = 'rejectCall';
  static const String endCall = 'endCall';
  static const String uploadStatus = 'uploadStatus';
  static const String statusViewed = 'statusViewed';
  static const String deleteForEveryone = 'deleteForEveryone';

  /// `{state: 'foreground' | 'background'}`. In the background the server
  /// sends pushes for new messages even though the socket is still up.
  static const String appState = 'appState';

  // Group call — client → server
  static const String requestGroupCall = 'requestGroupCall';
  static const String acceptGroupCall = 'acceptGroupCall';
  static const String declineGroupCall = 'declineGroupCall';
  static const String leaveGroupCall = 'leaveGroupCall';

  // Translation — client → server
  static const String translationSubscribe = 'translation:subscribe';
  static const String translationUnsubscribe = 'translation:unsubscribe';
  static const String translationChangeLanguage = 'translation:changeLanguage';

  // Translation — server → client
  static const String translationSubscribed = 'translation:subscribed';
  static const String translationUnsubscribed = 'translation:unsubscribed';
  static const String translationDenied = 'translation:denied';
  static const String translationUnavailable = 'translation_unavailable';
  static const String translatedRooms = 'translation:translatedRooms';
  static const String creditsLow = 'credits_low';
  static const String creditsExhausted = 'credits_exhausted';

  // Talk and translate. `voiceTranslate:audio` goes both ways: the microphone
  // up, the translation's voice down.
  static const String voiceTranslateStart = 'voiceTranslate:start';
  static const String voiceTranslateAudio = 'voiceTranslate:audio';
  static const String voiceTranslateStop = 'voiceTranslate:stop';
  static const String voiceTranslateCancel = 'voiceTranslate:cancel';
  static const String voiceTranslateReady = 'voiceTranslate:ready';
  static const String voiceTranslateText = 'voiceTranslate:text';
  static const String voiceTranslateDone = 'voiceTranslate:done';
  static const String voiceTranslateError = 'voiceTranslate:error';
}
