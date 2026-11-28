import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngobrol/backend.dart';
import 'package:ngobrol/pilot_app.dart';
import 'package:ngobrol/pilot_backend.dart';

class _Pilot implements PilotBackend {
  final _accounts = StreamController<PilotAccount?>.broadcast();
  final _posts = <String, SharedPost>{};
  final _drafts = <String, PilotDraft>{};
  final postAttempts = <String>[];
  final draftAttempts = <String>[];
  bool losePostResponse = false;
  bool loseDraftResponse = false;

  @override
  PilotAccount? account;

  @override
  Stream<PilotAccount?> get accounts => _accounts.stream;

  @override
  Future<void> signIn(String email, String password) async {
    account = (id: email, email: email);
    _accounts.add(account);
  }

  @override
  Future<void> signOut() async {
    account = null;
    _accounts.add(null);
  }

  @override
  Future<List<PilotTopic>> topics() async => [
    (id: 'shared', title: 'Shared pilot topic'),
    if (account?.id == 'one@example.com')
      (id: 'private', title: 'Private pilot topic'),
  ];

  @override
  Future<PilotDiscussion> discussion(String topicId) async => (
    posts: _posts.values.toList(),
    drafts: _drafts.values.toList(),
    sources: _posts,
  );

  @override
  Future<SharedPost> post(String topicId, PilotPostRequest request) async {
    postAttempts.add(request.id);
    final post = _posts.putIfAbsent(
      request.id,
      () => SharedPost(
        id: request.id,
        kind: request.kind,
        body: request.body,
        createdAt: DateTime(2026),
        isMine: true,
      ),
    );
    if (losePostResponse) {
      losePostResponse = false;
      throw TimeoutException('Simulated lost response');
    }
    return post;
  }

  @override
  Future<PilotDraftStatus> draft(
    String topicId,
    PilotDraftRequest request,
  ) async {
    draftAttempts.add(request.id);
    _drafts.putIfAbsent(
      request.id,
      () => PilotDraft(
        id: request.id,
        request: request,
        isMine: true,
        status: PilotDraftStatus.pendingReview,
        items: [
          (
            kind: 'Factor',
            title: 'Traffic volume',
            notes: 'Cars per hour',
            sourceIds: request.sources,
          ),
        ],
      ),
    );
    if (loseDraftResponse) {
      loseDraftResponse = false;
      throw TimeoutException('Simulated lost response');
    }
    return PilotDraftStatus.pendingReview;
  }
}

Future<void> _logIn(WidgetTester tester, String email) async {
  await tester.enterText(find.byType(TextField).at(0), email);
  await tester.enterText(find.byType(TextField).at(1), 'synthetic-password');
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Pilot account switch, shared discussion and AI source at mobile width',
    (tester) async {
      final backend = _Pilot();
      addTearDown(backend._accounts.close);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(PilotApp(backend: backend));
      await _logIn(tester, 'one@example.com');
      expect(find.text('Private pilot topic'), findsOneWidget);
      await tester.tap(find.text('Shared pilot topic'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        'More cars lengthen the queue.',
      );
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use in AI draft'));
      await tester.tap(find.text('Use in AI draft'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Request AI draft (1)'));
      await tester.tap(find.text('Request AI draft (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Pending review'), findsOneWidget);
      expect(find.text('Traffic volume'), findsOneWidget);
      await tester.tap(find.text('Source 1'));
      await tester.pumpAndSettle();
      expect(find.text('More cars lengthen the queue.'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('More cars lengthen the queue.'), findsNothing);
      await _logIn(tester, 'two@example.com');
      expect(find.text('Shared pilot topic'), findsOneWidget);
      expect(find.text('Private pilot topic'), findsNothing);
      await tester.tap(find.text('Shared pilot topic'));
      await tester.pumpAndSettle();
      expect(find.text('More cars lengthen the queue.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Pilot reuses post and draft IDs after a lost response', (
    tester,
  ) async {
    final backend = _Pilot()
      ..losePostResponse = true
      ..loseDraftResponse = true;
    addTearDown(backend._accounts.close);
    await tester.pumpWidget(PilotApp(backend: backend));
    await _logIn(tester, 'one@example.com');
    await tester.tap(find.text('Shared pilot topic'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Synthetic contribution');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not confirm the post. Tap Send to retry.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(backend.postAttempts.length, 2);
    expect(backend.postAttempts.toSet().length, 1);
    expect(find.text('Synthetic contribution'), findsOneWidget);
    await tester.ensureVisible(find.text('Use in AI draft'));
    await tester.tap(find.text('Use in AI draft'));
    await tester.pumpAndSettle();
    final request = find.text('Request AI draft (1)');
    await tester.ensureVisible(request);
    await tester.tap(request);
    await tester.pumpAndSettle();
    expect(
      find.text('Could not confirm the draft. Retry or refresh the topic.'),
      findsOneWidget,
    );
    await tester.ensureVisible(request);
    await tester.tap(request);
    await tester.pumpAndSettle();
    expect(backend.draftAttempts.length, 2);
    expect(backend.draftAttempts.toSet().length, 1);
    expect(find.text('Pending review'), findsOneWidget);
  });
}
