#!/usr/bin/env bash
# Builds the public repo's first commit: this tree as one commit with no history, on a branch named public.
# Checks it for secrets and personal details, then prints the steps to publish; pushing stays with you.
set -euo pipefail

BRANCH=public
# Where the secret pattern itself is written down, so a search would only find itself.
PATTERN_FILES=(':!scripts/hooks/checks/staged.sh')

main() {
  cd "$(git rev-parse --show-toplevel)"
  # shellcheck source=scripts/hooks/checks/staged.sh
  source scripts/hooks/checks/staged.sh # for SECRET_PATTERN, the one the pre-commit hook blocks
  check_ready
  confirm_rotated
  build_branch
  check_branch || { git branch -D "$BRANCH" >/dev/null; exit 1; }
  print_next_steps
}

# Refuses uncommitted changes, an existing public branch, or a commit identity that would publish a private email.
check_ready() {
  [ -z "$(git status --porcelain)" ] || die "commit or stash your changes first; the public commit is HEAD's tree"
  ! git rev-parse --verify -q "$BRANCH" >/dev/null || die "a '$BRANCH' branch already exists; delete it to start again"
  email=$(git config user.email)
  [[ "$email" == *@users.noreply.github.com ]] ||
    die "git's user.email is $email, which every public commit would show; set your GitHub noreply address with
  git config user.email <id>+<user>@users.noreply.github.com"
}

# The old password hashes were readable in this repo's history, so they must be rotated before anything goes public.
confirm_rotated() {
  echo "Before publishing, rotate the passwords whose hashes were in git history (.claude/local/SECURITY.md, §1)."
  read -r -p "Done? [y/N] " answer || answer=""
  [ "$answer" = y ] || die "rotate them first"
}

# Makes one commit holding HEAD's tree and no parent, without touching the working tree or running hooks.
build_branch() {
  commit=$(git commit-tree "HEAD^{tree}" -m "Initial public commit")
  git branch "$BRANCH" "$commit"
  echo "Built $BRANCH: one commit, $(git ls-tree -r --name-only "$BRANCH" | wc -l) files."
}

# Searches the new commit with the hook's pattern and with gitleaks, and for the private email; prints only file names.
check_branch() {
  local ok=0 tree
  if git grep -lIiE "$SECRET_PATTERN" "$BRANCH" -- . "${PATTERN_FILES[@]}"; then
    echo "publish: the files above match the secret pattern" >&2
    ok=1
  fi
  if git grep -lI '@gmail\.com' "$BRANCH" -- .; then
    echo "publish: the files above still hold a Gmail address" >&2
    ok=1
  fi
  tree=$(mktemp -d)
  git archive "$BRANCH" | tar -x -C "$tree"
  if ! nix run nixpkgs#gitleaks -- dir "$tree" --redact --no-banner --log-level error; then
    echo "publish: gitleaks found something (shown redacted above)" >&2
    ok=1
  fi
  rm -r "$tree"
  [ "$ok" = 0 ] && echo "Checks passed: no secret pattern, no Gmail address, gitleaks clean."
  return "$ok"
}

# The GitHub side: old commits stay reachable by id on GitHub, so the repo is recreated rather than force-pushed.
print_next_steps() {
  cat <<EOF

Next, by hand:
  1. On GitHub, delete laresmaz/cartography (or rename it and keep it private), then create an empty one.
  2. git push -u origin $BRANCH:main
  3. Make the new repo public, and delete the old local branches once it is there.
EOF
}

die() {
  echo "publish: $*" >&2
  exit 1
}

main "$@"
