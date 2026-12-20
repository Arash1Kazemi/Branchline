USE GitHosting;
GO
SET NOCOUNT ON;
GO

CREATE TRIGGER hosting.teams_no_cycle ON hosting.teams
WITH EXECUTE AS OWNER
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted WHERE parent_team_id IS NOT NULL) RETURN;
    DECLARE @lock int;
    SELECT @lock = 1 FROM hosting.organizations o WITH (UPDLOCK, HOLDLOCK)
    WHERE o.id IN (SELECT org_id FROM inserted WHERE parent_team_id IS NOT NULL);
    DECLARE @bad bigint;
    WITH up (origin, cur, depth) AS (
        SELECT i.id, i.parent_team_id, 1 FROM inserted i WHERE i.parent_team_id IS NOT NULL
        UNION ALL
        SELECT up.origin, t.parent_team_id, up.depth + 1
        FROM up JOIN hosting.teams t ON t.id = up.cur
        WHERE t.parent_team_id IS NOT NULL AND up.depth < 500
    )
    SELECT TOP (1) @bad = origin FROM up WHERE cur = origin
    OPTION (MAXRECURSION 600);
    IF @bad IS NOT NULL
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'a team cannot be inside itself', 1;
    END;
END;
GO

CREATE TRIGGER hosting.users_keep_account ON hosting.users
WITH EXECUTE AS OWNER
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted d JOIN hosting.accounts a ON a.id = d.id)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'every account needs its sub-type row', 1;
    END;
END;
GO
CREATE TRIGGER hosting.organizations_keep_account ON hosting.organizations
WITH EXECUTE AS OWNER
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted d JOIN hosting.accounts a ON a.id = d.id)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'every account needs its sub-type row', 1;
    END;
END;
GO

CREATE TRIGGER hosting.repositories_network_visibility ON hosting.repositories
WITH EXECUTE AS OWNER
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted) AND NOT UPDATE(visibility) RETURN;
    DECLARE @lock int;
    SELECT @lock = 1 FROM hosting.repo_networks n WITH (UPDLOCK, HOLDLOCK)
    WHERE n.id IN (SELECT network_id FROM inserted);
    IF EXISTS (SELECT 1 FROM hosting.repositories r
               WHERE r.network_id IN (SELECT network_id FROM inserted)
               GROUP BY r.network_id
               HAVING COUNT(DISTINCT CASE WHEN r.visibility = 'public' THEN 1 ELSE 0 END) > 1)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'all repositories of a fork network must have the same visibility', 1;
    END;
END;
GO

CREATE TRIGGER hosting.repositories_counter ON hosting.repositories
WITH EXECUTE AS OWNER
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT hosting.repository_counters (repo_id) SELECT id FROM inserted;
    UPDATE r SET star_count = 0 FROM hosting.repositories r WHERE r.id IN (SELECT id FROM inserted) AND r.star_count <> 0;
END;
GO

CREATE TRIGGER hosting.stars_count ON hosting.stars
WITH EXECUTE AS OWNER
AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE r
       SET star_count = (SELECT COUNT(*) FROM hosting.stars s WHERE s.repo_id = r.id)
    FROM hosting.repositories r
    WHERE r.id IN (SELECT repo_id FROM inserted UNION SELECT repo_id FROM deleted);
END;
GO

CREATE TRIGGER hosting.commits_immutable ON hosting.commits
WITH EXECUTE AS OWNER
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.id = i.id
               WHERE i.network_id <> d.network_id OR i.sha <> d.sha OR i.generation <> d.generation
                  OR i.author_name <> d.author_name OR i.author_email <> d.author_email OR i.authored_at <> d.authored_at
                  OR i.committer_name <> d.committer_name OR i.committer_email <> d.committer_email
                  OR i.committed_at <> d.committed_at OR i.message <> d.message OR i.imported_at <> d.imported_at)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'rows in hosting.commits are history and cannot be changed', 1;
    END;
END;
GO
CREATE TRIGGER hosting.commit_parents_immutable ON hosting.commit_parents AFTER UPDATE AS
BEGIN
    ROLLBACK TRANSACTION;
    THROW 50004, N'rows in hosting.commit_parents are history and cannot be changed', 1;
END;
GO
CREATE TRIGGER hosting.paths_immutable ON hosting.paths AFTER UPDATE AS
BEGIN
    ROLLBACK TRANSACTION;
    THROW 50004, N'rows in hosting.paths are history and cannot be changed', 1;
END;
GO
CREATE TRIGGER hosting.file_changes_immutable ON hosting.file_changes AFTER UPDATE AS
BEGIN
    ROLLBACK TRANSACTION;
    THROW 50004, N'rows in hosting.file_changes are history and cannot be changed', 1;
END;
GO
CREATE TRIGGER hosting.pushes_append_only ON hosting.pushes AFTER UPDATE AS
BEGIN
    ROLLBACK TRANSACTION;
    THROW 50004, N'rows in hosting.pushes are history and cannot be changed', 1;
END;
GO
CREATE TRIGGER hosting.issue_events_append_only ON hosting.issue_events AFTER UPDATE AS
BEGIN
    ROLLBACK TRANSACTION;
    THROW 50004, N'rows in hosting.issue_events are history and cannot be changed', 1;
END;
GO

CREATE TRIGGER hosting.commit_parents_generation ON hosting.commit_parents
WITH EXECUTE AS OWNER
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM inserted e
               JOIN hosting.commits c ON c.id = e.commit_id
               JOIN hosting.commits p ON p.id = e.parent_id
               WHERE c.generation <= p.generation)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'a commit must have a larger generation number than each of its parents', 1;
    END;
END;
GO

CREATE TRIGGER hosting.issues_number ON hosting.issues
INSTEAD OF INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted WHERE number IS NOT NULL)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50002, N'number is set automatically', 1;
    END;
    DECLARE @first TABLE (repo_id bigint PRIMARY KEY, first_no int NOT NULL);
    UPDATE c
       SET last_issue_number = c.last_issue_number + n.cnt
    OUTPUT inserted.repo_id, inserted.last_issue_number - n.cnt + 1 INTO @first (repo_id, first_no)
    FROM hosting.repository_counters c
    JOIN (SELECT repo_id, COUNT(*) AS cnt FROM inserted GROUP BY repo_id) n ON n.repo_id = c.repo_id;
    IF (SELECT COUNT(*) FROM @first) <> (SELECT COUNT(DISTINCT repo_id) FROM inserted)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50002, N'repository does not exist', 1;
    END;
    INSERT hosting.issues (repo_id, number, kind, title, body, author_id, state, close_reason, closed_at,
                           closed_by_id, milestone_id, created_at)
    SELECT i.repo_id,
           f.first_no + ROW_NUMBER() OVER (PARTITION BY i.repo_id ORDER BY (SELECT 1)) - 1,
           i.kind, i.title, i.body, i.author_id, i.state, i.close_reason, i.closed_at,
           i.closed_by_id, i.milestone_id, i.created_at
    FROM inserted i JOIN @first f ON f.repo_id = i.repo_id;
END;
GO

CREATE TRIGGER hosting.issues_keys_fixed ON hosting.issues
WITH EXECUTE AS OWNER
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.id = i.id
               WHERE i.repo_id <> d.repo_id OR i.number <> d.number OR i.kind <> d.kind)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'repository, number and kind of an issue never change', 1;
    END;
END;
GO

CREATE TRIGGER hosting.pull_requests_row_kept ON hosting.pull_requests
WITH EXECUTE AS OWNER
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM deleted d JOIN hosting.issues i ON i.id = d.issue_id AND i.kind = 'pull_request')
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'an issue of kind pull_request needs its pull_requests row', 1;
    END;
END;
GO

CREATE TRIGGER hosting.pull_requests_history_start ON hosting.pull_requests
WITH EXECUTE AS OWNER
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT hosting.pull_request_head_updates (pr_id, network_id, commit_id)
    SELECT issue_id, network_id, head_commit_id FROM inserted;
END;
GO

CREATE TRIGGER hosting.pr_head_updates_seq ON hosting.pull_request_head_updates
WITH EXECUTE AS OWNER
INSTEAD OF INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted WHERE seq IS NOT NULL)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50002, N'seq is set automatically', 1;
    END;
    DECLARE @lock int;
    SELECT @lock = 1 FROM hosting.pull_requests p WITH (UPDLOCK, HOLDLOCK)
    WHERE p.issue_id IN (SELECT pr_id FROM inserted);
    IF EXISTS (SELECT 1 FROM hosting.pull_requests p JOIN inserted i ON i.pr_id = p.issue_id
               WHERE p.merged_at IS NOT NULL)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'the pull request is already merged', 1;
    END;
    INSERT hosting.pull_request_head_updates (pr_id, seq, network_id, commit_id, push_id, updated_at)
    SELECT i.pr_id,
           ISNULL(m.max_seq, 0) + ROW_NUMBER() OVER (PARTITION BY i.pr_id ORDER BY (SELECT 1)),
           i.network_id, i.commit_id, i.push_id, i.updated_at
    FROM inserted i
    LEFT JOIN (SELECT pr_id, MAX(seq) AS max_seq FROM hosting.pull_request_head_updates GROUP BY pr_id) m
           ON m.pr_id = i.pr_id;
END;
GO

CREATE TRIGGER hosting.pr_head_updates_append_only ON hosting.pull_request_head_updates
WITH EXECUTE AS OWNER
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF UPDATE(pr_id) OR UPDATE(seq)
       OR EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.pr_id = i.pr_id AND d.seq = i.seq
                  WHERE i.network_id <> d.network_id OR i.commit_id <> d.commit_id OR i.updated_at <> d.updated_at
                     OR (i.push_id IS NOT NULL AND (d.push_id IS NULL OR i.push_id <> d.push_id)))
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'rows in hosting.pull_request_head_updates are history and cannot be changed', 1;
    END;
END;
GO

CREATE TRIGGER hosting.pr_head_updates_apply ON hosting.pull_request_head_updates
WITH EXECUTE AS OWNER
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE p
       SET head_commit_id = x.commit_id
    FROM hosting.pull_requests p
    JOIN (SELECT pr_id, commit_id, ROW_NUMBER() OVER (PARTITION BY pr_id ORDER BY seq DESC) AS rn FROM inserted) x
      ON x.pr_id = p.issue_id AND x.rn = 1
    WHERE p.head_commit_id <> x.commit_id;
END;
GO

CREATE TRIGGER hosting.pull_requests_head_matches_history ON hosting.pull_requests
WITH EXECUTE AS OWNER
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(head_commit_id) RETURN;
    IF EXISTS (SELECT 1 FROM inserted i
               WHERE i.head_commit_id <> ISNULL((SELECT TOP (1) h.commit_id FROM hosting.pull_request_head_updates h
                                                 WHERE h.pr_id = i.issue_id ORDER BY h.seq DESC), -1))
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'use pull_request_head_updates to change the head', 1;
    END;
END;
GO

CREATE TRIGGER hosting.pull_requests_merge_gate ON hosting.pull_requests
WITH EXECUTE AS OWNER
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(merged_at) AND NOT UPDATE(merged_by_id) AND NOT UPDATE(merge_commit_id) AND NOT UPDATE(merge_method) RETURN;
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.issue_id = i.issue_id
               WHERE d.merged_at IS NOT NULL
                 AND (i.merged_at <> d.merged_at OR i.merged_by_id <> d.merged_by_id
                      OR i.merge_commit_id <> d.merge_commit_id OR i.merge_method <> d.merge_method
                      OR i.merged_at IS NULL))
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'a merged pull request cannot be changed or un-merged', 1;
    END;
    DECLARE @msg nvarchar(max);
    SELECT @msg = STRING_AGG(g.problem, N'; ')
    FROM inserted i
    JOIN deleted d ON d.issue_id = i.issue_id
    CROSS APPLY hosting.merge_gate_problems(i.issue_id, i.merged_by_id, 1) g
    WHERE d.merged_at IS NULL AND i.merged_at IS NOT NULL;
    IF @msg IS NOT NULL
    BEGIN
        DECLARE @full nvarchar(max) = N'merge refused: ' + @msg;
        ROLLBACK TRANSACTION;
        THROW 50004, @full, 1;
    END;
END;
GO

CREATE TRIGGER hosting.pull_request_reviews_rules ON hosting.pull_request_reviews
WITH EXECUTE AS OWNER
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i JOIN hosting.issues s ON s.id = i.pr_id
               WHERE i.state IN ('approved', 'changes_requested') AND i.reviewer_id = s.author_id)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'the author cannot review their own pull request', 1;
    END;
    IF EXISTS (SELECT 1 FROM inserted i
               WHERE NOT EXISTS (SELECT 1 FROM hosting.pull_request_head_updates h
                                 WHERE h.pr_id = i.pr_id AND h.commit_id = i.commit_id))
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'the reviewed commit must be a head commit of the pull request', 1;
    END;
END;
GO

CREATE TRIGGER hosting.review_requests_rules ON hosting.review_requests
WITH EXECUTE AS OWNER
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i
               WHERE i.requested_team_id IS NOT NULL
                 AND NOT EXISTS (SELECT 1
                                 FROM hosting.pull_requests p
                                 JOIN hosting.repositories r ON r.id = p.base_repo_id
                                 JOIN hosting.teams t ON t.org_id = r.owner_id
                                 WHERE p.issue_id = i.pr_id AND t.id = i.requested_team_id))
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'a requested team must belong to the organization that owns the repository', 1;
    END;
    IF EXISTS (SELECT 1 FROM inserted i JOIN hosting.issues s ON s.id = i.pr_id
               WHERE i.requested_user_id = s.author_id)
    BEGIN
        ROLLBACK TRANSACTION;
        THROW 50004, N'the author cannot be asked to review their own pull request', 1;
    END;
END;
GO
