import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_language.dart';
import 'backend.dart';
import 'discussion.dart';
import 'pilot_graph.dart';
import 'pilot_profile.dart';
import 'pilot_recovery.dart';

typedef PilotAccount = ({String id, String email});
typedef PilotCreateTopicRequest = ({String id, String title, String context});
typedef PilotPostRequest = ({String id, String kind, String body});
typedef PilotDraftRequest = ({String id, List<String> sources});

final _random = Random.secure();

String pilotRequestId() {
  final bytes = List.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

enum PilotDraftStatus {
  generating('Generating'),
  pendingReview('Pending review'),
  failed('Generation failed');

  const PilotDraftStatus(this.label);
  final String label;

  factory PilotDraftStatus.fromRow(String value) => switch (value) {
    'generating' => generating,
    'pending_review' => pendingReview,
    'failed' => failed,
    _ => throw const FormatException('Unknown proposal status.'),
  };
}

class PilotDraft {
  const PilotDraft({
    required this.id,
    required this.request,
    required this.isMine,
    required this.status,
    required this.items,
    this.model,
    this.modelRevision,
    this.promptVersion,
  });

  final String id;
  final PilotDraftRequest request;
  final bool isMine;
  final PilotDraftStatus status;
  final List<PilotDraftItem> items;
  final String? model;
  final String? modelRevision;
  final String? promptVersion;
}

typedef PilotDraftItem = ({
  String kind,
  String title,
  String? notes,
  List<String> sourceIds,
});
typedef PilotDiscussion = ({
  List<SharedPost> posts,
  List<PilotDraft> drafts,
  Map<String, SharedPost> sources,
  PilotReviewState? review,
});
typedef PilotMapVersion = ({PilotGraph graph, Map<String, SharedPost> sources});
typedef PilotRevisionPage = ({
  List<PilotGraphRevision> proposals,
  Map<String, SharedPost> sources,
});

class PilotException implements Exception {
  const PilotException(
    this.message, {
    this.accessLost = false,
    this.refreshReview = false,
  });

  final String message;
  final bool accessLost;
  final bool refreshReview;
}

abstract interface class PilotBackend {
  PilotAccount? get account;
  Stream<PilotAccount?> get accounts;
  Future<void> signIn(String email, String password);
  Future<void> signOut();
  Future<bool> verifySession();
  PilotRecovery? get recovery;
  bool get onboardingEnabled;
  bool get topicCreationEnabled;
  Future<PilotProfile?> profile();
  Future<PilotProfile> saveProfile(
    String displayName,
    PilotAvatar avatar,
    AppLanguage language,
    String noticeVersion,
  );
  Future<List<DiscussionTopic>> topics();
  Future<DiscussionTopic> createTopic(PilotCreateTopicRequest request);
  Future<PilotDiscussion> discussion(String topicId);
  Future<SharedPost> post(String topicId, PilotPostRequest request);
  Future<PilotDraftStatus> draft(String topicId, PilotDraftRequest request);
  Future<void> reviewDraft(String topicId, PilotReviewRequest request);
  Future<PilotMapVersion> graphVersion(String topicId, int version);
  Future<PilotRevisionPage> revisions(String topicId, {String? before});
  Future<void> proposeRevision(String topicId, PilotRevisionRequest request);
  Future<void> reviewRevision(
    String topicId,
    PilotRevisionReviewRequest request,
  );
}

class SupabasePilotBackend implements PilotBackend {
  SupabasePilotBackend(
    this.client, {
    this.recovery,
    this.onboardingEnabled = false,
    this.topicCreationEnabled = false,
  });

  final SupabaseClient client;
  @override
  final PilotRecovery? recovery;
  @override
  final bool onboardingEnabled;
  @override
  final bool topicCreationEnabled;
  static const _postColumns = 'id,author_id,kind,body,created_at';

  static Future<SupabasePilotBackend> connect() async {
    const url = String.fromEnvironment('SUPABASE_URL');
    const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'https' &&
            !(uri.scheme == 'http' &&
                const {'localhost', '127.0.0.1', '::1'}.contains(uri.host))) ||
        !key.startsWith('sb_publishable_')) {
      throw StateError('Pilot URL and publishable key are required.');
    }
    final previousStorage = SharedPreferencesLocalStorage(
      persistSessionKey: 'ngobrol-pilot-${uri.authority}-session',
    );
    await previousStorage.initialize();
    await previousStorage.removePersistedSession();
    await Supabase.initialize(
      url: url,
      publishableKey: key,
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
      ),
    );
    const recoveryEnabled = bool.fromEnvironment(
      'NGOBROL_ENABLE_PASSWORD_RECOVERY',
    );
    return SupabasePilotBackend(
      Supabase.instance.client,
      recovery: recoveryEnabled ? PilotRecovery(uri, key) : null,
      onboardingEnabled: const bool.fromEnvironment(
        'NGOBROL_ENABLE_PILOT_ONBOARDING',
      ),
      topicCreationEnabled: const bool.fromEnvironment(
        'NGOBROL_ENABLE_PILOT_TOPIC_CREATION',
      ),
    );
  }

  PilotAccount? _account(User? user) =>
      user == null || user.isAnonymous || user.emailConfirmedAt == null
      ? null
      : (id: user.id, email: user.email ?? '');

  @override
  PilotAccount? get account => _account(client.auth.currentSession?.user);

  @override
  Stream<PilotAccount?> get accounts => client.auth.onAuthStateChange
      .handleError(
        (Object _) {},
        test: (error) => error is AuthRetryableFetchException,
      )
      .map((event) => _account(event.session?.user));

  @override
  Future<bool> verifySession() async {
    final session = client.auth.currentSession;
    if (session == null || _account(session.user) == null) return false;
    try {
      if (session.isExpired) await client.auth.refreshSession();
      try {
        return await client.rpc<bool>('pilot_session_active');
      } on PostgrestException catch (error) {
        if (error.code != 'PGRST202' || recovery != null) rethrow;
        // The earlier hosted pilot has the Auth API but not the session RPC.
        return _account((await client.auth.getUser()).user) != null;
      }
    } on AuthException catch (error) {
      if (const {
        'session_not_found',
        'session_expired',
        'refresh_token_not_found',
        'refresh_token_already_used',
        'user_not_found',
        'user_banned',
        'bad_jwt',
      }.contains(error.code))
        return false;
      rethrow;
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await client.auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (error) {
      if (error.code == 'invalid_credentials') {
        throw const PilotException('Check your invited email and password.');
      }
      if (error.code == 'email_not_confirmed') {
        throw const PilotException(
          'Confirm your invited email before signing in.',
        );
      }
      throw const PilotException('Sign-in is unavailable. Try again shortly.');
    }
  }

  @override
  Future<void> signOut() => client.auth.signOut(scope: SignOutScope.local);

  @override
  Future<PilotProfile?> profile() async {
    final row = await client
        .from('pilot_profiles')
        .select('display_name,avatar,language,notice_version,acknowledged_at')
        .maybeSingle();
    return row == null ? null : PilotProfile.fromRow(row);
  }

  @override
  Future<PilotProfile> saveProfile(
    String displayName,
    PilotAvatar avatar,
    AppLanguage language,
    String noticeVersion,
  ) async {
    final row = await client.rpc<Map<String, dynamic>>(
      'save_pilot_profile',
      params: {
        'p_display_name': displayName,
        'p_avatar': avatar.name,
        'p_language': language.code,
        'p_notice_version': noticeVersion,
      },
    );
    return PilotProfile.fromRow(row);
  }

  @override
  Future<List<DiscussionTopic>> topics() async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _topicRows('id,title,context');
    } on PostgrestException catch (error) {
      if (error.code != '42703' && error.code != 'PGRST204') rethrow;
      return (await _topicRows('id,title')).map(_topicFromRow).toList();
    }
    return rows.map(_topicFromRow).toList();
  }

  Future<List<Map<String, dynamic>>> _topicRows(String columns) => client
      .from('pilot_topics')
      .select(columns)
      .order('created_at', ascending: false)
      .order('id');

  DiscussionTopic _topicFromRow(Map<String, dynamic> row) => DiscussionTopic(
    id: row['id'] as String,
    title: row['title'] as String,
    context: row['context'] as String? ?? '',
  );

  @override
  Future<DiscussionTopic> createTopic(PilotCreateTopicRequest request) async {
    final row = await client
        .rpc<Map<String, dynamic>>(
          'create_pilot_topic',
          params: {
            'p_request_id': request.id,
            'p_title': request.title,
            'p_context': request.context,
            'p_visibility': 'private',
          },
        )
        .timeout(const Duration(seconds: 12));
    return _topicFromRow(row);
  }

  @override
  Future<PilotDiscussion> discussion(String topicId) async {
    final userId = account?.id;
    final visible = await client
        .from('pilot_topics')
        .select('id')
        .eq('id', topicId)
        .maybeSingle();
    if (visible == null) {
      throw const PilotException(
        'Topic access is unavailable.',
        accessLost: true,
      );
    }
    final pairs = await Future.wait([
      client
          .from('pilot_posts')
          .select(_postColumns)
          .eq('topic_id', topicId)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(100),
      client
          .from('pilot_ai_drafts')
          .select('id,requested_by,request_id,source_post_ids,status,result')
          .eq('topic_id', topicId)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(20),
    ]);
    final posts = pairs[0].reversed
        .map((row) => SharedPost.fromRow(row, userId))
        .toList();
    final drafts = pairs[1].map((row) => _draft(row, userId)).toList();
    final sources = {for (final post in posts) post.id: post};
    final review = await _reviewState(topicId, drafts);
    await _loadSources(topicId, userId, sources, [
      for (final draft in drafts) ...draft.request.sources,
      for (final proposal in review?.revisions ?? const <PilotGraphRevision>[])
        ...proposal.request.sourceIds,
      ...?review?.graph?.sourceIds,
    ]);
    return (posts: posts, drafts: drafts, sources: sources, review: review);
  }

  Future<PilotReviewState?> _reviewState(
    String topicId,
    List<PilotDraft> drafts,
  ) async {
    try {
      final row = await client.rpc<Map<String, dynamic>?>(
        'read_pilot_graph_review',
        params: {
          'p_topic_id': topicId,
          'p_draft_ids': drafts.map((draft) => draft.id).toList(),
        },
      );
      if (row == null) {
        throw const PilotException(
          'Topic access is unavailable.',
          accessLost: true,
        );
      }
      return PilotReviewState.fromRow(
        row,
        revisions: row['supports_revisions'] == true
            ? await _revisions(topicId)
            : const [],
      );
    } on PostgrestException catch (error) {
      // Older pilot installations can still use Talk and inspect AI drafts.
      if (error.code == 'PGRST202') return null;
      rethrow;
    }
  }

  Future<void> _loadSources(
    String topicId,
    String? userId,
    Map<String, SharedPost> sources,
    Iterable<String> ids,
  ) async {
    final missing = ids.toSet().difference(sources.keys.toSet()).toList();
    const batchSize = 100;
    for (var offset = 0; offset < missing.length; offset += batchSize) {
      final rows = await client
          .from('pilot_posts')
          .select(_postColumns)
          .eq('topic_id', topicId)
          .inFilter('id', missing.skip(offset).take(batchSize).toList());
      for (final row in rows) {
        final post = SharedPost.fromRow(row, userId);
        sources[post.id] = post;
      }
    }
  }

  @override
  Future<PilotMapVersion> graphVersion(String topicId, int version) async {
    final userId = account?.id;
    Map<String, dynamic>? row;
    try {
      row = await client.rpc<Map<String, dynamic>?>(
        'read_pilot_graph_version',
        params: {'p_topic_id': topicId, 'p_version': version},
      );
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202') rethrow;
      row = await client
          .from('pilot_graph_versions')
          .select('version,factors,links,review:pilot_draft_reviews!inner(*)')
          .eq('topic_id', topicId)
          .eq('version', version)
          .maybeSingle();
    }
    if (row == null) {
      throw const PilotException('This map version is unavailable.');
    }
    final graph = PilotGraph.fromRow(row);
    final sources = <String, SharedPost>{};
    await _loadSources(topicId, userId, sources, graph.sourceIds);
    return (graph: graph, sources: sources);
  }

  Future<List<PilotGraphRevision>> _revisions(
    String topicId, {
    String? before,
  }) async {
    final rows = await client.rpc<List<dynamic>>(
      'read_pilot_revisions',
      params: {'p_topic_id': topicId, 'p_before': before},
    );
    return rows.cast<Map>().map(PilotGraphRevision.fromRow).toList();
  }

  @override
  Future<PilotRevisionPage> revisions(String topicId, {String? before}) async {
    final proposals = await _revisions(topicId, before: before);
    final sources = <String, SharedPost>{};
    await _loadSources(topicId, account?.id, sources, [
      for (final proposal in proposals) ...proposal.request.sourceIds,
    ]);
    return (proposals: proposals, sources: sources);
  }

  @override
  Future<void> proposeRevision(String topicId, PilotRevisionRequest request) =>
      _writeRevision('create_pilot_revision', {
        'p_topic_id': topicId,
        'p_request_id': request.id,
        'p_base_version': request.baseVersion,
        'p_kind': request.targetVersion == null ? 'edit' : 'reverse',
        'p_operations': request.targetVersion == null
            ? request.operations.map((operation) => operation.toJson()).toList()
            : null,
        'p_target_version': request.targetVersion,
        'p_rationale': request.rationale,
        'p_source_post_ids': request.sourceIds,
      });

  @override
  Future<void> reviewRevision(
    String topicId,
    PilotRevisionReviewRequest request,
  ) => _writeRevision('review_pilot_revision', {
    'p_topic_id': topicId,
    'p_proposal_id': request.proposalId,
    'p_request_id': request.id,
    'p_base_version': request.baseVersion,
    'p_decision': request.decision.value,
    'p_rationale': request.rationale,
  });

  Future<void> _writeRevision(String rpc, Map<String, dynamic> params) async {
    try {
      await client.rpc<Map<String, dynamic>>(rpc, params: params);
    } on PostgrestException catch (error) {
      if (error.code == '42501' || error.code == 'PT409') {
        throw PilotException(switch (error.message) {
          'stale_graph_version' =>
            'The map changed. Refresh and start a new proposal against the latest version.',
          'revision_already_reviewed' =>
            'A review is already saved for this proposal.',
          'revision_request_conflict' || 'review_request_conflict' =>
            'This request ID belongs to a different change.',
          _ => 'Your topic or review access changed. Refresh this topic.',
        }, refreshReview: true);
      }
      if (error.code == 'PT422') {
        throw PilotException(switch (error.message) {
          'factor_label_conflict' => 'Choose distinct factor names.',
          'revision_sources_unavailable' =>
            'Select up to six available source posts from this topic.',
          'incident_links_require_removal' =>
            'Include every relationship connected to the removed factor.',
          'empty_revision' => 'Choose a change that affects the map.',
          _ => 'The proposal or review could not be validated.',
        });
      }
      rethrow;
    }
  }

  @override
  Future<void> reviewDraft(String topicId, PilotReviewRequest request) async {
    try {
      await client.rpc<Map<String, dynamic>>(
        'review_pilot_draft',
        params: {
          'p_topic_id': topicId,
          'p_draft_id': request.draftId,
          'p_base_version': request.baseVersion,
          'p_request_id': request.id,
          'p_decision': request.decision.value,
          'p_rationale': request.rationale,
        },
      );
    } on PostgrestException catch (error) {
      if (error.code == '42501' || error.code == 'PT409') {
        throw PilotException(switch (error.message) {
          'stale_graph_version' =>
            'The map changed. Refresh and review the draft against the new version.',
          'draft_already_reviewed' =>
            'Another review is already saved for this draft.',
          'review_request_conflict' =>
            'This request ID belongs to a different review.',
          _ => 'Steward access is required to review this draft.',
        }, refreshReview: true);
      }
      if (error.code == 'PT422') {
        throw PilotException(switch (error.message) {
          'factor_label_conflict' =>
            'A factor label conflicts with the map or another factor in this draft.',
          'draft_sources_unavailable' =>
            'One or more of the draft’s original sources are unavailable.',
          'invalid_draft_graph' =>
            'The proposed factors or relationships could not be validated.',
          _ => 'This review or draft is unavailable.',
        });
      }
      rethrow;
    }
  }

  @override
  Future<SharedPost> post(String topicId, PilotPostRequest request) async {
    final userId = account?.id;
    try {
      final row = await client.rpc<Map<String, dynamic>>(
        'create_pilot_post',
        params: {
          'p_topic_id': topicId,
          'p_request_id': request.id,
          'p_kind': request.kind,
          'p_body': request.body,
        },
      );
      return SharedPost.fromRow(row, userId);
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const PilotException(
          'Topic access is unavailable.',
          accessLost: true,
        );
      }
      rethrow;
    }
  }

  @override
  Future<PilotDraftStatus> draft(
    String topicId,
    PilotDraftRequest request,
  ) async {
    try {
      final response = await client.functions.invoke(
        'pilot-ai-draft',
        body: {
          'topic_id': topicId,
          'request_id': request.id,
          'source_post_ids': request.sources,
        },
      );
      return PilotDraftStatus.fromRow(
        (response.data as Map)['status'] as String,
      );
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['status'] == 'failed')
        return PilotDraftStatus.failed;
      throw switch (error.status) {
        401 || 403 => const PilotException(
          'Your session could not be verified. Sign in again.',
        ),
        404 => const PilotException(
          'Topic access is unavailable.',
          accessLost: true,
        ),
        422 => const PilotException(
          'Select posts that are available in this topic.',
        ),
        429 => const PilotException(
          'Wait a minute before requesting another draft.',
        ),
        _ => const PilotException(
          'AI is unavailable. Retry this request shortly.',
        ),
      };
    }
  }

  PilotDraft _draft(Map<String, dynamic> row, String? userId) {
    final metadata = row['result'] as Map?;
    final result = metadata?['draft'] as Map?;
    List<Map> section(String key) =>
        ((result?[key] as List?) ?? []).cast<Map>();
    List<String> ids(Map item) =>
        (item['source_post_ids'] as List).cast<String>();
    return PilotDraft(
      id: row['id'] as String,
      request: (id: row['request_id'] as String, sources: ids(row)),
      isMine: row['requested_by'] == userId,
      status: PilotDraftStatus.fromRow(row['status'] as String),
      model: metadata?['model'] as String?,
      modelRevision: metadata?['model_revision'] as String?,
      promptVersion: metadata?['prompt_version'] as String?,
      items: [
        for (final factor in section('factors'))
          (
            kind: 'Factor',
            title: factor['label'] as String,
            notes: factor['definition'] as String,
            sourceIds: ids(factor),
          ),
        for (final link in section('links'))
          (
            kind: link['polarity'] == '+'
                ? 'Same direction (+)'
                : 'Opposite direction (−)',
            title: '${link['source']} → ${link['target']}',
            notes:
                "${link['rationale']}\n\nUncertainty\n${link['uncertainty']}",
            sourceIds: ids(link),
          ),
        for (final question in section('questions'))
          (
            kind: 'Question',
            title: question['question'] as String,
            notes: null,
            sourceIds: ids(question),
          ),
      ],
    );
  }
}
