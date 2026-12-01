# shellcheck shell=bash
# Slow checks that build the staged flake and compare it with the running system.

# Fails if a file read from the private repo is missing in its pinned commit.
check_private_files_exist() {
  # A missing private file still builds, and leaves a dangling symlink.
  private=$(nix eval --impure --raw --expr "(builtins.getFlake \"$flake\").inputs.private.outPath" 2>"$log") ||
    die_with_log "the flake does not evaluate"
  while IFS= read -r path; do
    [ -e "$private$path" ] || die "$path is not in the pinned private commit, run nix flake update private"
  # Both spellings: inputs.private + "/path", and the fallback helper's private "/path" (modules/flake/lib.nix).
  done < <(grep -rhE --include='*.nix' '^[^#]*(inputs\.private \+|\bprivate) "/' "$staged/modules" |
    grep -oE '(inputs\.private \+|\bprivate) "/[^"]+"' | cut -d'"' -f2 | sort -u)
}

# Fails if any host does not build, and keeps this machine's build for check_config_is_active.
build_all_hosts() {
  this_build=""
  hosts=$(nix eval --raw "$flake#nixosConfigurations" --apply 'c: builtins.concatStringsSep " " (builtins.attrNames c)' 2>"$log") ||
    die_with_log "cannot list the hosts in this flake"
  for host in $hosts; do
    out=$(nix build --no-link --print-out-paths "$flake#nixosConfigurations.$host.config.system.build.toplevel" 2>"$log") ||
      die_with_log "$host does not build"
    [ "$host" != "$(hostname)" ] || this_build=$out
  done
}

# Fingerprints a system, ignoring paths that change with every edit, even a comment.
system_state() {
  nix-store -qR "$1" | grep -vE -- '-(etc|etc-nix-registry\.json|nixos-system-.*|source)$' | sort
  # tr drops the null bytes that bash would otherwise warn about and discard anyway.
  find "$1/" -maxdepth 1 -type f | sort | xargs cat | tr -d '\0' |
    sed -E 's#/nix/store/[a-z0-9]{32}-(etc|nixos-system-[^/" ]*)#\1#g'
}

# Fails unless the built config is active, with the same fstab and no failed services.
check_config_is_active() {
  if [ -z "$this_build" ]; then
    [ "${SKIP_TEST_CHECK:-0}" = 1 ] && exit 0
    die "$(hostname) is not in this flake, so nothing checks what is active (SKIP_TEST_CHECK=1 to override)"
  fi

  # The boot default, not the running system: `test` must not hide a mount change.
  cmp -s "$this_build/etc/fstab" /nix/var/nix/profiles/system/etc/fstab ||
    risky "fstab differs from the boot default, a wrong mount can stop the machine booting"

  if [ "${SKIP_TEST_CHECK:-0}" != 1 ]; then
    [ "$(system_state "$this_build")" = "$(system_state /run/current-system)" ] ||
      die "this config is not active, run: sudo nixos-rebuild test --flake .#$(hostname) (SKIP_TEST_CHECK=1 to override)"
    failed_units=$(systemctl --failed --no-legend --no-pager)
    [ -z "$failed_units" ] || die "failed services: $failed_units (SKIP_TEST_CHECK=1 to override)"
  fi

  [ "$(readlink "$this_build/kernel")" = "$(readlink /run/booted-system/kernel)" ] &&
    [ "$(readlink "$this_build/initrd")" = "$(readlink /run/booted-system/initrd)" ] ||
    echo "pre-commit: warning: kernel or initrd changed, test does not run them and they need a reboot" >&2
}
