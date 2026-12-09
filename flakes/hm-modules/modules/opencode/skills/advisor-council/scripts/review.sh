#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo 'Usage: review.sh [--source DIRECTORY | --no-source] [--zdr] [--deny-data-collection] openrouter/ORG/MODEL[#EFFORT] "PROMPT" [FILE ...]'
  echo '  --source DIRECTORY  Run OpenCode in DIRECTORY with your normal OpenCode rules (default: current jj or git repo root).'
  echo '  --no-source         Run an excerpt-only review in an empty scratch directory with tools denied.'
}

die() {
  printf 'Council review: %s\n' "$*" >&2
  exit 1
}

routing='{}'
source_dir=''
no_source=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --source)
      [[ $# -ge 2 && -n $2 ]] || die "--source requires a directory"
      source_dir=$(CDPATH='' cd -P -- "$2" && pwd -P) || die "cannot open source directory $2"
      shift
      ;;
    --no-source) no_source=1 ;;
    --zdr) routing=$(jq -c '.zdr = true' <<< "$routing") ;;
    --deny-data-collection) routing=$(jq -c '.data_collection = "deny"' <<< "$routing") ;;
    --help|-h) usage; exit 0 ;;
    --*) usage >&2; die "unknown option $1" ;;
    *) break ;;
  esac
  shift
done

# Agents hosted by T3 Code inherit T3CODE_CLI_PATH from the app (including
# its shared OpenCode server), and Claude Code and Codex agents also get
# T3CODE_THREAD_ID. Their seats run through T3 delegate_task instead. T3's
# integrated terminal sets TERM_PROGRAM=t3code; a standalone CLI started
# there has no delegate_task, so allow it.
if [[ ${TERM_PROGRAM:-} != t3code && -n ${T3CODE_THREAD_ID:-}${T3CODE_CLI_PATH:-} ]]; then
  die "running inside T3 Code; launch this seat with T3 delegate_task (provider opencode) instead"
fi

if [[ $no_source -eq 1 && -n $source_dir ]]; then
  die "cannot combine --source and --no-source"
fi

if [[ $# -lt 2 ]]; then
  usage >&2
  exit 2
fi

if [[ $no_source -eq 0 && -z $source_dir ]]; then
  if repo_root=$(jj root 2>/dev/null) && [[ -n $repo_root ]]; then
    source_dir=$(CDPATH='' cd -P -- "$repo_root" && pwd -P)
  elif repo_root=$(git rev-parse --show-toplevel 2>/dev/null) && [[ -n $repo_root ]]; then
    source_dir=$(CDPATH='' cd -P -- "$repo_root" && pwd -P)
  else
    die "not inside a jj or git checkout; pass --source DIRECTORY or --no-source"
  fi
fi

model=$1
prompt=$2
shift 2
if [[ ! $model =~ ^openrouter/([a-z0-9._-]+/[a-z0-9._:-]+)(\#(low|medium|high|xhigh))?$ ]]; then
  die "expected an exact OpenRouter model ID with optional reasoning effort"
fi
model_id=${BASH_REMATCH[1]}
effort=${BASH_REMATCH[3]:-}

command -v opencode >/dev/null || die "OpenCode is missing from PATH"
command -v jq >/dev/null || die "jq is missing from PATH"
key=${OPENROUTER_API_KEY:-}
if [[ -z $key && -r /run/agenix/openrouter-api-key ]]; then
  key=$(cat /run/agenix/openrouter-api-key)
fi
[[ -n $key ]] || die "set OPENROUTER_API_KEY for this executor"

work=$(mktemp -d "${TMPDIR:-/tmp}/council-review.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/home" "$work/scratch"

# A fixed title keeps OpenCode from sending the review prompt to a title model.
args=(run --standalone --model "$model" --title 'Advisor council review' --format json)
if [[ $no_source -eq 1 ]]; then
  args+=(--agent plan)
fi
for file do
  [[ $file = /* ]] || file="$PWD/$file"
  [[ -f $file && -r $file ]] || die "cannot read attachment $file"
  args+=(--file "$file")
done

# Supply explicit reasoning variants and provider routing overrides.
# Leave normal OpenCode permissions untouched in source mode; deny tools only for --no-source.
config=$(jq -cn --arg model "$model_id" --arg effort "$effort" --argjson routing "$routing" \
  --argjson no_source "$no_source" '
  (if $no_source == 1 then
    {
      permission: {"*": "deny"},
      permissions: [{action: "*", resource: "*", effect: "deny"}]
    }
  else {} end)
  | if $effort != "" or $routing != {} then
      .providers.openrouter.models[$model] = (
        {modelID: $model}
        | if $effort != "" then
            .capabilities.reasoning = {supported: true, effort: [$effort]}
            | .variants = [{id: $effort, body: {reasoning: {effort: $effort}}}]
          else . end
        | if $routing != {} then .body.provider = $routing else . end
      )
    else . end
')

started=$SECONDS
printf 'Council review: starting %s\n' "$model" >&2

if [[ $no_source -eq 1 ]]; then
  # Isolated excerpt-only run: clean HOME and tools denied, forwarding only proxy/TLS vars.
  # shellcheck disable=SC2016
  run_isolated='
    while IFS= read -r -d "" setting; do
      if [[ -z $setting ]]; then exec opencode "$@"; fi
      export "$setting"
    done
    exit 1
  '
  cd "$work/scratch"
  {
    printf '%s\0' "OPENROUTER_API_KEY=$key"
    for name in HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy \
      SSL_CERT_FILE SSL_CERT_DIR NODE_EXTRA_CA_CERTS; do
      if [[ -n ${!name:-} ]]; then
        printf '%s\0' "$name=${!name}"
      fi
    done
    printf '\0%s' "$prompt"
  } |
    env -i PATH="$PATH" HOME="$work/home" PWD="$PWD" OPENCODE_CONFIG_CONTENT="$config" \
      OPENCODE_DISABLE_PROJECT_CONFIG=1 bash -c "$run_isolated" \
      bash "${args[@]}"
else
  # Normal repo review: inherit the user's configured OpenCode rules, tools, and plugins.
  cd "$source_dir"
  if [[ $config != '{}' ]]; then
    OPENROUTER_API_KEY="$key" OPENCODE_CONFIG_CONTENT="$config" opencode "${args[@]}" <<< "$prompt"
  else
    OPENROUTER_API_KEY="$key" opencode "${args[@]}" <<< "$prompt"
  fi
fi |
  tee "$work/events.jsonl" |
  jq --unbuffered -Rr '
    fromjson?
    | if .type == "step_start" then "OpenCode started a response step"
      elif .type == "text" then "OpenCode received a response block"
      elif .type == "error" then "OpenCode reported an error (checking for recovery)"
      else empty end
    | "Council review: " + .
  ' >&2 || status=$?

# OpenCode can emit a provider error as a JSON event and still exit zero.
# It can also recover from an error and produce a successful text response.
if ! jq -ser --argjson status "${status:-0}" '
  reduce .[] as $event ({text: [], error: null};
    if $event.type == "error" then .error = $event.error.message | .text = []
    elif $event.type == "text" then .text += [$event.part.text] | .error = null
    else . end)
  | if .error then error(.error)
    elif $status != 0 or (.text | length) == 0 then error("OpenCode returned no successful review")
    else .text[] end
' "$work/events.jsonl"; then
  die "review failed for $model after $((SECONDS - started))s"
fi
printf 'Council review: completed %s in %ss\n' "$model" "$((SECONDS - started))" >&2
