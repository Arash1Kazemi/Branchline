USE GitHosting;
GO
SET NOCOUNT ON;
GO

CREATE FUNCTION hosting.app_user_id ()
RETURNS bigint
WITH SCHEMABINDING
AS
BEGIN
    RETURN TRY_CAST(SESSION_CONTEXT(N'user_id') AS bigint);
END;
GO

CREATE FUNCTION hosting.sha_of (@text nvarchar(4000))
RETURNS char(40)
WITH SCHEMABINDING
AS
BEGIN
    RETURN LOWER(LEFT(CONVERT(varchar(64), HASHBYTES('SHA2_256', @text), 2), 40));
END;
GO

CREATE FUNCTION hosting.user_repo_permissions (@user_id bigint, @repo_id bigint)
RETURNS TABLE
WITH SCHEMABINDING
AS RETURN
    WITH me AS (
        SELECT u.id
        FROM hosting.users u JOIN hosting.accounts a ON a.id = u.id
        WHERE u.id = @user_id AND a.deleted_at IS NULL
    ),
    grants (repo_id, level) AS (
        SELECT r.id, CAST(5 AS tinyint)
        FROM hosting.repositories r JOIN me ON r.owner_id = me.id
        UNION ALL
        SELECT r.id, CAST(5 AS tinyint)
        FROM hosting.repositories r
        JOIN hosting.org_memberships m ON m.org_id = r.owner_id AND m.role = 'owner'
        JOIN me ON me.id = m.user_id
        UNION ALL
        SELECT r.id, pl.level
        FROM hosting.repositories r
        JOIN hosting.organizations o ON o.id = r.owner_id AND o.base_permission IS NOT NULL
        JOIN hosting.permission_levels pl ON pl.permission = o.base_permission
        JOIN hosting.org_memberships m ON m.org_id = o.id
        JOIN me ON me.id = m.user_id
        UNION ALL
        SELECT r.id, CAST(1 AS tinyint)
        FROM hosting.repositories r
        JOIN hosting.org_memberships m ON m.org_id = r.owner_id
        JOIN me ON me.id = m.user_id
        WHERE r.visibility = 'internal'
        UNION ALL
        SELECT c.repo_id, pl.level
        FROM hosting.repository_collaborators c
        JOIN hosting.permission_levels pl ON pl.permission = c.permission
        JOIN me ON me.id = c.user_id
        UNION ALL
        SELECT g.repo_id, pl.level
        FROM hosting.team_repository_grants g
        JOIN hosting.permission_levels pl ON pl.permission = g.permission
        WHERE g.team_id IN (SELECT t.team_id FROM hosting.user_team_ids(@user_id) t)
          AND EXISTS (SELECT 1 FROM me)
    )
    SELECT g.repo_id, MAX(g.level) AS level
    FROM grants g
    WHERE @repo_id IS NULL OR g.repo_id = @repo_id
    GROUP BY g.repo_id;
GO

CREATE FUNCTION hosting.effective_level (@user_id bigint, @repo_id bigint)
RETURNS tinyint
WITH SCHEMABINDING, EXECUTE AS OWNER
AS
BEGIN
    DECLARE @level tinyint;
    SELECT @level = MAX(x.level)
    FROM (SELECT CAST(1 AS tinyint) AS level
          FROM hosting.repositories r WHERE r.id = @repo_id AND r.visibility = 'public'
          UNION ALL
          SELECT p.level FROM hosting.user_repo_permissions(@user_id, @repo_id) p) x;
    RETURN @level;
END;
GO

CREATE FUNCTION hosting.my_level (@repo_id bigint)
RETURNS tinyint
WITH SCHEMABINDING, EXECUTE AS OWNER
AS
BEGIN
    RETURN hosting.effective_level(hosting.app_user_id(), @repo_id);
END;
GO

CREATE FUNCTION hosting.can_read_network (@network_id bigint)
RETURNS bit
WITH SCHEMABINDING, EXECUTE AS OWNER
AS
BEGIN
    RETURN CASE WHEN EXISTS (SELECT 1 FROM hosting.repositories r
                             WHERE r.network_id = @network_id
                               AND hosting.effective_level(hosting.app_user_id(), r.id) IS NOT NULL)
                THEN 1 ELSE 0 END;
END;
GO

CREATE FUNCTION hosting.can_write_network (@network_id bigint)
RETURNS bit
WITH SCHEMABINDING, EXECUTE AS OWNER
AS
BEGIN
    RETURN CASE WHEN EXISTS (SELECT 1 FROM hosting.repositories r
                             WHERE r.network_id = @network_id
                               AND hosting.effective_level(hosting.app_user_id(), r.id) >= 3)
                THEN 1 ELSE 0 END;
END;
GO

CREATE FUNCTION hosting.is_org_owner (@org_id bigint)
RETURNS bit
WITH SCHEMABINDING, EXECUTE AS OWNER
AS
BEGIN
    RETURN CASE WHEN EXISTS (SELECT 1 FROM hosting.org_memberships m
                             WHERE m.org_id = @org_id AND m.user_id = hosting.app_user_id() AND m.role = 'owner')
                THEN 1 ELSE 0 END;
END;
GO

CREATE FUNCTION hosting.is_ancestor (@ancestor_id bigint, @descendant_id bigint)
RETURNS bit
AS
BEGIN
    DECLARE @g int = (SELECT c.generation FROM hosting.commits c WHERE c.id = @ancestor_id);
    IF @g IS NULL RETURN 0;
    IF @ancestor_id = @descendant_id RETURN 1;
    DECLARE @seen TABLE (id bigint PRIMARY KEY);
    DECLARE @frontier TABLE (id bigint PRIMARY KEY);
    DECLARE @next TABLE (id bigint PRIMARY KEY);
    INSERT @seen VALUES (@descendant_id);
    INSERT @frontier VALUES (@descendant_id);
    WHILE EXISTS (SELECT 1 FROM @frontier)
    BEGIN
        DELETE FROM @next;
        INSERT @next (id)
        SELECT DISTINCT cp.parent_id
        FROM @frontier f
        JOIN hosting.commit_parents cp ON cp.commit_id = f.id
        JOIN hosting.commits pc ON pc.id = cp.parent_id
        WHERE pc.generation >= @g AND cp.parent_id NOT IN (SELECT id FROM @seen);
        IF EXISTS (SELECT 1 FROM @next WHERE id = @ancestor_id) RETURN 1;
        INSERT @seen SELECT id FROM @next;
        DELETE FROM @frontier;
        INSERT @frontier SELECT id FROM @next;
    END;
    RETURN 0;
END;
GO

CREATE FUNCTION hosting.ancestors (@commit_id bigint)
RETURNS @anc TABLE (id bigint PRIMARY KEY)
AS
BEGIN
    DECLARE @frontier TABLE (id bigint PRIMARY KEY);
    DECLARE @next TABLE (id bigint PRIMARY KEY);
    INSERT @anc VALUES (@commit_id);
    INSERT @frontier VALUES (@commit_id);
    WHILE EXISTS (SELECT 1 FROM @frontier)
    BEGIN
        DELETE FROM @next;
        INSERT @next (id)
        SELECT DISTINCT cp.parent_id
        FROM @frontier f
        JOIN hosting.commit_parents cp ON cp.commit_id = f.id
        WHERE cp.parent_id NOT IN (SELECT id FROM @anc);
        INSERT @anc SELECT id FROM @next;
        DELETE FROM @frontier;
        INSERT @frontier SELECT id FROM @next;
    END;
    RETURN;
END;
GO

CREATE FUNCTION hosting.merge_base (@commit_a bigint, @commit_b bigint)
RETURNS bigint
AS
BEGIN
    RETURN (SELECT TOP (1) c.id
            FROM hosting.ancestors(@commit_a) x
            JOIN hosting.ancestors(@commit_b) y ON y.id = x.id
            JOIN hosting.commits c ON c.id = x.id
            ORDER BY c.generation DESC, c.id);
END;
GO

CREATE FUNCTION hosting.merge_gate_problems (@pr_id bigint, @merger_id bigint, @after_merge bit)
RETURNS @problems TABLE (problem nvarchar(500) NOT NULL)
AS
BEGIN
    DECLARE @state varchar(6), @author bigint, @merged datetime2(3), @draft bit,
            @base_repo bigint, @base_ref varchar(255), @head bigint;
    SELECT @state = i.state, @author = i.author_id, @merged = p.merged_at, @draft = p.is_draft,
           @base_repo = p.base_repo_id, @base_ref = p.base_ref_name, @head = p.head_commit_id
    FROM hosting.pull_requests p JOIN hosting.issues i ON i.id = p.issue_id
    WHERE p.issue_id = @pr_id;
    IF @@ROWCOUNT = 0
    BEGIN
        INSERT @problems VALUES (N'the pull request does not exist');
        RETURN;
    END;
    IF @merged IS NOT NULL AND @after_merge = 0
        INSERT @problems VALUES (N'the pull request is already merged');
    ELSE IF @state <> 'open'
        INSERT @problems VALUES (N'the pull request is closed');
    IF @draft = 1
        INSERT @problems VALUES (N'the pull request is a draft');
    DECLARE @level tinyint = hosting.effective_level(@merger_id, @base_repo);
    IF @level IS NULL OR @level < 3
        INSERT @problems VALUES (N'the merger needs write permission on the base repository');
    RETURN;
END;
GO
