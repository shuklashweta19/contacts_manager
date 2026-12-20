import 'package:flutter/material.dart';

class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.firstName,
    required this.lastName,
    this.avatarUrl,
    this.radius = 22,
  });

  final String firstName;
  final String lastName;
  final String? avatarUrl;
  final double radius;

  static String heroTag(String contactId) => 'contact-avatar-$contactId';

  String get _initials {
    final first = firstName.trim();
    final last = lastName.trim();
    final buffer = StringBuffer();
    if (first.isNotEmpty) {
      // Use runes so surrogate-pair characters (e.g. emoji) are never split.
      buffer.write(String.fromCharCode(first.runes.first));
    }
    if (last.isNotEmpty) {
      buffer.write(String.fromCharCode(last.runes.first));
    }
    final result = buffer.toString().toUpperCase();
    return result.isEmpty ? '?' : result;
  }

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final colorScheme = Theme.of(context).colorScheme;
    final url = avatarUrl?.trim();

    Widget initialsFallback() {
      return Container(
        width: size,
        height: size,
        color: colorScheme.secondaryContainer,
        alignment: Alignment.center,
        child: Text(
          _initials,
          maxLines: 1,
          style: TextStyle(
            color: colorScheme.onSecondaryContainer,
            fontWeight: FontWeight.w600,
            fontSize: radius * 0.72,
          ),
        ),
      );
    }

    if (url == null || url.isEmpty) {
      return ClipOval(child: initialsFallback());
    }

    return ClipOval(
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => initialsFallback(),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return initialsFallback();
        },
      ),
    );
  }
}
