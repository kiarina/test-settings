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

### Install required commands
次の command をインストールします。

- `age` と `age-keygen`
- Google Cloud CLI (`gcloud`)
- `mise`

### Setup Google Cloud project
[Google Cloud project](https://cloud.google.com/resource-manager/docs/creating-managing-projects) を作成し、課金を有効にします。

## Environment Variables

| 名前 | デフォルト値 | 説明 |
| --- | --- | --- |
| `TEST_SETTINGS_PROJECT_ID` | （必須） | 対象とする Google Cloud project ID。 |
| `TEST_SETTINGS_BUCKET_NAME` | `${TEST_SETTINGS_PROJECT_ID}-test-settings` | test settings を保存する bucket 名。保存先は `gs://${TEST_SETTINGS_BUCKET_NAME}/{owner}/{repo}` となり、`{owner}/{repo}` は `origin` remote の GitHub repository から導出されます。`gcs:init_bucket` / upload / download / delete で使用します。 |
| `TEST_SETTINGS_BUCKET_LOCATION` | gcloud の compute/region、なければ `asia-northeast1` | `gcs:init_bucket` で作成する bucket の location。 |
| `TEST_SETTINGS_AGE_KEYS_PATH` | `$HOME/.config/test-settings/age/keys.txt` | age 鍵ファイルのパス。暗号化用の recipient（公開鍵）と復号用の identity（秘密鍵）はこのファイルから導出します。ファイルに複数の鍵がある場合、`test-settings:upload` はその全 recipient 宛に暗号化し、どの鍵でも復号できます（ローテーション用）。`age:init` / `age:rotate` / `test-settings:upload` / `test-settings:download` / Secret Manager 系 task で使用します。 |
| `TEST_SETTINGS_AGE_KEYS_SECRET_NAME` | `test-settings-age-keys` | age 鍵を保存する Secret Manager の secret 名。 |

## Quick start

**Google Cloud のセットアップ:**
```sh
echo $TEST_SETTINGS_PROJECT_ID

gcloud auth login

# GCS, Secret Manager の API を有効化する
gcloud services enable storage.googleapis.com --project $TEST_SETTINGS_PROJECT_ID
gcloud services enable secretmanager.googleapis.com --project $TEST_SETTINGS_PROJECT_ID

# GCS private bucket を作成する
mise run gcs:init_bucket

# サービスアカウント経由で使用したい場合:
mise run gcs:grant_access serviceAccount:$YOUR_SERVICE_ACCOUNT_EMAIL
mise run secret-manager:grant_access serviceAccount:$YOUR_SERVICE_ACCOUNT_EMAIL
```

**age のセットアップ:**
```sh
# age 鍵を生成する
mise run age:init
# age 鍵を追加する
mise run age:rotate

# age 鍵を Secret Manager に upload
mise run secret-manager:upload
# 既に Secret Manager に age 鍵がある場合は、別のマシンで復元する
mise run secret-manager:download
# Secret Manager の age 鍵を削除する場合は、以下を実行する
mise run secret-manager:delete
```

**既存のプロジェクトで test-settings を使う:**
```sh
TARGET_PROJECT_DIR="/path/to/your/project"

# mise Tasks をコピーする
cp -r .mise/tasks/test-settings "$TARGET_PROJECT_DIR/.mise/tasks/"

cd "$TARGET_PROJECT_DIR"

# mise.toml に .env を読み込む設定を追記する
printf '\n[env]\n_.file = ".env"\n' >> mise.toml

# .env に TEST_SETTINGS_PROJECT_ID を追記する
printf 'TEST_SETTINGS_PROJECT_ID=\n' >> .env

# test-settings で管理したいファイルを指定して upload する
mise run test-settings:upload .env test_settings.yaml --dry-run
mise run test-settings:upload .env test_settings.yaml
# 生成物などを除外する場合は、--exclude-dir を繰り返し指定する
mise run test-settings:upload .env test_settings.yaml \
  --exclude-dir .next \
  --exclude-dir build \
  --dry-run
# 対象のファイルは下記のように再帰的に検索されます:
# ${TARGET_PROJECT_DIR}/
#   .env
#   test_settings.yaml
#   hoge/fuga/
#     .env
#     test_settings.yaml

# GCS 上の暗号化済みファイルを download して復号する
mise run test-settings:download --dry-run
mise run test-settings:download
mise run test-settings:download --force  # 既存ファイルがあっても上書きする

# GCS 上の暗号化済みファイルを削除する
mise run test-settings:delete --dry-run
mise run test-settings:delete
```

upload task は `.git`、`.venv`、`tests/assets` を常に除外します。`--exclude-dir` を指定すると、
その directory と配下を追加で除外します。`.next` のような名前はすべての階層で一致し、
`packages/generated` のように `/` を含む指定は repository root からの相対 path として扱います。
