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

## Environment Variables

| 名前 | デフォルト値 | 説明 |
| --- | --- | --- |
| `TEST_SETTINGS_PROJECT_ID` | （必須） | 対象とする Google Cloud project ID。 |
| `TEST_SETTINGS_BUCKET_NAME` | `${TEST_SETTINGS_PROJECT_ID}-test-settings` | test settings を保存する bucket 名。保存先は `gs://${TEST_SETTINGS_BUCKET_NAME}/{owner}/{repo}` となり、`{owner}/{repo}` は `origin` remote の GitHub repository から導出されます。`gcs:init_bucket` / upload / download / delete で使用します。 |
| `TEST_SETTINGS_BUCKET_LOCATION` | gcloud の compute/region、なければ `asia-northeast1` | `gcs:init_bucket` で作成する bucket の location。 |
| `TEST_SETTINGS_AGE_KEYS_PATH` | `$HOME/.config/test-settings/age/keys.txt` | age 鍵ファイルのパス。暗号化用の recipient（公開鍵）と復号用の identity（秘密鍵）はこのファイルから導出します。ファイルに複数の鍵がある場合、`test-settings:upload` はその全 recipient 宛に暗号化し、どの鍵でも復号できます（ローテーション用）。`age:init` / `age:rotate` / `test-settings:upload` / `test-settings:download` / Secret Manager 系 task で使用します。 |
| `TEST_SETTINGS_AGE_KEYS_SECRET_NAME` | `test-settings-age-keys` | age 鍵を保存する Secret Manager の secret 名。 |

## Quick start

### Setup
```sh
export TEST_SETTINGS_PROJECT_ID="your-google-cloud-project"

mise run age:init  # age 鍵を生成する
mise run secret-manager:upload --dry-run
mise run secret-manager:upload  # age 鍵を Secret Manager に upload

mise run gcs:init_bucket  # GCS private bucket を作成する
```

### Upload / Download / Delete
```sh
TARGET_PROJECT_DIR="/path/to/your/project"
cp -r .mise/tasks/test-settings "$TARGET_PROJECT_DIR/.mise/tasks/"
cd "$TARGET_PROJECT_DIR"

mise run test-settings:upload .env test_settings.yaml --dry-run
mise run test-settings:upload .env test_settings.yaml  # 指定したファイル名を再帰的に検索・暗号化して GCS に upload する

mise run test-settings:download --dry-run
mise run test-settings:download          # GCS 上の暗号化済みファイルを download して復号する
mise run test-settings:download --force  # 既存ファイルがあっても上書きする

mise run test-settings:delete --dry-run
mise run test-settings:delete  # GCS 上の暗号化済みファイルを削除する
```

### Rotate the age key
```sh
mise run age:rotate  # 鍵ファイルに新しい age 鍵を追記する（既存の鍵は残す）

# 鍵ファイルを backup し直す
mise run secret-manager:upload

# 既存の暗号化ファイルを全 recipient 宛に再暗号化する
mise run test-settings:upload .env test_settings.yaml
```

`age:rotate` は既存の identity を残したまま新しい鍵を追記するため、過去に暗号化したファイルも引き続き復号できます。`test-settings:upload` は鍵ファイル内の全 recipient 宛に暗号化するので、上記を実行すると新旧どちらの鍵でも復号できる状態になります。すべてのファイルを再暗号化し終えたら、鍵ファイルから古い `AGE-SECRET-KEY-` 行を削除して `secret-manager:upload` し直すことで、古い鍵を破棄できます。
