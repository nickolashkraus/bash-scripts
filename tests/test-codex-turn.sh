#!/usr/bin/env bash
set -euo pipefail
# A tmux stub: the pane's title, command and screen come from files, and an
# Enter starts a turn in the session file when `start-on-enter` exists.
cat >bin/tmux <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
case $1 in
  display-message)
    case ${!#} in
      '#{pane_current_command}') cat "${PWD}/pane-command" ;;
      '#{pane_title}') cat "${PWD}/title" ;;
    esac
    ;;
  capture-pane) cat "${PWD}/screen" ;;
  send-keys)
    if [[ $4 == -l ]]; then
      printf '%s' "$5" >>"${PWD}/typed"
    else
      echo enter >>"${PWD}/enters"
      if [[ -f ${PWD}/start-on-enter ]]; then
        rm "${PWD}/start-on-enter"
        echo '{"type":"event_msg","payload":{"type":"task_started","turn_id":"t3","root_turn_id":"t3"}}' \
          >>"${ROLLOUT}"
      fi
    fi
    ;;
esac
STUB
chmod +x bin/tmux

thread=01aa-thread
sessions="${HOME}/.codex/sessions/2026/12/08"
mkdir -p "${sessions}"
ROLLOUT="${sessions}/rollout-2026-12-08T10-00-00-${thread}.jsonl"
export ROLLOUT
cat >"${HOME}/.codex/session_index.jsonl" <<EOF
{"id":"01aa-old","thread_name":"issues"}
{"id":"${thread}","thread_name":"issues"}
{"id":"01aa-other","thread_name":"Codex-W"}
EOF
cat >"${ROLLOUT}" <<'EOF'
{"type":"session_meta","payload":{"id":"01aa-thread"}}
{"type":"event_msg","payload":{"type":"task_started","turn_id":"t1","root_turn_id":"t1"}}
{"type":"response_item","payload":{"type":"message","text":"quoting \"task_complete\" and \"task_started\" here"}}
{"type":"event_msg","payload":{"type":"task_started","turn_id":"sub","root_turn_id":"t1"}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":"sub","root_turn_id":"t1","last_agent_message":"child"}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":"t1","root_turn_id":"t1","last_agent_message":"STATUS: done\nline two"}}
{"type":"event_msg","payload":{"type":"task_started","turn_id":"t2","root_turn_id":"t2"}}
EOF
echo codex >pane-command
echo 'issues | master' >title
echo '› Ask Codex to do anything' >screen

# The pane resolves to the newest thread of its name; quoted event names and
# child turns are ignored.
[[ $("${REPO}/codex-turn" state %1) == 'working t2' ]]
# Mid-turn, Codex prefixes a spinner glyph to the title.
echo '⠇ issues | master' >title
[[ $("${REPO}/codex-turn" state %1) == 'working t2' ]]
echo 'issues | master' >title
[[ $("${REPO}/codex-turn" wait %1 t1 0) == $'STATUS: done\nline two' ]]

# A running turn times out; an unknown turn is an error.
set +e
"${REPO}/codex-turn" wait %1 t2 0 2>/dev/null
[[ $? == 2 ]] || exit 1
"${REPO}/codex-turn" wait %1 nope 0 2>/dev/null
[[ $? == 1 ]] || exit 1

# send refuses a session that is mid-turn.
"${REPO}/codex-turn" send %1 hello 2>/dev/null
[[ $? == 2 ]] || exit 1
set -e
[[ ! -f typed ]]

# An interrupted turn exits 3.
echo '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"t2","root_turn_id":"t2","reason":"interrupted"}}' \
  >>"${ROLLOUT}"
[[ $("${REPO}/codex-turn" state %1) == 'idle t2' ]]
set +e
"${REPO}/codex-turn" wait %1 t2 0 2>/dev/null
[[ $? == 3 ]] || exit 1

# send refuses a prompt that holds a draft.
echo '› Stop using l' >screen
"${REPO}/codex-turn" send %1 hello 2>/dev/null
[[ $? == 2 ]] || exit 1
set -e
[[ ! -f typed ]]

# send types the message, presses Enter once and prints the new turn.
echo '› Ask Codex to do anything' >screen
touch start-on-enter
[[ $("${REPO}/codex-turn" send %1 'Claude to Codex: go') == t3 ]]
[[ $(cat typed) == 'Claude to Codex: go' ]]
[[ $(wc -l <enters) -eq 1 ]]

# A pane that is not running Codex is refused.
echo zsh >pane-command
set +e
"${REPO}/codex-turn" state %1 2>/dev/null
[[ $? == 1 ]] || exit 1
set -e
echo ok
