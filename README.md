# Redmine artifact (genpack)

[genpack](https://github.com/wbrxcorp/genpack) という OS イメージ生成ツールチェーン用に作られた、
Redmine サーバーのアーティファクトです。Gentoo ベースの不変 SquashFS イメージとしてビルドされます。

## 構成

- **Redmine**（Ruby on Rails 製プロジェクト管理）。バージョンはビルド時点の GitHub 最新リリースに
  解決されるため、ビルドするたびに最新版が入る。特定条件は `build.d/redmine.sh` の
  `get-github-download-url redmine redmine @tarball` で、GitHub API の
  `repos/redmine/redmine/releases/latest` から tarball URL を取得する（リリースが無ければ最新タグに
  フォールバック）。つまり「ビルド時点の `redmine/redmine` の最新リリース」が対象。
- Web: apache + **Passenger**（`www-apache/passenger`、Ruby on Rails アプリを mod_passenger で配信）。
  `build.d/redmine.sh` が DocumentRoot を `htdocs/public` に向ける。
- DB: **MySQL**（`redmine` データベース。`redmine` ユーザーは localhost・空パスワードで接続、`config/database.yml` 参照）。
- Mail: postfix（通知用）。
- 既定の言語は **日本語**（`REDMINE_LANG=ja`、admin の `language` と `default_language` を `ja` に設定）。
- `config/additional_environment.rb` で `config.active_job.queue_adapter = :inline` を指定
  （既定の `:async` だと `/admin/info` で警告が出るため。詳細は下記「queue adapter」）。

## ビルド

```bash
genpack build
```

出力は `redmine-x86_64.squashfs`。ビルドスクリプトは `files/build.d/redmine.sh`、
設定ファイルは `files/var/www/localhost/htdocs/config/` 配下を参照してください。

## テスト（vm + hostfwd）

`vm` コマンド（QEMU/KVM 準仮想化）でイメージを起動し、`--hostfwd` でゲストの 80/tcp をホストへ露出します。
既定のネットワークはユーザーモード（SLIRP）なので、追加設定なしで hostfwd が使えます。

```bash
# 一時的な起動（揮発性）。ホストの http://localhost:8080/ からアクセス
vm run redmine-x86_64.squashfs --hostfwd tcp::8080-:80

# ホストのローカルループバックにのみバインドする場合
vm run redmine-x86_64.squashfs --hostfwd tcp:127.0.0.1:8080-:80
```

> **注意（揮発性）**: `-d`（データファイル）を指定しない起動では、データパーティションが見つからず
> initramfs が upper fs を **tmpfs** にフォールバックします（トランジェントモード）。そのためゲスト上の
> 変更（Redmine の DB 含む）はすべて**揮発的**で、シャットダウンすると失われます。
> 永続化するには `-d` でデータファイル（Btrfs）を指定してください:
>
> ```bash
> vm run redmine-x86_64.squashfs -d redmine-data.img --hostfwd tcp::8080-:80
> ```
>
> （`--volatile-data` は一時の Btrfs データパーティションを作るため、やはり揮発性です。）

メモリは既定 2048 MiB。Passenger + MySQL を載せるため、余裕を持って `-m 4096` 程度を推奨します:

```bash
vm run redmine-x86_64.squashfs -m 4096 --hostfwd tcp::8080-:80
```

hostfwd の構文・upper fs の挙動などの詳細は genpack / vm 側のドキュメントを参照してください
（ここはあくまでこのアーティファクトの簡易テスト手順）。

## 初期管理者アカウント

| 項目 | 値 |
|---|---|
| ログイン | `admin` |
| パスワード | `admin` |

- **初回ログイン時はパスワード変更を強制されます**。`force_password_reset_during_setup` マイグレーションが
  未ログイン（`last_login_on: NULL`）の admin に `must_change_passwd: true` を立てているため、
  `admin`/`admin` でログインすると即パスワード変更画面に遷移します。
- hostfwd でネットワークに露出させる場合、この既定パスワードも公開されることになるため、
  初回ログイン後のパスワード変更を早めに行ってください。

## 補足

- イメージは read-only（SquashFS + overlayfs）。OS 構成の変更は再ビルドが必要です。
- **バージョンアップはイメージ差し替えで対応可**: 起動時に apache2 の `ExecStartPre` で
  `rake db:migrate` が自動実行される（`build.d/redmine.sh` が `/etc/systemd/system/apache2.service.d/db-migration.conf`
  を生成、`After=mysqld.service`）。そのため DB スキーマはイメージ内の Redmine バージョンに自動で追いつく。
  データパーティション（`-d`）を維持したまま新しいイメージ（新版 Redmine）に差し替えれば、
  起動時のマイグレーションでそのまま動作する。
- **queue adapter**: Redmine の既定の Active Job アダプタは `:async` で、`/admin/info`（情報）ページの
  チェックリストで警告が出ます（`admin_controller` がアダプタが `:async` の場合に警告表示）。
  本アーティファクトは `files/var/www/localhost/htdocs/config/additional_environment.rb` で
  `config.active_job.queue_adapter = :inline` を設定し、警告を回避しています
  （`additional_environment.rb` は `config/application.rb` が `instance_eval` で読み込む。
  ジョブはリクエスト内で同期実行され、メールはローカル MTA（postfix）へ配送されるため影響は小さい）。
- パッチ: `patches/www-apache/passenger/tempdirtoucher-skip-sockets.patch`（Passenger の tmpdir タッチャーが
  ソケットをtouchしないよう修正）。
