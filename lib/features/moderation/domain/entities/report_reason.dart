/// Why something is reported (FR-069). [other] needs a text from the user; the
/// server checks that too.
enum ReportReason {
  spam('spam'),
  harassment('harassment'),
  hateSpeech('hate_speech'),
  nudity('nudity'),
  violence('violence'),
  childSafety('child_safety'),
  other('other');

  const ReportReason(this.code);

  /// The name of this reason on the server, and in `reels.report_reason_*`.
  final String code;
}
