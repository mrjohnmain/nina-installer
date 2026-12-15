# NINA Installer

The NINA Installer provides the `nina` command for creating, migrating and maintaining NINA-driven Laravel sites. It is intended to live in its own private repository, `mrjohnmain/nina-installer`.

The three repositories have separate responsibilities:

- **`mrjohnmain/nina`** — the Laravel package and its PHP/frontend source.
- **`mrjohnmain/nina-config`** — the single shared site configuration: Composer/npm dependency definitions, Vite configuration, build scripts and asset publishing.
- **`mrjohnmain/nina-installer`** — the CLI that creates and maintains sites.

`nina-config` is deliberately **not version-selected per site**. Every site follows the remote repository's default branch. This avoids configuration drift and means a central configuration fix is rolled out consistently when sites run `nina update`. The NINA Laravel package is also centrally pinned: every managed site uses the `dev-main` branch.

## Requirements

- PHP 8.3 or later, with Composer
- Git and SSH access to the private GitHub repositories
- Node.js 22.12 or later and npm
- A Laravel 13-compatible PHP environment for newly created sites
- Composer's global `vendor/bin` directory on the shell `PATH`

## Install the CLI

Configure the private VCS repository and install the package globally:

```bash
composer global config repositories.nina-installer vcs git@github.com:mrjohnmain/nina-installer.git
composer global require mrjohnmain/nina-installer:dev-main
```

If the package is published to Packagist or a private Composer registry, use that repository instead. Confirm the command is available:

```bash
which nina
nina --help
```

If `nina` is not found, add the directory returned by this command to your `PATH`:

```bash
composer global config bin-dir --absolute
```

## Create a site

```bash
nina new my-site
```

Every site uses the `dev-main` Composer constraint for `mrjohnmain/nina`. Per-site NINA branch/version selection is not supported.

The command creates a Laravel 13 project, clones `nina-config` as a normal Git checkout in `nina-config/` (not a submodule), generates the site's local Composer/npm manifests, installs dependencies and builds the frontend bundles. The destination must not already exist.

After creation, configure `.env` and the database. Database migrations are never run automatically; run `php artisan migrate` when the database is ready.

## Migrate an existing Laravel site

Run the dry run first:

```bash
cd /path/to/existing-site
nina init --existing --dry-run
```

Then, when the report is acceptable:

```bash
nina init --existing
```

The migration:

1. Creates a timestamped `.nina-migration-backup-*` directory in the project root.
2. Retains the existing Composer/npm lockfiles.
3. Converts a registered `nina-config` submodule only when explicitly detached, and repairs the legacy orphaned-submodule metadata layout where `nina-config/.git` still points into the parent repository’s `.git/modules/nina-config`.
4. Clones the shared configuration if it is not already present.
5. Generates local `composer.json` and `package.json` files from the central manifests while preserving additional site-specific Composer/npm dependencies.
6. Replaces the site's Vite/build entry points with the centrally managed versions (the originals are in the backup).
7. Resolves Composer dependencies and builds the frontend assets.

The migration is intentionally explicit. It does not run on a plain `nina init` command, and it does not run database migrations. Keep the backup until the site has been tested. If migration fails, the backup is retained; restore the affected files from it before retrying. When repairing orphaned submodule metadata, the installer relocates only the verified `.git/modules/nina-config` repository into `nina-config/.git`; it preserves the checkout, branch, remote, commit history and working-tree changes. It refuses unrelated Git worktrees or ambiguous metadata.

The existing-site migration expects the site to be a Laravel application with a working `artisan` file. Review custom Vite plugins, custom build scripts and other bespoke tooling before migration: those files are backed up and replaced by the shared NINA versions. Site-specific Composer/npm packages are merged into the generated manifests, but custom scripts and Vite configuration require manual reconciliation.

## Initialise or repair a site

```bash
cd /path/to/site
nina init
```

This is intended for a new/incomplete site or an already managed NINA checkout. It safely reapplies managed configuration and runs Composer/npm installation and the frontend build. It refuses to replace ordinary, non-symlink Vite/build files; use the explicit `--existing` migration for an existing site's first conversion.

## Update a site

```bash
cd /path/to/site
nina update
```

If you are deliberately working with local modifications in either repository, you can bypass the pre-flight check: 

```bash
nina update --allow-dirty
```

This does not discard local changes. A conflicting Git update may still fail. A dirty local NINA checkout is never reset, cleaned, checked out or pulled by the installer. Composer still reconciles the site lockfile to the centrally pinned `dev-main` package reference. If an update fails, rollback restores the original manifests, lockfiles and `nina.json`, then uses `git reset --keep` to return the config checkout to its previous commit. It validates the restored Composer lockfile before attempting an install; an already-inconsistent legacy lockfile is restored without running Composer against it.

`nina update`:

- Checks both the managed `nina-config` checkout and any detected local Git checkout of `mrjohnmain/nina` for uncommitted or untracked changes.
- Refuses to update when either checkout is dirty, unless `--allow-dirty` is supplied. The bypass only skips this pre-flight check; it does not stash or discard local changes, and Git can still reject a conflicting pull. A dirty local NINA checkout is never modified by Git operations; Composer still updates the site's lock reference to `dev-main`.
- Recognises the former `mrjohnmain/nina-config` Bitbucket SSH/HTTPS remotes (including `ssh.bitbucket.org`) and switches `origin` to the canonical GitHub URL before fetching. Unknown remotes are never rewritten automatically.
- Fetches the remote default branch and verifies that its `scripts/sync-manifests.php` exists before changing the local checkout or site manifests. A missing script stops the update before site files are changed.
- On failure, restores the site's manifest and lockfile backups and uses `git reset --keep` to return the config checkout to its previous commit. It never uses `git reset --hard` during update rollback; conflicting local changes cause rollback to stop safely and retain the backup directory.
- Fetches the shared configuration's remote default branch and fast-forwards the local checkout to it. Sites do not select separate config branches or tags.
- Regenerates the site's local Composer/npm manifests from the shared manifests, retaining site-specific extra dependencies and enforcing the central `dev-main` NINA package constraint.
- Updates changed direct Composer requirements (with their dependency graph) and always explicitly updates `mrjohnmain/nina` to refresh its `dev-main` lock reference, including when a local NINA checkout is dirty.
- Clears compiled Blade views after dependency updates, allowing the PHP runtime to regenerate them under its own effective user identity, then synchronises the npm lockfile when required, runs `npm ci`, and builds the frontend assets.
- Backs up the previous config commit, manifests, `nina.json` and Composer/npm lockfiles. If the update/build fails, it restores those files and the previous config commit. Composer is only reinstalled if a dry-run confirms the restored manifest/lockfile pair is valid; this avoids making a pre-existing legacy lockfile mismatch worse.



### Laravel runtime file ownership

The installer does not hardcode web-server account names and does not recursively `chown` or `chmod` the site's runtime directories. The account running the updater may differ from the PHP-FPM/FrankenPHP worker account, and group write permission alone does not allow a process to set arbitrary modification timestamps on files owned by another user.

After a managed update (and after an existing-site migration), NINA runs `php artisan view:clear`. This removes stale compiled Blade templates; the next web request regenerates them as the actual PHP runtime user. The update also clears compiled views during rollback. The runtime account must have permission to create files in Laravel's writable directories, and the updater must be able to clear the compiled-views directory. If that operation fails, the update is treated as failed rather than silently ignoring the problem.

Do not solve this by applying blanket recursive permissions to the whole site. Configure the deployment's writable-directory ownership/group policy for `storage` and `bootstrap/cache` according to the actual PHP runtime and deployment user. This works with `_www`, `www-data`, `frankenphp`, and other account names without embedding those names in the installer.

A normal Composer dist installation of `mrjohnmain/nina` is not a Git checkout and has no working-tree changes to check. When the package is available as a local Git checkout (for example, through the vendor symlink, a Composer path repository, or `NINA_PACKAGE_PATH`), that checkout is checked too. Local development mode remains separately protected: disable it before running a managed update.

If rollback also fails, the command exits with status 2 and retains the backup files for manual recovery. After a successful update, review and commit `composer.lock` and `package-lock.json`. Do not deploy a failed update.

The update command does not automatically run database migrations or deploy the site.

## Inspect a site

```bash
nina status
```

This reports the site path, current `nina-config` branch/commit and dirty state, managed links, lockfile presence, local development mode and centrally pinned NINA package constraint (`dev-main`).

## Local NINA package development

Use a local checkout of the NINA Laravel package without changing the production Composer manifest/lockfile:

```bash
nina dev enable /absolute/path/to/nina
```

This creates `composer.nina-dev.json` and `composer.nina-dev.lock`, using a Composer path repository with symlinked package source. Run Composer commands in this mode with the alternate manifest:

```bash
COMPOSER=composer.nina-dev.json composer install
COMPOSER=composer.nina-dev.json composer update
```

Return to the site's normal lockfile:

```bash
nina dev disable
```

`nina update` is blocked while local development mode is enabled. Disable it first.

## How the shared manifests work

`nina-config/composer.json` and `nina-config/package.json` are the central dependency definitions. Each site's root `composer.json` and `package.json` are generated local manifests rather than symlinks. This is intentional: it allows each site to retain extra site-specific dependencies while central dependency changes continue to flow from `nina-config`. The NINA package requirement itself is always forced to `dev-main`.

The root Composer/npm manifests are ignored by the site's Git repository. Commit the durable state and lockfiles instead:

- `nina.json` — configuration policy and legacy package-selection state; managed sites normalise the package constraint to `dev-main`.
- `composer.lock` — exact PHP dependency versions.
- `package-lock.json` — exact Node dependency versions.

The `vite.config.js`, `compile` and `publish` entry points are symlinks into `nina-config`. The managed checkout itself is ignored by the site repository and has its own Git history.

## Configuration repository and environment

Default remote:

```text
git@github.com:mrjohnmain/nina-config.git
```

For testing another repository, set `NINA_CONFIG_REPOSITORY` before running `nina new` or `nina init`. Normal sites should use the same official repository and its default branch.

## Troubleshooting

- **`zsh: command not found: nina`** — install the Composer global package and add Composer's global `bin-dir` to `PATH`.
- **Composer cannot scan `database/seeds`** — ensure the shared `nina-config/composer.json` uses the current Laravel `database/seeders` conventions and no longer classmaps the obsolete `database/seeds` directory.
- **Tailwind import cannot be resolved** — run `nina update` so the shared npm manifest installs `tailwindcss` and `@tailwindcss/vite`; the shared Vite config loads the Tailwind Vite plugin.
- **`nina-config` or the local NINA package has changes** — inspect the listed files and commit/stash them before updating, or use `nina update --allow-dirty` when you intentionally want to proceed. The bypass does not remove changes.
- **Blade `touch(): Utime failed: Operation not permitted` after an update** — run `php artisan view:clear` and reload the site so PHP regenerates compiled views under its own runtime identity. The current installer does this automatically after updates. Ensure the PHP runtime can create files in `storage/framework/views`; do not rely on group-write permission to change timestamps on files owned by another user.
- **Composer/npm build fails** — retain the output and migration/update backup. Fix the underlying dependency or asset issue before deploying.

## Safety and rollout

Test the CLI and migration against disposable sites first. Then migrate one non-critical existing site and verify its pages, queues, scheduled tasks, assets, Composer dependencies and deployment process before migrating production sites. Keep each site's lockfiles under version control. The installer does not make private GitHub access, third-party package compatibility or production deployments automatic; those still require validation in the target environment.
