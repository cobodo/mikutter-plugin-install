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
- 手元の`.mikutter.yml`か、それが入っているディレクトリ

プラグインは`~/.mikutter/plugin`に入ります。
`--confroot`か環境変数`MIKUTTER_CONFROOT`で、設定ディレクトリを変えられます。

- 既に入っているプラグインには触りません。更新もしません。
- 一部のプラグインが失敗しても、残りのインストールを続けます。
- 取得元が書かれていないプラグインは、mikutterに付属するものとみなして何もしません。

インストールしたプラグインは、次にmikutterを起動したときから動きます。信頼できる一覧だけを指定してください。

## 一覧の書き方

`depends.plugin`にプラグインの名前、`plugin_urls`にそれぞれの取得元を書いた`.mikutter.yml`を、リポジトリの一番上に置きます。

```yaml
depends:
  plugin:
  - foo
  - bar
  - baz
plugin_urls:
  foo:
    url: owner/repo
    branch: gtk3
  bar:
    url: owner/0123456789abcdef
    type: gist
  baz:
    url: https://example.com/baz.git
    type: git
```

名前は、プラグインのslugとファイル名（`foo.rb`なら`foo`）に合わせてください。

| 項目 | 内容 |
|---|---|
| `url` | 取得元。書き方は`type`によって変わる |
| `type` | 省略するとGitHubの`owner/repo`。`gist`なら`owner/ID`、`git`ならgitで取得できる場所をそのまま書く |
| `branch` | 取得するブランチ。省略するとリポジトリの既定のブランチ |

## テスト

```
gem install test-unit
ruby test/test_install.rb
```
