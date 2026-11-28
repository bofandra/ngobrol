import 'package:flutter/material.dart';

import 'backend.dart';
import 'game.dart' show contributionKinds, contributionLimit;
import 'pilot_backend.dart';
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
      theme: playtestTheme(),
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

class _RoomState extends State<_Room> {
  final _composer = TextEditingController();
  final _selected = <String>{};
  PilotDiscussion? _discussion;
  PilotPostRequest? _pendingPost;
  PilotDraftRequest? _pendingDraft;
  String _kind = contributionKinds.first;
  String? _notice;
  bool _busy = false;
  bool _showDrafts = false;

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
      _selected.retainAll(postIds);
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
      _showDrafts = true;
      if (status == PilotDraftStatus.failed) {
        _notice =
            'AI could not finish this draft. You can try again after the cooldown.';
      }
    });
    await _load();
  }, 'Could not confirm the draft. Retry or refresh the topic.');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: BackButton(onPressed: widget.onBack),
      title: Text(widget.topic.title, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'Refresh discussion',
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
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Talk')),
                    ButtonSegment(value: true, label: Text('AI drafts')),
                  ],
                  selected: {_showDrafts},
                  showSelectedIcon: false,
                  onSelectionChanged: (value) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => _showDrafts = value.single);
                  },
                ),
              ),
              Expanded(
                child: _showDrafts ? _drafts(snapshot) : _talk(snapshot),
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
                _PostText(post),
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
      if (snapshot.drafts.isEmpty)
        const Text('Select discussion posts to request a draft.'),
      for (final draft in snapshot.drafts)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GamePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                if (draft.status == PilotDraftStatus.pendingReview &&
                    draft.items.isEmpty)
                  const Text('This draft contains no suggested changes.'),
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
                        for (final id in item.sourceIds)
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            expandedAlignment: Alignment.centerLeft,
                            title: Text(
                              'Source ${draft.request.sources.indexOf(id) + 1}',
                            ),
                            children: [
                              if (snapshot.sources[id] case final post?)
                                _PostText(post)
                              else
                                const Text('This post is no longer available.'),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _PostText extends StatelessWidget {
  const _PostText(this.post);

  final SharedPost post;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${post.kind} · ${post.isMine ? 'You' : 'Pilot member'}',
        style: const TextStyle(color: textMuted, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      Text(post.body),
    ],
  );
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
