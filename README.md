# NINA Installer

The NINA Installer is a small Composer package containing the `nina` CLI. It is
intended to live in its own Git repository (`mrjohnmain/nina-installer`), separate
from the NINA Laravel package and the centrally managed site configuration.

## Install

For a private Bitbucket repository, configure Composer's global VCS repository once:

```bash
composer global config repositories.nina-installer vcs git@ssh.bitbucket.org:mrjohnmain/nina-installer.git
composer global require mrjohnmain/nina-installer:dev-main
```

If the package is published to Packagist or a private Composer registry, the first
repository configuration step is unnecessary.

Ensure Composer's global `vendor/bin` directory is on `PATH`.

## Commands

```bash
nina new my-site
nina init
nina status
nina update
nina dev enable /absolute/path/to/nina
nina dev disable
```

`nina new` creates a Laravel 13 project, clones `nina-config` as a normal Git
checkout (not a submodule), then runs its `init` script. Each site retains its own
Composer and npm lockfiles.

`nina init` reinitialises an existing NINA site/deployment checkout by cloning the
managed configuration if it is absent and running its safe-link/install script. It
refuses to replace ordinary Laravel root manifests; use `nina new` for a fresh site.

`nina update` fast-forwards the clean configuration checkout, compares the old and
new Composer root requirements, and updates only changed direct packages (plus
their dependency graph), and refreshes `mrjohnmain/nina` itself so package-level
Composer dependency changes are picked up even when the root constraint is unchanged. If only non-dependency Composer metadata changed, it
refreshes the lock metadata without updating package versions. The normal NINA
compile script synchronises the npm lockfile only when the central npm manifest
changes, runs `npm ci`, and builds the assets.

The update command backs up the site's Composer/npm lockfiles and previous config
commit. If an update or build fails, it attempts to reset the config checkout,
restore the lockfiles, reinstall the previous dependencies and rebuild. If rollback
also fails, it exits with code 2 and reports the backup location for inspection.

## Local NINA development

`nina dev enable /path/to/nina` creates an ignored local Composer manifest and lock
file that use a Composer path repository with symlinked package source. It does not
modify the centrally managed `composer.json` or production lockfile. Run Composer
commands with `COMPOSER=composer.nina-dev.json` while in this mode. `nina dev disable`
removes the local override and reinstalls from the normal site lockfile.

## Configuration repository

The default configuration remote is `git@ssh.bitbucket.org:mrjohnmain/nina-config.git`.
Override it with `NINA_CONFIG_REPOSITORY` when testing another remote.

This is a prototype. Validate it on disposable sites and with the actual private
repositories before installing it globally or using it on production sites.
