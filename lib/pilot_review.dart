import 'package:flutter/material.dart';

import 'backend.dart';
import 'pilot_graph.dart';
import 'playtest_theme.dart';

class PilotPostText extends StatelessWidget {
  const PilotPostText(this.post, {super.key});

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

class PilotSource extends StatelessWidget {
  const PilotSource({
    super.key,
    required this.id,
    required this.post,
    this.index,
  });

  final String id;
  final SharedPost? post;
  final int? index;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey('source-$id'),
    tilePadding: EdgeInsets.zero,
    expandedCrossAxisAlignment: CrossAxisAlignment.start,
    childrenPadding: const EdgeInsets.only(bottom: 8),
    title: Text(index == null ? 'Source post' : 'Source $index'),
    children: [
      if (post case final source?)
        PilotPostText(source)
      else
        const Text('This post is no longer available.'),
      const SizedBox(height: 6),
      Text('Post ID $id', style: const TextStyle(color: textMuted)),
    ],
  );
}

class PilotReviewDetails extends StatelessWidget {
  const PilotReviewDetails(this.review, {super.key});

  final PilotReview review;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final time = review.createdAt.toLocal();
    final date = localizations.formatMediumDate(time);
    final hour = localizations.formatTimeOfDay(TimeOfDay.fromDateTime(time));
    return ExpansionTile(
      key: PageStorageKey(
        'review-record-${review.draftId ?? review.proposalId}',
      ),
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      title: Text(review.decision.status),
      subtitle: Text(review.rationale),
      children: [
        Text('Reviewed $date at $hour · Base version ${review.baseVersion}'),
        Text('Steward ID ${review.reviewerId}'),
        if (review.draftId case final id?) Text('Draft ID $id'),
        if (review.proposalId case final id?) Text('Proposal ID $id'),
      ],
    );
  }
}

class PilotReviewDialog extends StatefulWidget {
  const PilotReviewDialog({
    super.key,
    required this.decision,
    required this.version,
    this.isMapRevision = false,
  });

  final PilotReviewDecision decision;
  final int version;
  final bool isMapRevision;

  @override
  State<PilotReviewDialog> createState() => _PilotReviewDialogState();
}

class _PilotReviewDialogState extends State<PilotReviewDialog> {
  final _form = GlobalKey<FormState>();
  final _rationale = TextEditingController();

  @override
  void dispose() {
    _rationale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.decision.action),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(switch (widget.decision) {
            PilotReviewDecision.accept =>
              widget.isMapRevision
                  ? 'Publish the proposed map as version ${widget.version + 1}.'
                  : 'Add these hypotheses to the map as version ${widget.version + 1}.',
            PilotReviewDecision.reject =>
              'Record a rejection and rationale against version ${widget.version}.',
            PilotReviewDecision.requestRevision =>
              widget.isMapRevision
                  ? 'Record what should change in a new proposal.'
                  : 'Record what needs to change before a new draft can be reviewed.',
          }),
          const SizedBox(height: 12),
          TextFormField(
            controller: _rationale,
            minLines: 2,
            maxLines: 4,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Review rationale'),
            validator: (text) =>
                text == null ||
                    text.trim().isEmpty ||
                    text.trim().runes.length > 2000
                ? 'Enter a rationale of 1–2,000 characters.'
                : null,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.of(context).pop(_rationale.text.trim());
          }
        },
        child: const Text('Confirm review'),
      ),
    ],
  );
}

class PilotLivingMap extends StatelessWidget {
  const PilotLivingMap({
    super.key,
    required this.graph,
    required this.currentVersion,
    required this.sources,
    required this.onVersion,
    this.onSuggest,
  });

  final PilotGraph graph;
  final int currentVersion;
  final Map<String, SharedPost> sources;
  final ValueChanged<int>? onVersion;
  final VoidCallback? onSuggest;

  @override
  Widget build(BuildContext context) {
    final labels = {
      for (final factor in graph.factors) factor.id: factor.label,
    };
    return ListView(
      key: PageStorageKey('pilot-map-${graph.version}'),
      padding: const EdgeInsets.all(16),
      children: [
        GamePanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Living Map · Version ${graph.version}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                graph.hasFeedbackLoop
                    ? 'Causal map with a feedback loop'
                    : 'Causal map · No feedback loop yet',
                style: const TextStyle(color: teal),
              ),
              if (graph.revision case final revision?) ...[
                Text(
                  revision.request.targetVersion == null
                      ? 'Member revision'
                      : 'Restored version ${revision.request.targetVersion}',
                  style: const TextStyle(color: sky),
                ),
                Text(revision.request.rationale),
                Text(
                  'Author ID ${revision.authorId}',
                  style: const TextStyle(color: textMuted),
                ),
                for (final (index, id) in revision.request.sourceIds.indexed)
                  PilotSource(id: id, post: sources[id], index: index + 1),
              ] else
                const Text('Reviewed AI draft', style: TextStyle(color: sky)),
              PilotReviewDetails(graph.review),
              if (onSuggest != null)
                OutlinedButton(
                  onPressed: onSuggest,
                  child: Text(
                    graph.version == currentVersion
                        ? 'Suggest change'
                        : 'Suggest restoring this version',
                  ),
                ),
              if (currentVersion > 1)
                Wrap(
                  spacing: 8,
                  children: [
                    if (graph.version > 1)
                      OutlinedButton(
                        onPressed: onVersion == null
                            ? null
                            : () => onVersion!(graph.version - 1),
                        child: const Text('Previous version'),
                      ),
                    if (graph.version < currentVersion)
                      OutlinedButton(
                        onPressed: onVersion == null
                            ? null
                            : () => onVersion!(graph.version + 1),
                        child: const Text('Next version'),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Relationships', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (graph.links.isEmpty) const Text('No relationships published yet.'),
        for (final link in graph.links)
          _GraphEntry(
            key: PageStorageKey(link.id),
            title: '${labels[link.sourceId]} → ${labels[link.targetId]}',
            subtitle: link.polarity == '+'
                ? 'Same direction (+)'
                : 'Opposite direction (−)',
            details: '${link.rationale}\n\nUncertainty\n${link.uncertainty}',
            draftId: link.draftId,
            sourceIds: link.sourceIds,
            sources: sources,
          ),
        const SizedBox(height: 8),
        Text('Factors', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final factor in graph.factors)
          _GraphEntry(
            key: PageStorageKey(factor.id),
            title: factor.label,
            details: factor.definition,
            draftId: factor.draftId,
            sourceIds: factor.sourceIds,
            sources: sources,
          ),
      ],
    );
  }
}

class _GraphEntry extends StatelessWidget {
  const _GraphEntry({
    super.key,
    required this.title,
    this.subtitle,
    required this.details,
    required this.draftId,
    required this.sourceIds,
    required this.sources,
  });

  final String title;
  final String? subtitle;
  final String details;
  final String draftId;
  final List<String> sourceIds;
  final Map<String, SharedPost> sources;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: GamePanel(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ExpansionTile(
        key: const PageStorageKey('details'),
        tilePadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle!),
        children: [
          Text(details),
          Text('Draft ID $draftId', style: const TextStyle(color: textMuted)),
          for (final id in sourceIds) PilotSource(id: id, post: sources[id]),
        ],
      ),
    ),
  );
}
