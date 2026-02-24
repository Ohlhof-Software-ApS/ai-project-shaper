class ConversationMessage {
  final String id;
  final DateTime timestamp;
  final String label;
  final String content;
  final ConversationMessageType type;

  ConversationMessage({
    required this.id,
    required this.timestamp,
    required this.label,
    required this.content,
    required this.type,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'label': label,
        'content': content,
        'type': type.name,
      };

  factory ConversationMessage.fromJson(Map<String, dynamic> json) {
    return ConversationMessage(
      id: (json['id'] ?? '').toString(),
      timestamp: DateTime.tryParse((json['timestamp'] ?? '').toString()) ?? DateTime.now(),
      label: (json['label'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      type: _typeFromJson(json['type']),
    );
  }

  static ConversationMessageType _typeFromJson(dynamic value) {
    final raw = (value ?? '').toString().toLowerCase();
    switch (raw) {
      case 'answer':
        return ConversationMessageType.answer;
      case 'prompt':
      default:
        return ConversationMessageType.prompt;
    }
  }
}

enum ConversationMessageType { prompt, answer }

class Conversation {
  final String id;
  final DateTime startedAt;
  final List<ConversationMessage> messages;
  final bool snapshotIncluded;

  Conversation({
    required this.id,
    required this.startedAt,
    required this.messages,
    this.snapshotIncluded = false,
  });

  int get promptCount => messages.where((m) => m.type == ConversationMessageType.prompt).length;
  int get answerCount => messages.where((m) => m.type == ConversationMessageType.answer).length;

  Conversation copyWith({
    List<ConversationMessage>? messages,
    bool? snapshotIncluded,
  }) {
    return Conversation(
      id: id,
      startedAt: startedAt,
      messages: messages ?? this.messages,
      snapshotIncluded: snapshotIncluded ?? this.snapshotIncluded,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'startedAt': startedAt.toIso8601String(),
        'snapshotIncluded': snapshotIncluded,
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory Conversation.fromJson(Map<String, dynamic> json) {
    return Conversation(
      id: (json['id'] ?? '').toString(),
      startedAt: DateTime.tryParse((json['startedAt'] ?? '').toString()) ?? DateTime.now(),
      snapshotIncluded: json['snapshotIncluded'] == true,
      messages: (json['messages'] as List?)
              ?.map((e) => ConversationMessage.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          [],
    );
  }

  List<Map<String, dynamic>> toHistoryJsonList() {
    final sorted = List<ConversationMessage>.from(messages)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return sorted
        .map((m) => {
              'timestamp': m.timestamp.toIso8601String(),
              'label': m.label,
              'content': m.content,
            })
        .toList(growable: false);
  }
}

class ConversationSummary {
  final String id;
  final DateTime startedAt;
  final int promptCount;
  final int answerCount;

  const ConversationSummary({
    required this.id,
    required this.startedAt,
    required this.promptCount,
    required this.answerCount,
  });

  String get shortId => id.length <= 6 ? id : id.substring(0, 6);
}
