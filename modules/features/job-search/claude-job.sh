# claude-job [--test] <prompt>: starts today's job-search session, answerable from the phone.
# $claude, the claude feature's wrapper, is set by default.nix.

main() {
  read_mode "$@"
  cd "$HOME/Github/cartography-private/jobsearch"
  # The name is always passed: --remote-control's name is optional and would swallow the prompt.
  # The ~/Github wrapper adds --agent dev first; the later --agent job-search wins.
  exec "$claude" --agent job-search --chrome --remote-control "Empleo${test_tag}$(date +%F)" "$prompt"
}

# Sets prompt and test_tag; --test never reaches claude, it becomes JOB_TEST=1 and a [TEST] prompt instead.
read_mode() {
  test_tag=" "
  if [ "${1:-}" = "--test" ]; then
    test_tag=" TEST "
    # job-tracker refuses to write under JOB_TEST, and the agent reads [TEST] as no submits.
    export JOB_TEST=1
    shift
  fi
  # Every word, in case `ghostty -e` re-splits "daily search".
  prompt="$*"
  if [ -z "$prompt" ]; then
    echo "usage: claude-job [--test] <prompt>" >&2
    exit 2
  fi
  [ "$test_tag" = " " ] || prompt="[TEST] $prompt"
}

main "$@"
