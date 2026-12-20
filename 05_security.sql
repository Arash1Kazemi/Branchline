USE GitHosting;
GO
SET NOCOUNT ON;
GO

CREATE ROLE ghci_app;
GO

GRANT SELECT ON SCHEMA::hosting TO ghci_app;
GRANT EXECUTE ON SCHEMA::hosting TO ghci_app;
DENY EXECUTE ON hosting._move_ref TO ghci_app;
DENY SELECT ON hosting.repository_counters TO ghci_app;
GO

GRANT UPDATE (display_name) ON hosting.users TO ghci_app;
GRANT UPDATE (display_name, base_permission) ON hosting.organizations TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.user_emails TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.org_memberships TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.teams TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.team_members TO ghci_app;

GRANT INSERT ON hosting.repo_networks TO ghci_app;
GRANT INSERT ON hosting.repositories TO ghci_app;
GRANT UPDATE (name, description, visibility, default_branch, is_archived) ON hosting.repositories TO ghci_app;
GRANT DELETE ON hosting.repositories TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.repository_collaborators TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.team_repository_grants TO ghci_app;
GRANT INSERT, DELETE ON hosting.stars TO ghci_app;
GRANT INSERT ON hosting.commits TO ghci_app;
GRANT INSERT ON hosting.commit_parents TO ghci_app;
GRANT INSERT ON hosting.paths TO ghci_app;
GRANT INSERT ON hosting.file_changes TO ghci_app;

GRANT INSERT, UPDATE, DELETE ON hosting.milestones TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.labels TO ghci_app;
GRANT INSERT, DELETE ON hosting.issues TO ghci_app;
GRANT UPDATE (title, body, state, close_reason, closed_at, closed_by_id, milestone_id) ON hosting.issues TO ghci_app;
GRANT INSERT, DELETE ON hosting.issue_assignees TO ghci_app;
GRANT INSERT, DELETE ON hosting.issue_labels TO ghci_app;
GRANT INSERT, UPDATE, DELETE ON hosting.issue_comments TO ghci_app;
GRANT INSERT ON hosting.pull_requests TO ghci_app;
GRANT UPDATE (is_draft) ON hosting.pull_requests TO ghci_app;
GRANT INSERT ON hosting.pull_request_reviews TO ghci_app;
GRANT UPDATE (state, dismissed_at) ON hosting.pull_request_reviews TO ghci_app;
GRANT INSERT, DELETE ON hosting.review_comments TO ghci_app;
GRANT INSERT, DELETE ON hosting.review_requests TO ghci_app;
GRANT INSERT ON hosting.issue_events TO ghci_app;
GO

CREATE FUNCTION hosting.fn_issue_repo (@issue_id bigint) RETURNS bigint
WITH SCHEMABINDING, EXECUTE AS OWNER
AS BEGIN RETURN (SELECT i.repo_id FROM hosting.issues i WHERE i.id = @issue_id); END;
GO
CREATE FUNCTION hosting.fn_issue_author (@issue_id bigint) RETURNS bigint
WITH SCHEMABINDING, EXECUTE AS OWNER
AS BEGIN RETURN (SELECT i.author_id FROM hosting.issues i WHERE i.id = @issue_id); END;
GO
CREATE FUNCTION hosting.fn_pr_repo (@pr_id bigint) RETURNS bigint
WITH SCHEMABINDING, EXECUTE AS OWNER
AS BEGIN RETURN (SELECT p.base_repo_id FROM hosting.pull_requests p WHERE p.issue_id = @pr_id); END;
GO

CREATE FUNCTION hosting.p_read (@repo_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR hosting.my_level(@repo_id) IS NOT NULL;
GO
CREATE FUNCTION hosting.p_triage (@repo_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR ISNULL(hosting.my_level(@repo_id), 0) >= 2;
GO
CREATE FUNCTION hosting.p_write (@repo_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR ISNULL(hosting.my_level(@repo_id), 0) >= 3;
GO
CREATE FUNCTION hosting.p_admin (@repo_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR ISNULL(hosting.my_level(@repo_id), 0) >= 5;
GO
CREATE FUNCTION hosting.p_own (@user_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR @user_id = hosting.app_user_id();
GO
CREATE FUNCTION hosting.p_org_owner (@org_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR hosting.is_org_owner(@org_id) = 1;
GO
CREATE FUNCTION hosting.p_create_repo (@owner_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR @owner_id = hosting.app_user_id() OR hosting.is_org_owner(@owner_id) = 1;
GO
CREATE FUNCTION hosting.p_read_network (@network_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR hosting.can_read_network(@network_id) = 1;
GO
CREATE FUNCTION hosting.p_write_network (@network_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR hosting.can_write_network(@network_id) = 1;
GO
CREATE FUNCTION hosting.p_star_ok (@user_id bigint, @repo_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR (@user_id = hosting.app_user_id() AND hosting.my_level(@repo_id) IS NOT NULL);
GO
CREATE FUNCTION hosting.p_issue_open (@author_id bigint, @repo_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR (@author_id = hosting.app_user_id() AND hosting.my_level(@repo_id) IS NOT NULL);
GO
CREATE FUNCTION hosting.p_issue_edit (@author_id bigint, @repo_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR @author_id = hosting.app_user_id() OR ISNULL(hosting.my_level(@repo_id), 0) >= 2;
GO
CREATE FUNCTION hosting.p_read_issue (@issue_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR hosting.my_level(hosting.fn_issue_repo(@issue_id)) IS NOT NULL;
GO
CREATE FUNCTION hosting.p_triage_issue (@issue_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR ISNULL(hosting.my_level(hosting.fn_issue_repo(@issue_id)), 0) >= 2;
GO
CREATE FUNCTION hosting.p_comment_ok (@author_id bigint, @issue_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo'
        OR (@author_id = hosting.app_user_id() AND hosting.my_level(hosting.fn_issue_repo(@issue_id)) IS NOT NULL);
GO
CREATE FUNCTION hosting.p_pr_edit (@base_repo_id bigint, @issue_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR ISNULL(hosting.my_level(@base_repo_id), 0) >= 3
                      OR hosting.fn_issue_author(@issue_id) = hosting.app_user_id();
GO
CREATE FUNCTION hosting.p_read_pr (@pr_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR hosting.my_level(hosting.fn_pr_repo(@pr_id)) IS NOT NULL;
GO
CREATE FUNCTION hosting.p_triage_pr (@pr_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR ISNULL(hosting.my_level(hosting.fn_pr_repo(@pr_id)), 0) >= 2;
GO
CREATE FUNCTION hosting.p_maintain_pr (@pr_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo' OR ISNULL(hosting.my_level(hosting.fn_pr_repo(@pr_id)), 0) >= 4;
GO
CREATE FUNCTION hosting.p_review_ok (@reviewer_id bigint, @pr_id bigint) RETURNS TABLE WITH SCHEMABINDING AS RETURN
    SELECT 1 AS ok WHERE USER_NAME() = N'dbo'
        OR (@reviewer_id = hosting.app_user_id() AND hosting.my_level(hosting.fn_pr_repo(@pr_id)) IS NOT NULL);
GO

CREATE SECURITY POLICY hosting.rls_user_emails
    ADD FILTER PREDICATE hosting.p_own(user_id) ON hosting.user_emails,
    ADD BLOCK PREDICATE hosting.p_own(user_id) ON hosting.user_emails AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_own(user_id) ON hosting.user_emails AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_own(user_id) ON hosting.user_emails BEFORE DELETE
    WITH (STATE = ON);
GO

CREATE SECURITY POLICY hosting.rls_profiles
    ADD BLOCK PREDICATE hosting.p_own(id) ON hosting.users BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_own(id) ON hosting.users AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(id) ON hosting.organizations BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(id) ON hosting.organizations AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.org_memberships AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.org_memberships BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.org_memberships AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.org_memberships BEFORE DELETE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.teams AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.teams BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.teams AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.teams BEFORE DELETE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.team_members AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.team_members BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.team_members AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_org_owner(org_id) ON hosting.team_members BEFORE DELETE
    WITH (STATE = ON);
GO

CREATE SECURITY POLICY hosting.rls_repositories
    ADD FILTER PREDICATE hosting.p_read(id) ON hosting.repositories,
    ADD BLOCK PREDICATE hosting.p_create_repo(owner_id) ON hosting.repositories AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_admin(id) ON hosting.repositories BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_admin(id) ON hosting.repositories AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_admin(id) ON hosting.repositories BEFORE DELETE
    WITH (STATE = ON);
GO
CREATE SECURITY POLICY hosting.rls_access
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.repository_collaborators,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.repository_collaborators AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.repository_collaborators BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.repository_collaborators AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.repository_collaborators BEFORE DELETE,
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.team_repository_grants,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.team_repository_grants AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.team_repository_grants BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.team_repository_grants AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.team_repository_grants BEFORE DELETE
    WITH (STATE = ON);
GO
CREATE SECURITY POLICY hosting.rls_stars
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.stars,
    ADD BLOCK PREDICATE hosting.p_star_ok(user_id, repo_id) ON hosting.stars AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_own(user_id) ON hosting.stars BEFORE DELETE
    WITH (STATE = ON);
GO

CREATE SECURITY POLICY hosting.rls_git_data
    ADD FILTER PREDICATE hosting.p_read_network(network_id) ON hosting.commits,
    ADD BLOCK PREDICATE hosting.p_write_network(network_id) ON hosting.commits AFTER INSERT,
    ADD FILTER PREDICATE hosting.p_read_network(network_id) ON hosting.commit_parents,
    ADD BLOCK PREDICATE hosting.p_write_network(network_id) ON hosting.commit_parents AFTER INSERT,
    ADD FILTER PREDICATE hosting.p_read_network(network_id) ON hosting.paths,
    ADD BLOCK PREDICATE hosting.p_write_network(network_id) ON hosting.paths AFTER INSERT,
    ADD FILTER PREDICATE hosting.p_read_network(network_id) ON hosting.file_changes,
    ADD BLOCK PREDICATE hosting.p_write_network(network_id) ON hosting.file_changes AFTER INSERT,
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.refs,
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.pushes
    WITH (STATE = ON);
GO

CREATE SECURITY POLICY hosting.rls_issue_setup
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.milestones,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.milestones AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.milestones BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.milestones AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.milestones BEFORE DELETE,
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.labels,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.labels AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.labels BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.labels AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.labels BEFORE DELETE
    WITH (STATE = ON);
GO
CREATE SECURITY POLICY hosting.rls_issues
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.issues,
    ADD BLOCK PREDICATE hosting.p_issue_open(author_id, repo_id) ON hosting.issues AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_issue_edit(author_id, repo_id) ON hosting.issues BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_issue_edit(author_id, repo_id) ON hosting.issues AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_admin(repo_id) ON hosting.issues BEFORE DELETE,
    ADD FILTER PREDICATE hosting.p_read_issue(issue_id) ON hosting.issue_assignees,
    ADD BLOCK PREDICATE hosting.p_triage_issue(issue_id) ON hosting.issue_assignees AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_triage_issue(issue_id) ON hosting.issue_assignees BEFORE DELETE,
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.issue_labels,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.issue_labels AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_triage(repo_id) ON hosting.issue_labels BEFORE DELETE,
    ADD FILTER PREDICATE hosting.p_read_issue(issue_id) ON hosting.issue_comments,
    ADD BLOCK PREDICATE hosting.p_comment_ok(author_id, issue_id) ON hosting.issue_comments AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_own(author_id) ON hosting.issue_comments BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_own(author_id) ON hosting.issue_comments AFTER UPDATE,
    ADD BLOCK PREDICATE hosting.p_own(author_id) ON hosting.issue_comments BEFORE DELETE,
    ADD FILTER PREDICATE hosting.p_read(repo_id) ON hosting.issue_events,
    ADD BLOCK PREDICATE hosting.p_issue_open(actor_id, repo_id) ON hosting.issue_events AFTER INSERT
    WITH (STATE = ON);
GO
CREATE SECURITY POLICY hosting.rls_pull_requests
    ADD FILTER PREDICATE hosting.p_read(base_repo_id) ON hosting.pull_requests,
    ADD BLOCK PREDICATE hosting.p_read(base_repo_id) ON hosting.pull_requests AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_pr_edit(base_repo_id, issue_id) ON hosting.pull_requests BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_pr_edit(base_repo_id, issue_id) ON hosting.pull_requests AFTER UPDATE,
    ADD FILTER PREDICATE hosting.p_read_pr(pr_id) ON hosting.pull_request_head_updates,
    ADD FILTER PREDICATE hosting.p_read_pr(pr_id) ON hosting.pull_request_reviews,
    ADD BLOCK PREDICATE hosting.p_review_ok(reviewer_id, pr_id) ON hosting.pull_request_reviews AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_maintain_pr(pr_id) ON hosting.pull_request_reviews BEFORE UPDATE,
    ADD BLOCK PREDICATE hosting.p_maintain_pr(pr_id) ON hosting.pull_request_reviews AFTER UPDATE,
    ADD FILTER PREDICATE hosting.p_read_pr(pr_id) ON hosting.review_comments,
    ADD BLOCK PREDICATE hosting.p_review_ok(author_id, pr_id) ON hosting.review_comments AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_own(author_id) ON hosting.review_comments BEFORE DELETE,
    ADD FILTER PREDICATE hosting.p_read_pr(pr_id) ON hosting.review_requests,
    ADD BLOCK PREDICATE hosting.p_triage_pr(pr_id) ON hosting.review_requests AFTER INSERT,
    ADD BLOCK PREDICATE hosting.p_triage_pr(pr_id) ON hosting.review_requests BEFORE DELETE
    WITH (STATE = ON);
GO
