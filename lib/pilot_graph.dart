enum PilotReviewDecision {
  accept('accept', 'Published', 'Accept & publish'),
  reject('reject', 'Rejected', 'Reject draft'),
  requestRevision('request_revision', 'Revision requested', 'Request revision');

  const PilotReviewDecision(this.value, this.status, this.action);

  final String value;
  final String status;
  final String action;
}

typedef PilotReviewRequest = ({
  String id,
  String draftId,
  int baseVersion,
  PilotReviewDecision decision,
  String rationale,
});

class PilotReview {
  const PilotReview({
    required this.draftId,
    required this.reviewerId,
    required this.baseVersion,
    required this.decision,
    required this.rationale,
    required this.createdAt,
  });

  factory PilotReview.fromRow(Map row) => PilotReview(
    draftId: row['draft_id'] as String,
    reviewerId: row['reviewer_id'] as String,
    baseVersion: row['base_version'] as int,
    decision: PilotReviewDecision.values.firstWhere(
      (decision) => decision.value == row['decision'],
    ),
    rationale: row['rationale'] as String,
    createdAt: DateTime.parse(row['created_at'] as String),
  );

  final String draftId;
  final String reviewerId;
  final int baseVersion;
  final PilotReviewDecision decision;
  final String rationale;
  final DateTime createdAt;
}

typedef PilotGraphFactor = ({
  String id,
  String draftId,
  String label,
  String definition,
  List<String> sourceIds,
});

typedef PilotGraphLink = ({
  String id,
  String sourceId,
  String targetId,
  String draftId,
  String polarity,
  String rationale,
  String uncertainty,
  List<String> sourceIds,
});

class PilotGraph {
  const PilotGraph({
    required this.version,
    required this.review,
    required this.factors,
    required this.links,
  });

  factory PilotGraph.fromRow(Map row) => PilotGraph(
    version: row['version'] as int,
    review: PilotReview.fromRow(row['review'] as Map),
    factors: [
      for (final factor in (row['factors'] as List).cast<Map>())
        (
          id: factor['id'] as String,
          draftId: factor['draft_id'] as String,
          label: factor['label'] as String,
          definition: factor['definition'] as String,
          sourceIds: (factor['source_post_ids'] as List).cast<String>(),
        ),
    ],
    links: [
      for (final link in (row['links'] as List).cast<Map>())
        (
          id: link['id'] as String,
          sourceId: link['source_id'] as String,
          targetId: link['target_id'] as String,
          draftId: link['draft_id'] as String,
          polarity: link['polarity'] as String,
          rationale: link['rationale'] as String,
          uncertainty: link['uncertainty'] as String,
          sourceIds: (link['source_post_ids'] as List).cast<String>(),
        ),
    ],
  );

  final int version;
  final PilotReview review;
  final List<PilotGraphFactor> factors;
  final List<PilotGraphLink> links;

  Iterable<String> get sourceIds => [
    for (final factor in factors) ...factor.sourceIds,
    for (final link in links) ...link.sourceIds,
  ];

  bool get hasFeedbackLoop {
    final incoming = {for (final factor in factors) factor.id: 0};
    final outgoing = <String, List<String>>{};
    for (final link in links) {
      incoming.update(link.targetId, (count) => count + 1);
      outgoing.putIfAbsent(link.sourceId, () => []).add(link.targetId);
    }
    final ready = [
      for (final entry in incoming.entries)
        if (entry.value == 0) entry.key,
    ];
    var visited = 0;
    while (ready.isNotEmpty) {
      final id = ready.removeLast();
      visited++;
      for (final target in outgoing[id] ?? const <String>[]) {
        if (incoming.update(target, (count) => count - 1) == 0) {
          ready.add(target);
        }
      }
    }
    return visited < factors.length;
  }
}

class PilotReviewState {
  const PilotReviewState({
    required this.isSteward,
    required this.reviews,
    required this.graph,
  });

  factory PilotReviewState.fromRow(Map row) => PilotReviewState(
    isSteward: row['role'] == 'steward',
    reviews: {
      for (final review in (row['reviews'] as List).cast<Map>())
        review['draft_id'] as String: PilotReview.fromRow(review),
    },
    graph: row['graph'] == null
        ? null
        : PilotGraph.fromRow(row['graph'] as Map),
  );

  final bool isSteward;
  final Map<String, PilotReview> reviews;
  final PilotGraph? graph;

  int get version => graph?.version ?? 0;
}
