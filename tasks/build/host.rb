# frozen_string_literal: true

require 'rubygems'

module Build
  # The machine the build runs on. Binaries are only ever built natively, so this is also the platform they target.
  #
  module Host
    # @return [String] `darwin`, `linux` or `mingw`, as extensions.yml names OS-specific sections.
    #
    def self.os
      local_os = Gem::Platform.local.os
      local_os.start_with?('mingw') ? 'mingw' : local_os
    end

    # RubyGems spells the same CPU differently by OS (`x64` on Windows, `arm64` on macOS), so extensions.yml uses
    # one name per CPU family.
    #
    # @return [String] `x86_64`, `aarch64`, `x86` or `arm`, as extensions.yml names CPU-specific sections.
    #
    def self.architecture
      case Gem::Platform.local.cpu
      when 'x64', 'x86_64', 'amd64' then 'x86_64'
      when 'arm64', 'aarch64'       then 'aarch64'
      else Gem::Platform.local.cpu
      end
    end

    # RubyGems treats a bare `x86_64-linux` gem as installable on both glibc and musl systems, so Linux gems always
    # name their C library to keep a glibc build off Alpine. That name is only ever `gnu` or `musl`, as the sqlite3
    # gem's are: RubyGems installs an `arm-linux-gnu` gem on 32-bit ARM, whose local platform is `arm-linux-eabihf`.
    # `Gem::Platform.local` includes the macOS version, which would restrict a darwin gem to that one release.
    #
    # @return [Gem::Platform] The platform a gem built on this machine is published for.
    #
    def self.gem_platform
      local = Gem::Platform.local

      case os
      when 'darwin' then Gem::Platform.new([local.cpu, 'darwin', nil])
      when 'linux'  then Gem::Platform.new([local.cpu, 'linux', c_library])
      else local
      end
    end

    # @return [String] `musl` on a musl system such as Alpine, otherwise `gnu`.
    #
    def self.c_library
      Gem::Platform.local.version.to_s.start_with?('musl') ? 'musl' : 'gnu'
    end

    # @return [Array<String>] The compiler flags that produce a loadable shared library.
    #
    def self.shared_library_flags
      os == 'darwin' ? ['-dynamiclib'] : ['-shared']
    end

    # @return [String] The C compiler to run. RubyInstaller's MSYS2 toolchain provides `gcc` but not always `cc`.
    #
    def self.compiler
      ENV.fetch('CC') { os == 'mingw' ? 'gcc' : 'cc' }
    end
  end
end
