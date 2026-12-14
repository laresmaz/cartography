# nixos-commit [--force] [--unstable] <flake> <message>: tests the staged config, commits it so the full hook runs, then switches to it.

stable_profile=/nix/var/nix/profiles/system-profiles/stable
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nixos-commit"

main() {
  unstable=0
  while [ "${1:-}" = "--force" ] || [ "${1:-}" = "--unstable" ]; do
    # The pre-commit hook reads ALLOW_RISKY, so risky boot, disk and login changes go through.
    [ "$1" = "--force" ] && export ALLOW_RISKY=1
    [ "$1" = "--unstable" ] && unstable=1
    shift
  done
  check_arguments "$@"

  flake="$1"
  message="$2"
  repo="${flake%%#*}"
  host="${flake#*#}"

  check_repo_is_ready
  update_stable
  run_static_checks
  test_config
  # The pre-commit hook rejects config commits without this marker.
  NIXOS_COMMIT=1 git -C "$repo" commit -m "$message"
  switch_config
  if [ "$stable_behind" = 1 ]; then
    printf '\033[31mnixos-commit: the stable entry is still behind main. Merge this unchanged and reboot into it, and the next nixos-commit makes it stable.\033[0m\n' >&2
  fi
}

# Requires exactly a flake and a non-empty message.
check_arguments() {
  if [ "$#" -ne 2 ] || [ -z "$2" ]; then
    echo "usage: nixos-commit [--force] [--unstable] <flake> <message>" >&2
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

# Makes main the "NixOS (stable)" entry once its exact build has booted here; until then, refuses to run without --unstable.
update_stable() {
  stable_behind=0
  git -C "$repo" fetch --quiet origin main
  main_rev="$(git -C "$repo" rev-parse origin/main)"
  stable_rev="$(cat "$state_dir/stable-rev" 2>/dev/null || true)"
  [ "$main_rev" = "$stable_rev" ] && return 0

  echo "nixos-commit: building main at ${main_rev:0:7} for the stable entry"
  main_out="$(nix build --no-link --print-out-paths "git+file://$(realpath "$repo")?rev=$main_rev#nixosConfigurations.$host.config.system.build.toplevel")"
  if [ "$(readlink -f /run/booted-system)" = "$main_out" ]; then
    # The boot menu picks this up at the switch below.
    sudo nix-env -p "$stable_profile" --set "$main_out"
    mkdir -p "$state_dir"
    echo "$main_rev" >"$state_dir/stable-rev"
    echo "nixos-commit: main at ${main_rev:0:7} has booted here, it is now the stable entry"
    return 0
  fi

  stable_behind=1
  if [ "$unstable" != 1 ]; then
    echo "nixos-commit: the stable entry is behind main, and main's build has not booted here. Reboot into it, or rerun with --unstable." >&2
    exit 1
  fi
  # Shows every change since the last stable entry, files included, since a hijacked main can still have a harmless description.
  if [ -n "$stable_rev" ]; then
    git -C "$repo" --no-pager log --stat "$stable_rev..$main_rev"
  else
    git -C "$repo" --no-pager log --stat -1 "$main_rev"
  fi
  read -r -p "nixos-commit: main has these unchecked changes. Continue? [y/N] " answer
  [ "$answer" = y ] || exit 1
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
