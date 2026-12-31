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
