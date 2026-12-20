USE GitHosting;
GO
SET NOCOUNT ON;
GO

CREATE PROCEDURE hosting.create_user
    @login nvarchar(39), @display_name nvarchar(255) = N'', @email nvarchar(254) = NULL,
    @user_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        INSERT hosting.accounts (login, kind) VALUES (@login, 'user');
        SET @user_id = SCOPE_IDENTITY();
        INSERT hosting.users (id, display_name) VALUES (@user_id, ISNULL(@display_name, N''));
        IF @email IS NOT NULL
            INSERT hosting.user_emails (user_id, email, is_primary) VALUES (@user_id, @email, 1);
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.create_organization
    @login nvarchar(39), @display_name nvarchar(255) = N'', @base_permission varchar(10) = NULL,
    @org_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @user bigint = hosting.app_user_id();
    IF @user IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        INSERT hosting.accounts (login, kind) VALUES (@login, 'organization');
        SET @org_id = SCOPE_IDENTITY();
        INSERT hosting.organizations (id, display_name, base_permission) VALUES (@org_id, ISNULL(@display_name, N''), @base_permission);
        INSERT hosting.org_memberships (org_id, user_id, role) VALUES (@org_id, @user, 'owner');
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.remove_org_member @org_id bigint, @user_id bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    IF @me <> @user_id AND hosting.is_org_owner(@org_id) = 0
        THROW 50001, N'only an organization owner can remove other members', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        DELETE FROM hosting.team_members WHERE org_id = @org_id AND user_id = @user_id;
        DELETE FROM hosting.org_memberships WHERE org_id = @org_id AND user_id = @user_id;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.delete_team @team_id bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @org bigint = (SELECT org_id FROM hosting.teams WHERE id = @team_id);
    IF @org IS NULL THROW 50002, N'team not found', 1;
    IF hosting.is_org_owner(@org) = 0 THROW 50001, N'only an organization owner can delete a team', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        UPDATE hosting.teams SET parent_team_id = NULL WHERE parent_team_id = @team_id;
        DELETE FROM hosting.teams WHERE id = @team_id;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.create_repository
    @owner_id bigint, @name nvarchar(100), @description nvarchar(max) = N'', @visibility varchar(10) = 'public',
    @repo_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @kind varchar(12) = (SELECT kind FROM hosting.accounts WHERE id = @owner_id AND deleted_at IS NULL);
    IF @kind IS NULL THROW 50002, N'the owner account does not exist', 1;
    IF NOT (@owner_id = @me OR (@kind = 'organization' AND hosting.is_org_owner(@owner_id) = 1))
        THROW 50001, N'you can only create repositories for yourself or your organization', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        INSERT hosting.repo_networks DEFAULT VALUES;
        DECLARE @net bigint = SCOPE_IDENTITY();
        INSERT hosting.repositories (network_id, owner_id, owner_kind, name, description, visibility)
        VALUES (@net, @owner_id, @kind, @name, ISNULL(@description, N''), @visibility);
        SET @repo_id = SCOPE_IDENTITY();
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.fork_repository
    @parent_repo_id bigint, @new_name nvarchar(100) = NULL, @repo_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    IF hosting.effective_level(@me, @parent_repo_id) IS NULL THROW 50001, N'you cannot see this repository', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        INSERT hosting.repositories (network_id, owner_id, owner_kind, name, description, visibility, default_branch, parent_repo_id)
        SELECT r.network_id, @me, 'user', ISNULL(@new_name, r.name), r.description,
               CASE WHEN r.visibility = 'internal' THEN 'private' ELSE r.visibility END,
               r.default_branch, r.id
        FROM hosting.repositories r WHERE r.id = @parent_repo_id;
        SET @repo_id = SCOPE_IDENTITY();
        INSERT hosting.refs (repo_id, network_id, kind, name, commit_id)
        SELECT @repo_id, f.network_id, f.kind, f.name, f.commit_id FROM hosting.refs f WHERE f.repo_id = @parent_repo_id;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.delete_repository @repo_id bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    IF ISNULL(hosting.effective_level(@me, @repo_id), 0) < 5 THROW 50001, N'only an admin can delete a repository', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        UPDATE hosting.pull_requests SET head_repo_id = NULL WHERE head_repo_id = @repo_id;
        UPDATE hosting.pull_request_head_updates SET push_id = NULL
         WHERE push_id IN (SELECT id FROM hosting.pushes WHERE repo_id = @repo_id);
        UPDATE hosting.repositories SET parent_repo_id = NULL WHERE parent_repo_id = @repo_id;
        DELETE FROM hosting.repositories WHERE id = @repo_id;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.add_commit
    @network_id bigint, @sha char(40), @parent_shas varchar(max),
    @author_name nvarchar(400), @author_email nvarchar(400), @authored_at datetime2(3), @message nvarchar(max),
    @committer_name nvarchar(400) = NULL, @committer_email nvarchar(400) = NULL, @committed_at datetime2(3) = NULL,
    @commit_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    IF hosting.can_write_network(@network_id) = 0
        THROW 50001, N'you need write permission to add commits', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        DECLARE @parents TABLE (ord int PRIMARY KEY, parent_id bigint NOT NULL, generation int NOT NULL);
        DECLARE @wanted int = (SELECT COUNT(*) FROM STRING_SPLIT(ISNULL(@parent_shas, ''), ',') s WHERE LTRIM(RTRIM(s.value)) <> '');
        INSERT @parents (ord, parent_id, generation)
        SELECT s.ordinal, c.id, c.generation
        FROM STRING_SPLIT(ISNULL(@parent_shas, ''), ',', 1) s
        JOIN hosting.commits c ON c.network_id = @network_id
                              AND c.sha = CAST(LTRIM(RTRIM(s.value)) AS char(40)) COLLATE Latin1_General_100_BIN2
        WHERE LTRIM(RTRIM(s.value)) <> '';
        IF (SELECT COUNT(*) FROM @parents) <> @wanted
            THROW 50004, N'parent commit not found', 1;
        INSERT hosting.commits (network_id, sha, generation, author_name, author_email, authored_at,
                                committer_name, committer_email, committed_at, message, author_user_id)
        VALUES (@network_id, @sha, ISNULL((SELECT MAX(generation) FROM @parents), 0) + 1,
                @author_name, @author_email, @authored_at,
                ISNULL(@committer_name, @author_name), ISNULL(@committer_email, @author_email),
                ISNULL(@committed_at, @authored_at), @message,
                (SELECT TOP (1) e.user_id FROM hosting.user_emails e WHERE e.email = @author_email AND e.verified_at IS NOT NULL));
        SET @commit_id = SCOPE_IDENTITY();
        INSERT hosting.commit_parents (commit_id, position, network_id, parent_id)
        SELECT @commit_id, p.ord, @network_id, p.parent_id FROM @parents p;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting._move_ref
    @repo_id bigint, @ref_kind varchar(6), @ref_name varchar(255),
    @old_commit_id bigint, @new_commit_id bigint, @pusher_id bigint, @is_forced bit,
    @push_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @net bigint = (SELECT network_id FROM hosting.repositories WHERE id = @repo_id);
    IF @net IS NULL THROW 50002, N'repository does not exist', 1;
    IF @old_commit_id IS NULL AND @new_commit_id IS NULL
        THROW 50002, N'a push must create, move or delete a ref', 1;
    DECLARE @msg nvarchar(500);
    IF @old_commit_id IS NULL
    BEGIN
        IF EXISTS (SELECT 1 FROM hosting.refs WITH (UPDLOCK, HOLDLOCK)
                   WHERE repo_id = @repo_id AND kind = @ref_kind AND name = @ref_name)
        BEGIN
            SET @msg = @ref_kind + N' ' + @ref_name + N' already exists';
            THROW 50003, @msg, 1;
        END;
        INSERT hosting.refs (repo_id, network_id, kind, name, commit_id)
        VALUES (@repo_id, @net, @ref_kind, @ref_name, @new_commit_id);
    END
    ELSE IF @new_commit_id IS NULL
    BEGIN
        DELETE FROM hosting.refs
        WHERE repo_id = @repo_id AND kind = @ref_kind AND name = @ref_name AND commit_id = @old_commit_id;
        IF @@ROWCOUNT = 0
        BEGIN
            SET @msg = @ref_kind + N' ' + @ref_name + N' was changed by someone else';
            THROW 50003, @msg, 1;
        END;
    END
    ELSE
    BEGIN
        UPDATE hosting.refs
           SET commit_id = @new_commit_id, updated_at = SYSUTCDATETIME()
         WHERE repo_id = @repo_id AND kind = @ref_kind AND name = @ref_name AND commit_id = @old_commit_id;
        IF @@ROWCOUNT = 0
        BEGIN
            SET @msg = @ref_kind + N' ' + @ref_name + N' was changed by someone else';
            THROW 50003, @msg, 1;
        END;
    END;
    INSERT hosting.pushes (repo_id, network_id, pusher_id, ref_kind, ref_name, old_commit_id, new_commit_id, is_forced)
    VALUES (@repo_id, @net, @pusher_id, @ref_kind, @ref_name, @old_commit_id, @new_commit_id, @is_forced);
    SET @push_id = SCOPE_IDENTITY();
    IF @ref_kind = 'branch' AND @new_commit_id IS NOT NULL
    BEGIN
        DECLARE @follow TABLE (pr_id bigint PRIMARY KEY, network_id bigint NOT NULL, repo_id bigint NOT NULL);
        INSERT @follow (pr_id, network_id, repo_id)
        SELECT p.issue_id, p.network_id, i.repo_id
        FROM hosting.pull_requests p
        JOIN hosting.issues i ON i.id = p.issue_id
        WHERE p.head_repo_id = @repo_id AND p.head_ref_name = @ref_name
          AND i.state = 'open' AND p.merged_at IS NULL AND p.head_commit_id <> @new_commit_id;
        INSERT hosting.pull_request_head_updates (pr_id, network_id, commit_id, push_id)
        SELECT f.pr_id, f.network_id, @new_commit_id, @push_id FROM @follow f;
        DECLARE @payload nvarchar(max) =
            (SELECT @old_commit_id AS [from], @new_commit_id AS [to] FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type, payload)
        SELECT f.pr_id, f.repo_id, @pusher_id, 'head_updated', @payload FROM @follow f;
    END;
END;
GO

CREATE PROCEDURE hosting.record_push
    @repo_id bigint, @ref_kind varchar(6), @ref_name varchar(255),
    @old_commit_id bigint, @new_commit_id bigint, @force bit = 0,
    @push_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @archived bit = (SELECT is_archived FROM hosting.repositories WHERE id = @repo_id);
    IF @archived IS NULL THROW 50002, N'repository does not exist', 1;
    DECLARE @msg nvarchar(500);
    IF @archived = 1
    BEGIN
        SET @msg = N'repository ' + CAST(@repo_id AS nvarchar(20)) + N' is archived (read-only)';
        THROW 50001, @msg, 1;
    END;
    DECLARE @level tinyint = hosting.effective_level(@me, @repo_id);
    IF @level IS NULL OR @level < 3
    BEGIN
        SET @msg = N'you need write permission to push to repository ' + CAST(@repo_id AS nvarchar(20));
        THROW 50001, @msg, 1;
    END;
    DECLARE @forced bit = 0;
    IF @old_commit_id IS NOT NULL AND @new_commit_id IS NOT NULL
    BEGIN
        SET @forced = CASE WHEN hosting.is_ancestor(@old_commit_id, @new_commit_id) = 1 THEN 0 ELSE 1 END;
        IF @forced = 1 AND @force = 0
            THROW 50004, N'non-fast-forward push refused', 1;
    END;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        EXEC hosting._move_ref @repo_id, @ref_kind, @ref_name, @old_commit_id, @new_commit_id, @me, @forced, @push_id OUTPUT;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.create_issue
    @repo_id bigint, @title nvarchar(256), @body nvarchar(max) = N'', @issue_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    IF hosting.effective_level(@me, @repo_id) IS NULL THROW 50001, N'you cannot see this repository', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        INSERT hosting.issues (repo_id, kind, title, body, author_id)
        VALUES (@repo_id, 'issue', @title, ISNULL(@body, N''), @me);
        SELECT @issue_id = i.id FROM hosting.issues i
        WHERE i.repo_id = @repo_id
          AND i.number = (SELECT c.last_issue_number FROM hosting.repository_counters c WHERE c.repo_id = @repo_id);
        INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type) VALUES (@issue_id, @repo_id, @me, 'opened');
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.close_issue @issue_id bigint, @reason varchar(12) = 'completed'
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    IF @reason NOT IN ('completed', 'not_planned') THROW 50002, N'reason must be completed or not_planned', 1;
    DECLARE @repo bigint, @author bigint, @state varchar(6);
    SELECT @repo = repo_id, @author = author_id, @state = state FROM hosting.issues WHERE id = @issue_id;
    IF @repo IS NULL THROW 50002, N'issue not found', 1;
    IF NOT (@author = @me OR ISNULL(hosting.effective_level(@me, @repo), 0) >= 2)
        THROW 50001, N'only the author or someone with triage rights can close an issue', 1;
    IF @state = 'closed' THROW 50004, N'the issue is already closed', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        UPDATE hosting.issues
           SET state = 'closed', close_reason = @reason, closed_at = SYSUTCDATETIME(), closed_by_id = @me
         WHERE id = @issue_id;
        DECLARE @payload nvarchar(max) = (SELECT @reason AS reason FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type, payload)
        VALUES (@issue_id, @repo, @me, 'closed', @payload);
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.reopen_issue @issue_id bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @repo bigint, @author bigint, @state varchar(6);
    SELECT @repo = repo_id, @author = author_id, @state = state FROM hosting.issues WHERE id = @issue_id;
    IF @repo IS NULL THROW 50002, N'issue not found', 1;
    IF NOT (@author = @me OR ISNULL(hosting.effective_level(@me, @repo), 0) >= 2)
        THROW 50001, N'only the author or someone with triage rights can reopen an issue', 1;
    IF @state = 'open' THROW 50004, N'the issue is already open', 1;
    IF EXISTS (SELECT 1 FROM hosting.pull_requests WHERE issue_id = @issue_id AND merged_at IS NOT NULL)
        THROW 50004, N'a merged pull request cannot be reopened', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        UPDATE hosting.issues SET state = 'open', close_reason = NULL, closed_at = NULL, closed_by_id = NULL WHERE id = @issue_id;
        INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type) VALUES (@issue_id, @repo, @me, 'reopened');
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.delete_milestone @milestone_id bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @repo bigint = (SELECT repo_id FROM hosting.milestones WHERE id = @milestone_id);
    IF @repo IS NULL THROW 50002, N'milestone not found', 1;
    IF ISNULL(hosting.effective_level(@me, @repo), 0) < 2 THROW 50001, N'you need triage rights to delete a milestone', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        UPDATE hosting.issues SET milestone_id = NULL WHERE milestone_id = @milestone_id;
        DELETE FROM hosting.milestones WHERE id = @milestone_id;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.delete_label @label_id bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @repo bigint = (SELECT repo_id FROM hosting.labels WHERE id = @label_id);
    IF @repo IS NULL THROW 50002, N'label not found', 1;
    IF ISNULL(hosting.effective_level(@me, @repo), 0) < 2 THROW 50001, N'you need triage rights to delete a label', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        DELETE FROM hosting.issue_labels WHERE label_id = @label_id;
        DELETE FROM hosting.labels WHERE id = @label_id;
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.create_pull_request
    @base_repo_id bigint, @base_ref varchar(255), @head_repo_id bigint, @head_ref varchar(255),
    @title nvarchar(256), @body nvarchar(max) = N'', @draft bit = 0, @issue_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    IF hosting.effective_level(@me, @base_repo_id) IS NULL THROW 50001, N'you cannot see the base repository', 1;
    DECLARE @net bigint = (SELECT network_id FROM hosting.repositories WHERE id = @base_repo_id);
    IF NOT EXISTS (SELECT 1 FROM hosting.refs WHERE repo_id = @base_repo_id AND kind = 'branch' AND name = @base_ref)
    BEGIN
        DECLARE @m1 nvarchar(300) = N'base branch ' + @base_ref + N' does not exist';
        THROW 50002, @m1, 1;
    END;
    DECLARE @head bigint = (SELECT commit_id FROM hosting.refs WHERE repo_id = @head_repo_id AND kind = 'branch' AND name = @head_ref);
    IF @head IS NULL
    BEGIN
        DECLARE @m2 nvarchar(300) = N'head branch ' + @head_ref + N' does not exist';
        THROW 50002, @m2, 1;
    END;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        INSERT hosting.issues (repo_id, kind, title, body, author_id)
        VALUES (@base_repo_id, 'pull_request', @title, ISNULL(@body, N''), @me);
        SELECT @issue_id = i.id FROM hosting.issues i
        WHERE i.repo_id = @base_repo_id
          AND i.number = (SELECT c.last_issue_number FROM hosting.repository_counters c WHERE c.repo_id = @base_repo_id);
        INSERT hosting.pull_requests (issue_id, base_repo_id, network_id, base_ref_name, head_repo_id, head_ref_name, head_commit_id, is_draft)
        VALUES (@issue_id, @base_repo_id, @net, @base_ref, @head_repo_id, @head_ref, @head, @draft);
        INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type) VALUES (@issue_id, @base_repo_id, @me, 'opened');
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.check_merge_gate @pr_id bigint
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    DECLARE @repo bigint = (SELECT base_repo_id FROM hosting.pull_requests WHERE issue_id = @pr_id);
    IF @repo IS NULL OR hosting.effective_level(@me, @repo) IS NULL THROW 50002, N'pull request not found', 1;
    SELECT g.problem FROM hosting.merge_gate_problems(@pr_id, @me, 0) g;
END;
GO

CREATE PROCEDURE hosting.merge_pull_request
    @pr_id bigint, @method varchar(6), @expected_head_commit_id bigint, @expected_base_commit_id bigint,
    @merge_commit_id bigint = NULL OUTPUT
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON; SET XACT_ABORT ON;
    DECLARE @me bigint = hosting.app_user_id();
    IF @me IS NULL THROW 50001, N'nobody is logged in', 1;
    IF @method NOT IN ('merge', 'squash', 'rebase') THROW 50002, N'method must be merge, squash or rebase', 1;
    DECLARE @own bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    BEGIN TRY
        IF @own = 1 BEGIN TRANSACTION;
        DECLARE @base_repo bigint, @base_ref varchar(255), @net bigint, @head bigint, @number int;
        SELECT @base_repo = p.base_repo_id, @base_ref = p.base_ref_name, @net = p.network_id,
               @head = p.head_commit_id, @number = i.number
        FROM hosting.pull_requests p WITH (UPDLOCK, ROWLOCK)
        JOIN hosting.issues i ON i.id = p.issue_id
        WHERE p.issue_id = @pr_id;
        IF @base_repo IS NULL THROW 50002, N'pull request not found', 1;
        IF @head <> @expected_head_commit_id
            THROW 50003, N'the pull request head was changed by someone else', 1;
        DECLARE @base_commit bigint =
            (SELECT r.commit_id FROM hosting.refs r WITH (UPDLOCK, ROWLOCK)
             WHERE r.repo_id = @base_repo AND r.kind = 'branch' AND r.name = @base_ref);
        IF @base_commit IS NULL
        BEGIN
            DECLARE @m1 nvarchar(300) = N'base branch ' + @base_ref + N' does not exist';
            THROW 50002, @m1, 1;
        END;
        IF @base_commit <> @expected_base_commit_id
        BEGIN
            DECLARE @m2 nvarchar(300) = N'base branch ' + @base_ref + N' was changed by someone else';
            THROW 50003, @m2, 1;
        END;
        DECLARE @problems nvarchar(max) =
            (SELECT STRING_AGG(g.problem, N'; ') FROM hosting.merge_gate_problems(@pr_id, @me, 0) g);
        IF @problems IS NOT NULL
        BEGIN
            DECLARE @m3 nvarchar(max) = N'merge refused: ' + @problems;
            THROW 50004, @m3, 1;
        END;
        DECLARE @head_sha char(40) = (SELECT sha FROM hosting.commits WHERE id = @head);
        DECLARE @base_sha char(40) = (SELECT sha FROM hosting.commits WHERE id = @base_commit);
        DECLARE @name nvarchar(400), @email nvarchar(400);
        SELECT @name = COALESCE(NULLIF(u.display_name, N''), a.login),
               @email = COALESCE((SELECT TOP (1) e.email FROM hosting.user_emails e WHERE e.user_id = u.id AND e.is_primary = 1),
                                 a.login + N'@users.invalid')
        FROM hosting.users u JOIN hosting.accounts a ON a.id = u.id
        WHERE u.id = @me;
        DECLARE @sha char(40) = hosting.sha_of(CONCAT(N'merge:', @base_sha, N':', @head_sha, N':', @pr_id, N':', @method, N':',
                                                       CONVERT(nvarchar(40), SYSUTCDATETIME(), 126)));
        DECLARE @parents varchar(100) = CASE @method WHEN 'merge' THEN @base_sha + ',' + @head_sha ELSE @base_sha END;
        DECLARE @now datetime2(3) = SYSUTCDATETIME();
        DECLARE @msg nvarchar(max) = CONCAT(N'Merge pull request #', @number, N' (', @method, N')');
        EXEC hosting.add_commit @net, @sha, @parents, @name, @email, @now, @msg, NULL, NULL, NULL, @merge_commit_id OUTPUT;
        EXEC hosting._move_ref @base_repo, 'branch', @base_ref, @base_commit, @merge_commit_id, @me, 0, NULL;
        UPDATE hosting.pull_requests
           SET merged_at = @now, merged_by_id = @me, merge_commit_id = @merge_commit_id, merge_method = @method
         WHERE issue_id = @pr_id;
        UPDATE hosting.issues
           SET state = 'closed', close_reason = 'merged', closed_at = @now, closed_by_id = @me
         WHERE id = @pr_id;
        DECLARE @payload nvarchar(max) =
            (SELECT @method AS method, @merge_commit_id AS merge_commit_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER);
        INSERT hosting.issue_events (issue_id, repo_id, actor_id, event_type, payload)
        VALUES (@pr_id, @base_repo, @me, 'merged', @payload);
        IF @own = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @own = 1 AND XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

CREATE PROCEDURE hosting.add_issue_event_months @months int = 6
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @last datetime2(3) =
        (SELECT MAX(CAST(v.value AS datetime2(3)))
         FROM sys.partition_range_values v JOIN sys.partition_functions f ON f.function_id = v.function_id
         WHERE f.name = N'pf_issue_events_month');
    DECLARE @target datetime2(3) =
        DATEADD(month, @months + 1, DATEFROMPARTS(YEAR(SYSUTCDATETIME()), MONTH(SYSUTCDATETIME()), 1));
    DECLARE @added int = 0;
    WHILE @last < @target
    BEGIN
        SET @last = DATEADD(month, 1, @last);
        ALTER PARTITION SCHEME ps_issue_events_month NEXT USED [PRIMARY];
        ALTER PARTITION FUNCTION pf_issue_events_month() SPLIT RANGE (@last);
        SET @added += 1;
    END;
    SELECT @added AS months_added;
END;
GO

CREATE PROCEDURE hosting.drop_old_issue_event_months @cutoff datetime2(3)
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @list nvarchar(max) =
        (SELECT STRING_AGG(CAST(v.boundary_id AS nvarchar(10)), N', ')
         FROM sys.partition_range_values v JOIN sys.partition_functions f ON f.function_id = v.function_id
         WHERE f.name = N'pf_issue_events_month' AND CAST(v.value AS datetime2(3)) <= @cutoff
           AND EXISTS (SELECT 1 FROM sys.partitions p
                       WHERE p.object_id = OBJECT_ID(N'hosting.issue_events') AND p.index_id = 1
                         AND p.partition_number = v.boundary_id AND p.rows > 0));
    IF @list IS NOT NULL
        EXEC (N'TRUNCATE TABLE hosting.issue_events WITH (PARTITIONS (' + @list + N'));');
    SELECT ISNULL(LEN(@list) - LEN(REPLACE(@list, N',', N'')) + 1, 0) AS partitions_emptied;
END;
GO
