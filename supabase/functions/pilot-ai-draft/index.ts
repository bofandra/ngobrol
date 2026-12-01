import { createPilotDraftHandler } from "./handler.ts";

function projectKey(name: string, legacyName: string) {
  const keys = Deno.env.get(name);
  return (keys && JSON.parse(keys).default) || Deno.env.get(legacyName);
}

const projectUrl = Deno.env.get("SUPABASE_URL");
const publishableKey = projectKey(
  "SUPABASE_PUBLISHABLE_KEYS",
  "SUPABASE_ANON_KEY",
);
const secretKey = projectKey(
  "SUPABASE_SECRET_KEYS",
  "SUPABASE_SERVICE_ROLE_KEY",
);
const hfReadToken = Deno.env.get("NGOBROL_HF_READ_TOKEN");
const enabled = Deno.env.get("NGOBROL_ENABLE_PILOT_AI") === "true";
Deno.serve(createPilotDraftHandler(
  enabled && projectUrl && publishableKey && secretKey && hfReadToken
    ? { projectUrl, publishableKey, secretKey, hfReadToken }
    : null,
));
