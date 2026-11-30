# frozen_string_literal: true

# Compares the pins in extensions.yml with upstream and prints, as Markdown for an issue, anything that has moved past
# them: a newer SQLite release, commits on SQLite's trunk touching a trunk-pinned file, or a newer zlib release. Prints
# nothing when every pin is current. Set GITHUB_TOKEN to raise GitHub's API rate limit.

require 'digest'
require 'json'
require 'net/http'
require_relative '../../tasks/build/catalogue'

# The difference between the catalogue's pins and upstream, and the issue body describing it.
#
class UpstreamCheck
  # @return [String] The page whose "Download product data for scripts to read" comment lists each release archive.
  #
  SQLITE_DOWNLOAD_PAGE_URL = 'https://sqlite.org/download.html'

  # @return [String] SQLite's official Git mirror on GitHub.
  #
  SQLITE_MIRROR_REPOSITORY = 'sqlite/sqlite'

  # @return [String] zlib's repository on GitHub, which publishes each release with its tarball.
  #
  ZLIB_REPOSITORY = 'madler/zlib'

  # @return [Integer] The most commits listed for one file before the list links to the file's history instead.
  #
  LISTED_COMMITS_PER_FILE = 15

  # Creates a new upstream check instance.
  #
  # @param catalogue  [Build::Catalogue] The catalogue whose pins are compared with upstream.
  # @param repository [String]           The `owner/name` of this gem's repository, for links in the issue.
  #
  def initialize(catalogue, repository:)
    @catalogue = catalogue
    @repository = repository
  end

  # @return [Boolean] `true` when no pin has fallen behind upstream.
  #
  def current?
    findings.values.all? { |finding| finding.nil? || finding.empty? }
  end

  # @return [String] The Markdown body for the issue describing every pin that has fallen behind.
  #
  def report
    sections = [summary_section, sqlite_section, trunk_section, zlib_section, instructions_section].compact
    "<!-- upstream-fingerprint: #{fingerprint} -->\n\n#{sections.join("\n\n")}\n"
  end

  private

  # @return [Hash] Each kind of upstream change, `nil` or empty when that pin is current.
  #
  def findings
    @findings ||= {
      sqlite_release: newer_sqlite_release,
      trunk_commits: newer_trunk_commits,
      zlib_release: newer_zlib_release
    }
  end

  # Identifies the upstream changes themselves, leaving out the mirror's `master` head, which moves whether or not a
  # pinned file changed, so a change is only ever reported once.
  #
  # @return [String] A digest of the reported releases and the newest commit to each changed file.
  #
  def fingerprint
    facts = [
      findings[:sqlite_release]&.fetch('version'),
      findings[:trunk_commits].transform_values { |commits| commits.first.fetch('sha') }.sort,
      findings[:zlib_release]&.fetch('version')
    ]

    Digest::SHA256.hexdigest(JSON.generate(facts))
  end

  # @return [Hash, nil] The newer release's `version`, `url` and `sha3_256`, or `nil` when the pin is current.
  #
  def newer_sqlite_release
    product_rows = fetch(SQLITE_DOWNLOAD_PAGE_URL).lines.map { |line| line.strip.split(',') }
    source_row = product_rows.find { |cells| cells[0] == 'PRODUCT' && cells[2].to_s.match?(%r{/sqlite-src-\d+\.zip\z}) }
    abort("#{SQLITE_DOWNLOAD_PAGE_URL} no longer lists a sqlite-src archive.") unless source_row

    _, version, relative_url, _, sha3 = source_row
    return if Gem::Version.new(version) <= Gem::Version.new(@catalogue.release.fetch('version'))

    { 'version' => version, 'url' => "https://sqlite.org/#{relative_url}", 'sha3_256' => sha3 }
  end

  # @return [Hash{String => Array<Hash>}] The mirror's commits after the pin to each trunk-pinned file, newest first,
  #                                       keyed by the file's path, for files with any.
  #
  def newer_trunk_commits
    pinned_at = github("repos/#{SQLITE_MIRROR_REPOSITORY}/commits/#{@catalogue.trunk_commit}")
                .dig('commit', 'committer', 'date')

    commits_by_path = trunk_paths.to_h do |path|
      commits = github(
        "repos/#{SQLITE_MIRROR_REPOSITORY}/commits?sha=master&path=#{path}&since=#{pinned_at}&per_page=100"
      )
      [path, commits.reject { |commit| commit.fetch('sha') == @catalogue.trunk_commit }]
    end

    commits_by_path.reject { |_path, commits| commits.empty? }
  end

  # @return [Hash, nil] The newer release's `version`, `url` and `sha256`, or `nil` when the pin is current.
  #
  def newer_zlib_release
    release = github("repos/#{ZLIB_REPOSITORY}/releases/latest")
    version = release.fetch('tag_name').delete_prefix('v')
    return if Gem::Version.new(version) <= Gem::Version.new(@catalogue.bundled.fetch('zlib').fetch('version'))

    tarball = release.fetch('assets').find { |asset| asset.fetch('name') == "zlib-#{version}.tar.gz" }
    sha256 = tarball&.dig('digest')&.delete_prefix('sha256:')
    { 'version' => version, 'url' => "https://zlib.net/zlib-#{version}.tar.gz", 'sha256' => sha256 }
  end

  # @return [Array<String>] The mirror paths of every file vendored from trunk.
  #
  def trunk_paths
    trunk_extensions = @catalogue.extensions.values.select { |attributes| attributes['from'] == 'trunk' }
    trunk_extensions.flat_map { |attributes| [attributes.fetch('source'), *attributes['companions']] }.uniq
  end

  # @return [String] The head of the mirror's `master`, which a re-pin moves `trunk.commit` to.
  #
  def master_head
    @master_head ||= github("repos/#{SQLITE_MIRROR_REPOSITORY}/commits/master").fetch('sha')
  end

  # @return [String] A table of each pin against upstream.
  #
  def summary_section
    zlib_version = @catalogue.bundled.fetch('zlib').fetch('version')

    <<~MARKDOWN.chomp
      Upstream has moved past the sources pinned in `extensions.yml`. Assign this issue to Copilot to have its coding
      agent open a pull request that moves the pins forward.

      | Pin | Pinned | Upstream |
      |---|---|---|
      | `release` | #{@catalogue.release.fetch('version')} | #{findings[:sqlite_release]&.fetch('version') || 'unchanged'} |
      | `trunk.commit` | `#{@catalogue.trunk_commit[0, 10]}` | `#{master_head[0, 10]}` (`master` when this check ran) |
      | `bundled.zlib` | #{zlib_version} | #{findings[:zlib_release]&.fetch('version') || 'unchanged'} |
    MARKDOWN
  end

  # @return [String, nil] The new SQLite release's pin values, or `nil` when there is none.
  #
  def sqlite_section
    release = findings[:sqlite_release]
    return unless release

    <<~MARKDOWN.chomp
      ## SQLite #{release.fetch('version')}

      - `release.version`: `#{release.fetch('version')}`
      - `release.url`: #{release.fetch('url')}
      - `release.sha3_256`: `#{release.fetch('sha3_256')}`

      Check each trunk-pinned extension against this release, under step 3 of the procedure.
    MARKDOWN
  end

  # @return [String, nil] The commits to each trunk-pinned file, or `nil` when there are none.
  #
  def trunk_section
    return if findings[:trunk_commits].empty?

    files = findings[:trunk_commits].map do |path, commits|
      listed = commits.first(LISTED_COMMITS_PER_FILE).map { |commit| commit_line(commit) }
      unlisted_count = commits.size - listed.size
      history_url = "https://github.com/#{SQLITE_MIRROR_REPOSITORY}/commits/master/#{path}"
      listed << "- …and #{unlisted_count} more in [its history](#{history_url})" if unlisted_count.positive?

      "### `#{path}`\n\n#{listed.join("\n")}"
    end

    "## Trunk commits to trunk-pinned files\n\nMove `trunk.commit` to `#{master_head}`.\n\n#{files.join("\n\n")}"
  end

  # @return [String, nil] The new zlib release's pin values, or `nil` when there is none.
  #
  def zlib_section
    release = findings[:zlib_release]
    return unless release

    <<~MARKDOWN.chomp
      ## zlib #{release.fetch('version')}

      - `bundled.zlib.version`: `#{release.fetch('version')}`
      - `bundled.zlib.url`: #{release.fetch('url')}
      - SHA-256 of the GitHub release's tarball: `#{release.fetch('sha256') || 'not published'}`
    MARKDOWN
  end

  # @return [String] What whoever works the issue should do.
  #
  def instructions_section
    procedure_url = "https://github.com/#{@repository}/blob/main/docs/maintenance.md"

    <<~MARKDOWN.chomp
      ## Instructions

      Follow [docs/maintenance.md](#{procedure_url}) to move the pins forward, and open one pull request that closes
      this issue. Do not merge the pull request or publish the gem.
    MARKDOWN
  end

  # @param  commit [Hash]   A commit from GitHub's API.
  # @return        [String] A Markdown list item linking to the commit, with its date and subject.
  #
  def commit_line(commit)
    sha = commit.fetch('sha')
    date = commit.dig('commit', 'committer', 'date').to_s[0, 10]
    subject = commit.dig('commit', 'message').to_s.lines.first.to_s.strip

    "- [`#{sha[0, 10]}`](https://github.com/#{SQLITE_MIRROR_REPOSITORY}/commit/#{sha}) #{date}: #{subject}"
  end

  # @param  path [String] A GitHub REST API path.
  # @return      [Object] The parsed JSON response.
  #
  def github(path)
    headers = { 'Accept' => 'application/vnd.github+json' }
    headers['Authorization'] = "Bearer #{ENV.fetch('GITHUB_TOKEN')}" if ENV.key?('GITHUB_TOKEN')

    JSON.parse(fetch("https://api.github.com/#{path}", headers))
  end

  # @param  url     [String]               The URL to request.
  # @param  headers [Hash{String=>String}] Extra request headers.
  # @return         [String]               The response body.
  #
  def fetch(url, headers = {})
    response = Net::HTTP.get_response(URI(url), headers)
    abort("#{url} returned HTTP #{response.code}.") unless response.is_a?(Net::HTTPSuccess)

    response.body
  end
end

check = UpstreamCheck.new(
  Build::Catalogue.load,
  repository: ENV.fetch('GITHUB_REPOSITORY', 'NialtoServices/sqlite_extensions')
)
puts check.report unless check.current?
