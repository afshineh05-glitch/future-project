# ADR 0007: Third-party provider calls and keys live in edge functions

Status: Accepted (with one known exception)

## Decision

OpenAI, Serper, Google Maps, Pexels, Pixabay, Spoonacular and MoveKit keys are read from
`Deno.env` inside Supabase edge functions. Flutter talks to the functions with the user's
session and receives only a stable contract.

## Evidence

`serper_grocery_search_provider.dart`: "Keeps Serper credentials and provider-specific behavior
behind the Edge Function. Flutter sends and receives only the stable Deals Engine contract."
Grep shows `Deno.env.get(...)` for every provider key; no provider key in Flutter except below.

## Exception / risk

`lib/config/gemini_config.dart` holds a client-side `apiKey` constant, tracked since `6550f25`,
unused elsewhere. Treated as potentially exposed until verified; remediation plan in
[ADR 0018](0018-gemini-credential-remediation.md).
