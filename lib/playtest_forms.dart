import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_language.dart';
import 'app_shell.dart';
import 'discussion.dart';
import 'game.dart';
import 'playtest_theme.dart';

class CreateTopicScreen extends StatefulWidget {
  const CreateTopicScreen({super.key, this.createPilotTopic});

  final Future<DiscussionTopic> Function(String title, String context)?
  createPilotTopic;

  @override
  State<CreateTopicScreen> createState() => _CreateTopicScreenState();
}

class _CreateTopicScreenState extends State<CreateTopicScreen> {
  final _form = GlobalKey<FormState>();
  String _question = '';
  String _context = '';
  bool _busy = false;
  bool _unconfirmed = false;

  bool get _isPilot => widget.createPilotTopic != null;

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    final createPilotTopic = widget.createPilotTopic;
    if (createPilotTopic == null) {
      Navigator.pop(context, (_question, _context));
      return;
    }
    setState(() {
      _busy = true;
      _unconfirmed = false;
    });
    try {
      final topic = await createPilotTopic(_question, _context);
      if (mounted) Navigator.pop(context, topic);
    } catch (_) {
      if (mounted) setState(() => _unconfirmed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _length(String value) =>
      _isPilot ? value.trim().runes.length : value.trim().characters.length;

  @override
  Widget build(BuildContext context) {
    final language = AppLanguage.of(context);
    final t = language.text;
    final heading = t('Create new topic', 'Buat topik baru');
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: _isPilot
            ? ngobrolAppBar(
                mode: PlayMode.pilot,
                language: language,
                title: heading,
              )
            : AppBar(title: Text(heading)),
        body: SafeArea(
          child: PlaytestFrame(
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: const SizedBox(
                        height: 144,
                        child: TopicArt('hermit-crab'),
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      enabled: !_busy,
                      decoration: InputDecoration(
                        labelText: t('Main question', 'Pertanyaan utama'),
                      ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      maxLength: 120,
                      maxLengthEnforcement: MaxLengthEnforcement.none,
                      minLines: 2,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      validator: (value) {
                        final length = _length(value ?? '');
                        return length < 10 || length > 120
                            ? t(
                                'Use 10–120 characters for your question.',
                                'Gunakan 10–120 karakter untuk pertanyaan.',
                              )
                            : null;
                      },
                      onSaved: (value) => _question = value!.trim(),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      enabled: !_busy,
                      decoration: InputDecoration(
                        labelText: t(
                          'Context (optional)',
                          'Konteks (opsional)',
                        ),
                        alignLabelWithHint: true,
                      ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 2000,
                      maxLengthEnforcement: MaxLengthEnforcement.none,
                      textCapitalization: TextCapitalization.sentences,
                      validator: (value) => _length(value ?? '') > 2000
                          ? t(
                              'Use 2,000 characters or fewer for context.',
                              'Gunakan maksimal 2.000 karakter untuk konteks.',
                            )
                          : null,
                      onSaved: (value) => _context = value!.trim(),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _isPilot
                          ? t(
                              'Private topic. Only topic members can see it. You’ll be the first member.',
                              'Topik privat. Hanya anggota topik yang bisa melihatnya. Kamu akan menjadi anggota pertama.',
                            )
                          : t(
                              'This topic is available during this playtest session.',
                              'Topik ini tersedia selama sesi uji coba ini.',
                            ),
                      style: const TextStyle(color: textMuted),
                    ),
                    if (_unconfirmed) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          t(
                            'Could not confirm topic creation. Try again to check the same request.',
                            'Pembuatan topik belum bisa dikonfirmasi. Coba lagi untuk memeriksa permintaan yang sama.',
                          ),
                          style: const TextStyle(color: gold),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _busy ? null : _submit,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        _busy
                            ? t('Creating…', 'Membuat…')
                            : _isPilot
                            ? t('Create private topic', 'Buat topik privat')
                            : t('Start Ngobrol', 'Mulai Ngobrol'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProposalDialog extends StatefulWidget {
  const ProposalDialog({super.key});

  @override
  State<ProposalDialog> createState() => _ProposalDialogState();
}

class _ProposalDialogState extends State<ProposalDialog> {
  final _form = GlobalKey<FormState>();
  String _from = '';
  String _to = '';
  String _rationale = '';
  bool _positive = true;

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, Proposal(_from, _to, _positive, _rationale));
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Propose a causal relationship'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            decoration: const InputDecoration(labelText: 'Cause / factor'),
            maxLength: 60,
            validator: (value) => _factorError(value!),
            onChanged: (value) => _from = value.trim(),
          ),
          TextFormField(
            decoration: const InputDecoration(labelText: 'Effect / factor'),
            maxLength: 60,
            validator: (value) {
              final error = _factorError(value!);
              if (error != null) return error;
              return _from.toLowerCase() == value.trim().toLowerCase()
                  ? 'Choose two different factors.'
                  : null;
            },
            onChanged: (value) => _to = value.trim(),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_positive ? 'Same direction (+)' : 'Opposite (−)'),
            value: _positive,
            onChanged: (value) => setState(() => _positive = value),
          ),
          const SizedBox(height: 8),
          TextFormField(
            decoration: const InputDecoration(labelText: 'Reason or evidence'),
            maxLength: 500,
            maxLines: 2,
            validator: (value) =>
                value!.trim().isEmpty ? 'Add a reason or evidence.' : null,
            onChanged: (value) => _rationale = value.trim(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Submit for review'),
        ),
      ],
    ),
  );

  String? _factorError(String value) =>
      value.trim().isEmpty ? 'Enter a factor.' : null;
}
