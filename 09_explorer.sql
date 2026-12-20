USE GitHosting;
GO
-- Install only in the isolated sample database. All seed visibilities are on display.
CREATE OR ALTER PROCEDURE hosting.explore @repo int
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @net bigint=(SELECT network_id FROM hosting.repositories WHERE id=@repo);
    IF @net IS NULL RETURN;
    SELECT (SELECT
        JSON_QUERY(ISNULL((SELECT r.id, a.login AS owner, r.name, r.description, r.visibility, r.default_branch AS [defaultBranch]
         FROM hosting.repositories r JOIN hosting.accounts a ON a.id=r.owner_id ORDER BY r.id FOR JSON PATH), N'[]')) AS repos,
        JSON_QUERY(ISNULL((SELECT f.name, f.kind, c.sha FROM hosting.refs f JOIN hosting.commits c ON c.id=f.commit_id
         WHERE f.repo_id=@repo ORDER BY IIF(f.name='main',0,1), f.kind, f.name FOR JSON PATH), N'[]')) AS refs,
        JSON_QUERY(ISNULL((SELECT c.sha, c.message, COALESCE(NULLIF(author.display_name,N''),c.author_name) AS author, c.committed_at AS [date],
            JSON_QUERY(ISNULL((SELECT p.sha FROM hosting.commit_parents cp JOIN hosting.commits p ON p.id=cp.parent_id
             WHERE cp.commit_id=c.id ORDER BY cp.position FOR JSON PATH), N'[]')) AS parents,
            JSON_QUERY(ISNULL((SELECT f.change_type AS kind, p.path, old.path AS oldPath, f.additions, f.deletions
             FROM hosting.file_changes f JOIN hosting.paths p ON p.id=f.path_id
             LEFT JOIN hosting.paths old ON old.id=f.old_path_id
             WHERE f.commit_id=c.id ORDER BY p.path FOR JSON PATH), N'[]')) AS files
         FROM hosting.commits c LEFT JOIN hosting.users author ON author.id=c.author_user_id
         WHERE c.network_id=@net AND EXISTS (
            SELECT 1 FROM hosting.refs f CROSS APPLY hosting.ancestors(f.commit_id) d
            WHERE f.repo_id=@repo AND d.id=c.id)
         ORDER BY c.committed_at DESC,c.id DESC FOR JSON PATH), N'[]')) AS commits,
        JSON_QUERY(ISNULL((SELECT i.number, i.kind, i.title, i.body, i.state, a.login AS author, i.created_at AS [date],
                i.close_reason AS reason, m.title AS milestone, p.base_ref_name AS base,
                p.head_ref_name AS head, h.sha AS headSha, p.head_repo_id AS source,
            JSON_QUERY(ISNULL((SELECT l.name FROM hosting.issue_labels il JOIN hosting.labels l ON l.id=il.label_id
             WHERE il.issue_id=i.id ORDER BY l.name FOR JSON PATH), N'[]')) AS labels,
            JSON_QUERY(ISNULL((SELECT o.login AS author, x.body, x.created_at AS [date] FROM hosting.issue_comments x
             JOIN hosting.accounts o ON o.id=x.author_id WHERE x.issue_id=i.id ORDER BY x.created_at FOR JSON PATH), N'[]')) AS comments,
            JSON_QUERY(ISNULL((SELECT o.login AS author, v.state, v.body, c.sha, v.submitted_at AS [date]
             FROM hosting.pull_request_reviews v JOIN hosting.accounts o ON o.id=v.reviewer_id
             JOIN hosting.commits c ON c.id=v.commit_id WHERE v.pr_id=i.id ORDER BY v.submitted_at FOR JSON PATH), N'[]')) AS reviews
         FROM hosting.issues i JOIN hosting.accounts a ON a.id=i.author_id
         LEFT JOIN hosting.milestones m ON m.id=i.milestone_id
         LEFT JOIN hosting.pull_requests p ON p.issue_id=i.id
         LEFT JOIN hosting.commits h ON h.id=p.head_commit_id
         WHERE i.repo_id=@repo ORDER BY i.state DESC,i.number DESC FOR JSON PATH), N'[]')) AS issues,
        JSON_QUERY(ISNULL((SELECT a.login, u.display_name AS name, ISNULL(pl.permission,'none') AS permission,
            collab.permission AS directGrant, membership.role AS orgRole,
            IIF(r.owner_id=a.id,1,0) AS ownsRepo,
            JSON_QUERY(ISNULL((SELECT t.name, g.permission, IIF(tm.user_id IS NULL,1,0) AS inherited
             FROM hosting.user_team_ids(a.id) ut
             JOIN hosting.teams t ON t.id=ut.team_id
             JOIN hosting.team_repository_grants g ON g.team_id=t.id AND g.repo_id=@repo
             LEFT JOIN hosting.team_members tm ON tm.team_id=t.id AND tm.user_id=a.id
             ORDER BY t.name FOR JSON PATH), N'[]')) AS teams
         FROM hosting.accounts a JOIN hosting.users u ON u.id=a.id
         JOIN hosting.repositories r ON r.id=@repo
         LEFT JOIN hosting.org_memberships membership ON membership.org_id=r.owner_id AND membership.user_id=u.id
         LEFT JOIN hosting.repository_collaborators collab ON collab.repo_id=r.id AND collab.user_id=u.id
         LEFT JOIN hosting.permission_levels pl ON pl.level=hosting.effective_level(a.id,@repo)
         WHERE a.deleted_at IS NULL ORDER BY pl.level DESC,a.login FOR JSON PATH), N'[]')) AS people
    FOR JSON PATH, WITHOUT_ARRAY_WRAPPER) AS payload;
END;
GO
CREATE OR ALTER PROCEDURE hosting.preview @repo int, @number int, @merger nvarchar(100), @approval nvarchar(100)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @pr bigint=(SELECT id FROM hosting.issues WHERE repo_id=@repo AND number=@number AND kind='pull_request'),
            @who bigint=(SELECT id FROM hosting.accounts WHERE login=@merger AND kind='user' AND deleted_at IS NULL),
            @reviewer bigint=(SELECT id FROM hosting.accounts WHERE login=@approval AND kind='user' AND deleted_at IS NULL);
    IF @pr IS NULL OR @who IS NULL OR (@approval IS NOT NULL AND @reviewer IS NULL) RETURN;
    SELECT JSON_QUERY(ISNULL((SELECT problem FROM hosting.evaluate_merge(@pr,@who,0,@reviewer) ORDER BY problem FOR JSON PATH), N'[]')) AS payload;
END;
GO
CREATE OR ALTER PROCEDURE hosting.compare_refs @repo int, @base varchar(255), @head varchar(255)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @a bigint, @b bigint;
    SELECT @a=commit_id FROM hosting.refs WHERE repo_id=@repo AND name=@base AND kind='branch';
    SELECT @b=commit_id FROM hosting.refs WHERE repo_id=@repo AND name=@head AND kind='branch';
    IF @a IS NULL OR @b IS NULL RETURN;
    SELECT (SELECT
        (SELECT sha FROM hosting.commits WHERE id=hosting.merge_base(@a,@b)) AS common,
        JSON_QUERY(ISNULL((SELECT c.sha, c.message FROM hosting.ancestors(@b) b JOIN hosting.commits c ON c.id=b.id
         WHERE NOT EXISTS (SELECT 1 FROM hosting.ancestors(@a) a WHERE a.id=b.id)
         ORDER BY c.committed_at DESC FOR JSON PATH), N'[]')) AS ahead,
        (SELECT COUNT(*) FROM hosting.ancestors(@a) a WHERE NOT EXISTS
         (SELECT 1 FROM hosting.ancestors(@b) b WHERE b.id=a.id)) AS behind
        FOR JSON PATH, WITHOUT_ARRAY_WRAPPER) AS payload;
END;
GO
