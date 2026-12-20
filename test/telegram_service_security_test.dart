import 'package:flutter_test/flutter_test.dart';
import 'package:private_agent/services/telegram_service.dart';

void main() {
  group('telegramMessageCanControlDevice', () {
    test('accepts an allowlisted private chat from the same user', () {
      expect(
        telegramMessageCanControlDevice(
          message: <String, dynamic>{
            'chat': <String, dynamic>{'id': 12345, 'type': 'private'},
            'from': <String, dynamic>{'id': 12345, 'is_bot': false},
          },
          allowedChatIds: <String>['12345'],
        ),
        isTrue,
      );
    });

    test('rejects group chats even if the group ID is allowlisted', () {
      expect(
        telegramMessageCanControlDevice(
          message: <String, dynamic>{
            'chat': <String, dynamic>{'id': -10012345, 'type': 'supergroup'},
            'from': <String, dynamic>{'id': 12345, 'is_bot': false},
          },
          allowedChatIds: <String>['-10012345'],
        ),
        isFalse,
      );
    });

    test('rejects private messages when sender and chat IDs differ', () {
      expect(
        telegramMessageCanControlDevice(
          message: <String, dynamic>{
            'chat': <String, dynamic>{'id': 12345, 'type': 'private'},
            'from': <String, dynamic>{'id': 67890, 'is_bot': false},
          },
          allowedChatIds: <String>['12345'],
        ),
        isFalse,
      );
    });

    test('rejects users not present in the allowlist', () {
      expect(
        telegramMessageCanControlDevice(
          message: <String, dynamic>{
            'chat': <String, dynamic>{'id': 12345, 'type': 'private'},
            'from': <String, dynamic>{'id': 12345, 'is_bot': false},
          },
          allowedChatIds: <String>['99999'],
        ),
        isFalse,
      );
    });

    test('rejects bot senders in private chats', () {
      expect(
        telegramMessageCanControlDevice(
          message: <String, dynamic>{
            'chat': <String, dynamic>{'id': 12345, 'type': 'private'},
            'from': <String, dynamic>{'id': 12345, 'is_bot': true},
          },
          allowedChatIds: <String>['12345'],
        ),
        isFalse,
      );
    });

    test('rejects messages without sender identity', () {
      expect(
        telegramMessageCanControlDevice(
          message: <String, dynamic>{
            'chat': <String, dynamic>{'id': 12345, 'type': 'private'},
          },
          allowedChatIds: <String>['12345'],
        ),
        isFalse,
      );
    });

    test('trims whitespace around configured allowlist IDs', () {
      expect(
        telegramMessageCanControlDevice(
          message: <String, dynamic>{
            'chat': <String, dynamic>{'id': 12345, 'type': 'private'},
            'from': <String, dynamic>{'id': 12345, 'is_bot': false},
          },
          allowedChatIds: <String>[' 12345 '],
        ),
        isTrue,
      );
    });
  });
}
