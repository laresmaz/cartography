# shellcheck shell=bash
# Fast checks on the staged files alone; nixos-commit runs these through --static.

# Password hashes, private keys and age keys; scripts/publish.sh reuses it.
# shellcheck disable=SC2016 # the $ signs are literal, part of the hash prefixes
SECRET_PATTERN='"\$(y|6|2[aby])\$[^"]{20,}|BEGIN [A-Z ]*PRIVATE KEY|AGE-SECRET-KEY-1'

# Fails if a staged .nix file is unformatted, has unused code or lint warnings.
lint_staged_nix_files() {
  # Never `nix fmt`: it rewrites files nobody touched.
  while IFS= read -r file; do
    for tool in "alejandra --check -q" "deadnix --fail" "statix check"; do
      $tool "$staged/$file" >/dev/null 2>&1 || die "$file fails $tool"
    done
  done < <(git diff --cached --no-renames --name-only --diff-filter=d -- '*.nix' ':!*hardware-configuration.nix')
}

# Fails on untracked modules, or conflict markers and whitespace errors.
check_staged_tree_is_sane() {
  # Nix builds from the git tree, so an untracked module silently does not exist.
  untracked=$(git ls-files --others --exclude-standard -- modules)
  [ -z "$untracked" ] || die "untracked files under modules/: $untracked"
  git diff --cached --check >/dev/null || die "conflict markers or whitespace errors, see git diff --cached --check"
}

# Fails if gitleaks or the pattern search finds a secret in the staged changes.
reject_staged_secrets() {
  # Never prints the match, so a secret stays out of the terminal.
  nix run nixpkgs#gitleaks -- git --staged --pre-commit --redact --no-banner --log-level error >"$log" 2>&1 ||
    die_with_log "gitleaks found a secret or could not run"
  # Held in a variable: piped into grep -q, a large diff fails with SIGPIPE under
  # pipefail and the secret passes. This file is left out because it holds the pattern.
  added=$(git diff --cached --no-renames -U0 -- . ':!scripts/hooks/checks/staged.sh' | grep '^+')
  grep -qiE "$SECRET_PATTERN" <<<"$added" &&
    die "a password hash, private key or age key is staged"
}

# Fails on boot, disk, firewall, root login or SSH key changes unless ALLOW_RISKY=1.
confirm_risky_changes() {
  grep -E '(^|/)(disko|hardware-configuration|bootloader-uefi|boot)\.nix$' <<<"$files" >"$log" &&
    risky "boot or disk file changed, this can stop the machine booting: $(tr '\n' ' ' <"$log")"
  nix_changes=$(git diff --cached --no-renames -U0 -- '*.nix' | grep -vE '^(\+\+\+|---)|^[-+][[:space:]]*#')
  grep -qE '^[-+].*\b(boot|fileSystems|disko)\b' <<<"$nix_changes" &&
    risky "a boot or disk setting changed, this can stop the machine booting"
  grep -E '^\+.*(REPLACE-ME|PermitRootLogin[[:space:]]*=[[:space:]]*"[^n]|firewall\.enable[[:space:]]*=[[:space:]]*false|openFirewall[[:space:]]*=[[:space:]]*true|stateVersion[[:space:]]*=)|^-.*(authorizedKeys|ssh-(ed25519|rsa)|hashedPassword)' \
    <<<"$nix_changes" >/dev/null && risky "REPLACE-ME, root login, firewall, stateVersion, or a removed SSH key or password in the diff"
}
