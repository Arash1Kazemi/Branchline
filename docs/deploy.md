# Publish the isolated demo

The [public demo](https://advanceddatabase.auraapps.org/) runs the full application and SQL Server on an x86-64 Ubuntu host with Docker Compose. Its release image was transferred over SSH. The optional GitHub Container Registry publishing path below has not been tested. Check available memory and the Microsoft license terms for your intended use. The project assumes the reverse proxy runs on the host.

| Service | Image | Network and data |
| --- | --- | --- |
| app | ghcr.io/OWNER/branchline-app:TAG | NestJS serves the static Next.js export. Only 127.0.0.1:14310 is published by default. |
| db | mcr.microsoft.com/mssql/server:2022-latest | Express edition on the internal Compose network, with named sql-data volume. |
| init | Same release as app | Runs once with setup credentials and exits. |

**Keep the database dedicated to fictional seed data.** The procedures run as owner to show every sample, even private forks. The runtime login only receives execute grants on the three display procedures. The connection trusts the database container's certificate on this private network. Do not direct it to a remote production SQL instance.

## Build and publish from Windows

In PowerShell in CodeHosting_SQLServer, set GHCR_OWNER in .env to your lowercase GitHub owner. Use a unique release tag for each build. The release script publishes that tag and latest. It never uploads the .env file.

1. `docker login ghcr.io -u YOUR_GITHUB_LOGIN` prompts for registry credentials. Expect “Login Succeeded”.
2. `./scripts/docker-release.ps1 -Tag v1` builds locally and pushes both tags. Expect a published image name. Use the explicit version tag on the server.

## Deploy on the server

Place only docker-compose.yml and a new private .env under /var/www/branchline. Keep docker-compose.override.yml on the PC. Prepare the server .env from .env.example using separate random passwords for DB_PASSWORD and MSSQL_SA_PASSWORD. Use at least 24 characters with uppercase, lowercase, digits and punctuation. Match GHCR_OWNER and IMAGE_TAG to the release. Set APP_PORT to an available loopback port. Protect the file so only the deployment account can read it.

In the server terminal in /var/www/branchline, run these in order.

| Command | Expected result |
| --- | --- |
| `docker login ghcr.io -u YOUR_GITHUB_LOGIN` | For private images, authenticate with package read permission. |
| `docker compose pull app db` | Fetches the app release and SQL image. |
| `docker compose up -d --wait db` | SQL Server becomes healthy. |
| `docker compose run --rm init` | Creates or updates the demo and prints “Demo ready.” |
| `docker compose up -d --wait app` | The HTTP service becomes healthy. |
| `curl --fail http://127.0.0.1:14310/health` | Returns a JSON status of ok. Adjust for APP_PORT. |

Point an HTTPS virtual host at http://127.0.0.1:14310, keeping the original request path. Use the root of a dedicated hostname because Next.js assets and /api paths are absolute. Configure rate limits on /api/ before public traffic. Leave the database unexposed. Verify the public graph, branch comparison and pull request preview in a browser.

Before upgrades retain the previous release tag and back up the database. To revert an app release, restore the previous IMAGE_TAG, pull app, run init for that version if its SQL is compatible, then start app again. A container rollback alone cannot undo a data migration.
