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
export TEST_SETTINGS_AGE_KEYS_PATH="$HOME/.config/age/keys.txt"
export TEST_SETTINGS_PROJECT_ID="your-google-cloud-project"
# Secret Manager の secret 名（省略時は test-settings-age-keys）
export TEST_SETTINGS_AGE_KEYS_SECRET_NAME="test-settings-age-keys"

mise run age:init  # age 鍵を生成する
mise run secret-manager:upload --dry-run
mise run secret-manager:upload  # age 鍵を Secret Manager に upload

mise run gcs:init_bucket  # GCS private bucket を作成する

mise run test-settings:upload .env test_settings.yaml --dry-run
mise run test-settings:upload .env test_settings.yaml

mise run test-settings:download --dry-run
mise run test-settings:download --force

mise run test-settings:delete --dry-run
mise run test-settings:delete  # アップロード先の親ディレクトリごと GCS 上のファイルを全削除
```
