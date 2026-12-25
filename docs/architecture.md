# Branchline architecture

The browser loads Next.js static assets from NestJS. React requests JSON over the same origin. NestJS binds typed parameters with `mssql` and uses a small connection pool. SQL Server executes the graph traversal, permission lookup and merge checks. No request sets a session identity.

## Layout

| Path | Responsibility |
| --- | --- |
| 00 through 06 | Original course database, routines, row-level policies and fixtures |
| 07_review_gate.sql | Shared decision function and original gate wrapper |
| 08_demo_history.sql | Nine sample commits with a telemetry merge and a divergent thrust fix |
| 09_explorer.sql | Three stored procedures that return curated JSON |
| 10_views.sql | Two views that list repositories and open pull requests |
| api/main.ts | NestJS endpoints, SQL connection and static file host |
| web/app | Next.js layout, React views, graph drawing and responsive styles |
| scripts | Generate local secrets, install SQL, verify and publish an image |
| tests | Transactional SQL, HTTP and browser checks |

## HTTP interface

All routes use GET. The samples below assume the default port.

| Example | Result |
| --- | --- |
| [/health](http://127.0.0.1:14310/health) | App can connect and execute the explorer |
| [/api/repos/1](http://127.0.0.1:14310/api/repos/1) | Repository selector, refs, reachable history, issues, reviews and access |
| [/api/repos/1/compare?base=main&head=fix%2Fthrust](http://127.0.0.1:14310/api/repos/1/compare?base=main&head=fix%2Fthrust) | Shared ancestor and commits unique to each branch, with a count for the base |
| [/api/repos/1/pulls/3/preview?merger=sara&approval=reza](http://127.0.0.1:14310/api/repos/1/pulls/3/preview?merger=sara&approval=reza) | Blocking reasons. An empty array indicates the gate passes. Omit approval to use existing reviews. |

Invalid parameter shapes return 400, missing samples return 404, and database failures return 503. SQL Server emits empty arrays for collections with no rows. The explorer reads the entire small fixture in one request. A larger installation would need pagination.

## Source boundaries

The seed models commit metadata, parent edges and file change counts. It has no Git object storage or build runner. The UI shows file statistics, not source diffs. The graph follows all parent edges and keeps first-parent chains in stable columns. The comparison uses the original generation-based `hosting.merge_base`. The branch filter follows both parents, so merged commits remain visible.

The merge policy counts only the most recent non-dismissed approval or change request per eligible reviewer on the current head. One approval is required and any outstanding qualifying change request blocks merging. The public demo deliberately shows all four fictional repositories and must stay isolated from real user data.
