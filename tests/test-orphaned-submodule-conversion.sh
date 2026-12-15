#!/usr/bin/env bash
set -euo pipefail

INSTALLER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
ROOT="$TMP/site"
mkdir -p "$ROOT/nina-config" "$ROOT/.git/modules"
git -C "$ROOT" init -q
git -C "$ROOT/nina-config" init -q
git -C "$ROOT/nina-config" config user.email test@example.com
git -C "$ROOT/nina-config" config user.name Test
echo config > "$ROOT/nina-config/README.md"
git -C "$ROOT/nina-config" add README.md
git -C "$ROOT/nina-config" commit -qm initial
git -C "$ROOT/nina-config" remote add origin git@github.com:mrjohnmain/nina-config.git
echo preserved > "$ROOT/nina-config/local-change.txt"

# Recreate the legacy submodule metadata layout from the reported site.
mv "$ROOT/nina-config/.git" "$ROOT/.git/modules/nina-config"
printf 'gitdir: ../.git/modules/nina-config\n' > "$ROOT/nina-config/.git"
git config --file "$ROOT/.git/modules/nina-config/config" core.worktree ../../../nina-config

# Load the installer function definitions without invoking its CLI dispatcher.
awk '/^\$command = \$argv\[1\]/{exit} {print}' "$INSTALLER_DIR/bin/nina" > "$TMP/test.php"
cat >> "$TMP/test.php" <<'PHP'
$root = $argv[1];
$config = $root . '/nina-config';
if (!convertOrphanedSubmoduleGitMetadata($root, $config)) exit(10);
$actualRoot = capture(['git', '-C', $config, 'rev-parse', '--show-toplevel']);
$remote = capture(['git', '-C', $config, 'remote', 'get-url', 'origin']);
$status = capture(['git', '-C', $config, 'status', '--short']);
if (realpath($actualRoot) !== realpath($config)) exit(11);
if ($remote !== 'git@github.com:mrjohnmain/nina-config.git') exit(12);
if (!str_contains($status, '?? local-change.txt')) exit(13);
if (is_file($config . '/.git')) exit(14);
if (!is_dir($config . '/.git')) exit(15);
if (trim((string) shell_exec('git -C ' . escapeshellarg($config) . ' config --get core.worktree 2>/dev/null')) !== '') exit(16);
echo "PASS: standalone Git root, origin, history and working-tree changes preserved; obsolete core.worktree removed.\n";
PHP
php "$TMP/test.php" "$ROOT"
