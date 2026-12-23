import 'package:equatable/equatable.dart';

/// The push switches the server applies. The names are the API keys.
enum NotificationSwitch { messages, calls, status, app }

class NotificationSettings extends Equatable {
  const NotificationSettings({
    required this.messages,
    required this.calls,
    required this.status,
    required this.app,
  });

  final bool messages;
  final bool calls;
  final bool status;
  final bool app;

  bool of(NotificationSwitch key) => switch (key) {
    NotificationSwitch.messages => messages,
    NotificationSwitch.calls => calls,
    NotificationSwitch.status => status,
    NotificationSwitch.app => app,
  };

  NotificationSettings withValue(NotificationSwitch key, bool value) =>
      NotificationSettings(
        messages: key == NotificationSwitch.messages ? value : messages,
        calls: key == NotificationSwitch.calls ? value : calls,
        status: key == NotificationSwitch.status ? value : status,
        app: key == NotificationSwitch.app ? value : app,
      );

  @override
  List<Object?> get props => [messages, calls, status, app];
}
