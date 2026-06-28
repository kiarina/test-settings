# Test Settings

[English](README.md) | 日本語

## Summary

このリポジトリは、プロジェクト内の gitignore されたファイルを安全に複数のマシンで共有する手順を提供します。

> [!NOTE]
> モチベーションは、極力、共有する数やサイズが増えても、コストを抑えることです。
> コストが気にならない場合は、Google Cloud Secret Manager に直接保存する方が簡単です。

## Design

- 対象ファイルを [age](https://age-encryption.org/) で暗号化
- 暗号化済みファイルを、private な [Google Cloud Storage](https://cloud.google.com/storage) bucket に upload
- age 鍵を [Google Cloud Secret Manager](https://cloud.google.com/secret-manager) に backup し、別のマシンで復元
- 暗号化済みファイルを、別のマシンで download して復号
- すべての操作を [mise](https://mise.jdx.dev/) の [Tasks](https://mise.jdx.dev/tasks/) として提供

## Prerequisites

次の command をインストールします。

- `age` と `age-keygen`
- Google Cloud CLI (`gcloud`)
- `mise`

Google Cloud project では billing が有効である必要があります。
bucket を作成する操作者には bucket の作成と IAM policy の管理権限が必要です。

認証を行い、project を選択します。

```sh
gcloud auth login
gcloud config set project $PROJECT_ID
gcloud auth list
gcloud config get project
```

> [!NOTE]
> Application Default Credentials は必要ありません。
> task は gcloud CLI が管理する認証情報を使用します。

## Quick start

```sh
# TODO: age 鍵の場所は環境変数で変更できるようにしたい
export TEST_SETTINGS_PROJECT_ID="your-google-cloud-project"
# TODO: secret 名は、デフォルト値を設定するようにしたい
export TEST_SETTINGS_AGE_KEYS_SECRET_NAME="test-settings-age-keys"

mise run age:init  # age 鍵を生成する
mise run secret-manager:upload --dry-run
mise run secret-manager:upload  # age 鍵を Secret Manager に upload

mise run gcs:init_bucket  # GCS private bucket を作成する
```

## mise Tasks

| Task | Description |
| --- | --- |
| `age:init` | `~/.config/age/keys.txt` に新しい age 鍵を作成する |
| `secret-manager:upload` | age 鍵を Google Cloud Secret Manager に backup する |
| `secret-manager:download` | age 鍵を Google Cloud Secret Manager から復元する |
| `secret-manager:delete` | age 鍵の secret を Google Cloud Secret Manager から削除する |
| `gcs:init_bucket` | test settings 用の private な Cloud Storage bucket を作成する |
| `gcs:grant_access` | principal に bucket の object アクセスを付与する |
| `test-settings:upload` | `.env` / `test_settings.yaml` を暗号化して upload する |
| `test-settings:download` | `.env` / `test_settings.yaml` を download して復号する |

`age:*`, `secret-manager:*`, `gcs:*` は一度だけ実行する管理用の helper です。
`test-settings:upload` と `test-settings:download` はプロジェクト repository 内のファイルを対象に動作します。

## Install the tasks

必要な task script を [`.mise/tasks/`](.mise/tasks/) から、
同じ subdirectory 構成を保ったまま自分のプロジェクトの `.mise/tasks/` directory にコピーします。
`mise` はそれらを `age:*`, `secret-manager:*`, `gcs:*`, `test-settings:*` として認識します。

このリポジトリの `Makefile` には短い alias(`make upload`, `make download`, `make age-init` など)も用意されています。

## Create an age key

標準パスである `~/.config/age/keys.txt` に age identity を生成します。

```sh
mise run age:init
```

task は `~/.config/age/keys.txt` を `0600` 権限で作成し、
既存の鍵がある場合は上書きを拒否し、public recipient を表示します。

recipient は `age1` から始まり、secret ではありません。
鍵ファイルには `AGE-SECRET-KEY-` identity が含まれており、secret として扱う必要があります。

鍵の recovery copy を password manager などの安全な場所に保存してください。
この repository、test settings bucket、shell history、chat、issue tracker には保存しないでください。

## Back up the age key to Secret Manager

age 鍵 backup に使う project と secret 名を設定します。

```sh
export TEST_SETTINGS_PROJECT_ID="your-google-cloud-project"
export TEST_SETTINGS_AGE_KEYS_SECRET_NAME="test-settings-age-keys"
```

preview してから鍵を backup します。
task は初回に secret を作成し、以降は実行ごとに新しい version を追加します。
upload 後は、有効な version 1 つ分のみの課金で済むよう、過去の version をすべて破棄します。

```sh
mise run secret-manager:upload --dry-run
mise run secret-manager:upload
```

別のマシンでは、Secret Manager から鍵を復元します。

```sh
mise run secret-manager:download --dry-run
mise run secret-manager:download
```

`secret-manager:download` は既存の local 鍵の置換を拒否します。
dry run を確認した後、意図して置換する場合は `--force` を使用します。

```sh
mise run secret-manager:download --force
```

復元した鍵はアトミックに配置され、権限は `0600` に設定されます。

backup 自体を削除するには、secret を削除します。
すべての version を破棄し元に戻せないため、先に preview してください。

```sh
mise run secret-manager:delete --dry-run
mise run secret-manager:delete
```

## Create a Cloud Storage bucket

Bucket name はグローバルに一意です。
チームに適した一意な名前と location を選択します。

```sh
export TEST_SETTINGS_PROJECT_ID="your-google-cloud-project"
# 任意。未指定なら "$TEST_SETTINGS_PROJECT_ID-test-settings" を使用します。
export TEST_SETTINGS_BUCKET_NAME="your-unique-private-test-settings-bucket"
# 任意。未指定なら gcloud の `compute/region` 設定、それもなければ `asia-northeast1` を使用します。
export TEST_SETTINGS_BUCKET_LOCATION="asia-northeast1"
```

uniform bucket-level access、public access prevention、7日間の soft delete を設定して bucket を作成します。

```sh
mise run gcs:init_bucket
```

task は `gs://$TEST_SETTINGS_BUCKET_NAME` を作成し、その設定を表示します。
bucket が既に存在する場合は何もしません。
Bucket の location は作成後に変更できません。
soft delete は誤った上書きや削除からの復旧に利用できますが、保持中の object に storage cost が発生します。

## Grant access

Bucket を作成したユーザーは、project-level role によってすでにアクセスできる場合があります。
各 developer または group には、その workflow に必要な object role を付与します。

upload と download を行うユーザーへ付与する場合:

```sh
export TEST_SETTINGS_BUCKET_NAME="your-unique-private-test-settings-bucket"
export PRINCIPAL="user:developer@example.com"

mise run gcs:grant_access
```

Google Group の場合は、`group:developers@example.com` のような principal を使用します。
download 専用の role を付与する場合は、`--role` で既定値を上書きします。

```sh
mise run gcs:grant_access --role roles/storage.objectViewer
```

- `roles/storage.objectUser` は object の list、download、upload、置換、削除を許可します。
- download だけを行う環境には `roles/storage.objectViewer` で十分です。
- 既存の Cloud Storage object の置換には `storage.objects.create` と `storage.objects.delete` の両方が必要なため、繰り返し upload する用途では `roles/storage.objectCreator` だけでは不足します。

Task 自体は、upload 時に Cloud Storage が既存 object を置換する場合を除き、削除を要求しません。
soft delete により、誤った削除や置換から復旧できる期間を確保します。
Bucket 設定や IAM policy の変更権限は bucket administrator だけに付与してください。

## Configure environment variables

test settings task は次の環境変数を使用します。

| Variable | Used by | Secret |
| --- | --- | --- |
| `TEST_SETTINGS_GCS_URI` | upload と download | No |
| `TEST_SETTINGS_AGE_RECIPIENT` | upload | No |
| `TEST_SETTINGS_AGE_IDENTITY` | download | Yes |

recipient と identity を `~/.config/age/keys.txt` から導出して、shell で設定します。

```sh
export TEST_SETTINGS_GCS_URI="gs://$TEST_SETTINGS_BUCKET_NAME/your-prefix"
export TEST_SETTINGS_AGE_RECIPIENT="$(age-keygen -y "$HOME/.config/age/keys.txt")"
export TEST_SETTINGS_AGE_IDENTITY="$(cat "$HOME/.config/age/keys.txt")"
```

zsh で永続化する場合は、private key を直接埋め込まず、鍵ファイルを参照する同等の export を `~/.zshrc` に追加します。
その後 shell を再読み込みします。

```sh
source "$HOME/.zshrc"
```

これらの環境変数を repository の `.env` に設定しないでください。
その `.env` 自体が暗号化対象に含まれます。

upload 専用環境には GCS URI と recipient が必要ですが、identity は必要ありません。

## Perform the initial upload

Repository 内に必要な `.env` と `test_settings.yaml` を作成または更新します。

対象ファイルと保存先 object name を preview します。

```sh
mise run test-settings:upload --dry-run
```

完全な一覧を注意して確認してから、暗号化して upload します。

```sh
mise run test-settings:upload
```

Prefix 以下に `.age` file だけが存在することを確認します。

```sh
gcloud storage ls --recursive "$TEST_SETTINGS_GCS_URI"
```

upload task は次のように動作します。

- `.env` または `test_settings.yaml` という名前の通常 file を検索する
- Git に ignore されていない file を拒否する
- 各 file を upload 前に暗号化する
- repository からの relative path を維持して `.age` を追加する
- remote object を自動削除しない

## Set up another development environment

新しい環境では次を行います。

1. Repository を clone して通常の開発 setup を実行する
2. Google Cloud CLI をインストールして認証する
3. `mise run secret-manager:download` で age 鍵を復元する
4. GCS URI と age の環境変数を設定する

Access を確認します。

```sh
gcloud storage ls --recursive "$TEST_SETTINGS_GCS_URI"
```

Download を preview します。

```sh
mise run test-settings:download --dry-run
```

Download して復号します。

```sh
mise run test-settings:download
```

Command は既存 file の置換を拒否します。
dry run を確認した後、意図して置換する場合は `--force` を使用します。

```sh
mise run test-settings:download --force
```

Download した plaintext file はアトミックに配置され、権限は `0600` に設定されます。

## Update shared test settings

Local の `.env` または `test_settings.yaml` を変更した後に実行します。

```sh
mise run test-settings:upload --dry-run
mise run test-settings:upload
```

他の環境では次のように更新を取得できます。

```sh
mise run test-settings:download --dry-run
mise run test-settings:download --force
```

他の developer と更新タイミングを調整してください。
Task は plaintext settings の merge や concurrent edit の検出を行いません。

## Remove a retired file

upload task は意図的に remote object を削除しません。
test settings file が不要になったことを確認した後、bucket administrator が暗号化済み object を明示的に削除できます。

```sh
gcloud storage rm \
  "$TEST_SETTINGS_GCS_URI/packages/example/test_settings.yaml.age"
```

`gcloud storage ls --recursive` が表示した正確な object URI を使用し、必要な場合は soft delete から復旧します。

## Rotate the age key

鍵を rotation する場合:

1. 現在の鍵を backup する
2. 新しい identity と recipient を生成する
3. `TEST_SETTINGS_AGE_RECIPIENT` に新しい recipient を設定する
4. すべての settings file を再度 upload する
5. 別の環境に新しい identity を復元し、download と復号を確認する
6. 承認された secret channel を通じて新しい identity を配布する(`secret-manager:upload` / `secret-manager:download`)
7. すべての remote object の再暗号化と検証が完了してから古い identity を廃止する

Upload が途中で失敗すると、異なる recipient で暗号化された object が混在する可能性があります。
完全な upload と別環境での download が成功するまで、以前の identity を廃止しないでください。

## Troubleshooting

### Missing environment variable

Task は不足している環境変数を正確に表示します。
現在の shell を確認します。

```sh
for name in \
  TEST_SETTINGS_GCS_URI \
  TEST_SETTINGS_AGE_RECIPIENT \
  TEST_SETTINGS_AGE_IDENTITY
do
  if printenv "$name" >/dev/null; then
    echo "$name is set"
  else
    echo "$name is not set"
  fi
done
```

Identity の値を log や support request に表示または貼り付けないでください。

### Permission denied from Cloud Storage

Active account、project、object list、bucket IAM policy を確認します。

```sh
gcloud auth list
gcloud config get project
gcloud storage ls --recursive "$TEST_SETTINGS_GCS_URI"
```

Bucket administrator は IAM policy も確認できます。

```sh
gcloud storage buckets get-iam-policy "gs://$TEST_SETTINGS_BUCKET_NAME"
```

### Existing local files

`test-settings:download` はデフォルトで既存 file を保持します。
dry run で conflict を確認し、意図して置換する場合だけ `--force` を指定します。

### Decryption failure

設定した identity が最新の upload で使用した recipient に対応することを確認します。

```sh
age-keygen -y "$HOME/.config/age/keys.txt"
echo "$TEST_SETTINGS_AGE_RECIPIENT"
```

出力が一致する必要があります。

## References

- [age](https://age-encryption.org/)
- [Create a Cloud Storage bucket](https://cloud.google.com/storage/docs/creating-buckets)
- [Cloud Storage IAM roles](https://cloud.google.com/storage/docs/access-control/iam-roles)
- [Cloud Storage IAM permissions](https://cloud.google.com/storage/docs/access-control/iam-permissions)
- [Public access prevention](https://cloud.google.com/storage/docs/public-access-prevention)
- [Soft delete](https://cloud.google.com/storage/docs/soft-delete)
- [Secret Manager](https://cloud.google.com/secret-manager/docs)

## License

This repository is licensed under [MIT](./LICENSE).
