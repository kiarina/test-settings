# Test Settings

English | [日本語](README.ja.md)

## Summary

This repository provides a procedure for safely sharing gitignored files across multiple machines.

> [!NOTE]
> The motivation is to keep costs low even as the number and size of shared files grow.
> If cost is not a concern, storing them directly in Google Cloud Secret Manager is simpler.

## Design

- Encrypt the target files with [age](https://age-encryption.org/)
- Upload the encrypted files to a private [Google Cloud Storage](https://cloud.google.com/storage) bucket
- Back up the age key to [Google Cloud Secret Manager](https://cloud.google.com/secret-manager) and restore it on another machine
- Download and decrypt the encrypted files on another machine
- Provide every operation as a [mise](https://mise.jdx.dev/) [Task](https://mise.jdx.dev/tasks/)

## Prerequisites

### Install required commands
Install the following commands.

- `age` and `age-keygen`
- Google Cloud CLI (`gcloud`)
- `mise`

### Setup Google Cloud project
Create a [Google Cloud project](https://cloud.google.com/resource-manager/docs/creating-managing-projects) and enable billing.

## Environment Variables

| Name | Default | Description |
| --- | --- | --- |
| `TEST_SETTINGS_PROJECT_ID` | (required) | The target Google Cloud project ID. |
| `TEST_SETTINGS_BUCKET_NAME` | `${TEST_SETTINGS_PROJECT_ID}-test-settings` | The name of the bucket that stores the test settings. The destination is `gs://${TEST_SETTINGS_BUCKET_NAME}/{owner}/{repo}`, where `{owner}/{repo}` is derived from the GitHub repository of the `origin` remote. Used by `gcs:init_bucket` / upload / download / delete. |
| `TEST_SETTINGS_BUCKET_LOCATION` | gcloud's compute/region, or `asia-northeast1` if unset | The location of the bucket created by `gcs:init_bucket`. |
| `TEST_SETTINGS_AGE_KEYS_PATH` | `$HOME/.config/test-settings/age/keys.txt` | The path to the age key file. The recipient (public key) for encryption and the identity (private key) for decryption are derived from this file. When the file contains multiple keys, `test-settings:upload` encrypts to all of those recipients and any key can decrypt (for rotation). Used by `age:init` / `age:rotate` / `test-settings:upload` / `test-settings:download` / the Secret Manager tasks. |
| `TEST_SETTINGS_AGE_KEYS_SECRET_NAME` | `test-settings-age-keys` | The name of the Secret Manager secret that stores the age key. |

## Quick start

**Set up Google Cloud:**
```sh
echo $TEST_SETTINGS_PROJECT_ID

gcloud auth login

# Enable the GCS and Secret Manager APIs
gcloud services enable storage.googleapis.com --project $TEST_SETTINGS_PROJECT_ID
gcloud services enable secretmanager.googleapis.com --project $TEST_SETTINGS_PROJECT_ID

# Create a private GCS bucket
mise run gcs:init_bucket

# If you want to use it via a service account:
mise run gcs:grant_access serviceAccount:$YOUR_SERVICE_ACCOUNT_EMAIL
mise run secret-manager:grant_access serviceAccount:$YOUR_SERVICE_ACCOUNT_EMAIL
```

**Set up age:**
```sh
# Generate an age key
mise run age:init
# Add an age key
mise run age:rotate

# Upload the age key to Secret Manager
mise run secret-manager:upload
# If the age key already exists in Secret Manager, restore it on another machine
mise run secret-manager:download
# To delete the age key from Secret Manager, run the following
mise run secret-manager:delete
```

**Use test-settings in an existing project:**
```sh
TARGET_PROJECT_DIR="/path/to/your/project"

# Copy the mise Tasks
cp -r .mise/tasks/test-settings "$TARGET_PROJECT_DIR/.mise/tasks/"

cd "$TARGET_PROJECT_DIR"

# Append the setting to load .env to mise.toml
printf '\n[env]\n_.file = ".env"\n' >> mise.toml

# Append TEST_SETTINGS_PROJECT_ID to .env
printf 'TEST_SETTINGS_PROJECT_ID=\n' >> .env

# Specify the files you want to manage with test-settings and upload them
mise run test-settings:upload .env test_settings.yaml --dry-run
mise run test-settings:upload .env test_settings.yaml
# Repeat --exclude-dir to omit generated or otherwise unwanted directories
mise run test-settings:upload .env test_settings.yaml \
  --exclude-dir .next \
  --exclude-dir build \
  --dry-run
# The target files are searched recursively, as shown below:
# ${TARGET_PROJECT_DIR}/
#   .env
#   test_settings.yaml
#   hoge/fuga/
#     .env
#     test_settings.yaml

# Download and decrypt the encrypted files from GCS
mise run test-settings:download --dry-run
mise run test-settings:download
mise run test-settings:download --force  # Overwrite even if local files already exist

# Delete the encrypted files from GCS
mise run test-settings:delete --dry-run
mise run test-settings:delete
```

The upload task always excludes `.git`, `.venv`, and `tests/assets`. Each `--exclude-dir`
adds another directory and excludes its entire subtree. A name such as `.next` matches at
any depth; a path containing `/`, such as `packages/generated`, is relative to the repository root.
