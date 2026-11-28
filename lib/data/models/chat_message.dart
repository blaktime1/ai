class ChatMessage {
  final String id;
  final String role; // 'user' or 'assistant'
  final String content;
  final String? imageBase64;
  final DateTime timestamp;

  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.imageBase64,
    required this.timestamp,
  });

  bool get isUser => role == 'user';
}
