import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wasl_marketplace/app/providers.dart';
import 'package:wasl_marketplace/core/localization/app_localizations.dart';
import 'package:wasl_marketplace/core/models/market_models.dart';
import 'package:wasl_marketplace/core/network/repositories.dart';
import 'package:wasl_marketplace/core/theme/app_theme.dart';
import 'package:wasl_marketplace/features/account/edit_profile_screen.dart';
import 'package:wasl_marketplace/features/account/profile_screen.dart';
import 'package:wasl_marketplace/features/messages/messages_screen.dart';

class _FakeMessagesRepo implements MessagesRepository {
  @override
  Future<List<Conversation>> listConversations() async => const <Conversation>[
        Conversation(
          id: '7',
          buyerId: 'u1',
          sellerId: 's1',
          storeName: 'DZ Tech Store',
          buyerName: 'Amine',
          orderNumber: 'VOR-9001',
          unreadCount: 2,
          lastMessageBody: 'Ships tomorrow!',
        ),
      ];

  @override
  Future<ConversationDetail> getConversation(String id) async =>
      const ConversationDetail(
        conversation: Conversation(
          id: '7',
          buyerId: 'u1',
          sellerId: 's1',
          storeName: 'DZ Tech Store',
          buyerName: 'Amine',
          orderNumber: 'VOR-9001',
        ),
        messages: <ChatMessage>[
          ChatMessage(
              id: '1', conversationId: '7', senderId: 'u1', body: 'Hello?'),
          ChatMessage(
              id: '2',
              conversationId: '7',
              senderId: 's9',
              body: 'Ships tomorrow!'),
        ],
      );

  @override
  Future<Conversation> startConversation({
    String? sellerId,
    String? storeSlug,
    String? orderId,
    String? message,
  }) async =>
      const Conversation(id: '7');

  @override
  Future<ChatMessage> sendMessage(String conversationId, String body) async =>
      ChatMessage(
          id: '3', conversationId: conversationId, senderId: 'u1', body: body);

  @override
  Future<void> markRead(String conversationId) async {}

  @override
  Future<void> sendTyping(String conversationId) async {}

  @override
  Stream<Map<String, dynamic>> streamEvents() =>
      const Stream<Map<String, dynamic>>.empty();
}

Widget _wrap(Widget child, List<Override> overrides) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      theme: AppTheme.build(const Locale('en')),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('messages list renders counterpart and unread badge',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      const MessagesScreen(),
      <Override>[
        messagesRepositoryProvider.overrideWithValue(_FakeMessagesRepo()),
      ],
    ));
    await tester.pumpAndSettle();
    expect(find.text('DZ Tech Store'), findsOneWidget);
    expect(find.textContaining('Ships tomorrow!'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('conversation thread renders both sides',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      const ConversationScreen(conversationId: '7'),
      <Override>[
        messagesRepositoryProvider.overrideWithValue(_FakeMessagesRepo()),
      ],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Hello?'), findsOneWidget);
    expect(find.text('Ships tomorrow!'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('edit profile renders name phone avatar fields',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const EditProfileScreen(), <Override>[]));
    await tester.pumpAndSettle();
    expect(find.text('Edit profile'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(3));
  });

  testWidgets('profile screen shows identity, role and contact',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      ProfileScreen(
        userOverride: AppUser(
          id: 'u9',
          name: 'Sara Mansouri',
          email: 'sara@wasl.dz',
          phone: '+213550123456',
          role: 'customer',
          language: 'fr',
          createdAt: DateTime.utc(2026, 1, 15),
        ),
      ),
      <Override>[],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Sara Mansouri'), findsOneWidget);
    expect(find.text('sara@wasl.dz'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text('Edit profile'), findsOneWidget);
  });
}
