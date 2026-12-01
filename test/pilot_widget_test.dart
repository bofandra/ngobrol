import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngobrol/backend.dart';
import 'package:ngobrol/pilot_app.dart';
import 'package:ngobrol/pilot_backend.dart';
import 'package:ngobrol/pilot_graph.dart';

class _Pilot implements PilotBackend {
  final _accounts = StreamController<PilotAccount?>.broadcast();
  final _posts = <String, SharedPost>{};
  final _drafts = <String, PilotDraft>{};
  final postAttempts = <String>[];
  final draftAttempts = <String>[];
  bool losePostResponse = false;
  bool loseDraftResponse = false;
  bool loseReviewResponse = false;
  final reviewAttempts = <PilotReviewRequest>[];
  final _reviews = <String, PilotReview>{};
  final _versions = <int, PilotGraph>{};
  final _reviewRequests = <String>{};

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
    review: PilotReviewState(
      isSteward: account?.email == 'one@example.com',
      reviews: Map.of(_reviews),
      graph: _versions[_versions.length],
    ),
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

  @override
  Future<void> reviewDraft(String topicId, PilotReviewRequest request) async {
    reviewAttempts.add(request);
    if (_reviewRequests.contains(request.id)) return;
    if (request.baseVersion != _versions.length) {
      throw const PilotException(
        'The map changed. Refresh and review the draft against the new version.',
        refreshReview: true,
      );
    }
    final review = PilotReview(
      draftId: request.draftId,
      reviewerId: 'steward-id',
      baseVersion: request.baseVersion,
      decision: request.decision,
      rationale: request.rationale,
      createdAt: DateTime(2026),
    );
    _reviews[request.draftId] = review;
    _reviewRequests.add(request.id);
    if (request.decision == PilotReviewDecision.accept) {
      final version = _versions.length + 1;
      _versions[version] = PilotGraph(
        version: version,
        review: review,
        factors: [
          (
            id: 'traffic',
            draftId: request.draftId,
            label: 'Traffic volume',
            definition: 'Cars per hour',
            sourceIds: _drafts[request.draftId]?.request.sources ?? [],
          ),
          (
            id: 'queue',
            draftId: request.draftId,
            label: 'Queue length',
            definition: 'Number of cars waiting',
            sourceIds: _drafts[request.draftId]?.request.sources ?? [],
          ),
        ],
        links: [
          (
            id: 'traffic-to-queue',
            sourceId: 'traffic',
            targetId: 'queue',
            draftId: request.draftId,
            polarity: '+',
            rationale: 'Cars take up road space.',
            uncertainty: 'Observed at pickup time.',
            sourceIds: _drafts[request.draftId]?.request.sources ?? [],
          ),
        ],
      );
    }
    if (loseReviewResponse) {
      loseReviewResponse = false;
      throw TimeoutException('Simulated lost review response');
    }
  }

  @override
  Future<PilotMapVersion> graphVersion(String topicId, int version) async =>
      (graph: _versions[version]!, sources: _posts);
}

Future<void> _logIn(WidgetTester tester, String email) async {
  await tester.enterText(find.byType(TextField).at(0), email);
  await tester.enterText(find.byType(TextField).at(1), 'synthetic-password');
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle();
}

Future<void> _openReview(WidgetTester tester, _Pilot backend) async {
  addTearDown(backend._accounts.close);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await backend.post('shared', (
    id: 'original-post',
    kind: 'Answer',
    body: 'More cars lengthen the queue.',
  ));
  await backend.draft('shared', (
    id: 'review-draft',
    sources: ['original-post'],
  ));
  await tester.pumpWidget(PilotApp(backend: backend));
  await _logIn(tester, 'one@example.com');
  await tester.tap(find.text('Shared pilot topic'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Review'));
  await tester.pumpAndSettle();
}

Future<void> _confirmReview(WidgetTester tester, String action) async {
  final button = find.widgetWithText(OutlinedButton, action);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byType(TextFormField),
    'Review grounded in the cited post.',
  );
  await tester.tap(find.text('Confirm review'));
  await tester.pumpAndSettle();
}

void main() {
  test('A feedback loop requires a closed directed path', () async {
    final backend = _Pilot();
    addTearDown(backend._accounts.close);
    await backend.reviewDraft('shared', (
      id: 'loop-test',
      draftId: 'loop-draft',
      baseVersion: 0,
      decision: PilotReviewDecision.accept,
      rationale: 'Review a single directed relationship.',
    ));
    final (:graph, :sources) = await backend.graphVersion('shared', 1);
    expect(graph.hasFeedbackLoop, isFalse);
    expect(sources, isEmpty);

    final forward = graph.links.single;
    final withReturnLink = PilotGraph(
      version: graph.version,
      review: graph.review,
      factors: graph.factors,
      links: [
        forward,
        (
          id: 'return-link',
          sourceId: forward.targetId,
          targetId: forward.sourceId,
          draftId: forward.draftId,
          polarity: '-',
          rationale: 'The effect feeds back to the original factor.',
          uncertainty: forward.uncertainty,
          sourceIds: forward.sourceIds,
        ),
      ],
    );
    expect(withReturnLink.hasFeedbackLoop, isTrue);
  });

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

  testWidgets(
    'Steward confirms publication and safely retries a lost review response',
    (tester) async {
      final backend = _Pilot()..loseReviewResponse = true;
      await _openReview(tester, backend);
      expect(find.textContaining('Base version 0'), findsOneWidget);
      await tester.tap(find.text('Source 1'));
      await tester.pumpAndSettle();
      expect(find.text('Post ID original-post'), findsOneWidget);
      await tester.tap(find.text('Living Map'));
      await tester.pumpAndSettle();
      expect(find.text('No map has been published yet.'), findsOneWidget);
      expect(find.text('Traffic volume'), findsNothing);
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();

      final accept = find.widgetWithText(OutlinedButton, 'Accept & publish');
      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm review'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a rationale of 1–2,000 characters.'),
        findsOneWidget,
      );
      expect(backend.reviewAttempts, isEmpty);
      await tester.enterText(
        find.byType(TextFormField),
        'Review grounded in the cited post.',
      );
      await tester.tap(find.text('Confirm review'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry same review'));
      await tester.pumpAndSettle();
      expect(backend.reviewAttempts, hasLength(2));
      expect(backend.reviewAttempts[0], backend.reviewAttempts[1]);

      await tester.tap(find.text('Living Map'));
      await tester.pumpAndSettle();
      expect(find.text('Living Map · Version 1'), findsOneWidget);
      expect(find.text('Causal map · No feedback loop yet'), findsOneWidget);
      expect(find.text('Traffic volume → Queue length'), findsOneWidget);
      expect(find.text('Same direction (+)'), findsOneWidget);
    },
  );

  testWidgets(
    'Stale review refreshes its base and a rejection leaves history available',
    (tester) async {
      final backend = _Pilot();
      await _openReview(tester, backend);
      for (final version in [0, 1]) {
        await backend.reviewDraft('shared', (
          id: 'other-$version',
          draftId: 'other-$version',
          baseVersion: version,
          decision: PilotReviewDecision.accept,
          rationale: 'Another steward published.',
        ));
      }
      await _confirmReview(tester, 'Accept & publish');
      expect(find.textContaining('The map changed.'), findsOneWidget);
      await tester.tap(find.text('Refresh & review'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Base version 2'), findsOneWidget);
      expect(find.text('Traffic volume'), findsOneWidget);
      await _confirmReview(tester, 'Reject draft');
      expect(backend.reviewAttempts.last.baseVersion, 2);
      expect(find.text('Rejected'), findsOneWidget);
      await tester.tap(find.text('Living Map'));
      await tester.pumpAndSettle();
      expect(find.text('Living Map · Version 2'), findsOneWidget);
      await tester.tap(find.text('Previous version'));
      await tester.pumpAndSettle();
      expect(find.text('Living Map · Version 1'), findsOneWidget);
      await tester.tap(find.text('Next version'));
      await tester.pumpAndSettle();
      expect(find.text('Living Map · Version 2'), findsOneWidget);
    },
  );

  testWidgets(
    'Member can inspect a draft and sources without review controls',
    (tester) async {
      final backend = _Pilot();
      await _openReview(tester, backend);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await _logIn(tester, 'two@example.com');
      await tester.tap(find.text('Shared pilot topic'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Pending review'), findsOneWidget);
      expect(find.text('Accept & publish'), findsNothing);
      expect(find.text('Reject draft'), findsNothing);
      expect(find.text('Request revision'), findsNothing);
      await tester.tap(find.text('Source 1'));
      await tester.pumpAndSettle();
      expect(find.text('Post ID original-post'), findsOneWidget);
    },
  );
}
