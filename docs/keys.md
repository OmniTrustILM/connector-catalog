# Catalog signing keys

This catalog is signed with its own cosign key pair, separate from the keys that sign connector images and charts. Every file the index lists has a signature bundle `<file>.sigstore.json`, and `index.json` is signed the same way. How readers check them is in the connector standard's [catalog documentation](https://github.com/OmniTrustILM/connector-standard/blob/main/docs/catalog.md#keys-and-signatures).

## Who does what

| Task | Who |
|---|---|
| Generate a key pair, store the private key | An organisation administrator |
| Add, retire or revoke a public key in `keys/` | Maintainers, by pull request reviewed by the code owners |
| Set the `release` environment (deployments from `main` only) and its secrets | An organisation administrator |
| Dispatch `publish.yml` with `resign` | Maintainers |

## Generating a key pair

A key id is `catalog-<year>`, the year the key starts being used, for example `catalog-2027`.

```sh
cosign generate-key-pair --output-key-prefix catalog-2027
```

cosign asks for a password and writes `catalog-2027.key` (the encrypted private key) and `catalog-2027.pub`. Use a long random password.

## Where the keys live

- **Private key:** only in the secrets of this repository's `release` environment, `CATALOG_COSIGN_PRIVATE_KEY` (the content of the `.key` file) and `CATALOG_COSIGN_PASSWORD`. The password is also kept in the organisation's password manager. Once the secrets are set, delete the `.key` file: the private key is kept nowhere else. A lost key is replaced by a rotation.
- **Public key:** `keys/<key-id>.pub` in this repository, with an entry in `keys/keys.yaml`:

  ```yaml
  apiVersion: catalog.otilm.com/v1
  kind: KeyList
  keys:
    - id: catalog-2027
      validFrom: "2027-01-01T00:00:00Z"
  ```

  Then regenerate `index.json` as the README describes, so it lists the key.

Readers get the public key from a trusted channel, never from the catalog they are about to verify: this repository at a reviewed commit, or the platform release that ships it. They pass it to `catalog verify --key`.

## Rotation

Keys are rotated by overlap, so a reader is never left without a key that verifies the catalog:

1. Generate the new key pair.
2. Add its public key and its `keys/keys.yaml` entry with `validFrom` by pull request; regenerate the index.
3. Readers add the new public key to their trust anchors (a platform release ships it).
4. Once the new key's `validFrom` has passed, an administrator replaces `CATALOG_COSIGN_PRIVATE_KEY` and `CATALOG_COSIGN_PASSWORD` in the `release` environment with the new key.
5. Dispatch `publish.yml` with `resign: true`: every file and the index are signed again with the new key. Wait until that run succeeds; if it fails or is cancelled, dispatch it again.
6. Set the old key's `validUntil` in `keys/keys.yaml` by pull request. Readers may then drop the old key.

A reader that has only the old key cannot verify the catalog after step 5.

## Revocation

1. If the revoked key is the one in the `release` environment, do steps 1 to 4 of a rotation first.
2. Dispatch `publish.yml` with `resign: true` and wait until it succeeds, so that every file is signed with a current key. A file still signed only by the revoked key would fail verification as soon as the revocation is merged.
3. Add a `revoked` entry to the key in `keys/keys.yaml` by pull request, and regenerate the index:

   ```yaml
     - id: catalog-2026
       validFrom: "2026-12-14T00:00:00Z"
       revoked: { date: "2027-03-01T00:00:00Z", reason: The private key was exposed. }
   ```

4. Tell readers to remove the key from their trust anchors.

A file signed only by a revoked key fails `catalog verify`. But the revocation is carried by the index, and the holder of a compromised key can sign an index without it: only removing the key from the readers' trust anchors stops them.
