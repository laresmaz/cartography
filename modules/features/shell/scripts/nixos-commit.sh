# nixos-commit [--force] <flake> <message>: tests the staged config, commits it so the full hook runs, then switches to it.

main() {
  if [ "${1:-}" = "--force" ]; then
    # The pre-commit hook reads this, so risky boot, disk and login changes go through.
    export ALLOW_RISKY=1
    shift
  fi
  check_arguments "$@"

  flake="$1"
  message="$2"
  repo="${flake%%#*}"

  check_repo_is_ready
  run_static_checks
  test_config
  # The pre-commit hook rejects config commits without this marker.
  NIXOS_COMMIT=1 git -C "$repo" commit -m "$message"
  switch_config
}

# Requires exactly a flake and a non-empty message.
check_arguments() {
  if [ "$#" -ne 2 ] || [ -z "$2" ]; then
    echo "usage: nixos-commit [--force] <flake> <message>" >&2
    exit 2
  fi
}

# Requires the hook to be active, something staged, and nothing unstaged.
check_repo_is_ready() {
  if [ -z "$(git -C "$repo" config core.hooksPath)" ]; then
    echo "nixos-commit: no hook active, run: git -C $repo config core.hooksPath scripts/hooks" >&2
    exit 1
  fi
  if git -C "$repo" diff --cached --quiet; then
    echo "nixos-commit: nothing staged" >&2
    exit 1
  fi
  # nixos-rebuild reads the working tree, so unstaged edits would be tested but not committed.
  if ! git -C "$repo" diff --quiet; then
    echo "nixos-commit: unstaged changes would be tested but not committed" >&2
    exit 1
  fi
}

# Runs the hook's fast checks first, so a change the commit would reject never goes live.
run_static_checks() {
  (cd "$(git -C "$repo" rev-parse --show-toplevel)" && "$(git rev-parse --git-path hooks/pre-commit)" --static)
}

# Activates the config without making it the boot default, and stops if any service failed.
test_config() {
  log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nixos-commit"
  mkdir -p "$log_dir"
  log="$log_dir/$(date +%F-%H%M%S).log"
  echo "nixos-commit: log at $log"
  sudo nixos-rebuild test --flake "$flake" 2>&1 | tee "$log"

  failed="$(systemctl --failed --no-legend --no-pager)"
  if [ -n "$failed" ]; then
    printf 'nixos-commit: failed units, not committing:\n%s\n' "$failed" >&2
    exit 1
  fi
}

# Makes the committed config the boot default.
switch_config() {
  if ! sudo nixos-rebuild switch --flake "$flake" 2>&1 | tee -a "$log"; then
    echo "nixos-commit: committed, but the switch failed" >&2
    exit 1
  fi
}

main "$@"
