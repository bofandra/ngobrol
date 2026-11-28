const endpoint = "https://bofandra-ngobrol-ai.hf.space/gradio_api/call/draft";
const model = "Qwen/Qwen2.5-1.5B-Instruct";
const modelRevision = "989aa7980e4cf806f80c7fef2b1adb7bc71aa306";
const promptVersion = "1";

export type SourcePost = { id: string; body: string };

export async function generateDraft(
  token: string,
  topic: string,
  posts: SourcePost[],
) {
  // Short aliases let the model cite sources without reproducing UUIDs.
  const sources = new Map(
    posts.map((post, index) => [`p${index + 1}`, post.id]),
  );
  const discussion = {
    topic,
    posts: posts.map(({ body }, index) => ({ id: `p${index + 1}`, body })),
  };
  const headers = {
    Authorization: `Bearer ${token}`,
    "Content-Type": "application/json",
  };
  const signal = AbortSignal.timeout(55_000);
  const submitted = await fetch(endpoint, {
    method: "POST",
    headers,
    body: JSON.stringify({ data: [JSON.stringify(discussion)] }),
    signal,
    redirect: "error",
  });
  if (!submitted.ok) throw new Error("Space submission failed");
  const { event_id: eventId } = await submitted.json();
  if (typeof eventId !== "string" || !/^[a-zA-Z0-9_-]{1,100}$/.test(eventId)) {
    throw new Error("Invalid Space event ID");
  }

  const response = await fetch(`${endpoint}/${eventId}`, {
    headers,
    signal,
    redirect: "error",
  });
  if (!response.ok) throw new Error("Space result unavailable");
  const events = (await response.text()).split(/\r?\n\r?\n/);
  for (const event of events) {
    const lines = event.split(/\r?\n/);
    if (!lines.includes("event: complete")) continue;
    const data = lines.filter((line) => line.startsWith("data:")).map((line) =>
      line.slice(5)
    );
    const [result] = JSON.parse(data.join("\n"));
    return validateDraft(result, sources);
  }
  throw new Error("Space did not return a complete draft");
}

export function object(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new Error("Expected an object");
  }
  return value as Record<string, unknown>;
}

function list(value: unknown, maxLength: number): unknown[] {
  if (!Array.isArray(value) || value.length > maxLength) {
    throw new Error("Invalid list");
  }
  return value;
}

function text(value: unknown, maxLength = 350): string {
  if (typeof value !== "string" || value.length > maxLength || !value.trim()) {
    throw new Error("Invalid draft text");
  }
  return value.trim();
}

export function validateDraft(
  value: unknown,
  sources: ReadonlyMap<string, string>,
) {
  const result = object(value);
  if (
    result.model !== model || result.model_revision !== modelRevision ||
    result.prompt_version !== promptVersion
  ) {
    throw new Error("Unexpected model or prompt version");
  }

  function sourceIds(value: unknown): string[] {
    const aliases = list(value, 6);
    const ids = aliases.map((alias) => {
      const source = typeof alias === "string" ? sources.get(alias) : undefined;
      if (!source) throw new Error("Unknown source alias");
      return source;
    });
    if (!ids.length || new Set(ids).size !== ids.length) {
      throw new Error("Invalid sources");
    }
    return ids;
  }

  const draft = object(result.draft);
  const factors = list(draft.factors, 5).map((value) => {
    const factor = object(value);
    return {
      label: text(factor.label, 100),
      definition: text(factor.definition),
      source_post_ids: sourceIds(factor.source_post_ids),
    };
  });
  const labels = new Set(factors.map(({ label }) => label));
  if (
    new Set(factors.map(({ label }) => label.toLowerCase())).size !==
      factors.length
  ) {
    throw new Error("Duplicate factor labels");
  }
  const links = list(draft.links, 4).map((value) => {
    const link = object(value);
    const source = text(link.source, 100);
    const target = text(link.target, 100);
    if (!labels.has(source) || !labels.has(target) || source === target) {
      throw new Error("Invalid link endpoints");
    }
    if (link.polarity !== "+" && link.polarity !== "-") {
      throw new Error("Invalid polarity");
    }
    return {
      source,
      target,
      polarity: link.polarity,
      rationale: text(link.rationale),
      uncertainty: text(link.uncertainty),
      source_post_ids: sourceIds(link.source_post_ids),
    };
  });
  const questions = list(draft.questions, 3).map((value) => {
    const question = object(value);
    return {
      question: text(question.question),
      source_post_ids: sourceIds(question.source_post_ids),
    };
  });
  return {
    model,
    model_revision: modelRevision,
    prompt_version: promptVersion,
    draft: { factors, links, questions },
  };
}
