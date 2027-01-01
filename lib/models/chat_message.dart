class ChatMessage {
  final String id;
  final bool isUser;
  final String text;
  final String engineTag; // e.g. "Motor Financiero Local", "Gemini Nano + Motor", "LLM Local"
  final DateTime timestamp;

  const ChatMessage({
    required this.id,
    required this.isUser,
    required this.text,
    this.engineTag = 'Motor Financiero Local',
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'is_user': isUser ? 1 : 0,
        'text': text,
        'engine_tag': engineTag,
        'timestamp': timestamp.toIso8601String(),
      };

  factory ChatMessage.fromMap(Map<String, dynamic> map) => ChatMessage(
        id: map['id'] as String,
        isUser: (map['is_user'] as int) == 1,
        text: map['text'] as String,
        engineTag: (map['engine_tag'] as String?) ?? 'Motor Financiero Local',
        timestamp: DateTime.parse(map['timestamp'] as String),
      );
}

class SavedChatSession {
  final String id;
  final String title;
  final DateTime updatedAt;
  final List<ChatMessage> messages;
  final String summaryFacts;
  final String? lastAttachmentText;

  const SavedChatSession({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
    this.summaryFacts = '',
    this.lastAttachmentText,
  });

  SavedChatSession copyWith({
    String? title,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
    String? summaryFacts,
    String? lastAttachmentText,
  }) =>
      SavedChatSession(
        id: id,
        title: title ?? this.title,
        updatedAt: updatedAt ?? this.updatedAt,
        messages: messages ?? this.messages,
        summaryFacts: summaryFacts ?? this.summaryFacts,
        lastAttachmentText: lastAttachmentText ?? this.lastAttachmentText,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'updatedAt': updatedAt.toIso8601String(),
        'messages': messages.map((m) => m.toMap()).toList(),
        'summaryFacts': summaryFacts,
        'lastAttachmentText': lastAttachmentText,
      };

  factory SavedChatSession.fromMap(Map<String, dynamic> map) {
    final rawMsgs = (map['messages'] as List<dynamic>? ?? const []);
    return SavedChatSession(
      id: (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Conversación con Cify',
      updatedAt: DateTime.tryParse((map['updatedAt'] as String?) ?? '') ??
          DateTime.now(),
      messages: rawMsgs
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromMap)
          .toList(),
      summaryFacts: (map['summaryFacts'] as String?) ?? '',
      lastAttachmentText: map['lastAttachmentText'] as String?,
    );
  }
}
