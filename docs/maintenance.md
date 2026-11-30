# Maintenance

How to move the gem's pinned sources forward when upstream changes. The Upstream Check workflow
(`.github/workflows/upstream-check.yaml`) compares the pins in `extensions.yml` with upstream every week and opens an
issue labelled `upstream` listing what has changed. Whoever picks that issue up, a person or an agent, follows this
document and opens a pull request. Nobody merges their own maintenance pull request, and nothing here publishes the gem.

## The pins

`extensions.yml` pins three things, and `rake vendor` downloads exactly what they name into `vendor/`:

- **`release`**: the SQLite release whose headers every extension compiles against, and the default source of each
  extension. Its `sha3_256` is the SHA3-256 of the `sqlite-src-*.zip` archive, as sqlite.org's download page lists it.
- **`trunk.commit`**: one commit in SQLite's Git mirror, <https://github.com/sqlite/sqlite>, used by every extension
  with `from: trunk`. The mirror tags each release as `version-X.Y.Z`.
- **`bundled.zlib`**: the zlib release compiled into `Compress`, `SQLAR` and `ZipFile`, with the SHA-256 of its
  tarball.

An extension may only come from trunk if its source declares its own pre-1.0 version, as vec1 does, or its entry gives
a `trunk_reason`. A `trunk_reason` is reserved for a fix to wrong results, a crash or a hang that no release contains
yet. `rake vendor:verify` enforces both, along with each extension's `minimum_sqlite`.

## Re-pinning

Make every change in `extensions.yml` and let `rake vendor` regenerate `vendor/`. Never edit `vendor/` by hand.

1. **A new SQLite release.** Set `release.version`, `release.url` and `release.sha3_256` from the issue, or from the
   "Download product data for scripts to read" comment in <https://sqlite.org/download.html>.
2. **New trunk commits, or a new release.** Set `trunk.commit` to the `master` commit the issue names, which was the
   head of the mirror's `master` when the check ran.
3. **Each trunk-pinned extension**, whenever either pin moves, except vec1 while it reports a pre-1.0 version:
   - Compare its file in the new release with the same file at the trunk commit, for example with
     `https://github.com/sqlite/sqlite/compare/version-X.Y.Z...<commit>` or the file's history on the mirror.
   - If every fix its `trunk_reason` describes is in the release, remove `from: trunk` and `trunk_reason` so it
     returns to the release.
   - If the trunk-only changes still include a fix of the kind the trunk rule allows, keep it on trunk and update
     `trunk_reason` to name that fix.
   - Changes of any other kind, such as new features or refactoring, never justify staying on trunk.
4. **A new zlib release.** Set `bundled.zlib.version`, `url` and `sha256`. Take the SHA-256 from the release's assets
   on <https://github.com/madler/zlib/releases> and check it against the downloaded tarball. Keep `sources` in step with
   the release's `.c` files, adding or removing entries only where the release itself has.
5. Run `bundle exec rake vendor`. It downloads and checks every pin, then runs `rake vendor:verify`. When verify
   reports a `minimum_sqlite` mismatch, set the value it names.
6. Run `bundle exec rake spec`, which compiles every extension and smoke-tests it, and `bundle exec rubocop`.
7. Update `README.md` to match: the "Needs SQLite" column for any changed `minimum_sqlite`, and the vec1 note if
   vec1's behaviour or index format has changed.

A trunk commit that makes a trunk-pinned file call an SQLite API newer than the pinned release fails to compile. Pin
the newest commit before that change instead, and say so in the pull request.

Leave the gem's version alone; it changes when a release is cut. Don't add or remove extensions either. If upstream
has added, renamed or retired one, note it in the pull request for a maintainer to decide, under the scope rule in
`CLAUDE.md`.

## The pull request

Describe each pin that moved and why, link the upstream commits or release notes behind each `trunk_reason` added,
kept or removed, and call out anything a maintainer should decide, such as a vec1 change that means rebuilding indexes.
Continuous integration then builds and tests the change on every platform.

## Running it with Copilot

Assigning an `upstream` issue to Copilot starts its coding agent on this document.
`.github/workflows/copilot-setup-steps.yml` installs Ruby and the bundle before the agent starts. The agent's firewall
blocks hosts it does not know, so the repository's Copilot cloud agent settings must allow `sqlite.org` and `zlib.net`;
the trunk files come from `raw.githubusercontent.com`, which Copilot allows by default. GitHub holds workflow runs on
Copilot's pull requests until a maintainer approves them.
