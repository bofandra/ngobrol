import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngobrol/app_language.dart';
import 'package:ngobrol/backend.dart';
import 'package:ngobrol/discussion.dart';
import 'package:ngobrol/pilot_app.dart';
import 'package:ngobrol/pilot_backend.dart';
import 'package:ngobrol/pilot_graph.dart';
import 'package:ngobrol/pilot_profile.dart';
import 'package:ngobrol/pilot_recovery.dart';
import 'package:ngobrol/pilot_revision.dart';

class _Pilot implements PilotBackend {
  @override
  PilotRecovery? recovery;
  bool sessionValid = true;

  @override
  Future<bool> verifySession() async => sessionValid;

  @override
  bool onboardingEnabled = false;
  int topicsRead = 0;
  @override
  bool topicCreationEnabled = false;
  bool loseTopicResponse = false;
  final topicAttempts = <PilotCreateTopicRequest>[];
  final createdTopics = <String, Map<String, DiscussionTopic>>{};

  @override
  Future<DiscussionTopic> createTopic(PilotCreateTopicRequest request) async {
    topicAttempts.add(request);
    final byRequest = createdTopics.putIfAbsent(account!.id, () => {});
    final topic = byRequest.putIfAbsent(
      request.id,
      () => DiscussionTopic(
        id: 'new-topic',
        title: request.title,
        context: request.context,
      ),
    );
    if (loseTopicResponse) {
      loseTopicResponse = false;
      throw TimeoutException('Simulated lost topic response');
    }
    return topic;
  }

  final profiles = <String, PilotProfile>{};

  @override
  Future<PilotProfile?> profile() async => profiles[account?.id];

  @override
  Future<PilotProfile> saveProfile(
    String displayName,
    PilotAvatar avatar,
    AppLanguage language,
    String noticeVersion,
  ) async {
    return profiles[account!.id] = PilotProfile(
      displayName: displayName,
      avatar: avatar,
      language: language,
      noticeVersion: noticeVersion,
      acknowledgedAt:
          profiles[account?.id]?.acknowledgedAt ?? DateTime.utc(2026, 12, 2),
    );
  }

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
  bool supportsRevisions = false;
  bool loseProposalResponse = false;
  bool loseRevisionReviewResponse = false;
  final proposalAttempts = <PilotRevisionRequest>[];
  final revisionReviewAttempts = <PilotRevisionReviewRequest>[];
  final _proposals = <String, PilotGraphRevision>{};
  final _revisionReviewRequests = <String>{};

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
  Future<List<DiscussionTopic>> topics() async {
    topicsRead++;
    return [
      ...?createdTopics[account?.id]?.values,
      const DiscussionTopic(id: 'shared', title: 'Shared pilot topic'),
      if (account?.id == 'one@example.com')
        const DiscussionTopic(id: 'private', title: 'Private pilot topic'),
    ];
  }

  @override
  Future<PilotDiscussion> discussion(String topicId) async => (
    posts: _posts.values.toList(),
    drafts: _drafts.values.toList(),
    sources: _posts,
    review: PilotReviewState(
      isSteward: account?.email == 'one@example.com',
      reviews: Map.of(_reviews),
      graph: _versions[_versions.length],
      supportsRevisions: supportsRevisions,
      revisions: _proposals.values.toList().reversed.toList(),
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

  @override
  Future<PilotRevisionPage> revisions(String topicId, {String? before}) async =>
      (proposals: const <PilotGraphRevision>[], sources: _posts);

  @override
  Future<void> proposeRevision(
    String topicId,
    PilotRevisionRequest request,
  ) async {
    proposalAttempts.add(request);
    _proposals.putIfAbsent(
      request.id,
      () => PilotGraphRevision(
        id: request.id,
        authorId: account!.id,
        request: request,
        review: null,
      ),
    );
    if (loseProposalResponse) {
      loseProposalResponse = false;
      throw TimeoutException('Simulated lost proposal response');
    }
  }

  @override
  Future<void> reviewRevision(
    String topicId,
    PilotRevisionReviewRequest request,
  ) async {
    revisionReviewAttempts.add(request);
    if (!_revisionReviewRequests.add(request.id)) return;
    final proposal = _proposals[request.proposalId]!;
    final review = PilotReview(
      proposalId: proposal.id,
      reviewerId: account!.id,
      baseVersion: request.baseVersion,
      decision: request.decision,
      rationale: request.rationale,
      createdAt: DateTime(2026),
    );
    final reviewed = PilotGraphRevision(
      id: proposal.id,
      authorId: proposal.authorId,
      request: proposal.request,
      review: review,
    );
    _proposals[proposal.id] = reviewed;
    if (request.decision == PilotReviewDecision.accept) {
      final base = _versions[request.baseVersion]!;
      final preview = switch (proposal.request.targetVersion) {
        null => PilotRevisionPreview.edit(
          base,
          base.version,
          proposal.request.operations,
        ),
        final target => PilotRevisionPreview.reverse(
          base,
          base.version,
          _versions[target]!,
        ),
      };
      _versions[base.version + 1] = PilotGraph(
        version: base.version + 1,
        review: review,
        revision: reviewed,
        factors: preview.factors,
        links: preview.links,
      );
    }
    if (loseRevisionReviewResponse) {
      loseRevisionReviewResponse = false;
      throw TimeoutException('Simulated lost proposal review response');
    }
  }
}

class _Recovery implements PilotRecovery {
  String? requestedFor;
  String? updatedEmail;

  @override
  Future<void> sendCode(String email) async {
    requestedFor = email;
  }

  @override
  Future<void> resetPassword(String email, String code, String password) async {
    if (code != '123456') {
      throw const PilotRecoveryException(PilotRecoveryIssue.invalidCode);
    }
    updatedEmail = email;
  }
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
  testWidgets(
    'Map proposal previews, retries and restores an older version at mobile width',
    (tester) async {
      final backend = _Pilot()
        ..supportsRevisions = true
        ..loseProposalResponse = true
        ..loseRevisionReviewResponse = true;
      await _openReview(tester, backend);
      await _confirmReview(tester, 'Accept & publish');
      await tester.tap(find.text('Living Map'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suggest change'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Traffic volume'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Factor name'),
        'School traffic',
      );
      await tester.tap(find.text('Queue edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Proposal rationale'),
        'Clarify which traffic we count',
      );
      final source = find.widgetWithText(
        CheckboxListTile,
        'More cars lengthen the queue.',
      );
      await tester.ensureVisible(source);
      await tester.tap(source);
      await tester.pumpAndSettle();
      final preview = find.text('Preview changes');
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(find.textContaining('Before\nTraffic volume'), findsWidgets);
      expect(find.textContaining('After\nSchool traffic'), findsWidgets);
      await tester.tap(find.text('Submit for review'));
      await tester.pumpAndSettle();
      expect(find.text('Living Map · Version 1'), findsOneWidget);
      await tester.tap(find.text('Retry same proposal'));
      await tester.pumpAndSettle();
      expect(backend.proposalAttempts, hasLength(2));
      expect(backend.proposalAttempts[0], backend.proposalAttempts[1]);

      await tester.tap(
        find.widgetWithText(ListTile, 'Clarify which traffic we count'),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Author ID'), findsOneWidget);
      await _confirmReview(tester, 'Accept & publish');
      await tester.tap(find.text('Retry same proposal review'));
      await tester.pumpAndSettle();
      expect(backend.revisionReviewAttempts, hasLength(2));
      expect(
        backend.revisionReviewAttempts[0],
        backend.revisionReviewAttempts[1],
      );

      await tester.tap(find.text('Living Map'));
      await tester.pumpAndSettle();
      expect(find.text('Living Map · Version 2'), findsOneWidget);
      expect(find.text('Member revision'), findsOneWidget);
      await tester.tap(find.text('Previous version'));
      await tester.pumpAndSettle();
      expect(find.text('Reviewed AI draft'), findsOneWidget);
      await tester.tap(find.text('Suggest restoring this version'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Proposal rationale'),
        'Restore the earlier hypothesis',
      );
      await tester.ensureVisible(source);
      await tester.tap(source);
      await tester.pumpAndSettle();
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Restore version 1. Later changes'),
        findsOneWidget,
      );
      await tester.tap(find.text('Submit for review'));
      await tester.pumpAndSettle();
      expect(backend.proposalAttempts.last.targetVersion, 1);
      expect(backend.proposalAttempts.last.baseVersion, 2);
      expect(tester.takeException(), isNull);
    },
  );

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
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Invite-only pilot'), findsOneWidget);
      expect(find.text('one@example.com'), findsNothing);
      expect(find.textContaining('XP'), findsNothing);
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

  testWidgets('Losing the pilot session closes an open steward review', (
    tester,
  ) async {
    final backend = _Pilot();
    await _openReview(tester, backend);
    final accept = find.widgetWithText(OutlinedButton, 'Accept & publish');
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField),
      'An unfinished steward rationale',
    );
    expect(find.text('An unfinished steward rationale'), findsOneWidget);

    await backend.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('An unfinished steward rationale'), findsNothing);

    await _logIn(tester, 'two@example.com');
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Shared pilot topic'), findsOneWidget);
    expect(find.text('Private pilot topic'), findsNothing);
    expect(find.text('Confirm review'), findsNothing);
    expect(backend.reviewAttempts, isEmpty);
  });

  testWidgets('Revoked session closes review when the app resumes', (
    tester,
  ) async {
    final backend = _Pilot();
    await _openReview(tester, backend);
    final accept = find.widgetWithText(OutlinedButton, 'Accept & publish');
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    backend.sessionValid = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Your pilot session ended'), findsOneWidget);
    await tester.tap(find.text('Sign in again'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets(
    'Recovery handles an invalid code and returns to signed-out form',
    (tester) async {
      final recovery = _Recovery();
      final backend = _Pilot()..recovery = recovery;
      addTearDown(backend._accounts.close);
      await tester.pumpWidget(PilotApp(backend: backend));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'one@example.com');
      await tester.tap(find.text('Send code'));
      await tester.pumpAndSettle();
      expect(recovery.requestedFor, 'one@example.com');

      final fields = find.byType(TextField);
      const password = 'New example passphrase';
      await tester.enterText(fields.at(1), '999999');
      await tester.enterText(fields.at(2), password);
      await tester.enterText(fields.at(3), password);
      final submit = find.text('Set password');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('That code is invalid or expired'),
        findsOneWidget,
      );
      expect(backend.account, isNull);
      await tester.enterText(fields.at(1), '123456');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(recovery.updatedEmail, 'one@example.com');
      expect(
        find.text('Password updated. Sign in with your new password.'),
        findsOneWidget,
      );
      expect(backend.account, isNull);
    },
  );

  testWidgets(
    'Onboarding saves private profile and language after acknowledgement',
    (tester) async {
      final backend = _Pilot()..onboardingEnabled = true;
      addTearDown(backend._accounts.close);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(PilotApp(backend: backend));
      await _logIn(tester, 'one@example.com');
      expect(find.text('Set up your pilot profile'), findsOneWidget);
      expect(backend.topicsRead, 0);
      expect(find.text('Shared pilot topic'), findsNothing);

      await tester.tap(find.byType(DropdownButtonFormField<AppLanguage>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bahasa Indonesia').last);
      await tester.pumpAndSettle();
      expect(find.text('Siapkan profil pilot'), findsOneWidget);

      Future<void> tapVisible(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      final name = find.byType(TextFormField);
      await tester.enterText(name, 'sample@example.com');
      await tapVisible('Mulai menjelajah');
      expect(find.textContaining('Hindari detail kontak'), findsOneWidget);
      expect(backend.profiles, isEmpty);

      await tester.ensureVisible(name);
      await tester.enterText(name, 'Dara Leaf');
      await tapVisible('Daun');
      await tapVisible('Mulai menjelajah');
      expect(find.textContaining('Baca dan centang'), findsOneWidget);
      expect(backend.topicsRead, 0);
      await tapVisible('Saya sudah membaca pemberitahuan dan aturan pilot.');
      await tapVisible('Mulai menjelajah');

      expect(find.text('Jelajahi'), findsOneWidget);
      expect(find.text('Shared pilot topic'), findsOneWidget);
      await tapVisible('Profil');
      expect(find.text('Dara Leaf'), findsOneWidget);
      expect(find.text('one@example.com'), findsNothing);
      expect(backend.profiles.values.single.avatar, PilotAvatar.leaf);
      expect(backend.profiles.values.single.noticeVersion, pilotNoticeVersion);
      await tapVisible('Privasi dan aturan pilot');
      expect(find.text('Draf pemberitahuan pilot · versi 1'), findsOneWidget);
      await tapVisible('Tutup');

      await tapVisible('Ubah profil');
      await tester.enterText(find.byType(TextFormField), 'Jati Leaf');
      await tapVisible('Simpan profil');
      expect(find.text('Jati Leaf'), findsOneWidget);

      await tapVisible('Keluar');
      await _logIn(tester, 'one@example.com');
      expect(find.text('Jelajahi'), findsOneWidget);
      await tapVisible('Profil');
      expect(find.text('Jati Leaf'), findsOneWidget);
      expect(find.text('Siapkan profil pilot'), findsNothing);
    },
  );

  testWidgets('An older pilot notice requires acknowledgement again', (
    tester,
  ) async {
    final backend = _Pilot()..onboardingEnabled = true;
    backend.profiles['one@example.com'] = PilotProfile(
      displayName: 'Dara Leaf',
      avatar: PilotAvatar.leaf,
      language: AppLanguage.english,
      noticeVersion: 'old-draft',
      acknowledgedAt: DateTime.utc(2026, 12, 1),
    );
    addTearDown(backend._accounts.close);
    await tester.pumpWidget(PilotApp(backend: backend));
    await _logIn(tester, 'one@example.com');
    expect(find.text('Set up your pilot profile'), findsOneWidget);
    expect(find.text('Dara Leaf'), findsOneWidget);
    expect(backend.topicsRead, 0);
  });

  testWidgets(
    'Private topic retries the same request and opens Talk with context',
    (tester) async {
      final backend = _Pilot()
        ..onboardingEnabled = true
        ..topicCreationEnabled = true
        ..loseTopicResponse = true;
      backend.profiles['one@example.com'] = PilotProfile(
        displayName: 'Dara Leaf',
        avatar: PilotAvatar.leaf,
        language: AppLanguage.english,
        noticeVersion: pilotNoticeVersion,
        acknowledgedAt: DateTime.utc(2026, 12, 2),
      );
      addTearDown(backend._accounts.close);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(PilotApp(backend: backend));
      await _logIn(tester, 'one@example.com');
      await tester.tap(find.text('Create new topic'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Only topic members'), findsOneWidget);

      final submit = find.text('Create private topic');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text('Use 10–120 characters for your question.'),
        findsOneWidget,
      );
      expect(backend.topicAttempts, isEmpty);

      const question = 'How can neighbors share useful seeds?';
      const topicContext = 'Compare shared gardens and seed swaps.';
      final fields = find.byType(TextFormField);
      await tester.ensureVisible(fields.first);
      await tester.enterText(fields.first, '  $question  ');
      await tester.ensureVisible(fields.last);
      await tester.enterText(fields.last, topicContext);
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not confirm topic creation'),
        findsOneWidget,
      );
      expect(backend.topicAttempts, hasLength(1));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(backend.topicAttempts, hasLength(2));
      expect(backend.topicAttempts.first, backend.topicAttempts.last);
      expect(backend.createdTopics.values.single, hasLength(1));
      expect(find.text(question), findsOneWidget);
      expect(find.text('Talk'), findsOneWidget);
      expect(find.text(topicContext), findsOneWidget);
      expect(find.textContaining('XP'), findsNothing);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text(question), findsOneWidget);
      expect(backend.topicsRead, greaterThan(1));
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
      await tester.tap(find.text('Profile'));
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
