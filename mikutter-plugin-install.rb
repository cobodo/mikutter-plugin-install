#!/usr/bin/env ruby
# frozen_string_literal: true

require 'fileutils'
require 'optparse'
require 'tmpdir'
require 'yaml'

module MikutterPluginInstall
  class Error < StandardError; end

  # プラグインの一覧を読み、まだ入っていないものをgitで取得する。
  # 一覧は次のような .mikutter.yml で、depends.pluginにあるものがインストールの対象になる。
  #
  #   depends:
  #     plugin:
  #     - foo
  #     - bar
  #   plugin_urls:
  #     foo:
  #       url: owner/repo  # GitHubのリポジトリ
  #       branch: gtk3     # 省略可
  #     bar:
  #       url: owner/0123456789abcdef
  #       type: gist       # gitなら、urlにはgitで取得できる場所をそのまま書く
  class Installer
    SPEC_FILE = '.mikutter.yml'

    # プラグイン名はディレクトリ名になるので、別の場所を指せる文字を許さない
    PLUGIN_NAME = /\A\w[\w-]*\z/
    GITHUB_REPOSITORY = %r{\A[\w-]+/\w[\w.-]*\z}
    GIST = %r{\A(?:[\w-]+/)?(\h+)\z}

    # ==== Args
    # [directory] プラグインをインストールするディレクトリ
    # [out:] 経過の出力先
    def initialize(directory, out: $stdout)
      @directory = directory
      @out = out
    end

    # _source_ にある一覧のプラグインを、まとめてインストールする。
    # 一部が失敗しても、残りのインストールは続ける。
    # ==== Args
    # [source] GitHubのowner/repo、gitのURL、または手元のファイルかディレクトリ
    # ==== Return
    # 失敗したものがなければ真
    # ==== Raise
    # [MikutterPluginInstall::Error] 一覧を読めなかった
    def install_all(source)
      list = load_list(source)
      urls = list['plugin_urls'] || {}
      results = plugin_names(list).to_h { |name| [name, install(name, urls[name])] }
      report(results)
      results.values.none?(:failed)
    end

    private

    def install(name, entry)
      raise Error, 'プラグイン名として使えない文字が含まれています' unless PLUGIN_NAME.match?(name)
      if installed?(name)
        @out.puts "#{name}: インストール済み"
        return :skipped
      end
      unless entry.is_a?(Hash) && entry['url']
        # mikutterに付属するプラグインに依存していることもあるので、失敗にはしない
        @out.puts "#{name}: 取得元が一覧に書かれていないので、何もしません"
        return :unknown
      end
      url = git_url(entry['url'].to_s, entry['type'])
      @out.puts "#{name}: #{url} から取得しています"
      # 途中で失敗したものをmikutterが読み込まないように、別の場所に取得してから移す
      in_temporary_directory do |tmp|
        path = File.join(tmp, name)
        git_clone(url, path, branch: entry['branch'])
        raise Error, "#{name}.rb が見つかりません" unless FileTest.file?(File.join(path, "#{name}.rb"))
        FileUtils.mv(path, File.join(@directory, name))
      end
      :installed
    rescue Error, SystemCallError => err
      @out.puts "#{name}: 失敗しました: #{err.message}"
      :failed
    end

    def installed?(name)
      FileTest.exist?(File.join(@directory, name))
    end

    def load_list(source)
      local = FileTest.directory?(source) ? File.join(source, SPEC_FILE) : source
      return parse_list(local) if FileTest.file?(local)
      in_temporary_directory do |tmp|
        path = File.join(tmp, 'list')
        git_clone(GITHUB_REPOSITORY.match?(source) ? git_url(source, nil) : source, path)
        parse_list(File.join(path, SPEC_FILE))
      end
    end

    def parse_list(path)
      list = YAML.safe_load_file(path, permitted_classes: [Symbol])
      raise Error, "プラグインの一覧ではありません: #{path}" unless list.is_a?(Hash)
      list
    rescue Psych::Exception, SystemCallError => err
      raise Error, "一覧を読めませんでした: #{err.message}"
    end

    def plugin_names(list)
      depends = list['depends']
      names = depends['plugin'] if depends.is_a?(Hash)
      Array(names).map { |name| Array(name).first.to_s }.uniq
    end

    def git_url(url, type)
      case type
      when nil, 'github'
        return "https://github.com/#{url}.git" if GITHUB_REPOSITORY.match?(url)
      when 'gist'
        return "https://gist.github.com/#{Regexp.last_match(1)}.git" if GIST.match(url)
      when 'git'
        return url
      end
      raise Error, "取得元の書き方が正しくありません: #{url} (type: #{type || 'なし'})"
    end

    def git_clone(url, path, branch: nil)
      options = ['--quiet']
      options << "--branch=#{branch}" if branch
      case system('git', 'clone', *options, '--', url, path)
      when nil
        raise Error, 'gitを実行できませんでした。gitをインストールしてください'
      when false
        raise Error, "#{url} を取得できませんでした"
      end
    end

    # 取得したものを最後に移すだけで済むように、インストール先と同じ場所に作る。
    # 名前が . で始まるディレクトリは、プラグインとして読み込まれない。
    def in_temporary_directory(&)
      FileUtils.mkdir_p(@directory)
      Dir.mktmpdir('.install-', @directory, &)
    end

    def report(results)
      count = results.values.tally
      @out.puts "インストール: #{count.fetch(:installed, 0)}件、インストール済み: #{count.fetch(:skipped, 0)}件、取得元なし: #{count.fetch(:unknown, 0)}件、失敗: #{count.fetch(:failed, 0)}件"
      installed = results.select { |_, result| result == :installed }.keys
      if installed.any? { |name| FileTest.exist?(File.join(@directory, name, 'Gemfile')) }
        @out.puts '追加のgemが必要なプラグインがあります。mikutterのディレクトリで bundle install を実行してください'
      end
      @out.puts 'mikutterを再起動すると有効になります' unless installed.empty?
    end
  end
end

if $PROGRAM_NAME == __FILE__
  $stdout.sync = true
  confroot = ENV.fetch('MIKUTTER_CONFROOT') { File.join(Dir.home, '.mikutter') }
  parser = OptionParser.new do |opt|
    opt.banner = "Usage: #{File.basename(__FILE__)} [options] <owner/repo | git URL | path to .mikutter.yml>"
    opt.on('--confroot=DIR', 'mikutterの設定ディレクトリ (省略時は MIKUTTER_CONFROOT か ~/.mikutter)') { |dir| confroot = dir }
  end

  begin
    sources = parser.parse(ARGV)
    abort parser.help if sources.size != 1
    installer = MikutterPluginInstall::Installer.new(File.join(File.expand_path(confroot), 'plugin'))
    exit installer.install_all(sources.first)
  rescue OptionParser::ParseError, MikutterPluginInstall::Error => err
    abort err.message
  end
end
