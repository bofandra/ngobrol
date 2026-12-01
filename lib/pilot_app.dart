import 'package:flutter/material.dart';

import 'backend.dart';
import 'game.dart' show contributionKinds, contributionLimit;
import 'pilot_backend.dart';
import 'pilot_graph.dart';
import 'pilot_review.dart';
import 'pilot_revision.dart';
import 'pilot_revision_view.dart';
import 'playtest_theme.dart';

class PilotApp extends StatelessWidget {
  const PilotApp({super.key, required this.backend});

  final PilotBackend? backend;

  @override
  Widget build(BuildContext context) {
    final pilot = backend;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Ngobrol Pilot',
      theme: playtestTheme().copyWith(
        visualDensity: VisualDensity.standard,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      home: pilot == null
          ? const Scaffold(
              body: Center(
                child: Text('Configure Supabase to open the pilot.'),
              ),
            )
          : StreamBuilder<PilotAccount?>(
              stream: pilot.accounts,
              initialData: pilot.account,
              builder: (context, snapshot) {
                final account = snapshot.data;
                return account == null
                    ? _SignIn(backend: pilot)
                    : _Topics(key: ValueKey(account.id), backend: pilot);
              },
            ),
    );
  }
}

class _SignIn extends StatefulWidget {
  const _SignIn({required this.backend});

  final PilotBackend backend;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your invited email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.backend.signIn(_email.text.trim(), _password.text);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PilotException
              ? error.message
              : 'Sign-in is unavailable. Try again shortly.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: PlaytestFrame(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AutofillGroup(
                child: GamePanel(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Ngobrol pilot',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Sign in with your invited account.',
                        style: TextStyle(color: textMuted),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: true,
                        enableSuggestions: false,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _signIn(),
                        decoration: const InputDecoration(
                          labelText: 'Password',
                        ),
                      ),
                      if (_error case final message?) _Notice(message),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _signIn,
                        child: Text(_busy ? 'Signing in…' : 'Sign in'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Topics extends StatefulWidget {
  const _Topics({required this.backend, required super.key});

  final PilotBackend backend;

  @override
  State<_Topics> createState() => _TopicsState();
}

class _TopicsState extends State<_Topics> {
  late Future<List<PilotTopic>> _topics = widget.backend.topics();
  PilotTopic? _topic;
  bool _signingOut = false;

  void _refresh() => setState(() => _topics = widget.backend.topics());

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await widget.backend.signOut();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sign out. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_topic case final topic?) {
      void close() => setState(() => _topic = null);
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pilot topics'),
        actions: [
          IconButton(
            onPressed: _refresh,
            tooltip: 'Refresh topics',
            icon: const Icon(Icons.refresh),
          ),
          TextButton(
            onPressed: _signingOut ? null : _signOut,
            child: const Text('Sign out'),
          ),
        ],
      ),
      body: SafeArea(
        child: PlaytestFrame(
          child: FutureBuilder<List<PilotTopic>>(
            future: _topics,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Loading topics',
                  ),
                );
              }
              if (snapshot.hasError) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const _Notice('Could not load your topics.'),
                    OutlinedButton(
                      onPressed: _refresh,
                      child: const Text('Try again'),
                    ),
                  ],
                );
              }
              final topics = snapshot.requireData;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (topics.isEmpty)
                    const GamePanel(
                      child: Text('Your account has no topic invitations yet.'),
                    ),
                  for (final topic in topics)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: GamePanel(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: const Icon(
                            Icons.forum_outlined,
                            color: teal,
                          ),
                          title: Text(topic.title),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => setState(() => _topic = topic),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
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

  final PilotTopic topic;
  final PilotBackend backend;
  final VoidCallback onBack;

  @override
  State<_Room> createState() => _RoomState();
}

enum _RoomArea { talk, review, map }

class _RoomState extends State<_Room> {
  final _composer = TextEditingController();
  final _selected = <String>{};
  PilotDiscussion? _discussion;
  PilotPostRequest? _pendingPost;
  PilotDraftRequest? _pendingDraft;
  String _kind = contributionKinds.first;
  String? _notice;
  bool _busy = false;
  _RoomArea _area = _RoomArea.talk;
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
    if (body.isEmpty || body.runes.length > contributionLimit) {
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
      _area = _RoomArea.review;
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
      _area = _RoomArea.review;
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
    appBar: AppBar(
      leading: BackButton(onPressed: widget.onBack),
      title: Text(widget.topic.title, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'Refresh topic',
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
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<_RoomArea>(
                    segments: const [
                      ButtonSegment(value: _RoomArea.talk, label: Text('Talk')),
                      ButtonSegment(
                        value: _RoomArea.review,
                        label: Text('Review'),
                      ),
                      ButtonSegment(
                        value: _RoomArea.map,
                        label: Text('Living Map'),
                      ),
                    ],
                    selected: {_area},
                    showSelectedIcon: false,
                    onSelectionChanged: (value) {
                      FocusManager.instance.primaryFocus?.unfocus();
                      setState(() => _area = value.single);
                    },
                  ),
                ),
              ),
              if (_area == _RoomArea.review)
                if (_reviewRetry case final request?)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _submitReview(request),
                    child: const Text('Retry same review'),
                  ),
              if (_area == _RoomArea.review)
                if (_revisionReviewRetry case final request?)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _reviewRevision(request),
                    child: const Text('Retry same proposal review'),
                  ),
              if (_area == _RoomArea.map || _area == _RoomArea.review)
                if (_proposalRetry case final request?)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _submitRevision(request),
                    child: const Text('Retry same proposal'),
                  ),
              if (_area != _RoomArea.talk && _reviewNeedsRefresh)
                OutlinedButton(
                  onPressed: _busy ? null : _refresh,
                  child: const Text('Refresh & review'),
                ),
              Expanded(
                child: switch (_area) {
                  _RoomArea.talk => _talk(snapshot),
                  _RoomArea.review => _drafts(snapshot),
                  _RoomArea.map => _livingMap(snapshot),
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
