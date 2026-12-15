# OmniTrustILM connector catalog

The public catalog of OmniTrustILM connectors: one signed release manifest per connector release, the publisher records and the signed index that the platform and the documentation site read.

The format, the layout and the `connector-check catalog` commands are described in the connector standard's [catalog documentation](https://github.com/OmniTrustILM/connector-standard/blob/main/docs/catalog.md). The signing keys and how they are handled are in [docs/keys.md](docs/keys.md).

## How releases arrive

- A connector repository in the OmniTrustILM organisation calls the organisation's reusable workflow `connector-release.yml`, which opens a pull request here with the release manifest and the regenerated `index.json`.
- A connector from anywhere else is submitted by pull request, as the catalog documentation describes under "From anywhere else". A first submission also proposes its publisher record.
- A release from a repository that is not public is listed here only when `consent.yaml` names that repository.

Code owners review and merge every pull request. Never edit `index.json` by hand: regenerate it against the index of `main`, so the serial counts from there however often you regenerate, and commit the result:

```sh
git show origin/main:index.json > /tmp/base-index.json
connector-check catalog index --base /tmp/base-index.json .
```
 Never add or change a `*.sigstore.json` file: only the publish workflow writes them.

## Workflows

- `validate.yml`, on every pull request: `catalog index --check` against the base branch's index, `catalog resolve` of the new releases in the registry, no signature bundles in the change, and for a manifest that claims a public source, an anonymous fetch of its repository and commit.
- `publish.yml`, on every push to `main` that changes `index.json`, `products/`, `publishers/` or `keys/` (and on dispatch, with `resign` to sign every file again): signs the new and changed files and the index with the catalog key, verifies the result, commits the bundles to `main`, and pushes the catalog as the OCI artifact `hub.omnitrustregistry.com/ilm/connector-catalog`, tagged with the index serial and `latest`, signed with the same key.
- `nightly.yml`, daily: `catalog verify` of `main` and of the OCI artifact `latest`, and `catalog resolve` of every release. A failure opens, or comments on, the issue "Nightly catalog check failed".

`publish.yml` runs in the `release` environment, which allows deployments from `main` only. The environment holds the signing key and the credentials of the `ilm-catalog-signer` GitHub App (`CATALOG_SIGNER_APP_ID`, `CATALOG_SIGNER_APP_PRIVATE_KEY`), which pushes the bundle commit to `main`. The `main` ruleset must let only that app push without a pull request: `ilm-catalog-publisher`, whose key connector repositories hold, must not bypass it.
