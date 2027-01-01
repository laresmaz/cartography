# nixos-commit [--force] [--unstable] <flake> <message>: tests the staged config, commits it so the full hook runs, then switches to it.

stable_profile=/nix/var/nix/profiles/system-profiles/stable
# main's build waiting for its boot check; the menu shows it as "NixOS [Alpha-unstable]".
alpha_profile=/nix/var/nix/profiles/system-profiles/Alpha-unstable
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nixos-commit"

# Colours only on a terminal, so logs and pipes stay plain.
if [ -t 2 ]; then
  blue=$'\033[34m' green=$'\033[32m' yellow=$'\033[33m' red=$'\033[31m' magenta=$'\033[1;35m' reset=$'\033[0m'
else
  blue="" green="" yellow="" red="" magenta="" reset=""
fi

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
  step "📝 Committing: $message"
  # The pre-commit hook rejects config commits without this marker.
  NIXOS_COMMIT=1 git -C "$repo" commit -m "$message"
  switch_config
  ok "🎉 All done: committed and switched. Enjoy!"
  if [ "$stable_behind" = 1 ]; then
    alert "🚨 The stable entry is behind main. Reboot into \"NixOS [Alpha-unstable]\" and the next nixos-commit makes it stable."
  fi
}

# Message helpers: a stage starting, good news, things to know, a caution, a red flag, and a stop.
step() { printf '\n%s%s%s\n' "$magenta" "$*" "$reset" >&2; }
ok() { printf '%s✅ %s%s\n' "$green" "$*" "$reset" >&2; }
info() { printf '%sℹ️  %s%s\n' "$blue" "$*" "$reset" >&2; }
warn() { printf '%s⚠️  %s%s\n' "$yellow" "$*" "$reset" >&2; }
alert() { printf '%s%s%s\n' "$red" "$*" "$reset" >&2; }
fail() {
  printf '%s❌ %s%s\n' "$red" "$*" "$reset" >&2
  exit 1
}

# Requires exactly a flake and a non-empty message.
check_arguments() {
  if [ "$#" -ne 2 ] || [ -z "$2" ]; then
    printf '%s❌ usage: nixos-commit [--force] [--unstable] <flake> <message>%s\n' "$red" "$reset" >&2
    exit 2
  fi
}

# Requires the hook to be active, something staged, and nothing unstaged.
check_repo_is_ready() {
  if [ -z "$(git -C "$repo" config core.hooksPath)" ]; then
    fail "No git hook is active 🪝 Turn it on with: git -C $repo config core.hooksPath scripts/hooks"
  fi
  if git -C "$repo" diff --cached --quiet; then
    fail "Nothing staged yet 🫙 Add your changes with git add first."
  fi
  # nixos-rebuild reads the working tree, so unstaged edits would be tested but not committed.
  if ! git -C "$repo" diff --quiet; then
    fail "There are unstaged changes 🙈 They would be tested but not committed, so stage or stash them first."
  fi
}

# Makes main the "NixOS [stable]" entry once its exact build has booted here; until then, offers it as "NixOS [Alpha-unstable]" and refuses to run without --unstable.
update_stable() {
  stable_behind=0
  # Over HTTPS, so a broken SSH agent can't block the rebuild that would fix it; the repo is public.
  git -C "$repo" -c url.https://github.com/.insteadOf=git@github.com: fetch --quiet origin main
  main_rev="$(git -C "$repo" rev-parse origin/main)"
  stable_rev="$(cat "$state_dir/stable-rev" 2>/dev/null || true)"
  if [ "$main_rev" = "$stable_rev" ]; then
    ok "🛡️  The stable entry matches main (${main_rev:0:7})"
    return 0
  fi

  step "🏗️  Building main at ${main_rev:0:7} for the stable entry"
  main_out="$(nix build --no-link --print-out-paths "git+file://$(realpath "$repo")?rev=$main_rev#nixosConfigurations.$host.config.system.build.toplevel")"
  # nix-env won't create the folder, and a fresh install doesn't have it.
  sudo mkdir -p "${stable_profile%/*}"
  if [ "$(readlink -f /run/booted-system)" = "$main_out" ]; then
    # The boot menu picks this up at the switch below.
    sudo nix-env -p "$stable_profile" --set "$main_out"
    sudo rm -f "$alpha_profile" "$alpha_profile"-*-link
    mkdir -p "$state_dir"
    echo "$main_rev" >"$state_dir/stable-rev"
    ok "🛡️  Main at ${main_rev:0:7} booted fine here, so it's now \"NixOS [stable]\""
    return 0
  fi

  stable_behind=1
  if [ "$(readlink -f "$alpha_profile")" != "$main_out" ]; then
    sudo nix-env -p "$alpha_profile" --set "$main_out"
  fi
  if [ "$unstable" != 1 ]; then
    # Without a switch later in this run, the menu needs rewriting now to show the Alpha-unstable entry.
    sudo /nix/var/nix/profiles/system/bin/switch-to-configuration boot
    info "Main's new build is in the boot menu as \"NixOS [Alpha-unstable]\""
    fail "The stable entry is behind main 🧗 Reboot into \"NixOS [Alpha-unstable]\" and run this again, or rerun with --unstable."
  fi
  # Shows every change since the last stable entry, files included, since a hijacked main can still have a harmless description.
  info "📜 Changes on main since the last stable entry:"
  if [ -n "$stable_rev" ]; then
    git -C "$repo" --no-pager log --stat "$stable_rev..$main_rev"
  else
    git -C "$repo" --no-pager log --stat -1 "$main_rev"
  fi
  read -r -p "${yellow}⚠️  Main has these unchecked changes. Continue anyway? [y/N] ${reset}" answer
  [ "$answer" = y ] || fail "Stopped 👋 Nothing was changed."
}

# Runs the hook's fast checks first, so a change the commit would reject never goes live.
run_static_checks() {
  step "🔍 Running the quick checks"
  (cd "$(git -C "$repo" rev-parse --show-toplevel)" && "$(git rev-parse --git-path hooks/pre-commit)" --static)
  ok "Quick checks passed"
}

# Activates the config without making it the boot default, and stops if any service failed.
test_config() {
  log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nixos-commit"
  mkdir -p "$log_dir"
  log="$log_dir/$(date +%F-%H%M%S).log"
  step "🧪 Trying the new config without making it permanent"
  info "Log: $log"
  sudo nixos-rebuild test --flake "$flake" 2>&1 | tee "$log"

  failed="$(systemctl --failed --no-legend --no-pager)"
  if [ -n "$failed" ]; then
    warn "These services failed:"
    printf '%s\n' "$failed" >&2
    fail "Not committing 🛑 Your last commit is untouched. Check the log above."
  fi
  ok "The new config runs fine"
}

# Makes the committed config the boot default.
switch_config() {
  step "🔁 Switching to the new config"
  if ! sudo nixos-rebuild switch --flake "$flake" 2>&1 | tee -a "$log"; then
    fail "Committed, but the switch failed 😬 Check the log: $log"
  fi
}

main "$@"
