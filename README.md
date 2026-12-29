# mikutter-plugin-install

[mikutter](https://mikutter.hachune.net/)のプラグインの一覧を読み、まだ入っていないものをまとめてインストールするコマンドです。
環境を移行したときに、いつものプラグインを一度に揃えるために使います。

mikutterには依存していません。必要なのはRuby 3.1以降とgitだけです。

mikutter本体とは独立した、非公式のツールです。
プラグインを登録しておく中央のリポジトリは前提とせず、それぞれの取得元を一覧に直接書きます。

## 使い方

```
ruby mikutter-plugin-install.rb [--confroot=DIR] <一覧の場所>
```

一覧の場所には、次のどれかを指定します。

- GitHubの`owner/repo`（例: `cobodo/itsumonoyatsu`）
- gitのURL
- 手元の`plugins.yml`か、それが入っているディレクトリ

プラグインは`~/.mikutter/plugin`に入ります。
`--confroot`か環境変数`MIKUTTER_CONFROOT`で、設定ディレクトリを変えられます。

- 既に入っているプラグインには触りません。更新もしません。
- 一部のプラグインが失敗しても、残りのインストールを続けます。

インストールしたプラグインは、次にmikutterを起動したときから動きます。信頼できる一覧だけを指定してください。

## 一覧の書き方

プラグインの名前と取得元を並べた`plugins.yml`を、リポジトリの一番上に置きます。

```yaml
foo:
  url: owner/repo
bar:
  url: owner/repo
  commit: gtk3
baz:
  url: owner/0123456789abcdef
  type: gist
qux:
  url: https://example.com/qux.git
  type: git
```

名前は、プラグインのslugとファイル名（`foo.rb`なら`foo`）に合わせてください。

| 項目 | 内容 |
|---|---|
| `url` | 取得元。書き方は`type`によって変わる |
| `type` | 省略するとGitHubの`owner/repo`。`gist`なら`owner/ID`、`git`ならgitで取得できる場所をそのまま書く |
| `commit` | 使うコミットのID。ブランチやタグも指定できる。省略するとリポジトリの既定のブランチ |

`commit`が数字だけのときや`1.10`のような形のときは、`'1.10'`のように引用符で囲んでください。

## テスト

```
gem install test-unit
ruby test/test_install.rb
```
