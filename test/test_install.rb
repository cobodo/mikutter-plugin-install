# frozen_string_literal: true

require 'test/unit'
require 'stringio'

require_relative '../mikutter-plugin-install'

class TC_MikutterPluginInstall < Test::Unit::TestCase
  def setup
    @root = Dir.mktmpdir
    @directory = File.join(@root, 'conf', 'plugin')
    @out = StringIO.new
    @installer = MikutterPluginInstall::Installer.new(@directory, out: @out)
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  test '一覧にあるプラグインをインストールする' do
    list = write_list('foo' => repository('foo'), 'bar' => repository('bar'))
    assert_true(@installer.install_all(list))
    assert_equal(%w[bar foo], installed)
    assert_path_exist(File.join(@directory, 'foo', 'foo.rb'))
  end

  test '既にあるものは触らない' do
    FileUtils.mkdir_p(File.join(@directory, 'foo'))
    assert_true(@installer.install_all(write_list('foo' => repository('foo'))))
    assert_empty(Dir.children(File.join(@directory, 'foo')))
    assert_equal(%w[foo], installed)
  end

  test '一部が失敗しても残りをインストールし、作りかけを残さない' do
    list = write_list(
      'missing' => { 'type' => 'git', 'url' => File.join(@root, 'nothing') },
      'nofile' => repository('nofile', file: 'other.rb'),
      'nourl' => nil,
      'foo' => repository('foo')
    )
    assert_false(@installer.install_all(list))
    assert_equal(%w[foo], installed)
    assert_match(/インストール: 1件、インストール済み: 0件、失敗: 3件/, @out.string)
  end

  test 'ブランチ、タグ、コミットIDを指定できる' do
    entry = repository('foo')
    git(entry['url'], 'checkout', '-q', '-b', 'gtk3')
    File.write(File.join(entry['url'], 'gtk3.txt'), '')
    commit(entry['url'])
    git(entry['url'], 'tag', 'v1.10')
    hash = IO.popen(['git', '-C', entry['url'], 'rev-parse', 'HEAD'], &:read).chomp
    git(entry['url'], 'checkout', '-q', '-')
    ['gtk3', 'v1.10', hash].each do |commit|
      assert_true(@installer.install_all(write_list('foo' => entry.merge('commit' => commit))), commit)
      assert_path_exist(File.join(@directory, 'foo', 'gtk3.txt'))
      FileUtils.remove_entry(File.join(@directory, 'foo'))
    end
  end

  test '存在しないcommitや、文字列でないcommitは失敗にする' do
    ['nothing', '--detach', 'foo.rb', 1.10].each do |commit|
      assert_false(@installer.install_all(write_list('foo' => repository('foo').merge('commit' => commit))), commit.to_s)
      assert_equal([], installed)
      FileUtils.remove_entry(File.join(@root, 'repos'))
    end
  end

  test 'インストール先の外を指す名前を受け付けない' do
    assert_false(@installer.install_all(write_list('../evil' => repository('evil'))))
    assert_equal([], installed)
    assert_path_not_exist(File.join(@root, 'conf', 'evil'))
  end

  test 'gitのリポジトリから一覧を読む' do
    list = File.dirname(write_list('foo' => repository('foo')))
    git(list, 'init', '-q')
    commit(list)
    assert_true(@installer.install_all("file:///#{list.delete_prefix('/')}"))
    assert_equal(%w[foo], installed)
  end

  test '一覧として読めなければ例外を投げる' do
    ['- a', 'a: [', '--- !ruby/object:Object {}'].each do |content|
      path = File.join(@root, 'broken.yml')
      File.write(path, content)
      assert_raise(MikutterPluginInstall::Error) { @installer.install_all(path) }
    end
  end

  test '取得元のURLを組み立てる' do
    {
      ['a/b', nil] => 'https://github.com/a/b.git',
      ['a/0f1e', 'gist'] => 'https://gist.github.com/0f1e.git',
      ['github.com:a/b', 'git'] => 'github.com:a/b'
    }.each { |args, url| assert_equal(url, @installer.send(:git_url, *args)) }
    [['a', nil], ['../b', nil], ['a/xyz', 'gist'], ['a/b', 'svn']].each do |args|
      assert_raise(MikutterPluginInstall::Error) { @installer.send(:git_url, *args) }
    end
  end

  private

  def installed
    Dir.exist?(@directory) ? Dir.children(@directory).sort : []
  end

  def repository(name, file: "#{name}.rb")
    path = File.join(@root, 'repos', name)
    FileUtils.mkdir_p(path)
    File.write(File.join(path, file), '')
    git(path, 'init', '-q')
    commit(path)
    { 'type' => 'git', 'url' => path }
  end

  def write_list(urls)
    path = File.join(@root, 'list', 'plugins.yml')
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, YAML.dump(urls))
    path
  end

  def commit(path)
    git(path, 'add', '-A')
    git(path, '-c', 'user.name=test', '-c', 'user.email=test@example.com', '-c', 'commit.gpgsign=false', 'commit', '-q', '-m', 'test')
  end

  def git(path, *args)
    system('git', '-C', path, *args, exception: true)
  end
end
