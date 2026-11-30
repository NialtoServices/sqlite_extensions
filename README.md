# SQLite Extensions

Precompiled builds of SQLite's own production-ready loadable extensions, including the `vec1` vector search extension,
`spellfix`, `generate_series` and `zipfile`, packaged so they can be loaded into the
[sqlite3 gem](https://github.com/sparklemotion/sqlite3-ruby) without a compiler.

This gem is unofficial and is not affiliated with or endorsed by the SQLite project. It compiles SQLite's published
source code unchanged.

## Installation

Add the gem to your `Gemfile`:

```ruby
gem 'sqlite_extensions'
```

Or install it directly:

```sh
$ gem install sqlite_extensions
```

The gem ships precompiled binaries for each supported platform (see [Platforms](#platforms)), so installing it never
needs a C compiler.

## Usage

Each extension is a constant under `SQLiteExtensions` that responds to `#to_path`, which is the interface the sqlite3
gem (v2.4.0 or newer) accepts wherever it loads an extension. Pass extensions when opening a database:

```ruby
require 'sqlite3'
require 'sqlite_extensions'

database = SQLite3::Database.new('app.sqlite3', extensions: [SQLiteExtensions::Vec1, SQLiteExtensions::Spellfix])
```

Or load them into a database that is already open:

```ruby
database.enable_load_extension(true)
database.load_extension(SQLiteExtensions::Series)
database.enable_load_extension(false)

database.execute('SELECT value FROM generate_series(1, 3)') # => [[1], [2], [3]]
```

Extensions are loaded per connection, so load them into every connection that uses them. `SQLiteExtensions::EXTENSIONS`
lists every extension the gem packages.

### Rails

Rails' SQLite adapter takes an `extensions:` list in `config/database.yml`.

**Rails 8.1 and newer** accept the constant's name directly:

```yaml
development:
  adapter: sqlite3
  database: storage/development.sqlite3
  extensions:
    - SQLiteExtensions::Vec1
    - SQLiteExtensions::Spellfix
```

**Rails 8.0** passes each entry through as a file path, so use ERB to ask the constant for its path:

```yaml
development:
  adapter: sqlite3
  database: storage/development.sqlite3
  extensions:
    - <%= SQLiteExtensions::Vec1.to_path %>
    - <%= SQLiteExtensions::Spellfix.to_path %>
```

Bundler loads the gem when Rails boots, so neither form needs a `require`.

## Extensions

Each extension's full usage is documented in the header comment of its source file, under `vendor/sqlite/ext/`.

| Constant      | Provides                                                                                        | Needs SQLite |
|---------------|-------------------------------------------------------------------------------------------------|--------------|
| `AnyCollSeq`  | A stand-in, BINARY-like collation for any collation a schema names but the connection lacks     | 3.7.16       |
| `AppendVFS`   | The `apndvfs` VFS, for a database appended to the end of another file, such as an executable    | 3.7.16       |
| `Base64`      | `base64()`, converting between blobs and Base64 text                                            | 3.8.7        |
| `Base85`      | `base85()`, converting between blobs and Base85 text                                            | 3.8.7        |
| `CksumVFS`    | The `cksmvfs` VFS, which checksums every page of a database (see [Cautions](#cautions))         | 3.10.0       |
| `Completion`  | `completion()`, suggesting completions for partially typed SQL                                  | 3.24.0       |
| `Compress`    | `compress()` and `uncompress()`, using zlib                                                     | 3.8.7        |
| `CSV`         | The `csv` virtual table, reading CSV text or files (see [Security](#security))                  | 3.24.0       |
| `Decimal`     | Arbitrary-precision decimal arithmetic on text values, and the `decimal` collation              | 3.25.0       |
| `Eval`        | `eval()`, which runs SQL text and returns its output (see [Security](#security))                | 3.44.0       |
| `FileIO`      | `readfile()`, `writefile()`, `realpath()`, `lsmode()` and `fsdir()` (see [Security](#security)) | 3.8.7        |
| `FossilDelta` | `delta_create()`, `delta_apply()`, `delta_output_size()` and `delta_parse()`                    | 3.8.7        |
| `IEEE754`     | `ieee754()` and related functions, converting floats to and from their binary parts             | 3.7.16       |
| `NextChar`    | `next_char()`, the characters that can follow a prefix in a vocabulary table, for autocomplete  | 3.8.7        |
| `Percentile`  | `percentile()`, `median()`, `percentile_cont()` and `percentile_disc()`                         | 3.25.0       |
| `Prefixes`    | `prefixes()`, every prefix of a string                                                          | 3.8.7        |
| `Regexp`      | The `REGEXP` operator, `regexp()` and the case-insensitive `regexpi()`                          | 3.8.7        |
| `Series`      | `generate_series()`                                                                             | 3.8.7        |
| `SHA1`        | `sha1()`, `sha1b()` and `sha1_query()`                                                          | 3.44.0       |
| `SHA3`        | `sha3()` and `sha3_query()`                                                                     | 3.44.0       |
| `Spellfix`    | The `spellfix1` virtual table for fuzzy word matching, and `editdist3()`                        | 3.8.7        |
| `SQLAR`       | `sqlar_compress()` and `sqlar_uncompress()`, for SQLite Archive files                           | 3.8.7        |
| `ToType`      | `tointeger()` and `toreal()`, lossless conversions that return NULL otherwise                   | 3.7.16       |
| `UInt`        | The `UINT` collation, which sorts embedded numbers numerically (`file9` before `file10`)        | 3.7.16       |
| `UnionVTab`   | The `unionvtab` and `swarmvtab` virtual tables, reading many tables, across files, as one       | 3.8.7        |
| `UUID`        | `uuid()`, `uuid_str()` and `uuid_blob()`                                                        | 3.7.16       |
| `Vec1`        | [vec1](https://sqlite.org/vec1) approximate nearest-neighbour vector search (see below)         | 3.38.0       |
| `ZipFile`     | The `zipfile` virtual table and `zipfile()` aggregate, reading and writing ZIP archives         | 3.20.0       |
| `ZOrder`      | `zorder()` and `unzorder()`, Morton codes for multi-dimensional indexing                        | 3.7.16       |

**vec1 is a draft.** Its upstream documentation is marked as a draft, and it reports itself as version 0.8. Expect its
behaviour to change between versions of this gem, and rebuild vec1 indexes after upgrading. Its version string does not
change with each fix, so `SELECT vec1_info()` cannot tell you which build you have; the SQLite commit it was built from
is recorded in this gem's `extensions.yml`.

### What is not included

The gem packages every extension SQLite publishes that is production-ready and not superseded. Left out are:

- **Test, debugging and diagnostic code:** `btreeinfo`, `diskused`, `explain`, `memstat`, `noop`, `qpvtab`,
  `randomjson`, `remember`, `rot13`, `showauth`, `stmt`, `stmtrand`, `strdup`, `templatevtab`, `tmstmpvfs`,
  `urifuncs`, `vfsstat`, `vtablog` and `wholenumber`, as well as `closure`, which upstream disables outside test builds.
- **Superseded extensions:** `amatch` and `fuzzer`, by `spellfix`.
- **Code that is not a loadable extension:** `basexx`, which bundles `base64` and `base85` for SQLite's shell, and
  `vtshim`, a helper for C programs.
- **Extensions that cannot be built as loadable extensions:** R*Tree and Geopoly, which call SQLite internals, and
  FTS3/FTS4, whose successor FTS5 is built into the SQLite the sqlite3 gem ships. ICU needs the ICU library.

## Compatibility

What matters is the SQLite library loaded into your Ruby process, which is not the same thing as your database file.
That library comes bundled with the sqlite3 gem, unless the gem was installed with `--enable-system-libraries`, in which
case it is the operating system's. `SQLite3::SQLITE_LOADED_VERSION` reports which version you have.

An extension works with any SQLite at least as new as the newest API function it calls, which is the "Needs SQLite"
column above, so this gem's version does not need to match the sqlite3 gem's. Loading an extension into an older
SQLite would crash the process, so `#to_path` checks the loaded version first and raises
`SQLiteExtensions::IncompatibleSQLite` instead. It raises `SQLiteExtensions::UnsupportedPlatform` when there is no
binary for the current platform.

## Platforms

| Platform             | Runs on                                                |
|----------------------|--------------------------------------------------------|
| `arm64-darwin`       | macOS 11 or newer on Apple silicon                     |
| `x86_64-darwin`      | macOS 11 or newer on Intel                             |
| `x86_64-linux-gnu`   | x86_64 Linux with glibc 2.14 or newer                  |
| `aarch64-linux-gnu`  | ARM64 Linux with glibc 2.17 or newer                   |
| `x86-linux-gnu`      | 32-bit x86 Linux with glibc 2.3.2 or newer             |
| `arm-linux-gnu`      | 32-bit ARMv7 Linux with glibc 2.4 or newer (see below) |
| `x86_64-linux-musl`  | x86_64 Linux with musl, such as Alpine                 |
| `aarch64-linux-musl` | ARM64 Linux with musl, such as Alpine                  |
| `x86-linux-musl`     | 32-bit x86 Linux with musl                             |
| `arm-linux-musl`     | 32-bit ARMv7 Linux with musl (see below)               |
| `x64-mingw-ucrt`     | 64-bit Windows with RubyInstaller 3.1 or newer         |

On any other platform the gem still installs, so a Gemfile shared with such a machine still resolves, but it carries no
binaries there, and `#to_path` raises `SQLiteExtensions::UnsupportedPlatform`. Choosing the right platform gem needs
RubyGems 3.3.22 or newer, which the gem requires.

The 32-bit ARM builds need an ARMv7 processor with hardware floating point, so they run on a Raspberry Pi 2 or newer
but not on an original Raspberry Pi or Pi Zero, which are ARMv6.

On x86_64, vec1 contains both a plain build and an AVX2 build, and picks one when it loads by checking the CPU, so it
runs on processors without AVX2. `Compress`, `SQLAR` and `ZipFile` have zlib compiled in, so they need nothing from the
system.

## Security

Four extensions give SQL access beyond the database. Load them only into connections that need them, and never into a
connection that runs SQL built from untrusted input:

- **`FileIO`** reads and writes any file the process can, and lists directories.
- **`CSV`** reads any file the process can (`CREATE VIRTUAL TABLE temp.t USING csv(filename='/etc/passwd')`).
- **`ZipFile`** reads and writes ZIP archives by filename.
- **`Eval`** runs any SQL passed to it as a value, so a string that reaches it becomes SQL that runs.

Upstream stops a database's own schema, such as a trigger or view, from using any of these four, so opening an
untrusted database file cannot trigger them. SQL your application runs, including any SQL injection, can.

## Cautions

- **`CksumVFS` becomes the default VFS for the whole process** as soon as it is loaded into any connection, as upstream
  intends. It only checksums databases set up for it, with 8 reserved bytes per page; others pass through unchanged.
- **`AppendVFS` registers the `apndvfs` VFS for the whole process**, used only by databases opened with `vfs=apndvfs`.
- **`AnyCollSeq` is for reading.** An index written under its stand-in collation is out of order for the real one.
- **On Windows, `writefile()` cannot create missing parent directories in a path that starts with a drive letter**,
  such as `C:/data/new/file.txt`. It can for a relative path or one without the drive, such as `/data/new/file.txt`.
  This is an upstream bug shared by every Windows build of `fileio`, including SQLite's own shell.

## Development

The build is driven by `extensions.yml`, which pins the sources and describes how to compile and smoke-test each
extension.

```sh
$ bundle exec rake vendor         # download the pinned sources into vendor/
$ bundle exec rake compile        # compile every extension for this machine
$ bundle exec rake spec           # compile, then run the specs, including a smoke test of every binary
$ bundle exec rake native_gem     # compile, then build this machine's platform gem into pkg/
```

Every extension compiles against the headers from the pinned SQLite release, so a source that calls a newer SQLite API
fails to build. An extension's source comes from that release unless it declares its own pre-1.0 version, as vec1 does,
or its catalogue entry gives a `trunk_reason`, which is reserved for fixes to wrong results, crashes and hangs that no
release contains yet; either may be pinned to a commit on SQLite's trunk instead. `rake vendor:verify`, which runs
before every compile, checks the vendored files against these pins and rules and checks each recorded minimum SQLite
version against the API functions the source calls.

Continuous integration builds and tests the gem on every platform above, natively apart from 32-bit ARM, which runs
under emulation. It installs each platform gem into a clean environment, loads every extension from it, and keeps the
gems as workflow artifacts.

Each week, the Upstream Check workflow compares the pins with upstream and opens an issue when SQLite, its trunk or zlib
has moved on. [docs/maintenance.md](docs/maintenance.md) describes how to move the pins forward.

To release, set `SQLiteExtensions::VERSION` in `lib/sqlite_extensions/constants.rb` and push a matching tag, such as
`v0.2.0`. The Release workflow builds and tests every gem as continuous integration does, then waits for a maintainer
to approve the `rubygems` environment before publishing them to RubyGems.org through trusted publishing, each with a
Sigstore attestation of the workflow run that built it.

## Licence

This gem's own code is released under the [MIT License](LICENSE). The SQLite source code it compiles, in
`vendor/sqlite`, is in the public domain, as each file's header states. `Compress`, `SQLAR` and `ZipFile` include
[zlib](https://zlib.net), © Jean-loup Gailly and Mark Adler, under the zlib licence in `vendor/zlib/LICENSE`.
