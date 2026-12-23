import 'package:flutter/material.dart';

/// One chat. [messageId] opens it scrolled to that message.
class ChatPage extends StatelessWidget {
  const ChatPage({required this.chatId, this.messageId, super.key});
  final int chatId;
  final int? messageId;

  @override
  Widget build(BuildContext context) => const Scaffold();
}
