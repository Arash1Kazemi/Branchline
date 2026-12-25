# Branchline

[Open the live demo](https://advanceddatabase.auraapps.org/) · [Check service health](https://advanceddatabase.auraapps.org/health)

Explore the SQL Server database behind a code hosting service. Follow a merge, compare branches, inspect the issue linked to a change and see why a pull request passes or fails.

![Commit graph and selected file changes](docs/graph.png)

## Two-minute walkthrough

1. Open [the local demo](http://127.0.0.1:14310). Select **Merge telemetry into main**. Both parents are clickable. Select **View SQL** to inspect a file change query.
2. **Compare** main and fix/thrust. The fix is two commits ahead and six behind. Switch the comparison to feature/telemetry. It is zero ahead because that branch already merged.
3. Open **Pull requests**. Kian's change has an older approval. Under **Simulate approval**, choose Reza. The latest commit now qualifies. Change **Merge as** from Sara to Mina and the merge is blocked again.
4. Open **Access**. Reza inherits write permission from Core. Mina has a direct triage grant. Switch repositories with the top selector to see how grants and visible history change.

![A blocked merge preview](docs/reviews.png)

This is a read-only demonstration with fictional data, including the private repositories. Visitors can preview a decision without creating a review. The SQL regression test exercises a real merge and rolls it back. The project stores metadata and line counts. Git transport, file contents, public accounts and CI execution are outside this demo.

## Run locally

Use PowerShell in the folder containing this README. The tested environment used Node 24, Docker Desktop with Linux containers and Chrome. The SQL Server container uses Express edition and the Compose file sets ACCEPT_EULA=Y. Review the [Microsoft SQL Server container terms](https://hub.docker.com/r/microsoft/mssql-server) before first use.

For an existing, initialized stack, run `docker compose up -d --wait`. Both services should become healthy. To stop it and retain the volume, run `docker compose stop`.

For a fresh copy, run each command in order.

| Command | Expected result |
| --- | --- |
| `node scripts/setup.cjs` | Creates .env once with random credentials. Keep this file private. |
| `docker compose build app` | Builds the Next.js export and NestJS API into one image. |
| `docker compose up -d --wait db` | Creates the SQL volume and waits for SQL Server 2022. |
| `docker compose run --rm init` | Prints “Demo ready.” after installing BranchlineDemo. |
| `docker compose up -d --wait app` | Starts the app on 127.0.0.1 at APP_PORT, default 14310. |
| `docker compose ps` | Both services show healthy. SQL has no host port. |

After source changes, repeat the build, init and app commands. Rerunning init also updates older demo profiles, refreshes 07, 09 and 10 and regrants procedure access. It does not reseed or reset the database. Keep credentials paired with the original volume. Editing a password in .env alone does not change it inside SQL Server.

## Verify

From the same folder, `npm.cmd ci` installs the locked development dependencies. Then `./scripts/test-local.ps1` runs the SQL rollback, four HTTP tests and headless Chrome checks against the running demo. Chrome screenshots go into .local. The merge test can advance identity counters during rollback.

## What changed

The original schema and procedures are unchanged. The seed uses fictional Persian names written in Latin letters. The original course PDF describes the earlier version. Setup substitutes the isolated database name in memory. It never runs 99_reset.sql.

- [07_review_gate.sql](07_review_gate.sql) uses ROW_NUMBER to take the most recent decisive review from each eligible reviewer on the current head.
- [08_demo_history.sql](08_demo_history.sql) adds a merge, divergent work and file statistics to pars/rocket.
- [09_explorer.sql](09_explorer.sql) uses SQL Server JSON output so graph, access and comparison results have one consistent shape.
- [10_views.sql](10_views.sql) adds two views: every repository with its owner, and open pull requests with their approvals on the latest commit.
- [NestJS API](api/main.ts) uses parameterized mssql procedure calls and a restricted login.
- [Next.js and React](web/app) draw SVG edges from actual parent IDs. The browser receives a static application and loads current database results through the API.

See [architecture and API](docs/architecture.md) and [server deployment](docs/deploy.md).
