USE GitHosting;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

INSERT hosting.accounts (login, kind, created_at) VALUES
    (N'alice', 'user', DATEADD(DAY, -400, SYSUTCDATETIME())),
    (N'bob', 'user', DATEADD(DAY, -380, SYSUTCDATETIME())),
    (N'carol', 'user', DATEADD(DAY, -370, SYSUTCDATETIME())),
    (N'dave', 'user', DATEADD(DAY, -360, SYSUTCDATETIME())),
    (N'erin', 'user', DATEADD(DAY, -200, SYSUTCDATETIME())),
    (N'frank', 'user', DATEADD(DAY, -100, SYSUTCDATETIME())),
    (N'heidi', 'user', DATEADD(DAY, -350, SYSUTCDATETIME())),
    (N'acme', 'organization', DATEADD(DAY, -390, SYSUTCDATETIME()));

DECLARE @alice bigint = (SELECT id FROM hosting.accounts WHERE login = N'alice');
DECLARE @bob bigint = (SELECT id FROM hosting.accounts WHERE login = N'bob');
DECLARE @carol bigint = (SELECT id FROM hosting.accounts WHERE login = N'carol');
DECLARE @dave bigint = (SELECT id FROM hosting.accounts WHERE login = N'dave');
DECLARE @erin bigint = (SELECT id FROM hosting.accounts WHERE login = N'erin');
DECLARE @frank bigint = (SELECT id FROM hosting.accounts WHERE login = N'frank');
DECLARE @heidi bigint = (SELECT id FROM hosting.accounts WHERE login = N'heidi');
DECLARE @acme bigint = (SELECT id FROM hosting.accounts WHERE login = N'acme');

INSERT hosting.users (id, display_name, is_site_admin) VALUES
    (@alice, N'Alice Anders', 1), (@bob, N'Bob Brown', 0), (@carol, N'Carol Chen', 0), (@dave, N'Dave Diaz', 0),
    (@erin, N'Erin Evans', 0), (@frank, N'Frank Fox', 0), (@heidi, N'Heidi Hill', 0);
INSERT hosting.organizations (id, display_name, base_permission) VALUES (@acme, N'ACME Rockets Ltd.', 'read');

INSERT hosting.user_emails (user_id, email, is_primary, verified_at) VALUES
    (@alice, N'alice@example.com', 1, DATEADD(DAY, -399, SYSUTCDATETIME())),
    (@alice, N'alice@acme.test', 0, DATEADD(DAY, -389, SYSUTCDATETIME())),
    (@alice, N'alice.old@example.org', 0, NULL),
    (@bob, N'bob@example.com', 1, DATEADD(DAY, -379, SYSUTCDATETIME())),
    (@carol, N'carol@example.com', 1, DATEADD(DAY, -369, SYSUTCDATETIME())),
    (@dave, N'dave@example.com', 1, DATEADD(DAY, -359, SYSUTCDATETIME())),
    (@erin, N'erin@example.net', 1, DATEADD(DAY, -199, SYSUTCDATETIME())),
    (@frank, N'frank@example.net', 1, DATEADD(DAY, -99, SYSUTCDATETIME())),
    (@heidi, N'heidi@example.com', 1, DATEADD(DAY, -349, SYSUTCDATETIME()));

INSERT hosting.org_memberships (org_id, user_id, role, joined_at) VALUES
    (@acme, @alice, 'owner', DATEADD(DAY, -300, SYSUTCDATETIME())),
    (@acme, @bob, 'member', DATEADD(DAY, -300, SYSUTCDATETIME())),
    (@acme, @carol, 'member', DATEADD(DAY, -300, SYSUTCDATETIME())),
    (@acme, @dave, 'member', DATEADD(DAY, -300, SYSUTCDATETIME())),
    (@acme, @heidi, 'member', DATEADD(DAY, -300, SYSUTCDATETIME()));

INSERT hosting.teams (org_id, slug, name, description) VALUES (@acme, N'engineering', N'Engineering', N'All engineers.');
DECLARE @t_eng bigint = (SELECT id FROM hosting.teams WHERE org_id = @acme AND slug = N'engineering');
INSERT hosting.teams (org_id, slug, name, description, parent_team_id) VALUES (@acme, N'core', N'Core', N'Engine core team.', @t_eng);
DECLARE @t_core bigint = (SELECT id FROM hosting.teams WHERE org_id = @acme AND slug = N'core');
INSERT hosting.teams (org_id, slug, name, description, parent_team_id) VALUES (@acme, N'backend', N'Backend', N'Server side of the core team.', @t_core);
DECLARE @t_back bigint = (SELECT id FROM hosting.teams WHERE org_id = @acme AND slug = N'backend');

INSERT hosting.team_members (team_id, user_id, org_id, role) VALUES
    (@t_eng, @bob, @acme, 'member'),
    (@t_core, @carol, @acme, 'maintainer'),
    (@t_back, @dave, @acme, 'member'),
    (@t_back, @heidi, @acme, 'member');

INSERT hosting.repo_networks (created_at) VALUES (DATEADD(DAY, -300, SYSUTCDATETIME()));
DECLARE @net_rocket bigint = SCOPE_IDENTITY();
INSERT hosting.repositories (network_id, owner_id, owner_kind, name, description, visibility, created_at)
VALUES (@net_rocket, @acme, 'organization', N'rocket', N'A small rocket engine simulator.', 'private', DATEADD(DAY, -300, SYSUTCDATETIME()));
DECLARE @r_rocket bigint = SCOPE_IDENTITY();
INSERT hosting.repositories (network_id, owner_id, owner_kind, name, description, visibility, parent_repo_id, created_at)
VALUES (@net_rocket, @bob, 'user', N'rocket', N'Bob''s fork of acme/rocket.', 'private', @r_rocket, DATEADD(DAY, -20, SYSUTCDATETIME()));
DECLARE @r_fork bigint = SCOPE_IDENTITY();

INSERT hosting.repo_networks (created_at) VALUES (DATEADD(DAY, -210, SYSUTCDATETIME()));
DECLARE @net_dot bigint = SCOPE_IDENTITY();
INSERT hosting.repositories (network_id, owner_id, owner_kind, name, description, visibility, created_at)
VALUES (@net_dot, @alice, 'user', N'dotfiles', N'My shell and editor settings.', 'public', DATEADD(DAY, -210, SYSUTCDATETIME()));
DECLARE @r_dot bigint = SCOPE_IDENTITY();

INSERT hosting.repo_networks (created_at) VALUES (DATEADD(DAY, -120, SYSUTCDATETIME()));
DECLARE @net_hb bigint = SCOPE_IDENTITY();
INSERT hosting.repositories (network_id, owner_id, owner_kind, name, description, visibility, created_at)
VALUES (@net_hb, @acme, 'organization', N'handbook', N'Company handbook for members.', 'internal', DATEADD(DAY, -120, SYSUTCDATETIME()));
DECLARE @r_hb bigint = SCOPE_IDENTITY();

INSERT hosting.repository_collaborators (repo_id, user_id, permission) VALUES
    (@r_rocket, @carol, 'maintain'),
    (@r_rocket, @erin, 'triage');
INSERT hosting.team_repository_grants (team_id, repo_id, org_id, permission) VALUES
    (@t_eng, @r_rocket, @acme, 'triage'),
    (@t_core, @r_rocket, @acme, 'write');
INSERT hosting.stars (user_id, repo_id) VALUES
    (@alice, @r_rocket), (@carol, @r_rocket),
    (@bob, @r_dot), (@erin, @r_dot), (@frank, @r_dot);

EXEC sys.sp_set_session_context @key = N'user_id', @value = @alice;

CREATE TABLE #commit_ids (label varchar(10) COLLATE DATABASE_DEFAULT PRIMARY KEY, id bigint NOT NULL);
DECLARE @spec TABLE (ord int PRIMARY KEY, label varchar(10), parents varchar(50), author nvarchar(100), email nvarchar(100),
                     days_ago int, message nvarchar(200));
INSERT @spec VALUES
    ( 1, 'c01', '', N'Alice Anders', N'alice@example.com', 60, N'Initial commit'),
    ( 2, 'c02', 'c01', N'Alice Anders', N'alice@example.com', 58, N'Add engine core'),
    ( 3, 'c03', 'c02', N'Heidi Hill', N'heidi@example.com', 55, N'Add thrust model'),
    ( 4, 'c04', 'c03', N'Carol Chen', N'carol@example.com', 50, N'Fix units in thrust model; add CI file'),
    ( 5, 'c05', 'c03', N'Dave Diaz', N'dave@example.com', 49, N'Start search feature'),
    ( 6, 'c06', 'c05', N'Dave Diaz', N'dave@example.com', 47, N'Search: add index'),
    ( 7, 'c07', 'c04', N'Alice Anders', N'alice@example.com', 46, N'CI: add test matrix and package job'),
    ( 8, 'c08', 'c07,c06', N'Alice Anders', N'alice@example.com', 45, N'Merge branch ''feature/search'''),
    ( 9, 'c13', 'c08', N'Alice Anders', N'alice@example.com', 44, N'Release 1.0 notes'),
    (10, 'c14', 'c13', N'Alice Anders', N'alice@example.com', 43, N'Bump version to 1.0.1'),
    (11, 'c09', 'c08', N'Carol Chen', N'carol@example.com', 30, N'Refactor search index'),
    (12, 'c10', 'c09', N'Dave Diaz', N'dave@example.com', 20, N'Rename intro to guide'),
    (13, 'c11', 'c10', N'Bob Brown', N'bob@example.com', 12, N'Login: first draft'),
    (14, 'c12', 'c11', N'Bob Brown', N'bob@example.com', 10, N'Login: handle expired token'),
    (15, 'c15', 'c12', N'Bob Brown', N'bob@example.com', 9, N'Experiment with OAuth');

DECLARE @ord int, @label varchar(10), @parents varchar(50), @author nvarchar(100), @email nvarchar(100), @days int, @msg nvarchar(200);
DECLARE @pshas varchar(max), @sha char(40), @when datetime2(3), @new bigint;
DECLARE spec_cur CURSOR LOCAL FAST_FORWARD FOR SELECT ord, label, parents, author, email, days_ago, message FROM @spec ORDER BY ord;
OPEN spec_cur;
FETCH NEXT FROM spec_cur INTO @ord, @label, @parents, @author, @email, @days, @msg;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @sha = hosting.sha_of(@label);
    SET @when = DATEADD(DAY, -@days, SYSUTCDATETIME());
    SET @pshas = (SELECT STRING_AGG(hosting.sha_of(LTRIM(RTRIM(s.value))), ',') WITHIN GROUP (ORDER BY s.ordinal)
                  FROM STRING_SPLIT(@parents, ',', 1) s WHERE LTRIM(RTRIM(s.value)) <> '');
    EXEC hosting.add_commit @net_rocket, @sha, @pshas, @author, @email, @when, @msg, NULL, NULL, NULL, @new OUTPUT;
    INSERT #commit_ids VALUES (@label, @new);
    FETCH NEXT FROM spec_cur INTO @ord, @label, @parents, @author, @email, @days, @msg;
END;
CLOSE spec_cur; DEALLOCATE spec_cur;

DECLARE @d01 bigint, @d02 bigint, @h01 bigint, @w datetime2(3);
SET @sha = hosting.sha_of('d01');
SET @w = DATEADD(DAY, -200, SYSUTCDATETIME());
EXEC hosting.add_commit @net_dot, @sha, '', N'Alice Anders', N'alice@example.com', @w, N'My dotfiles', NULL, NULL, NULL, @d01 OUTPUT;
SET @pshas = @sha;
SET @sha = hosting.sha_of('d02');
SET @w = DATEADD(DAY, -190, SYSUTCDATETIME());
EXEC hosting.add_commit @net_dot, @sha, @pshas, N'Alice Anders', N'alice@example.com', @w, N'Add vimrc', NULL, NULL, NULL, @d02 OUTPUT;
SET @sha = hosting.sha_of('h01');
SET @w = DATEADD(DAY, -100, SYSUTCDATETIME());
EXEC hosting.add_commit @net_hb, @sha, '', N'Carol Chen', N'carol@example.com', @w, N'Company handbook', NULL, NULL, NULL, @h01 OUTPUT;
INSERT #commit_ids VALUES ('d01', @d01), ('d02', @d02), ('h01', @h01);
EXEC sys.sp_set_session_context @key = N'user_id', @value = NULL;

INSERT hosting.paths (network_id, path)
SELECT @net_rocket, v.p FROM (VALUES
    (N'README.md'), (N'src/engine.c'), (N'src/thrust.c'), (N'src/search.c'), (N'src/login.c'),
    (N'tests/test_core.py'), (N'tests/test_login.py'), (N'tests/test_search.py'),
    (N'docs/intro.md'), (N'docs/guide.md'), (N'assets/logo.png'),
    (N'.ghci/pipelines/ci.yml'), (N'.ghci/pipelines/deploy.yml'), (N'.ghci/pipelines/bench.yml')) v(p);
INSERT hosting.paths (network_id, path) VALUES (@net_dot, N'.bashrc'), (@net_dot, N'.vimrc'), (@net_hb, N'README.md');

INSERT hosting.file_changes (commit_id, path_id, network_id, change_type, old_path_id, additions, deletions)
SELECT ci.id, p.id, @net_rocket, v.t, op.id, v.a, v.d
FROM (VALUES
    ('c01', N'README.md', 'added', CAST(NULL AS nvarchar(100)), 12, 0),
    ('c01', N'src/engine.c', 'added', NULL, 120, 0),
    ('c01', N'assets/logo.png', 'added', NULL, NULL, NULL),
    ('c02', N'src/engine.c', 'modified', NULL, 40, 5),
    ('c02', N'tests/test_core.py', 'added', NULL, 30, 0),
    ('c02', N'docs/intro.md', 'added', NULL, 10, 0),
    ('c03', N'src/thrust.c', 'added', NULL, 80, 0),
    ('c04', N'src/thrust.c', 'modified', NULL, 6, 6),
    ('c04', N'.ghci/pipelines/ci.yml', 'added', NULL, 20, 0),
    ('c05', N'src/search.c', 'added', NULL, 60, 0),
    ('c06', N'src/search.c', 'modified', NULL, 25, 3),
    ('c06', N'tests/test_search.py', 'added', NULL, 20, 0),
    ('c07', N'.ghci/pipelines/ci.yml', 'modified', NULL, 30, 5),
    ('c07', N'.ghci/pipelines/deploy.yml', 'added', NULL, 15, 0),
    ('c07', N'.ghci/pipelines/bench.yml', 'added', NULL, 12, 0),
    ('c09', N'src/search.c', 'modified', NULL, 50, 40),
    ('c10', N'docs/guide.md', 'renamed', N'docs/intro.md', 3, 1),
    ('c11', N'src/login.c', 'added', NULL, 70, 0),
    ('c11', N'tests/test_login.py', 'added', NULL, 25, 0),
    ('c12', N'src/login.c', 'modified', NULL, 15, 2),
    ('c13', N'README.md', 'modified', NULL, 5, 0),
    ('c14', N'README.md', 'modified', NULL, 1, 1),
    ('c15', N'src/login.c', 'modified', NULL, 30, 10)
) v(c, path, t, old_path, a, d)
JOIN #commit_ids ci ON ci.label = v.c
JOIN hosting.paths p ON p.network_id = @net_rocket AND p.path = v.path
LEFT JOIN hosting.paths op ON op.network_id = @net_rocket AND op.path = v.old_path;

INSERT hosting.file_changes (commit_id, path_id, network_id, change_type, additions, deletions)
SELECT ci.id, p.id, p.network_id, 'added', v.a, 0
FROM (VALUES ('d01', @net_dot, N'.bashrc', 40), ('d02', @net_dot, N'.vimrc', 25), ('h01', @net_hb, N'README.md', 200)) v(c, net, path, a)
JOIN #commit_ids ci ON ci.label = v.c
JOIN hosting.paths p ON p.network_id = v.net AND p.path = v.path;

INSERT hosting.refs (repo_id, network_id, kind, name, commit_id, created_at, updated_at)
SELECT v.repo, v.net, v.kind, v.name, ci.id, DATEADD(DAY, -v.created_days, SYSUTCDATETIME()), DATEADD(DAY, -v.updated_days, SYSUTCDATETIME())
FROM (VALUES
    (@r_rocket, @net_rocket, 'branch', 'main', 'c10', 60, 20),
    (@r_rocket, @net_rocket, 'branch', 'feature/search', 'c06', 49, 47),
    (@r_rocket, @net_rocket, 'branch', 'release/1.0', 'c14', 44, 43),
    (@r_rocket, @net_rocket, 'tag', 'v1.0', 'c08', 45, 45),
    (@r_fork, @net_rocket, 'branch', 'main', 'c10', 20, 20),
    (@r_fork, @net_rocket, 'branch', 'feature/login', 'c12', 12, 10),
    (@r_fork, @net_rocket, 'branch', 'experiment', 'c15', 9, 9),
    (@r_dot, @net_dot, 'branch', 'main', 'd02', 200, 190),
    (@r_hb, @net_hb, 'branch', 'main', 'h01', 100, 100)
) v(repo, net, kind, name, c, created_days, updated_days)
JOIN #commit_ids ci ON ci.label = v.c;

INSERT hosting.pushes (repo_id, network_id, pusher_id, ref_kind, ref_name, old_commit_id, new_commit_id, is_forced, pushed_at)
SELECT v.repo, v.net, v.pusher, v.kind, v.ref, oc.id, nc.id, 0, DATEADD(DAY, -v.days_ago, SYSUTCDATETIME())
FROM (VALUES
    (@r_rocket, @net_rocket, @alice, 'branch', 'main', 'c07', 'c08', 45),
    (@r_rocket, @net_rocket, @alice, 'tag', 'v1.0', NULL, 'c08', 45),
    (@r_rocket, @net_rocket, @alice, 'branch', 'release/1.0', NULL, 'c14', 43),
    (@r_rocket, @net_rocket, @carol, 'branch', 'main', 'c08', 'c09', 30),
    (@r_rocket, @net_rocket, @dave, 'branch', 'main', 'c09', 'c10', 20),
    (@r_fork, @net_rocket, @bob, 'branch', 'feature/login', NULL, 'c11', 12),
    (@r_fork, @net_rocket, @bob, 'branch', 'feature/login', 'c11', 'c12', 10),
    (@r_fork, @net_rocket, @bob, 'branch', 'experiment', NULL, 'c15', 9)
) v(repo, net, pusher, kind, ref, old_c, new_c, days_ago)
LEFT JOIN #commit_ids oc ON oc.label = v.old_c
JOIN #commit_ids nc ON nc.label = v.new_c;

INSERT hosting.milestones (repo_id, title, description, due_on)
VALUES (@r_rocket, N'v1.1', N'Faster search and login.', CAST(DATEADD(DAY, 30, SYSUTCDATETIME()) AS date));
DECLARE @ms bigint = SCOPE_IDENTITY();

INSERT hosting.labels (repo_id, name, color, description) VALUES
    (@r_rocket, N'bug', 'd73a4a', N'Something is broken.'),
    (@r_rocket, N'performance', 'fbca04', N'Too slow.'),
    (@r_rocket, N'enhancement', 'a2eeef', N'New feature.'),
    (@r_rocket, N'security', 'b60205', N'Security problem.');

INSERT hosting.issues (repo_id, title, body, author_id, milestone_id, created_at)
VALUES (@r_rocket, N'Search is slow on large repositories',
        N'Searching a repository with 100k files takes 30 seconds. The search index is rebuilt every time.',
        @erin, @ms, DATEADD(DAY, -25, SYSUTCDATETIME()));
INSERT hosting.issues (repo_id, title, body, author_id, state, close_reason, closed_at, closed_by_id, created_at)
VALUES (@r_rocket, N'Add dark mode', N'Please add a dark color theme to the simulator UI.',
        @bob, 'closed', 'not_planned', DATEADD(DAY, -35, SYSUTCDATETIME()), @alice, DATEADD(DAY, -40, SYSUTCDATETIME()));
INSERT hosting.issues (repo_id, kind, title, body, author_id, created_at)
VALUES (@r_rocket, 'pull_request', N'Add login page',
        N'Adds a login page. Handles an expired access token without crashing.', @bob, DATEADD(DAY, -12, SYSUTCDATETIME()));
INSERT hosting.issues (repo_id, title, body, author_id, created_at)
VALUES (@r_rocket, N'Crash when the access token has expired',
        N'The app crashes with a null pointer when the login token expired during a simulation.', @dave, DATEADD(DAY, -11, SYSUTCDATETIME()));
INSERT hosting.issues (repo_id, title, body, author_id, created_at)
VALUES (@r_dot, N'Typo in README', N'It says "bahsrc" instead of "bashrc".', @frank, DATEADD(DAY, -50, SYSUTCDATETIME()));
INSERT hosting.issues (repo_id, title, body, author_id, created_at)
VALUES (@r_hb, N'Write onboarding section', N'New members need a first-week checklist.', @carol, DATEADD(DAY, -90, SYSUTCDATETIME()));

DECLARE @i1 bigint = (SELECT id FROM hosting.issues WHERE repo_id = @r_rocket AND number = 1);
DECLARE @i2 bigint = (SELECT id FROM hosting.issues WHERE repo_id = @r_rocket AND number = 2);
DECLARE @i3 bigint = (SELECT id FROM hosting.issues WHERE repo_id = @r_rocket AND number = 3);
DECLARE @i4 bigint = (SELECT id FROM hosting.issues WHERE repo_id = @r_rocket AND number = 4);
DECLARE @c11 bigint = (SELECT id FROM #commit_ids WHERE label = 'c11');
DECLARE @c12 bigint = (SELECT id FROM #commit_ids WHERE label = 'c12');

INSERT hosting.pull_requests (issue_id, base_repo_id, network_id, base_ref_name, head_repo_id, head_ref_name, head_commit_id)
VALUES (@i3, @r_rocket, @net_rocket, 'main', @r_fork, 'feature/login', @c11);

INSERT hosting.pull_request_head_updates (pr_id, network_id, commit_id, push_id)
VALUES (@i3, @net_rocket, @c12,
        (SELECT TOP (1) id FROM hosting.pushes WHERE repo_id = @r_fork AND ref_name = 'feature/login' AND new_commit_id = @c12));

INSERT hosting.issue_assignees (issue_id, user_id, assigned_by_id, assigned_at) VALUES
    (@i1, @dave, @carol, DATEADD(DAY, -24, SYSUTCDATETIME())),
    (@i3, @bob, @bob, DATEADD(DAY, -12, SYSUTCDATETIME()));

INSERT hosting.issue_labels (issue_id, label_id, repo_id, added_by_id)
SELECT i.id, l.id, @r_rocket, @carol
FROM (VALUES (@i1, N'bug'), (@i1, N'performance'), (@i3, N'enhancement'), (@i4, N'bug'), (@i4, N'security')) v(iid, lname)
JOIN hosting.issues i ON i.id = v.iid
JOIN hosting.labels l ON l.repo_id = @r_rocket AND l.name = v.lname;

INSERT hosting.issue_comments (issue_id, author_id, body, created_at) VALUES
    (@i1, @carol, N'I can reproduce this with the big test repository.', DATEADD(DAY, -24, SYSUTCDATETIME())),
    (@i1, @heidi, N'Same here on Windows.', DATEADD(DAY, -23, SYSUTCDATETIME())),
    (@i4, @alice, N'Thanks, the login pull request should fix it.', DATEADD(DAY, -10, SYSUTCDATETIME())),
    (@i3, @carol, N'Please add a test for the expired token.', DATEADD(DAY, -11, SYSUTCDATETIME()));

INSERT hosting.pull_request_reviews (pr_id, network_id, reviewer_id, commit_id, state, body, submitted_at) VALUES
    (@i3, @net_rocket, @carol, @c11, 'approved', N'Looks good to me.', DATEADD(DAY, -11, SYSUTCDATETIME())),
    (@i3, @net_rocket, @dave, @c11, 'changes_requested', N'Please handle an expired token.', DATEADD(HOUR, -263, SYSUTCDATETIME())),
    (@i3, @net_rocket, @erin, @c12, 'commented', N'Nice work.', DATEADD(DAY, -9, SYSUTCDATETIME())),
    (@i3, @net_rocket, @bob, @c12, 'commented', N'Answered the questions.', DATEADD(HOUR, -215, SYSUTCDATETIME()));

INSERT hosting.review_comments (review_id, pr_id, author_id, path, line, body, created_at)
SELECT r.id, r.pr_id, r.reviewer_id, N'src/login.c', 42, N'Should we log failed logins here?', r.submitted_at
FROM hosting.pull_request_reviews r WHERE r.pr_id = @i3 AND r.reviewer_id = @carol;
INSERT hosting.review_comments (review_id, pr_id, author_id, body, in_reply_to_id, created_at)
SELECT r.id, r.pr_id, r.reviewer_id, N'Yes, done in the next commit.',
       (SELECT c.id FROM hosting.review_comments c WHERE c.pr_id = r.pr_id AND c.path = N'src/login.c'), r.submitted_at
FROM hosting.pull_request_reviews r WHERE r.pr_id = @i3 AND r.reviewer_id = @bob;

INSERT hosting.review_requests (pr_id, requested_user_id, requested_team_id, requested_by_id, created_at) VALUES
    (@i3, @carol, NULL, @bob, DATEADD(DAY, -12, SYSUTCDATETIME())),
    (@i3, NULL, @t_core, @bob, DATEADD(DAY, -12, SYSUTCDATETIME()));

INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type, payload, created_at)
SELECT i.id, i.repo_id, i.author_id, 'opened', N'{}', i.created_at FROM hosting.issues i;
DECLARE @headpayload nvarchar(max) = (SELECT hosting.sha_of('c11') AS [from], hosting.sha_of('c12') AS [to] FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type, payload, created_at) VALUES
    (@i1, @r_rocket, @carol, 'labeled', N'{"label": "bug"}', DATEADD(DAY, -24, SYSUTCDATETIME())),
    (@i1, @r_rocket, @carol, 'assigned', N'{"assignee": "dave"}', DATEADD(DAY, -24, SYSUTCDATETIME())),
    (@i1, @r_rocket, @carol, 'milestoned', N'{"milestone": "v1.1"}', DATEADD(DAY, -24, SYSUTCDATETIME())),
    (@i2, @r_rocket, @alice, 'closed', N'{"reason": "not_planned"}', DATEADD(DAY, -35, SYSUTCDATETIME())),
    (@i3, @r_rocket, @bob, 'review_requested', N'{"reviewer": "carol"}', DATEADD(DAY, -12, SYSUTCDATETIME())),
    (@i3, @r_rocket, @bob, 'head_updated', @headpayload, DATEADD(DAY, -10, SYSUTCDATETIME()));

UPDATE hosting.accounts SET deleted_at = DATEADD(DAY, -5, SYSUTCDATETIME()) WHERE login = N'heidi';
DELETE FROM hosting.team_members WHERE user_id = @heidi;
DELETE FROM hosting.org_memberships WHERE user_id = @heidi;
DELETE FROM hosting.user_emails WHERE user_id = @heidi;

DROP TABLE #commit_ids;
COMMIT TRANSACTION;
GO
