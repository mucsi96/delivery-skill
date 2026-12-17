---
name: delivery
description: CI, hosting, versioning and deployment contract for full-stack apps with an HTTP API server and a static single-page web client, whatever their languages, frameworks or database, shipped with GitHub Actions to GHCR, Kubernetes (Helm) and Azure Storage. Use when adding or changing anything under .github/ (workflows, Dependabot), scripts/ (deploy, kubeconfig, pod, end-to-end run, client preparation), the component Dockerfiles, the Podman test pod, the end-to-end suite in test/, Helm releases, Azure Storage static hosting, Key Vault secrets, release tags or image publishing. Also use when setting up a deployable component (server, client) for the first time, and when reviewing a PR for build, release or deploy regressions.
---

# Delivery

This skill is the complete contract for how an app is built, tested, versioned, hosted and deployed. The deployable parts are an HTTP API in `server/` and a static single-page web client in `client/`. The skill doesn't depend on their languages, frameworks or database. Each component carries its own toolchain in its `Dockerfile`, so delivery only needs Docker Buildx, Podman, Helm, the Azure CLI, `jq` and bash. Parts marked *optional* apply only when the repo has that component.

Ready-to-copy starting points live in `templates/` next to this file. Copy them, replace the placeholder `my-app` with the repository name and `OWNER` with the GitHub owner, and fill in the other UPPERCASE placeholders and the parts that depend on the code (executable name, env vars, mocks). Delete optional parts the repo doesn't have, and keep every rule below. Don't write delivery files from scratch.

| File in the repo | Template |
| --- | --- |
| `.github/workflows/pipeline.yml` | `templates/pipeline.yml` |
| `.github/dependabot.yml` | `templates/dependabot.yml` |
| `server/Dockerfile` | `templates/server.Dockerfile` |
| `client/Dockerfile` | `templates/client.Dockerfile` |
| `test/Dockerfile` | `templates/test.Dockerfile` |
| `scripts/deploy.sh` | `templates/deploy.sh` |
| `scripts/pull_kubeconfig.sh` | `templates/pull_kubeconfig.sh` |
| `scripts/prepare-client.sh` (+ `.test.sh`) | `templates/prepare-client.sh`, `templates/prepare-client.test.sh` |
| `scripts/pod_up.sh`, `scripts/pod_down.sh` | `templates/pod_up.sh`, `templates/pod_down.sh` |
| `scripts/e2e.sh` | `templates/e2e.sh` |
| `test/traefik.yaml`, `test/traefik-routes.yaml` | `templates/traefik.yaml`, `templates/traefik-routes.yaml` |

Before you pin a Helm chart or its version, look it up in `https://mucsi96.github.io/k8s-helm-charts/index.yaml`. Don't guess.
When a requirement isn't covered here, choose the smallest extension that fits these patterns and explain it in the PR. Don't build a second mechanism next to an existing one.

## Component contract

Every component is built through its own `Dockerfile`, and delivery relies only on these stage names and outputs:

- **`server/Dockerfile`**
  - A `check` stage runs the server's static checks and tests. It must pass without any network service, because CI builds it on its own.
  - The final stage is the runtime image. It uses a minimal non-root base (for example a distroless image) with `USER 65532:65532`, `EXPOSE 8080` and the server executable as `ENTRYPOINT`. The executable must support `--version`, which exits successfully without config or backing services.
- **`client/Dockerfile`**
  - A `check` stage runs the client's lint and tests. If the tests drive a browser, the build image includes it.
  - The final stage is `FROM scratch` and contains only the static site. `index.html` is at the root, and every other file is referenced by a relative URL (`./...`), so it loads from wherever it is hosted. The document's base stays `/`.
- **`test/Dockerfile`** is the end-to-end suite. It tests the app at `$BASE_URL` (`http://localhost:8150`), exits non-zero when a test fails, and writes failure artifacts such as traces and screenshots to `$RESULTS_DIR` (`/results`). A `test/.dockerignore` keeps `results/` and `mock_server/` out of its context.
- **Toolchain versions** are pinned in each component's own files, and its Dockerfile uses the same version, so local runs, CI and images agree. Dependabot bumps the base images.

## CI: `.github/workflows/pipeline.yml`

A single workflow named `Pipeline` runs on pushes to `main`, on `pull_request` and on `workflow_dispatch`:

```
check-server ───────┐
build-server-image ─┤
build-client ───────┤
build-e2e-image ────┼─► test-e2e ─► publish-server ─┐
build-<mock>-image ─┘ (optional)    publish-client ─┴─► deploy
```

- **Permissions.** The workflow sets `permissions: contents: read`. A job adds more only when it needs it: `packages: write` and `contents: write` to publish, `id-token: write` to deploy.
- **Concurrency.** The workflow group is `pipeline-${{ github.ref }}` with `cancel-in-progress: false`. Build and test jobs have their own per-ref groups with `cancel-in-progress: true`. Publish and deploy jobs never cancel. Deploy's group is `${{ github.workflow }}-deploy`, not tied to a ref, so rollouts run one at a time.
- **Timeouts.** Every job sets `timeout-minutes`.
- **No toolchain setup in CI.** Jobs install no language toolchain. Every build and check goes through `docker/build-push-action` with Buildx and the GHA cache, with one `scope` per build.
- **`check-server`** builds `server/` with `target: check` and `outputs: type=cacheonly`.
- **Image builds** (`build-server-image`, `build-e2e-image`, and one per mock) tag images `localhost/my-app-<name>:test`, export them as `type=docker,dest=/tmp/<name>-image.tar`, and upload each tarball as a `<name>-image` artifact with `retention-days: 1`.
- **`build-client`** runs `scripts/prepare-client.test.sh`. It then builds `client/` with `target: check`, and builds the final stage with `outputs: type=local,dest=client/dist`. It uploads `client/dist` as the `client-static` artifact. **That tested artifact is what gets released and deployed.** No later job rebuilds the client.
- **`test-e2e`** needs every build job. It downloads only `pattern: "*-image"` plus `client-static`, and runs `podman load` on each tarball. It smoke-checks the server image (`podman run --rm <image> --version`), runs `SKIP_BUILD=1 scripts/pod_up.sh`, then runs `scripts/e2e.sh`. On failure it uploads `test/results`, and it always prints every pod container's logs.
- **Publish and deploy** jobs run only when `github.ref == 'refs/heads/main' && github.event_name != 'pull_request'`.
- **Action versions** are pinned to a major version. Dependabot bumps them, so don't hand-edit them in unrelated PRs.

## Versioning and releases

- Each component gets its own version from `mucsi96/get-next-version@main`, after checking out with `fetch-depth: 0`. Use `prefix: server` with `src: server`, and `prefix: client` with `src: client`. Versions are plain integers and tags look like `<prefix>-<N>`. Don't use SemVer, versions in package manifests, or manual tags to drive releases.
- `hasNextVersion == 'true'` is the **only** gate for publishing. When nothing changed, the action still outputs the current `version` and `tag`, and deploy uses those.
- Create releases with `softprops/action-gh-release` using `tag_name: <tag output>`, `target_commitish: ${{ github.sha }}` (the tested commit, even if `main` has moved on) and `generate_release_notes: true`.
- Each publish job exposes `outputs.version`. Deploy takes `needs.publish-server.outputs.version` directly and never looks up tags itself.

### Server image (GHCR)

- The image is `ghcr.io/${{ github.repository }}-server:<version>`. Log in with `docker/login-action` as `github.actor` using `secrets.GITHUB_TOKEN`, with `packages: write` on that job only.
- Build with `load: true`, smoke-check that exact image (`docker run --rm <image> --version`), and only then `docker push`. **Never build and push in one step.** An image that can't start must never reach GHCR.
- Set `org.opencontainers.image.source=https://github.com/${{ github.repository }}` as a build label and as a Dockerfile `LABEL`. Make the GHCR package **public** so the cluster can pull it without credentials.
- **One image serves every environment.** The environment is picked at runtime from env vars, so there are no build-time profiles or feature flags per environment. Config files may be baked into the image; secrets never are.

### Client artifact

- `publish-client` downloads the tested `client-static`, tars it into `client-static.tar.gz` and attaches it to the `client-<N>` release. No client image is published.

## Hosting

- **API.** The API runs on Kubernetes with the `mucsi96/k8s-helm-charts` app chart that matches the server's runtime (`SERVER_CHART` in `deploy.sh`), served on the app hostname under `basePath=/api`. The chart runs it as non-root with a read-only root filesystem, dropped capabilities and `/healthz` liveness and readiness probes. `/healthz` reports healthy only when the server can serve: its startup work, such as schema migrations, is done, and the backing services it needs are reachable. CPU limits are left unset (`resources.limits.cpu=null`). Memory requests and limits are set, with requests sized from measured idle usage and a comment explaining the numbers.
- **Backing services.** Stateful services the server needs, such as a database, are run by the platform. Their connection settings come from Key Vault secrets. Schema migrations run at server startup, before the server accepts requests. They must be forward-only for deployed data and must never reseed or overwrite existing rows.
- **SPA.** The client is served from Azure Storage. `index.html` goes in the `$web` container. Every other file goes in the public-read `assets` Blob container, whose CORS rules allow only the app origin with GET, HEAD and OPTIONS. The Helm chart `mucsi96/static-client-app`, with `staticOrigin` set to the storage hostname, authenticates document requests and routes deep links to `index.html`. Production has no client Deployment or container.
  - Because the build references files by relative URLs, modules, styles, fonts and icons load relative to their own location in Blob storage.
  - `scripts/prepare-client.sh` rewrites only the `<script>`/`<link>` URLs in `index.html` to absolute Blob URLs with `crossorigin="anonymous"`. It also points the `id`, `start_url` and `scope` fields of the web manifest at the app origin. It never changes any other file.
- **Auth.** The platform's oauth2-proxy (Microsoft Entra) owns login and HttpOnly sessions. Both charts receive `auth` from the `.auth` field of the `forward-auth-config` Key Vault secret.
  - The API still validates the JWT signature, issuer, audience, expiry/not-before, scope and role on every request.
  - CSRF checks stay on for every unsafe method.
  - The client has no OAuth code, guards or sign-in UI.
- **Config and secrets.** Secrets live in Azure Key Vault. In production the server reads them from `AZURE_KEYVAULT_ENDPOINT` using Azure workload identity (the chart's `serviceAccountName`). Development and test pass explicit env vars instead. When a required value is missing, fail at startup rather than falling back to a default.

## Deployment

GitHub repository secrets: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `AZURE_KEYVAULT_NAME` and `TWINGATE_SERVICE_KEY`. Nothing else is stored in GitHub; there are no storage keys or SAS tokens.

Key Vault secrets that deploy reads:
- `hostname`
- `api-client-id`
- `k8s-config`
- `forward-auth-config`: has `release_name` and `auth`
- `client-storage-config`: has `account_name`, `hostname` and `assets_base_url`

The `deploy` job needs the publish jobs, has `permissions: id-token: write, contents: read`, and runs these steps:

1. Run `azure/login` with OIDC.
2. Run `scripts/prepare-client.sh client-static client-publish "$assets_base_url" "https://$hostname"`.
3. Inside `azure/cli`, using `--auth-mode login`, do these in order:
   - `delete-batch` on `$web`, then on `assets`;
   - `upload-batch` the assets with `Cache-Control: public, max-age=31536000, immutable`;
   - upload the web manifest again with content type `application/manifest+json`;
   - **last**, upload `index.html` to `$web` with `no-store`.

   The site is briefly down while this runs, and that's accepted.
4. Run `azure/use-kubelogin` and `twingate/github-action`, then `scripts/deploy.sh` with `SERVER_IMAGE=ghcr.io/${{ github.repository }}-server:${{ needs.publish-server.outputs.version }}`.

`scripts/deploy.sh` must keep these properties:

- **Fail fast.** It starts with `set -euo pipefail` and requires every input with `: "${VAR:?...}"`.
- **Image check.** It rejects any `SERVER_IMAGE` that isn't a GHCR image with a numbered tag or an `@sha256:` digest. It never deploys `latest`.
- **Kubeconfig.** The kubeconfig is written to `mktemp /dev/shm/...`, and a `trap` deletes it on exit. `pull_kubeconfig.sh` fills it from `k8s-config` and sets the namespace.
- **Charts.**
  - Run `helm repo add mucsi96 https://mucsi96.github.io/k8s-helm-charts --force-update`.
  - Pin the chart names and versions in variables.
  - Before upgrading, run `helm status` on the auth release and `helm show chart` on each pinned chart.
- **Upgrades.** Every release uses `helm upgrade --install --reset-values --wait`.
- **API release values.** The API release sets `--set-string image=...`, `host`, `basePath=/api`, `--set-json auth=...`, `clientId`, `serviceAccountName` and `env.AZURE_KEYVAULT_ENDPOINT`, plus its resources.
- **Client release values.** The client release passes only `staticOrigin`, `host` and `auth`.

Release names, the namespace and the workload-identity service account in the template must match what the platform's infrastructure created for the app. Confirm them before the first deploy.

## Local development and E2E

- **Tooling.** No Nix, no `flake.nix` and no `.envrc`. Developers install the tools on their own system: each component's toolchain at the version pinned in that component, Podman, and jq, kubectl, helm and az for deployment work.
- **Test pod.** `test/test-pod.yaml` is a single Podman pod. Every container in it has a probe. It contains:
  - Traefik, the only entry point, on host port 8150;
  - the backing services the server needs, such as its database, using the same kind and version as production;
  - the server image;
  - mocks: OIDC via `ghcr.io/mucsi96/mock-oidc-provider`, plus one mock per external API;
  - stock nginx serving `client/dist`, mounted read-only.

  Traefik routes `/api` to the server and SPA documents to `/index.html` with `no-store`, the same way the gateway does in production.
- **Pod scripts.** `scripts/pod_up.sh` builds the server, end-to-end and mock images, and exports the client build to `client/dist`, all in parallel and all through Podman. It skips that when `SKIP_BUILD=1`. Then it runs `podman kube play`, waits for each container with `podman healthcheck run`, and exits with that container's logs if it stops. `scripts/pod_down.sh` runs `podman kube down`.
- **E2E run.** `scripts/e2e.sh` runs the end-to-end image with host networking and the host IPC namespace, with `test/results` mounted at `/results`. CI and developers run the suite the same way.
- **Identity in tests.** Test fixtures mock the gateway's identity headers and profile. Don't run oauth2-proxy or Redis locally. The API still verifies real JWTs issued by the mock.

## Housekeeping

- **Dependabot.** One `multi-ecosystem-group` named `all-dependencies` runs weekly on Monday at 06:00 Europe/Budapest, labelled `dependencies`, with commit prefix `chore` and major versions included. It covers:
  - one entry per package ecosystem the components use, listing only the directories that use it;
  - `docker` for the component and mock Dockerfiles, and for `/test` (the test pod and the end-to-end image) with an explicit `allow` list;
  - `github-actions`.

  Use Dependabot only, not Renovate.

## Review checklist

When a PR touches delivery files, check:

- [ ] Publish and deploy run only on pushes to `main`, and only after `test-e2e` passes.
- [ ] Deploy uses exactly the tested artifacts and image; nothing is rebuilt after tests.
- [ ] Every publish step is gated by `hasNextVersion`, releases target `github.sha`, and deploy takes the publish job's `version` output.
- [ ] Images are numbered or pinned by digest, carry the source label, and are smoke-checked before push. They contain no secrets and have no per-environment builds.
- [ ] CI installs no language toolchain; every component builds and checks through its own `Dockerfile` stages.
- [ ] Permissions are minimal and set per job, Azure access uses OIDC only, and there are no long-lived credentials.
- [ ] The static upload order is: delete both containers, upload assets, then upload index last with `no-store`.
- [ ] Helm runs `--install --reset-values --wait`, uses pinned chart names and versions that exist in the chart index, and takes `auth` from `forward-auth-config`.
