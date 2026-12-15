# Sourced by the disposable driver and by the installed acceptance trial.
shikigami_live_trial() {
  local trial="$1"
  local pg_bin="${2:-}"
  local work="$trial/live"
  local agents seed base declaration before branch run_id review_id report digest_id kind
  umask 077
  mkdir "$work"
  export XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state"
  agents="$XDG_CONFIG_HOME/shikigami/agents"
  seed='Fixture for the standalone operator.'
  git init -q "$work/repo"
  cd "$work/repo"
  git config user.name "Install Trial"
  git config user.email trial@example.invalid
  git config commit.gpgSign false
  printf '%s\n' "$seed" > README.md
  git add README.md
  git commit -qm 'test: seed operator fixture'
  base=$(git rev-parse HEAD)

  claude --version
  shikigami-local new install-digest --every '* * * * *'
  printf '\nUse the workspace file-read tool to read README.md. Quote its first line in your report.\n' \
    >> "$agents/skills/install-digest/SKILL.md"
  shikigami-local grant install-digest --in "$PWD"
  shikigami-local doctor --workspace "$PWD"
  shikigami-migrate verify
  shikigami-migrate verify-schema
  shikigami-local run install-digest --no-confirm | tee "$work/digest.log"

  local reports=( "$XDG_STATE_HOME/shikigami/reports/install-digest/"*.md )
  [[ ${#reports[@]} == 1 && -f "${reports[0]}" ]]
  grep -F "$seed" "${reports[0]}"
  report=${reports[0]##*/}
  digest_id=${report%-0.md}
  shikigami-local runs "$digest_id"
  shikigami-local ledger --run "$digest_id" --limit 1000 --json > "$work/digest.jsonl"
  jq -es 'any(.[]; .kind == "cli-session.started" and .payload.vendor == "claude-code") and
    any(.[]; .kind == "authority.decided" and .payload.decision == "allowed" and
      (.payload.resource | contains("workspace.read@")))' "$work/digest.jsonl"

  shikigami-local new install-edit
  declaration="$agents/install-edit.dhall"
  sed -i.bak 's/R\.reads/R.edits/' "$declaration"
  printf '\nUse workspace tools to check status, create only TRIAL.md containing "accepted", commit it once as "test: add trial", and report the change.\n' \
    >> "$agents/skills/install-edit/SKILL.md"
  shikigami-local grant install-edit --in "$PWD"
  shikigami-agent-run --agent "$declaration" --workspace "$PWD" --no-confirm \
    --set approval.require_outputs=local.report | tee "$work/pending.log"
  run_id=$(awk '/^Run .* waits for approval:$/ {print $2}' "$work/pending.log")
  review_id=$(awk '/^  shikigami-local approvals resolve / {print $4}' "$work/pending.log")
  [[ -n "$run_id" && -n "$review_id" ]]
  shikigami-local approvals pending | grep -F "$review_id" | grep -F local.report
  branch=$(git branch --list 'shikigami/install-edit/*' --format='%(refname:short)')
  before=$(git rev-parse --verify "$branch^{commit}")
  shikigami-local ledger --run "$run_id" --limit 1000 --json > "$work/before.jsonl"
  jq -es 'any(.[]; .kind == "commit.created") and
    all(.[]; .kind != "output.delivered")' "$work/before.jsonl"
  report="$XDG_STATE_HOME/shikigami/reports/install-edit/$run_id-0.md"
  [[ ! -e "$report" ]]

  if [[ "$pg_bin" ]]; then
    "$pg_bin/pg_ctl" -D "$trial/data" -m fast -l "$trial/server.log" -w restart
    shikigami-local approvals pending | grep -F "$review_id" | grep -F local.report
  fi

  shikigami-local approvals resolve "$review_id"
  if shikigami-local approvals resolve "$review_id" > "$work/duplicate.log" 2>&1; then
    printf 'Unexpected duplicate approval\n' >&2
    return 1
  fi
  grep -E "no pending approval $review_id|approval $review_id was already resolved" "$work/duplicate.log"
  shikigami-agent-run --agent "$declaration" --resume "$run_id" --no-confirm \
    --set approval.require_outputs=local.report
  shikigami-local runs "$run_id"
  shikigami-local ledger --run "$run_id" --limit 1000 --json > "$work/after.jsonl"
  [[ $(git rev-list --count "$base..$branch") == 1 ]]
  [[ $(git diff --name-only "$base" "$branch") == TRIAL.md ]]
  [[ $(git show "$branch:TRIAL.md") == accepted ]]
  [[ $(git rev-parse "$branch") == "$before" && $(git rev-parse HEAD) == "$base" ]]
  [[ -s "$report" ]]
  for kind in commit.created cli-session.started cli-session.restarted; do
    diff -u <(jq -Sc --arg kind "$kind" 'select(.kind == $kind) | .payload' "$work/before.jsonl") \
      <(jq -Sc --arg kind "$kind" 'select(.kind == $kind) | .payload' "$work/after.jsonl")
  done
  diff -u <(jq -Sc 'select(.kind == "authority.decided" and .payload.action != "emit_output") | .payload' "$work/before.jsonl") \
    <(jq -Sc 'select(.kind == "authority.decided" and .payload.action != "emit_output") | .payload' "$work/after.jsonl")
  jq -es '
    def events($kind): map(select(.kind == $kind));
    (events("commit.created") | length) == 1 and
    (events("cli-session.started") | map(select(.payload.vendor == "claude-code")) | length) == 1 and
    (events("output.delivered") | length) == 1 and
    (events("authority.decided") | map(select(.payload.decision == "allowed" and
      (.payload.resource | test("workspace.git@[^/]*/[^/]*commit$")))) | length) == 1
  ' "$work/after.jsonl"
  printf 'Verified digest %s and approval recovery %s with one commit and one report.\n' "$digest_id" "$run_id"
}
