# Test Settings

English | [日本語](README.ja.md)

This repository provides [mise Tasks](https://mise.jdx.dev/tasks/) for storing the gitignored test `.env` and `test_settings.yaml` files of a Python project that uses [pydantic-settings-manager](https://github.com/kiarina/pydantic-settings-manager) securely and sharing them across machines.

The tasks encrypt these files with [age](https://age-encryption.org/) and store only the encrypted files in a private Google Cloud Storage bucket. The age key itself is backed up to Google Cloud Secret Manager so it can be restored on another machine.

## mise Tasks

| Task | Description |
| --- | --- |
| `age:init` | Create a new age key at `~/.config/age/keys.txt` |
| `secret-manager:upload` | Back up the age key to Google Cloud Secret Manager |
| `secret-manager:download` | Restore the age key from Google Cloud Secret Manager |
| `secret-manager:delete` | Delete the age key secret from Google Cloud Secret Manager |
| `gcs:init_bucket` | Create a private Cloud Storage bucket for test settings |
| `gcs:grant_access` | Grant a principal object access to the bucket |
| `test-settings:upload` | Encrypt and upload `.env` / `test_settings.yaml` |
| `test-settings:download` | Download and decrypt `.env` / `test_settings.yaml` |

`age:*`, `secret-manager:*`, and `gcs:*` are one-time administrative helpers. `test-settings:upload` and `test-settings:download` operate on the files inside your project repository.

## Install the tasks

Copy the task scripts you need from [`.mise/tasks/`](.mise/tasks/) into your project's `.mise/tasks/` directory, keeping the same subdirectory layout. `mise` then exposes them as `age:*`, `secret-manager:*`, `gcs:*`, and `test-settings:*`.

The `Makefile` in this repository provides short aliases (`make upload`, `make download`, `make age-init`, and so on) if you prefer.

## Prerequisites

Install the following commands.

- `age` and `age-keygen`
- Google Cloud CLI (`gcloud`)
- `mise`

The Google Cloud project must have billing enabled. The operator who creates the bucket needs permission to create buckets and manage IAM policies.

Authenticate and select a project.

```sh
gcloud auth login
gcloud config set project PROJECT_ID
gcloud auth list
gcloud config get project
```

Application Default Credentials are not required. The tasks use the credentials managed by the gcloud CLI.

## Create an age key

Generate an age identity at the standard location `~/.config/age/keys.txt`.

```sh
mise run age:init
```

The task creates `~/.config/age/keys.txt` with `0600` permissions, refuses to overwrite an existing key, and prints the public recipient.

The recipient starts with `age1` and is not secret. The key file contains an `AGE-SECRET-KEY-` identity and must be treated as secret.

Store a recovery copy of the key in a safe place such as a password manager. Do not store it in this repository, the test settings bucket, shell history, chat, or an issue tracker.

## Back up the age key to Secret Manager

Configure the project and secret name used for the age key backup.

```sh
export TEST_SETTINGS_PROJECT_ID="your-google-cloud-project"
export TEST_SETTINGS_AGE_KEYS_SECRET_NAME="test-settings-age-keys"
```

Preview, then back up the key. The task creates the secret on first use and adds a new version each time. After uploading, it destroys every older version of the secret so you only pay for the single active version.

```sh
mise run secret-manager:upload --dry-run
mise run secret-manager:upload
```

On another machine, restore the key from Secret Manager.

```sh
mise run secret-manager:download --dry-run
mise run secret-manager:download
```

`secret-manager:download` refuses to replace an existing local key. After reviewing the dry run, use `--force` to replace it intentionally.

```sh
mise run secret-manager:download --force
```

The restored key is placed atomically and its permissions are set to `0600`.

To remove the backup entirely, delete the secret. This destroys every version and cannot be undone, so preview it first.

```sh
mise run secret-manager:delete --dry-run
mise run secret-manager:delete
```

## Create a Cloud Storage bucket

Bucket names are globally unique. Choose a unique name and a location suitable for your team.

```sh
export TEST_SETTINGS_PROJECT_ID="your-google-cloud-project"
# Optional. Defaults to "$TEST_SETTINGS_PROJECT_ID-test-settings".
export TEST_SETTINGS_BUCKET_NAME="your-unique-private-test-settings-bucket"
# Optional. Falls back to the gcloud `compute/region` config, then `asia-northeast1`.
export TEST_SETTINGS_BUCKET_LOCATION="asia-northeast1"
```

Create the bucket with uniform bucket-level access, public access prevention, and 7-day soft delete.

```sh
mise run gcs:init_bucket
```

The task creates `gs://$TEST_SETTINGS_BUCKET_NAME` and prints its configuration. If the bucket already exists, the task does nothing. A bucket location cannot be changed after creation. Soft delete lets you recover from accidental overwrites or deletions but incurs storage cost for retained objects.

## Grant access

The user who created the bucket may already have access through a project-level role. Grant each developer or group the object role their workflow needs.

For users who upload and download:

```sh
export TEST_SETTINGS_BUCKET_NAME="your-unique-private-test-settings-bucket"
export PRINCIPAL="user:developer@example.com"

mise run gcs:grant_access
```

For a Google Group, use a principal such as `group:developers@example.com`. To grant a download-only role, override the default with `--role`.

```sh
mise run gcs:grant_access --role roles/storage.objectViewer
```

- `roles/storage.objectUser` allows listing, downloading, uploading, replacing, and deleting objects.
- `roles/storage.objectViewer` is sufficient for download-only environments.
- Replacing an existing Cloud Storage object requires both `storage.objects.create` and `storage.objects.delete`, so `roles/storage.objectCreator` alone is not enough for repeated uploads.

The tasks themselves do not request deletion, except when Cloud Storage replaces an existing object during upload. Soft delete provides a window to recover from accidental deletion or replacement. Grant permission to change bucket configuration or IAM policy only to bucket administrators.

## Configure environment variables

The test settings tasks use the following environment variables.

| Variable | Used by | Secret |
| --- | --- | --- |
| `TEST_SETTINGS_GCS_URI` | upload and download | No |
| `TEST_SETTINGS_AGE_RECIPIENT` | upload | No |
| `TEST_SETTINGS_AGE_IDENTITY` | download | Yes |

Set them in your shell, deriving the recipient and identity from `~/.config/age/keys.txt`.

```sh
export TEST_SETTINGS_GCS_URI="gs://$TEST_SETTINGS_BUCKET_NAME/your-prefix"
export TEST_SETTINGS_AGE_RECIPIENT="$(age-keygen -y "$HOME/.config/age/keys.txt")"
export TEST_SETTINGS_AGE_IDENTITY="$(cat "$HOME/.config/age/keys.txt")"
```

To persist these in zsh, add equivalent exports that reference the key file rather than embedding the private key directly to `~/.zshrc`, then reload the shell.

```sh
source "$HOME/.zshrc"
```

Do not set these environment variables in the repository's `.env`. That `.env` is itself an encryption target.

An upload-only environment needs the GCS URI and the recipient, but not the identity.

## Perform the initial upload

Create or update the `.env` and `test_settings.yaml` files your repository needs.

Preview the target files and destination object names.

```sh
mise run test-settings:upload --dry-run
```

Review the full list carefully, then encrypt and upload.

```sh
mise run test-settings:upload
```

Confirm that only `.age` files exist below the prefix.

```sh
gcloud storage ls --recursive "$TEST_SETTINGS_GCS_URI"
```

The upload task behaves as follows.

- Searches for regular files named `.env` or `test_settings.yaml`
- Refuses files that are not ignored by Git
- Encrypts each file before upload
- Preserves the relative path from the repository and appends `.age`
- Does not automatically delete remote objects

## Set up another development environment

In a new environment:

1. Clone the repository and run the normal development setup
2. Install and authenticate the Google Cloud CLI
3. Restore the age key with `mise run secret-manager:download`
4. Set the GCS URI and age environment variables

Confirm access.

```sh
gcloud storage ls --recursive "$TEST_SETTINGS_GCS_URI"
```

Preview the download.

```sh
mise run test-settings:download --dry-run
```

Download and decrypt.

```sh
mise run test-settings:download
```

The command refuses to replace existing files. After reviewing the dry run, use `--force` to replace them intentionally.

```sh
mise run test-settings:download --force
```

Downloaded plaintext files are placed atomically and their permissions are set to `0600`.

## Update shared test settings

Run after changing a local `.env` or `test_settings.yaml`.

```sh
mise run test-settings:upload --dry-run
mise run test-settings:upload
```

Other environments can pick up the update as follows.

```sh
mise run test-settings:download --dry-run
mise run test-settings:download --force
```

Coordinate update timing with other developers. The tasks do not merge plaintext settings or detect concurrent edits.

## Remove a retired file

The upload task intentionally does not delete remote objects. After confirming that a test settings file is no longer needed, a bucket administrator can explicitly delete the encrypted object.

```sh
gcloud storage rm \
  "$TEST_SETTINGS_GCS_URI/packages/example/test_settings.yaml.age"
```

Use the exact object URI shown by `gcloud storage ls --recursive`, and recover from soft delete if necessary.

## Rotate the age key

To rotate the key:

1. Back up the current key
2. Generate a new identity and recipient
3. Set `TEST_SETTINGS_AGE_RECIPIENT` to the new recipient
4. Upload all settings files again
5. Restore the new identity in another environment and confirm download and decryption
6. Distribute the new identity through an approved secret channel (`secret-manager:upload` / `secret-manager:download`)
7. Retire the old identity only after re-encrypting and verifying all remote objects

If an upload fails partway through, objects encrypted with different recipients may coexist. Do not retire the previous identity until a complete upload and a download in another environment succeed.

## Troubleshooting

### Missing environment variable

The tasks report exactly which environment variable is missing. Check the current shell.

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

Do not print or paste the identity value into logs or support requests.

### Permission denied from Cloud Storage

Check the active account, project, object list, and bucket IAM policy.

```sh
gcloud auth list
gcloud config get project
gcloud storage ls --recursive "$TEST_SETTINGS_GCS_URI"
```

A bucket administrator can also check the IAM policy.

```sh
gcloud storage buckets get-iam-policy "gs://$TEST_SETTINGS_BUCKET_NAME"
```

### Existing local files

`test-settings:download` keeps existing files by default. Check conflicts with a dry run and specify `--force` only when you intend to replace them.

### Decryption failure

Confirm that the configured identity corresponds to the recipient used for the latest upload.

```sh
age-keygen -y "$HOME/.config/age/keys.txt"
echo "$TEST_SETTINGS_AGE_RECIPIENT"
```

The outputs must match.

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
