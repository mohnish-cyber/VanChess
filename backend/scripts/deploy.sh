#!/usr/bin/env bash
# Deploy Van Chess Supabase database migrations and Edge Functions.
# Required environment variables (never printed):
#   SUPABASE_PROJECT_REF   - Your Supabase project reference ID
#   SUPABASE_ACCESS_TOKEN  - Personal access token from Supabase Dashboard
# Optional environment variables:
#   SUPABASE_DB_PASSWORD   - Database password (if not cached by `supabase link`)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

if ! command -v supabase >/dev/null 2>&1; then
  echo "Error: Supabase CLI is not installed. Install it via https://supabase.com/docs/guides/cli" >&2
  exit 1
fi

if [[ -z "${SUPABASE_PROJECT_REF:-}" ]]; then
  echo "Error: SUPABASE_PROJECT_REF is not set." >&2
  exit 1
fi

if [[ -z "${SUPABASE_ACCESS_TOKEN:-}" ]]; then
  echo "Error: SUPABASE_ACCESS_TOKEN is not set." >&2
  exit 1
fi

echo "Linking Supabase project..."
if [[ -n "${SUPABASE_DB_PASSWORD:-}" ]]; then
  supabase link --workdir "${BACKEND_DIR}" --project-ref "${SUPABASE_PROJECT_REF}" --password "${SUPABASE_DB_PASSWORD}"
else
  supabase link --workdir "${BACKEND_DIR}" --project-ref "${SUPABASE_PROJECT_REF}"
fi

echo "Pushing database migrations..."
supabase db push --workdir "${BACKEND_DIR}"

echo "Deploying Edge Function: game-action..."
supabase functions deploy game-action --workdir "${BACKEND_DIR}" --project-ref "${SUPABASE_PROJECT_REF}"

echo "Deployment complete."
