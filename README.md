# Valet Actions

Pre-built GitHub Actions for [Valet](https://github.com/rudydelorenzo/valet) deploy hooks.
Trigger deploys from CI without writing curl scripts.

Valet gives each of your Portainer stacks a secret deploy URL
(`https://valet.example.com/api/deploy/<token>`). These actions talk to that API:
trigger a deploy, poll its status, fail the workflow if it errors or times out.

## Actions

| Action | Purpose |
| --- | --- |
| [`deploy`](deploy/action.yml) | Trigger a deploy and wait until it succeeds or fails |
| [`trigger`](trigger/action.yml) | Trigger a deploy without waiting (fire and forget) |
| [`wait`](wait/action.yml) | Poll a status URL from an earlier `trigger` |

They run on ubuntu, macOS and Windows runners (bash, curl and Node are preinstalled
on all GitHub-hosted runners).

## Quick start

Store the deploy URL as a repository secret
(**Settings → Secrets and variables → Actions**), then add one step:

```yaml
- uses: rudydelorenzo/valet-action/deploy@v1
  with:
    deploy-url: ${{ secrets.DEPLOY_WEBHOOK_URL }}
```

The step fails the workflow if the deploy fails or exceeds `timeout-seconds`.

### Two-phase: trigger now, wait later

```yaml
- uses: rudydelorenzo/valet-action/trigger@v1
  id: deploy
  with:
    deploy-url: ${{ secrets.DEPLOY_WEBHOOK_URL }}

# ... do other work, e.g. tag the release ...

- uses: rudydelorenzo/valet-action/wait@v1
  with:
    status-url: ${{ steps.deploy.outputs.status-url }}
```

## Inputs and outputs

### `deploy`

| Input | Required | Default | Description |
| --- | --- | --- | --- |
| `deploy-url` | yes | — | Full webhook URL including the token |
| `timeout-seconds` | no | `300` | How long to wait for the deploy before failing |
| `poll-interval` | no | `5` | Seconds between status polls |

| Output | Description |
| --- | --- |
| `event-id` | The deploy event id (`evt_…`) |
| `status-url` | The URL that reports deploy status |

### `trigger`

| Input | Required | Default | Description |
| --- | --- | --- | --- |
| `deploy-url` | yes | — | Full webhook URL including the token |

| Output | Description |
| --- | --- |
| `event-id` | The deploy event id (`evt_…`) |
| `status-url` | Pass to `valet-action/wait` |

### `wait`

| Input | Required | Default | Description |
| --- | --- | --- | --- |
| `status-url` | yes | — | Status URL from a previous `trigger` |
| `timeout-seconds` | no | `300` | How long to wait for the deploy before failing |
| `poll-interval` | no | `5` | Seconds between status polls |

## Versioning

Pin to a major version: `deploy@v1` always points at the latest v1 release. Breaking
changes move to `v2`. Releases are cut from the Release workflow (Run workflow →
enter a version); it runs CI first, creates the GitHub release, and moves the major tag.

## License

MIT
