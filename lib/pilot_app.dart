import 'package:flutter/material.dart';

import 'app_language.dart';
import 'app_shell.dart';
import 'backend.dart';
import 'discussion.dart';
import 'pilot_auth_view.dart';
import 'pilot_backend.dart';
import 'pilot_graph.dart';
import 'pilot_profile.dart';
import 'pilot_profile_view.dart';
import 'pilot_review.dart';
import 'pilot_revision.dart';
import 'pilot_revision_view.dart';
import 'playtest_forms.dart';
import 'playtest_theme.dart';

class PilotApp extends StatelessWidget {
  const PilotApp({super.key, required this.backend});

  final PilotBackend? backend;

  @override
  Widget build(BuildContext context) {
    final pilot = backend;
    if (pilot == null) {
      return NgobrolMaterialApp(
        home: Scaffold(
          appBar: ngobrolAppBar(mode: PlayMode.pilot),
          body: const Center(
            child: Text('Configure Supabase to open the pilot.'),
          ),
        ),
      );
    }
    return StreamBuilder<PilotAccount?>(
      stream: pilot.accounts,
      initialData: pilot.account,
      builder: (context, snapshot) {
        final account = snapshot.data;
        return account == null
            ? NgobrolMaterialApp(home: PilotSignIn(backend: pilot))
            : PilotSessionGate(
                key: ValueKey(account.id),
                backend: pilot,
                homeBuilder: (setLanguage) =>
                    _Topics(backend: pilot, onLanguageChanged: setLanguage),
              );
      },
    );
  }
}

class _Topics extends StatefulWidget {
  const _Topics({required this.backend, required this.onLanguageChanged});

  final PilotBackend backend;
  final ValueChanged<AppLanguage> onLanguageChanged;

  @override
  State<_Topics> createState() => _TopicsState();
}

class _TopicsState extends State<_Topics> {
  late Future<List<DiscussionTopic>> _topics = widget.backend.topics();
  DiscussionTopic? _topic;
  var _destination = HomeDestination.discover;
  bool _signingOut = false;
  PilotProfile? _playerProfile;
  bool _loadingProfile = false;
  bool _profileFailed = false;
  bool _refreshOnRoomClose = false;

  @override
  void initState() {
    super.initState();
    if (widget.backend.onboardingEnabled) _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loadingProfile = true;
      _profileFailed = false;
    });
    try {
      final profile = await widget.backend.profile();
      if (!mounted) return;
      if (profile != null) _setProfile(profile);
    } catch (_) {
      if (mounted) setState(() => _profileFailed = true);
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  void _setProfile(PilotProfile profile) {
    setState(() => _playerProfile = profile);
    widget.onLanguageChanged(profile.language);
  }

  Future<void> _editProfile(PilotProfile profile) async {
    final saved = await Navigator.of(context).push<PilotProfile>(
      MaterialPageRoute(
        builder: (context) => PilotProfileForm(
          backend: widget.backend,
          profile: profile,
          onSaved: (updated) => Navigator.of(context).pop(updated),
        ),
      ),
    );
    if (mounted && saved != null) _setProfile(saved);
  }

  Future<void> _createTopic() async {
    PilotCreateTopicRequest? pending;
    final topic = await Navigator.of(context).push<DiscussionTopic>(
      MaterialPageRoute(
        builder: (_) => CreateTopicScreen(
          createPilotTopic: (title, context) {
            final previous = pending;
            final request =
                previous != null &&
                    previous.title == title &&
                    previous.context == context
                ? previous
                : (id: pilotRequestId(), title: title, context: context);
            pending = request;
            return widget.backend.createTopic(request);
          },
        ),
      ),
    );
    if (!mounted || topic == null) return;
    setState(() {
      _topic = topic;
      _refreshOnRoomClose = true;
    });
  }

  void _refresh() => setState(() => _topics = widget.backend.topics());

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      await widget.backend.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLanguage.of(context).text(
                'Could not sign out. Try again.',
                'Belum bisa keluar. Coba lagi.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = AppLanguage.of(context);
    final profile = _playerProfile;
    if (widget.backend.onboardingEnabled) {
      if (_loadingProfile || _profileFailed) {
        return Scaffold(
          appBar: ngobrolAppBar(mode: PlayMode.pilot, language: language),
          body: Center(
            child: _loadingProfile
                ? CircularProgressIndicator(
                    semanticsLabel: language.text(
                      'Loading profile',
                      'Memuat profil',
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(16),
                    child: GamePanel(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Notice(
                            language.text(
                              'Could not load your profile.',
                              'Profil belum bisa dimuat.',
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _loadProfile,
                            child: Text(
                              language.text('Try again', 'Coba lagi'),
                            ),
                          ),
                          TextButton(
                            onPressed: _signingOut ? null : _signOut,
                            child: Text(language.text('Sign out', 'Keluar')),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        );
      }
      if (profile == null || profile.needsAcknowledgement) {
        return PilotProfileForm(
          backend: widget.backend,
          profile: profile,
          defaultLanguage: language,
          onSaved: _setProfile,
          onSignOut: _signOut,
        );
      }
    }
    if (_topic case final topic?) {
      void close() => setState(() {
        _topic = null;
        if (_refreshOnRoomClose) {
          _refreshOnRoomClose = false;
          _topics = widget.backend.topics();
        }
      });
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) close();
        },
        child: _Room(
          key: ValueKey(topic.id),
          topic: topic,
          backend: widget.backend,
          onBack: close,
        ),
      );
    }
    return NgobrolHome(
      mode: PlayMode.pilot,
      destination: _destination,
      onDestinationChanged: (value) => setState(() => _destination = value),
      actions: [
        if (_destination == HomeDestination.discover)
          IconButton(
            onPressed: _refresh,
            tooltip: language.text('Refresh topics', 'Muat ulang topik'),
            icon: const Icon(Icons.refresh),
          ),
      ],
      child: switch (_destination) {
        HomeDestination.discover =>
          widget.backend.topicCreationEnabled && profile != null
              ? Column(
                  children: [
                    Expanded(child: _discover(language)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: _createTopic,
                          label: Text(
                            language.text(
                              'Create new topic',
                              'Buat topik baru',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : _discover(language),
        HomeDestination.profile => _profile(language),
      },
    );
  }

  Widget _discover(AppLanguage language) =>
      FutureBuilder<List<DiscussionTopic>>(
        future: _topics,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: CircularProgressIndicator(
                semanticsLabel: language.text('Loading topics', 'Memuat topik'),
              ),
            );
          }
          if (snapshot.hasError) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Notice(
                  language.text(
                    'Could not load your topics.',
                    'Topik belum bisa dimuat.',
                  ),
                ),
                OutlinedButton(
                  onPressed: _refresh,
                  child: Text(language.text('Try again', 'Coba lagi')),
                ),
              ],
            );
          }
          final topics = snapshot.requireData;
          return ListView(
            key: const PageStorageKey('pilot-discover'),
            padding: const EdgeInsets.all(16),
            children: [
              if (topics.isEmpty)
                GamePanel(
                  child: Text(
                    language.text(
                      'Your account has no topic invitations yet.',
                      'Akunmu belum mendapat undangan topik.',
                    ),
                  ),
                ),
              for (final topic in topics)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GamePanel(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.forum_outlined, color: teal),
                      title: Text(topic.title),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => setState(() => _topic = topic),
                    ),
                  ),
                ),
            ],
          );
        },
      );

  Widget _profile(AppLanguage language) {
    final t = language.text;
    final profile = _playerProfile;
    return ListView(
      key: const PageStorageKey('pilot-profile'),
      padding: const EdgeInsets.all(16),
      children: [
        GamePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (profile == null)
                Text(
                  t('Pilot account', 'Akun pilot'),
                  style: Theme.of(context).textTheme.titleLarge,
                )
              else
                Row(
                  children: [
                    CircleAvatar(child: Icon(pilotAvatarIcon(profile.avatar))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.displayName,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            profile.language.label,
                            style: const TextStyle(color: textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 8),
              Text(
                t(
                  'Discover shows the topics you’ve been invited to.',
                  'Jelajahi menampilkan topik yang mengundangmu.',
                ),
              ),
              if (profile != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => _editProfile(profile),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(t('Edit profile', 'Ubah profil')),
                ),
              ],
            ],
          ),
        ),
        if (profile != null) ...[
          const SizedBox(height: 12),
          GamePanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lightbulb_outline),
                  title: Text(t('How to play', 'Cara bermain')),
                  onTap: () => _showProfileInfo(
                    language,
                    t('How to play', 'Cara bermain'),
                    PilotGuide(language: language),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(
                    t('Privacy and pilot rules', 'Privasi dan aturan pilot'),
                  ),
                  onTap: () => _showProfileInfo(
                    language,
                    t('Privacy and pilot rules', 'Privasi dan aturan pilot'),
                    PilotNotice(language: language),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _signingOut ? null : _signOut,
            icon: const Icon(Icons.logout),
            label: Text(t('Sign out', 'Keluar')),
          ),
        ),
      ],
    );
  }

  void _showProfileInfo(AppLanguage language, String heading, Widget content) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(heading),
        content: content,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(language.text('Close', 'Tutup')),
          ),
        ],
      ),
    );
  }
}

class _Room extends StatefulWidget {
  const _Room({
    required this.topic,
    required this.backend,
    required this.onBack,
    required super.key,
  });

  final DiscussionTopic topic;
  final PilotBackend backend;
  final VoidCallback onBack;

  @override
  State<_Room> createState() => _RoomState();
}

class _RoomState extends State<_Room> {
  final _composer = TextEditingController();
  final _selected = <String>{};
  PilotDiscussion? _discussion;
  PilotPostRequest? _pendingPost;
  PilotDraftRequest? _pendingDraft;
  String _kind = contributionKinds.first;
  String? _notice;
  bool _busy = false;
  RoomDestination _area = RoomDestination.talk;
  PilotReviewRequest? _reviewRetry;
  bool _reviewNeedsRefresh = false;
  PilotMapVersion? _history;
  PilotRevisionRequest? _proposalRetry;
  PilotRevisionReviewRequest? _revisionReviewRetry;
  final _olderProposals = <PilotGraphRevision>[];
  final _olderSources = <String, SharedPost>{};
  bool _hasMoreProposals = false;

  String get _id => widget.topic.id;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (error is PilotException && error.accessLost) {
          _discussion = null;
          _selected.clear();
          _reviewRetry = null;
          _reviewNeedsRefresh = false;
          _history = null;
          _proposalRetry = null;
          _revisionReviewRetry = null;
          _olderProposals.clear();
          _olderSources.clear();
        }
        _notice = error is PilotException ? error.message : failure;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    final snapshot = await widget.backend.discussion(_id);
    if (!mounted) return;
    final postIds = snapshot.posts.map((post) => post.id).toSet();
    setState(() {
      _discussion = snapshot;
      _olderProposals.clear();
      _olderSources.clear();
      _hasMoreProposals = snapshot.review?.revisions.length == 20;
      if (snapshot.review?.revisions.any(
            (proposal) =>
                proposal.request.id == _proposalRetry?.id &&
                proposal.authorId == widget.backend.account?.id,
          ) ??
          false) {
        _proposalRetry = null;
      }
      if (snapshot.review?.revisions.any(
            (proposal) =>
                proposal.id == _revisionReviewRetry?.proposalId &&
                proposal.review != null,
          ) ??
          false) {
        _revisionReviewRetry = null;
      }
      _selected.retainAll(postIds);
      _reviewNeedsRefresh = false;
      if (snapshot.review?.reviews.containsKey(_reviewRetry?.draftId) ??
          false) {
        _reviewRetry = null;
      }
      if (snapshot.review == null ||
          _history?.graph.version == snapshot.review?.version) {
        _history = null;
      }
    });
  }

  Future<void> _refresh() => _run(_load, 'Could not refresh this topic.');

  Future<void> _post() async {
    if (_busy) return;
    final body = _composer.text.trim();
    if (contributionIssue(body) != null) {
      setState(() => _notice = 'Enter a contribution of 1–2,000 characters.');
      return;
    }
    final previous = _pendingPost;
    final request =
        previous != null && previous.body == body && previous.kind == _kind
        ? previous
        : (id: pilotRequestId(), kind: _kind, body: body);
    _pendingPost = request;
    await _run(() async {
      final posted = await widget.backend.post(_id, request);
      if (!mounted) return;
      final snapshot = _discussion!;
      setState(() {
        _discussion = (
          posts: [
            ...snapshot.posts.where((post) => post.id != posted.id),
            posted,
          ],
          drafts: snapshot.drafts,
          review: snapshot.review,
          sources: {...snapshot.sources, posted.id: posted},
        );
        _pendingPost = null;
        _composer.clear();
      });
    }, 'Could not confirm the post. Tap Send to retry.');
  }

  void _select(SharedPost post, bool checked) => setState(() {
    _notice = null;
    if (!checked) {
      _selected.remove(post.id);
    } else if (_selected.length < 6) {
      _selected.add(post.id);
    } else {
      _notice = 'Select up to six posts.';
    }
  });

  Future<void> _requestDraft() async {
    if (_busy || _selected.isEmpty) return;
    final sources = _selected.toList()..sort();
    final lengths = sources.map(
      (id) => _discussion!.sources[id]!.body.runes.length,
    );
    if (lengths.any((length) => length > 1000) ||
        lengths.fold(0, (total, length) => total + length) > 3200) {
      setState(
        () => _notice =
            'Select posts with up to 1,000 characters each and 3,200 total.',
      );
      return;
    }
    final previous = _pendingDraft;
    final request =
        previous != null && previous.sources.join(',') == sources.join(',')
        ? previous
        : (id: pilotRequestId(), sources: sources);
    _pendingDraft = request;
    await _sendDraft(request);
  }

  Future<void> _sendDraft(PilotDraftRequest request) => _run(() async {
    final status = await widget.backend.draft(_id, request);
    if (!mounted) return;
    setState(() {
      if (_pendingDraft?.id == request.id) _pendingDraft = null;
      _selected.clear();
      _area = RoomDestination.details;
      if (status == PilotDraftStatus.failed) {
        _notice =
            'AI could not finish this draft. You can try again after the cooldown.';
      }
    });
    await _load();
  }, 'Could not confirm the draft. Retry or refresh the topic.');

  Future<void> _confirmReview(
    PilotDraft draft,
    PilotReviewDecision decision,
    int version,
  ) async {
    final rationale = await showDialog<String>(
      context: context,
      builder: (_) => PilotReviewDialog(decision: decision, version: version),
    );
    if (!mounted || rationale == null) return;
    await _submitReview((
      id: pilotRequestId(),
      draftId: draft.id,
      baseVersion: version,
      decision: decision,
      rationale: rationale,
    ));
  }

  Future<void> _submitReview(PilotReviewRequest request) => _run(() async {
    try {
      await widget.backend.reviewDraft(_id, request);
    } on PilotException catch (error) {
      if (mounted) {
        setState(() {
          _reviewRetry = null;
          _reviewNeedsRefresh = error.refreshReview;
        });
      }
      rethrow;
    } catch (_) {
      if (mounted) setState(() => _reviewRetry = request);
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      _reviewRetry = null;
      _reviewNeedsRefresh = true;
    });
    try {
      await _load();
    } on PilotException {
      rethrow;
    } catch (_) {
      throw const PilotException(
        'Review saved. Refresh to see the updated map.',
      );
    }
    if (!mounted) return;
    setState(() {
      _notice = switch (request.decision) {
        PilotReviewDecision.accept =>
          'Published map version ${request.baseVersion + 1}.',
        PilotReviewDecision.reject => 'Draft rejected. Review saved.',
        PilotReviewDecision.requestRevision =>
          'Revision requested. Review saved.',
      };
    });
  }, 'Could not confirm the review. Retry the same review or refresh.');

  Future<void> _openVersion(int version) => _run(() async {
    final history = version == _discussion?.review?.version
        ? null
        : await widget.backend.graphVersion(_id, version);
    if (mounted) setState(() => _history = history);
  }, 'Could not load this map version.');

  Future<void> _suggestRevision(PilotGraph base, PilotGraph? target) async {
    final request = await Navigator.push<PilotRevisionRequest>(
      context,
      MaterialPageRoute(
        builder: (_) => PilotRevisionForm(
          base: base,
          target: target,
          posts: _discussion!.posts,
        ),
      ),
    );
    if (mounted && request != null) await _submitRevision(request);
  }

  Future<void> _submitRevision(PilotRevisionRequest request) => _run(() async {
    try {
      await widget.backend.proposeRevision(_id, request);
    } on PilotException catch (error) {
      if (mounted)
        setState(() {
          _proposalRetry = null;
          _reviewNeedsRefresh = error.refreshReview;
        });
      rethrow;
    } catch (_) {
      if (mounted) setState(() => _proposalRetry = request);
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      _proposalRetry = null;
      _area = RoomDestination.details;
      _notice = 'Map proposal submitted for review.';
    });
    await _refreshAfterRevision();
  }, 'Could not confirm the proposal. Retry the same proposal or refresh.');

  Future<void> _refreshAfterRevision() async {
    try {
      await _load();
    } on PilotException {
      rethrow;
    } catch (_) {
      if (mounted) setState(() => _reviewNeedsRefresh = true);
      throw const PilotException(
        'Change saved. Refresh to see the latest review and map.',
      );
    }
  }

  Future<void> _olderRevisions(PilotReviewState state) => _run(() async {
    final before = _olderProposals.isEmpty
        ? state.revisions.last.id
        : _olderProposals.last.id;
    final page = await widget.backend.revisions(_id, before: before);
    if (mounted)
      setState(() {
        _olderProposals.addAll(page.proposals);
        _olderSources.addAll(page.sources);
        _hasMoreProposals = page.proposals.length == 20;
      });
  }, 'Could not load older map proposals.');

  Future<void> _inspectRevision(
    PilotGraphRevision proposal,
    PilotDiscussion snapshot,
  ) async {
    final state = snapshot.review!;
    final request = proposal.request;
    ({PilotGraph base, PilotRevisionPreview preview})? details;
    await _run(() async {
      final base = state.version == request.baseVersion
          ? state.graph!
          : (await widget.backend.graphVersion(_id, request.baseVersion)).graph;
      final preview = switch (request.targetVersion) {
        null => PilotRevisionPreview.edit(
          base,
          base.version,
          request.operations,
        ),
        final version => PilotRevisionPreview.reverse(
          base,
          base.version,
          (await widget.backend.graphVersion(_id, version)).graph,
        ),
      };
      details = (base: base, preview: preview);
    }, 'Could not load the proposal and its map versions.');
    if (!mounted || details == null) return;
    final (:base, :preview) = details!;
    final stale = state.version != request.baseVersion;
    final decision = await showDialog<PilotReviewDecision>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Map proposal'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PilotRevisionDiff(
              base: base,
              preview: preview,
              rationale: request.rationale,
              sourceIds: request.sourceIds,
              sources: {...snapshot.sources, ..._olderSources},
              authorId: proposal.authorId,
            ),
            if (proposal.review case final review?)
              PilotReviewDetails(review)
            else if (stale)
              const Text(
                'A newer version exists. Submit a new proposal against the latest version.',
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          if (state.isSteward &&
              !stale &&
              proposal.review == null &&
              _revisionReviewRetry == null &&
              !_reviewNeedsRefresh)
            for (final decision in PilotReviewDecision.values)
              OutlinedButton(
                onPressed: () => Navigator.pop(context, decision),
                child: Text(
                  decision == PilotReviewDecision.reject
                      ? 'Reject proposal'
                      : decision.action,
                ),
              ),
        ],
      ),
    );
    if (!mounted || decision == null) return;
    final rationale = await showDialog<String>(
      context: context,
      builder: (_) => PilotReviewDialog(
        decision: decision,
        version: base.version,
        isMapRevision: true,
      ),
    );
    if (!mounted || rationale == null) return;
    await _reviewRevision((
      id: pilotRequestId(),
      proposalId: proposal.id,
      baseVersion: base.version,
      decision: decision,
      rationale: rationale,
    ));
  }

  Future<void> _reviewRevision(PilotRevisionReviewRequest request) => _run(
    () async {
      try {
        await widget.backend.reviewRevision(_id, request);
      } on PilotException catch (error) {
        if (mounted)
          setState(() {
            _revisionReviewRetry = null;
            _reviewNeedsRefresh = error.refreshReview;
          });
        rethrow;
      } catch (_) {
        if (mounted) setState(() => _revisionReviewRetry = request);
        rethrow;
      }
      if (!mounted) return;
      setState(() {
        _revisionReviewRetry = null;
        _notice = request.decision == PilotReviewDecision.accept
            ? 'Published map version ${request.baseVersion + 1}.'
            : 'Proposal review saved.';
      });
      await _refreshAfterRevision();
    },
    'Could not confirm the review. Retry the same proposal review or refresh.',
  );

  Widget _livingMap(PilotDiscussion snapshot) {
    final state = snapshot.review;
    final graph = _history?.graph ?? state?.graph;
    if (state == null || graph == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GamePanel(
            child: Text(
              state == null
                  ? 'Living Map is unavailable on this pilot backend.'
                  : 'No map has been published yet.',
            ),
          ),
        ],
      );
    }
    return PilotLivingMap(
      graph: graph,
      currentVersion: state.version,
      sources: _history?.sources ?? snapshot.sources,
      onVersion: _busy ? null : _openVersion,
      onSuggest:
          !_busy &&
              state.supportsRevisions &&
              !_reviewNeedsRefresh &&
              _proposalRetry == null &&
              state.graph != null
          ? () => _suggestRevision(state.graph!, _history?.graph)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: ngobrolAppBar(
      mode: PlayMode.pilot,
      language: AppLanguage.of(context),
      leading: BackButton(onPressed: widget.onBack),
      title: widget.topic.title,
      actions: [
        IconButton(
          tooltip: AppLanguage.of(
            context,
          ).text('Refresh topic', 'Muat ulang topik'),
          onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: PlaytestFrame(
        child: Column(
          children: [
            if (_busy)
              const LinearProgressIndicator(
                semanticsLabel: 'Working on discussion',
              ),
            if (_notice case final notice?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _Notice(notice),
              ),
            if (_discussion case final snapshot?) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TopicNavigation(
                  selected: _area,
                  onChanged: (value) => setState(() => _area = value),
                  detailsLabel: AppLanguage.of(
                    context,
                  ).text('Review', 'Tinjau'),
                ),
              ),
              if (_area == RoomDestination.details)
                if (_reviewRetry case final request?)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _submitReview(request),
                    child: const Text('Retry same review'),
                  ),
              if (_area == RoomDestination.details)
                if (_revisionReviewRetry case final request?)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _reviewRevision(request),
                    child: const Text('Retry same proposal review'),
                  ),
              if (_area == RoomDestination.map ||
                  _area == RoomDestination.details)
                if (_proposalRetry case final request?)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _submitRevision(request),
                    child: const Text('Retry same proposal'),
                  ),
              if (_area != RoomDestination.talk && _reviewNeedsRefresh)
                OutlinedButton(
                  onPressed: _busy ? null : _refresh,
                  child: const Text('Refresh & review'),
                ),
              Expanded(
                child: switch (_area) {
                  RoomDestination.talk => _talk(snapshot),
                  RoomDestination.details => _drafts(snapshot),
                  RoomDestination.map => _livingMap(snapshot),
                },
              ),
            ] else if (!_busy)
              OutlinedButton(
                onPressed: _refresh,
                child: const Text('Try again'),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _talk(PilotDiscussion snapshot) => ListView(
    key: const PageStorageKey('pilot-talk'),
    padding: const EdgeInsets.all(16),
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: [
      if (widget.topic.context.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GamePanel(child: Text(widget.topic.context)),
        ),
      GamePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final kind in contributionKinds)
                  ChoiceChip(
                    label: Text(kind),
                    selected: _kind == kind,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() => _kind = kind),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _composer,
              enabled: !_busy,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Write a contribution',
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _busy ? null : _post,
              child: const Text('Send'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (snapshot.posts.isNotEmpty) ...[
        OutlinedButton.icon(
          onPressed: _busy || _selected.isEmpty ? null : _requestDraft,
          icon: const Icon(Icons.auto_awesome_outlined),
          label: Text(
            _selected.isEmpty
                ? 'Request AI draft'
                : 'Request AI draft (${_selected.length})',
          ),
        ),
        const SizedBox(height: 8),
      ] else
        const Text(
          'Start the discussion with a contribution.',
          style: TextStyle(color: textMuted),
        ),
      for (final post in snapshot.posts.reversed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: GamePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PilotPostText(post),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use in AI draft'),
                  value: _selected.contains(post.id),
                  onChanged: _busy
                      ? null
                      : (checked) => _select(post, checked ?? false),
                ),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _drafts(PilotDiscussion snapshot) => ListView(
    key: const PageStorageKey('pilot-drafts'),
    padding: const EdgeInsets.all(16),
    children: [
      if (snapshot.review case final state? when state.supportsRevisions)
        if (state.revisions.isNotEmpty)
          GamePanel(
            child: ExpansionTile(
              title: const Text('Map proposals'),
              initiallyExpanded: true,
              tilePadding: EdgeInsets.zero,
              children: [
                for (final proposal in [...state.revisions, ..._olderProposals])
                  ListTile(
                    title: Text(
                      proposal.request.rationale,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      proposal.review?.decision.status ??
                          (state.version == proposal.request.baseVersion
                              ? 'Pending review'
                              : 'Older base version'),
                    ),
                    onTap: _busy
                        ? null
                        : () => _inspectRevision(proposal, snapshot),
                  ),
                if (_hasMoreProposals)
                  TextButton(
                    onPressed: _busy ? null : () => _olderRevisions(state),
                    child: const Text('Older map proposals'),
                  ),
              ],
            ),
          ),
      if (snapshot.drafts.isEmpty)
        const Text('Select discussion posts to request a draft.'),
      for (final draft in snapshot.drafts)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GamePanel(
            key: PageStorageKey('draft-${draft.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (snapshot.review?.reviews[draft.id] case final review?)
                  PilotReviewDetails(review)
                else
                  Text(
                    draft.status.label,
                    style: const TextStyle(
                      color: gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                if (draft.status == PilotDraftStatus.generating && draft.isMine)
                  TextButton(
                    onPressed: _busy ? null : () => _sendDraft(draft.request),
                    child: const Text('Check draft'),
                  ),
                if (draft.status == PilotDraftStatus.pendingReview) ...[
                  if (draft.model case final model?)
                    Text(
                      'AI · $model · Prompt ${draft.promptVersion}',
                      style: const TextStyle(color: textMuted),
                    ),
                  if (snapshot.review case final state?)
                    if (!state.reviews.containsKey(draft.id))
                      _draftPreview(draft, state),
                ],
                for (final item in draft.items)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.kind, style: const TextStyle(color: teal)),
                        Text(
                          item.title,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        if (item.notes case final notes?) Text(notes),
                        if (item.sourceIds.isNotEmpty)
                          Text(
                            'Cites post${item.sourceIds.length == 1 ? '' : 's'} '
                            '${item.sourceIds.map((id) => draft.request.sources.indexOf(id) + 1).join(', ')}',
                            style: const TextStyle(color: textMuted),
                          ),
                      ],
                    ),
                  ),
                for (final (index, id) in draft.request.sources.indexed)
                  PilotSource(
                    id: id,
                    post: snapshot.sources[id],
                    index: index + 1,
                  ),
                if (draft.modelRevision case final revision?)
                  ExpansionTile(
                    key: const PageStorageKey('draft-provenance'),
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Draft provenance'),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Draft ID ${draft.id}'),
                      Text('Model revision $revision'),
                    ],
                  ),
                if (snapshot.review case final state?)
                  if (state.isSteward &&
                      !state.reviews.containsKey(draft.id) &&
                      draft.status == PilotDraftStatus.pendingReview)
                    _reviewActions(draft, state),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _draftPreview(PilotDraft draft, PilotReviewState state) {
    final factors = draft.items.where((item) => item.kind == 'Factor').length;
    final links = draft.items
        .where((item) => item.kind != 'Factor' && item.kind != 'Question')
        .length;
    final graph = state.graph;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        'Base version ${state.version} · Factors ${graph?.factors.length ?? 0} · '
        'Relationships ${graph?.links.length ?? 0}\n'
        'Proposed additions · Factors $factors · Relationships $links',
        style: const TextStyle(color: sky, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _reviewActions(PilotDraft draft, PilotReviewState state) {
    final enabled = !_busy && !_reviewNeedsRefresh && _reviewRetry == null;
    final canPublish = draft.items.any((item) => item.kind == 'Factor');
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final decision in PilotReviewDecision.values)
          OutlinedButton(
            onPressed:
                enabled &&
                    (decision != PilotReviewDecision.accept || canPublish)
                ? () => _confirmReview(draft, decision, state.version)
                : null,
            child: Text(decision.action),
          ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(message, style: const TextStyle(color: gold)),
    ),
  );
}
