import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xingguangzhilian/models/chat.dart';
import 'package:xingguangzhilian/pages/chat_page.dart';
import 'package:xingguangzhilian/state/room_controller.dart';

import '../helpers/gift_fakes.dart';
import '../helpers/test_harness.dart';

Future<void> pumpChat(
  WidgetTester tester, {
  required FakeChatService chat,
  required Widget page,
}) async {
  configurePhoneView(tester);
  final session = await loggedInSession(diamonds: 100, isSvip: false);
  final room = RoomController(MemoryRoomStore(), debounce: Duration.zero);
  addTearDown(room.dispose);
  await tester.pumpWidget(
    buildTestApp(
      home: page,
      controller: room,
      session: session,
      chatService: chat,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('user chat shows three-party messages, header and sends message', (
    tester,
  ) async {
    final chat = FakeChatService(
      agent: const ChatAgent(id: 9, nickname: '代理小王', level: 2),
      threadMessages: const [
        ChatMessage(
          id: 1,
          senderRole: 'user',
          senderNickname: '测试用户',
          content: '我想开通会员',
          createdAt: 1700000000000,
        ),
        ChatMessage(
          id: 2,
          senderRole: 'agent',
          senderNickname: '代理小王',
          content: '您好，月卡30元',
          createdAt: 1700000001000,
        ),
        ChatMessage(
          id: 3,
          senderRole: 'admin',
          senderNickname: '平台客服',
          content: '后台也在线',
          createdAt: 1700000002000,
        ),
      ],
    );
    await pumpChat(
      tester,
      chat: chat,
      page: const ChatPage(initialText: '我想开通会员'),
    );
    expect(find.text('在线客服'), findsOneWidget);
    expect(find.text('专属代理：代理小王'), findsOneWidget);
    expect(find.text('我想开通会员'), findsWidgets); // 预填输入框 + 消息
    expect(find.text('您好，月卡30元'), findsOneWidget);
    expect(find.text('后台也在线'), findsOneWidget);
    expect(find.byKey(const Key('chatRoleTag_2')), findsOneWidget);
    expect(find.byKey(const Key('chatRoleTag_3')), findsOneWidget);
    expect(find.text('代理'), findsOneWidget);
    expect(find.text('平台客服'), findsWidgets);

    await tester.enterText(find.byKey(const Key('chatInputField')), '在吗？');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chatSendButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(chat.sent, ['在吗？']);
    expect(find.text('在吗？'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('agent chat mode sends as agent and shows customer title', (
    tester,
  ) async {
    final chat = FakeChatService(
      agentMessages: const [
        ChatMessage(
          id: 10,
          senderRole: 'user',
          senderNickname: '客户A',
          content: '怎么开通？',
          createdAt: 1700000000000,
        ),
        ChatMessage(
          id: 11,
          senderRole: 'admin',
          senderNickname: '平台客服',
          content: '代理没回我来处理',
          createdAt: 1700000001000,
        ),
      ],
      escalated: true,
    );
    await pumpChat(
      tester,
      chat: chat,
      page: const ChatPage(userId: 7, agentMode: true, title: '客户A'),
    );
    expect(find.text('客户A'), findsWidgets);
    expect(find.text('怎么开通？'), findsOneWidget);
    expect(find.text('平台客服'), findsWidgets);
    expect(find.byKey(const Key('chatEscalatedTag')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('chatInputField')), '马上给你开');
    await tester.pump();
    await tester.tap(find.byKey(const Key('chatSendButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(chat.agentSent, ['马上给你开']);
    expect(find.text('马上给你开'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('user chat shows empty hint and retry on load failure', (
    tester,
  ) async {
    final chat = FakeChatService()..failFetch = true;
    await pumpChat(tester, chat: chat, page: const ChatPage());
    expect(find.text('网络异常'), findsOneWidget);
    expect(find.byKey(const Key('chatRetryButton')), findsOneWidget);
    chat.failFetch = false;
    await tester.tap(find.byKey(const Key('chatRetryButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('有问题请留言'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('quick reply fills input and image message renders bubble', (
    tester,
  ) async {
    final chat = FakeChatService(
      threadMessages: const [
        ChatMessage(
          id: 20,
          senderRole: 'agent',
          senderNickname: '代理小王',
          content: '/api/chat/uploads/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee.png',
          kind: 'image',
          createdAt: 1700000000000,
        ),
      ],
    );
    await pumpChat(tester, chat: chat, page: const ChatPage());
    expect(find.byKey(const Key('chatImageButton')), findsOneWidget);
    expect(find.byKey(const Key('chatImage_20')), findsOneWidget);
    expect(find.text('代理小王'), findsWidgets);

    await tester.tap(find.byKey(const Key('chatQuickReply_0')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('chatSendButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(chat.sent, ['你好']);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });

  testWidgets('agent contact button opens contact dialog', (tester) async {
    final chat = FakeChatService(
      agent: const ChatAgent(
        id: 9,
        nickname: '代理小王',
        level: 2,
        contactWechat: 'wx_agent_01',
        contactPhone: '13800001111',
        contactQrUrl: 'https://example.test/qr.png',
      ),
    );
    await pumpChat(tester, chat: chat, page: const ChatPage());
    expect(find.byKey(const Key('chatAgentContactButton')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chatAgentContactButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('代理联系方式'), findsOneWidget);
    expect(find.text('微信号：wx_agent_01'), findsOneWidget);
    expect(find.text('联系电话：13800001111'), findsOneWidget);
    expect(find.byKey(const Key('chatAgentContactQr')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 20));
  });
}
