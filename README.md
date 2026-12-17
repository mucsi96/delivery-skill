# delivery-skill

An [agent skill](https://agentskills.io) for CI, hosting, versioning and deployment of full-stack apps. It assumes:

- a Rust API in `server/`;
- a static React + Vite SPA in `client/`;
- optionally, a Chrome MV3 extension in `extension/`.

The skill sets the rules and ships templates you can copy:

- **CI:** one GitHub Actions pipeline. It builds, then tests with Playwright end-to-end tests against a Podman pod, then publishes, then deploys. Releases and deployments use only the artifacts that passed the tests.
- **Versioning:** each component has its own integer version and `<component>-<N>` release tags, from [`mucsi96/get-next-version`](https://github.com/mucsi96/get-next-version).
- **Images:** server images go to GHCR. Each image is started as a smoke check before it is pushed, and one image serves every environment.
- **Hosting:**
  - the API runs on Kubernetes with the [`rust-app`](https://github.com/mucsi96/k8s-helm-charts) Helm chart;
  - the SPA is served from Azure Storage, behind the `static-client-app` gateway chart;
  - sign-in goes through the platform's oauth2-proxy, and secrets come from Azure Key Vault through workload identity.
- **Deployment:** GitHub authenticates to Azure with OIDC. Static assets are uploaded before `index.html`, and `deploy.sh` refuses unsafe inputs.
- **Housekeeping:** one grouped Dependabot update per week, a GitHub Pages diff of the last two weeks, and a review checklist.

## Install

```bash
npx skills add mucsi96/delivery-skill --skill delivery
```

The skill is in [`skills/delivery/SKILL.md`](skills/delivery/SKILL.md), and the templates are in [`skills/delivery/templates/`](skills/delivery/templates).

## License

MIT
