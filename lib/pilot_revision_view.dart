import 'package:flutter/material.dart';

import 'backend.dart';
import 'pilot_backend.dart';
import 'pilot_graph.dart';
import 'pilot_review.dart';
import 'pilot_revision.dart';
import 'playtest_theme.dart';

class PilotRevisionForm extends StatefulWidget {
  const PilotRevisionForm({
    super.key,
    required this.base,
    required this.posts,
    this.target,
  });

  final PilotGraph base;
  final List<SharedPost> posts;
  final PilotGraph? target;

  @override
  State<PilotRevisionForm> createState() => _PilotRevisionFormState();
}

class _PilotRevisionFormState extends State<PilotRevisionForm> {
  final _rationale = TextEditingController();
  final _operations = <String, PilotRevisionOperation>{};
  final _sources = <String>{};
  String? _error;

  @override
  void dispose() {
    _rationale.dispose();
    super.dispose();
  }

  Future<void> _choose(String title, PilotRevisionOperation edit) async {
    if (_operations.containsKey(edit.id)) {
      setState(() => _operations.remove(edit.id));
      return;
    }
    final operation = await showDialog<PilotRevisionOperation>(
      context: context,
      builder: (_) => _OperationDialog(title: title, edit: edit),
    );
    if (mounted && operation != null) {
      setState(() {
        _operations[operation.id] = operation;
        _error = null;
      });
    }
  }

  Future<void> _preview() async {
    final rationale = _rationale.text.trim();
    if (rationale.isEmpty ||
        rationale.runes.length > 2000 ||
        _sources.isEmpty) {
      setState(
        () => _error = 'Enter a rationale and select one to six source posts.',
      );
      return;
    }
    final operations = List<PilotRevisionOperation>.unmodifiable(
      _operations.values,
    );
    final target = widget.target;
    final base = widget.base;
    final PilotRevisionPreview preview;
    try {
      preview = target == null
          ? PilotRevisionPreview.edit(base, base.version, operations)
          : PilotRevisionPreview.reverse(base, base.version, target);
    } on FormatException catch (error) {
      setState(
        () => _error = switch (error.message) {
          'invalid_graph_link' =>
            'Include removal of every relationship connected to a removed factor.',
          'factor_conflict' => 'Each factor needs a distinct name.',
          'empty_graph' => 'Keep at least one factor in the map.',
          'invalid_revision_size' => 'Choose between one and 20 changes.',
          'empty_revision' => 'Choose a change that affects the map.',
          _ => 'Check the changed fields and version.',
        },
      );
      return;
    }
    final sourceIds = List<String>.unmodifiable(_sources.toList()..sort());
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Preview proposal'),
        content: PilotRevisionDiff(
          base: base,
          preview: preview,
          rationale: rationale,
          sourceIds: sourceIds,
          sources: {for (final post in widget.posts) post.id: post},
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Edit proposal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Submit for review'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    Navigator.pop<PilotRevisionRequest>(context, (
      id: pilotRequestId(),
      baseVersion: base.version,
      operations: operations,
      targetVersion: target?.version,
      rationale: rationale,
      sourceIds: sourceIds,
    ));
  }

  Widget _item(String title, PilotRevisionOperation edit) {
    final selected = _operations[edit.id];
    return ListTile(
      title: Text(title),
      subtitle: selected == null
          ? null
          : Text(switch (selected.kind) {
              PilotRevisionKind.removeFactor ||
              PilotRevisionKind.removeLink => 'Removal queued',
              _ => 'Edit queued',
            }),
      trailing: Icon(selected == null ? Icons.edit_outlined : Icons.undo),
      onTap: () => _choose(title, edit),
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.base;
    final target = widget.target;
    final labels = {for (final factor in base.factors) factor.id: factor.label};
    return Scaffold(
      appBar: AppBar(
        title: Text(target == null ? 'Suggest change' : 'Suggest restoration'),
      ),
      body: SafeArea(
        child: PlaytestFrame(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Base version ${base.version}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (target == null) ...[
                ExpansionTile(
                  initiallyExpanded: true,
                  title: const Text('Factors'),
                  children: [
                    for (final factor in base.factors)
                      _item(
                        factor.label,
                        PilotRevisionOperation.updateFactor(
                          factor.id,
                          label: factor.label,
                          definition: factor.definition,
                        ),
                      ),
                  ],
                ),
                ExpansionTile(
                  title: const Text('Relationships'),
                  children: [
                    for (final link in base.links)
                      _item(
                        '${labels[link.sourceId]} → ${labels[link.targetId]}',
                        PilotRevisionOperation.updateLink(
                          link.id,
                          polarity: link.polarity,
                          rationale: link.rationale,
                          uncertainty: link.uncertainty,
                        ),
                      ),
                  ],
                ),
              ] else
                Text(
                  'Restore version ${target.version} as a new version. Changes made since that version may be removed or replaced.',
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _rationale,
                minLines: 2,
                maxLines: 4,
                maxLength: 2000,
                decoration: const InputDecoration(
                  labelText: 'Proposal rationale',
                ),
              ),
              ExpansionTile(
                title: Text('Source posts (${_sources.length}/6)'),
                initiallyExpanded: true,
                children: [
                  if (widget.posts.isEmpty)
                    const Text('Add a contribution in Talk to cite it.'),
                  for (final post in widget.posts.reversed)
                    CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        post.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(post.kind),
                      value: _sources.contains(post.id),
                      onChanged:
                          _sources.length >= 6 && !_sources.contains(post.id)
                          ? null
                          : (selected) => setState(() {
                              if (selected == true) {
                                _sources.add(post.id);
                              } else {
                                _sources.remove(post.id);
                              }
                            }),
                    ),
                ],
              ),
              if (_error case final error?)
                Text(error, style: const TextStyle(color: gold)),
              FilledButton(
                onPressed: _preview,
                child: const Text('Preview changes'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OperationDialog extends StatefulWidget {
  const _OperationDialog({required this.title, required this.edit});

  final String title;
  final PilotRevisionOperation edit;

  @override
  State<_OperationDialog> createState() => _OperationDialogState();
}

class _OperationDialogState extends State<_OperationDialog> {
  late final _first = TextEditingController(
    text: widget.edit.label ?? widget.edit.rationale,
  );
  late final _second = TextEditingController(
    text: widget.edit.definition ?? widget.edit.uncertainty,
  );
  late String? _polarity = widget.edit.polarity;
  final _form = GlobalKey<FormState>();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.edit;
    final factor = edit.kind == PilotRevisionKind.updateFactor;
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!factor)
              DropdownButtonFormField<String>(
                initialValue: _polarity,
                decoration: const InputDecoration(labelText: 'Direction'),
                items: const [
                  DropdownMenuItem(
                    value: '+',
                    child: Text('Same direction (+)'),
                  ),
                  DropdownMenuItem(
                    value: '-',
                    child: Text('Opposite direction (−)'),
                  ),
                ],
                onChanged: (value) => setState(() => _polarity = value),
              ),
            _field(
              _first,
              factor ? 'Factor name' : 'Relationship rationale',
              factor ? 100 : 350,
            ),
            _field(_second, factor ? 'Definition' : 'Uncertainty', 350),
            if (_error case final error?)
              Text(error, style: const TextStyle(color: gold)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(
            context,
            factor
                ? PilotRevisionOperation.removeFactor(edit.id)
                : PilotRevisionOperation.removeLink(edit.id),
          ),
          child: const Text('Queue removal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            final first = _first.text.trim();
            final second = _second.text.trim();
            if (first == (edit.label ?? edit.rationale) &&
                second == (edit.definition ?? edit.uncertainty) &&
                _polarity == edit.polarity) {
              setState(() => _error = 'Change a field or queue a removal.');
              return;
            }
            Navigator.pop(
              context,
              factor
                  ? PilotRevisionOperation.updateFactor(
                      edit.id,
                      label: _first.text.trim() == edit.label
                          ? null
                          : _first.text.trim(),
                      definition: _second.text.trim() == edit.definition
                          ? null
                          : _second.text.trim(),
                    )
                  : PilotRevisionOperation.updateLink(
                      edit.id,
                      polarity: _polarity == edit.polarity ? null : _polarity,
                      rationale: _first.text.trim() == edit.rationale
                          ? null
                          : _first.text.trim(),
                      uncertainty: _second.text.trim() == edit.uncertainty
                          ? null
                          : _second.text.trim(),
                    ),
            );
          },
          child: const Text('Queue edit'),
        ),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label, int max) =>
      TextFormField(
        controller: controller,
        maxLength: max,
        maxLines: max == 100 ? 1 : 2,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value == null ||
                value.trim().isEmpty ||
                value.trim().runes.length > max
            ? 'Enter 1–$max characters.'
            : null,
      );
}

class PilotRevisionDiff extends StatelessWidget {
  const PilotRevisionDiff({
    super.key,
    required this.base,
    required this.preview,
    required this.rationale,
    required this.sourceIds,
    required this.sources,
    this.authorId,
  });

  final PilotGraph base;
  final PilotRevisionPreview preview;
  final String rationale;
  final List<String> sourceIds;
  final Map<String, SharedPost> sources;
  final String? authorId;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Base version ${base.version}'),
      if (preview.reversalTargetVersion case final version?)
        Text(
          'Restore version $version. Later changes shown below will be replaced.',
        ),
      Text(rationale),
      if (authorId case final id?)
        Text('Author ID $id', style: const TextStyle(color: textMuted)),
      for (final change in preview.changesFrom(base))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (change.before case final before?) Text('Before\n$before'),
              if (change.after case final after?)
                Text('After\n$after', style: const TextStyle(color: teal))
              else
                const Text('Removed'),
            ],
          ),
        ),
      for (final (index, id) in sourceIds.indexed)
        PilotSource(id: id, post: sources[id], index: index + 1),
    ],
  );
}
